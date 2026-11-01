import 'package:drift/drift.dart';
import 'connection/connection.dart' as conn;

part 'database.g.dart';

class Items extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get content => text()();
  TextColumn get icon => text().nullable()();
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();
  BoolColumn get showInMenuBar => boolean().withDefault(const Constant(true))();
  BoolColumn get showArchivedInMenuBar =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  DateTimeColumn get archivedAt => dateTime().nullable()();
  TextColumn get syncStatus =>
      text()(); // 'synced', 'pending_insert', 'pending_update', 'pending_delete'

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Items])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(conn.connect());

  @override
  int get schemaVersion => 4;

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

  // Get pending sync items for the current signed-in user only.
  Future<List<Item>> getPendingSyncItemsForUser(String userId) {
    return (select(items)..where(
          (t) => t.syncStatus.isNotValue('synced') & t.userId.equals(userId),
        ))
        .get();
  }

  // Insert or update item.
  // A full [Item] is the desired row, so nulls must be written. Drift's
  // default insert skips null columns, which left archived_at set on unarchive.
  Future<void> saveItem(Insertable<Item> item) async {
    await into(items).insertOnConflictUpdate(
      item is Item ? item.toCompanion(false) : item,
    );
  }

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

  // Hard delete item (used when purging from server/sync confirmed)
  Future<void> hardDeleteItem(String id) async {
    await (delete(items)..where((t) => t.id.equals(id))).go();
  }
}
