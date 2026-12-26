import 'package:flutter/material.dart';

/// HanLink 品牌 Logo：蓝白渐变圆角方块 + 白色 H 连结构型。
class HanLinkLogo extends StatelessWidget {
  final double size;

  const HanLinkLogo({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LogoPainter(),
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(w * 0.26),
    );

    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF3A78FF), Color(0xFF1F56E3)],
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    // 内圈高光细边
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.02).clamp(0.6, 2.0)
      ..color = Colors.white.withAlpha(50);
    canvas.drawRRect(rrect.deflate(w * 0.02), borderPaint);

    // 白色 H 形链路标志
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.095
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;

    canvas.drawLine(
        Offset(w * 0.29, h * 0.25), Offset(w * 0.29, h * 0.75), stroke);
    canvas.drawLine(
        Offset(w * 0.71, h * 0.25), Offset(w * 0.71, h * 0.75), stroke);

    // 中间桥接（两端带圆点的连接桥）
    final bridgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.085
      ..strokeCap = StrokeCap.round
      ..color = Colors.white;
    canvas.drawLine(
        Offset(w * 0.29, h * 0.5), Offset(w * 0.71, h * 0.5), bridgePaint);

    final dotPaint = Paint()..color = const Color(0xFF2E6BFF);
    canvas.drawCircle(Offset(w * 0.5, h * 0.5), w * 0.045, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
