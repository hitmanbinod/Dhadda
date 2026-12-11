import 'package:flutter/material.dart';

import '../format.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/delete.dart';
import '../widgets/form/form.dart';
import '../widgets/group_widgets.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/top_bar_action.dart';
import 'split_bill_screen.dart';

/// One group expense: what it was, who paid and what each person's share is,
/// with Edit and Delete.
class GroupExpenseScreen extends StatelessWidget {
  final ExpenseStore store;
  final String groupId;
  final String expenseId;

  const GroupExpenseScreen({
    super.key,
    required this.store,
    required this.groupId,
    required this.expenseId,
  });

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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text(expense.title.isEmpty ? 'Expense' : expense.title),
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
    if (ok != true || !context.mounted) return;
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
        body: const SizedBox.shrink(),
      );
    }
    String amount(double v) =>
        store.hideBalance ? hiddenMoney(store.currencySymbol) : money(v);
    final category = groupExpenseCategory(store, expense);
    final date = dayStr(DateTime.fromMillisecondsSinceEpoch(expense.createdAt));
    return Scaffold(
      backgroundColor: colors.background,
      body: FormScaffold(
        title: 'Expense',
        saveLabel: '',
        saveBarVisible: false,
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
          const SizedBox(width: Spacing.sm),
        ],
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: Spacing.sm),
            AppCard(
              child: Column(
                children: [
                  groupExpenseTile(store, expense, colors),
                  const SizedBox(height: Spacing.md),
                  Text(
                    expense.title.isEmpty ? 'Group expense' : expense.title,
                    textAlign: TextAlign.center,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: Spacing.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      amount(expense.total),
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
            const SizedBox(height: AppSpacing.sectionGap),
            Text(
              _methodLabels[expense.splitMethod] ?? 'Split',
              style: AppType.title.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(height: AppSpacing.headingToCard),
            AppCard.group(
              dividerIndent: Spacing.lg,
              children: [
                for (final s in expense.shares)
                  _shareRow(group, s, amount(s.amount), colors),
              ],
            ),
            const SizedBox(height: AppSpacing.sectionGap),
          ],
        ),
      ),
    );
  }

  Widget _shareRow(
    Group group,
    GroupShare share,
    String value,
    AppColors colors,
  ) {
    final name = groupMemberLabel(group, share.memberId);
    return Padding(
      key: Key('expense-share-${share.memberId}'),
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.md,
      ),
      child: Row(
        children: [
          ProfileAvatar(
            name: name,
            size: DesignTokens.lentAvatar,
            style: 'initial',
            showRing: false,
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              share.weight > 0
                  ? '$name · ${share.weight} '
                        '${share.weight == 1 ? 'share' : 'shares'}'
                  : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(color: colors.textPrimary),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Text(
            value,
            style: AppType.amount.copyWith(color: colors.textPrimary),
          ),
        ],
      ),
    );
  }
}
