import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Matches the home page's pinned header surface.
class PageHeaderGlass extends StatelessWidget {
  const PageHeaderGlass({
    super.key,
    required this.child,
    required this.padding,
    this.borderOpacity = 1,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderOpacity;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isAndroid
              ? [
                  isDark ? AppTheme.darkSurface : Colors.white,
                  isDark ? AppTheme.darkSurface : AppTheme.charcoal50,
                  isDark ? AppTheme.darkSurface : AppTheme.charcoal50,
                ]
              : [
                  (isDark ? Colors.black : Colors.white).withValues(alpha: 0.8),
                  (isDark ? Colors.black : AppTheme.charcoal50).withValues(
                    alpha: 0,
                  ),
                ],
          stops: isAndroid ? const [0, 0.62, 1] : const [0, 1],
        ),
        border: Border(
          bottom: BorderSide(
            color: const Color(
              0xFFC2C2C6,
            ).withValues(alpha: (isDark ? 0.2 : 1) * borderOpacity),
            width: 0.5,
          ),
        ),
      ),
      child: child,
    );
    return ClipRect(
      child: isAndroid
          ? surface
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: surface,
            ),
    );
  }
}

/// Pins [headerBuilder] over [child] and fades its border in as the list scrolls.
class ScrollingHeaderStack extends StatefulWidget {
  const ScrollingHeaderStack({
    super.key,
    required this.headerBuilder,
    required this.child,
  });

  final Widget Function(double borderOpacity) headerBuilder;
  final Widget child;

  @override
  State<ScrollingHeaderStack> createState() => _ScrollingHeaderStackState();
}

class _ScrollingHeaderStackState extends State<ScrollingHeaderStack> {
  final _borderOpacity = ValueNotifier<double>(0);

  @override
  void dispose() {
    _borderOpacity.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    final offset = notification.metrics.pixels;
    final raw = offset <= 0 ? 0.0 : (offset / 40).clamp(0.0, 1.0);
    final next = raw < 0.08 ? 0.0 : raw;
    if (next == _borderOpacity.value) return false;
    if ((next - _borderOpacity.value).abs() < 0.02 && next != 0 && next != 1) {
      return false;
    }
    _borderOpacity.value = next;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: Stack(
        children: [
          Positioned.fill(child: widget.child),
          Align(
            alignment: Alignment.topCenter,
            child: ValueListenableBuilder<double>(
              valueListenable: _borderOpacity,
              builder: (context, opacity, _) => widget.headerBuilder(opacity),
            ),
          ),
        ],
      ),
    );
  }
}
