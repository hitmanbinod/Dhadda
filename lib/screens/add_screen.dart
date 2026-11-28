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
import '../widgets/form/form.dart';
import '../widgets/form/merchant_field.dart';
import '../widgets/menu_icons.dart';
import '../widgets/payment_icon.dart';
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
  String _projectId = '';
  DateTime _date = DateTime.now();
  TimeOfDay _time = TimeOfDay.now();
  String _mode = 'cash';
  String _accountId = 'acct_cash';
  String _ledgerId = kPersonalLedgerId;
  bool _reordering = false;
  int _categoryPage = 0;
  final PageController _categoryPager = PageController();
  bool _categoryChosen = false;
  bool _categoryChanged = false;
  String? _suggestedCategoryId;
  final String _txnId = const Uuid().v4();
  List<String> _incomingReceipts = [];
  List<String> _storedReceipts = [];
  List<String> _originalReceipts = [];

  /// Nested add/customise sheets stack; the Save bar returns only when the
  /// last one closes.
  int _sheetDepth = 0;
  bool _merchantSelected = false;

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
    _merchant.text = t.merchant ?? '';
    _merchantSelected = t.merchant != null && t.merchant!.trim().isNotEmpty;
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
    _merchant.dispose();
    _categoryPager.dispose();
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

  /// Icon above label: the same tile component as Payment Method, with the
  /// category's own icon colour kept exactly as before.
  Widget _categoryContent(Category c, AppColors colors, bool selected) {
    final iconColor = selected
        ? colors.accent
        : c.id == 'other'
        ? colors.textSecondary
        : c.colorValue;
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(c.iconData, size: DesignTokens.formPaymentIconSize, color: iconColor),
        const SizedBox(height: Spacing.xs),
        Text(
          c.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.caption.copyWith(
            fontSize: DesignTokens.formAmountCaptionSize,
            fontWeight: FontWeight.w600,
            color: selected ? colors.accent : colors.textPrimary,
          ),
        ),
      ],
    );
  }

  /// One 72dp / 16dp-radius category tile. Long press enters edit mode; in
  /// edit mode the tile becomes a drag target and gains a remove badge.
  Widget _categoryTile(
    Category c,
    int index,
    AppColors colors,
    ExpenseStore store,
  ) {
    final selected = _categoryId == c.id;
    final tile = ChoiceTile(
      key: ValueKey(c.id),
      label: c.name,
      icon: c.iconData,
      selected: selected,
      radius: DesignTokens.formPaymentTileRadius,
      padding: const EdgeInsets.all(Spacing.sm),
      onTap: _reordering ? null : () => _selectCategory(c.id),
      onLongPress: () => setState(() => _reordering = true),
      content: _categoryContent(c, colors, selected),
    );
    if (!_reordering) return tile;
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != c.id,
      onAcceptWithDetails: (details) async {
        await store.moveCategoryTo(details.data, index);
      },
      builder: (context, candidate, rejected) => LongPressDraggable<String>(
        data: c.id,
        feedback: Transform.scale(
          scale: 1.07,
          child: Container(
            width: 96,
            height: DesignTokens.formPaymentTileHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(
                DesignTokens.formPaymentTileRadius,
              ),
              boxShadow: [
                BoxShadow(color: colors.shadow, blurRadius: 14, offset: const Offset(0, 5)),
              ],
            ),
            child: tile,
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.35, child: tile),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            tile,
            Positioned(
              top: DesignTokens.formMerchantBadgeOffset,
              right: DesignTokens.formMerchantBadgeOffset,
              child: GestureDetector(
                onTap: () => _deleteCategory(c, store),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5484D),
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.background, width: 2),
                  ),
                  child: const Icon(Icons.close, size: 14, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteCategory(Category c, ExpenseStore store) async {
    final wasSelected = _categoryId == c.id;
    await store.deleteCategory(c.id);
    if (!mounted) return;
    setState(() {
      if (wasSelected) {
        _categoryId = store.categories.isNotEmpty ? store.categories.first.id : null;
      }
      final pages = (store.categories.length / 8).ceil();
      if (_categoryPage >= pages) _categoryPage = pages - 1 < 0 ? 0 : pages - 1;
    });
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
        saveBarVisible: _sheetDepth == 0,
        onBack: () {
          if (_reordering) {
            setState(() => _reordering = false);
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
              onChanged: (i) => setState(() => _isExpense = i == 0),
              selectedColor: Theme.of(context).brightness == Brightness.light
                  ? colors.accent
                  : (_isExpense ? colors.expense : colors.income),
              lightPill: true,
            ),
            const SizedBox(height: Spacing.lg),
            AmountField(
              controller: _amount,
              symbol: store.currencySymbol,
              valueColor: _isExpense ? colors.expense : colors.income,
              autofocus: defaultTargetPlatform != TargetPlatform.android &&
                  defaultTargetPlatform != TargetPlatform.iOS,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              alignLeft: true,
            ),
            const SizedBox(height: Spacing.xl),
            _categorySection(context, colors, store),
            const SizedBox(height: Spacing.xl),
            _sectionTitle(_isExpense ? 'Payment Method' : 'Received In'),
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

  /// Four columns, two rows per page, in the saved category order. Pages are
  /// paged horizontally with small dots; long-press swaps New for Done.
  Widget _categorySection(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
  ) {
    final pages = (store.categories.length / 8).ceil().clamp(1, 9999);
    if (_categoryPage >= pages) _categoryPage = pages - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _sectionTitle('Category'),
            const Spacer(),
            TextButton.icon(
              key: const Key('add-new-category'),
              onPressed: () => _reordering
                  ? setState(() => _reordering = false)
                  : _newCategory(context, store),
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
              icon: Icon(
                _reordering ? Icons.check : Icons.add,
                size: DesignTokens.formNewIconSize,
              ),
              label: Text(_reordering ? 'Done' : 'New'),
            ),
          ],
        ),
        const SizedBox(height: Spacing.xs),
        if (_reordering)
          Padding(
            padding: const EdgeInsets.only(bottom: Spacing.sm),
            child: Text(
              'Drag to reorder · tap ✕ to remove',
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        SizedBox(
          height: DesignTokens.formPaymentTileHeight * 2 + Spacing.sm,
          child: PageView.builder(
            controller: _categoryPager,
            clipBehavior: Clip.none,
            onPageChanged: (i) => setState(() => _categoryPage = i),
            itemCount: pages,
            itemBuilder: (context, page) {
              final count = (store.categories.length - page * 8).clamp(0, 8);
              return Column(
                children: [
                  for (var row = 0; row < 2; row++)
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: row == 0 ? Spacing.sm : 0,
                      ),
                      child: Row(
                        children: [
                          for (var col = 0; col < 4; col++) ...[
                            if (col > 0) const SizedBox(width: Spacing.sm),
                            Expanded(
                              child: SizedBox(
                                height: DesignTokens.formPaymentTileHeight,
                                child: col + row * 4 < count
                                    ? _categoryTile(
                                        store.categories[
                                            page * 8 + col + row * 4],
                                        page * 8 + col + row * 4,
                                        colors,
                                        store,
                                      )
                                    : const SizedBox(),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (pages > 1)
          Padding(
            padding: const EdgeInsets.only(top: Spacing.sm),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pages; i++)
                  Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _categoryPage
                          ? colors.accent
                          : colors.textSecondary.withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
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
    final picked = await _runSheet<String?>(
      () => showPickerSheet<String>(
        context,
        title: 'Account',
        selected: _ledgerId,
        newLabel: '+ New account',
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
              cta: 'Create account',
              nameKey: const Key('account-new-name'),
              ctaKey: const Key('account-new-save'),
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
        if (_isExpense)
          FormRow(
            icon: Icons.storefront_outlined,
            iconColor: _merchantSelected ? colors.accent : null,
            alignIconTop: true,
            child: MerchantField(
              store: store,
              initial: _merchant.text.isEmpty ? null : _merchant.text,
              onChanged: (value) => _merchant.text = value,
              onConfirm: _confirmMerchant,
              onSelectedChanged: (selected) =>
                  setState(() => _merchantSelected = selected),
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

  /// Events are picked from the shared PickerSheet; its last row opens the
  /// shared FormSheet and the new event is selected automatically.
  Future<void> _pickEvent(BuildContext context, ExpenseStore store) async {
    final picked = await _runSheet<String?>(
      () => showPickerSheet<String>(
        context,
        title: 'Event',
        selected: _projectId,
        newLabel: '+ New event',
        items: [
          PickerItem<String>(
            value: '',
            label: 'No event',
            icon: menuAllIcon,
          ),
          for (final p in store.projects)
            PickerItem<String>(
              value: p.id,
              label: p.name,
              icon: p.iconData,
            ),
        ],
        onCreateNew: () async {
          final choice = await _runSheet<FormSheetValue>(
            () => showFormSheet(
              context,
              title: 'New event',
              namePlaceholder: 'Event name (Trip, Wedding, Birthday…)',
              iconSet: FormIconSet.event,
              cta: 'Create event',
            ),
          );
          if (choice == null || choice.name.isEmpty) return null;
          final name = choice.name.toLowerCase();
          final existing = store.projects.cast<Project?>().firstWhere(
                (p) => p!.name.toLowerCase() == name,
                orElse: () => null,
              );
          if (existing != null) return existing.id;
          final id = await store.addProject(choice.name, '');
          final icon = choice.iconCodePoint ?? kIconChoices.first.codePoint;
          await store.updateProject(id, icon: icon);
          return id;
        },
      ),
    );
    if (picked != null && mounted) setState(() => _projectId = picked);
  }

  /// Category created through the shared FormSheet, then selected in place.
  Future<void> _newCategory(
    BuildContext context,
    ExpenseStore store,
  ) async {
    final choice = await _runSheet<FormSheetValue>(
      () => showFormSheet(
        context,
        title: 'New category',
        namePlaceholder: 'Category name (Gym, Baby, Car…)',
        iconSet: FormIconSet.category,
        cta: 'Create category',
      ),
    );
    if (choice == null || choice.name.isEmpty || !mounted) return;
    final trimmed = choice.name.trim();
    // Reuse an existing category instead of silently duplicating it.
    final existing = store.categories.cast<Category?>().firstWhere(
          (c) => c!.name.toLowerCase() == trimmed.toLowerCase(),
          orElse: () => null,
        );
    if (existing != null) {
      _selectCategory(existing.id);
      return;
    }
    final id = await store.addCategory(trimmed);
    final icon = choice.iconCodePoint;
    if (icon != null) await store.updateCategory(id, icon: icon);
    if (!mounted) return;
    _selectCategory(id);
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
    final store = context.read<ExpenseStore>();
    await _commitMerchantBeforeSave();
    final ok = await store.addTransaction(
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
          merchant: _isExpense ? _merchant.text.trim() : null,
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
    _merchant.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Saved')));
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