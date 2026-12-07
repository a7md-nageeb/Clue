// Runs the shared sync fixtures in docs/native-migration/fixtures against the
// Flutter implementation, which is the reference the native clients must match.
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/core/database/database.dart';
import 'package:forgotten_things/core/sync/item_sync_download.dart';
import 'package:forgotten_things/core/sync/item_sync_payload.dart';
import 'package:forgotten_things/core/sync/item_sync_upload.dart';

const _fixtures = 'docs/native-migration/fixtures';
const _timestampKeys = {
  'created_at',
  'updated_at',
  'deleted_at',
  'archived_at',
};

Map<String, dynamic> _load(String name) =>
    jsonDecode(File('$_fixtures/$name').readAsStringSync())
        as Map<String, dynamic>;

final _download = _load('download.json');
final _localDefaults = Map<String, dynamic>.from(
  _download['defaults']['local'] as Map,
);
final _remoteDefaults = Map<String, dynamic>.from(
  _download['defaults']['remote'] as Map,
);

Map<String, dynamic> _withDefaults(Map defaults, Map row) => {
  ...defaults,
  ...row.cast<String, dynamic>(),
};

DateTime? _time(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toUtc();

Item _localItem(Map row) {
  final j = _withDefaults(_localDefaults, row);
  return Item(
    id: j['id'] as String,
    userId: j['user_id'] as String?,
    title: j['title'] as String,
    content: j['content'] as String,
    searchTitle: (j['title'] as String).toLowerCase(),
    searchContent: (j['content'] as String).toLowerCase(),
    icon: j['icon'] as String?,
    isPinned: j['is_pinned'] as bool,
    showInMenuBar: j['show_in_menu_bar'] as bool,
    showArchivedInMenuBar: j['show_archived_in_menu_bar'] as bool,
    createdAt: _time(j['created_at'])!,
    updatedAt: _time(j['updated_at'])!,
    deletedAt: _time(j['deleted_at']),
    archivedAt: _time(j['archived_at']),
    serverRevision: j['server_revision'] as int?,
    syncStatus: j['sync_status'] as String,
  );
}

Map<String, dynamic> _remoteRow(Map row) => _withDefaults(_remoteDefaults, row);

/// A comparable view of a local row, with timestamps as UTC instants.
Map<String, Object?> _view(Item item, {bool isNew = false}) => {
  if (!isNew) 'id': item.id,
  'user_id': item.userId,
  'title': item.title,
  'content': item.content,
  'icon': item.icon,
  'is_pinned': item.isPinned,
  'show_in_menu_bar': item.showInMenuBar,
  'show_archived_in_menu_bar': item.showArchivedInMenuBar,
  if (!isNew) 'created_at': item.createdAt.toUtc().toIso8601String(),
  'updated_at': item.updatedAt.toUtc().toIso8601String(),
  'deleted_at': item.deletedAt?.toUtc().toIso8601String(),
  'archived_at': item.archivedAt?.toUtc().toIso8601String(),
  'server_revision': item.serverRevision,
  'sync_status': item.syncStatus,
};

Map<String, Object?> _normalizePayload(Map payload) => {
  for (final entry in payload.entries)
    entry.key as String: _timestampKeys.contains(entry.key)
        ? _time(entry.value)?.toIso8601String()
        : entry.value,
};

Future<void> _expectLocalRows(
  AppDatabase db,
  List expected,
  Set<String> knownIds,
) async {
  final rows = await db.select(db.items).get();
  for (final row in rows) {
    expect(row.searchTitle, row.title.toLowerCase());
    expect(row.searchContent, row.content.toLowerCase());
  }
  final known = rows.where((r) => knownIds.contains(r.id)).toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  final fresh = rows.where((r) => !knownIds.contains(r.id)).toList()
    ..sort((a, b) => a.title.compareTo(b.title));

  final expectedKnown = [
    for (final row in expected.cast<Map>())
      if (row['_new'] != true) _view(_localItem(row)),
  ]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
  final expectedFresh = [
    for (final row in expected.cast<Map>())
      if (row['_new'] == true)
        _view(_localItem({...row, 'id': '_'}..remove('_new')), isNew: true),
  ]..sort((a, b) => (a['title'] as String).compareTo(b['title'] as String));

  expect([for (final r in known) _view(r)], expectedKnown);
  expect([for (final r in fresh) _view(r, isNew: true)], expectedFresh);
}

void main() {
  late Directory directory;
  late AppDatabase db;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('clue-fixtures-');
    db = AppDatabase.forTesting(
      NativeDatabase(File('${directory.path}/test.sqlite')),
    );
  });

  tearDown(() async {
    await db.close();
    await directory.delete(recursive: true);
  });

  group('download', () {
    final userId = _download['user_id'] as String;
    for (final c in (_download['cases'] as List).cast<Map>()) {
      test(c['name'], () async {
        final before = (c['local_before'] as List).cast<Map>();
        for (final row in before) {
          await db.saveItem(_localItem(row));
        }
        final checkpoint = c['checkpoint_before'] as int?;
        if (checkpoint != null) {
          await db
              .into(db.itemSyncCheckpoints)
              .insert(ItemSyncCheckpoint(userId: userId, cursor: checkpoint));
        }

        final pages = (c['pages'] as List).cast<List>();
        var next = 0;
        Future<void> run() => downloadItemChanges(
          database: db,
          userId: userId,
          isCurrentAccount: () => true,
          fetchPage: (after) async {
            if (next >= pages.length) return [];
            return [
              for (final change in pages[next++].cast<Map>())
                (
                  cursor: change['cursor'] as int,
                  item: decodeRemoteItem(_remoteRow(change['row'] as Map)),
                ),
            ];
          },
        );

        if (c['error'] == 'format') {
          await expectLater(run(), throwsFormatException);
        } else {
          await run();
        }

        final ids = {
          for (final row in before) row['id'] as String,
          for (final page in pages)
            for (final change in page.cast<Map>())
              (change['row'] as Map)['id'] as String,
        };
        await _expectLocalRows(db, c['local_after'] as List, ids);
        expect(await db.readSyncCursor(userId), c['checkpoint_after']);
      });
    }
  });

  group('upload', () {
    final upload = _load('upload.json');
    final userId = upload['user_id'] as String;
    for (final c in (upload['cases'] as List).cast<Map>()) {
      test(c['name'], () async {
        final before = (c['local_before'] as List).cast<Map>();
        for (final row in before) {
          await db.saveItem(_localItem(row));
        }
        final sentRow = before.single;
        final sent = (await db.getItem(sentRow['id'] as String))!;

        final edit = c['edit_during_flight'] as Map?;
        if (edit != null) {
          await db.saveItem(_localItem({...sentRow, ...edit}));
        }

        final raw = Map<String, dynamic>.from(c['response'] as Map);
        if (raw['item'] is Map) raw['item'] = _remoteRow(raw['item'] as Map);
        Future<bool> run() => applyUploadResponse(
          database: db,
          userId: userId,
          sent: sent,
          response: raw,
        );

        if (c['error'] == 'format') {
          await expectLater(run(), throwsFormatException);
        } else {
          expect(await run(), c['requeue']);
        }
        await _expectLocalRows(db, c['local_after'] as List, {
          for (final row in before) row['id'] as String,
        });
      });
    }
  });

  group('payload', () {
    final payload = _load('payload.json');
    for (final c in (payload['cases'] as List).cast<Map>()) {
      test(c['name'], () {
        final item = _localItem(c['local'] as Map);
        final sent = isItemDeletion(item)
            ? itemDeletionPayload(item)
            : itemSyncPayload(item);
        final expected = Map<String, dynamic>.from(c['p_item'] as Map);
        // Native clients send icon_color on every live save. Flutter has no
        // color column, so a live save omits the key and sync_item keeps a
        // color a native client already stored. Sending null would clear it.
        if (expected.containsKey('icon_color')) {
          expect(
            expected['icon_color'],
            isNull,
            reason: 'Flutter cannot send a stored icon color',
          );
          expected.remove('icon_color');
          expect(sent.containsKey('icon_color'), isFalse);
        }
        expect(_normalizePayload(sent), _normalizePayload(expected));
        expect(item.serverRevision, c['p_expected_revision']);
      });
    }
  });
}
