import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../core/app_config.dart';

/// 一帧已编码图像（JPEG 或 PNG 字节，主控端用引擎解码器自动识别）。
class CapturedFrame {
  final int width;
  final int height;
  final Uint8List bytes;

  const CapturedFrame({
    required this.width,
    required this.height,
    required this.bytes,
  });
}

/// 抽象抓屏与输入注入后端，便于测试与 Web 演示替换实现。
abstract class HanLinkCaptureBackend {
  Future<bool> isCaptureSupported();
  Future<Map<String, dynamic>> requestScreenPermission();
  Future<bool> startCapture();
  Future<bool> stopCapture();
  Future<CapturedFrame?> captureFrame(int quality);

  Future<bool> mouseMove(double nx, double ny);
  Future<bool> mouseButton(int button, bool down);
  Future<bool> mouseScroll(double dx, double dy);
  Future<bool> keyEvent(
    String key,
    bool down, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
    bool meta = false,
  });
  Future<bool> textInput(String text);

  Future<bool> openScreenSettings();
  Future<bool> openAccessibilitySettings();
  Future<bool> isAccessibilityEnabled();
}

/// 真实原生通道抓屏实现，通道名 `io.hanlink.app/stream`。
class MethodChannelCaptureBackend implements HanLinkCaptureBackend {
  static const MethodChannel _channel = MethodChannel('io.hanlink.app/stream');

  Future<dynamic> _invokeSafe(String method,
      [Map<String, dynamic>? args]) async {
    if (PlatformEnv.isWeb) return null;
    try {
      return await _channel.invokeMethod<dynamic>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      if (e.code == 'NO_FRAME' || e.code == 'BUSY') return null;
      rethrow;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> isCaptureSupported() async {
    final res = await _invokeSafe('isCaptureSupported');
    return res == true;
  }

  @override
  Future<Map<String, dynamic>> requestScreenPermission() async {
    final res = await _invokeSafe('requestScreenPermission');
    if (res is Map) {
      final m = Map<String, dynamic>.from(res);
      return <String, dynamic>{
        'granted': m['granted'] == true,
        'message': (m['message'] as String?) ?? '',
      };
    }
    return <String, dynamic>{
      'granted': false,
      'message': '当前环境不支持抓屏或原生通道未就绪',
    };
  }

  @override
  Future<bool> startCapture() async {
    final res = await _invokeSafe('startCapture');
    return res == true;
  }

  @override
  Future<bool> stopCapture() async {
    final res = await _invokeSafe('stopCapture');
    return res != false;
  }

  @override
  Future<CapturedFrame?> captureFrame(int quality) async {
    final res = await _invokeSafe(
      'captureFrame',
      <String, dynamic>{'quality': quality.clamp(10, 98)},
    );
    if (res is! Map) return null;
    try {
      final w = (res['width'] as num).toInt();
      final h = (res['height'] as num).toInt();
      final rawBytes = res['jpeg'];
      final bytes = rawBytes is Uint8List
          ? rawBytes
          : Uint8List.fromList((rawBytes as List).cast<int>());
      if (bytes.isEmpty || w <= 0 || h <= 0) return null;
      return CapturedFrame(width: w, height: h, bytes: bytes);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> mouseMove(double nx, double ny) async {
    final res = await _invokeSafe(
      'mouseMove',
      <String, dynamic>{
        'nx': nx.clamp(0.0, 1.0),
        'ny': ny.clamp(0.0, 1.0),
      },
    );
    return res == true;
  }

  @override
  Future<bool> mouseButton(int button, bool down) async {
    final res = await _invokeSafe(
      'mouseButton',
      <String, dynamic>{'button': button, 'down': down},
    );
    return res == true;
  }

  @override
  Future<bool> mouseScroll(double dx, double dy) async {
    final res = await _invokeSafe(
      'mouseScroll',
      <String, dynamic>{'dx': dx, 'dy': dy},
    );
    return res == true;
  }

  @override
  Future<bool> keyEvent(
    String key,
    bool down, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
    bool meta = false,
  }) async {
    final res = await _invokeSafe(
      'keyEvent',
      <String, dynamic>{
        'key': key,
        'down': down,
        'ctrl': ctrl,
        'alt': alt,
        'shift': shift,
        'meta': meta,
      },
    );
    return res == true;
  }

  @override
  Future<bool> textInput(String text) async {
    final res = await _invokeSafe(
      'textInput',
      <String, dynamic>{'text': text},
    );
    return res == true;
  }

  @override
  Future<bool> openScreenSettings() async {
    return (await _invokeSafe('openScreenSettings')) == true;
  }

  @override
  Future<bool> openAccessibilitySettings() async {
    return (await _invokeSafe('openAccessibilitySettings')) == true;
  }

  @override
  Future<bool> isAccessibilityEnabled() async {
    return (await _invokeSafe('isAccessibilityEnabled')) == true;
  }
}

/// 自研演示后端：在内存中绘制一块模拟桌面并实时编码成图像帧。
/// 用于 Web 预览、Widget 测试以及无抓屏权限环境下的联调展示。
/// 支持模拟鼠标位置、点击波纹、键盘退格与文本输入回显。
class DemoCaptureBackend implements HanLinkCaptureBackend {
  final Size demoSize;
  int _frameSeq = 0;
  double _cursorNx = 0.55;
  double _cursorNy = 0.45;
  int _lastClickMs = 0;
  String _typedText = 'HanLink Self-Built Desktop';
  bool _running = true;

  DemoCaptureBackend({this.demoSize = const Size(960, 540)});

  @override
  Future<bool> isCaptureSupported() async => true;

  @override
  Future<Map<String, dynamic>> requestScreenPermission() async {
    return <String, dynamic>{'granted': true, 'message': 'ok'};
  }

  @override
  Future<bool> startCapture() async {
    _running = true;
    return true;
  }

  @override
  Future<bool> stopCapture() async {
    _running = false;
    return true;
  }

  @override
  Future<CapturedFrame?> captureFrame(int quality) async {
    if (!_running) return null;
    _frameSeq++;
    final w = demoSize.width.round();
    final h = demoSize.height.round();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // 背景渐变壁纸
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, 0),
        Offset(w.toDouble(), h.toDouble()),
        const <Color>[Color(0xFF1E3A8A), Color(0xFF2563EB), Color(0xFF38BDF8)],
      );
    canvas.drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), bgPaint);

    // 网格装饰
    final gridPaint = Paint()
      ..color = const Color(0x14FFFFFF)
      ..strokeWidth = 1;
    for (double gx = 0; gx < w; gx += 48) {
      canvas.drawLine(Offset(gx, 0), Offset(gx, h.toDouble()), gridPaint);
    }
    for (double gy = 0; gy < h; gy += 48) {
      canvas.drawLine(Offset(0, gy), Offset(w.toDouble(), gy), gridPaint);
    }

    // 模拟桌面窗口
    final winRect = Rect.fromLTWH(w * 0.12, h * 0.14, w * 0.76, h * 0.66);
    canvas.drawRRect(
      RRect.fromRectAndRadius(winRect, const Radius.circular(14)),
      Paint()..color = const Color(0xFFF8FAFC),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(winRect.left, winRect.top, winRect.width, 34),
        topLeft: const Radius.circular(14),
        topRight: const Radius.circular(14),
      ),
      Paint()..color = const Color(0xFFE2E8F0),
    );

    _paintText(
      canvas,
      'HanLink 自研内嵌直连桌面',
      Offset(winRect.left + 16, winRect.top + 8),
      fontSize: 14,
      color: const Color(0xFF1E293B),
      bold: true,
    );
    _paintText(
      canvas,
      'Frame #$_frameSeq   ·   Quality $quality   ·   Stream Port 45900',
      Offset(winRect.left + 22, winRect.top + 54),
      fontSize: 16,
      color: const Color(0xFF1D4ED8),
      bold: true,
    );

    // 模拟输入框
    final inputRect = Rect.fromLTWH(
      winRect.left + 20,
      winRect.top + 96,
      winRect.width - 40,
      44,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(inputRect, const Radius.circular(8)),
      Paint()..color = const Color(0xFFEFF6FF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(inputRect, const Radius.circular(8)),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF60A5FA)
        ..strokeWidth = 1.6,
    );
    final shown = _typedText.length > 38
        ? '...${_typedText.substring(_typedText.length - 35)}'
        : _typedText;
    _paintText(
      canvas,
      shown,
      Offset(inputRect.left + 12, inputRect.top + 12),
      fontSize: 15,
      color: const Color(0xFF0F172A),
    );

    // 模拟任务栏
    canvas.drawRect(
      Rect.fromLTWH(0, h - 32.0, w.toDouble(), 32),
      Paint()..color = const Color(0xE60F172A),
    );
    _paintText(
      canvas,
      'Tailscale Direct  ·  100.x.x.x  ·  Port 45900',
      Offset(16, h - 23.0),
      fontSize: 12,
      color: const Color(0xFF93C5FD),
    );

    // 模拟鼠标指针与点击波纹
    final cx = _cursorNx * w;
    final cy = _cursorNy * h;
    final sinceClick = DateTime.now().millisecondsSinceEpoch - _lastClickMs;
    if (sinceClick < 500) {
      final progress = sinceClick / 500.0;
      canvas.drawCircle(
        Offset(cx, cy),
        8 + progress * 26,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color =
              Color.fromRGBO(255, 190, 60, (1 - progress).clamp(0.0, 1.0)),
      );
    }
    canvas.drawCircle(
        Offset(cx, cy), 8, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(
      Offset(cx, cy),
      8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFF1D4ED8),
    );

    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final pngBytes = byteData == null
        ? Uint8List(0)
        : Uint8List.fromList(
            byteData.buffer.asUint8List(
              byteData.offsetInBytes,
              byteData.lengthInBytes,
            ),
          );
    image.dispose();
    picture.dispose();

    return CapturedFrame(width: w, height: h, bytes: pngBytes);
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset offset, {
    required double fontSize,
    required Color color,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: math.max(40, demoSize.width));
    tp.paint(canvas, offset);
    tp.dispose();
  }

  @override
  Future<bool> mouseMove(double nx, double ny) async {
    _cursorNx = nx.clamp(0.0, 1.0);
    _cursorNy = ny.clamp(0.0, 1.0);
    return true;
  }

  @override
  Future<bool> mouseButton(int button, bool down) async {
    if (button == 0 && !down) {
      _lastClickMs = DateTime.now().millisecondsSinceEpoch;
    }
    return true;
  }

  @override
  Future<bool> mouseScroll(double dx, double dy) async => true;

  @override
  Future<bool> keyEvent(
    String key,
    bool down, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
    bool meta = false,
  }) async {
    if (!down) return true;
    if (key == 'Backspace') {
      if (_typedText.isNotEmpty) {
        _typedText = _typedText.substring(0, _typedText.length - 1);
      }
    } else if (key == 'Enter') {
      _typedText = '${_typedText.split('\n').first} ';
    }
    return true;
  }

  @override
  Future<bool> textInput(String text) async {
    if (_typedText.endsWith('  ')) {
      _typedText = _typedText.substring(0, _typedText.length - 2);
    }
    if (_typedText.startsWith('HanLink Self-Built')) {
      _typedText = text;
    } else {
      _typedText = '$_typedText$text';
    }
    if (_typedText.length > 120) {
      _typedText = _typedText.substring(_typedText.length - 120);
    }
    return true;
  }

  @override
  Future<bool> openScreenSettings() async => true;

  @override
  Future<bool> openAccessibilitySettings() async => true;

  @override
  Future<bool> isAccessibilityEnabled() async => true;
}
