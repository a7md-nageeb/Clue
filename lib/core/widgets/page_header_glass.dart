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
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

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
            color: const Color(0xFFC2C2C6).withValues(alpha: isDark ? 0.2 : 1),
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
