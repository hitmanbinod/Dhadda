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
import '../widgets/app_card.dart';
import '../widgets/form/form.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/receipt_field.dart';

IconData _accountIcon(String type) => switch (type) {
      'cash' => Icons.money_outlined,
      'bank' => Icons.account_balance_outlined,
      'card' => Icons.credit_card_outlined,
      'wallet' => Icons.account_balance_wallet_outlined,
      'other' => Icons.account_circle_outlined,
      _ => Icons.money_outlined,
    };

/// 3-tap entry: amount + category + date. Everything else optional.
class AddScreen extends StatefulWidget {
  final VoidCallback onSaved;

  /// Quick-add widgets can open the form with income preselected.
  final bool initialIsExpense;

  const AddScreen({
    super.key,
    required this.onSaved,
    this.initialIsExpense = true,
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
  bool _reordering = false;
  bool _categoryChosen = false;
  String? _suggestedCategoryId;
  final String _txnId = const Uuid().v4();
  List<String> _incomingReceipts = [];
  late final AnimationController _jiggle = AnimationController(
      duration: const Duration(milliseconds: 280), vsync: this)
    ..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _isExpense = widget.initialIsExpense;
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
      onTap: () => setState(() {
        _categoryId = c.id;
        _categoryChosen = true;
        _suggestedCategoryId = null;
      }),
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
        ? colors.onAccent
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
              fontWeight: FontWeight.w500,
              color: selected ? colors.onAccent : colors.textPrimary,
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
    _categoryId ??= store.categories.isNotEmpty
        ? store.categories.first.id
        : null;

    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: _isExpense ? 'Add expense' : 'Add income',
        saveLabel: _isExpense ? 'Save expense' : 'Save income',
        onSave: _save,
        saveBarKey: const Key('add-save'),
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
            const SizedBox(height: Spacing.lg),
            _detailsCard(context, colors, store),
            const SizedBox(height: Spacing.lg),
            ReceiptField(
              initial: const [],
              onChanged: (_) {},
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
                    onTap: () => setState(() {
                      _categoryId = c.id;
                      _categoryChosen = true;
                      _suggestedCategoryId = null;
                    }),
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
                onPressed: () => setState(() {
                  _categoryId = _suggestedCategoryId;
                  _categoryChosen = true;
                  _suggestedCategoryId = null;
                }),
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
    final foreground = selected ? colors.onAccent : colors.textSecondary;
    final icon = _accountIcon(a.type);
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
                fontWeight: FontWeight.w500,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailBadge(IconData icon, AppColors colors) => Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.surface2,
          borderRadius: Radii.iconRadius,
        ),
        child: Icon(icon, size: 16, color: colors.textSecondary),
      );

  Widget _detailDivider(AppColors colors) => Padding(
        padding: const EdgeInsets.only(
          left: Spacing.lg + 28 + Spacing.md,
          right: Spacing.lg,
        ),
        child: Divider(height: 1, thickness: 1, color: colors.hairline),
      );

  /// Date + Time + Event + Note share one card with inset hairlines.
  Widget _detailsCard(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
  ) {
    return AppCard(
      radius: Radii.cardLargeRadius,
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.lg,
              vertical: Spacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 64,
                  child: _detailAction(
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
                const SizedBox(width: Spacing.sm),
                Expanded(
                  flex: 36,
                  child: _detailAction(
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
          _detailDivider(colors),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.lg,
              vertical: 2,
            ),
            child: Row(
              children: [
                _detailBadge(Icons.event_outlined, colors),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _projectId,
                    decoration: const InputDecoration(
                      labelText: 'Event (optional)',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('No event'),
                      ),
                      for (final p in store.projects)
                        DropdownMenuItem(value: p.id, child: Text(p.name)),
                      const DropdownMenuItem(
                        value: _kAddNew,
                        child: Text('+ Add new event'),
                      ),
                    ],
                    onChanged: _pickProject,
                  ),
                ),
              ],
            ),
          ),
          _detailDivider(colors),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.lg,
              vertical: 2,
            ),
            child: Row(
              children: [
                _detailBadge(Icons.note_outlined, colors),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: TextField(
                    controller: _note,
                    textInputAction: TextInputAction.done,
                    onChanged: _onNoteChanged,
                    onSubmitted: (_) => _save(),
                    style: AppType.body.copyWith(fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'Note (optional)',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailAction(
    AppColors colors, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: Radii.iconRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
        child: Row(
          children: [
            _detailBadge(icon, colors),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body.copyWith(
                  fontSize: 13,
                  color: colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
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
    final ok = await context.read<ExpenseStore>().addTransaction(
          type: _isExpense ? 'expense' : 'income',
          amount: amount,
          categoryId: _categoryId!,
          date: DateTime(_date.year, _date.month, _date.day,
              _time.hour, _time.minute),
          note: _note.text.trim(),
          mode: _mode,
          accountId: _accountId,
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
}