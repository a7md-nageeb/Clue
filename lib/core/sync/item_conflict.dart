import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/database.dart';

Item makeItemConflictCopy(Item item) {
  final label = item.deletedAt == null ? 'Conflict copy' : 'Delete conflict';
  final title = item.title.trim();
  return item.copyWith(
    id: const Uuid().v4(),
    title: title.isEmpty ? label : '$label — $title',
    createdAt: DateTime.now().toUtc(),
    showInMenuBar: false,
    showArchivedInMenuBar: false,
    deletedAt: const Value(null),
    archivedAt: const Value(null),
    serverRevision: const Value(null),
    syncStatus: 'pending_insert',
  );
}
