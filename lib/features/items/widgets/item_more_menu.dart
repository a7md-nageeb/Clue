import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/icon_assets.dart';
import '../../../core/database/database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/custom_toast.dart';
import '../providers/item_providers.dart';
import 'delete_item_sheet.dart';

enum ItemMoreMenuPlacement {
  /// Anchors below a top-right control (e.g. the ⋮ button).
  belowTopRight,

  /// Anchors near a pointer / long-press location.
  atPointer,
}

Future<void> showItemMoreMenu({
  required BuildContext context,
  required WidgetRef ref,
  required Item item,
  required bool isDark,
  required Offset globalAnchor,
  ItemMoreMenuPlacement placement = ItemMoreMenuPlacement.atPointer,
  String? titleOverride,
  String? contentOverride,
  VoidCallback? onDeleted,
  VoidCallback? onArchiveChanged,
  void Function(bool isPinned)? onPinnedChanged,
  void Function(bool showInMenuBar)? onMenuBarVisibilityChanged,
  VoidCallback? onMenuOpened,
  VoidCallback? onMenuClosed,
}) {
  onMenuOpened?.call();

  return Navigator.of(context)
      .push(
        PageRouteBuilder<void>(
          opaque: false,
          fullscreenDialog: true,
          barrierDismissible: true,
          barrierColor: Colors.transparent,
          pageBuilder: (context, _, _) {
            final screenWidth = MediaQuery.sizeOf(context).width;
            const menuWidth = 224.0;

            final top = placement == ItemMoreMenuPlacement.belowTopRight
                ? globalAnchor.dy + 52
                : globalAnchor.dy + 8;

            Widget menu = Material(
              color: Colors.transparent,
              child: Container(
                width: menuWidth,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 4,
                      spreadRadius: 2,
                      offset: Offset(0, 4),
                    ),
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 2,
                      spreadRadius: 1,
                      offset: Offset.zero,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppTheme.charcoal50.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0xF5FFFFFF),
                            blurRadius: 2,
                            offset: Offset(-1, -1),
                            blurStyle: BlurStyle.inner,
                          ),
                          BoxShadow(
                            color: Color(0xF5FFFFFF),
                            blurRadius: 2,
                            offset: Offset(1, 1),
                            blurStyle: BlurStyle.inner,
                          ),
                          BoxShadow(
                            color: Color(0xBFFFFFFF),
                            blurRadius: 8,
                            offset: Offset(0, 4),
                            blurStyle: BlurStyle.inner,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _buildMenuItems(
                          context: context,
                          ref: ref,
                          item: item,
                          titleOverride: titleOverride,
                          contentOverride: contentOverride,
                          onDeleted: onDeleted,
                          onArchiveChanged: onArchiveChanged,
                          onPinnedChanged: onPinnedChanged,
                          onMenuBarVisibilityChanged:
                              onMenuBarVisibilityChanged,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );

            if (placement == ItemMoreMenuPlacement.belowTopRight) {
              menu = Positioned(top: top, right: 20, child: menu);
            } else {
              final left = (globalAnchor.dx - menuWidth / 2).clamp(
                16.0,
                screenWidth - menuWidth - 16,
              );
              menu = Positioned(top: top, left: left, child: menu);
            }

            return Stack(
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  behavior: HitTestBehavior.opaque,
                  child: Container(color: Colors.transparent),
                ),
                menu,
              ],
            );
          },
        ),
      )
      .whenComplete(onMenuClosed ?? () {});
}

List<Widget> _buildMenuItems({
  required BuildContext context,
  required WidgetRef ref,
  required Item item,
  String? titleOverride,
  String? contentOverride,
  VoidCallback? onDeleted,
  VoidCallback? onArchiveChanged,
  void Function(bool isPinned)? onPinnedChanged,
  void Function(bool showInMenuBar)? onMenuBarVisibilityChanged,
}) {
  final title = titleOverride ?? item.title;
  final content = contentOverride ?? item.content;
  final isArchived = item.archivedAt != null;

  return [
    _ItemMoreMenuItem(
      iconPath: IconAssets.getLinePath('send'),
      label: 'Share',
      onTap: () {
        Navigator.of(context).pop();
        final shareText = [
          if (title.trim().isNotEmpty) title.trim(),
          if (content.trim().isNotEmpty) content.trim(),
        ].join('\n\n');

        if (shareText.isNotEmpty) {
          SharePlus.instance.share(ShareParams(text: shareText));
        } else {
          CustomToast.show(context, 'Nothing to share!', isSuccess: false);
        }
      },
    ),
    if (!isArchived)
      _ItemMoreMenuItem(
        iconPath: IconAssets.getLinePath(
          item.isPinned ? 'arrow-fromLine-down' : 'arrow-toLine-up',
        ),
        label: item.isPinned ? 'Remove from Top' : 'Move to Top',
        onTap: () async {
          final hostContext = Navigator.of(context).context;
          Navigator.of(context).pop();
          final nextValue = !item.isPinned;
          onPinnedChanged?.call(nextValue);

          try {
            await ref.read(itemOperationsProvider).togglePin(item.id);
            if (!hostContext.mounted) return;
            CustomToast.show(
              hostContext,
              nextValue ? 'Moved to top!' : 'Removed from top.',
              isSuccess: true,
            );
          } catch (e) {
            onPinnedChanged?.call(item.isPinned);
            if (hostContext.mounted) {
              CustomToast.show(
                hostContext,
                'Failed to update pin: $e',
                isSuccess: false,
              );
            }
          }
        },
      ),
    if (defaultTargetPlatform == TargetPlatform.macOS)
      _ItemMoreMenuItem(
        iconPath: IconAssets.getLinePath(
          (isArchived ? item.showArchivedInMenuBar : item.showInMenuBar)
              ? 'eye-off'
              : 'eye',
        ),
        label: (isArchived ? item.showArchivedInMenuBar : item.showInMenuBar)
            ? "Don't show in menu bar"
            : 'Show in menu bar',
        onTap: () async {
          final hostContext = Navigator.of(context).context;
          Navigator.of(context).pop();
          final currentlyShown = isArchived
              ? item.showArchivedInMenuBar
              : item.showInMenuBar;
          final nextValue = !currentlyShown;
          onMenuBarVisibilityChanged?.call(nextValue);

          try {
            final ops = ref.read(itemOperationsProvider);
            if (isArchived) {
              await ops.setShowArchivedInMenuBar(item.id, nextValue);
            } else {
              await ops.setShowInMenuBar(item.id, nextValue);
            }
            if (!hostContext.mounted) return;
            CustomToast.show(
              hostContext,
              nextValue ? 'Shown in menu bar' : 'Hidden from menu bar',
              isSuccess: true,
            );
          } catch (e) {
            onMenuBarVisibilityChanged?.call(currentlyShown);
            if (hostContext.mounted) {
              CustomToast.show(
                hostContext,
                'Failed to update menu bar visibility: $e',
                isSuccess: false,
              );
            }
          }
        },
      ),
    _ItemMoreMenuItem(
      iconPath: IconAssets.getLinePath(isArchived ? 'inbox' : 'archive'),
      label: isArchived ? 'Unarchive' : 'Archive',
      onTap: () async {
        final hostContext = Navigator.of(context).context;
        Navigator.of(context).pop();
        final changed = await toggleItemArchived(
          context: hostContext,
          ref: ref,
          item: item,
        );
        if (changed) onArchiveChanged?.call();
      },
    ),
    _ItemMoreMenuItem(
      iconPath: IconAssets.getLinePath('bin'),
      label: 'Delete',
      textColor: const Color(0xFF992929),
      iconColor: AppTheme.coral,
      onTap: () async {
        final hostContext = Navigator.of(context).context;
        Navigator.of(context).pop();
        final deleted = await confirmAndDeleteItem(
          context: hostContext,
          ref: ref,
          item: item,
        );
        if (deleted) onDeleted?.call();
      },
    ),
  ];
}

/// Archives an active note or unarchives an archived one, returns to the home
/// screen, and shows an Undo toast there. Returns whether the change was saved.
Future<bool> toggleItemArchived({
  required BuildContext context,
  required WidgetRef ref,
  required Item item,
}) async {
  final isArchived = item.archivedAt != null;
  final navigator = Navigator.of(context);
  final ops = ref.read(itemOperationsProvider);

  try {
    if (isArchived) {
      await ops.unarchiveItem(item.id);
    } else {
      await ops.archiveItem(item.id);
    }
    if (navigator.mounted) {
      navigator.popUntil((route) => route.isFirst);
      CustomToast.show(
        navigator.context,
        isArchived ? 'Moved back to notes' : 'Archived',
        isSuccess: true,
        actionLabel: 'Undo',
        onAction: () {
          if (isArchived) {
            ops.archiveItem(item.id);
          } else {
            ops.unarchiveItem(item.id);
          }
        },
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      CustomToast.show(
        context,
        isArchived ? 'Failed to unarchive: $e' : 'Failed to archive: $e',
        isSuccess: false,
      );
    }
    return false;
  }
}

/// Asks for confirmation, deletes the note, returns to the home screen, and
/// shows an Undo toast there. Returns whether the note was deleted.
Future<bool> confirmAndDeleteItem({
  required BuildContext context,
  required WidgetRef ref,
  required Item item,
}) async {
  final confirmed = await showDeleteItemSheet(context: context, item: item);
  if (confirmed != true || !context.mounted) return false;

  final navigator = Navigator.of(context);
  // The screen that owns [ref] may be popped below; Undo must not use it.
  final ops = ref.read(itemOperationsProvider);
  try {
    await ops.deleteItem(item.id);
    if (navigator.mounted) {
      navigator.popUntil((route) => route.isFirst);
      CustomToast.show(
        navigator.context,
        'Item deleted',
        isSuccess: true,
        actionLabel: 'Undo',
        onAction: () => ops.restoreItem(item),
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      CustomToast.show(context, 'Failed to delete item: $e', isSuccess: false);
    }
    return false;
  }
}

class _ItemMoreMenuItem extends StatelessWidget {
  const _ItemMoreMenuItem({
    required this.iconPath,
    required this.label,
    required this.onTap,
    this.textColor = AppTheme.ocean900,
    this.iconColor = AppTheme.ocean900,
  });

  final String iconPath;
  final String label;
  final VoidCallback onTap;
  final Color textColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0x0A0F2343))),
          ),
          child: Row(
            children: [
              SvgPicture(
                IconAssets.loader(iconPath),
                width: 20,
                height: 20,
                colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  style: GoogleFonts.nunito(
                    fontSize: 16,
                    height: 24 / 16,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool get itemMoreMenuUsesLongPress =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.android;

bool get itemMoreMenuUsesRightClick =>
    defaultTargetPlatform == TargetPlatform.macOS ||
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.linux;

Future<void> openItemMoreMenuFromItemRow({
  required BuildContext context,
  required WidgetRef ref,
  required Item item,
  required bool isDark,
  required Offset globalAnchor,
  VoidCallback? onDeleted,
}) async {
  await HapticFeedback.mediumImpact();
  if (!context.mounted) return;

  await showItemMoreMenu(
    context: context,
    ref: ref,
    item: item,
    isDark: isDark,
    globalAnchor: globalAnchor,
    placement: ItemMoreMenuPlacement.atPointer,
    onDeleted: onDeleted,
  );
}
