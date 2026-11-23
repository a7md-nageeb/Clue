import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/item_providers.dart';
import '../../../core/database/database.dart';
import '../../../core/auth/auth_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/custom_toast.dart';
import '../../../core/haptics/app_haptics.dart';
import '../../../core/widgets/logo_widget.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/constants/icon_assets.dart';
import 'create_item_sheet.dart';
import 'item_detail_sheet.dart';
import '../widgets/item_more_menu.dart';
import '../widgets/swipe_to_delete.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/widgets/widget_updater.dart';
import '../../settings/views/settings_screen.dart';
import 'archive_screen.dart';
import '../../settings/providers/settings_provider.dart';
import '../../../core/widgets/glass_card_decoration.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _pageSize = 50;
  final _scrollController = ScrollController();
  final _tagsScrollController = ScrollController();
  int _visibleLimit = _pageSize;
  bool _loadingPage = false;
  bool _hasMore = false;
  List<Item>? _loadedItems;
  ({String? userId, String search, String? category})? _pageKey;
  ({String? userId, String search, String? category})? _displayedPageKey;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _fabKey = GlobalKey();
  String? _selectedCategory;
  String? _openSwipeItemId;
  DateTime? _lastWidgetCopyToast;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_syncSearchQuery);
    _scrollController.addListener(() {
      if (_scrollController.position.extentAfter < 600) _loadMore();
    });
    _searchFocusNode.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _tagsScrollController.dispose();
    _searchController.removeListener(_syncSearchQuery);
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _loadMore() {
    if (!mounted || _loadingPage || !_hasMore) return;
    setState(() {
      _visibleLimit += _pageSize;
      _loadingPage = true;
    });
  }

  void _syncSearchQuery() {
    ref.read(searchQueryProvider.notifier).setQuery(_searchController.text);
  }

  void _cancelSearch() {
    if (_searchController.text.isNotEmpty) {
      _searchController.clear();
    }
    ref.read(searchQueryProvider.notifier).setQuery('');
    _searchFocusNode.unfocus();
  }

  void _showSharedLinkSheet(String link) {
    ref.read(pendingSharedLinkProvider.notifier).setLink(null);

    String defaultTitle = 'Shared Link';
    try {
      final uri = Uri.parse(link.trim());
      if (uri.hasScheme && uri.host.isNotEmpty) {
        defaultTitle = uri.host;
      }
    } catch (_) {}

    HapticFeedback.heavyImpact();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CreateItemSheet(
          initialContent: link,
          initialTitle: defaultTitle,
          initialIcon: 'note',
        ),
      ),
    );
  }

  // Opens the item detail / edit sheet for an existing item.
  // Uses the same slide-up + blur transition as _showEditSheet.
  void _showDetailSheet(BuildContext context, Item item) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => ItemDetailSheet(item: item)));
  }

  // Expanding create animation: scale panel from FAB centre outward.
  void _showExpandingCreate(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CreateItemSheet()));
  }

  Future<void> _copyContent(BuildContext context, Item item) async {
    await Clipboard.setData(ClipboardData(text: item.content));
    AppHaptics.copySuccess();
    if (context.mounted) {
      CustomToast.show(
        context,
        'Copied: ${item.content.length > 25 ? "${item.content.substring(0, 25)}..." : item.content}',
        isSuccess: true,
      );
    }
  }

  // Figma: icon fill = rgba(102,157,242) = primaryOcean
  Widget _buildTagsScroller(
    BuildContext context, {
    required Map<String, int> iconCounts,
    required bool isDark,
  }) {
    return SingleChildScrollView(
      controller: _tagsScrollController,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(right: 20),
      child: Row(
        children: iconCounts.keys.toList().asMap().entries.map((entry) {
          final index = entry.key;
          final iconName = entry.value;
          final count = iconCounts[iconName]!;
          final isTagActive = _selectedCategory == iconName;

          return Padding(
            padding: EdgeInsets.only(left: index == 0 ? 0 : 8),
            child: _buildTagChip(
              context,
              isActive: isTagActive,
              isDark: isDark,
              onTap: () => setState(() {
                _selectedCategory = isTagActive ? null : iconName;
              }),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildItemIcon(
                    iconName,
                    size: 20,
                    color: isTagActive
                        ? Colors.white
                        : (isDark ? Colors.white70 : AppTheme.charcoal900),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$count',
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: 16,
                      color: isTagActive
                          ? AppTheme.ocean100
                          : (isDark ? Colors.white38 : AppTheme.charcoal600),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildItemIcon(String? iconName, {Color? color, double size = 26}) {
    final assetPath = IconAssets.getPath(iconName ?? 'note');
    return SvgPicture(
      IconAssets.loader(assetPath),
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(
        color ?? AppTheme.primaryOcean,
        BlendMode.srcIn,
      ),
    );
  }

  void _showWidgetCopyToast(String? message) {
    if (message == null || message.isEmpty) return;
    final now = DateTime.now();
    if (_lastWidgetCopyToast != null &&
        now.difference(_lastWidgetCopyToast!) < const Duration(seconds: 2)) {
      ref.read(pendingWidgetCopyProvider.notifier).setMessage(null);
      return;
    }
    _lastWidgetCopyToast = now;
    ref.read(pendingWidgetCopyProvider.notifier).setMessage(null);
    AppHaptics.copySuccess();
    CustomToast.show(context, 'Copied to clipboard!', isSuccess: true);
  }

  Future<void> _refreshItems() => ref.read(syncServiceProvider).sync();

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(pendingSharedLinkProvider, (previous, next) {
      if (next != null) {
        _showSharedLinkSheet(next);
      }
    });

    ref.listen<bool>(pendingCreateItemProvider, (previous, next) {
      if (next) {
        ref.read(pendingCreateItemProvider.notifier).setPending(false);
        _showExpandingCreate(context);
      }
    });

    ref.listen<String?>(pendingWidgetCopyProvider, (previous, next) {
      _showWidgetCopyToast(next);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pendingLink = ref.read(pendingSharedLinkProvider);
      if (pendingLink != null) {
        _showSharedLinkSheet(pendingLink);
      }
      if (ref.read(pendingCreateItemProvider)) {
        ref.read(pendingCreateItemProvider.notifier).setPending(false);
        _showExpandingCreate(context);
      }
      _showWidgetCopyToast(ref.read(pendingWidgetCopyProvider));
    });

    final searchQuery = ref.watch(searchQueryProvider);
    final hasSearchQuery = searchQuery.trim().isNotEmpty;
    final iconCounts =
        ref.watch(categoryCountsProvider).asData?.value ??
        const <String, int>{};
    final totalCount = iconCounts.values.fold(0, (sum, count) => sum + count);
    final selectedCategory = iconCounts.containsKey(_selectedCategory)
        ? _selectedCategory
        : null;
    final key = (
      userId: ref.watch(currentUserProvider)?.id,
      search: searchQuery.trim(),
      category: selectedCategory,
    );
    if (key != _pageKey) {
      // Keep the current page mounted while another filter loads. Never
      // carry notes across an account change.
      if (_pageKey?.userId != key.userId) {
        _loadedItems = null;
        _displayedPageKey = null;
      }
      _pageKey = key;
      _visibleLimit = _pageSize;
      _hasMore = false;
      _openSwipeItemId = null;
    }
    final page = ref.watch(
      notePageProvider((
        search: key.search,
        category: key.category,
        limit: _visibleLimit + 1,
      )),
    );
    _loadingPage = page.isLoading;
    if (page.asData case final data?) {
      _loadedItems = data.value;
      _displayedPageKey = key;
      _hasMore = data.value.length > _visibleLimit;
    }
    final filteredItemsAsync = page.isLoading && _loadedItems != null
        ? AsyncData(_loadedItems!)
        : page;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final isSearchActive = _searchFocusNode.hasFocus;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final textSizeIndex = ref.watch(noteTextSizeIndexProvider);

    return Scaffold(
      extendBodyBehindAppBar: true,
      extendBody: true,
      body: Stack(
        clipBehavior: Clip.none,
        children: [
          // ─── 1. Scrollable content ────────────────────────────────────────
          Positioned.fill(
            child: filteredItemsAsync.when(
              data: (items) {
                final itemsToShow = items.take(_visibleLimit).toList();

                final bool isApple =
                    defaultTargetPlatform == TargetPlatform.iOS ||
                    defaultTargetPlatform == TargetPlatform.macOS;

                Widget scrollView = CustomScrollView(
                  controller: _scrollController,
                  clipBehavior: Clip.none,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    if (isApple)
                      CupertinoSliverRefreshControl(
                        refreshTriggerPullDistance: topPadding + 124.0,
                        refreshIndicatorExtent: topPadding + 96.0,
                        builder:
                            (
                              context,
                              refreshState,
                              pulledExtent,
                              refreshTriggerPullDistance,
                              refreshIndicatorExtent,
                            ) {
                              final progress =
                                  (pulledExtent / refreshTriggerPullDistance)
                                      .clamp(0.0, 1.0)
                                      .toDouble();
                              final isRefreshing =
                                  refreshState == RefreshIndicatorMode.armed ||
                                  refreshState == RefreshIndicatorMode.refresh;

                              return SizedBox(
                                height: refreshIndicatorExtent,
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      bottom:
                                          defaultTargetPlatform ==
                                              TargetPlatform.macOS
                                          ? 24
                                          : 16,
                                    ),
                                    child: Opacity(
                                      opacity: isRefreshing ? 1.0 : progress,
                                      child: CupertinoActivityIndicator(
                                        radius: 10 + (2 * progress),
                                        color: isDark
                                            ? Colors.white
                                            : AppTheme.ocean500,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                        onRefresh: _refreshItems,
                      ),
                    // ─── Top Nav (Dynamic Sticky Header) ───
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _TopNavDelegate(
                        topPadding: topPadding,
                        isDark: isDark,
                        hasTags: totalCount > 0,
                        selectedCategory: _selectedCategory,
                        totalItemsCount: totalCount,
                        logoRow: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const ForgottenThingsLogo(
                              assetPath: 'assets/clue_logo.svg',
                              height: 48,
                            ),
                            Row(
                              children: [
                                SecondaryButton(
                                  width: 48,
                                  height: 48,
                                  padding: EdgeInsets.zero,
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const ArchiveScreen(),
                                    ),
                                  ),
                                  child: SvgPicture.asset(
                                    IconAssets.getLinePath('archive'),
                                    width: 24,
                                    height: 24,
                                    colorFilter: ColorFilter.mode(
                                      isDark
                                          ? Colors.white
                                          : AppTheme.charcoal900,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                SecondaryButton(
                                  width: 48,
                                  height: 48,
                                  padding: EdgeInsets.zero,
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => const SettingsScreen(),
                                    ),
                                  ),
                                  child: SvgPicture.asset(
                                    IconAssets.getLinePath('gear'),
                                    width: 24,
                                    height: 24,
                                    colorFilter: ColorFilter.mode(
                                      isDark
                                          ? Colors.white
                                          : AppTheme.charcoal900,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        tagsRow: totalCount == 0
                            ? const SizedBox.shrink()
                            : SizedBox(
                                height: 32, // Figma: chip height = 32
                                child: Row(
                                  children: [
                                    // Sticky "All" Tag Chip
                                    Padding(
                                      padding: const EdgeInsets.only(left: 20),
                                      child: _buildTagChip(
                                        context,
                                        isActive: _selectedCategory == null,
                                        isDark: isDark,
                                        onTap: () => setState(
                                          () => _selectedCategory = null,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'All',
                                              style: GoogleFonts.nunito(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 16,
                                                color: _selectedCategory == null
                                                    ? Colors.white
                                                    : (isDark
                                                          ? Colors.white70
                                                          : AppTheme
                                                                .charcoal900),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              '$totalCount',
                                              style: GoogleFonts.nunito(
                                                fontWeight: FontWeight.w400,
                                                fontSize: 16,
                                                color: _selectedCategory == null
                                                    ? AppTheme.ocean100
                                                    : (isDark
                                                          ? Colors.white38
                                                          : AppTheme
                                                                .charcoal600),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),

                                    // Sticky Vertical Separator (1A1A1A @ 12%)
                                    Container(
                                      width: 1,
                                      height: 22,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.12)
                                          : const Color(
                                              0x1F1A1A1A,
                                            ), // 1A1A1A at 12% opacity
                                    ),

                                    // Horizontally Scrollable Category Tags
                                    Expanded(
                                      child: ClipRect(
                                        child: AnimatedBuilder(
                                          animation: _tagsScrollController,
                                          child: _buildTagsScroller(
                                            context,
                                            iconCounts: iconCounts,
                                            isDark: isDark,
                                          ),
                                          builder: (context, child) {
                                            // Tie the fade to the actual offset,
                                            // including returning to the start.
                                            final offset =
                                                _tagsScrollController.hasClients
                                                ? _tagsScrollController
                                                      .position
                                                      .extentBefore
                                                : 0.0;
                                            final strength = (offset / 24)
                                                .clamp(0.0, 1.0);
                                            return ShaderMask(
                                              blendMode: BlendMode.dstIn,
                                              shaderCallback: (bounds) {
                                                final fadeEnd = bounds.width > 0
                                                    ? (24 / bounds.width).clamp(
                                                        0.0,
                                                        1.0,
                                                      )
                                                    : 1.0;
                                                return LinearGradient(
                                                  begin: Alignment.centerLeft,
                                                  end: Alignment.centerRight,
                                                  colors: [
                                                    Colors.white.withValues(
                                                      alpha: 1 - strength,
                                                    ),
                                                    Colors.white,
                                                  ],
                                                  stops: [0, fadeEnd],
                                                ).createShader(bounds);
                                              },
                                              child: child,
                                            );
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),

                    // Items list — Figma: itemSpacing=12
                    itemsToShow.isEmpty
                        ? SliverFillRemaining(
                            hasScrollBody: false,
                            child: _buildEmptyState(
                              context,
                              verticalOffset:
                                  -((topPadding + 104) +
                                      (bottomPadding + 120)) /
                                  2,
                              isSearching: hasSearchQuery,
                            ),
                          )
                        : SliverPadding(
                            padding: EdgeInsets.only(
                              left: 20,
                              right: 20,
                              // Keep the first card's drop shadow inside the
                              // list sliver so the pinned header does not clip it.
                              top: 6,
                              bottom: bottomPadding + 120,
                            ),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  if (index == itemsToShow.length) {
                                    return Center(
                                      child: TextButton(
                                        onPressed: _loadingPage
                                            ? null
                                            : _loadMore,
                                        child: Text(
                                          _loadingPage
                                              ? 'Loading notes…'
                                              : 'Load more',
                                        ),
                                      ),
                                    );
                                  }
                                  final item = itemsToShow[index];
                                  return _buildItemCard(
                                    context,
                                    item,
                                    isDark,
                                    textSizeIndex,
                                  );
                                },
                                childCount:
                                    itemsToShow.length + (_hasMore ? 1 : 0),
                                findChildIndexCallback: (key) {
                                  if (key is! ValueKey<String>) return null;
                                  final index = itemsToShow.indexWhere(
                                    (item) => item.id == key.value,
                                  );
                                  return index >= 0 ? index : null;
                                },
                              ),
                            ),
                          ),
                  ],
                );

                if (!isApple) {
                  return RefreshIndicator(
                    color: AppTheme.primaryOcean,
                    displacement: topPadding + 48,
                    onRefresh: _refreshItems,
                    child: scrollView,
                  );
                }

                return scrollView;
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Couldn’t load notes from this device.'),
                    TextButton(
                      onPressed: () => ref.invalidate(appDatabaseProvider),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ─── 3. Floating Bottom Action Bar ───────────────────────────────
          // Figma: Frame 114  375×132, BACKGROUND_BLUR=20,
          //        paddingL/R=20, paddingT=24, paddingB=44, itemSpacing=16
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Stack(
              children: [
                // 1. Progressive Blur Background (Optimized for performance)
                Positioned.fill(
                  child: Stack(
                    children: [
                      // Solid fade. A live backdrop blur here is redrawn for every
                      // scroll frame and is what made the list feel sluggish.
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: isAndroid
                                ? [
                                    isDark
                                        ? AppTheme.darkSurface.withValues(
                                            alpha: 0.18,
                                          )
                                        : Colors.white.withValues(alpha: 0.18),
                                    isDark
                                        ? AppTheme.darkSurface.withValues(
                                            alpha: 0.82,
                                          )
                                        : const Color(
                                            0xFFF5F5F7,
                                          ).withValues(alpha: 0.86),
                                    isDark
                                        ? AppTheme.darkSurface.withValues(
                                            alpha: 0.96,
                                          )
                                        : Colors.white.withValues(alpha: 0.96),
                                    isDark
                                        ? AppTheme.darkSurface
                                        : Colors.white,
                                  ]
                                : [
                                    isDark
                                        ? Colors.black.withValues(alpha: 0.0)
                                        : Colors.white.withValues(alpha: 0.0),
                                    isDark
                                        ? Colors.black.withValues(alpha: 0.9)
                                        : Colors.white.withValues(alpha: 0.95),
                                  ],
                            stops: isAndroid
                                ? const [0.0, 0.28, 0.72, 1.0]
                                : const [0.0, 0.7],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 2. Content
                Container(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 24,
                    // Figma paddingBottom=44 accounts for ~20px safe area.
                    // On real devices safe area is larger, so: bottomPadding + 20
                    bottom: bottomPadding + 20,
                  ),
                  child: Row(
                    children: [
                      // ── Search bar ───────────────────────────────────────
                      // Figma: 255×64, cornerRadius=200,
                      //   FILL  rgba(245,245,247,0.8)
                      //   DROP_SHADOW  rgba(0,0,0,0.04) offset=(0,0) blur=2 spread=1
                      //   DROP_SHADOW  rgba(0,0,0,0.04) offset=(0,4) blur=12 spread=2
                      //   INNER_SHADOW rgba(255,255,255,0.96/0.75)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          height: 64,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(200),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x0A000000),
                                blurRadius: 2,
                                spreadRadius: 1,
                                offset: Offset.zero,
                              ),
                              BoxShadow(
                                color: Color(0x0A000000),
                                blurRadius: 12,
                                spreadRadius: 2,
                                offset: Offset(0, 4),
                              ),
                            ],
                          ),
                          child: RepaintBoundary(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(200),
                              child: _buildSearchSurface(
                                isDark: isDark,
                                isSearchActive: isSearchActive,
                                hasSearchQuery: hasSearchQuery,
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 16), // Figma: itemSpacing=16
                      // ── FAB ──────────────────────────────────────────────
                      PrimaryButton(
                        key: _fabKey,
                        width: 64,
                        height: 64,
                        padding: EdgeInsets.zero,
                        onTap: () => _showExpandingCreate(context),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required double verticalOffset,
    required bool isSearching,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Transform.translate(
        offset: Offset(0, verticalOffset),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SvgPicture.asset(
                'assets/empty_note_blue.svg',
                width: 64,
                height: 72,
              ),
              const SizedBox(height: 16),
              Text(
                isSearching ? 'No matching things' : 'Nothing is here',
                style: GoogleFonts.nunito(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : AppTheme.ocean900,
                  letterSpacing: -0.045,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                isSearching ? 'Try a different search' : 'Add your first note',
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

  Widget _buildSearchSurface({
    required bool isDark,
    required bool isSearchActive,
    required bool hasSearchQuery,
  }) {
    final showCancel = isSearchActive || hasSearchQuery;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: GlassCardDecoration(
        isDark: Theme.of(context).brightness == Brightness.dark,
        color: isDark
            ? AppTheme.darkCard
            : (isSearchActive
                  ? Colors.white.withValues(alpha: 0.94)
                  : Colors.white.withValues(alpha: 0.9)),
        borderRadius: BorderRadius.circular(200),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.96),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _searchFocusNode.requestFocus(),
            child: SvgPicture.asset(
              IconAssets.getLinePath('search'),
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(
                isDark ? Colors.white38 : AppTheme.charcoal500,
                BlendMode.srcIn,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              textInputAction: TextInputAction.search,
              onChanged: (_) => _syncSearchQuery(),
              onTapOutside: (_) => _searchFocusNode.unfocus(),
              style: GoogleFonts.nunito(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : AppTheme.charcoal900,
              ),
              decoration: InputDecoration(
                filled: false,
                isDense: true,
                contentPadding: EdgeInsets.zero,
                hintText: 'Search things',
                hintStyle: GoogleFonts.nunito(
                  color: isDark ? Colors.white38 : AppTheme.charcoal500,
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          if (showCancel)
            GestureDetector(
              onTap: _cancelSearch,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(
                  left: 12.0,
                  right: 4.0,
                  top: 4.0,
                  bottom: 4.0,
                ),
                child: SvgPicture.asset(
                  IconAssets.getSolidPath('x-circle'),
                  width: 20,
                  height: 20,
                  colorFilter: ColorFilter.mode(
                    isDark ? Colors.white38 : AppTheme.charcoal400,
                    BlendMode.srcIn,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTagChip(
    BuildContext context, {
    required bool isActive,
    required bool isDark,
    required Widget child,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        // Figma: paddingL/R=12, paddingT/B=4, cornerRadius=200
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          // Figma active:   FILL rgba(102,157,242) = primaryOcean
          // Figma inactive: FILL rgba(245,245,247) = charcoal50
          color: isActive
              ? AppTheme.primaryOcean
              : (isDark ? AppTheme.darkCard : AppTheme.charcoal50),
          borderRadius: BorderRadius.circular(200),
          border: Border.all(
            // Figma active:   STROKE rgba(26,26,26,0.20)
            // Figma inactive: STROKE rgba(26,26,26,0.12)
            color: isActive
                ? const Color(0x331A1A1A) // rgba(26,26,26,0.20)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : const Color(0x1F1A1A1A)), // rgba(26,26,26,0.12)
            width: 1.0,
          ),
        ),
        child: child,
      ),
    );
  }

  Widget _buildItemCard(
    BuildContext context,
    Item item,
    bool isDark,
    int textSizeIndex,
  ) {
    final hasTitle = item.title.trim().isNotEmpty;
    final textToShow = hasTitle ? item.title.trim() : item.content.trim();

    return Padding(
      key: ValueKey(item.id),
      padding: const EdgeInsets.only(bottom: 12), // Figma: itemSpacing=12
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_displayedPageKey),
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        builder: (context, progress, child) => Opacity(
          opacity: 0.92 + 0.08 * progress,
          child: Transform.translate(
            offset: Offset(0, 3 * (1 - progress)),
            child: child,
          ),
        ),
        child: SwipeToDelete(
          isOpen: _openSwipeItemId == item.id,
          onOpenChanged: (open) {
            setState(() {
              _openSwipeItemId = open
                  ? item.id
                  : (_openSwipeItemId == item.id ? null : _openSwipeItemId);
            });
          },
          onArchive: () =>
              toggleItemArchived(context: context, ref: ref, item: item),
          onDelete: () =>
              confirmAndDeleteItem(context: context, ref: ref, item: item),
          child: _buildItemCardSurface(
            context,
            item,
            isDark,
            hasTitle,
            textToShow,
            textSizeIndex,
          ),
        ),
      ),
    );
  }

  Widget _buildItemCardSurface(
    BuildContext context,
    Item item,
    bool isDark,
    bool hasTitle,
    String textToShow,
    int textSizeIndex,
  ) {
    const radius = BorderRadius.all(Radius.circular(16));
    final surface = Container(
      padding: const EdgeInsets.all(12),
      decoration: GlassCardDecoration(
        isDark: isDark,
        borderRadius: radius,
        // Light cards are a milky white slab. Dark cards use the same
        // structure: an opaque lifted fill and a bright rim, without a
        // per-card backdrop blur.
        color: isDark ? const Color(0xFF2C2C2E) : null,
        edgeColor: isDark ? Colors.white.withValues(alpha: 0.42) : null,
      ),
      child: Row(
        children: [
          _buildItemIcon(
            item.icon,
            size: 20,
            color: isDark ? Colors.white70 : AppTheme.primaryOcean,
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
          const SizedBox(width: 12),
          SizedBox(
            width: 24,
            height: 24,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: SvgPicture.asset(
                IconAssets.getLinePath('copy'),
                width: 20,
                height: 20,
                colorFilter: ColorFilter.mode(
                  isDark ? Colors.white38 : AppTheme.charcoal500,
                  BlendMode.srcIn,
                ),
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
              openItemMoreMenuFromItemRow(
                context: context,
                ref: ref,
                item: item,
                isDark: isDark,
                globalAnchor: box.localToGlobal(box.size.center(Offset.zero)),
              );
            }
          : null,
      onSecondaryTapDown: itemMoreMenuUsesRightClick
          ? (details) {
              openItemMoreMenuFromItemRow(
                context: context,
                ref: ref,
                item: item,
                isDark: isDark,
                globalAnchor: details.globalPosition,
              );
            }
          : null,
      child: RepaintBoundary(
        child: Container(
          decoration: const BoxDecoration(borderRadius: radius),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      if (_openSwipeItemId == item.id) {
                        setState(() => _openSwipeItemId = null);
                        return;
                      }
                      _showDetailSheet(context, item);
                    },
                    child: surface,
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  width: 48,
                  height: 48,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _copyContent(context, item),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopNavDelegate extends SliverPersistentHeaderDelegate {
  // One kernel for the life of the header. Changing sigma every frame
  // forces the blur to be rebuilt while the list is moving.
  static final _headerBlur = ImageFilter.blur(sigmaX: 10, sigmaY: 10);
  final double topPadding;
  final bool isDark;
  final Widget logoRow;
  final Widget tagsRow;
  final bool hasTags;
  final String? selectedCategory;
  final int totalItemsCount;

  _TopNavDelegate({
    required this.topPadding,
    required this.isDark,
    required this.logoRow,
    required this.tagsRow,
    required this.hasTags,
    required this.selectedCategory,
    required this.totalItemsCount,
  });

  @override
  double get maxExtent => topPadding + 104 + (hasTags ? 52 : 0);

  @override
  double get minExtent => hasTags ? (topPadding + 68) : 0.0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final double maxShrink = maxExtent - minExtent;
    final double progress = maxShrink > 0
        ? (shrinkOffset / maxShrink).clamp(0.0, 1.0)
        : 0.0;

    final logoOpacity = (1.0 - progress * 2).clamp(0.0, 1.0);
    final logoTop = topPadding + 16 - shrinkOffset;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final dividerProgress = progress < 0.08 ? 0.0 : progress;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Background blur that fades in as you scroll
        if (hasTags)
          Positioned.fill(
            child: Stack(
              children: [
                // One header-sized blur, only after the bar starts covering
                // the list. The bottom bar stays a plain fade.
                if (!isAndroid && progress > 0)
                  ClipRect(
                    child: BackdropFilter(
                      filter: _headerBlur,
                      child: const SizedBox.expand(),
                    ),
                  ),
                // Smooth gradient overlay matching Figma with bottom border
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isAndroid
                          ? [
                              isDark ? AppTheme.darkSurface : Colors.white,
                              isDark
                                  ? AppTheme.darkSurface
                                  : const Color(0xFFF5F5F7),
                              isDark
                                  ? AppTheme.darkSurface
                                  : const Color(0xFFF5F5F7),
                            ]
                          : [
                              isDark
                                  ? Colors.black.withValues(
                                      alpha: 0.8 * progress,
                                    )
                                  : Colors.white.withValues(
                                      alpha: 0.8 * progress,
                                    ),
                              isDark
                                  ? Colors.black.withValues(alpha: 0.0)
                                  : const Color(
                                      0x00F5F5F7,
                                    ).withValues(alpha: 0.0),
                            ],
                      stops: isAndroid
                          ? const [0.0, 0.62, 1.0]
                          : const [0.0, 1.0],
                    ),
                    border: Border(
                      bottom: BorderSide(
                        color: isDark
                            ? const Color(
                                0xFFC2C2C6,
                              ).withValues(alpha: 0.2 * dividerProgress)
                            : const Color(
                                0xFFC2C2C6,
                              ).withValues(alpha: dividerProgress),
                        width: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Logo and Settings
        Positioned(
          top: logoTop,
          left: 20,
          right: 20,
          child: Opacity(opacity: logoOpacity, child: logoRow),
        ),

        // Tags
        if (hasTags) Positioned(bottom: 20, left: 0, right: 0, child: tagsRow),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant _TopNavDelegate oldDelegate) {
    return oldDelegate.topPadding != topPadding ||
        oldDelegate.isDark != isDark ||
        oldDelegate.hasTags != hasTags ||
        oldDelegate.tagsRow != tagsRow ||
        oldDelegate.selectedCategory != selectedCategory ||
        oldDelegate.totalItemsCount != totalItemsCount;
  }
}
