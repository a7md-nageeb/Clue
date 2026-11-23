import 'package:flutter/material.dart';

class ButtonInsetShadowPainter extends CustomPainter {
  const ButtonInsetShadowPainter({
    this.borderRadius = 200,
    this.highlightOpacity = 0.6,
  });

  final double borderRadius;
  final double highlightOpacity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(borderRadius));

    if (rrect.shortestSide <= 1) return;
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: highlightOpacity.clamp(0, 1)),
    );
  }

  @override
  bool shouldRepaint(covariant ButtonInsetShadowPainter oldDelegate) =>
      borderRadius != oldDelegate.borderRadius ||
      highlightOpacity != oldDelegate.highlightOpacity;
}
