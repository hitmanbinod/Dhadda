import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entry_batch.dart';
import '../history_selection.dart';
import '../models.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../widgets/account_icon.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/category_picker_sheet.dart';
import '../widgets/delete.dart';
import '../widgets/entry_pickers.dart';
import '../widgets/group_pick_sheet.dart';
import '../widgets/selection_bar.dart';

const _mixedTypes = 'Select expenses or income, not both';
const _notAllExpenses = 'Pick only expenses for a group';
const _saveFailed = "Couldn't save the change. Try again.";

String _entries(int n) => n == 1 ? '1 entry' : '$n entries';

/// The one value [read] gives for every entry, or null when they differ.
String? _shared(List<Txn> entries, String Function(Txn) read) {
  final values = {for (final t in entries) read(t)};
  return values.length == 1 ? values.single : null;
}

/// History's floating bar while selecting. Each action shows its sheet, makes
/// one store call, leaves selecting and offers Undo.
class HistorySelectionBar extends StatefulWidget {
  const HistorySelectionBar({super.key, required this.selection});

  final HistorySelection selection;

  @override
  State<HistorySelectionBar> createState() => _HistorySelectionBarState();
}

class _HistorySelectionBarState extends State<HistorySelectionBar> {
  /// A sheet is open or a save is running.
  bool _busy = false;

  /// The last selection shown, kept while the bar fades out.
  List<Txn> _shown = const [];

  List<Txn> _selected(ExpenseStore store) {
    final ids = widget.selection.ids;
    return [
      for (final t in store.transactions)
        if (ids.contains(t.id)) t,
    ];
  }

  /// Runs [action] on the entries selected at this moment, one at a time.
  Future<void> _run(
    Future<void> Function(ExpenseStore store, List<Txn> entries) action,
  ) async {
    if (_busy || !widget.selection.active) return;
    final store = context.read<ExpenseStore>();
    _busy = true;
    try {
      await action(store, _selected(store));
    } finally {
      _busy = false;
    }
  }

  /// Whether the sheet's answer still has a selection to act on.
  bool get _stillSelecting => mounted && widget.selection.active;

  static void _done(
    HistorySelection selection,
    ScaffoldMessengerState messenger,
    String message, {
    required IconData icon,
    required Future<bool> Function() undo,
    int maxLines = 1,
  }) {
    selection.clear();
    Haptics.confirm();
    AppSnackBar.undo(
      messenger,
      message,
      icon: icon,
      maxLines: maxLines,
      onUndo: () async {
        if (!await undo()) AppSnackBar.showOn(messenger, 'Could not undo.');
      },
    );
  }

  /// Saves one changed field and reports how many entries really changed.
  Future<void> _change(
    ExpenseStore store,
    Future<EntryChange?> Function() save, {
    required ScaffoldMessengerState messenger,
    required HistorySelection selection,
    required String Function(int count) message,
    required IconData icon,
  }) async {
    final change = await save();
    if (change == null) {
      AppSnackBar.showOn(messenger, _saveFailed);
      return;
    }
    // Every entry already had that value: nothing to say or undo.
    if (change.isEmpty) {
      selection.clear();
      return;
    }
    _done(
      selection,
      messenger,
      message(change.oldValues.length),
      icon: icon,
      undo: () => store.undoEntryChange(change),
    );
  }

  Future<void> _category() => _run((store, entries) async {
    final type = _shared(entries, (t) => t.type);
    if (type == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final selection = widget.selection;
    final ids = [for (final t in entries) t.id];
    final picked = await showCategoryPicker(
      context,
      store,
      type: type,
      selectedId: _shared(entries, (t) => t.categoryId),
    );
    if (picked == null || !_stillSelecting) return;
    await _change(
      store,
      () => store.changeEntries(ids, categoryId: picked),
      messenger: messenger,
      selection: selection,
      message: (n) =>
          '${_entries(n)} moved to ${store.categoryOf(picked).name}',
      icon: AppIcons.category,
    );
  });

  Future<void> _account() => _run((store, entries) async {
    final messenger = ScaffoldMessenger.of(context);
    final selection = widget.selection;
    final ids = [for (final t in entries) t.id];
    final picked = await pickAccountSheet(
      context,
      store,
      selected: _shared(
        entries,
        (t) => t.ledgerId.isEmpty ? store.currentLedger.id : t.ledgerId,
      ),
    );
    if (picked == null || !_stillSelecting) return;
    await _change(
      store,
      () => store.changeEntries(ids, ledgerId: picked),
      messenger: messenger,
      selection: selection,
      message: (n) => '${_entries(n)} moved to ${store.ledgerOf(picked).name}',
      icon: Icons.account_balance_outlined,
    );
  });

  Future<void> _event() => _run((store, entries) async {
    final messenger = ScaffoldMessenger.of(context);
    final selection = widget.selection;
    final ids = [for (final t in entries) t.id];
    final picked = await pickEventSheet(
      context,
      store,
      selected: _shared(entries, (t) => t.projectId),
    );
    if (picked == null || !_stillSelecting) return;
    await _change(
      store,
      () => store.changeEntries(ids, projectId: picked),
      messenger: messenger,
      selection: selection,
      message: (n) => picked.isNotEmpty
          ? '${_entries(n)} added to ${store.projectOf(picked).name}'
          : '${_entries(n)} removed from ${n == 1 ? 'its' : 'their'} event',
      icon: AppIcons.event,
    );
  });

  Future<void> _group() => _run((store, entries) async {
    final messenger = ScaffoldMessenger.of(context);
    final selection = widget.selection;
    final ids = [for (final t in entries) t.id];
    final picked = await pickGroupToAddSheet(context, store);
    if (picked == null || !_stillSelecting) return;
    final add = await store.addEntriesToGroup(picked, ids);
    if (add == null) {
      AppSnackBar.showOn(messenger, _saveFailed);
      return;
    }
    if (add.expenseIds.isEmpty) {
      AppSnackBar.showOn(messenger, 'Already shared, nothing added');
      return;
    }
    final name = store.groups.firstWhere((g) => g.id == picked).name;
    final added = '${_entries(add.expenseIds.length)} added to $name';
    _done(
      selection,
      messenger,
      add.skipped == 0
          ? added
          : '$added. ${add.skipped} skipped: already shared',
      icon: AppIcons.group,
      undo: () => store.undoGroupAdd(add),
      maxLines: 3,
    );
  });

  Future<void> _delete() => _run((store, entries) async {
    final messenger = ScaffoldMessenger.of(context);
    final selection = widget.selection;
    final deleted = await confirmDeleteEntriesWithUndo(context, store, [
      for (final t in entries) t.id,
    ]);
    if (deleted == null) {
      AppSnackBar.showOn(messenger, _saveFailed);
    } else if (deleted) {
      selection.clear();
    }
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    return ListenableBuilder(
      listenable: widget.selection,
      builder: (context, _) {
        if (widget.selection.active) _shown = _selected(store);
        Widget Function(Color) glyph(IconData icon) =>
            (color) => Icon(icon, size: DesignTokens.navIcon, color: color);
        return SelectionBar(
          actions: [
            SelectionBarAction(
              key: const Key('bulk-category'),
              label: 'Category',
              icon: glyph(AppIcons.category),
              disabledReason: _shown.any((t) => t.type != _shown.first.type)
                  ? _mixedTypes
                  : null,
              onTap: _category,
            ),
            SelectionBarAction(
              key: const Key('bulk-account'),
              label: 'Account',
              icon: (color) =>
                  AccountAllGlyph(size: DesignTokens.navIcon, color: color),
              onTap: _account,
            ),
            SelectionBarAction(
              key: const Key('bulk-group'),
              label: 'Group',
              icon: glyph(AppIcons.group),
              disabledReason: _shown.any((t) => !t.isExpense)
                  ? _notAllExpenses
                  : null,
              onTap: _group,
            ),
            SelectionBarAction(
              key: const Key('bulk-event'),
              label: 'Event',
              icon: glyph(AppIcons.event),
              onTap: _event,
            ),
            SelectionBarAction(
              key: const Key('bulk-delete'),
              label: 'Delete',
              icon: glyph(AppIcons.delete),
              color: colors.expense,
              onTap: _delete,
            ),
          ],
        );
      },
    );
  }
}
