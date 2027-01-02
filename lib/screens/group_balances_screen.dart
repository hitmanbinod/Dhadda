import 'package:flutter/material.dart';

import '../report/share_report_sheet.dart';
import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../widgets/app_card.dart';
import '../widgets/empty_state.dart';
import '../widgets/group_settle_sheet.dart';
import '../widgets/group_widgets.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/section_header.dart';
import '../widgets/stat_strip.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/top_bar_action.dart';

/// Everyone's position in a group: the totals, the fewest payments that clear
/// it, each with Settle, then what each person paid and is owed.
class GroupBalancesScreen extends StatefulWidget {
  const GroupBalancesScreen({
    super.key,
    required this.store,
    required this.groupId,
  });

  final ExpenseStore store;
  final String groupId;

  @override
  State<GroupBalancesScreen> createState() => _GroupBalancesScreenState();
}

class _GroupBalancesScreenState extends State<GroupBalancesScreen> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final group = widget.store.groups
          .where((g) => g.id == widget.groupId)
          .firstOrNull;
      return group == null ? const GroupNotFound() : _page(context, group);
    },
  );

  Widget _page(BuildContext context, Group group) {
    final colors = AppColors.of(context);
    final store = widget.store;
    final balances = groupBalances(group);
    final transfers = simplifyDebts(balances);
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTopBar(
            title: 'Balances',
            subtitle: group.name,
            scrollController: _scroll,
            actions: [
              TopBarAction(
                key: const Key('group-balances-share'),
                icon: AppIcons.share,
                tooltip: 'Share',
                onPressed: () => shareGroup(context, store, group),
              ),
            ],
          ),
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
                children: [
                  StatStrip(
                    masked: store.hideBalance,
                    items: [
                      StatItem('Spent', group.totalExpenses, colors.barSpent),
                      StatItem(
                        'You paid',
                        paidByMember(group, kYouMemberId),
                        colors.barInk,
                      ),
                      StatItem(
                        'Your share',
                        shareOfMember(group, kYouMemberId),
                        colors.barInk,
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.section),
                  const SectionHeader('To settle up'),
                  const SizedBox(height: Spacing.md),
                  if (transfers.isEmpty)
                    const AppCard(
                      child: EmptyState.done(
                        message: 'All settled up',
                        padding: EdgeInsets.zero,
                      ),
                    )
                  else
                    AppCard.rows(
                      children: [
                        for (final (i, t) in transfers.indexed)
                          _payment(group, t, i),
                      ],
                    ),
                  const SizedBox(height: Spacing.section),
                  const SectionHeader('Everyone'),
                  const SizedBox(height: Spacing.md),
                  AppCard.rows(
                    children: [
                      for (final m in group.members)
                        _person(group, m, balances[m.id] ?? 0, colors),
                    ],
                  ),
                  if (group.members.length > 1) ...[
                    const SizedBox(height: Spacing.block),
                    Center(
                      child: TextButton(
                        key: const Key('group-other-payment'),
                        onPressed: () =>
                            showGroupSettleSheet(context, store, group),
                        child: const Text('Record another payment'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _payment(Group group, GroupTransfer t, int i) => GroupRow(
    mergeSemantics: false,
    titleLines: 2,
    leading: ProfileAvatar(
      name: groupMemberLabel(group, t.from),
      size: DesignTokens.lentAvatar,
      style: 'initial',
      showRing: false,
    ),
    title: groupPaysText(group, t),
    subtitle: widget.store.showMoney(t.amount),
    trailing: TonalPillButton(
      key: Key('settle-pay-$i'),
      label: 'Settle',
      compact: true,
      onPressed: () =>
          showGroupSettleSheet(context, widget.store, group, transfer: t),
    ),
  );

  Widget _person(Group group, GroupMember m, double net, AppColors colors) {
    final settled = net.abs() <= kGroupEpsilon;
    return GroupRow(
      key: Key('group-member-balance-${m.id}'),
      leading: ProfileAvatar(
        name: m.name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: m.name,
      subtitle: 'Paid ${widget.store.showMoney(paidByMember(group, m.id))}',
      trailing: GroupRowAmount(
        amount: settled ? 'Settled' : widget.store.showMoney(net.abs()),
        tone: settled ? colors.textSecondary : colors.textPrimary,
        quiet: settled,
        caption: settled
            ? null
            : net > 0
            ? 'To receive'
            : 'To pay back',
      ),
    );
  }
}
