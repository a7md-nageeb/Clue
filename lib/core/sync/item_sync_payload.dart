import '../database/database.dart';

Map<String, dynamic> itemSyncPayload(Item item) {
  // Drift's SQLite timestamp reader returns local DateTimes. Convert before
  // formatting so Postgres receives an explicit UTC offset.
  return {
    'id': item.id,
    'user_id': item.userId,
    'title': item.title,
    'content': item.content,
    'icon': item.icon,
    'is_pinned': item.isPinned,
    'show_in_menu_bar': item.showInMenuBar,
    'show_archived_in_menu_bar': item.showArchivedInMenuBar,
    'created_at': item.createdAt.toUtc().toIso8601String(),
    'updated_at': item.updatedAt.toUtc().toIso8601String(),
    'deleted_at': null,
    'archived_at': item.archivedAt?.toUtc().toIso8601String(),
  };
}

Map<String, dynamic> itemDeletionPayload(Item item) {
  return {
    'id': item.id,
    'user_id': item.userId,
    'deleted_at': (item.deletedAt ?? item.updatedAt).toUtc().toIso8601String(),
  };
}

/// Decodes an `items` row as returned by PostgREST or `sync_item`.
Item decodeRemoteItem(Map<String, dynamic> remote) {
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
