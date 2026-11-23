import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'database.dart';

String encodeNoteBackup(List<Item> notes) => jsonEncode({
  'format': 'clue-notes',
  'version': 1,
  'exported_at': DateTime.now().toUtc().toIso8601String(),
  'notes': [
    for (final note in notes)
      {
        'title': note.title,
        'content': note.content,
        'icon': note.icon,
        'pinned': note.isPinned,
        'show_in_menu_bar': note.showInMenuBar,
        'show_archived_in_menu_bar': note.showArchivedInMenuBar,
        'created_at': note.createdAt.toUtc().toIso8601String(),
        'archived_at': note.archivedAt?.toUtc().toIso8601String(),
      },
  ],
});

List<Item> decodeNoteBackup(String text, String? userId) {
  final data = jsonDecode(text);
  if (data is! Map ||
      data['format'] != 'clue-notes' ||
      data['version'] != 1 ||
      data['notes'] is! List) {
    throw const FormatException('Unsupported Clue backup');
  }
  final now = DateTime.now().toUtc();
  return (data['notes'] as List).map((raw) {
    if (raw is! Map ||
        raw['title'] is! String ||
        raw['content'] is! String ||
        (raw['icon'] != null && raw['icon'] is! String) ||
        raw['pinned'] is! bool ||
        raw['show_in_menu_bar'] is! bool ||
        raw['show_archived_in_menu_bar'] is! bool ||
        raw['created_at'] is! String ||
        (raw['archived_at'] != null && raw['archived_at'] is! String)) {
      throw const FormatException('Invalid note in backup');
    }
    return Item(
      id: const Uuid().v4(),
      userId: userId,
      title: raw['title'] as String,
      content: raw['content'] as String,
      searchTitle: (raw['title'] as String).toLowerCase(),
      searchContent: (raw['content'] as String).toLowerCase(),
      icon: raw['icon'] as String?,
      isPinned: raw['pinned'] as bool,
      showInMenuBar: raw['show_in_menu_bar'] as bool,
      showArchivedInMenuBar: raw['show_archived_in_menu_bar'] as bool,
      createdAt: DateTime.parse(raw['created_at'] as String).toUtc(),
      updatedAt: now,
      archivedAt: raw['archived_at'] == null
          ? null
          : DateTime.parse(raw['archived_at'] as String).toUtc(),
      syncStatus: userId == null ? 'synced' : 'pending_insert',
    );
  }).toList();
}
