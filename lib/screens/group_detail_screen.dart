import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/group_members_card.dart';
import 'split_bill_screen.dart';
import '../widgets/popup_menu.dart';

/// Group detail: simplified balances, settle up, expenses and members.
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

  Future<void> _expenseMenu(Group group, GroupExpense expense) async {
    final colors = AppColors.of(context);
    final choice = await showPopupChoice<String>(
      context: context,
      items: [
        PopupItem(
          itemKey: const Key('group-expense-edit'),
          icon: Icons.edit_outlined,
          label: 'Edit',
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        PopupItem(
          itemKey: const Key('group-expense-delete'),
          icon: Icons.delete_outline,
          label: 'Delete',
          color: colors.expense,
          onTap: () => Navigator.of(context).pop('delete'),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await _openSplit(expense);
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete expense?'),
          content: Text(expense.title),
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
      if (ok == true && mounted) {
        await widget.store.deleteGroupExpense(group.id, expense.id);
      }
    }
  }

  Future<void> _settleUp(Group group) async {
    final transfers = simplifyDebts(groupBalances(group));
    if (transfers.isEmpty) {
      AppSnackBar.show(context, 'All settled up.');
      return;
    }
    String fromId = transfers.first.from;
    String toId = transfers.first.to;
    final amount = TextEditingController(
      text: moneyNumber(transfers.first.amount),
    );

    Future<String?> pickMember(String current, List<GroupMember> members) async {
      final picked = await showPopupChoice<String>(
        context: context,
        items: [
          for (final m in members)
            PopupItem(
              icon: Icons.person_outline,
              label: m.name,
              selected: m.id == current,
              onTap: () => Navigator.of(context).pop(m.id),
            ),
        ],
      );
      return picked;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Settle up'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: () async {
                  final picked = await pickMember(fromId, group.members);
                  if (picked != null) setD(() => fromId = picked);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.md),
                  child: Text(
                    'From · ${group.memberName(fromId)}',
                    style: AppType.body,
                  ),
                ),
              ),
              InkWell(
                onTap: () async {
                  final picked = await pickMember(toId, group.members);
                  if (picked != null) setD(() => toId = picked);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Spacing.md),
                  child: Text(
                    'To · ${group.memberName(toId)}',
                    style: AppType.body,
                  ),
                ),
              ),
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Amount (${widget.store.currencySymbol})',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final value = ok == true ? double.tryParse(amount.text.replaceAll(',', '')) : null;
    if (value != null && value > 0 && fromId != toId && mounted) {
      await widget.store.addGroupSettlement(
        groupId: group.id,
        fromMemberId: fromId,
        toMemberId: toId,
        amount: value,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final group = _group;
    if (group == null) {
      return Scaffold(
        backgroundColor: colors.background,
        body: Center(
          child: Text('Group not found', style: AppType.body),
        ),
      );
    }
    final transfers = simplifyDebts(groupBalances(group));
    final expenses = [...group.expenses]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final hidden = widget.store.hideBalance;

    return Scaffold(
      backgroundColor: colors.background,
      floatingActionButton: FloatingActionButton(
        key: const Key('group-detail-add'),
        heroTag: 'group-detail-add',
        tooltip: 'Add expense',
        onPressed: () => _openSplit(),
        child: const Icon(Icons.add),
      ),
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
                      Icons.arrow_back,
                      size: DesignTokens.navIcon,
                      color: colors.textPrimary,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.title.copyWith(
                        fontSize: DesignTokens.formTitleSize,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    child: transfers.isEmpty
                        ? Text(
                            'All settled up.',
                            style: AppType.body.copyWith(
                              color: colors.textSecondary,
                            ),
                          )
                        : Column(
                            children: [
                              for (var i = 0; i < transfers.length; i++) ...[
                                if (i > 0)
                                  Divider(height: 1, color: colors.hairline),
                                _transferRow(
                                  group,
                                  transfers[i].from,
                                  transfers[i].to,
                                  transfers[i].amount,
                                  colors,
                                  hidden,
                                ),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: Spacing.md),
                  SizedBox(
                    height: DesignTokens.formSaveHeight,
                    child: FilledButton(
                      key: const Key('group-settle-up'),
                      onPressed: () => _settleUp(group),
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.accent.withValues(alpha: 0.12),
                        foregroundColor: colors.accent,
                        minimumSize: Size.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            DesignTokens.formSaveRadius,
                          ),
                        ),
                      ),
                      child: const Text('Settle up'),
                    ),
                  ),
                  const SizedBox(height: Spacing.xl),
                  Text(
                    'Expenses',
                    style: AppType.caption.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: Spacing.sm),
                  if (expenses.isEmpty)
                    AppCard(
                      child: Text(
                        'No expenses yet.',
                        style: AppType.body.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    )
                  else
                    AppCard.group(
                      dividerIndent: Spacing.lg,
                      children: [
                        for (final e in expenses)
                          _expenseRow(group, e, colors, hidden),
                      ],
                    ),
                  const SizedBox(height: Spacing.xl),
                  Text(
                    'Members',
                    style: AppType.caption.copyWith(color: colors.textSecondary),
                  ),
                  const SizedBox(height: Spacing.sm),
                  GroupMembersCard(
                    members: group.members,
                    onAdd: (name) => widget.store.addGroupMember(group.id, name),
                    onRemove: (id) async {
                      final removed = await widget.store.removeGroupMember(
                        group.id,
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
                  const SizedBox(height: Spacing.xl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _transferRow(
    Group group,
    String fromId,
    String toId,
    double amount,
    AppColors colors,
    bool hidden,
  ) {
    final tone = toId == kYouMemberId
        ? colors.income
        : fromId == kYouMemberId
        ? colors.expense
        : colors.textPrimary;
    return Padding(
      padding: const EdgeInsets.all(Spacing.lg),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${group.memberName(fromId)} → ${group.memberName(toId)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.body.copyWith(color: colors.textPrimary),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              hidden ? hiddenMoney(widget.store.currencySymbol) : money(amount),
              style: AppType.amount.copyWith(color: tone),
            ),
          ),
        ],
      ),
    );
  }

  Widget _expenseRow(
    Group group,
    GroupExpense expense,
    AppColors colors,
    bool hidden,
  ) {
    return InkWell(
      key: Key('group-expense-${expense.id}'),
      onTap: () => _expenseMenu(group, expense),
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.title.isEmpty ? 'Group expense' : expense.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Paid by ${group.memberName(expense.paidByMemberId)} · '
                    '${appDayShort(DateTime.fromMillisecondsSinceEpoch(expense.createdAt))}',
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
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                hidden
                    ? hiddenMoney(widget.store.currencySymbol)
                    : money(expense.total),
                style: AppType.amount.copyWith(color: colors.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
