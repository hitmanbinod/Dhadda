import 'dart:async';

import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/category_emoji.dart';
import 'category_icon.dart';
import 'choice_grid.dart';
import 'delete.dart';
import 'form/form.dart';

/// Wraps a sheet, so a screen can hide its pinned Save bar while it is open.
typedef SheetRunner = Future<FormSheetValue?> Function(
  Future<FormSheetValue?> Function() open,
);

Future<FormSheetValue?> _openPlain(Future<FormSheetValue?> Function() open) =>
    open();

/// The category picker with its add, edit, delete and reorder actions, the
/// same wherever an entry gets a category.
class CategoryGrid extends StatelessWidget {
  const CategoryGrid({
    super.key,
    required this.store,
    required this.type,
    required this.selectedId,
    required this.onSelect,
    required this.onRemoved,
    required this.onRestored,
    this.gridKey,
    this.runSheet = _openPlain,
    this.openOnSelected = false,
    this.checkedId,
  });

  final ExpenseStore store;

  /// 'expense' or 'income'.
  final String type;
  final String? selectedId;

  /// A tile was tapped, or a new category was created.
  final ValueChanged<String> onSelect;

  /// A category was deleted, and an Undo brought it back.
  final ValueChanged<String> onRemoved;
  final ValueChanged<String> onRestored;

  final Key? gridKey;
  final SheetRunner runSheet;
  final bool openOnSelected;

  /// The tile that shows the saved check.
  final String? checkedId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => ChoiceGrid(
        key: gridKey,
        title: 'Category',
        keyPrefix: 'category',
        openOnSelected: openOnSelected,
        checkedId: checkedId,
        items: [
          for (final c in store.categoriesOf(type)) categoryChoiceItem(c),
        ],
        selectedId: selectedId,
        onSelect: onSelect,
        onNew: () => unawaited(_new(context)),
        onEdit: (id) => unawaited(_edit(context, id)),
        onDelete: (id) => unawaited(_delete(context, id)),
        onReorder: (id, index) => store.moveCategoryTo(id, index, type: type),
      ),
    );
  }

  Category? _find(String id) {
    for (final c in store.categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> _new(BuildContext context) async {
    final id = await createCategory(
      context,
      store,
      type: type,
      runSheet: runSheet,
    );
    if (id != null && context.mounted) onSelect(id);
  }

  Future<void> _edit(BuildContext context, String id) async {
    final c = _find(id);
    if (c == null) return;
    await editCategorySheet(context, store, c, type: type, runSheet: runSheet);
  }

  Future<void> _delete(BuildContext context, String id) async {
    final c = _find(id);
    if (c == null) return;
    await deleteCategoryWithUndo(
      context,
      store,
      c,
      onRestored: () => onRestored(c.id),
    );
    if (_find(c.id) == null) onRemoved(c.id);
  }
}

/// How a category appears in a grid of choices.
ChoiceGridItem categoryChoiceItem(Category c) => ChoiceGridItem(
  id: c.id,
  label: c.name,
  icon: renderIcon(c.iconData),
  color: c.id == 'other' ? null : c.colorValue,
  glyph: (size, ink) => CategoryIcon(category: c, size: size, color: ink),
);

/// The "New category" sheet. Returns the new id, or null when dismissed.
Future<String?> createCategory(
  BuildContext context,
  ExpenseStore store, {
  String type = 'expense',
  SheetRunner runSheet = _openPlain,
}) async {
  final choice = await runSheet(
    () => askCategory(context, store.categoriesOf(type).map((c) => c.name)),
  );
  if (choice == null || choice.name.isEmpty || !context.mounted) return null;
  final isEmoji = choice.emoji != null;
  return saveCategory(
    store,
    name: choice.name,
    type: type,
    icon: isEmoji ? null : choice.iconCodePoint,
    color: choice.colorValue,
    emoji: choice.emoji,
  );
}

/// The asking half of [createCategory]: the form, and nothing saved.
Future<FormSheetValue?> askCategory(
  BuildContext context,
  Iterable<String> existingNames,
) => showFormSheet(
  context,
  title: 'New category',
  namePlaceholder: 'Category name',
  iconSet: FormIconSet.category,
  cta: 'Create',
  showColorPicker: true,
  existingNames: existingNames,
);

extension PickedEmoji on FormSheetValue {
  /// The emoji chosen; null when an icon was.
  String? get emoji =>
      iconType == kAccountIconTypeEmoji && iconValue.isNotEmpty
      ? iconValue
      : null;
}

/// The saving half of [createCategory]. Null when it could not be saved.
Future<String?> saveCategory(
  ExpenseStore store, {
  required String name,
  String type = 'expense',
  int? icon,
  int? color,
  String? emoji,
}) async {
  final id = await store.addCategory(name.trim(), type: type);
  if (id.isEmpty) return null;
  // Keep the deterministic code point as a fallback, but show the emoji.
  if (emoji != null) await store.setCategoryEmoji(id, emoji);
  if (icon != null || color != null) {
    await store.updateCategory(id, icon: icon, color: color);
  }
  return id;
}

/// The one "Edit category" sheet: rename, re-icon, recolour and budget a
/// category without changing its id, so past entries keep it.
Future<void> editCategorySheet(
  BuildContext context,
  ExpenseStore store,
  Category c, {
  String type = 'expense',
  SheetRunner runSheet = _openPlain,
}) async {
    final emoji = CategoryEmoji.of(c.id);
    // The sheet opens on what the tile draws, which for a seed can differ from
    // the stored code point.
    final glyph = categoryGlyph(c);
    final choice = await runSheet(
      () => showFormSheet(
        context,
        title: 'Edit category',
        namePlaceholder: 'Category name',
        iconSet: FormIconSet.category,
        cta: 'Save',
        initialName: c.name,
        initialIconType: emoji == null
            ? kAccountIconTypeIcon
            : kAccountIconTypeEmoji,
        initialIconValue: emoji ?? 'code:${glyph.icon.codePoint}',
        initialSymbol: glyph.symbol,
        showColorPicker: true,
        initialColorValue: kColorChoices.contains(c.shownColor)
            ? c.shownColor
            : 0,
        showBudgetField: true,
        initialBudget: store.budgetFor(c.id),
        existingNames: store
            .categoriesOf(type)
            .where((other) => other.id != c.id)
            .map((other) => other.name),
      ),
    );
    if (choice == null || choice.name.isEmpty || !context.mounted) return;
    final isEmoji =
        choice.iconType == kAccountIconTypeEmoji && choice.iconValue.isNotEmpty;
    // Emoji live in settings; keep the icon code point as a fallback for
    // screens that need an IconData.
    if (isEmoji) {
      await store.setCategoryEmoji(c.id, choice.iconValue);
    } else {
      await store.clearCategoryEmoji(c.id);
    }
    // The colour field writes only when a swatch was chosen; renaming a
    // legacy category keeps its original colour exactly as before.
    await store.updateCategory(
      c.id,
      name: choice.name.trim(),
      // Left as it opened, the stored code point stays.
      icon: isEmoji || choice.iconCodePoint == glyph.icon.codePoint
          ? c.icon
          : choice.iconCodePoint ?? c.icon,
      color: switch (choice.colorValue) {
        null || 0 => null,
        final picked => pickedCategoryColor(c.id, picked),
      },
      budget: choice.budget,
    );
}
