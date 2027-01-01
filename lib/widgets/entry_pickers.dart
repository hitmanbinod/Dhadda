import 'package:flutter/material.dart';

import '../format.dart';
import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import 'form/form.dart';
import 'menu_icons.dart';

/// Runs one sheet; a form passes its own to hide what a sheet must cover.
typedef SheetRunner = Future<T?> Function<T>(Future<T?> Function() open);

Future<T?> _plain<T>(Future<T?> Function() open) => open();

/// The "Account" sheet (whose ledger an entry belongs to), with "New account".
/// Returns the picked or new ledger id, or null.
Future<String?> pickAccountSheet(
  BuildContext context,
  ExpenseStore store, {
  required String? selected,
  SheetRunner runSheet = _plain,
}) => runSheet<String>(
  () => showPickerSheet<String>(
    context,
    title: 'Account',
    selected: selected,
    newLabel: 'New account',
    items: [
      for (final ledger in store.ledgers())
        PickerItem<String>(
          value: ledger.id,
          label: ledger.name,
          icon: renderIcon(ledger.iconData),
        ),
    ],
    onCreateNew: () async {
      final choice = await runSheet<FormSheetValue>(
        () => showFormSheet(
          context,
          title: 'Add account',
          namePlaceholder: 'Account name',
          iconSet: FormIconSet.account,
          cta: 'Create',
          nameKey: const Key('account-new-name'),
          ctaKey: const Key('account-new-save'),
          existingNames: store.ledgers().map((l) => l.name),
          recentIcons: store.recentAccountIcons,
          recentEmoji: store.recentAccountEmoji,
        ),
      );
      if (choice == null || choice.name.isEmpty) return null;
      final id = await store.addLedger(
        choice.name,
        iconType: choice.iconType,
        iconValue: choice.iconValue,
      );
      if (id.isEmpty) return null;
      store.rememberAccountChoice(choice.iconType, choice.iconValue);
      return id;
    },
  ),
);

/// The "Event" sheet: "No event" (''), every event and "New event". Returns
/// the picked or new id, or null when dismissed.
Future<String?> pickEventSheet(
  BuildContext context,
  ExpenseStore store, {
  required String? selected,
  SheetRunner runSheet = _plain,
}) => runSheet<String>(
  () => showPickerSheet<String>(
    context,
    title: 'Event',
    selected: selected,
    newLabel: 'New event',
    items: [
      PickerItem<String>(value: '', label: 'No event', icon: menuAllIcon),
      for (final p in [
        ...store.projects,
      ]..sort((a, b) => a.createdAt.compareTo(b.createdAt)))
        PickerItem<String>(
          value: p.id,
          label: p.name,
          icon: renderIcon(p.iconData),
        ),
    ],
    onCreateNew: () async {
      final choice = await runSheet<FormSheetValue>(
        () => showFormSheet(
          context,
          title: 'New event',
          namePlaceholder: 'Event name',
          iconSet: FormIconSet.event,
          cta: 'Create',
          showNoteField: true,
          showColorPicker: true,
          initialColorValue: kColorChoices[5],
          existingNames: store.projects.map((p) => p.name),
        ),
      );
      if (choice == null || choice.name.isEmpty) return null;
      final name = choice.name.toLowerCase();
      final existing = store.projects.cast<Project?>().firstWhere(
        (p) => p!.name.toLowerCase() == name,
        orElse: () => null,
      );
      if (existing != null) return existing.id;
      final id = await store.addProject(choice.name, choice.note);
      if (id.isEmpty) return null;
      final icon = choice.iconCodePoint ?? kIconChoices.first.codePoint;
      await store.updateProject(
        id,
        icon: icon,
        color: choice.colorValue ?? kColorChoices[5],
      );
      return id;
    },
  ),
);
