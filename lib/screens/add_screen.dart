import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../app_dates.dart';
import '../format.dart';
import '../receipts.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_icon.dart';
import '../widgets/category_grid.dart';
import '../widgets/choice_grid.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/form/form.dart';
import '../widgets/form/merchant_field.dart';
import '../widgets/menu_icons.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/receipt_field.dart';

/// 3-tap entry: amount + category + date. Everything else optional.
class AddScreen extends StatefulWidget {
  final VoidCallback onSaved;

  /// Quick-add widgets can open the form with income preselected.
  final bool initialIsExpense;

  /// Existing entry: the same form opens prefilled as an edit screen.
  final Txn? txn;
  final List<String> initialReceipts;

  const AddScreen({
    super.key,
    required this.onSaved,
    this.initialIsExpense = true,
    this.txn,
    this.initialReceipts = const [],
  });

  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  bool _isExpense = true;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _merchant = TextEditingController();
  String? _categoryId;

  /// The category tile showing the saved check while the
  /// screen holds, after the entry has been written.
  String? _checkedId;
  String _projectId = '';
  DateTime _date = DateTime.now();
  TimeOfDay _time = TimeOfDay.now();
  String _mode = 'cash';
  String _accountId = 'acct_cash';
  String _ledgerId = kPersonalLedgerId;
  // One grid per type, so switching Expense/Income starts on a fresh one.
  final _gridKeys = {
    'expense': GlobalKey<ChoiceGridState>(),
    'income': GlobalKey<ChoiceGridState>(),
  };
  bool _categoryChosen = false;
  bool _categoryChanged = false;
  String? _suggestedCategoryId;

  /// The selected category, if it was just deleted, so Undo selects it again.
  String? _deletedSelection;
  final String _txnId = const Uuid().v4();
  List<String> _incomingReceipts = [];
  List<String> _storedReceipts = [];
  List<String> _originalReceipts = [];

  /// Nested add/customise sheets stack; the Save bar returns only when the
  /// last one closes.
  int _sheetDepth = 0;
  bool _merchantSelected = false;

  /// What the amount box was filled with when editing. Saving it unchanged
  /// keeps the stored value exactly, even one that is not on the paisa grid.
  String? _initialAmountText;

  @override
  void initState() {
    super.initState();
    final store = context.read<ExpenseStore>();
    final t = widget.txn;
    // New entries belong to the active ledger; edits keep their own book.
    _ledgerId = t == null ? store.currentLedgerId : t.ledgerId;
    if (t == null) {
      _isExpense = widget.initialIsExpense;
      return;
    }
    _isExpense = t.isExpense;
    _initialAmountText = amountInputText(t.amount);
    _amount.text = _initialAmountText!;
    _note.text = t.note;
    _merchant.text = t.merchant ?? '';
    _merchantSelected = t.merchant != null && t.merchant!.trim().isNotEmpty;
    _categoryId = store.categories.any((c) => c.id == t.categoryId)
        ? t.categoryId
        : (store.categories.isNotEmpty ? store.categories.first.id : null);
    _mode = const ['cash', 'bank', 'card', 'ewallet'].contains(t.mode)
        ? t.mode
        : 'cash';
    _accountId = t.accountId.isEmpty ? accountIdForMode(t.mode) : t.accountId;
    _projectId = t.projectId;
    _date = t.dateTime;
    _time = TimeOfDay.fromDateTime(t.dateTime);
    _originalReceipts = [...widget.initialReceipts];
    _storedReceipts = [...widget.initialReceipts];
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _merchant.dispose();
    super.dispose();
  }

  /// Opens a modal sheet and keeps the pinned Save bar hidden for its whole
  /// lifetime, including a FormSheet stacked on a PickerSheet.
  Future<T?> _runSheet<T>(Future<T?> Function() open) async {
    setState(() => _sheetDepth++);
    try {
      return await open();
    } finally {
      if (mounted) setState(() => _sheetDepth--);
    }
  }

  /// Confirms a merchant name before the entry is saved: reuse an existing
  /// spelling, or insert a new one with its first use count.
  Future<String> _confirmMerchant(String value) =>
      context.read<ExpenseStore>().ensureMerchant(value);

  /// Save commits typed-but-unconfirmed merchant text as the expense merchant.
  Future<void> _commitMerchantBeforeSave() async {
    if (!_isExpense) return;
    final typed = _merchant.text.trim();
    if (typed.isEmpty) return;
    final canonical = await _confirmMerchant(typed);
    _merchant.text = canonical.isEmpty ? typed : canonical;
    if (!_merchantSelected && mounted) {
      setState(() => _merchantSelected = true);
    }
  }

  String get _categoryType => _isExpense ? 'expense' : 'income';

  List<Category> _visibleCategories(ExpenseStore store) =>
      store.categoriesOf(_categoryType);

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final editing = widget.txn != null;
    final visibleCats = _visibleCategories(store);
    _categoryId ??= visibleCats.isNotEmpty ? visibleCats.first.id : null;

    return SnackBarInset(
      bottom: PinnedSaveBar.snackInset(context),
      child: Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: editing
            ? (_isExpense ? 'Edit expense' : 'Edit income')
            : (_isExpense ? 'Add expense' : 'Add income'),
        saveLabel: 'Save',
        onSave: _save,
        saveBarKey: const Key('add-save'),
        saveBarVisible: _sheetDepth == 0,
        onBack: () {
          if (_gridKeys[_categoryType]!.currentState?.exitEditing() ?? false) {
            return;
          }
          if (editing && _incomingReceipts.isNotEmpty) {
            unawaited(cleanupCapturedPaths(_incomingReceipts));
          }
          Navigator.of(context).pop();
        },
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.md),
            SegmentedTabs(
              labels: const ['Expense', 'Income'],
              selectedIndex: _isExpense ? 0 : 1,
              onChanged: (i) async {
                if ((i == 0) == _isExpense) return;
                final s = context.read<ExpenseStore>();
                if (i == 1 && s.categoriesOf('income').isEmpty) {
                  await s.ensureIncomeCategories();
                }
                if (!mounted) return;
                setState(() {
                  _isExpense = i == 0;
                  _categoryId = null;
                  _suggestedCategoryId = null;
                  _categoryChosen = false;
                });
              },
              // Expense / Income keep their meaning colours in both themes.
              selectedColor: _isExpense ? colors.expense : colors.income,
              centerLabels: true,
            ),
            const SizedBox(height: Spacing.xl),
            AmountField(
              controller: _amount,
              symbol: store.currencySymbol,
              valueColor: _isExpense ? colors.expense : colors.income,
              autofocus:
                  defaultTargetPlatform != TargetPlatform.android &&
                  defaultTargetPlatform != TargetPlatform.iOS,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
            ),
            // The visible gap under the box equals the one above it (24dp):
            // the Category header row is 48dp, so its title starts lower than
            // its line box. That inset is taken off the spacer.
            Builder(
              builder: (context) => SizedBox(
                height: math.max(
                  0.0,
                  Spacing.xl -
                      FormSectionTitle.inkInset(
                        context,
                        rowHeight: DesignTokens.formBackTap,
                      ),
                ),
              ),
            ),
            _categorySection(store),
            const SizedBox(height: Spacing.xl),
            FormSectionTitle(_isExpense ? 'Payment Method' : 'Received In'),
            const SizedBox(height: Spacing.md),
            _paymentRow(colors, store),
            const SizedBox(height: Spacing.xl),
            _detailsCard(context, colors, store),
            const SizedBox(height: Spacing.xl),
            ReceiptField(
              initial: _originalReceipts,
              onChanged: (paths) => _storedReceipts = paths,
              onCapturedChanged: (paths) => _incomingReceipts = paths,
            ),
            const SizedBox(height: Spacing.md),
          ],
        ),
      ),
      ),
    );
  }

  void _selectCategory(String id) {
    setState(() {
      _categoryId = id;
      _categoryChosen = true;
      _suggestedCategoryId = null;
      if (widget.txn != null) _categoryChanged = true;
    });
  }

  Widget _categorySection(ExpenseStore store) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CategoryGrid(
          store: store,
          type: _categoryType,
          gridKey: _gridKeys[_categoryType],
          selectedId: _categoryId,
          checkedId: _checkedId,
          runSheet: _runSheet<FormSheetValue>,
          onSelect: (id) {
            if (mounted) _selectCategory(id);
          },
          onRemoved: (id) {
            if (!mounted || _categoryId != id) return;
            final left = _visibleCategories(store);
            setState(
              () => _categoryId = left.isNotEmpty ? left.first.id : null,
            );
            _deletedSelection = id;
          },
          onRestored: (id) {
            if (mounted && _deletedSelection == id) {
              setState(() => _categoryId = id);
            }
          },
        ),
        if (_suggestedCategoryId != null)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppFilterChip(
                key: const Key('add-category-suggestion'),
                leadingIcon: AppIcons.sparkle,
                label: '${store.categoryOf(_suggestedCategoryId!).name}?',
                onTap: () => _selectCategory(_suggestedCategoryId!),
              ),
            ),
          ),
      ],
    );
  }

  /// Four equal payment tiles, so E-wallet never lands alone.
  Widget _paymentRow(AppColors colors, ExpenseStore store) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < store.activeAccounts.length; i++) ...[
          if (i > 0) const SizedBox(width: Spacing.sm),
          Expanded(child: _paymentTile(store.activeAccounts[i], colors)),
        ],
      ],
    );
  }

  Widget _paymentTile(Account a, AppColors colors) {
    final selected = _accountId == a.id;
    final foreground = selected ? colors.accent : colors.textPrimary;
    final icon = renderPaymentIcon(a.type);
    final tint = a.color == 0 ? colors.accent : Color(a.color);
    return SizedBox(
      height: DesignTokens.formPaymentTileHeight,
      child: ChoiceTile(
        key: Key('add-account-${a.id}'),
        label: a.name,
        icon: icon,
        selected: selected,
        radius: DesignTokens.formPaymentTileRadius,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.xs,
          vertical: Spacing.xs,
        ),
        onTap: () => setState(() {
          _accountId = a.id;
          _mode = modeForAccountType(a.type);
        }),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppIconTile(
              style: AppIconTiles.small,
              tint: tint,
              alwaysFilled: true,
              child: AppIcon(
                icon,
                size: DesignTokens.formPaymentIconSize,
                color: foreground,
              ),
            ),
            const SizedBox(height: 2),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailHalf(
    AppColors colors, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.xs,
        ),
        child: Center(
          child: Row(
            children: [
              Icon(
                icon,
                size: DesignTokens.formRowIcon,
                color: colors.textSecondary,
              ),
              const SizedBox(width: DesignTokens.formRowGap),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.formDetailLabelSize,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Ledger chosen for this entry, with a safe fallback if the id is unknown.
  String _ledgerName(ExpenseStore store) {
    for (final ledger in store.ledgers()) {
      if (ledger.id == _ledgerId) return ledger.name;
    }
    return store.currentLedger.name;
  }

  Future<void> _pickAccount(ExpenseStore store) async {
    final picked = await _runSheet<String?>(
      () => showPickerSheet<String>(
        context,
        title: 'Account',
        selected: _ledgerId,
        newLabel: 'New account',
        items: [
          for (final ledger in store.ledgers())
            PickerItem<String>(
              value: ledger.id,
              label: ledger.name,
              icon: ledger.iconData,
            ),
        ],
        onCreateNew: () async {
          final choice = await _runSheet<FormSheetValue>(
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
          store.rememberAccountChoice(choice.iconType, choice.iconValue);
          return id;
        },
      ),
    );
    if (picked != null && mounted) setState(() => _ledgerId = picked);
  }

  /// Date + Time + Account + Event + Note share one card with inset hairlines.
  Widget _detailsCard(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
  ) {
    return FormGroupCard(
      children: [
        SizedBox(
          height: DesignTokens.formRowHeight,
          child: Row(
            // Each half fills the row, so its whole 56dp height is the target.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _detailHalf(
                  colors,
                  icon: AppIcons.calendar,
                  label: dayStr(_date),
                  onTap: () async {
                    final picked = await showAppDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: _date,
                    );
                    if (picked != null && mounted) {
                      setState(() => _date = picked);
                    }
                  },
                ),
              ),
              Container(
                width: 1,
                height: DesignTokens.formDetailDividerHeight,
                color: colors.hairline,
              ),
              Expanded(
                child: _detailHalf(
                  colors,
                  icon: Icons.schedule,
                  label: _time.format(context),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (picked != null && mounted) {
                      setState(() => _time = picked);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        if (_isExpense)
          MerchantField(
            store: store,
            icon: AppIcons.merchant,
            iconColor: _merchantSelected ? colors.accent : null,
            initial: _merchant.text.isEmpty ? null : _merchant.text,
            onChanged: (value) => _merchant.text = value,
            onConfirm: _confirmMerchant,
            onSelectedChanged: (selected) =>
                setState(() => _merchantSelected = selected),
          ),
        FormRow(
          icon: Icons.account_balance_outlined,
          child: InkWell(
            key: const Key('add-account-row'),
            onTap: () => _pickAccount(store),
            child: Row(
              children: [
                SizedBox(
                  width: DesignTokens.formDetailLabelWidth,
                  child: Text(
                    'Account',
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    _ledgerName(store),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                Icon(
                  AppIcons.chevronDown,
                  size: DesignTokens.formRowIcon,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        FormRow(
          icon: AppIcons.event,
          child: InkWell(
            onTap: () => _pickEvent(context, store),
            child: Row(
              children: [
                SizedBox(
                  width: DesignTokens.formDetailLabelWidth,
                  child: Text(
                    'Event',
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const Spacer(),
                Flexible(
                  child: Text(
                    _projectId.isEmpty
                        ? 'No event'
                        : store.projectOf(_projectId).name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontSize: DesignTokens.formDetailLabelSize,
                      color: _projectId.isEmpty
                          ? colors.textSecondary
                          : colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.xs),
                Icon(
                  AppIcons.chevronDown,
                  size: DesignTokens.formRowIcon,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        FormRow(
          icon: AppIcons.note,
          child: TextField(
            controller: _note,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onChanged: _onNoteChanged,
            onSubmitted: (_) => _save(),
            cursorColor: colors.accent,
            style: AppType.body.copyWith(fontSize: DesignTokens.formNoteSize),
            decoration: InputDecoration(
              hintText: 'Note',
              hintStyle: AppType.body.copyWith(
                fontSize: DesignTokens.formNoteSize,
                color: colors.textSecondary,
              ),
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(
                vertical: DesignTokens.formNotePadV,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Events are picked from the shared PickerSheet; its last row opens the
  /// shared FormSheet and the new event is selected automatically.
  Future<void> _pickEvent(BuildContext context, ExpenseStore store) async {
    final picked = await _runSheet<String?>(
      () => showPickerSheet<String>(
        context,
        title: 'Event',
        selected: _projectId,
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
          final choice = await _runSheet<FormSheetValue>(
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
    if (picked != null && mounted) setState(() => _projectId = picked);
  }

  /// Category created through the shared FormSheet, then selected in place.
  void _onNoteChanged(String value) {
    if (_categoryChosen) {
      if (_suggestedCategoryId != null) {
        setState(() => _suggestedCategoryId = null);
      }
      return;
    }
    final rule = context.read<ExpenseStore>().categoryRuleFor(
          value,
          _isExpense ? 'expense' : 'income',
        );
    final next = rule?.categoryId;
    if (next != _suggestedCategoryId) {
      setState(() => _suggestedCategoryId = next);
    }
  }

  /// After a successful write: the confirm haptic fires, the tile's glyph
  /// cross-fades to a check and the screen holds briefly before it closes.
  /// Under reduced motion the haptic still fires but nothing waits.
  Future<void> _playSavedCheck() async {
    Haptics.confirm();
    if (!mounted) return;
    if (_categoryId == null) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    setState(() => _checkedId = _categoryId);
    await Future<void>.delayed(
      Duration(milliseconds: DesignTokens.motionSavedCheckHold.round()),
    );
  }

  Future<void> _save() async {
    // The check is on screen: this save already happened.
    if (_checkedId != null) return;
    final unchanged =
        widget.txn != null && _amount.text == _initialAmountText;
    final amount = unchanged ? widget.txn!.amount : readAmount(_amount.text);
    if (amount == null) {
      if (!mounted) return;
      AppSnackBar.show(context, 'Enter a valid amount (numbers only)');
      return;
    }
    if (_categoryId == null) {
      if (!mounted) return;
      AppSnackBar.show(context, 'Pick a category');
      return;
    }
    if (widget.txn != null) {
      await _saveEdit(amount);
      return;
    }
    final store = context.read<ExpenseStore>();
    await _commitMerchantBeforeSave();
    final ok = await store.addTransaction(
          type: _isExpense ? 'expense' : 'income',
          amount: amount,
          categoryId: _categoryId!,
      date: DateTime(
        _date.year,
        _date.month,
        _date.day,
        _time.hour,
        _time.minute,
      ),
          note: _note.text.trim(),
          mode: _mode,
          accountId: _accountId,
          ledgerId: _ledgerId,
          projectId: _projectId,
          id: _txnId,
          merchant: _isExpense ? _merchant.text.trim() : null,
        );
    if (!ok) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        'Could not save — storage failed. Your entry was not added. '
        'Please try again.',
      );
      return;
    }
    if (_incomingReceipts.isNotEmpty) {
      final receipts = await ReceiptStore.create();
      await receipts.attach(_txnId, _incomingReceipts);
      _incomingReceipts = [];
    }
    await _playSavedCheck();
    if (!mounted) return;
    _amount.clear();
    _note.clear();
    _merchant.clear();
    if (!mounted) return;
    AppSnackBar.show(context, 'Saved');
    widget.onSaved();
  }

  Future<void> _saveEdit(double amount) async {
    final store = context.read<ExpenseStore>();
    final txn = widget.txn!;
    await _commitMerchantBeforeSave();
    final ok = await store.updateTransaction(
      txn.id,
      amount: amount,
      note: _note.text.trim(),
      categoryId: _categoryId!,
      mode: _mode,
      accountId: _accountId,
      ledgerId: _ledgerId,
      date: DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute),
      projectId: _projectId,
      merchant: _isExpense ? _merchant.text.trim() : null,
    );
    if (!ok) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        'Could not save — storage failed. Your edit was not applied. '
        'Please try again.',
      );
      return;
    }
    // Photos are local-only: apply receipt changes only after the edit saved.
    try {
      final receipts = await ReceiptStore.create();
      final plan = planReceiptChanges(_originalReceipts, _storedReceipts);
      for (final path in plan.removed) {
        await receipts.removeOne(path);
      }
      if (_incomingReceipts.isNotEmpty) {
        final attached = await receipts.attach(txn.id, _incomingReceipts);
        _storedReceipts = [
          ..._storedReceipts.where((p) => !isCapturedReceiptPath(p)),
          ...attached,
        ];
        _incomingReceipts = [];
      }
    } catch (_) {
      // A photo failure must never undo an otherwise successful edit.
    }
    await _playSavedCheck();
    if (!mounted) return;
    AppSnackBar.show(context, 'Saved');
    final text = _note.text.trim();
    if (_categoryChanged &&
        text.length >= 2 &&
        store.categories.any((c) => c.id == _categoryId)) {
      final name = store.categoryOf(_categoryId!).name;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Always put "$text" in $name?'),
            duration: const Duration(seconds: 6),
            action: SnackBarAction(
              label: 'Yes',
              onPressed: () => store.addCategoryRule(
                text: text,
                categoryId: _categoryId!,
                type: txn.type,
              ),
            ),
          ),
        );
      }
    }
    Navigator.of(context).pop();
  }
}