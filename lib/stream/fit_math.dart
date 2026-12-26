import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

/// HanLink 自研画面缩放模式。
enum RemoteFitMode {
  /// 适应窗口（默认）：保持宽高比，完整居中显示，绝不出界。
  fit,

  /// 拉伸铺满：填满整个视口（可能改变宽高比）。
  stretch,

  /// 原始 1:1：按图像逻辑像素大小显示，可拖动平移。
  original,
}

extension RemoteFitModeLabel on RemoteFitMode {
  String get label {
    switch (this) {
      case RemoteFitMode.fit:
        return '适应窗口';
      case RemoteFitMode.stretch:
        return '拉伸铺满';
      case RemoteFitMode.original:
        return '原始 1:1';
    }
  }
}

/// 计算远端画面在本地视口中的显示矩形，支持鼠标位置反算。
class RemoteFitMath {
  /// 返回远端图像绘制在本地视口坐标系下的矩形。
  static Rect contentRect(
    Size source,
    Size viewport, {
    RemoteFitMode mode = RemoteFitMode.fit,
    Offset panOffset = Offset.zero,
  }) {
    if (source.width <= 0 ||
        source.height <= 0 ||
        viewport.width <= 0 ||
        viewport.height <= 0) {
      return Rect.zero;
    }

    switch (mode) {
      case RemoteFitMode.stretch:
        return Offset.zero & viewport;
      case RemoteFitMode.fit:
        final scale = math.min(
          viewport.width / source.width,
          viewport.height / source.height,
        );
        final dw = source.width * scale;
        final dh = source.height * scale;
        return Rect.fromLTWH(
          (viewport.width - dw) / 2,
          (viewport.height - dh) / 2,
          dw,
          dh,
        );
      case RemoteFitMode.original:
        return Rect.fromLTWH(
          (viewport.width - source.width) / 2 + panOffset.dx,
          (viewport.height - source.height) / 2 + panOffset.dy,
          source.width,
          source.height,
        );
    }
  }

  /// 将本地视口中的点击/移动坐标 [local] 转换为远端图像归一化坐标（0.0~1.0）。
  ///
  /// 如果点击位置落在画面外的留白黑边上（非拉伸模式），返回 `null`，避免误点远端屏幕边缘。
  static Offset? toNormalized(
    Offset local,
    Size source,
    Size viewport, {
    RemoteFitMode mode = RemoteFitMode.fit,
    Offset panOffset = Offset.zero,
  }) {
    final rect = contentRect(
      source,
      viewport,
      mode: mode,
      panOffset: panOffset,
    );
    if (rect.width <= 0 || rect.height <= 0) return null;
    final inside = rect.contains(local);
    if (!inside) return null;
    final nx = ((local.dx - rect.left) / rect.width).clamp(0.0, 1.0);
    final ny = ((local.dy - rect.top) / rect.height).clamp(0.0, 1.0);
    return Offset(nx, ny);
  }
}
