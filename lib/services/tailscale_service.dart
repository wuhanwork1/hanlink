import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/app_config.dart';
import '../models/tail_device.dart';
import 'platform_bridge.dart';
import 'tailscale_parser.dart';

/// Tailscale 本机状态读取（CLI + LocalAPI）、链路 ping、TCP 端口检测与外部跳转。
class TailscaleService {
  String? _cachedCliPath;

  List<String> _cliCandidates() {
    final candidates = <String>[];
    if (PlatformEnv.isWindows) {
      final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
      final pfx86 = Platform.environment['ProgramFiles(x86)'] ??
          r'C:\Program Files (x86)';
      final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';
      candidates.add('tailscale.exe');
      candidates.add('tailscale');
      candidates.add('$pf\\Tailscale\\tailscale.exe');
      candidates.add('$pfx86\\Tailscale\\tailscale.exe');
      if (localAppData.isNotEmpty) {
        candidates.add('$localAppData\\Tailscale\\tailscale.exe');
      }
    } else if (PlatformEnv.isMacOS) {
      candidates.addAll(const <String>[
        'tailscale',
        '/usr/local/bin/tailscale',
        '/opt/homebrew/bin/tailscale',
        '/Applications/Tailscale.app/Contents/MacOS/Tailscale',
      ]);
    } else {
      candidates.addAll(const <String>[
        'tailscale',
        '/usr/bin/tailscale',
        '/usr/local/bin/tailscale',
      ]);
    }

    final cached = _cachedCliPath;
    if (cached != null && cached.isNotEmpty) {
      return <String>[cached, ...candidates.where((c) => c != cached)];
    }
    return candidates;
  }

  Future<TailscaleStatus> fetchStatus() async {
    if (PlatformEnv.isWeb) return TailscaleStatus.unreachable(const <String>[]);
    final diagnostics = <String>[];
    if (PlatformEnv.isDesktopNative) {
      final cliResult = await _tryCliStatus(diagnostics);
      if (cliResult != null) return cliResult;
      final apiResult = await _tryLocalApi(diagnostics);
      if (apiResult != null) return apiResult;
    } else {
      final apiResult = await _tryLocalApi(diagnostics);
      if (apiResult != null) return apiResult;
    }
    return TailscaleStatus.unreachable(diagnostics);
  }

  Future<TailscaleStatus?> _tryCliStatus(List<String> diagnostics) async {
    final candidates = _cliCandidates();
    final notes = <String>[];

    for (final exe in candidates) {
      try {
        final r = await Process.run(
          exe,
          const <String>['status', '--json'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ).timeout(const Duration(seconds: 6));

        final out = (r.stdout as String?) ?? '';
        final err = (r.stderr as String?) ?? '';
        if (r.exitCode == 0 && out.trim().isNotEmpty) {
          try {
            final status = parseTailscaleStatusJson('cli', out);
            _cachedCliPath = exe;
            return status;
          } on FormatException catch (e) {
            notes.add('解析 $exe 输出失败：${e.message}');
          }
        } else {
          final firstErr = err.trim().split(RegExp(r'\r?\n')).first;
          notes.add(
            '`$exe status` 返回：${firstErr.isEmpty ? '退出码 ${r.exitCode}' : firstErr}',
          );
        }
      } on TimeoutException {
        notes.add('`$exe status` 超时');
      } on ProcessException catch (e) {
        notes.add('无法执行 $exe：${e.message}');
      } catch (e) {
        notes.add('执行 $exe 异常：$e');
      }
    }

    diagnostics.addAll(notes.toSet().take(3));
    return null;
  }

  Future<TailscaleStatus?> _tryLocalApi(List<String> diagnostics) async {
    final uri = Uri.parse('http://100.100.100.100/localapi/v0/status');
    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 2500)
      ..idleTimeout = const Duration(seconds: 2);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 3));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 3));
      final body = await utf8.decoder
          .bind(resp)
          .join()
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200) {
        return parseTailscaleStatusJson('localapi', body);
      }
      diagnostics.add('LocalAPI 返回 HTTP ${resp.statusCode}');
    } on TimeoutException {
      diagnostics.add('连接 100.100.100.100 超时（Tailscale 可能未开启连接）');
    } on SocketException catch (e) {
      diagnostics.add('LocalAPI 不可达：${e.osError?.message ?? e.message}');
    } catch (e) {
      diagnostics.add('LocalAPI 异常：$e');
    } finally {
      client.close(force: true);
    }
    return null;
  }

  Future<String?> _resolveWorkingCli() async {
    if (PlatformEnv.isWeb) return null;
    if (_cachedCliPath != null) return _cachedCliPath;
    for (final exe in _cliCandidates()) {
      try {
        final r = await Process.run(
          exe,
          const <String>['version'],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ).timeout(const Duration(seconds: 3));
        if (r.exitCode == 0) {
          _cachedCliPath = exe;
          return exe;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<TailscalePingResult> tailscalePing(String address) async {
    if (!PlatformEnv.isDesktopNative) {
      return const TailscalePingResult(
        success: false,
        reachedDirect: false,
        reachedRelay: false,
        summary: '链路 ping 仅支持桌面端，移动端可直接使用端口检测',
        rawOutput: '',
      );
    }
    final exe = await _resolveWorkingCli();
    if (exe == null) {
      return const TailscalePingResult(
        success: false,
        reachedDirect: false,
        reachedRelay: false,
        summary: '未找到 tailscale 命令行，无法执行链路 ping',
        rawOutput: '',
      );
    }
    try {
      final r = await Process.run(
        exe,
        <String>['ping', '--c=3', address],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(
        const Duration(seconds: 15),
        onTimeout: () => ProcessResult(0, 124, '', '命令执行超时'),
      );
      return parseTailscalePingOutput(
        r.exitCode,
        (r.stdout as String?) ?? '',
        (r.stderr as String?) ?? '',
      );
    } catch (e) {
      return TailscalePingResult(
        success: false,
        reachedDirect: false,
        reachedRelay: false,
        summary: '执行 tailscale ping 失败：$e',
        rawOutput: '',
      );
    }
  }

  Future<PortCheckResult> checkTcpPort(String host, int port) async {
    final cleanHost = host.trim();
    if (cleanHost.isEmpty) {
      return const PortCheckResult(
        reachable: false,
        elapsedMs: 0,
        message: '目标地址为空',
      );
    }
    if (PlatformEnv.isWeb) {
      return PortCheckResult(
        reachable: true,
        elapsedMs: 15,
        message: '端口 $port 可达（模拟 15 ms）',
      );
    }

    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        cleanHost,
        port,
        timeout: const Duration(seconds: 4),
      );
      socket.destroy();
      sw.stop();
      return PortCheckResult(
        reachable: true,
        elapsedMs: sw.elapsedMilliseconds,
        message: '端口 $port 可达（${sw.elapsedMilliseconds} ms）',
      );
    } on TimeoutException {
      sw.stop();
      return PortCheckResult(
        reachable: false,
        elapsedMs: sw.elapsedMilliseconds,
        message: '连接 $port 超时：对方离线、未开启直接 IP 访问或被防火墙拦截',
      );
    } on SocketException catch (e) {
      sw.stop();
      return PortCheckResult(
        reachable: false,
        elapsedMs: sw.elapsedMilliseconds,
        message: '端口 $port 不可达：${e.osError?.message ?? e.message}',
      );
    }
  }

  Future<bool> openTailscaleApp() async {
    if (PlatformEnv.isWeb) return true;
    try {
      if (PlatformEnv.isAndroid) {
        return await PlatformBridge.openApp('com.tailscale.ipn');
      }
      if (PlatformEnv.isWindows) {
        final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
        final gui = '$pf\\Tailscale\\tailscale-ipn.exe';
        if (File(gui).existsSync()) {
          await Process.start(
            gui,
            const <String>[],
            mode: ProcessStartMode.detached,
          );
          return true;
        }
      }
      if (PlatformEnv.isMacOS) {
        final r = await Process.run('open', <String>['-a', 'Tailscale']);
        return r.exitCode == 0;
      }
    } catch (_) {}
    return false;
  }

  Future<void> openExternalUrl(String url) async {
    if (PlatformEnv.isWeb) return;
    try {
      if (PlatformEnv.isAndroid) {
        await PlatformBridge.openUrl(url);
        return;
      }
      if (PlatformEnv.isWindows) {
        await Process.start(
            'rundll32',
            <String>[
              'url.dll,FileProtocolHandler',
              url,
            ],
            mode: ProcessStartMode.detached);
        return;
      }
      if (PlatformEnv.isMacOS) {
        await Process.run('open', <String>[url]);
        return;
      }
      await Process.start(
          'xdg-open',
          <String>[
            url,
          ],
          mode: ProcessStartMode.detached);
    } catch (_) {}
  }

  /// 调用 RustDesk CLI 开启本机「直接 IP 访问」并设置端口（不动防火墙与密码）。
  Future<RustDeskLocalSetupResult> enableLocalDirectAccess(int port) async {
    if (!PlatformEnv.isDesktopNative) {
      return const RustDeskLocalSetupResult(
        success: false,
        message:
            '一键开启直连仅支持 Windows / macOS 桌面被控端，安卓请在 RustDesk「设置 → 共享屏幕」手动开启。',
      );
    }
    try {
      final exe = _findRustDeskBinary();
      if (exe == null) {
        return const RustDeskLocalSetupResult(
          success: false,
          message: '未找到本机 RustDesk 客户端，请先安装并打开一次 RustDesk。',
        );
      }
      final r1 = await Process.run(
        exe,
        <String>['--option', 'direct-server', 'Y'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 10));
      final r2 = await Process.run(
        exe,
        <String>['--option', 'direct-access-port', '$port'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 10));
      final r3 = await Process.run(
        exe,
        const <String>['--option', 'direct-server'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 10));

      final val = ((r3.stdout as String?) ?? '').trim();
      final ok =
          r1.exitCode == 0 && r2.exitCode == 0 && (val == 'Y' || val.isEmpty);
      return RustDeskLocalSetupResult(
        success: ok,
        message: ok
            ? '已向 RustDesk 发送开启「直接 IP 访问」（端口 $port）指令。若弹窗提示需授权，请在 RustDesk「设置 → 安全」中确认勾选。'
            : '已尝试写入配置（当前 direct-server 返回：$val）。请打开 RustDesk → 设置 → 安全 → 解锁 → 手动勾选「启用直接 IP 访问」。',
      );
    } catch (e) {
      return RustDeskLocalSetupResult(
        success: false,
        message: '自动开启时遇到问题：$e。请打开 RustDesk「设置 → 安全」手动开启。',
      );
    }
  }

  String? _findRustDeskBinary() {
    final candidates = <String>[];
    if (PlatformEnv.isWindows) {
      final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
      final pfx86 = Platform.environment['ProgramFiles(x86)'] ??
          r'C:\Program Files (x86)';
      final local = Platform.environment['LOCALAPPDATA'] ?? '';
      candidates.addAll(<String>[
        '$pf\\RustDesk\\rustdesk.exe',
        '$pfx86\\RustDesk\\rustdesk.exe',
        if (local.isNotEmpty) '$local\\rustdesk\\rustdesk.exe',
      ]);
    } else if (PlatformEnv.isMacOS) {
      candidates.addAll(const <String>[
        '/Applications/RustDesk.app/Contents/MacOS/RustDesk',
      ]);
    } else {
      candidates.add('/usr/bin/rustdesk');
    }
    for (final c in candidates) {
      try {
        if (File(c).existsSync()) return c;
      } catch (_) {}
    }
    return null;
  }

  Future<void> copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }
}

class RustDeskLocalSetupResult {
  final bool success;
  final String message;
  const RustDeskLocalSetupResult({
    required this.success,
    required this.message,
  });
}
