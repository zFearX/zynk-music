import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Crisp tilted stage/vocal microphone vector icon inspired by modern music
/// players (angled 45° head, tapered handle, collar ring, and subtle cord).
class StageMicIcon extends StatelessWidget {
  const StageMicIcon({
    super.key,
    this.size = 20,
    required this.color,
    this.filled = false,
  });

  final double size;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _StageMicPainter(color: color, filled: filled),
      ),
    );
  }
}

class _StageMicPainter extends CustomPainter {
  const _StageMicPainter({
    required this.color,
    required this.filled,
  });

  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.088).clamp(1.4, 2.4)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    canvas.save();
    // Tilt the vocal microphone 42 degrees like a classic singer mic
    canvas.translate(w * 0.50, h * 0.45);
    canvas.rotate(math.pi / 4.2);

    // 1. Round microphone mesh head
    final headRadius = w * 0.215;
    final headCenter = Offset(0, -h * 0.21);
    if (filled) {
      canvas.drawCircle(headCenter, headRadius, fillPaint);
    } else {
      canvas.drawCircle(headCenter, headRadius, strokePaint);
    }

    // Diagonal/horizontal mesh ring line across head
    final ringPaint = Paint()
      ..color = filled ? const Color(0xFF0B0D12) : color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.068).clamp(1.1, 1.9)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(-headRadius * 0.92, headCenter.dy + headRadius * 0.16),
      Offset(headRadius * 0.92, headCenter.dy + headRadius * 0.16),
      ringPaint,
    );

    // 2. Tapered vocal mic handle
    final topY = headCenter.dy + headRadius * 0.78;
    final botY = h * 0.34;
    final topHalfW = w * 0.135;
    final botHalfW = w * 0.075;

    final handlePath = Path()
      ..moveTo(-topHalfW, topY)
      ..lineTo(topHalfW, topY)
      ..lineTo(botHalfW, botY)
      ..quadraticBezierTo(0, botY + h * 0.06, -botHalfW, botY)
      ..close();

    if (filled) {
      canvas.drawPath(handlePath, fillPaint);
      // Small power switch cutout on handle
      final switchPaint = Paint()
        ..color = const Color(0xFF0B0D12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.07).clamp(1.1, 1.8)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(0, topY + h * 0.09),
        Offset(0, topY + h * 0.18),
        switchPaint,
      );
    } else {
      canvas.drawPath(handlePath, strokePaint);
    }

    canvas.restore();

    // 3. Subtle curved cable flowing from bottom-left of handle
    final cordPath = Path()
      ..moveTo(w * 0.28, h * 0.70)
      ..cubicTo(
        w * 0.14,
        h * 0.85,
        w * 0.38,
        h * 0.92,
        w * 0.54,
        h * 0.82,
      )
      ..quadraticBezierTo(w * 0.67, h * 0.74, w * 0.74, h * 0.89);

    canvas.drawPath(cordPath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _StageMicPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.filled != filled;
  }
}
