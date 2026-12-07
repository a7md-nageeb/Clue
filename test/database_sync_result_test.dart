import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/core/database/database.dart';
import 'package:forgotten_things/core/database/note_backup.dart';
import 'package:forgotten_things/core/sync/item_conflict.dart';
import 'package:forgotten_things/core/sync/item_sync_download.dart';
import 'package:forgotten_things/core/sync/item_sync_payload.dart';
import 'package:forgotten_things/core/widgets/note_surface_key.dart';

void main() {
  const id = 'note';
  const userId = 'account';
  final editTime = DateTime.utc(2026, 11, 22, 12);

  late Directory directory;
  late File file;
  late AppDatabase db;
  late Item pending;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('clue-sync-test-');
    file = File('${directory.path}/test.sqlite');
    db = AppDatabase.forTesting(NativeDatabase(file));
    await db.saveItem(
      Item(
        id: id,
        userId: userId,
        title: 'Note',
        content: 'First version',
        searchTitle: 'note',
        searchContent: 'first version',
        isPinned: false,
        showInMenuBar: true,
        showArchivedInMenuBar: false,
        createdAt: editTime,
        updatedAt: editTime,
        syncStatus: 'pending_update',
      ),
    );
    pending = (await db.getPendingSyncItemsForUser(userId)).single;
  });

  tearDown(() async {
    await db.close();
    await directory.delete(recursive: true);
  });

  test(
    'a full local database reports a failed save and preserves saved notes',
    () async {
      final pages = (await db.customSelect('PRAGMA page_count').getSingle())
          .read<int>('page_count');
      await db.customStatement('PRAGMA max_page_count = $pages');
      await expectLater(
        db.saveItem(pending.copyWith(id: 'too-large', content: 'x' * 1048576)),
        throwsA(anything),
      );
      expect(await db.getItem('too-large'), isNull);
      expect((await db.getItem(id))!.content, 'First version');
    },
  );

  test(
    'backup round trip preserves local notes, archive state and Unicode',
    () async {
      await db.saveItem(
        pending.copyWith(
          id: 'archived',
          title: 'ملاحظة',
          content: 'Private offline text',
          archivedAt: Value(editTime),
        ),
      );
      await db.saveItem(
        pending.copyWith(id: 'guest', userId: const Value(null)),
      );
      await db.saveItem(
        pending.copyWith(id: 'deleted', deletedAt: Value(editTime)),
      );
      await db.saveItem(
        pending.copyWith(id: 'other', userId: const Value('other')),
      );

      final backup = encodeNoteBackup(await db.notesForBackup(userId));
      expect(backup, isNot(contains('"user_id"')));
      final recovered = decodeNoteBackup(backup, null);
      expect(recovered, hasLength(2));
      expect(
        recovered.every(
          (note) => note.userId == null && note.serverRevision == null,
        ),
        isTrue,
      );
      expect(recovered.map((note) => note.id), isNot(contains(id)));
      await db.restoreBackup(recovered);
      final local = await db.notesForBackup(null);
      expect(local, hasLength(3));
      final archived = local.singleWhere((note) => note.title == 'ملاحظة');
      expect(archived.content, 'Private offline text');
      expect(
        archived.archivedAt?.millisecondsSinceEpoch,
        editTime.millisecondsSinceEpoch,
      );
      expect(archived.syncStatus, 'synced');
      expect((await db.getItem(id))!.content, 'First version');

      final accountCopies = decodeNoteBackup(backup, 'destination');
      await db.restoreBackup(accountCopies);
      expect(await db.getPendingSyncItemsForUser('destination'), hasLength(2));
    },
  );

  test('backup restore rolls back every insert if one insert fails', () async {
    final backup = encodeNoteBackup(await db.notesForBackup(userId));
    final restored = decodeNoteBackup(backup, userId);
    final collision = restored.single.copyWith(id: id);
    await expectLater(
      db.restoreBackup([...restored, collision]),
      throwsA(anything),
    );
    expect(await db.getItem(restored.single.id), isNull);
    expect((await db.getItem(id))!.content, 'First version');
    expect(
      () => decodeNoteBackup(
        '{"format":"clue-notes","version":2,"notes":[]}',
        null,
      ),
      throwsFormatException,
    );
    expect(
      () => decodeNoteBackup(
        '{"format":"clue-notes","version":1,"notes":[{}]}',
        null,
      ),
      throwsFormatException,
    );
  });

  test(
    'SQL search, category counts and page limits follow local edits',
    () async {
      await db.saveItem(
        pending.copyWith(
          title: 'ÄPFEL 100%_done',
          content: 'offline',
          icon: const Value('book'),
        ),
      );
      for (var i = 0; i < 105; i++) {
        await db.saveItem(
          pending.copyWith(
            id: 'page-$i',
            content: 'offline $i',
            syncStatus: 'synced',
          ),
        );
      }
      await db.saveItem(
        pending.copyWith(id: 'guest', userId: const Value(null)),
      );
      await db.saveItem(
        pending.copyWith(id: 'archived', archivedAt: Value(editTime)),
      );
      await db.saveItem(
        pending.copyWith(id: 'deleted', deletedAt: Value(editTime)),
      );

      Future<List<Item>> page(
        int limit, {
        String search = '',
        String? category,
      }) => db
          .watchNotePage(
            userId,
            search: search,
            category: category,
            limit: limit,
          )
          .first;
      expect(await db.watchCategoryCounts(userId).first, {
        'book': 1,
        'note': 105,
      });
      expect((await page(50)).length, 50);
      final larger = await page(100);
      expect(larger.map((note) => note.id).toSet(), hasLength(100));
      expect(
        (await page(50)).map((note) => note.id),
        larger.take(50).map((note) => note.id),
      );
      expect((await page(50, search: 'äpfel 100%_')).single.id, id);
      expect(await page(50, search: '%missing'), isEmpty);
      expect((await page(50, category: 'book')).single.id, id);
      expect(await page(50, search: 'no match', category: 'book'), isEmpty);

      await db.saveItem(
        (await db.getItem(id))!.copyWith(content: 'Unique updated text'),
      );
      expect((await page(50, search: 'UPDATED TEXT')).single.id, id);
    },
  );

  test('upgrading search fields backfills existing Unicode notes', () async {
    await db.saveItem(pending.copyWith(title: 'ÄPFEL', content: 'Old text'));
    await db.customStatement('ALTER TABLE items DROP COLUMN search_title');
    await db.customStatement('ALTER TABLE items DROP COLUMN search_content');
    await db.customStatement('PRAGMA user_version = 8');
    await db.close();
    db = AppDatabase.forTesting(NativeDatabase(file));
    final matches = await db
        .watchNotePage(userId, search: 'äpfel', category: null, limit: 50)
        .first;
    expect(matches.single.content, 'Old text');
  });

  test(
    'native snapshot keys ignore acknowledgements but include displayed changes',
    () {
      expect(
        noteSurfaceKeys([pending]),
        noteSurfaceKeys([
          pending.copyWith(
            syncStatus: 'synced',
            serverRevision: const Value(2),
          ),
        ]),
      );
      expect(
        noteSurfaceKeys([pending]),
        isNot(noteSurfaceKeys([pending.copyWith(content: 'Changed')])),
      );
      expect(
        noteSurfaceKeys([pending]),
        isNot(
          noteSurfaceKeys([pending.copyWith(userId: const Value('other'))]),
        ),
      );
    },
  );

  test(
    'upgrading a version 7 database adds indexes and preserves offline edits',
    () async {
      for (final name in [
        'items_active_order',
        'items_archive_order',
        'items_pending_sync',
      ]) {
        await db.customStatement('DROP INDEX $name');
      }
      await db.customStatement('ALTER TABLE items DROP COLUMN search_title');
      await db.customStatement('ALTER TABLE items DROP COLUMN search_content');
      await db.customStatement('PRAGMA user_version = 7');
      await db.close();
      db = AppDatabase.forTesting(NativeDatabase(file));
      expect(
        (await db.getPendingSyncItemsForUser(userId)).single.content,
        'First version',
      );
      final indexes = await db.customSelect("PRAGMA index_list('items')").get();
      expect(
        indexes.map((row) => row.read<String>('name')),
        containsAll([
          'items_active_order',
          'items_archive_order',
          'items_pending_sync',
        ]),
      );
    },
  );

  test(
    'local list queries use indexes without sorting the whole table',
    () async {
      final queries = {
        'items_active_order':
            "SELECT * FROM items WHERE user_id = 'account' "
            'AND deleted_at IS NULL AND archived_at IS NULL '
            'ORDER BY is_pinned DESC, created_at DESC',
        'items_archive_order':
            "SELECT * FROM items WHERE user_id = 'account' "
            'AND deleted_at IS NULL AND archived_at IS NOT NULL ORDER BY archived_at DESC',
        'items_pending_sync':
            "SELECT * FROM items WHERE user_id = 'account' "
            "AND sync_status != 'synced'",
      };
      for (final entry in queries.entries) {
        final plan = await db
            .customSelect('EXPLAIN QUERY PLAN ${entry.value}')
            .get();
        final details = plan
            .map((row) => row.read<String>('detail'))
            .join('\n');
        expect(details, contains(entry.key));
        expect(details, isNot(contains('USE TEMP B-TREE')));
      }
    },
  );

  test(
    'sign-out removal clears just the selected account and its cursor',
    () async {
      const otherUser = 'other-account';
      final cloudNote = pending.copyWith(
        id: 'cloud',
        serverRevision: const Value(1),
        syncStatus: 'synced',
        archivedAt: Value(editTime),
      );
      final guest = pending.copyWith(id: 'guest', userId: const Value(null));
      final otherNote = cloudNote.copyWith(
        id: 'other',
        userId: const Value(otherUser),
      );
      await db.saveItem(guest);
      await db.applySyncPage(userId, cursor: 42, remoteItems: [cloudNote]);
      await db.applySyncPage(otherUser, cursor: 77, remoteItems: [otherNote]);
      await db.saveItem(
        cloudNote.copyWith(id: 'deleted', deletedAt: Value(editTime)),
      );

      expect(
        await db.removeLocalAccountData(userId, approvedPending: 1),
        isTrue,
      );
      expect(await db.getItem(id), isNull);
      expect(await db.getItem('cloud'), isNull);
      expect(await db.getItem('deleted'), isNull);
      expect(await db.readSyncCursor(userId), 0);
      expect(await db.readSyncCursor(otherUser), 77);
      expect((await db.getItem(otherNote.id))!.content, otherNote.content);
      expect((await db.getItem(guest.id))!.content, guest.content);

      // Signing back in starts a fresh pull.
      await db.applySyncPage(userId, cursor: 42, remoteItems: [cloudNote]);
      expect((await db.getItem(cloudNote.id))!.content, cloudNote.content);
    },
  );

  test(
    'local removal pauses if pending changes exceed the approved count',
    () async {
      await db.applySyncPage(userId, cursor: 42, remoteItems: []);
      expect(
        await db.removeLocalAccountData(userId, approvedPending: 0),
        isFalse,
      );
      expect(
        (await db.getPendingSyncItemsForUser(userId)).single.content,
        pending.content,
      );
      expect(await db.readSyncCursor(userId), 42);
    },
  );

  test('a version 4 database keeps pending edits after upgrading', () async {
    await db.customStatement('DROP TABLE item_sync_checkpoints');
    await db.customStatement('ALTER TABLE items DROP COLUMN server_revision');
    for (final name in [
      'items_active_order',
      'items_archive_order',
      'items_pending_sync',
    ]) {
      await db.customStatement('DROP INDEX $name');
    }
    await db.customStatement('ALTER TABLE items DROP COLUMN search_title');
    await db.customStatement('ALTER TABLE items DROP COLUMN search_content');
    await db.customStatement('PRAGMA user_version = 4');
    await db.close();
    db = AppDatabase.forTesting(NativeDatabase(file));

    final queued = (await db.getPendingSyncItemsForUser(userId)).single;
    expect(queued.content, 'First version');
    expect(queued.serverRevision, isNull);
    expect(await db.readSyncCursor(userId), 0);
  });

  test('guest import moves only selected, live guest notes', () async {
    Item guest(String id) => pending.copyWith(
      id: id,
      userId: const Value(null),
      syncStatus: 'synced',
    );
    await db.saveItem(guest('selected').copyWith(archivedAt: Value(editTime)));
    await db.saveItem(guest('left-on-device'));
    await db.saveItem(
      guest('legacy-deleted').copyWith(deletedAt: Value(editTime)),
    );

    final available = await db.watchGuestItems().first;
    expect(
      available.map((note) => note.id),
      unorderedEquals(['selected', 'left-on-device']),
    );
    expect(await db.importGuestItems(userId, {}), 0);
    expect((await db.getItem('selected'))!.userId, isNull);

    const anotherAccount = 'another-account';
    expect(
      await db.importGuestItems(anotherAccount, {
        'selected',
        'legacy-deleted',
        id,
      }),
      1,
    );
    expect((await db.getItem('selected'))!.userId, anotherAccount);
    expect((await db.getItem('selected'))!.archivedAt, isNotNull);
    expect(
      (await db.getPendingSyncItemsForUser(anotherAccount)).single.id,
      'selected',
    );
    expect((await db.getItem('left-on-device'))!.userId, isNull);
    expect((await db.getItem('legacy-deleted'))!.userId, isNull);
    expect((await db.getItem(id))!.userId, userId);
  });

  test('deleting and undoing a guest note stays local', () async {
    final guest = pending.copyWith(id: 'guest', userId: const Value(null));
    await db.saveItem(guest);

    await db.deleteGuestItem(guest.id);
    expect(await db.getItem(guest.id), isNull);
    expect(await db.importGuestItems(userId, {guest.id}), 0);

    await db.restoreDeletedItem(guest, null);
    final restored = (await db.watchGuestItems().first).single;
    expect(restored.content, guest.content);
    expect(restored.syncStatus, 'synced');
    expect((await db.getPendingSyncItemsForUser(userId)).single.id, id);
  });

  test('upgrading removes previously deleted guest notes', () async {
    final guest = pending.copyWith(
      id: 'guest',
      userId: const Value(null),
      deletedAt: Value(editTime),
      syncStatus: 'pending_delete',
    );
    await db.saveItem(guest);
    await db.saveItem(
      guest.copyWith(
        id: 'live-guest',
        deletedAt: const Value(null),
        syncStatus: 'synced',
      ),
    );
    for (final name in [
      'items_active_order',
      'items_archive_order',
      'items_pending_sync',
    ]) {
      await db.customStatement('DROP INDEX $name');
    }
    await db.customStatement('ALTER TABLE items DROP COLUMN search_title');
    await db.customStatement('ALTER TABLE items DROP COLUMN search_content');
    await db.customStatement('PRAGMA user_version = 6');
    await db.close();
    db = AppDatabase.forTesting(NativeDatabase(file));

    expect(await db.getItem(guest.id), isNull);
    expect((await db.watchGuestItems().first).single.id, 'live-guest');
    expect(await db.getItem(id), isNotNull);
  });

  test(
    'Undo restores the complete note after the server clears its content',
    () async {
      final original = pending.copyWith(
        archivedAt: Value(editTime),
        isPinned: true,
      );
      await db.saveItem(
        original.copyWith(
          title: '',
          content: '',
          isPinned: false,
          archivedAt: const Value(null),
          deletedAt: Value(editTime),
          serverRevision: const Value(2),
          syncStatus: 'synced',
        ),
      );

      await db.restoreDeletedItem(original, userId);
      final restored = (await db.getPendingSyncItemsForUser(userId)).single;
      expect(restored.deletedAt, isNull);
      expect(restored.title, original.title);
      expect(restored.content, original.content);
      expect(restored.isPinned, isTrue);
      expect(
        restored.archivedAt?.millisecondsSinceEpoch,
        editTime.millisecondsSinceEpoch,
      );
      expect(restored.serverRevision, 2);
    },
  );

  test(
    'a large download resumes after restart and fetches later changes',
    () async {
      final library = <ItemSyncChange>[
        for (var cursor = 1; cursor <= 1005; cursor++)
          (
            cursor: cursor,
            item: pending.copyWith(
              id: 'cloud-$cursor',
              serverRevision: const Value(1),
              syncStatus: 'synced',
              deletedAt: cursor == 1005 ? Value(editTime) : const Value(null),
            ),
          ),
      ];
      final requests = <int>[];
      Future<void> download({int? failAfter}) => downloadItemChanges(
        database: db,
        userId: userId,
        isCurrentAccount: () => true,
        fetchPage: (after) async {
          requests.add(after);
          if (after == failAfter) {
            throw const SocketException('Connection lost');
          }
          return library
              .where((entry) => entry.cursor > after)
              .take(200)
              .toList();
        },
      );

      await expectLater(
        download(failAfter: 400),
        throwsA(isA<SocketException>()),
      );
      expect(requests, [0, 200, 400]);
      expect(await db.readSyncCursor(userId), 400);

      await db.close();
      db = AppDatabase.forTesting(NativeDatabase(file));
      requests.clear();
      await download();
      expect(requests, [400, 600, 800, 1000, 1005]);
      expect(await db.readSyncCursor(userId), 1005);
      expect(await db.readSyncCursor('other-account'), 0);
      expect(await db.getItem('cloud-1005'), isNull);
      expect(await db.watchActiveItemsForUser(userId).first, hasLength(1005));

      final existing = (await db.getItem('cloud-1'))!;
      library
        ..removeAt(0)
        ..add((
          cursor: 1006,
          item: existing.copyWith(
            serverRevision: const Value(2),
            deletedAt: Value(editTime),
          ),
        ));
      requests.clear();
      await download();
      expect(requests, [1005, 1006]);
      expect((await db.getItem('cloud-1'))!.deletedAt, isNotNull);
      expect(await db.watchActiveItemsForUser(userId).first, hasLength(1004));
    },
  );

  test('an invalid page does not advance the account checkpoint', () async {
    final ownNote = pending.copyWith(
      id: 'cloud-note',
      serverRevision: const Value(1),
      syncStatus: 'synced',
    );
    await expectLater(
      downloadItemChanges(
        database: db,
        userId: userId,
        isCurrentAccount: () => true,
        fetchPage: (_) async => [
          (cursor: 1, item: ownNote),
          (
            cursor: 2,
            item: ownNote.copyWith(userId: const Value('other-account')),
          ),
        ],
      ),
      throwsFormatException,
    );
    expect(await db.readSyncCursor(userId), 0);
    expect(await db.getItem('cloud-note'), isNull);
  });

  test('acknowledging an upload rebases an edit made in flight', () async {
    final nextEdit = pending.copyWith(content: 'Second version');
    await db.saveItem(nextEdit);

    await db.acknowledgeUpload(
      pending,
      pending.copyWith(serverRevision: const Value(1), syncStatus: 'synced'),
    );

    final nextUpload = (await db.getPendingSyncItemsForUser(userId)).single;
    expect(nextUpload.serverRevision, 1);
    expect(nextUpload.content, 'Second version');
  });

  test(
    'a stale deletion retains both the server edit and a review copy',
    () async {
      await db.softDeleteItem(id);
      final sentDelete = (await db.getItem(id))!;
      final remote = pending.copyWith(
        content: 'Edited on another device',
        serverRevision: const Value(2),
        syncStatus: 'synced',
      );
      final conflict = makeItemConflictCopy(sentDelete);

      expect(
        await db.applySyncResult(
          id,
          expected: sentDelete,
          replacement: remote,
          conflictCopy: conflict,
        ),
        isTrue,
      );
      expect((await db.getItem(id))!.content, 'Edited on another device');
      final reviewCopy = (await db.getPendingSyncItemsForUser(userId)).single;
      expect(reviewCopy.title, 'Delete conflict — Note');
      expect(reviewCopy.content, 'First version');
      expect(reviewCopy.deletedAt, isNull);
      expect(reviewCopy.serverRevision, isNull);
    },
  );

  test('a remote deletion leaves an offline edit recoverable', () async {
    final tombstone = pending.copyWith(
      deletedAt: Value(editTime),
      serverRevision: const Value(2),
      syncStatus: 'synced',
    );
    final conflict = makeItemConflictCopy(pending);

    expect(
      await db.applySyncResult(
        id,
        expected: pending,
        replacement: tombstone,
        conflictCopy: conflict,
      ),
      isTrue,
    );
    expect((await db.getItem(id))!.deletedAt, isNotNull);
    final reviewCopy = (await db.getPendingSyncItemsForUser(userId)).single;
    expect(reviewCopy.title, 'Conflict copy — Note');
    expect(reviewCopy.content, 'First version');
    expect(reviewCopy.deletedAt, isNull);
  });

  test(
    'SQLite timestamps keep their UTC instants in the sync payload',
    () async {
      final archivedAt = editTime.add(const Duration(minutes: 1));
      final deletedAt = editTime.add(const Duration(minutes: 2));
      await db.saveItem(
        pending.copyWith(
          updatedAt: deletedAt,
          archivedAt: Value(archivedAt),
          deletedAt: Value(deletedAt),
        ),
      );

      final readBack = (await db.getItem(id))!;
      final payload = itemSyncPayload(readBack);
      expect(payload['created_at'], '2026-11-22T12:00:00.000Z');
      expect(payload['updated_at'], '2026-11-22T12:02:00.000Z');
      expect(payload['archived_at'], '2026-11-22T12:01:00.000Z');
      expect(itemDeletionPayload(readBack), {
        'id': id,
        'user_id': userId,
        'deleted_at': '2026-11-22T12:02:00.000Z',
      });
      final activePayload = itemSyncPayload(pending);
      expect(activePayload['archived_at'], isNull);
      expect(activePayload['deleted_at'], isNull);
    },
  );

  test(
    'a late acknowledgement preserves a second edit after restart',
    () async {
      // Both edits can round-trip through SQLite with the same timestamp.
      await db.saveItem(pending.copyWith(content: 'Second version'));

      expect(
        await db.applySyncResult(
          id,
          expected: pending,
          replacement: pending.copyWith(syncStatus: 'synced'),
        ),
        isFalse,
      );

      await db.close();
      db = AppDatabase.forTesting(NativeDatabase(file));
      final nextUpload = (await db.getPendingSyncItemsForUser(userId)).single;
      expect(nextUpload.content, 'Second version');
      expect(
        await db.applySyncResult(
          id,
          expected: nextUpload,
          replacement: nextUpload.copyWith(syncStatus: 'synced'),
        ),
        isTrue,
      );
      expect(await db.getPendingSyncItemsForUser(userId), isEmpty);
      expect((await db.getItem(id))!.content, 'Second version');
    },
  );

  test('a late delete acknowledgement preserves Undo', () async {
    await db.softDeleteItem(id);
    final sentDelete = (await db.getPendingSyncItemsForUser(userId)).single;
    await db.saveItem(
      sentDelete.copyWith(
        deletedAt: const Value(null),
        syncStatus: 'pending_update',
      ),
    );

    expect(await db.applySyncResult(id, expected: sentDelete), isFalse);
    final nextUpload = (await db.getPendingSyncItemsForUser(userId)).single;
    expect(nextUpload.deletedAt, isNull);
    expect(nextUpload.content, 'First version');

    await db.softDeleteItem(id);
    final newDelete = (await db.getPendingSyncItemsForUser(userId)).single;
    expect(await db.applySyncResult(id, expected: newDelete), isTrue);
    expect(await db.getItem(id), isNull);
  });

  test('a stale pull preserves a newly queued local edit', () async {
    final synced = pending.copyWith(syncStatus: 'synced');
    await db.saveItem(synced);
    final localAtMerge = (await db.getItem(id))!;
    await db.saveItem(pending.copyWith(content: 'Local edit'));

    expect(
      await db.applySyncResult(
        id,
        expected: localAtMerge,
        replacement: synced.copyWith(content: 'Remote edit'),
      ),
      isFalse,
    );
    expect(await db.applySyncResult(id, expected: localAtMerge), isFalse);
    expect((await db.getItem(id))!.content, 'Local edit');
  });

  test(
    'pending counts reflect only the selected account and its retries',
    () async {
      const otherUser = 'other-account';
      await db.saveItem(
        pending.copyWith(id: 'other-note', userId: const Value(otherUser)),
      );
      await db.saveItem(
        pending.copyWith(id: 'guest-note', userId: const Value(null)),
      );
      final count = db.pendingSyncCount(userId);
      final updates = StreamIterator(count.watchSingle().distinct());
      addTearDown(updates.cancel);
      expect(await updates.moveNext(), isTrue);
      expect(updates.current, 1);

      // A download can succeed while this item is still waiting to upload.
      await db.applySyncResult(
        'downloaded-note',
        replacement: pending.copyWith(
          id: 'downloaded-note',
          syncStatus: 'synced',
        ),
      );
      expect(await count.getSingle(), 1);

      // Only the retry acknowledgement clears the pending change.
      await db.applySyncResult(
        id,
        expected: pending,
        replacement: pending.copyWith(syncStatus: 'synced'),
      );
      expect(await updates.moveNext(), isTrue);
      expect(updates.current, 0);
      expect(await db.pendingSyncCount(otherUser).getSingle(), 1);
    },
  );
}
