import 'package:drift/drift.dart';
import 'connection/connection.dart' as conn;

part 'database.g.dart';

@TableIndex.sql(
  'CREATE INDEX items_active_order ON items '
  '(user_id, is_pinned DESC, created_at DESC) '
  'WHERE deleted_at IS NULL AND archived_at IS NULL',
)
@TableIndex.sql(
  'CREATE INDEX items_archive_order ON items (user_id, archived_at DESC) '
  'WHERE deleted_at IS NULL AND archived_at IS NOT NULL',
)
@TableIndex.sql(
  "CREATE INDEX items_pending_sync ON items (user_id) WHERE sync_status != 'synced'",
)
class Items extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get content => text()();
  TextColumn get searchTitle => text().withDefault(const Constant(''))();
  TextColumn get searchContent => text().withDefault(const Constant(''))();
  TextColumn get icon => text().nullable()();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get showInMenuBar => boolean().withDefault(const Constant(true))();
  BoolColumn get showArchivedInMenuBar =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  IntColumn get serverRevision => integer().nullable()();
  TextColumn get syncStatus =>
      text()(); // 'synced', 'pending_insert', 'pending_update', 'pending_delete'

  @override
  Set<Column> get primaryKey => {id};
}

class ItemSyncCheckpoints extends Table {
  TextColumn get userId => text()();
  IntColumn get cursor => integer()();

  @override
  Set<Column> get primaryKey => {userId};
}

@DriftDatabase(tables: [Items, ItemSyncCheckpoints])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(conn.connect());
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await customStatement(
          'ALTER TABLE items ADD COLUMN show_in_menu_bar INTEGER NOT NULL DEFAULT 1',
        );
      }
      if (from < 3) {
        await customStatement(
          'ALTER TABLE items ADD COLUMN archived_at INTEGER',
        );
      }
      if (from < 4) {
        await customStatement(
          'ALTER TABLE items ADD COLUMN show_archived_in_menu_bar INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (from < 5) {
        await m.addColumn(items, items.serverRevision);
      }
      if (from < 6) {
        await m.createTable(itemSyncCheckpoints);
      }
      if (from < 7) {
        await customStatement(
          "DELETE FROM items WHERE user_id IS NULL "
          "AND (deleted_at IS NOT NULL OR sync_status = 'pending_delete')",
        );
      }
      if (from < 8) {
        await m.createIndex(itemsActiveOrder);
        await m.createIndex(itemsArchiveOrder);
        await m.createIndex(itemsPendingSync);
      }
      if (from < 9) {
        await m.addColumn(items, items.searchTitle);
        await m.addColumn(items, items.searchContent);
        String? after;
        while (true) {
          final query = select(items)
            ..orderBy([(t) => OrderingTerm.asc(t.id)])
            ..limit(200);
          if (after != null) query.where((t) => t.id.isBiggerThanValue(after!));
          final existing = await query.get();
          if (existing.isEmpty) break;
          await batch((batch) {
            for (final item in existing) {
              batch.update(
                items,
                ItemsCompanion(
                  searchTitle: Value(item.title.toLowerCase()),
                  searchContent: Value(item.content.toLowerCase()),
                ),
                where: (t) => t.id.equals(item.id),
              );
            }
          });
          after = existing.last.id;
        }
      }
    },
  );

  // Query active items for the current signed-in user, or guest items when
  // there is no user.
  Stream<List<Item>> watchActiveItemsForUser(String? userId) {
    return (select(items)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                t.archivedAt.isNull() &
                (userId == null ? t.userId.isNull() : t.userId.equals(userId)),
          )
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.isPinned, mode: OrderingMode.desc),
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  Stream<List<Item>> watchNotePage(
    String? userId, {
    required String search,
    required String? category,
    required int limit,
  }) {
    final query = select(items)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            t.archivedAt.isNull() &
            (userId == null ? t.userId.isNull() : t.userId.equals(userId)),
      );
    final term = search.trim().toLowerCase();
    if (term.isNotEmpty) {
      query.where(
        (t) =>
            FunctionCallExpression<int>('instr', [
              t.searchTitle,
              Variable(term),
            ]).isBiggerThanValue(0) |
            FunctionCallExpression<int>('instr', [
              t.searchContent,
              Variable(term),
            ]).isBiggerThanValue(0),
      );
    }
    if (category != null) {
      query.where(
        (t) => coalesce([t.icon, const Constant('note')]).equals(category),
      );
    }
    query
      ..orderBy([
        (t) => OrderingTerm.desc(t.isPinned),
        (t) => OrderingTerm.desc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ])
      ..limit(limit);
    return query.watch();
  }

  Stream<Map<String, int>> watchCategoryCounts(String? userId) {
    final category = coalesce([items.icon, const Constant('note')]);
    final count = countAll();
    final query = selectOnly(items)
      ..addColumns([category, count])
      ..where(
        items.deletedAt.isNull() &
            items.archivedAt.isNull() &
            (userId == null
                ? items.userId.isNull()
                : items.userId.equals(userId)),
      )
      ..groupBy([category])
      ..orderBy([OrderingTerm.asc(category)]);
    return query.watch().map(
      (rows) => {for (final row in rows) row.read(category)!: row.read(count)!},
    );
  }

  Stream<List<Item>> watchArchivedItemsForUser(String? userId) {
    return (select(items)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                t.archivedAt.isNotNull() &
                (userId == null ? t.userId.isNull() : t.userId.equals(userId)),
          )
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.archivedAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  /// Notes that belong in the macOS menu bar. Archived notes stay out unless
  /// the user turns the menu bar back on for that note.
  Stream<List<Item>> watchMenuBarItemsForUser(String? userId) {
    return (select(items)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                (userId == null ? t.userId.isNull() : t.userId.equals(userId)) &
                ((t.archivedAt.isNull() & t.showInMenuBar.equals(true)) |
                    (t.archivedAt.isNotNull() &
                        t.showArchivedInMenuBar.equals(true))),
          )
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.isPinned, mode: OrderingMode.desc),
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .watch();
  }

  // Get single item by id
  Future<Item?> getItem(String id) {
    return (select(items)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  Future<List<Item>> notesForBackup(String? userId) {
    return (select(items)..where(
          (t) =>
              t.deletedAt.isNull() &
              t.syncStatus.isNotValue('pending_delete') &
              (userId == null ? t.userId.isNull() : t.userId.equals(userId)),
        ))
        .get();
  }

  Future<void> restoreBackup(List<Item> notes) => transaction(() async {
    // Insert rather than upsert, so an ID collision cannot replace a note.
    await batch(
      (batch) => batch.insertAll(
        items,
        notes.map((note) => _searchable(note.toCompanion(false))).toList(),
      ),
    );
  });

  Stream<List<Item>> watchGuestItems() {
    return (select(items)
          ..where(
            (t) =>
                t.userId.isNull() &
                t.deletedAt.isNull() &
                t.syncStatus.isNotValue('pending_delete'),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<int> importGuestItems(String userId, Set<String> ids) {
    return transaction(() async {
      final changes = ItemsCompanion(
        userId: Value(userId),
        updatedAt: Value(DateTime.now().toUtc()),
        syncStatus: const Value('pending_insert'),
      );
      var imported = 0;
      for (final id in ids) {
        imported +=
            await (update(items)..where(
                  (t) =>
                      t.id.equals(id) &
                      t.userId.isNull() &
                      t.deletedAt.isNull() &
                      t.syncStatus.isNotValue('pending_delete'),
                ))
                .write(changes);
      }
      return imported;
    });
  }

  // Get pending sync items for the current signed-in user only.
  Future<List<Item>> getPendingSyncItemsForUser(String userId) {
    return (select(items)..where(
          (t) => t.syncStatus.isNotValue('synced') & t.userId.equals(userId),
        ))
        .get();
  }

  Selectable<int> pendingSyncCount(String userId) {
    final count = countAll();
    final query = selectOnly(items)
      ..addColumns([count])
      ..where(
        items.syncStatus.isNotValue('synced') & items.userId.equals(userId),
      );
    return query.map((row) => row.read(count)!);
  }

  Future<bool> removeLocalAccountData(
    String userId, {
    required int approvedPending,
  }) {
    return transaction(() async {
      if (await pendingSyncCount(userId).getSingle() > approvedPending) {
        return false;
      }
      await (delete(items)..where((t) => t.userId.equals(userId))).go();
      await (delete(
        itemSyncCheckpoints,
      )..where((t) => t.userId.equals(userId))).go();
      return true;
    });
  }

  Future<int> readSyncCursor(String userId) async {
    final checkpoint = await (select(
      itemSyncCheckpoints,
    )..where((t) => t.userId.equals(userId))).getSingleOrNull();
    return checkpoint?.cursor ?? 0;
  }

  Future<void> applySyncPage(
    String userId, {
    required int cursor,
    required List<Item> remoteItems,
  }) {
    return transaction(() async {
      if (cursor <= await readSyncCursor(userId)) return;

      final localItems = await (select(
        items,
      )..where((t) => t.id.isIn(remoteItems.map((item) => item.id)))).get();
      final localById = {for (final item in localItems) item.id: item};
      final updates = <ItemsCompanion>[];
      for (final remote in remoteItems) {
        final local = localById[remote.id];
        if (local == null) {
          if (remote.deletedAt == null) {
            updates.add(_searchable(remote.toCompanion(false)));
          }
        } else if (local.userId == userId &&
            local.syncStatus == 'synced' &&
            (local.serverRevision == null ||
                remote.serverRevision! > local.serverRevision!)) {
          updates.add(_searchable(remote.toCompanion(false)));
        }
      }
      // Pending notes keep their original revision. The next upload checks
      // that revision against the current server row, including deletions.
      await batch((batch) => batch.insertAllOnConflictUpdate(items, updates));
      await into(itemSyncCheckpoints).insertOnConflictUpdate(
        ItemSyncCheckpoint(userId: userId, cursor: cursor),
      );
    });
  }

  // Insert or update item.
  // A full [Item] is the desired row, so nulls must be written. Drift's
  // default insert skips null columns, which left archived_at set on unarchive.
  Future<void> saveItem(Insertable<Item> item) async {
    final companion = item is Item ? item.toCompanion(false) : item;
    await into(items).insertOnConflictUpdate(
      companion is ItemsCompanion ? _searchable(companion) : companion,
    );
  }

  ItemsCompanion _searchable(ItemsCompanion item) => item.copyWith(
    searchTitle: item.title.present
        ? Value(item.title.value.toLowerCase())
        : const Value.absent(),
    searchContent: item.content.present
        ? Value(item.content.value.toLowerCase())
        : const Value.absent(),
  );

  // Delete item locally (soft delete)
  Future<void> softDeleteItem(String id) async {
    final now = DateTime.now().toUtc();
    await (update(items)..where((t) => t.id.equals(id))).write(
      ItemsCompanion(
        deletedAt: Value(now),
        syncStatus: const Value('pending_delete'),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteGuestItem(String id) async {
    await (delete(
      items,
    )..where((t) => t.id.equals(id) & t.userId.isNull())).go();
  }

  Future<void> restoreDeletedItem(Item original, String? userId) {
    return transaction(() async {
      if (original.userId != userId) return;
      final current = await getItem(original.id);
      if (current != null &&
          (current.userId != userId || current.deletedAt == null)) {
        return;
      }

      // The original UI snapshot carries the content. An acknowledged cloud
      // tombstone retains only sync metadata, including its latest revision.
      await saveItem(
        original.copyWith(
          deletedAt: const Value(null),
          serverRevision: Value(
            current?.serverRevision ?? original.serverRevision,
          ),
          updatedAt: DateTime.now().toUtc(),
          syncStatus: userId == null ? 'synced' : 'pending_update',
        ),
      );
    });
  }

  /// Apply a sync result only while the exact local state it was based on
  /// is still current. The read and write share one SQLite transaction.
  Future<bool> applySyncResult(
    String id, {
    Item? expected,
    Item? replacement,
    Item? conflictCopy,
  }) {
    return transaction(() async {
      if (await getItem(id) != expected) return false;

      if (replacement == null) {
        await (delete(items)..where((t) => t.id.equals(id))).go();
      } else {
        await saveItem(replacement);
      }
      if (conflictCopy != null) {
        await into(items).insert(_searchable(conflictCopy.toCompanion(false)));
      }
      return true;
    });
  }

  Future<void> acknowledgeUpload(Item sent, Item remote) {
    return transaction(() async {
      final current = await getItem(sent.id);
      if (current == null ||
          current.userId != sent.userId ||
          current.serverRevision != sent.serverRevision) {
        return;
      }
      if (current == sent) {
        await saveItem(remote);
      } else {
        // A newer local edit is still pending, based on the upload just saved.
        await saveItem(
          current.copyWith(serverRevision: Value(remote.serverRevision)),
        );
      }
    });
  }
}
