import '../database/database.dart';
import 'item_conflict.dart';
import 'item_sync_payload.dart';

bool isItemDeletion(Item item) =>
    item.syncStatus == 'pending_delete' || item.deletedAt != null;

/// Applies the `sync_item` response for one uploaded note.
///
/// Returns true when a conflict copy was saved, so another sync pass should
/// upload it. Throws [FormatException] for a response this client can't use.
Future<bool> applyUploadResponse({
  required AppDatabase database,
  required String userId,
  required Item sent,
  required Map<String, dynamic> response,
}) async {
  final raw = response['item'];
  final remote = raw is Map<String, dynamic> ? decodeRemoteItem(raw) : null;
  if (remote != null && (remote.id != sent.id || remote.userId != userId)) {
    throw const FormatException('Sync returned an unexpected note');
  }

  final outcome = response['outcome'];
  if (outcome == 'saved' && remote != null) {
    await database.acknowledgeUpload(sent, remote);
    return false;
  }
  if ((outcome == 'conflict' && remote != null) || outcome == 'missing') {
    final needsCopy =
        !(isItemDeletion(sent) && (remote == null || remote.deletedAt != null));
    final applied = await database.applySyncResult(
      sent.id,
      expected: sent,
      replacement: remote,
      conflictCopy: needsCopy ? makeItemConflictCopy(sent) : null,
    );
    return needsCopy && applied;
  }
  throw const FormatException('Unexpected item sync response');
}
