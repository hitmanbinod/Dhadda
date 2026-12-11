import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import 'form/form.dart';
import 'delete.dart';

/// The app's one event create/edit/delete flow, shared by History and the
/// Ledger tab. Behaviour is unchanged from the original History dialogs.

/// Creates an event with the same sheet used to edit one.
Future<void> showNewEventSheet(
  BuildContext context,
  ExpenseStore store,
) async {
  final choice = await showFormSheet(
    context,
    title: 'New event',
    namePlaceholder: 'Event name',
    iconSet: FormIconSet.event,
    cta: 'Create',
    showNoteField: true,
    showColorPicker: true,
    initialColorValue: kColorChoices[5],
    existingNames: store.projects.map((p) => p.name),
  );
  if (choice == null || choice.name.isEmpty) return;
  final id = await store.addProject(choice.name, choice.note);
  final icon = choice.iconCodePoint ?? kIconChoices.first.codePoint;
  await store.updateProject(
    id,
    icon: icon,
    color: choice.colorValue ?? kColorChoices[5],
  );
}

/// Edits an event in the same sheet used to create one. The icon and colour
/// sections are prefilled from the event; legacy colours stay untouched until
/// a swatch is chosen.
Future<void> showEditEventDialog(
  BuildContext context,
  ExpenseStore store,
  Project p,
) async {
  final choice = await showFormSheet(
    context,
    title: 'Edit event',
    namePlaceholder: 'Event name',
    iconSet: FormIconSet.event,
    cta: 'Save',
    initialName: p.name,
    initialIconType: kAccountIconTypeIcon,
    initialIconValue: 'code:${p.icon}',
    showNoteField: true,
    initialNote: p.note,
    showColorPicker: true,
    initialColorValue: kColorChoices.contains(p.color) ? p.color : 0,
    existingNames: store.projects
        .where((other) => other.id != p.id)
        .map((other) => other.name),
  );
  if (choice == null || choice.name.isEmpty || !context.mounted) return;
  await store.updateProject(
    p.id,
    name: choice.name,
    note: choice.note,
    icon: choice.iconCodePoint ?? p.icon,
    color: choice.colorValue == 0 ? null : choice.colorValue,
  );
}

/// The existing delete confirmation: entries stay in History, untagged.
Future<void> confirmDeleteEvent(
  BuildContext context,
  ExpenseStore store,
  String id,
  String name,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete event?'),
      content: Text('"$name" will be removed.'),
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
  if (ok == true) await deleteEventWithUndo(messenger, store, id);
}
