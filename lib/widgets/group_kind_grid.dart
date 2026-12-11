import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import 'category_grid.dart';
import 'choice_grid.dart';
import 'delete.dart';
import 'form/form.dart';
import 'group_widgets.dart';

/// The group type picker: the same grid and sheet as categories.
class GroupKindGrid extends StatelessWidget {
  const GroupKindGrid({
    super.key,
    required this.store,
    required this.selectedId,
    required this.onSelect,
    required this.runSheet,
    this.gridKey,
    this.openOnSelected = false,
  });

  final ExpenseStore store;
  final String selectedId;

  /// A tile was tapped, or a new type was created.
  final ValueChanged<String> onSelect;

  final SheetRunner runSheet;
  final Key? gridKey;
  final bool openOnSelected;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ChoiceGrid(
        key: gridKey,
        title: 'Type',
        keyPrefix: 'group-kind',
        openOnSelected: openOnSelected,
        items: [
          for (final k in store.groupKinds)
            ChoiceGridItem(
              id: k.id,
              label: k.name,
              icon: groupKindIcon(k),
              color: k.id == kGroupOther ? null : Color(k.color),
              removable: k.id != kGroupOther,
              glyph: (size, ink) => groupKindGlyph(k, size, ink),
            ),
        ],
        selectedId: selectedId,
        onSelect: onSelect,
        onNew: () => unawaited(_new(context)),
        onEdit: (id) => unawaited(_edit(context, id)),
        onDelete: (id) =>
            deleteGroupKindWithUndo(context, store, store.groupKindOf(id)),
        onReorder: (id, index) async => store.moveGroupKind(id, index),
      ),
    );
  }

  Future<void> _new(BuildContext context) async {
    final choice = await runSheet(
      () => showFormSheet(
        context,
        title: 'New type',
        namePlaceholder: 'Type name',
        iconSet: FormIconSet.category,
        cta: 'Create',
        showColorPicker: true,
        existingNames: store.groupKinds.map((k) => k.name),
      ),
    );
    if (choice == null || choice.name.isEmpty || !context.mounted) return;
    final isEmoji =
        choice.iconType == kAccountIconTypeEmoji && choice.iconValue.isNotEmpty;
    onSelect(
      store.addGroupKind(
        choice.name,
        icon: isEmoji ? 0 : choice.iconCodePoint ?? 0,
        color: choice.colorValue == 0 ? null : choice.colorValue,
        emoji: isEmoji ? choice.iconValue : '',
      ),
    );
  }

  Future<void> _edit(BuildContext context, String id) async {
    final kind = store.groupKindOf(id);
    final drawn = groupKindIcon(kind);
    final choice = await runSheet(
      () => showFormSheet(
        context,
        title: 'Edit type',
        namePlaceholder: 'Type name',
        iconSet: FormIconSet.category,
        cta: 'Save',
        initialName: kind.name,
        initialIconType: kind.emoji.isEmpty
            ? kAccountIconTypeIcon
            : kAccountIconTypeEmoji,
        initialIconValue: kind.emoji.isEmpty
            ? 'code:${drawn.codePoint}'
            : kind.emoji,
        showColorPicker: true,
        initialColorValue: kColorChoices.contains(kind.color) ? kind.color : 0,
        existingNames: store.groupKinds
            .where((k) => k.id != kind.id)
            .map((k) => k.name),
        onDelete: kind.id == kGroupOther
            ? null
            : () => deleteGroupKindWithUndo(context, store, kind),
      ),
    );
    if (choice == null || choice.name.isEmpty || !context.mounted) return;
    final isEmoji =
        choice.iconType == kAccountIconTypeEmoji && choice.iconValue.isNotEmpty;
    final code = choice.iconCodePoint;
    store.updateGroupKind(
      kind.copyWith(
        name: choice.name.trim(),
        // Left as it opened, the stored code point stays.
        icon: isEmoji || code == drawn.codePoint ? kind.icon : code,
        color: choice.colorValue == 0 ? null : choice.colorValue,
        emoji: isEmoji ? choice.iconValue : '',
      ),
    );
  }
}
