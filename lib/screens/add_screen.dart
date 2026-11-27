import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../app_dates.dart';
import '../format.dart';
import '../receipts.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_switcher_sheet.dart';
import '../widgets/form/form.dart';
import '../widgets/menu_icons.dart';
import '../widgets/payment_icon.dart';
import '../widgets/popup_menu.dart';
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

class _AddScreenState extends State<AddScreen>
    with SingleTickerProviderStateMixin {
  bool _isExpense = true;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _categoryId;
  String _projectId = '';
  static const _kAddNew = '__add_new_event__';
  DateTime _date = DateTime.now();
  TimeOfDay _time = TimeOfDay.now();
  String _mode = 'cash';
  String _accountId = 'acct_cash';
  String _ledgerId = kPersonalLedgerId;
  bool _reordering = false;
  bool _categoryChosen = false;
  bool _categoryChanged = false;
  String? _suggestedCategoryId;
  final String _txnId = const Uuid().v4();
  List<String> _incomingReceipts = [];
  List<String> _storedReceipts = [];
  List<String> _originalReceipts = [];
  late final AnimationController _jiggle = AnimationController(
      duration: Motion.base, vsync: this)
    ..repeat(reverse: true);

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
    _amount.text = t.amount.toStringAsFixed(
      t.amount.truncateToDouble() == t.amount ? 0 : 2,
    );
    _note.text = t.note;
    _categoryId = store.categories.any((c) => c.id == t.categoryId)
        ? t.categoryId
        : (store.categories.isNotEmpty ? store.categories.first.id : null);
    _mode = const ['cash', 'bank', 'card', 'ewallet'].contains(t.mode)
        ? t.mode
        : 'cash';
    _accountId = t.accountId.isEmpty
        ? accountIdForMode(t.mode)
        : t.accountId;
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
    _jiggle.dispose();
    super.dispose();
  }

  /// One category pill, jiggling while the row is being arranged.
  Widget _catChip(Category c) {
    final colors = AppColors.of(context);
    final selected = _categoryId == c.id;
    final tile = ChoiceTile(
      key: ValueKey(c.id),
      label: c.name,
      icon: c.iconData,
      selected: selected,
      onTap: () => _selectCategory(c.id),
      onLongPress: () => setState(() => _reordering = true),
      content: _categoryContent(c, colors, selected),
    );
    if (!_reordering) return tile;
    return RotationTransition(
      turns: Tween<double>(begin: -0.012, end: 0.012).animate(_jiggle),
      child: tile,
    );
  }

  /// Outlined icon at one size in a 20 dp slot, 6 dp gap, ellipsised label.
  Widget _categoryContent(Category c, AppColors colors, bool selected) {
    final iconColor = selected
        ? colors.accent
        : c.id == 'other'
        ? colors.textSecondary
        : c.colorValue;
    return Row(
      children: [
        SizedBox(
          width: DesignTokens.formRowIcon,
          child: Icon(c.iconData, size: 18, color: iconColor),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            c.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: selected ? colors.accent : colors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final editing = widget.txn != null;
    _categoryId ??= store.categories.isNotEmpty
        ? store.categories.first.id
        : null;

    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: editing
            ? (_isExpense ? 'Edit expense' : 'Edit income')
            : (_isExpense ? 'Add expense' : 'Add income'),
        saveLabel: editing ? 'Save changes' : (_isExpense ? 'Save expense' : 'Save income'),
        onSave: _save,
        saveBarKey: const Key('add-save'),
        onBack: () {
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
              onChanged: (i) => setState(() => _isExpense = i == 0),
              selectedColor: _isExpense ? colors.expense : colors.income,
            ),
            const SizedBox(height: Spacing.lg),
            AmountField(
              controller: _amount,
              symbol: store.currencySymbol,
              autofocus: defaultTargetPlatform != TargetPlatform.android &&
                  defaultTargetPlatform != TargetPlatform.iOS,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
            ),
            const SizedBox(height: Spacing.xl),
            _categorySection(context, colors, store),
            const SizedBox(height: Spacing.xl),
            _sectionTitle('Payment'),
            const SizedBox(height: Spacing.md),
            _paymentRow(colors, store),
            const SizedBox(height: Spacing.xl),
            _detailsCard(context, colors, store),
            const SizedBox(height: Spacing.xl),
            _receiptHeader(colors),
            const SizedBox(height: Spacing.md),
            ReceiptField(
              initial: _originalReceipts,
              onChanged: (paths) => _storedReceipts = paths,
              onCapturedChanged: (paths) => _incomingReceipts = paths,
            ),
            const SizedBox(height: Spacing.md),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Semantics(
        header: true,
        child: Text(
          title,
          style: AppType.title.copyWith(
            fontSize: DesignTokens.formTitleSize,
            color: AppColors.of(context).textPrimary,
          ),
        ),
      );

  void _selectCategory(String id) {
    setState(() {
      _categoryId = id;
      _categoryChosen = true;
      _suggestedCategoryId = null;
      if (widget.txn != null) _categoryChanged = true;
    });
  }

  /// Category header with an accent text button and an even grid of pills.
  Widget _categorySection(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _sectionTitle('Category'),
            const Spacer(),
            Tooltip(
              message: 'Add your own category',
              child: TextButton.icon(
                key: const Key('add-new-category'),
                onPressed: () => _newCategory(context, store),
                style: TextButton.styleFrom(
                  foregroundColor: colors.accent,
                  minimumSize: const Size(
                    DesignTokens.formBackTap,
                    DesignTokens.formBackTap,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: AppType.body.copyWith(
                    fontSize: DesignTokens.formNewButtonSize,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                icon: const Icon(
                  Icons.add,
                  size: DesignTokens.formNewIconSize,
                ),
                label: const Text('New'),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.md),
        if (_reordering) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'Drag chips to arrange',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _reordering = false),
                child: const Text('Done'),
              ),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          SizedBox(
            height: DesignTokens.formCategoryTileHeight,
            child: ReorderableListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: store.categories.length,
              onReorderItem: (oldI, newI) async {
                await store.moveCategoryTo(store.categories[oldI].id, newI);
              },
              itemBuilder: (ctx, i) => Padding(
                key: ValueKey(store.categories[i].id),
                padding: const EdgeInsets.only(right: Spacing.sm),
                child: _catChip(store.categories[i]),
              ),
            ),
          ),
        ] else
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth <
                      DesignTokens.formCategoryGridMinWidth
                  ? 2
                  : 3;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisExtent: DesignTokens.formCategoryTileHeight,
                  crossAxisSpacing: Spacing.sm,
                  mainAxisSpacing: Spacing.sm,
                ),
                itemCount: store.categories.length,
                itemBuilder: (context, i) {
                  final c = store.categories[i];
                  final selected = _categoryId == c.id;
                  return ChoiceTile(
                    key: ValueKey(c.id),
                    label: c.name,
                    icon: c.iconData,
                    selected: selected,
                    radius: DesignTokens.formCategoryTileRadius,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.md,
                    ),
                    onTap: () => _selectCategory(c.id),
                    onLongPress: () => setState(() => _reordering = true),
                    content: _categoryContent(c, colors, selected),
                  );
                },
              );
            },
          ),
        if (_suggestedCategoryId != null)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.xs),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(
                key: const Key('add-category-suggestion'),
                avatar: const Icon(Icons.auto_awesome_outlined, size: 16),
                label: Text(
                  '${store.categoryOf(_suggestedCategoryId!).name}?',
                ),
                onPressed: () => _selectCategory(_suggestedCategoryId!),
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
    final icon = paymentIconForType(a.type);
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
            Icon(
              icon,
              size: DesignTokens.formPaymentIconSize,
              color: foreground,
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              a.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _receiptHeader(AppColors colors) => Semantics(
        header: true,
        child: RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: 'Receipt',
                style: AppType.title.copyWith(
                  fontSize: DesignTokens.formTitleSize,
                  color: colors.textPrimary,
                ),
              ),
              TextSpan(
                text: ' optional',
                style: AppType.caption.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      );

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
    final picked = await AccountSwitcherSheet.pick(context, store, _ledgerId);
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
            children: [
              Expanded(
                child: _detailHalf(
                  colors,
                  icon: Icons.calendar_today_outlined,
                  label: dayStr(_date),
                  onTap: () async {
                    final picked = await showAppDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(
                        const Duration(days: 365),
                      ),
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
        FormRow(
          icon: Icons.account_balance_outlined,
          child: InkWell(
            key: const Key('add-account-row'),
            onTap: () => _pickAccount(store),
            child: Row(
              children: [
                Text(
                  'Account',
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.formDetailLabelSize,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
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
                  Icons.keyboard_arrow_down,
                  size: DesignTokens.formRowIcon,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        FormRow(
          icon: Icons.event_outlined,
          child: InkWell(
            onTap: () => _pickEvent(context, store),
            child: Row(
              children: [
                Text(
                  'Event',
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.formDetailLabelSize,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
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
                  Icons.keyboard_arrow_down,
                  size: DesignTokens.formRowIcon,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        FormRow(
          icon: Icons.notes_outlined,
          child: TextField(
            controller: _note,
            minLines: 1,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onChanged: _onNoteChanged,
            onSubmitted: (_) => _save(),
            cursorColor: colors.accent,
            style: AppType.body.copyWith(
              fontSize: DesignTokens.formNoteSize,
            ),
            decoration: InputDecoration(
              hintText: 'Note (optional)',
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

  Future<void> _pickEvent(BuildContext context, ExpenseStore store) async {
    final picked = await showPopupChoice<String>(
      context: context,
      items: [
        PopupItem(
          icon: menuAllIcon,
          label: 'No event',
          onTap: () => Navigator.of(context).pop(''),
        ),
        for (final p in store.projects)
          PopupItem(
            icon: p.iconData,
            label: p.name,
            onTap: () => Navigator.of(context).pop(p.id),
          ),
        PopupItem(
          icon: menuAddIcon,
          label: 'Add new event',
          dividerBefore: store.projects.isNotEmpty,
          onTap: () => Navigator.of(context).pop(_kAddNew),
        ),
      ],
    );
    if (picked != null) await _pickProject(picked);
  }

  /// Event picked from the dropdown - or created inline without
  /// leaving the Add screen.
  Future<void> _pickProject(String? v) async {
    if (v == null) return;
    if (v != _kAddNew) {
      setState(() => _projectId = v);
      return;
    }
    final name = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New event'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Name (Trekking, Outing...)',
                    border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(
                controller: note,
                decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty && mounted) {
      final id = await context
          .read<ExpenseStore>()
          .addProject(name.text.trim(), note.text.trim());
      setState(() => _projectId = id);
    }
  }

  /// Category picked from the chip row - or created inline without
  /// leaving the Add screen.
  Future<void> _newCategory(
      BuildContext context, ExpenseStore store) async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New category'),
        content: TextField(
          controller: name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          // Accept the keyboard's Done key: with the keyboard open, some
          // devices swallow the first tap on the dialog buttons.
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.of(ctx).pop(true),
          decoration: const InputDecoration(
            labelText: 'Name (Gym, Baby, Car...)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    final trimmed = name.text.trim();
    if (ok != true || trimmed.isEmpty || !mounted) return;
    // Reuse an existing category instead of silently duplicating it.
    final existing = store.categories
        .cast<Category?>()
        .firstWhere(
          (c) => c!.name.toLowerCase() == trimmed.toLowerCase(),
          orElse: () => null,
        );
    if (existing != null) {
      setState(() {
        _categoryId = existing.id;
        _categoryChosen = true;
      });
      return;
    }
    final id = await store.addCategory(trimmed);
    if (!mounted) return;
    setState(() {
      _categoryId = id;
      _categoryChosen = true;
    });
  }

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
    if (next != _suggestedCategoryId) setState(() => _suggestedCategoryId = next);
  }

  Future<void> _save() async {
    final amount = parseAmount(_amount.text);
    if (amount == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter a valid amount (numbers only)')));
      return;
    }
    if (_categoryId == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pick a category')));
      return;
    }
    if (widget.txn != null) {
      await _saveEdit(amount);
      return;
    }
    final ok = await context.read<ExpenseStore>().addTransaction(
          type: _isExpense ? 'expense' : 'income',
          amount: amount,
          categoryId: _categoryId!,
          date: DateTime(_date.year, _date.month, _date.day,
              _time.hour, _time.minute),
          note: _note.text.trim(),
          mode: _mode,
          accountId: _accountId,
          ledgerId: _ledgerId,
          projectId: _projectId,
          id: _txnId,
        );
    if (!ok) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Could not save — storage failed. Your entry was not added. '
              'Please try again.')));
      return;
    }
    if (_incomingReceipts.isNotEmpty) {
      final receipts = await ReceiptStore.create();
      await receipts.attach(_txnId, _incomingReceipts);
      _incomingReceipts = [];
    }
    _amount.clear();
    _note.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
    widget.onSaved();
  }

  Future<void> _saveEdit(double amount) async {
    final store = context.read<ExpenseStore>();
    final txn = widget.txn!;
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
    );
    if (!ok) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
          'Could not save — storage failed. Your edit was not applied. '
          'Please try again.',
        ),
      ));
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
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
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