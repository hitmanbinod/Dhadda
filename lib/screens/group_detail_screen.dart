import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/form/form.dart';
import '../widgets/group_members_card.dart';
import '../widgets/popup_menu.dart';
import '../widgets/press_scale.dart';
import 'split_bill_screen.dart';
import '../widgets/delete.dart';

/// Group page, in the order people ask: where do I stand, who owes whom,
/// then add an expense or settle up, then everything that happened.
class GroupDetailScreen extends StatefulWidget {
  final ExpenseStore store;
  final String groupId;

  const GroupDetailScreen({
    super.key,
    required this.store,
    required this.groupId,
  });

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  Group? get _group {
    for (final g in widget.store.groups) {
      if (g.id == widget.groupId) return g;
    }
    return null;
  }

  String _name(Group group, String memberId) =>
      memberId == kYouMemberId ? kYouMemberName : group.memberName(memberId);

  String _amount(double value) => widget.store.hideBalance
      ? hiddenMoney(widget.store.currencySymbol)
      : money(value);

  Future<void> _openSplit([GroupExpense? editing]) async {
    final group = _group;
    if (group == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SplitBillScreen(
          store: widget.store,
          groupId: group.id,
          editing: editing,
        ),
      ),
    );
  }

  Future<void> _settleUp(Group group) async {
    if (simplifyDebts(groupBalances(group)).isEmpty) {
      AppSnackBar.show(context, 'All settled up.');
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            _SettleUpScreen(store: widget.store, groupId: group.id),
      ),
    );
  }

  Future<bool> _confirmDelete(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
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
    return ok == true && mounted;
  }

  Future<void> _expenseMenu(Group group, GroupExpense expense) async {
    final colors = AppColors.of(context);
    final choice = await showPopupChoice<String>(
      context: context,
      items: [
        PopupItem(
          itemKey: const Key('group-expense-edit'),
          icon: AppIcons.edit,
          label: 'Edit',
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        PopupItem(
          itemKey: const Key('group-expense-delete'),
          icon: AppIcons.delete,
          label: 'Delete',
          color: colors.expense,
          onTap: () => Navigator.of(context).pop('delete'),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await _openSplit(expense);
    } else if (await _confirmDelete(
      'Delete expense?',
      expense.title.isEmpty ? 'Group expense' : expense.title,
    )) {
      if (!mounted) return;
      await deleteGroupExpenseWithUndo(context, widget.store, group, expense);
    }
  }

  Future<void> _paymentMenu(Group group, GroupSettlement s) async {
    final colors = AppColors.of(context);
    final choice = await showPopupChoice<String>(
      context: context,
      items: [
        PopupItem(
          itemKey: const Key('group-payment-delete'),
          icon: AppIcons.delete,
          label: 'Delete',
          color: colors.expense,
          onTap: () => Navigator.of(context).pop('delete'),
        ),
      ],
    );
    if (!mounted || choice != 'delete') return;
    if (await _confirmDelete(
      'Delete payment?',
      '${_name(group, s.fromMemberId)} paid ${_name(group, s.toMemberId)} '
          '${money(s.amount)}',
    )) {
      if (!mounted) return;
      await deleteGroupPaymentWithUndo(context, widget.store, group, s);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The page follows the store, so new expenses and payments show at once.
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final colors = AppColors.of(context);
    final group = _group;
    if (group == null) {
      return Scaffold(
        backgroundColor: colors.background,
        body: Center(child: Text('Group not found', style: AppType.body)),
      );
    }
    final transfers = simplifyDebts(groupBalances(group));
    // Expenses and payments in one newest-first timeline.
    final activity = <(int, Object)>[
      for (final e in group.expenses) (e.createdAt, e),
      for (final s in group.settlements) (s.createdAt, s),
    ]..sort((a, b) => b.$1.compareTo(a.$1));

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            child: SizedBox(
              height: DesignTokens.formAppBarHeight,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      AppIcons.back,
                      size: DesignTokens.navIcon,
                      color: colors.textPrimary,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.title.copyWith(
                            fontSize: DesignTokens.formTitleSize,
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          '${group.members.length} members',
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Spacing.screen,
                Spacing.sm,
                Spacing.screen,
                AppSpacing.sectionGap,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _balanceCard(group, transfers, colors),
                  const SizedBox(height: Spacing.block),
                  _actions(group, colors),
                  const SizedBox(height: AppSpacing.sectionGap),
                  _heading('Activity', colors),
                  const SizedBox(height: AppSpacing.headingToCard),
                  if (activity.isEmpty)
                    AppCard(
                      child: Text(
                        'No expenses yet. Add the first one.',
                        style: AppType.body.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    AppCard.group(
                      dividerIndent: Spacing.lg + 36 + Spacing.md,
                      children: [
                        for (final item in activity)
                          if (item.$2 is GroupExpense)
                            _expenseRow(group, item.$2 as GroupExpense, colors)
                          else
                            _paymentRow(
                              group,
                              item.$2 as GroupSettlement,
                              colors,
                            ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.sectionGap),
                  _heading('Members', colors),
                  const SizedBox(height: AppSpacing.headingToCard),
                  GroupMembersCard(
                    members: group.members,
                    onAdd: (name) =>
                        widget.store.addGroupMember(group.id, name),
                    onRemove: (id) async {
                      final removed = await removeGroupMemberWithUndo(
                        context,
                        widget.store,
                        group,
                        id,
                      );
                      if (!removed && context.mounted) {
                        AppSnackBar.show(
                          context,
                          'A member with shares cannot be removed.',
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _heading(String text, AppColors colors) => Text(
    text,
    style: AppType.title.copyWith(color: colors.textPrimary),
  );

  /// Your overall position first, then each debt as a plain sentence.
  Widget _balanceCard(
    Group group,
    List<GroupTransfer> transfers,
    AppColors colors,
  ) {
    final net = groupNetForYou(group);
    final settled = net.abs() <= kGroupEpsilon;
    final tone = settled
        ? colors.textPrimary
        : net > 0
        ? colors.income
        : colors.expense;
    return AppCard(
      key: const Key('group-balance'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            settled
                ? 'Your balance'
                : net > 0
                ? 'You are owed'
                : 'You owe',
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: Spacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              settled ? 'All settled up' : _amount(net.abs()),
              style: AppType.statValue.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: tone,
              ),
            ),
          ),
          if (transfers.isNotEmpty) ...[
            const SizedBox(height: Spacing.md),
            Divider(height: 1, color: colors.hairline),
            const SizedBox(height: Spacing.sm),
            for (final t in transfers) _debtLine(group, t, colors),
          ],
        ],
      ),
    );
  }

  Widget _debtLine(Group group, GroupTransfer t, AppColors colors) {
    final youPay = t.from == kYouMemberId;
    final youGet = t.to == kYouMemberId;
    final sentence = youPay
        ? 'You owe ${_name(group, t.to)}'
        : youGet
        ? '${_name(group, t.from)} owes you'
        : '${_name(group, t.from)} owes ${_name(group, t.to)}';
    final tone = youPay
        ? colors.expense
        : youGet
        ? colors.income
        : colors.textSecondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
      child: Row(
        children: [
          Expanded(
            child: Text(
              sentence,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(
                color: youPay || youGet
                    ? colors.textPrimary
                    : colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Text(
            _amount(t.amount),
            style: AppType.amount.copyWith(color: tone),
          ),
        ],
      ),
    );
  }

  /// Add expense is the main action; Settle up sits beside it, quieter.
  Widget _actions(Group group, AppColors colors) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DesignTokens.formSaveRadius),
    );
    return Row(
      children: [
        Expanded(
          child: PressScale(
            child: SizedBox(
              height: DesignTokens.formSaveHeight,
              child: FilledButton.icon(
                key: const Key('group-detail-add'),
                onPressed: () => _openSplit(),
                icon: const Icon(AppIcons.add, size: 20),
                label: const Text('Add expense'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accent,
                  foregroundColor: colors.onAccent,
                  shape: shape,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: PressScale(
            child: SizedBox(
              height: DesignTokens.formSaveHeight,
              child: FilledButton.icon(
                key: const Key('group-settle-up'),
                onPressed: () => _settleUp(group),
                icon: const Icon(AppIcons.loan, size: 20),
                label: const Text('Settle up'),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accent.withValues(alpha: 0.12),
                  foregroundColor: colors.accent,
                  shape: shape,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile(IconData icon, Color tone) => AppIconTile(
    style: AppIconTiles.small,
    tint: tone,
    alwaysFilled: true,
    child: AppIcon(icon, size: AppIconSize.row, color: tone),
  );

  Widget _row({
    required Key key,
    required VoidCallback onTap,
    required Widget leading,
    required String title,
    required String subtitle,
    required Widget trailing,
    required AppColors colors,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.sm),
            trailing,
          ],
        ),
      ),
    );
  }

  /// "Ana paid रू 1,200 · Dec 3" with what it means for you on the right.
  Widget _expenseRow(Group group, GroupExpense e, AppColors colors) {
    final effect = expenseEffectOnYou(e);
    final date = appDayShort(DateTime.fromMillisecondsSinceEpoch(e.createdAt));
    final (label, value, tone) = effect == null || effect.abs() <= kGroupEpsilon
        ? (effect == null ? 'not involved' : 'no balance', '', colors.textSecondary)
        : effect > 0
        ? ('you lent', _amount(effect), colors.income)
        : ('you borrowed', _amount(-effect), colors.expense);
    return _row(
      key: Key('group-expense-${e.id}'),
      onTap: () => _expenseMenu(group, e),
      leading: _tile(AppIcons.receipt, colors.accent),
      title: e.title.isEmpty ? 'Group expense' : e.title,
      subtitle: '${_name(group, e.paidByMemberId)} paid ${_amount(e.total)} · $date',
      colors: colors,
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(label, style: AppType.caption.copyWith(color: tone)),
          if (value.isNotEmpty)
            Text(value, style: AppType.amount.copyWith(color: tone)),
        ],
      ),
    );
  }

  Widget _paymentRow(Group group, GroupSettlement s, AppColors colors) {
    final date = appDayShort(DateTime.fromMillisecondsSinceEpoch(s.createdAt));
    return _row(
      key: Key('group-payment-${s.id}'),
      onTap: () => _paymentMenu(group, s),
      leading: _tile(AppIcons.loan, colors.income),
      title: '${_name(group, s.fromMemberId)} paid ${_name(group, s.toMemberId)}',
      subtitle: 'Payment · $date',
      colors: colors,
      trailing: Text(
        _amount(s.amount),
        style: AppType.amount.copyWith(color: colors.textPrimary),
      ),
    );
  }
}

/// Record a payment between two members. Suggested payments (the fewest
/// transfers that clear every balance) sit on top: one tap fills the form.
class _SettleUpScreen extends StatefulWidget {
  final ExpenseStore store;
  final String groupId;

  const _SettleUpScreen({required this.store, required this.groupId});

  @override
  State<_SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends State<_SettleUpScreen> {
  final _amount = TextEditingController();
  late String _from;
  late String _to;
  int _picked = 0;

  Group get _group =>
      widget.store.groups.firstWhere((g) => g.id == widget.groupId);

  List<GroupTransfer> get _suggested => simplifyDebts(groupBalances(_group));

  @override
  void initState() {
    super.initState();
    final first = _suggested.first;
    _from = first.from;
    _to = first.to;
    _amount.text = _plain(first.amount);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  /// "500" or "333.33": exact, never rounded to whole units.
  static String _plain(double v) {
    final cents = (v * 100).round();
    return cents % 100 == 0 ? '${cents ~/ 100}' : (cents / 100).toStringAsFixed(2);
  }

  String _name(String id) =>
      id == kYouMemberId ? kYouMemberName : _group.memberName(id);

  void _use(int i, GroupTransfer t) => setState(() {
    _picked = i;
    _from = t.from;
    _to = t.to;
    _amount.text = _plain(t.amount);
  });

  Future<void> _pick(bool from) async {
    final current = from ? _from : _to;
    final picked = await showPopupChoice<String>(
      context: context,
      items: [
        for (final m in _group.members)
          PopupItem(
            icon: AppIcons.person,
            label: m.name,
            selected: m.id == current,
            onTap: () => Navigator.of(context).pop(m.id),
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      _picked = -1;
      if (from) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  String? get _problem {
    if (_from == _to) return 'Choose two different people';
    if (parseAmount(_amount.text) == null) return 'Enter an amount above 0';
    return null;
  }

  Future<void> _save() async {
    if (_problem != null) return;
    await widget.store.addGroupSettlement(
      groupId: widget.groupId,
      fromMemberId: _from,
      toMemberId: _to,
      amount: parseAmount(_amount.text)!,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final problem = _problem;
    final suggested = _suggested;
    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: 'Settle up',
        saveLabel: 'Save',
        onSave: problem == null ? _save : null,
        saveCaption: problem == null
            ? null
            : Text(
                problem,
                style: AppType.caption.copyWith(color: colors.expense),
              ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            Text(
              'Suggested',
              style: AppType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: Spacing.md),
            AppCard.group(
              dividerIndent: Spacing.lg,
              children: [
                for (var i = 0; i < suggested.length; i++)
                  InkWell(
                    key: Key('settle-suggestion-$i'),
                    onTap: () => _use(i, suggested[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.lg,
                        vertical: Spacing.md,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${_name(suggested[i].from)} pays '
                              '${_name(suggested[i].to)}',
                              style: AppType.body.copyWith(
                                fontWeight: i == _picked
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            money(suggested[i].amount),
                            style: AppType.amount.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(width: Spacing.md),
                          Icon(
                            i == _picked
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            size: 22,
                            color: i == _picked
                                ? colors.accent
                                : colors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            FormGroupCard(
              children: [
                FormRow(
                  icon: Icons.north_east,
                  onTap: () => _pick(true),
                  child: _labelled(colors, 'From', _name(_from)),
                ),
                FormRow(
                  icon: Icons.south_west,
                  onTap: () => _pick(false),
                  child: _labelled(colors, 'To', _name(_to)),
                ),
              ],
            ),
            const SizedBox(height: Spacing.block),
            AmountField(
              controller: _amount,
              symbol: widget.store.currencySymbol,
              onChanged: (_) => setState(() => _picked = -1),
            ),
            const SizedBox(height: AppSpacing.sectionGap),
          ],
        ),
      ),
    );
  }

  Widget _labelled(AppColors colors, String label, String value) => Row(
    children: [
      Text(label, style: AppType.body.copyWith(color: colors.textSecondary)),
      const SizedBox(width: Spacing.md),
      Expanded(
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.right,
          style: AppType.body.copyWith(
            fontWeight: FontWeight.w500,
            color: colors.textPrimary,
          ),
        ),
      ),
      const SizedBox(width: Spacing.xs),
      Icon(AppIcons.chevronDown, size: 20, color: colors.textSecondary),
    ],
  );
}
