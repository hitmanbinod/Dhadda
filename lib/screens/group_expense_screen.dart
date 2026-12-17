import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/group_widgets.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/section_header.dart';
import '../widgets/top_bar_action.dart';
import 'split_bill_screen.dart';
import '../widgets/money_label.dart';

/// One group expense: what it was, who paid and what each person's share is,
/// with Edit and Delete.
class GroupExpenseScreen extends StatefulWidget {
  final ExpenseStore store;
  final String groupId;
  final String expenseId;

  const GroupExpenseScreen({
    super.key,
    required this.store,
    required this.groupId,
    required this.expenseId,
  });

  @override
  State<GroupExpenseScreen> createState() => _GroupExpenseScreenState();
}

class _GroupExpenseScreenState extends State<GroupExpenseScreen> {
  ExpenseStore get store => widget.store;
  String get groupId => widget.groupId;
  String get expenseId => widget.expenseId;

  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static const _methodLabels = {
    kSplitEqual: 'Split equally',
    kSplitExact: 'Split by amounts',
    kSplitPercent: 'Split by percent',
    kSplitShares: 'Split by shares',
  };

  Group? get _group {
    for (final g in store.groups) {
      if (g.id == groupId) return g;
    }
    return null;
  }

  Future<void> _delete(
    BuildContext context,
    Group group,
    GroupExpense expense,
  ) async {
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete expense',
      body: expense.title.isEmpty ? 'Expense' : expense.title,
    );
    if (!ok || !context.mounted) return;
    // The page closes first so it never shows a missing expense.
    final navigator = Navigator.of(context);
    final done = deleteGroupExpenseWithUndo(context, store, group, expense);
    navigator.pop();
    await done;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final colors = AppColors.of(context);
    final group = _group;
    final expense = group?.expenses.where((e) => e.id == expenseId).firstOrNull;
    if (group == null || expense == null) {
      return Scaffold(
        backgroundColor: colors.background,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageTopBar(title: 'Expense details'),
            Expanded(
              child: EmptyStateFill(
                icon: AppIcons.receipt,
                title: 'Expense not found',
                message: 'It may have been deleted.',
                bottomInset: Spacing.xl,
              ),
            ),
          ],
        ),
      );
    }
    final category = groupExpenseCategory(store, expense);
    final date = dayStr(DateTime.fromMillisecondsSinceEpoch(expense.createdAt));
    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTopBar(
            title: 'Expense details',
            scrollController: _scroll,
            actions: [
              TopBarAction(
                key: const Key('group-expense-edit'),
                icon: AppIcons.edit,
                tooltip: 'Edit',
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => SplitBillScreen(
                      store: store,
                      groupId: groupId,
                      editing: expense,
                    ),
                  ),
                ),
              ),
              TopBarAction(
                key: const Key('group-expense-delete'),
                icon: AppIcons.delete,
                tooltip: 'Delete',
                onPressed: () => _delete(context, group, expense),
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
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: Column(
                      children: [
                        groupExpenseTile(store, expense, colors),
                        const SizedBox(height: Spacing.md),
                        Text(
                          expense.title.isEmpty
                              ? 'Group expense'
                              : expense.title,
                          textAlign: TextAlign.center,
                          style: AppType.title.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: Spacing.xs),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: MoneyLabel(
                            store.showMoney(expense.total),
                            style: AppType.statValue.copyWith(
                              fontSize: 28,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: Spacing.xs),
                        Text(
                          [?category?.name, date].join(' · '),
                          textAlign: TextAlign.center,
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        Text(
                          'Paid by ${groupMemberLabel(group, expense.paidByMemberId)}',
                          textAlign: TextAlign.center,
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Spacing.section),
                  SectionHeader(_methodLabels[expense.splitMethod] ?? 'Split'),
                  const SizedBox(height: Spacing.md),
                  AppCard.group(
                    dividerIndent: GroupRow.dividerIndent,
                    children: [
                      for (final s in expense.shares)
                        _shareRow(group, s, store.showMoney(s.amount)),
                    ],
                  ),
                  const SizedBox(height: Spacing.section),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _shareRow(Group group, GroupShare share, String value) {
    final name = groupMemberLabel(group, share.memberId);
    return GroupRow(
      key: Key('expense-share-${share.memberId}'),
      leading: ProfileAvatar(
        name: name,
        size: DesignTokens.lentAvatar,
        style: 'initial',
        showRing: false,
      ),
      title: share.weight > 0
          ? '$name · ${share.weight} '
                '${share.weight == 1 ? 'share' : 'shares'}'
          : name,
      trailing: GroupRowAmount(
        amount: value,
        tone: AppColors.of(context).textPrimary,
      ),
    );
  }
}
