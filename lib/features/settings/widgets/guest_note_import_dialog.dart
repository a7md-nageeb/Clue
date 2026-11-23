import 'package:flutter/material.dart';

import '../../../core/database/database.dart';

class GuestNoteImportDialog extends StatefulWidget {
  const GuestNoteImportDialog({
    super.key,
    required this.destination,
    required this.items,
  });

  final String destination;
  final List<Item> items;

  @override
  State<GuestNoteImportDialog> createState() => _GuestNoteImportDialogState();
}

class _GuestNoteImportDialogState extends State<GuestNoteImportDialog> {
  final _selected = <String>{};

  @override
  Widget build(BuildContext context) {
    final allSelected = _selected.length == widget.items.length;
    return AlertDialog(
      title: const Text('Import guest notes'),
      content: SizedBox(
        width: 420,
        height: (MediaQuery.sizeOf(context).height * .48).clamp(100.0, 380.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selected notes will move from this device to ${widget.destination}.',
            ),
            TextButton(
              onPressed: () => setState(() {
                if (allSelected) {
                  _selected.clear();
                } else {
                  _selected.addAll(widget.items.map((item) => item.id));
                }
              }),
              child: Text(allSelected ? 'Clear selection' : 'Select all'),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: widget.items.length,
                itemBuilder: (context, index) {
                  final item = widget.items[index];
                  final label = item.title.trim().isNotEmpty
                      ? item.title.trim()
                      : item.content.trim();
                  return CheckboxListTile(
                    value: _selected.contains(item.id),
                    title: Text(
                      label.isEmpty ? 'Untitled note' : label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: item.archivedAt == null
                        ? null
                        : const Text('Archived'),
                    onChanged: (checked) => setState(() {
                      if (checked == true) {
                        _selected.add(item.id);
                      } else {
                        _selected.remove(item.id);
                      }
                    }),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () => Navigator.of(context).pop(Set<String>.of(_selected)),
          child: Text(
            _selected.length == 1
                ? 'Move 1 note'
                : 'Move ${_selected.length} notes',
          ),
        ),
      ],
    );
  }
}
