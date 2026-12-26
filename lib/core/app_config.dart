import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// 平台判断安全封装：所有 Platform 调用都先检查 kIsWeb，避免 Web 预览时抛 UnsupportedError。
class PlatformEnv {
  static bool get isWeb => kIsWeb;
  static bool get isWindows => !kIsWeb && Platform.isWindows;
  static bool get isMacOS => !kIsWeb && Platform.isMacOS;
  static bool get isLinux => !kIsWeb && Platform.isLinux;
  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isIOS => !kIsWeb && Platform.isIOS;

  static bool get isDesktopNative =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  static bool get isFlutterTest =>
      const bool.fromEnvironment('FLUTTER_TEST') ||
      (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

  /// Web 预览与测试模式下使用模拟后端数据，不执行本机进程或真实网络扫描。
  static bool get useMockBackend => kIsWeb || isFlutterTest;

  /// 桌面原生且非测试环境才允许操作 window_manager。
  static bool get canControlWindow => isDesktopNative && !isFlutterTest;

  static String? queryParam(String key) {
    if (!kIsWeb) return null;
    return Uri.base.queryParameters[key];
  }

  static String osLabel(String os) {
    switch (os.toLowerCase()) {
      case 'windows':
        return 'Windows';
      case 'macos':
      case 'darwin':
        return 'macOS';
      case 'linux':
        return 'Linux';
      case 'android':
        return 'Android';
      case 'ios':
        return 'iOS';
      default:
        return os.isEmpty ? '设备' : os;
    }
  }
}
