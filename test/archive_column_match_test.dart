import 'package:flutter_test/flutter_test.dart';
import 'package:forgotten_things/core/sync/sync_service.dart';

void main() {
  const payload = [
    'show_in_menu_bar',
    'show_archived_in_menu_bar',
    'archived_at',
  ];

  test('menu bar override error does not match the archive column', () {
    const details =
        "Could not find the 'show_archived_in_menu_bar' column of 'items' "
        'in the schema cache';

    expect(
      missingOptionalItemsColumn(details, payload),
      'show_archived_in_menu_bar',
    );
  });

  test('archive column error matches archived_at only', () {
    const details =
        "Could not find the 'archived_at' column of 'items' in the schema cache";

    expect(missingOptionalItemsColumn(details, payload), 'archived_at');
  });
}
