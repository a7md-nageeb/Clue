import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/icon_assets.dart';
import '../../../core/database/database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/page_header_glass.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../settings/providers/settings_provider.dart';
import '../providers/item_providers.dart';
import '../widgets/item_more_menu.dart';
import '../widgets/swipe_to_delete.dart';
import 'item_detail_sheet.dart';
import '../../../core/widgets/glass_card_decoration.dart';

class ArchiveScreen extends ConsumerStatefulWidget {
  const ArchiveScreen({super.key});

  @override
  ConsumerState<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends ConsumerState<ArchiveScreen> {
  String? _openSwipeItemId;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final archivedAsync = ref.watch(archivedItemsStreamProvider);
    final textSizeIndex = ref.watch(noteTextSizeIndexProvider);
    final topInset = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.darkSurface : AppTheme.charcoal50,
      body: Stack(
        children: [
          Positioned.fill(
            child: archivedAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (items) {
                if (items.isEmpty) return _buildEmptyState(isDark, topInset);
                return ListView.builder(
                  padding: EdgeInsets.fromLTRB(20, topInset + 96, 20, 32),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Padding(
                      key: ValueKey(item.id),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SwipeToDelete(
                        isOpen: _openSwipeItemId == item.id,
                        onOpenChanged: (open) => setState(() {
                          _openSwipeItemId = open
                              ? item.id
                              : (_openSwipeItemId == item.id
                                    ? null
                                    : _openSwipeItemId);
                        }),
                        archiveIconName: 'inbox',
                        onArchive: () => toggleItemArchived(
                          context: context,
                          ref: ref,
                          item: item,
                        ),
                        onDelete: () => confirmAndDeleteItem(
                          context: context,
                          ref: ref,
                          item: item,
                        ),
                        child: _ArchivedItemCard(
                          item: item,
                          isDark: isDark,
                          textSizeIndex: textSizeIndex,
                          onTap: () {
                            if (_openSwipeItemId == item.id) {
                              setState(() => _openSwipeItemId = null);
                              return;
                            }
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ItemDetailSheet(item: item),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: _buildHeader(context, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    final topInset = MediaQuery.paddingOf(context).top;
    return PageHeaderGlass(
      padding: EdgeInsets.fromLTRB(20, topInset + 12, 20, 20),
      child: Row(
        children: [
          SecondaryButton(
            width: 48,
            height: 48,
            padding: EdgeInsets.zero,
            onTap: () => Navigator.of(context).pop(),
            child: SvgPicture.asset(
              IconAssets.getLinePath('arrow-left-alt2'),
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(
                isDark ? Colors.white : AppTheme.charcoal900,
                BlendMode.srcIn,
              ),
            ),
          ),
          Expanded(
            child: Text(
              'Archive',
              textAlign: TextAlign.center,
              style: GoogleFonts.nunito(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.06,
                color: isDark ? Colors.white : AppTheme.charcoal900,
              ),
            ),
          ),
          const SizedBox(width: 48, height: 48),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, double topInset) {
    return Padding(
      padding: EdgeInsets.only(top: topInset + 80),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                IconAssets.getLinePath('archive'),
                width: 48,
                height: 48,
                colorFilter: ColorFilter.mode(
                  isDark ? Colors.white60 : AppTheme.primaryOcean,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Nothing archived yet',
                style: GoogleFonts.nunito(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppTheme.ocean900,
                  letterSpacing: -0.045,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Archived notes stay here until you move them back',
                textAlign: TextAlign.center,
                style: GoogleFonts.nunito(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  color: isDark
                      ? Colors.white60
                      : AppTheme.ocean900.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArchivedItemCard extends ConsumerWidget {
  const _ArchivedItemCard({
    required this.item,
    required this.isDark,
    required this.textSizeIndex,
    required this.onTap,
  });

  final Item item;
  final bool isDark;
  final int textSizeIndex;
  final VoidCallback onTap;

  void _openMenu(BuildContext context, WidgetRef ref, Offset anchor) {
    openItemMoreMenuFromItemRow(
      context: context,
      ref: ref,
      item: item,
      isDark: isDark,
      globalAnchor: anchor,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const radius = BorderRadius.all(Radius.circular(16));
    final hasTitle = item.title.trim().isNotEmpty;
    final textToShow = hasTitle ? item.title.trim() : item.content.trim();

    final surface = Container(
      padding: const EdgeInsets.all(12),
      decoration: GlassCardDecoration(
        isDark: Theme.of(context).brightness == Brightness.dark,
        borderRadius: radius,
      ),
      child: Row(
        children: [
          SvgPicture(
            IconAssets.loader(IconAssets.getPath(item.icon ?? 'note')),
            width: 20,
            height: 20,
            colorFilter: ColorFilter.mode(
              isDark ? Colors.white70 : AppTheme.primaryOcean,
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              textToShow,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: NoteTextSizes.scaledFrom(16, textSizeIndex),
                fontWeight: hasTitle ? FontWeight.w700 : FontWeight.w400,
                color: isDark ? Colors.white : AppTheme.ocean900,
              ),
            ),
          ),
        ],
      ),
    );

    return GestureDetector(
      onLongPress: itemMoreMenuUsesLongPress
          ? () {
              final box = context.findRenderObject()! as RenderBox;
              _openMenu(
                context,
                ref,
                box.localToGlobal(box.size.center(Offset.zero)),
              );
            }
          : null,
      onSecondaryTapDown: itemMoreMenuUsesRightClick
          ? (details) => _openMenu(context, ref, details.globalPosition)
          : null,
      child: Container(
        decoration: const BoxDecoration(borderRadius: radius),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: Colors.transparent,
            child: InkWell(onTap: onTap, child: surface),
          ),
        ),
      ),
    );
  }
}
