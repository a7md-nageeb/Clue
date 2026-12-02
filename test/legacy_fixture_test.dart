// Writes docs/native-migration/fixtures/legacy-drift-v9.sqlite, a database
// created by this app's real Drift schema, and backup-v1.json, a backup
// exported by this app, for the native tests in apple/ClueKit. Run when the schema changes:
//
//   CLUE_WRITE_LEGACY_FIXTURE=1 flutter test test/legacy_fixture_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/core/database/database.dart';
import 'package:forgotten_things/core/database/note_backup.dart';

const _path = 'docs/native-migration/fixtures/legacy-drift-v9.sqlite';
const _backupPath = 'docs/native-migration/fixtures/backup-v1.json';

void main() {
  test(
    'write the legacy Drift fixture',
    () async {
      final file = File(_path);
      if (file.existsSync()) file.deleteSync();
      final db = AppDatabase.forTesting(NativeDatabase(file));
      final t0 = DateTime.utc(2026, 11, 22, 12);
      final t1 = DateTime.utc(2026, 11, 22, 13);

      Item note(String id, {String? userId = 'u1'}) => Item(
        id: id,
        userId: userId,
        title: 'Title $id',
        content: 'Content $id',
        searchTitle: '',
        searchContent: '',
        isPinned: false,
        showInMenuBar: true,
        showArchivedInMenuBar: false,
        createdAt: t0,
        updatedAt: t0,
        syncStatus: 'synced',
      );

      await db.saveItem(
        note('synced').copyWith(
          icon: const Value('cart'),
          isPinned: true,
          serverRevision: const Value(3),
        ),
      );
      await db.saveItem(
        note('pending-edit').copyWith(
          content: 'Unsynced text',
          updatedAt: t1,
          serverRevision: const Value(2),
          syncStatus: 'pending_update',
        ),
      );
      await db.saveItem(
        note('pending-insert').copyWith(syncStatus: 'pending_insert'),
      );
      await db.saveItem(
        note('pending-delete').copyWith(
          deletedAt: Value(t1),
          updatedAt: t1,
          serverRevision: const Value(5),
          syncStatus: 'pending_delete',
        ),
      );
      await db.saveItem(
        note('archived').copyWith(
          archivedAt: Value(t1),
          showArchivedInMenuBar: true,
          showInMenuBar: false,
          serverRevision: const Value(1),
        ),
      );
      await db.saveItem(
        note('guest', userId: null).copyWith(title: 'ملاحظة', content: 'Ünïcode'),
      );
      await db.applySyncPage('u1', cursor: 42, remoteItems: const []);
      final backup = encodeNoteBackup(await db.notesForBackup('u1'));
      File(_backupPath).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(jsonDecode(backup)),
      );
      await db.close();
    },
    skip: Platform.environment['CLUE_WRITE_LEGACY_FIXTURE'] == null
        ? 'Set CLUE_WRITE_LEGACY_FIXTURE=1 to regenerate the fixture'
        : false,
  );
}
