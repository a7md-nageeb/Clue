import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../auth/auth_service.dart';
import '../auth/guest_provider.dart';
import '../../features/settings/providers/settings_provider.dart';
import '../../features/items/providers/item_providers.dart';
import '../../core/sync/sync_service.dart';
import 'menubar_service.dart';

final _menuBarSnapshotProvider = Provider<({bool protected, List<Item> items})>(
  (ref) {
    final userId = ref.watch(currentUserProvider)?.id;
    final guest = ref.watch(guestModeProvider);
    final protected = ref.watch(biometricsEnabledProvider);
    if (protected ||
        ref.watch(deviceSignOutInProgressProvider) ||
        (userId == null && !guest)) {
      return (protected: protected, items: const []);
    }
    final items = ref.watch(menuBarItemsStreamProvider).asData?.value;
    return (
      protected: false,
      items: items?.where((item) => item.userId == userId).toList() ?? const [],
    );
  },
);

class MenuBarSyncListener extends ConsumerStatefulWidget {
  const MenuBarSyncListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MenuBarSyncListener> createState() =>
      _MenuBarSyncListenerState();
}

class _MenuBarSyncListenerState extends ConsumerState<MenuBarSyncListener> {
  Timer? _updateTimer;

  @override
  void dispose() {
    _updateTimer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (Platform.isMacOS) {
      MenuBarService.installRefreshHandler(_handleRefresh);
      ref.listenManual(_menuBarSnapshotProvider, (_, snapshot) {
        _updateTimer?.cancel();
        void update() => unawaited(
          MenuBarService.updateItems(
            snapshot.items,
            protected: snapshot.protected,
          ),
        );
        if (snapshot.items.isEmpty) {
          update();
        } else {
          _updateTimer = Timer(const Duration(milliseconds: 200), update);
        }
      }, fireImmediately: true);
    }
  }

  Future<void> _handleRefresh() async {
    await ref.read(syncServiceProvider).sync();
    if (!mounted) return;
    final snapshot = ref.read(_menuBarSnapshotProvider);
    await MenuBarService.updateItems(
      snapshot.items,
      protected: snapshot.protected,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
