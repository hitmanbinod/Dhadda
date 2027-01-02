import 'package:flutter/material.dart';

import '../report/share_report_sheet.dart';
import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';
import '../widgets/form/form.dart';
import '../widgets/group_people.dart';
import '../widgets/group_settle_sheet.dart';
import '../widgets/group_widgets.dart';
import '../widgets/popup_menu.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/section_header.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/top_bar_action.dart';
import 'group_balances_screen.dart';
import 'group_expense_screen.dart';
import 'new_group_screen.dart';
import 'split_bill_screen.dart';
import '../widgets/money_label.dart';

/// Group page: where you stand and with whom, each with Settle, then what was
/// spent. Everyone's position is one tap away in "All balances"; who is in the
/// group is changed in People, from the top bar.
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
  /// A big group must not push the expenses off the screen; the rest are in
  /// "All balances".
  static const _maxPeople = 3;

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

  Future<void> _editGroup(Group group) =>
      _push(NewGroupScreen(store: widget.store, editing: group));

  Future<void> _people(Group group) =>
      showGroupPeopleSheet(context, widget.store, group.id);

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
      body: '${groupPaidText(group, s)} ${widget.store.showMoney(s.amount)}',
    );
    if (!ok || !mounted) return;
    await deleteGroupPaymentWithUndo(context, widget.store, group, s);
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
    if (group == null) return const GroupNotFound();
    final alone = group.members.length < 2 && groupIsNew(group);

    return SnackBarInset(
      bottom: PinnedSaveBar.snackInset(context),
      child: Scaffold(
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
                  Spacing.section,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: groupIsNew(group)
                      ? [_empty(group, alone)]
                      : [
                          _balanceCard(group, colors),
                          const SizedBox(height: Spacing.section),
                          const SectionHeader('Expenses'),
                          const SizedBox(height: Spacing.md),
                          ..._expenses(group, colors),
                        ],
                ),
              ),
            ),
            PinnedSaveBar(
              key: const Key('group-detail-add'),
              label: 'Add expense',
              onPressed: alone ? null : () => _addExpense(group),
            ),
          ],
        ),
      ),
    );
  }

  /// Nothing recorded yet. With nobody to split with, people come first.
  Widget _empty(Group group, bool alone) => AppCard(
    child: alone
        ? EmptyState(
            icon: AppIcons.group,
            title: 'Only you so far',
            message: 'Add the people you share costs with.',
            actionLabel: 'Add people',
            actionIcon: AppIcons.personAdd,
            onAction: () => _people(group),
            padding: EdgeInsets.zero,
          )
        : const EmptyState(
            icon: AppIcons.receipt,
            title: 'No expenses yet',
            message: 'Add the first one.',
            padding: EdgeInsets.zero,
          ),
  );

  Widget _header(Group group, AppColors colors) {
    return PageTopBar(
      title: group.name,
      subtitle: groupMemberSummary(group, names: 4),
      scrollController: _scroll,
      actions: [
        TopBarAction(
          key: const Key('group-people'),
          icon: AppIcons.personAdd,
          tooltip: 'People',
          onPressed: () => _people(group),
        ),
        AppPopupMenu(
          items: [
            PopupItem(
              itemKey: const Key('group-menu-share'),
              icon: AppIcons.share,
              label: 'Share',
              onTap: () => shareGroup(context, widget.store, group),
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

  /// Your overall position, who it is with, and the way to everyone's.
  Widget _balanceCard(Group group, AppColors colors) {
    final store = widget.store;
    final net = groupNetForYou(group);
    final settled = net.abs() <= kGroupEpsilon;
    final transfers = simplifyDebts(groupBalances(group));
    final yours = [
      for (final t in transfers)
        if (t.from == kYouMemberId || t.to == kYouMemberId) t,
    ];
    final more = yours.length - _maxPeople;
    return AppCard(
      key: const Key('group-balance'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              Spacing.cardInset,
              Spacing.lg,
              Spacing.cardInset,
              yours.isEmpty ? Spacing.lg : Spacing.sm,
            ),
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
                        ? store.showMoney(net.abs())
                        : transfers.isEmpty
                        ? 'All settled up'
                        : 'You are settled up',
                    style: AppType.statValue.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: settled
                          ? colors.textPrimary
                          : net > 0
                          ? colors.income
                          : colors.expense,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final (i, t) in yours.take(_maxPeople).indexed)
            _personRow(group, t, i),
          Divider(height: 1, thickness: 1, color: colors.hairline),
          InkWell(
            key: const Key('group-all-balances'),
            onTap: () => _push(
              GroupBalancesScreen(store: store, groupId: group.id),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Sizes.minTap),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.cardInset,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'All balances',
                        style: AppType.body.copyWith(color: colors.textPrimary),
                      ),
                    ),
                    if (more > 0) ...[
                      Text(
                        '$more more',
                        style: AppType.label.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(width: Spacing.xs),
                    ],
                    Icon(
                      AppIcons.chevronRight,
                      size: 20,
                      color: colors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One person you settle with: "Owes you रू 500" and its Settle button.
  Widget _personRow(Group group, GroupTransfer t, int i) {
    final youPay = t.from == kYouMemberId;
    final name = groupMemberLabel(group, youPay ? t.to : t.from);
    return GroupRow(
      key: Key('group-owes-${youPay ? t.to : t.from}'),
      mergeSemantics: false,
      leading: ProfileAvatar(
        name: name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: name,
      subtitle:
          '${youPay ? 'You owe' : 'Owes you'} '
          '${widget.store.showMoney(t.amount)}',
      trailing: TonalPillButton(
        key: Key('settle-pay-$i'),
        label: 'Settle',
        compact: true,
        onPressed: () =>
            showGroupSettleSheet(context, widget.store, group, transfer: t),
      ),
    );
  }

  /// Expenses and payments in one newest-first timeline, one card per month.
  List<Widget> _expenses(Group group, AppColors colors) {
    final activity = <(int, Object)>[
      for (final e in group.expenses) (e.createdAt, e),
      for (final s in group.settlements) (s.createdAt, s),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final months = <String, List<Object>>{};
    for (final (at, item) in activity) {
      final month = monthStr(DateTime.fromMillisecondsSinceEpoch(at));
      months.putIfAbsent(month, () => []).add(item);
    }
    return [
      for (final (i, month) in months.entries.indexed) ...[
        DayLabel(month.key, first: i == 0),
        AppCard.rows(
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

  /// "Ana paid · Dec 3", with the bill and your part of it on the right.
  Widget _expenseRow(Group group, GroupExpense e, AppColors colors) {
    final date = appDayShort(DateTime.fromMillisecondsSinceEpoch(e.createdAt));
    final yours = [
      for (final s in e.shares)
        if (s.memberId == kYouMemberId) s.amount,
    ];
    return GroupRow(
      key: Key('group-expense-${e.id}'),
      onTap: () => _push(
        GroupExpenseScreen(
          store: widget.store,
          groupId: group.id,
          expenseId: e.id,
        ),
      ),
      titleLines: 2,
      leading: groupExpenseTile(widget.store, e, colors),
      title: e.title.isEmpty ? 'Group expense' : e.title,
      subtitle: '${groupMemberLabel(group, e.paidByMemberId)} paid · $date',
      trailing: GroupRowAmount(
        amount: widget.store.showMoney(e.total),
        tone: colors.textPrimary,
        caption: yours.isEmpty
            ? 'Not your share'
            : 'Your share ${widget.store.showMoney(sumMoney(yours))}',
      ),
    );
  }

  Widget _paymentRow(Group group, GroupSettlement s, AppColors colors) {
    final date = appDayShort(DateTime.fromMillisecondsSinceEpoch(s.createdAt));
    return GroupRow(
      key: Key('group-payment-${s.id}'),
      onTap: () => _paymentMenu(group, s),
      titleLines: 2,
      leading: groupIconTile(AppIcons.loan, colors.accent),
      title: groupPaidText(group, s),
      subtitle: [s.note.isEmpty ? 'Payment' : s.note, date].join(' · '),
      trailing: GroupRowAmount(
        amount: widget.store.showMoney(s.amount),
        tone: colors.textPrimary,
      ),
    );
  }
}
