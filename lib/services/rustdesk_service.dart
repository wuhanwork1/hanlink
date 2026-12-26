import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/app_config.dart';
import 'platform_bridge.dart';
import 'tailscale_parser.dart';

class RustDeskLaunchResult {
  final bool success;
  final bool needsInstall;
  final String message;

  const RustDeskLaunchResult({
    required this.success,
    this.needsInstall = false,
    required this.message,
  });
}

/// 负责唤起本机 RustDesk 发起内网 IP 直连。
class RustDeskService {
  static const String androidPackage = 'com.carriez.flutter_hbb';
  static const String downloadUrl = 'https://rustdesk.com/zh/';

  String? _cachedExePath;

  Future<String?> findExecutable(String customPath) async {
    if (PlatformEnv.isWeb) return null;
    final list = <String>[];
    final custom = customPath.trim();
    if (custom.isNotEmpty) {
      list.add(custom);
      if (custom.endsWith('.app')) {
        list.add('$custom/Contents/MacOS/RustDesk');
      }
    }

    if (PlatformEnv.isWindows) {
      final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
      final pfx86 = Platform.environment['ProgramFiles(x86)'] ??
          r'C:\Program Files (x86)';
      final local = Platform.environment['LOCALAPPDATA'] ?? '';
      list.addAll(<String>[
        '$pf\\RustDesk\\rustdesk.exe',
        '$pfx86\\RustDesk\\rustdesk.exe',
        if (local.isNotEmpty) '$local\\rustdesk\\rustdesk.exe',
      ]);
    } else if (PlatformEnv.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      list.addAll(<String>[
        '/Applications/RustDesk.app/Contents/MacOS/RustDesk',
        if (home.isNotEmpty)
          '$home/Applications/RustDesk.app/Contents/MacOS/RustDesk',
      ]);
    }

    final cached = _cachedExePath;
    if (cached != null) list.insert(0, cached);

    for (final path in list.toSet()) {
      try {
        if (File(path).existsSync()) {
          _cachedExePath = path;
          return path;
        }
      } catch (_) {}
    }

    try {
      final finder = PlatformEnv.isWindows ? 'where.exe' : 'which';
      final r = await Process.run(finder, <String>['rustdesk']);
      if (r.exitCode == 0) {
        final first =
            ((r.stdout as String?) ?? '').split(RegExp(r'\r?\n')).first.trim();
        if (first.isNotEmpty) {
          _cachedExePath = first;
          return first;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<RustDeskLaunchResult> connect({
    required String address,
    required int port,
    String password = '',
    String rustdeskCustomPath = '',
    bool autoCopyPasswordOnAndroid = true,
  }) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      return const RustDeskLaunchResult(success: false, message: '目标地址为空，无法连接');
    }
    final target = buildRustDeskTarget(trimmed, port);

    if (PlatformEnv.isAndroid) {
      final hasPwd = password.isNotEmpty;
      if (hasPwd && autoCopyPasswordOnAndroid) {
        await Clipboard.setData(ClipboardData(text: password));
      }
      final res = await PlatformBridge.launchRustDeskAndroid(target: target);
      final launched = (res['launched'] as bool?) ?? false;
      final installed = (res['packageInstalled'] as bool?) ?? true;
      if (!installed) {
        return const RustDeskLaunchResult(
          success: false,
          needsInstall: true,
          message: '本机未安装 RustDesk 安卓版（com.carriez.flutter_hbb），请先安装后重试。',
        );
      }
      if (launched) {
        var msg = (res['message'] as String?) ?? '';
        if (msg.isEmpty) msg = '已唤起 RustDesk 连接 $target';
        if (hasPwd && autoCopyPasswordOnAndroid) msg += '（固定密码已复制到剪贴板）';
        return RustDeskLaunchResult(success: true, message: msg);
      }
      return RustDeskLaunchResult(
        success: false,
        message: (res['message'] as String?) ??
            '唤起 RustDesk 失败，请手动打开 RustDesk 输入 $target',
      );
    }

    if (PlatformEnv.isDesktopNative) {
      final exe = await findExecutable(rustdeskCustomPath);
      if (exe != null) {
        try {
          final args = <String>['--connect', target];
          if (password.trim().isNotEmpty) {
            args.addAll(<String>['--password', password]);
          }
          await Process.start(exe, args, mode: ProcessStartMode.detached);
          return RustDeskLaunchResult(
            success: true,
            message: password.trim().isNotEmpty
                ? '正在进入桌面：$trimmed（已携带固定密码）'
                : '正在打开远程桌面窗口：$trimmed',
          );
        } catch (e) {
          _cachedExePath = null;
          return RustDeskLaunchResult(
            success: false,
            message: '启动 RustDesk 失败：$e',
          );
        }
      }

      // URL Scheme 兜底
      final uri = 'rustdesk://connection/new/$target';
      try {
        if (PlatformEnv.isMacOS) {
          final r = await Process.run('open', <String>[uri]);
          if (r.exitCode == 0) {
            return RustDeskLaunchResult(
              success: true,
              message: '已通过协议链接唤起 RustDesk：$target',
            );
          }
        } else if (PlatformEnv.isWindows) {
          await Process.start(
              'rundll32',
              <String>[
                'url.dll,FileProtocolHandler',
                uri,
              ],
              mode: ProcessStartMode.detached);
          return RustDeskLaunchResult(
            success: true,
            message: '已尝试通过协议唤起 RustDesk；若无响应请在「设置」指定 rustdesk.exe 路径',
          );
        }
      } catch (_) {}

      return const RustDeskLaunchResult(
        success: false,
        needsInstall: true,
        message: '未找到 RustDesk 客户端。请先安装 RustDesk，或在「设置 → RustDesk 客户端路径」中指定。',
      );
    }

    return const RustDeskLaunchResult(success: false, message: '当前平台暂不支持');
  }

  Future<bool> openRustDeskMainApp({String customPath = ''}) async {
    if (PlatformEnv.isWeb) return true;
    if (PlatformEnv.isAndroid) return PlatformBridge.openApp(androidPackage);
    final exe = await findExecutable(customPath);
    if (exe != null) {
      await Process.start(
        exe,
        const <String>[],
        mode: ProcessStartMode.detached,
      );
      return true;
    }
    if (PlatformEnv.isMacOS) {
      final r = await Process.run('open', <String>['-a', 'RustDesk']);
      return r.exitCode == 0;
    }
    return false;
  }

  /// 桌面端弹出系统文件选择框选壁纸（Windows PowerShell OpenFileDialog / macOS osascript）。
  Future<String?> pickWallpaperFile() async {
    if (PlatformEnv.isWeb) return null;
    try {
      if (PlatformEnv.isWindows) {
        final script =
            "Add-Type -AssemblyName System.Windows.Forms; \$d = New-Object System.Windows.Forms.OpenFileDialog; \$d.Filter = '图片文件 (*.jpg;*.jpeg;*.png;*.bmp;*.webp)|*.jpg;*.jpeg;*.png;*.bmp;*.webp|所有文件 (*.*)|*.*'; if (\$d.ShowDialog() -eq 'OK') { Write-Output \$d.FileName }";
        final r = await Process.run(
                'powershell',
                <String>[
                  '-NoProfile',
                  '-STA',
                  '-Command',
                  script,
                ],
                stdoutEncoding: utf8)
            .timeout(const Duration(minutes: 2));
        final out = ((r.stdout as String?) ?? '').trim();
        if (r.exitCode == 0 && out.isNotEmpty) return out;
        return null;
      }
      if (PlatformEnv.isMacOS) {
        final r = await Process.run(
                'osascript',
                <String>[
                  '-e',
                  'POSIX path of (choose file of type {"public.image"} with prompt "选择壁纸图片")',
                ],
                stdoutEncoding: utf8)
            .timeout(const Duration(minutes: 2));
        final out = ((r.stdout as String?) ?? '').trim();
        if (r.exitCode == 0 && out.isNotEmpty) return out;
      }
    } catch (_) {}
    return null;
  }
}
