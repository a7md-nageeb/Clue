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
