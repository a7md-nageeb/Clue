import '../database/database.dart';

typedef ItemSyncChange = ({int cursor, Item item});

Future<void> downloadItemChanges({
  required AppDatabase database,
  required String userId,
  required Future<List<ItemSyncChange>> Function(int after) fetchPage,
  required bool Function() isCurrentAccount,
}) async {
  var cursor = await database.readSyncCursor(userId);
  while (isCurrentAccount()) {
    final page = await fetchPage(cursor);
    if (page.isEmpty || !isCurrentAccount()) return;

    final items = <Item>[];
    var nextCursor = cursor;
    for (final change in page) {
      if (change.cursor <= nextCursor ||
          change.item.userId != userId ||
          change.item.serverRevision == null) {
        throw const FormatException('Unexpected sync page');
      }
      items.add(change.item);
      nextCursor = change.cursor;
    }

    await database.applySyncPage(
      userId,
      cursor: nextCursor,
      remoteItems: items,
    );
    cursor = nextCursor;
  }
}
