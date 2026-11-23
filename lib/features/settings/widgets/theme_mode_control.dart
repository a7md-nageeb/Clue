import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/icon_assets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_buttons.dart';
import '../providers/settings_provider.dart';
import 'settings_glass_card.dart';

class ThemeModeControl extends ConsumerWidget {
  const ThemeModeControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : AppTheme.charcoal900;
    final mutedColor = isDark
        ? Colors.white.withValues(alpha: 0.5)
        : AppTheme.charcoal400;

    return SettingsGlassCard(
      isDark: isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SvgPicture.asset(
                IconAssets.getLinePath('palette'),
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(mutedColor, BlendMode.srcIn),
              ),
              const SizedBox(width: 12),
              Text(
                'Theme',
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              // Stack the options when larger text needs more room.
              final stacked =
                  constraints.maxWidth <
                  MediaQuery.textScalerOf(context).scale(16) * 18;
              final options = [
                for (final option in [
                  (mode: ThemeMode.system, label: 'System', icon: 'display'),
                  (mode: ThemeMode.light, label: 'Light', icon: 'sun'),
                  (mode: ThemeMode.dark, label: 'Dark', icon: 'moon'),
                ])
                  SizedBox(
                    width: stacked
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 16) / 3,
                    child: Semantics(
                      selected: mode == option.mode,
                      inMutuallyExclusiveGroup: true,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(200),
                        child: Stack(
                          children: [
                            if (mode == option.mode)
                              const Positioned.fill(
                                child: PrimaryButtonSurface(),
                              ),
                            TextButton(
                              onPressed: () => ref
                                  .read(themeModeProvider.notifier)
                                  .setThemeMode(option.mode),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(double.infinity, 64),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 12,
                                ),
                                foregroundColor: mode == option.mode
                                    ? Colors.white
                                    : textColor,
                                shape: const StadiumBorder(),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SvgPicture.asset(
                                    IconAssets.getLinePath(option.icon),
                                    width: 20,
                                    height: 20,
                                    colorFilter: ColorFilter.mode(
                                      mode == option.mode
                                          ? Colors.white
                                          : mutedColor,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    option.label,
                                    style: GoogleFonts.nunito(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ];
              return Wrap(spacing: 8, runSpacing: 8, children: options);
            },
          ),
        ],
      ),
    );
  }
}
