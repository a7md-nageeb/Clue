import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';
import '../../../core/database/database.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/sync/item_conflict.dart';
import '../../../core/auth/auth_service.dart';

// Provider for the search query
final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(() {
  return SearchQueryNotifier();
});

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String query) {
    state = query;
  }
}

// Provider to store any incoming shared text/link from other apps
final pendingSharedLinkProvider =
    NotifierProvider<PendingSharedLinkNotifier, String?>(() {
      return PendingSharedLinkNotifier();
    });

class PendingSharedLinkNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setLink(String? link) {
    state = link;
  }
}

final pendingCreateItemProvider =
    NotifierProvider<PendingCreateItemNotifier, bool>(() {
      return PendingCreateItemNotifier();
    });

class PendingCreateItemNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setPending(bool value) {
    state = value;
  }
}

// StreamProvider that watches the list of active items in Drift DB
final activeItemsStreamProvider = StreamProvider.autoDispose<List<Item>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final currentUser = ref.watch(currentUserProvider);
  return db.watchActiveItemsForUser(currentUser?.id);
});

final menuBarItemsStreamProvider = StreamProvider.autoDispose<List<Item>>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  final currentUser = ref.watch(currentUserProvider);
  return db.watchMenuBarItemsForUser(currentUser?.id);
});

final archivedItemsStreamProvider = StreamProvider<List<Item>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final currentUser = ref.watch(currentUserProvider);
  return db.watchArchivedItemsForUser(currentUser?.id);
});

typedef NotePageRequest = ({String search, String? category, int limit});

final notePageProvider = StreamProvider.autoDispose
    .family<List<Item>, NotePageRequest>(
      (ref, request) => ref
          .watch(appDatabaseProvider)
          .watchNotePage(
            ref.watch(currentUserProvider)?.id,
            search: request.search,
            category: request.category,
            limit: request.limit,
          ),
    );

final categoryCountsProvider = StreamProvider.autoDispose<Map<String, int>>(
  (ref) => ref
      .watch(appDatabaseProvider)
      .watchCategoryCounts(ref.watch(currentUserProvider)?.id),
);

// Notifier provider for CRUD item operations
final itemOperationsProvider = Provider<ItemOperations>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final syncService = ref.watch(syncServiceProvider);
  final currentUser = ref.watch(currentUserProvider);
  return ItemOperations(db, syncService, currentUser?.id);
});

class ItemOperations {
  final AppDatabase _db;
  final SyncService _syncService;
  final String? _userId;

  ItemOperations(this._db, this._syncService, this._userId);

  // Generate a random UUID
  final _uuid = const Uuid();

  Future<void> createItem({
    required String title,
    required String content,
    String? icon,
  }) async {
    if (!_syncService.canChangeLocalItems(_userId)) {
      throw StateError('The active account changed');
    }
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();

    final item = Item(
      id: id,
      userId: _userId,
      title: title,
      content: content,
      searchTitle: title.toLowerCase(),
      searchContent: content.toLowerCase(),
      icon: icon,
      isPinned: false,
      showInMenuBar: true,
      showArchivedInMenuBar: false,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      archivedAt: null,
      syncStatus: _userId != null ? 'pending_insert' : 'synced',
    );

    await _db.saveItem(item);
    // Trigger sync
    _syncService.scheduleSync();
  }

  Future<void> updateItem({
    required Item original,
    required String title,
    required String content,
    String? icon,
  }) async {
    await _db.transaction(() async {
      if (!_syncService.canChangeLocalItems(_userId) ||
          original.userId != _userId) {
        throw StateError('The active account changed');
      }
      final current = await _db.getItem(original.id);
      if (current != null && current.userId != _userId) return;

      final draft = (current ?? original).copyWith(
        title: title,
        content: content,
        icon: Value(icon),
        updatedAt: DateTime.now().toUtc(),
        deletedAt: const Value(null),
        syncStatus: _pendingStatus(current ?? original),
      );

      if (current != null &&
          current.deletedAt == null &&
          _sameEditorFields(current, draft)) {
        return;
      }

      if (_userId != null &&
          (current == null ||
              current.deletedAt != null ||
              !_sameEditorFields(current, original))) {
        await _db.saveItem(makeItemConflictCopy(draft));
      } else if (current != null && current.deletedAt == null) {
        await _db.saveItem(draft);
      }
    });
    _syncService.scheduleSync();
  }

  bool _sameEditorFields(Item a, Item b) =>
      a.title == b.title && a.content == b.content && a.icon == b.icon;

  String _pendingStatus(Item item) {
    if (_userId == null) return 'synced';
    return item.syncStatus == 'pending_insert'
        ? 'pending_insert'
        : 'pending_update';
  }

  Future<void> _editItem(String id, Item Function(Item) edit) async {
    await _db.transaction(() async {
      if (!_syncService.canChangeLocalItems(_userId)) {
        throw StateError('The active account changed');
      }
      final current = await _db.getItem(id);
      if (current == null ||
          current.userId != _userId ||
          current.deletedAt != null) {
        return;
      }
      await _db.saveItem(
        edit(current).copyWith(
          updatedAt: DateTime.now().toUtc(),
          syncStatus: _pendingStatus(current),
        ),
      );
    });
    _syncService.scheduleSync();
  }

  Future<void> togglePin(String id) =>
      _editItem(id, (item) => item.copyWith(isPinned: !item.isPinned));

  Future<void> setShowInMenuBar(String id, bool show) =>
      _editItem(id, (item) => item.copyWith(showInMenuBar: show));

  Future<void> setShowArchivedInMenuBar(String id, bool show) =>
      _editItem(id, (item) => item.copyWith(showArchivedInMenuBar: show));

  Future<void> pinToTop(String id) =>
      _editItem(id, (item) => item.copyWith(isPinned: true));

  Future<void> archiveItem(String id) => _setArchivedAt(id, archived: true);

  Future<void> unarchiveItem(String id) => _setArchivedAt(id, archived: false);

  Future<void> _setArchivedAt(String id, {required bool archived}) => _editItem(
    id,
    (item) => item.copyWith(
      archivedAt: Value(archived ? DateTime.now().toUtc() : null),
      showArchivedInMenuBar: archived ? false : item.showArchivedInMenuBar,
    ),
  );

  Future<void> deleteItem(String id) async {
    await _db.transaction(() async {
      if (!_syncService.canChangeLocalItems(_userId)) {
        throw StateError('The active account changed');
      }
      final current = await _db.getItem(id);
      if (current == null ||
          current.userId != _userId ||
          current.deletedAt != null) {
        return;
      }
      if (_userId == null) {
        await _db.deleteGuestItem(id);
      } else {
        await _db.softDeleteItem(id);
      }
    });
    _syncService.scheduleSync();
  }

  Future<void> restoreItem(Item item) async {
    if (!_syncService.canChangeLocalItems(_userId)) {
      throw StateError('The active account changed');
    }
    await _db.restoreDeletedItem(item, _userId);
    _syncService.scheduleSync();
  }
}
