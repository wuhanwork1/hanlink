import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'app_config.dart';

/// 封装无边框窗口操作，在非桌面环境或测试/Web 下静默跳过。
class HanLinkWindow {
  static bool _inited = false;

  static const Color _windowBg = Color(0xFFF5F7FB);

  static Future<void> initIfNeeded() async {
    if (_inited || !PlatformEnv.canControlWindow) return;
    _inited = true;
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await windowManager.ensureInitialized();
      const options = WindowOptions(
        size: Size(1220, 800),
        minimumSize: Size(960, 640),
        center: true,
        backgroundColor: _windowBg,
        skipTaskbar: false,
        titleBarStyle: TitleBarStyle.hidden,
        title: 'HanLink',
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });
    } catch (_) {
      // 忽略窗口初始化失败，保证界面照常显示
    }
  }

  static Future<void> minimize() async {
    if (!PlatformEnv.canControlWindow) return;
    try {
      await windowManager.minimize();
    } catch (_) {}
  }

  static Future<void> toggleMaximize() async {
    if (!PlatformEnv.canControlWindow) return;
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  static Future<void> close() async {
    if (!PlatformEnv.canControlWindow) return;
    try {
      await windowManager.close();
    } catch (_) {}
  }

  static Future<bool> toggleFullScreen() async {
    if (!PlatformEnv.canControlWindow) return false;
    try {
      final cur = await windowManager.isFullScreen();
      await windowManager.setFullScreen(!cur);
      return !cur;
    } catch (_) {
      return false;
    }
  }

  static Future<void> startDragging() async {
    if (!PlatformEnv.canControlWindow) return;
    try {
      await windowManager.startDragging();
    } catch (_) {}
  }
}
