import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../database/database.dart';
import '../auth/auth_service.dart';
import '../auth/guest_provider.dart';
import '../platform/menubar_service.dart';
import '../widgets/widget_snapshot.dart';
import '../../features/settings/providers/settings_provider.dart';
import 'item_sync_payload.dart';
import 'item_conflict.dart';
import 'item_sync_download.dart';
import 'sync_retry.dart';

enum SyncState { idle, synced, syncing, pending, offline, error }

enum DeviceSignOutResult { kept, removed, pendingChanged }

final deviceSignOutInProgressProvider =
    NotifierProvider<DeviceSignOutProgress, bool>(DeviceSignOutProgress.new);

class DeviceSignOutProgress extends Notifier<bool> {
  @override
  bool build() => false;

  void setInProgress(bool active) => state = active;
}

final syncStateProvider =
    NotifierProvider.family<SyncStateNotifier, SyncState, String>(
      (_) => SyncStateNotifier(),
    );

class SyncStateNotifier extends Notifier<SyncState> {
  @override
  SyncState build() => SyncState.idle;

  void setState(SyncState newState) {
    state = newState;
  }
}

final lastSyncedAtProvider =
    NotifierProvider.family<LastSyncedAtNotifier, DateTime?, String>(
      LastSyncedAtNotifier.new,
    );

class LastSyncedAtNotifier extends Notifier<DateTime?> {
  LastSyncedAtNotifier(this.userId);

  final String userId;
  String get _key => 'last_synced_at.$userId';

  @override
  DateTime? build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final timestamp = prefs.getInt(_key);
    if (timestamp == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(timestamp);
  }

  Future<void> setLastSyncedAt(DateTime time) async {
    state = time;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setInt(_key, time.millisecondsSinceEpoch);
  }

  Future<void> clear() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (!await prefs.remove(_key)) {
      throw StateError('Could not clear sync history');
    }
    state = null;
  }
}

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final authService = ref.watch(authServiceProvider);
  final syncService = SyncService(db, authService, ref);
  ref.listen(currentUserProvider.select((user) => user?.id), (previous, next) {
    syncService.accountChanged();
  });
  ref.onDispose(syncService.dispose);
  syncService.init();
  return syncService;
});

// AppDatabase Riverpod provider
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});

final pendingSyncCountProvider = StreamProvider.autoDispose.family<int, String>(
  (ref, userId) =>
      ref.watch(appDatabaseProvider).pendingSyncCount(userId).watchSingle(),
);

final guestItemsProvider = StreamProvider.autoDispose<List<Item>>(
  (ref) => ref.watch(appDatabaseProvider).watchGuestItems(),
);

class SyncService {
  static const _pageSize = 200;
  static const _editBatchDelay = Duration(milliseconds: 350);

  final AppDatabase _db;
  final AuthService _authService;
  final Ref _ref;

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  bool _isSyncing = false;
  bool _syncQueued = false;
  int _syncGeneration = 0;
  Timer? _pullTimer;
  Timer? _editTimer;
  bool _disposed = false;
  AppLifecycleListener? _lifecycleListener;
  late final SyncRetry _retry = SyncRetry(() => unawaited(sync()));

  SyncService(this._db, this._authService, this._ref);

  bool canChangeLocalItems(String? userId) =>
      !_disposed &&
      !_ref.read(deviceSignOutInProgressProvider) &&
      _authService.currentUser?.id == userId;

  bool _canSync(String userId, int generation) =>
      generation == _syncGeneration && canChangeLocalItems(userId);

  Future<DeviceSignOutResult> signOutOnDevice(
    String userId, {
    required bool removeLocalData,
    required int approvedPending,
  }) async {
    if (!canChangeLocalItems(userId)) {
      throw StateError('The signed-in account changed');
    }
    final progress = _ref.read(deviceSignOutInProgressProvider.notifier);
    progress.setInProgress(true);
    _retry.reset();
    _syncGeneration++;
    _editTimer?.cancel();
    try {
      if (removeLocalData) {
        if (await _db.pendingSyncCount(userId).getSingle() > approvedPending) {
          return DeviceSignOutResult.pendingChanged;
        }
        if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
          await WidgetSnapshotWriter.clearForSignOut();
          await widgetChannel.invokeMethod<void>('updateWidget', true);
        } else if (!kIsWeb && Platform.isMacOS) {
          await MenuBarService.updateItems(
            const [],
            protected: false,
            requireSuccess: true,
          );
        }
      }

      if (_authService.currentUser?.id != userId) {
        throw StateError('The signed-in account changed');
      }
      await _ref.read(guestModeProvider.notifier).setMode(false);
      if (_authService.currentUser?.id != userId) {
        throw StateError('The signed-in account changed');
      }
      try {
        await _authService.signOut();
      } catch (_) {
        // The SDK removes the local session before requesting server revocation.
        if (_authService.currentUser?.id == userId) rethrow;
      }

      if (!removeLocalData) return DeviceSignOutResult.kept;
      final removed = await _db.removeLocalAccountData(
        userId,
        approvedPending: approvedPending,
      );
      if (!removed) return DeviceSignOutResult.pendingChanged;
      await _ref.read(lastSyncedAtProvider(userId).notifier).clear();
      _ref.read(syncStateProvider(userId).notifier).setState(SyncState.idle);
      return DeviceSignOutResult.removed;
    } finally {
      progress.setInProgress(false);
      if (_authService.currentUser != null) unawaited(sync());
    }
  }

  void init() {
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (!_disposed) unawaited(sync());
      },
    );
    // Monitor connectivity changes
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      results,
    ) {
      final hasConnection = results.any(
        (result) => result != ConnectivityResult.none,
      );
      if (hasConnection) {
        debugPrint('Device is Online. Triggering sync...');
        sync();
      } else {
        debugPrint('Device is Offline.');
        final userId = _authService.currentUser?.id;
        if (userId != null) {
          _ref
              .read(syncStateProvider(userId).notifier)
              .setState(SyncState.offline);
        }
      }
    });

    // Periodically pull remote updates (e.g., every 5 minutes) when online
    _pullTimer = Timer.periodic(const Duration(minutes: 5), (timer) {
      sync();
    });

    // Trigger initial sync
    sync();
  }

  void dispose() {
    _disposed = true;
    _syncGeneration++;
    _retry.reset();
    _lifecycleListener?.dispose();
    _connectivitySubscription?.cancel();
    _pullTimer?.cancel();
    _editTimer?.cancel();
  }

  void accountChanged() {
    _syncGeneration++;
    _retry.reset();
    _editTimer?.cancel();
    _syncQueued = false;
    if (!_disposed && _authService.currentUser != null) unawaited(sync());
  }

  void scheduleSync() {
    if (_disposed) return;
    _editTimer?.cancel();
    _editTimer = Timer(_editBatchDelay, () => unawaited(sync()));
  }

  // Main sync pipeline
  Future<void> sync() async {
    if (_disposed) return;
    _editTimer?.cancel();
    _editTimer = null;
    if (_ref.read(deviceSignOutInProgressProvider)) return;
    if (_isSyncing) {
      // Archive (and other edits) often happen during the sync started at
      // launch. Remember the request and run again when this pass finishes.
      _syncQueued = true;
      return;
    }

    final userId = _authService.currentUser?.id;
    if (userId == null) return;
    _retry.cancelTimer();
    final generation = _syncGeneration;

    final status = _ref.read(syncStateProvider(userId).notifier);
    _isSyncing = true;
    try {
      status.setState(SyncState.syncing);
      final results = await _connectivity.checkConnectivity().timeout(
        const Duration(seconds: 10),
      );
      if (!_canSync(userId, generation)) return;
      final hasConnection = results.any(
        (result) => result != ConnectivityResult.none,
      );
      if (!hasConnection) {
        status.setState(SyncState.offline);
        _retry.failed();
        return;
      }

      if (!_canSync(userId, generation)) return;

      debugPrint('Starting background sync...');

      // 1. Push local changes
      await _pushLocalChanges(userId, generation);
      if (!_canSync(userId, generation)) return;

      // 2. Pull revisions from other devices.
      await _pullRemoteChanges(userId, generation);

      final pendingCount = await _db.pendingSyncCount(userId).getSingle();
      if (!_canSync(userId, generation)) return;
      if (pendingCount > 0) {
        status.setState(SyncState.pending);
        _retry.failed();
        return;
      }
      await _ref
          .read(lastSyncedAtProvider(userId).notifier)
          .setLastSyncedAt(DateTime.now());
      status.setState(SyncState.synced);
      _retry.reset();
      debugPrint('Sync completed successfully.');
    } catch (e) {
      if (!_canSync(userId, generation)) return;
      debugPrint('Sync failed (${e.runtimeType}).');
      status.setState(SyncState.error);
      _retry.failed();
    } finally {
      if (!_disposed && !_canSync(userId, generation)) {
        status.setState(SyncState.idle);
      }
      _isSyncing = false;
      if (_syncQueued && !_disposed) {
        _syncQueued = false;
        await sync();
      }
    }
  }

  Future<int> importGuestItems(String userId, Set<String> ids) async {
    if (!canChangeLocalItems(userId)) {
      throw StateError('The signed-in account changed');
    }
    final imported = await _db.importGuestItems(userId, ids);
    if (imported > 0) scheduleSync();
    return imported;
  }

  Future<void> _pushLocalChanges(String userId, int generation) async {
    final pendingItems = await _db.getPendingSyncItemsForUser(userId);
    final client = Supabase.instance.client;

    for (final item in pendingItems) {
      if (!_canSync(userId, generation)) return;
      try {
        final deleting =
            item.syncStatus == 'pending_delete' || item.deletedAt != null;
        final result = await client
            .rpc<Map<String, dynamic>>(
              'sync_item',
              params: {
                'p_item': deleting
                    ? itemDeletionPayload(item)
                    : itemSyncPayload(item),
                'p_expected_revision': item.serverRevision,
              },
            )
            .timeout(const Duration(seconds: 30));
        if (!_canSync(userId, generation)) return;
        final raw = result['item'];
        final remote = raw is Map<String, dynamic>
            ? _decodeRemoteItem(raw)
            : null;
        if (remote != null &&
            (remote.id != item.id || remote.userId != userId)) {
          throw const FormatException('Sync returned an unexpected note');
        }

        if (result['outcome'] == 'saved' && remote != null) {
          await _db.acknowledgeUpload(item, remote);
        } else if ((result['outcome'] == 'conflict' && remote != null) ||
            result['outcome'] == 'missing') {
          final needsCopy =
              !(deleting && (remote == null || remote.deletedAt != null));
          final applied = await _db.applySyncResult(
            item.id,
            expected: item,
            replacement: remote,
            conflictCopy: needsCopy ? makeItemConflictCopy(item) : null,
          );
          if (needsCopy && applied) _syncQueued = true;
        } else {
          throw const FormatException('Unexpected item sync response');
        }
      } catch (e) {
        debugPrint('A note could not upload (${e.runtimeType}).');
        // Keep all remaining notes queued when the transport has failed.
        // Repeated writes are idempotent if the timed-out call later commits.
        if (e is TimeoutException || e is SocketException) rethrow;
      }
    }
  }

  Future<void> _pullRemoteChanges(String userId, int generation) {
    final client = Supabase.instance.client;
    return downloadItemChanges(
      database: _db,
      userId: userId,
      isCurrentAccount: () => _canSync(userId, generation),
      fetchPage: (after) async {
        final rows = await client
            .from('items')
            .select()
            .eq('user_id', userId)
            .gt('sync_cursor', after)
            .order('sync_cursor', ascending: true)
            .limit(_pageSize)
            .timeout(const Duration(seconds: 30));
        return [
          for (final row in rows)
            (cursor: row['sync_cursor'] as int, item: _decodeRemoteItem(row)),
        ];
      },
    );
  }

  Item _decodeRemoteItem(Map<String, dynamic> remote) {
    return Item(
      id: remote['id'] as String,
      userId: remote['user_id'] as String,
      title: remote['title'] as String,
      content: remote['content'] as String,
      searchTitle: (remote['title'] as String).toLowerCase(),
      searchContent: (remote['content'] as String).toLowerCase(),
      icon: remote['icon'] as String?,
      isPinned: remote['is_pinned'] as bool,
      showInMenuBar: remote['show_in_menu_bar'] as bool,
      showArchivedInMenuBar: remote['show_archived_in_menu_bar'] as bool,
      createdAt: DateTime.parse(remote['created_at'] as String),
      updatedAt: DateTime.parse(remote['updated_at'] as String),
      deletedAt: _parseOptionalTimestamp(remote['deleted_at']),
      archivedAt: _parseOptionalTimestamp(remote['archived_at']),
      serverRevision: remote['revision'] as int,
      syncStatus: 'synced',
    );
  }

  DateTime? _parseOptionalTimestamp(Object? value) =>
      value == null ? null : DateTime.parse(value as String);
}
