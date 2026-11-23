import '../database/database.dart';

/// Fields copied to native note surfaces, in their displayed order.
typedef NoteSurfaceKey = ({
  String id,
  String? userId,
  String title,
  String content,
  String? icon,
  bool pinned,
});

List<NoteSurfaceKey> noteSurfaceKeys(List<Item> items) => [
  for (final item in items)
    (
      id: item.id,
      userId: item.userId,
      title: item.title,
      content: item.content,
      icon: item.icon,
      pinned: item.isPinned,
    ),
];
