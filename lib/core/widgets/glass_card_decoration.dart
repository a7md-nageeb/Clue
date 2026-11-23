import 'package:flutter/material.dart';

/// Frosted card fill. The edge is a stroke so a list of cards does not
/// redraw a backdrop blur on every frame.
class GlassCardDecoration extends Decoration {
  const GlassCardDecoration({
    required this.isDark,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.color,
    this.edgeColor,
    this.border,
  });

  final bool isDark;
  final BorderRadius borderRadius;
  final Color? color;
  final Color? edgeColor;
  final BoxBorder? border;

  @override
  EdgeInsetsGeometry get padding => border?.dimensions ?? EdgeInsets.zero;

  @override
  Path getClipPath(Rect rect, TextDirection? textDirection) =>
      Path()..addRRect(borderRadius.toRRect(rect));

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _GlassCardPainter(this, onChanged);
}

class _GlassCardPainter extends BoxPainter {
  _GlassCardPainter(this.decoration, super.onChanged);

  final GlassCardDecoration decoration;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final rect = offset & size;
    final shape = decoration.borderRadius.toRRect(rect);
    final isDark = decoration.isDark;
    canvas.drawRRect(
      shape,
      Paint()
        ..color =
            decoration.color ??
            Colors.white.withValues(alpha: isDark ? 0.08 : 0.72),
    );
    if (shape.shortestSide > 1.2) {
      canvas.drawRRect(
        shape.deflate(0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color =
              decoration.edgeColor ??
              Colors.white.withValues(alpha: isDark ? 0.16 : 0.9),
      );
    }
    decoration.border?.paint(
      canvas,
      rect,
      borderRadius: decoration.borderRadius,
    );
  }
}
