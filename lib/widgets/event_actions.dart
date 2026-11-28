import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import 'form/form.dart';

/// The app's one event create/edit/delete flow, shared by History and the
/// Ledger tab. Behaviour is unchanged from the original History dialogs.

/// Creates an event with the same name/icon sheet History uses.
Future<void> showNewEventSheet(
  BuildContext context,
  ExpenseStore store,
) async {
  final choice = await showFormSheet(
    context,
    title: 'New event',
    namePlaceholder: 'Event name (Trip, Wedding, Birthday…)',
    iconSet: FormIconSet.event,
    cta: 'Create event',
    existingNames: store.projects.map((p) => p.name),
  );
  if (choice == null || choice.name.isEmpty) return;
  final id = await store.addProject(choice.name, '');
  final icon = choice.iconCodePoint ?? kIconChoices.first.codePoint;
  await store.updateProject(id, icon: icon);
}

/// Opens the existing full event editor (name, note, icon, colour).
Future<void> showEditEventDialog(
  BuildContext context,
  ExpenseStore store,
  Project p,
) async {
  final name = TextEditingController(text: p.name);
  final note = TextEditingController(text: p.note);
  var icon = p.icon;
  var color = p.color;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text('Edit ${p.name}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Icon'),
              const SizedBox(height: 4),
              GridView.count(
                crossAxisCount: 6,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final i in kIconChoices)
                    GestureDetector(
                      onTap: () => setD(() => icon = i.codePoint),
                      child: CircleAvatar(
                        backgroundColor: i.codePoint == icon
                            ? Theme.of(ctx).colorScheme.primaryContainer
                            : Colors.transparent,
                        child: Icon(
                          i,
                          color: i.codePoint == icon
                              ? Theme.of(ctx).colorScheme.onPrimaryContainer
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text('Colour'),
              const SizedBox(height: 4),
              GridView.count(
                crossAxisCount: 6,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final v in kColorChoices)
                    GestureDetector(
                      onTap: () => setD(() => color = v),
                      child: Container(
                        decoration: BoxDecoration(
                          color: Color(v),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == v
                                ? Theme.of(ctx).colorScheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
  if (ok == true && context.mounted) {
    await store.updateProject(
      p.id,
      name: name.text,
      note: note.text,
      icon: icon,
      color: color,
    );
  }
}

/// The existing delete confirmation: entries stay in History, untagged.
Future<void> confirmDeleteEvent(
  BuildContext context,
  ExpenseStore store,
  String id,
  String name,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete event?'),
      content: Text('"$name" will be removed. Its entries stay in History, '
          'just untagged.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (ok == true) await store.deleteProject(id);
}
