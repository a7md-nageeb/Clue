import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'button_inset_shadow_painter.dart';

class PrimaryButtonSurface extends StatelessWidget {
  const PrimaryButtonSurface({super.key, this.color, this.borderRadius = 200});

  final Color? color;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final buttonColor = color ?? AppTheme.ocean300;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        color: buttonColor,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: CustomPaint(
        painter: ButtonInsetShadowPainter(borderRadius: borderRadius),
        child: const SizedBox.expand(),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 2,
            spreadRadius: 1,
            offset: Offset.zero,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: surface,
      ),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  final double? width;
  final double? height;
  final Color? color;
  final EdgeInsetsGeometry padding;

  const PrimaryButton({
    super.key,
    required this.onTap,
    required this.child,
    this.width,
    this.height,
    this.color,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    final buttonColor = color ?? AppTheme.ocean300;
    final buttonBody = SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: buttonColor,
          borderRadius: BorderRadius.circular(200),
        ),
        child: CustomPaint(
          painter: const ButtonInsetShadowPainter(),
          child: Padding(
            padding: padding,
            child: Center(child: child),
          ),
        ),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(200),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 2,
              spreadRadius: 1,
              offset: Offset.zero,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(200),
          child: buttonBody,
        ),
      ),
    );
  }
}

class DangerButton extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  final double? width;
  final double height;
  final EdgeInsetsGeometry padding;

  const DangerButton({
    super.key,
    required this.onTap,
    required this.child,
    this.width,
    this.height = 48,
    this.padding = const EdgeInsets.all(12),
  });

  @override
  Widget build(BuildContext context) {
    return PrimaryButton(
      onTap: onTap,
      width: width,
      height: height,
      color: AppTheme.coral, // Danger red color
      padding: padding,
      child: child,
    );
  }
}

class SecondaryButton extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;

  const SecondaryButton({
    super.key,
    required this.onTap,
    required this.child,
    this.width,
    this.height = 48,
    this.padding = const EdgeInsets.symmetric(horizontal: 12),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final buttonBody = ColoredBox(
      color: isDark ? AppTheme.darkCard : const Color(0xCCF5F5F7),
      child: CustomPaint(
        painter: ButtonInsetShadowPainter(
          highlightOpacity: isDark ? 0.15 : 0.6,
        ),
        child: Center(
          child: Padding(padding: padding, child: child),
        ),
      ),
    );

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(200),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 2,
              spreadRadius: 1,
              offset: Offset.zero,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(200),
          child: buttonBody,
        ),
      ),
    );
  }
}
