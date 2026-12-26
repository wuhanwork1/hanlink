import 'package:flutter/services.dart';

import '../core/app_config.dart';

/// 与 Android 原生 MainActivity 通信的桥接层（包名通道 io.hanlink.app/platform）。
class PlatformBridge {
  static const MethodChannel _channel = MethodChannel(
    'io.hanlink.app/platform',
  );

  static Future<bool> isPackageInstalled(String packageName) async {
    if (PlatformEnv.isWeb) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'isPackageInstalled',
        <String, dynamic>{'packageName': packageName},
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openApp(String packageName) async {
    if (PlatformEnv.isWeb) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'openApp',
        <String, dynamic>{'packageName': packageName},
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUrl(String url) async {
    if (PlatformEnv.isWeb) return false;
    try {
      final res = await _channel.invokeMethod<bool>(
        'openUrl',
        <String, dynamic>{'url': url},
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> launchRustDeskAndroid({
    required String target,
  }) async {
    if (PlatformEnv.isWeb) {
      return <String, dynamic>{
        'launched': true,
        'packageInstalled': true,
        'message': '预览模式：已模拟唤起 Android RustDesk',
      };
    }
    try {
      final dynamic raw = await _channel.invokeMethod<dynamic>(
        'launchRustDesk',
        <String, dynamic>{'target': target},
      );
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return <String, dynamic>{
        'launched': true,
        'packageInstalled': true,
        'message': '已发送启动请求',
      };
    } on PlatformException catch (e) {
      return <String, dynamic>{
        'launched': false,
        'packageInstalled': e.code != 'NOT_INSTALLED',
        'message': e.message ?? '唤起 RustDesk 失败',
      };
    } on MissingPluginException {
      return <String, dynamic>{
        'launched': false,
        'packageInstalled': true,
        'message': '原生唤起通道未注册',
      };
    }
  }
}
