import 'dart:io' show File;

import 'package:flutter/material.dart';

import '../core/app_config.dart';

class WallpaperPresetInfo {
  final String name;
  final List<Color> bgColors;
  final List<Color> ribbonColors;

  const WallpaperPresetInfo({
    required this.name,
    required this.bgColors,
    required this.ribbonColors,
  });
}

/// 内置 6 款原创抽象壁纸（纯代码矢量绘制，模拟现代操作系统桌面壁纸质感）。
const List<WallpaperPresetInfo> kWallpaperPresets = <WallpaperPresetInfo>[
  WallpaperPresetInfo(
    name: '碧空蓝浪',
    bgColors: <Color>[Color(0xFF0B3B8C), Color(0xFF1E6BE6), Color(0xFF56B4F5)],
    ribbonColors: <Color>[
      Color(0xFF7DD3FC),
      Color(0xFF2563EB),
      Color(0xFFBFDBFE)
    ],
  ),
  WallpaperPresetInfo(
    name: '星黛紫霭',
    bgColors: <Color>[Color(0xFF3B0F70), Color(0xFF7C3AED), Color(0xFFD8B4FE)],
    ribbonColors: <Color>[
      Color(0xFFE9D5FF),
      Color(0xFFA855F7),
      Color(0xFF6D28D9)
    ],
  ),
  WallpaperPresetInfo(
    name: '青瓷海雾',
    bgColors: <Color>[Color(0xFF064E4A), Color(0xFF0D9488), Color(0xFF5EEAD4)],
    ribbonColors: <Color>[
      Color(0xFF99F6E4),
      Color(0xFF14B8A6),
      Color(0xFFCCFBF1)
    ],
  ),
  WallpaperPresetInfo(
    name: '落日暖霞',
    bgColors: <Color>[Color(0xFF7C2D12), Color(0xFFF97316), Color(0xFFFBBF24)],
    ribbonColors: <Color>[
      Color(0xFFFDE68A),
      Color(0xFFFB7185),
      Color(0xFFFFEDD5)
    ],
  ),
  WallpaperPresetInfo(
    name: '曜石灰蓝',
    bgColors: <Color>[Color(0xFF0B1120), Color(0xFF1E293B), Color(0xFF475569)],
    ribbonColors: <Color>[
      Color(0xFF64748B),
      Color(0xFF38BDF8),
      Color(0xFF1E293B)
    ],
  ),
  WallpaperPresetInfo(
    name: '森屿晨光',
    bgColors: <Color>[Color(0xFF14532D), Color(0xFF16A34A), Color(0xFF86EFAC)],
    ribbonColors: <Color>[
      Color(0xFFBBF7D0),
      Color(0xFF22C55E),
      Color(0xFFF0FDF4)
    ],
  ),
];

class WallpaperPreview extends StatelessWidget {
  final int presetIndex;
  final String imagePath;

  const WallpaperPreview({
    super.key,
    required this.presetIndex,
    this.imagePath = '',
  });

  @override
  Widget build(BuildContext context) {
    final idx = presetIndex.clamp(0, kWallpaperPresets.length - 1);
    final preset = kWallpaperPresets[idx];

    final Widget fallback = CustomPaint(
      painter: _WallpaperPainter(preset),
      size: Size.infinite,
    );

    if (!PlatformEnv.isWeb && imagePath.trim().isNotEmpty) {
      try {
        final file = File(imagePath.trim());
        return Image.file(
          file,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (context, error, stack) => fallback,
        );
      } catch (_) {
        return fallback;
      }
    }
    return fallback;
  }
}

class _WallpaperPainter extends CustomPainter {
  final WallpaperPresetInfo preset;

  _WallpaperPainter(this.preset);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fullRect = Offset.zero & size;

    // 1. 底色渐变
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: preset.bgColors,
        stops: const <double>[0.0, 0.55, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, bgPaint);

    // 2. 柔光圆斑（增加层次感）
    final glow1 = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          preset.ribbonColors[0].withAlpha(110),
          preset.ribbonColors[0].withAlpha(0),
        ],
      ).createShader(Rect.fromCircle(
          center: Offset(w * 0.78, h * 0.22), radius: w * 0.55));
    canvas.drawCircle(Offset(w * 0.78, h * 0.22), w * 0.55, glow1);

    // 3. 三层流动丝带
    _drawRibbon(
      canvas,
      size,
      baseY: 0.62,
      amp1: 0.24,
      amp2: -0.18,
      thickness: 0.34,
      colorA: preset.ribbonColors[1].withAlpha(150),
      colorB: preset.ribbonColors[0].withAlpha(90),
    );
    _drawRibbon(
      canvas,
      size,
      baseY: 0.78,
      amp1: -0.2,
      amp2: 0.14,
      thickness: 0.32,
      colorA: preset.ribbonColors[0].withAlpha(130),
      colorB: preset.ribbonColors[2].withAlpha(70),
    );
    _drawRibbon(
      canvas,
      size,
      baseY: 0.45,
      amp1: 0.15,
      amp2: 0.22,
      thickness: 0.2,
      colorA: preset.ribbonColors[2].withAlpha(55),
      colorB: preset.ribbonColors[1].withAlpha(35),
    );
  }

  void _drawRibbon(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double amp1,
    required double amp2,
    required double thickness,
    required Color colorA,
    required Color colorB,
  }) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(0, h * baseY)
      ..cubicTo(
        w * 0.3,
        h * (baseY - amp1),
        w * 0.62,
        h * (baseY + amp2),
        w,
        h * (baseY - amp1 * 0.5),
      )
      ..lineTo(w, h * (baseY - amp1 * 0.5 + thickness))
      ..cubicTo(
        w * 0.62,
        h * (baseY + amp2 + thickness),
        w * 0.3,
        h * (baseY - amp1 + thickness * 0.9),
        0,
        h * (baseY + thickness),
      )
      ..close();

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: <Color>[colorA, colorB],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WallpaperPainter oldDelegate) =>
      oldDelegate.preset != preset;
}
