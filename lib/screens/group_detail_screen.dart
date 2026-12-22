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
import '../widgets/empty_state.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';
import '../widgets/group_members_card.dart';
import '../widgets/group_widgets.dart';
import '../widgets/popup_menu.dart';
import '../widgets/press_scale.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/section_header.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/stat_strip.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/top_bar_action.dart';
import 'group_expense_screen.dart';
import 'group_settle_screen.dart';
import 'new_group_screen.dart';
import 'split_bill_screen.dart';
import '../widgets/money_label.dart';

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
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Group? get _group {
    for (final g in widget.store.groups) {
      if (g.id == widget.groupId) return g;
    }
    return null;
  }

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

  Future<void> _editGroup(Group group) =>
      _push(NewGroupScreen(store: widget.store, editing: group));

  Future<void> _deleteGroup(Group group) async {
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete group',
      body: '${group.name}, with its expenses and payments.',
    );
    if (!ok || !mounted) return;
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
      title: 'Payment',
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
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete payment',
      body:
          '${groupMemberLabel(group, s.fromMemberId)} paid '
          '${groupMemberLabel(group, s.toMemberId)} ${widget.store.showMoney(s.amount)}',
    );
    if (!ok || !mounted) return;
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
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTopBar(title: 'Group'),
            Expanded(
              child: EmptyStateFill(
                icon: AppIcons.group,
                title: 'Group not found',
                message: 'It may have been deleted.',
                bottomInset: Spacing.xl,
              ),
            ),
          ],
        ),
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
              controller: _scroll,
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
    return PageTopBar(
      title: group.name,
      subtitle: '$count ${count == 1 ? 'member' : 'members'}',
      scrollController: _scroll,
      actions: [
        AppPopupMenu(
          items: [
            PopupItem(
              itemKey: const Key('group-menu-share'),
              icon: AppIcons.share,
              label: 'Share summary',
              onTap: () => shareGroupSummary(context, widget.store, group),
            ),
            PopupItem(
              itemKey: const Key('group-menu-edit'),
              icon: AppIcons.edit,
              label: 'Edit group',
              onTap: () => _editGroup(group),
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
      ],
    );
  }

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
                ? 'To receive'
                : 'To pay back',
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: Spacing.xs),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyLabel(
              !settled
                  ? widget.store.showMoney(net.abs())
                  : groupIsNew(group)
                  ? 'No expenses yet'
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

  /// Expenses and payments in one newest-first timeline, one card per month.
  List<Widget> _expenses(Group group, AppColors colors) {
    final activity = <(int, Object)>[
      for (final e in group.expenses) (e.createdAt, e),
      for (final s in group.settlements) (s.createdAt, s),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    if (activity.isEmpty) {
      return [
        AppCard(
          child: EmptyState(
            icon: AppIcons.receipt,
            title: 'No expenses yet',
            message: 'Add the first one.',
            actionLabel: 'Add expense',
            onAction: () => _addExpense(group),
            padding: EdgeInsets.zero,
          ),
        ),
      ];
    }
    final months = <String, List<Object>>{};
    for (final (at, item) in activity) {
      final month = monthStr(DateTime.fromMillisecondsSinceEpoch(at));
      months.putIfAbsent(month, () => []).add(item);
    }
    return [
      for (final (i, month) in months.entries.indexed) ...[
        DayLabel(month.key, first: i == 0),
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
            effect == null ? 'Not involved' : 'No balance',
            '',
            colors.textSecondary,
          )
        : effect > 0
        ? ('To receive', widget.store.showMoney(effect), colors.income)
        : ('To pay back', widget.store.showMoney(-effect), colors.expense);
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
          '${widget.store.showMoney(e.total)} · $date',
      trailing: _owing(label, value, tone),
    );
  }

  /// A small label over an amount, right-aligned.
  Widget _owing(String label, String value, Color tone) => GroupRowAmount(
    amount: value,
    tone: tone,
    caption: label,
    captionFirst: true,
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
      trailing: GroupRowAmount(
        amount: widget.store.showMoney(s.amount),
        tone: colors.textPrimary,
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
        const SizedBox(height: Spacing.section),
        const SectionHeader('Suggested payments'),
        const SizedBox(height: Spacing.md),
        AppCard.group(
          dividerIndent: GroupRow.dividerIndent,
          children: [
            for (var i = 0; i < transfers.length; i++)
              _debtRow(group, transfers[i], i, colors),
          ],
        ),
      ],
    ];
  }

  Widget _memberBalance(GroupMember member, double net, AppColors colors) {
    final (label, value, tone) = net.abs() <= kGroupEpsilon
        ? ('Settled', '', colors.textSecondary)
        : net > 0
        ? ('To receive', widget.store.showMoney(net), colors.income)
        : ('To pay back', widget.store.showMoney(-net), colors.expense);
    return GroupRow(
      key: Key('group-member-balance-${member.id}'),
      leading: ProfileAvatar(
        name: member.name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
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
    return GroupRow(
      mergeSemantics: false,
      titleLines: 2,
      leading: ProfileAvatar(
        name: youPay ? to : from,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: sentence,
      // The amount keeps its meaning colour: money you pay is an expense,
      // money you get is income.
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GroupRowAmount(
            key: Key('settle-amount-$i'),
            amount: widget.store.showMoney(t.amount),
            tone: youPay
                ? colors.expense
                : youGet
                ? colors.income
                : colors.textPrimary,
          ),
          const SizedBox(width: Spacing.md),
          TonalPillButton(
            key: Key('settle-pay-$i'),
            label: 'Settle',
            onPressed: () => _settleUp(group, i),
          ),
        ],
      ),
    );
  }
}
