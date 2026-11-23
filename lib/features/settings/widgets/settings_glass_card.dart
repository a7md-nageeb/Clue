import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/glass_card_decoration.dart';

class SettingsGlassCard extends StatelessWidget {
  const SettingsGlassCard({
    super.key,
    required this.isDark,
    required this.child,
    this.height,
  });

  final bool isDark;
  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final surface = Container(
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: GlassCardDecoration(
        isDark: isDark,
        borderRadius: BorderRadius.circular(16),
      ),
      child: child,
    );

    return Container(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        child: !kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? surface
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: surface,
              ),
      ),
    );
  }
}
