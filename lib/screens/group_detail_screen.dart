import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';
import '../widgets/form/form.dart';
import '../widgets/group_members_card.dart';
import '../widgets/group_widgets.dart';
import '../widgets/popup_menu.dart';
import '../widgets/press_scale.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/stat_strip.dart';
import '../widgets/top_bar_action.dart';
import 'group_expense_screen.dart';
import 'group_settle_screen.dart';
import 'split_bill_screen.dart';

/// Group page: where you stand, add an expense or settle up, then three tabs:
/// what was spent, who owes whom, and who is in the group.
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
  static const _expensesTab = 0;
  static const _balancesTab = 1;

  int _tab = _expensesTab;

  Group? get _group {
    for (final g in widget.store.groups) {
      if (g.id == widget.groupId) return g;
    }
    return null;
  }

  String _amount(double value) => widget.store.hideBalance
      ? hiddenMoney(widget.store.currencySymbol)
      : money(value);

  Future<void> _push(Widget screen) =>
      Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => screen));

  Future<void> _addExpense(Group group) =>
      _push(SplitBillScreen(store: widget.store, groupId: group.id));

  Future<void> _settleUp(Group group, [int initial = 0]) async {
    if (simplifyDebts(groupBalances(group)).isEmpty) {
      AppSnackBar.show(context, 'All settled up.');
      return;
    }
    await _push(
      GroupSettleScreen(
        store: widget.store,
        groupId: group.id,
        initial: initial,
      ),
    );
  }

  Future<void> _rename(Group group) async {
    final result = await showFormSheet(
      context,
      title: 'Rename group',
      namePlaceholder: 'Group name',
      iconSet: FormIconSet.none,
      cta: 'Save',
      initialName: group.name,
    );
    if (result == null) return;
    await widget.store.updateGroupName(group.id, result.name);
  }

  Future<void> _deleteGroup(Group group) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete group?'),
        content: Text('${group.name}, with its expenses and payments.'),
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
    if (ok != true || !mounted) return;
    // Leave first: the page has nothing to show once the group is gone.
    final navigator = Navigator.of(context);
    final done = deleteGroupWithUndo(context, widget.store, group);
    navigator.pop();
    await done;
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete payment?'),
        content: Text(
          '${groupMemberLabel(group, s.fromMemberId)} paid '
          '${groupMemberLabel(group, s.toMemberId)} ${money(s.amount)}',
        ),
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
    if (ok != true || !mounted) return;
    await deleteGroupPaymentWithUndo(context, widget.store, group, s);
  }

  Future<void> _removeMember(Group group, String memberId) async {
    final removed = await removeGroupMemberWithUndo(
      context,
      widget.store,
      group,
      memberId,
    );
    if (!removed && mounted) {
      AppSnackBar.show(context, 'A member with shares cannot be removed.');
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

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(group, colors),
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
                  const SizedBox(height: Spacing.block),
                  SegmentedTabs(
                    labels: const ['Expenses', 'Balances', 'Members'],
                    selectedIndex: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: Spacing.block),
                  ...switch (_tab) {
                    _expensesTab => _expenses(group, colors),
                    _balancesTab => _balances(group, transfers, colors),
                    _ => [
                      GroupMembersCard(
                        members: group.members,
                        onAdd: (name) =>
                            widget.store.addGroupMember(group.id, name),
                        onRemove: (id) => _removeMember(group, id),
                      ),
                    ],
                  },
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(Group group, AppColors colors) {
    final count = group.members.length;
    return Padding(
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
                    '$count ${count == 1 ? 'member' : 'members'}',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            AppPopupMenu(
              items: [
                PopupItem(
                  itemKey: const Key('group-menu-share'),
                  icon: AppIcons.share,
                  label: 'Share summary',
                  onTap: () => shareGroupSummary(context, widget.store, group),
                ),
                PopupItem(
                  itemKey: const Key('group-menu-rename'),
                  icon: AppIcons.edit,
                  label: 'Rename',
                  onTap: () => _rename(group),
                ),
                PopupItem(
                  itemKey: const Key('group-menu-delete'),
                  icon: AppIcons.delete,
                  label: 'Delete group',
                  color: colors.expense,
                  dividerBefore: true,
                  onTap: () => _deleteGroup(group),
                ),
              ],
              buttonBuilder: (context, open, toggle) => TopBarAction(
                key: const Key('group-menu'),
                icon: AppIcons.moreVertical,
                tooltip: 'More',
                onPressed: toggle,
                open: open,
              ),
            ),
            const SizedBox(width: Spacing.sm),
          ],
        ),
      ),
    );
  }

  Widget _heading(String text, AppColors colors) =>
      Text(text, style: AppType.title.copyWith(color: colors.textPrimary));

  /// Your overall position.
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
              !settled
                  ? _amount(net.abs())
                  : transfers.isEmpty
                  ? 'All settled up'
                  : 'You are settled up',
              style: AppType.statValue.copyWith(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: tone,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Add expense is the main action; Settle up sits beside it, quieter.
  Widget _actions(Group group, AppColors colors) {
    return Row(
      children: [
        Expanded(
          child: _button(
            key: const Key('group-detail-add'),
            icon: AppIcons.add,
            label: 'Add expense',
            fill: colors.accent,
            ink: colors.onAccent,
            onPressed: () => _addExpense(group),
          ),
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: _button(
            key: const Key('group-settle-up'),
            icon: AppIcons.loan,
            label: 'Settle up',
            fill: colors.accent.withValues(alpha: 0.12),
            ink: colors.accent,
            onPressed: () => _settleUp(group),
          ),
        ),
      ],
    );
  }

  Widget _button({
    required Key key,
    required IconData icon,
    required String label,
    required Color fill,
    required Color ink,
    required VoidCallback onPressed,
  }) {
    return PressScale(
      child: SizedBox(
        height: DesignTokens.formSaveHeight,
        child: FilledButton.icon(
          key: key,
          onPressed: onPressed,
          icon: Icon(icon, size: 20),
          // Two buttons share a row, so the label must stay on one line.
          label: Text(label, maxLines: 1, softWrap: false),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            backgroundColor: fill,
            foregroundColor: ink,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignTokens.formSaveRadius),
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyCard(String text, AppColors colors) => AppCard(
    child: Text(
      text,
      style: AppType.body.copyWith(color: colors.textSecondary),
    ),
  );

  /// Expenses and payments in one newest-first timeline, one card per month.
  List<Widget> _expenses(Group group, AppColors colors) {
    final activity = <(int, Object)>[
      for (final e in group.expenses) (e.createdAt, e),
      for (final s in group.settlements) (s.createdAt, s),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    if (activity.isEmpty) {
      return [_emptyCard('No expenses yet. Add the first one.', colors)];
    }
    final months = <String, List<Object>>{};
    for (final (at, item) in activity) {
      final month = monthStr(DateTime.fromMillisecondsSinceEpoch(at));
      months.putIfAbsent(month, () => []).add(item);
    }
    return [
      for (final (i, month) in months.entries.indexed) ...[
        if (i > 0) const SizedBox(height: Spacing.block),
        Text(
          month.key,
          style: AppType.captionStrong.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: Spacing.sm),
        AppCard.group(
          dividerIndent: GroupRow.dividerIndent,
          children: [
            for (final item in month.value)
              if (item is GroupExpense)
                _expenseRow(group, item, colors)
              else
                _paymentRow(group, item as GroupSettlement, colors),
          ],
        ),
      ],
    ];
  }

  /// "Ana paid रू 1,200 · Dec 3" with what it means for you on the right.
  Widget _expenseRow(Group group, GroupExpense e, AppColors colors) {
    final effect = expenseEffectOnYou(e);
    final date = appDayShort(DateTime.fromMillisecondsSinceEpoch(e.createdAt));
    final (label, value, tone) = effect == null || effect.abs() <= kGroupEpsilon
        ? (
            effect == null ? 'not involved' : 'no balance',
            '',
            colors.textSecondary,
          )
        : effect > 0
        ? ('you lent', _amount(effect), colors.income)
        : ('you owe', _amount(-effect), colors.expense);
    return GroupRow(
      key: Key('group-expense-${e.id}'),
      onTap: () => _push(
        GroupExpenseScreen(
          store: widget.store,
          groupId: group.id,
          expenseId: e.id,
        ),
      ),
      leading: groupExpenseTile(widget.store, e, colors),
      title: e.title.isEmpty ? 'Group expense' : e.title,
      subtitle:
          '${groupMemberLabel(group, e.paidByMemberId)} paid '
          '${_amount(e.total)} · $date',
      trailing: _owing(label, value, tone),
    );
  }

  /// A small label over an amount, right-aligned.
  Widget _owing(String label, String value, Color tone) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text(label, style: AppType.caption.copyWith(color: tone)),
      if (value.isNotEmpty)
        Text(value, style: AppType.amount.copyWith(color: tone)),
    ],
  );

  Widget _paymentRow(Group group, GroupSettlement s, AppColors colors) {
    final date = appDayShort(DateTime.fromMillisecondsSinceEpoch(s.createdAt));
    return GroupRow(
      key: Key('group-payment-${s.id}'),
      onTap: () => _paymentMenu(group, s),
      titleLines: 2,
      leading: groupIconTile(AppIcons.loan, colors.income),
      title:
          '${groupMemberLabel(group, s.fromMemberId)} paid '
          '${groupMemberLabel(group, s.toMemberId)}',
      subtitle: [s.note.isEmpty ? 'Payment' : s.note, date].join(' · '),
      trailing: Text(
        _amount(s.amount),
        style: AppType.amount.copyWith(color: colors.textPrimary),
      ),
    );
  }

  /// The group's totals, each member's position, then the fewest payments
  /// that clear it.
  List<Widget> _balances(
    Group group,
    List<GroupTransfer> transfers,
    AppColors colors,
  ) {
    final balances = groupBalances(group);
    return [
      StatStrip(
        masked: widget.store.hideBalance,
        items: [
          StatItem('Spent', group.totalExpenses, colors.textPrimary),
          StatItem(
            'You paid',
            paidByMember(group, kYouMemberId),
            colors.textPrimary,
          ),
          StatItem(
            'Your share',
            shareOfMember(group, kYouMemberId),
            colors.textPrimary,
          ),
        ],
      ),
      const SizedBox(height: Spacing.block),
      AppCard.group(
        dividerIndent: GroupRow.dividerIndent,
        children: [
          for (final m in group.members)
            _memberBalance(m, balances[m.id] ?? 0, colors),
        ],
      ),
      if (transfers.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.sectionGap),
        _heading('Suggested payments', colors),
        const SizedBox(height: AppSpacing.headingToCard),
        AppCard.group(
          dividerIndent: Spacing.lg,
          children: [
            for (var i = 0; i < transfers.length; i++)
              _debtRow(group, transfers[i], i, colors),
          ],
        ),
      ],
      const SizedBox(height: Spacing.block),
      _button(
        key: const Key('group-share'),
        icon: AppIcons.share,
        label: 'Share summary',
        fill: colors.accent.withValues(alpha: 0.12),
        ink: colors.accent,
        onPressed: () => shareGroupSummary(context, widget.store, group),
      ),
    ];
  }

  Widget _memberBalance(GroupMember member, double net, AppColors colors) {
    final (label, value, tone) = net.abs() <= kGroupEpsilon
        ? ('settled', '', colors.textSecondary)
        : net > 0
        ? ('gets back', _amount(net), colors.income)
        : ('owes', _amount(-net), colors.expense);
    return GroupRow(
      key: Key('group-member-balance-${member.id}'),
      leading: SizedBox.square(
        dimension: 40,
        child: Center(
          child: ProfileAvatar(
            name: member.name,
            size: DesignTokens.lentAvatar,
            style: 'initial',
            showRing: false,
          ),
        ),
      ),
      title: member.name,
      trailing: _owing(label, value, tone),
    );
  }

  /// "Ana owes you रू 500" with a button that opens the filled-in payment.
  Widget _debtRow(Group group, GroupTransfer t, int i, AppColors colors) {
    final youPay = t.from == kYouMemberId;
    final youGet = t.to == kYouMemberId;
    final from = groupMemberLabel(group, t.from);
    final to = groupMemberLabel(group, t.to);
    final sentence = youPay
        ? 'You owe $to'
        : youGet
        ? '$from owes you'
        : '$from owes $to';
    final tone = youPay
        ? colors.expense
        : youGet
        ? colors.income
        : colors.textSecondary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.sm,
        Spacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sentence,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(color: colors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  _amount(t.amount),
                  style: AppType.amount.copyWith(color: tone),
                ),
              ],
            ),
          ),
          TextButton(
            key: Key('settle-pay-$i'),
            onPressed: () => _settleUp(group, i),
            child: const Text('Settle'),
          ),
        ],
      ),
    );
  }
}
