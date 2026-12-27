import 'dart:async';

import 'package:flutter/material.dart';

import '../category_rules.dart';
import '../format.dart';
import '../receipts.dart';
import '../store.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import 'app_snack_bar.dart';

/// Every delete in the app ends here: the Undo snackbar, plus the platform
/// REJECT haptic so a removal feels different from a save.
VoidCallback _deletedSnack(
  ScaffoldMessengerState messenger,
  String message, {
  required FutureOr<void> Function() onUndo,
  VoidCallback? onExpire,
}) {
  Haptics.reject();
  return AppSnackBar.undo(
    messenger,
    message,
    onUndo: onUndo,
    onExpire: onExpire,
  );
}

/// The one delete confirmation: [title] ("Delete group", no question mark),
/// what goes away in [body], a "Cancel" and an `expense` "Delete" button.
/// True only when the owner confirmed.
Future<bool> showDeleteConfirm(
  BuildContext context, {
  required String title,
  required String body,
  Key? confirmKey,
  String confirmLabel = 'Delete',
}) async {
  final colors = AppColors.of(context);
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
          key: confirmKey,
          style: FilledButton.styleFrom(
            backgroundColor: colors.expense,
            foregroundColor: colors.onAccent,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Long-press delete with a confirm step showing what goes away.
Future<void> confirmDeleteTxn(
    BuildContext context, ExpenseStore store, Txn txn) async {
  final cat = store.categoryOf(txn.categoryId);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete this entry?'),
      content: Text(
          '${txn.note.isEmpty ? cat.name : txn.note}\n${money(txn.amount)} - ${dayStr(txn.dateTime)}'),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep')),
        FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete')),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    await deleteWithUndo(context, store, txn);
  }
}

/// Deletes an entry and offers Undo in the snackbar. An entry that was split
/// first asks whether its lent-out loans are kept or deleted with it; Undo
/// restores both. [beforeDelete] runs once the choice is made, just before
/// the delete (Entry details closes itself there). Returns false when the
/// owner cancelled.
Future<bool> deleteWithUndo(
  BuildContext context,
  ExpenseStore store,
  Txn txn, {
  VoidCallback? beforeDelete,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final loans = store.splitsOf(txn.id);
  if (loans.isEmpty) {
    beforeDelete?.call();
    await store.deleteTransaction(txn.id);
    showDeletedSnack(store, txn, messenger);
    return true;
  }
  final deleteLoans = await _askSplitLoans(context, loans);
  if (deleteLoans == null) return false;
  beforeDelete?.call();
  final done = await store.deleteTransactionWithSplits(
    txn.id,
    deleteLoans: deleteLoans,
  );
  if (done != null) {
    showDeletedSnack(
      store,
      txn,
      messenger,
      onUndo: () => store.restoreSplitDeletion(done),
    );
  }
  return true;
}

/// Deletes several entries at once after asking, then offers Undo. Entries
/// that were split ask once, for all of them, whether their loans stay.
/// True when deleted, false when cancelled, null when it could not be saved.
Future<bool?> confirmDeleteEntriesWithUndo(
  BuildContext context,
  ExpenseStore store,
  List<String> ids,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final wanted = ids.toSet();
  final gone = [
    for (final t in store.transactions)
      if (wanted.contains(t.id)) t,
  ];
  if (gone.isEmpty) return false;
  final many = gone.length == 1 ? '1 entry' : '${gone.length} entries';
  final loans = [for (final t in gone) ...store.splitsOf(t.id)];
  final bool deleteLoans;
  if (loans.isEmpty) {
    var spent = 0.0, income = 0.0;
    for (final t in gone) {
      t.isExpense ? spent += t.amount : income += t.amount;
    }
    final amounts = [
      if (spent > 0) '${money(spent)} spent',
      if (income > 0) '${money(income)} income',
    ].join(', ');
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete $many',
      body: [
        if (!store.hideBalance && amounts.isNotEmpty) '$amounts.',
        'You can undo this right after.',
      ].join(' '),
    );
    if (!ok) return false;
    deleteLoans = false;
  } else {
    final answer = await _askSplitLoans(
      context,
      loans,
      title: 'Delete $many',
      lead: gone.length == 1 ? 'It was split' : 'Some were split',
    );
    if (answer == null) return false;
    deleteLoans = answer;
  }
  final done = await store.deleteEntries([
    for (final t in gone) t.id,
  ], deleteLoans: deleteLoans);
  if (done == null) return null;
  if (done.isEmpty) return true;
  final count = done.entries.length;
  _deletedSnack(
    messenger,
    count == 1 ? '1 entry deleted' : '$count entries deleted',
    onUndo: () async {
      if (!await store.restoreEntries(done)) {
        AppSnackBar.showOn(messenger, 'Could not undo.');
      }
    },
    onExpire: () async {
      final live = {for (final t in store.transactions) t.id};
      for (final t in done.entries) {
        if (!live.contains(t.id)) await _cleanDeletedReceipts(t.id);
      }
    },
  );
  return true;
}

/// Keep or delete the loans a split created. Null = cancel.
Future<bool?> _askSplitLoans(
  BuildContext context,
  List<Loan> loans, {
  String title = 'Delete transaction?',
  String lead = 'It was split',
}) {
  final colors = AppColors.of(context);
  final names = {for (final l in loans) l.person}.join(', ');
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(
        '$lead with $names. Keep their loans in Ledger, or delete them too?',
      ),
      actions: [
        TextButton(
          key: const Key('split-delete-cancel'),
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('split-delete-keep'),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Keep loans'),
        ),
        FilledButton(
          key: const Key('split-delete-loans'),
          style: FilledButton.styleFrom(
            backgroundColor: colors.expense,
            foregroundColor: colors.onAccent,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Delete loans'),
        ),
      ],
    ),
  );
}

/// Offers Undo for a deleted entry. Once the prompt is gone the deletion is
/// final and the entry's receipts are removed (the cleanup is idempotent and
/// a restored live entry's files are never touched).
void showDeletedSnack(
  ExpenseStore store,
  Txn txn,
  ScaffoldMessengerState messenger, {
  FutureOr<void> Function()? onUndo,
}) {
  final cat = store.categoryOf(txn.categoryId);
  _deletedSnack(
    messenger,
    '${txn.note.isEmpty ? cat.name : txn.note} deleted',
    onUndo: onUndo ?? () => store.restoreTransaction(txn),
    onExpire: () => _cleanDeletedReceipts(txn.id),
  );
}

/// Removes an entry's receipts once it is gone for good.
Future<void> cleanEntryReceipts(String id) => _cleanDeletedReceipts(id);

Future<void> _cleanDeletedReceipts(String id) async {
  try {
    await (await ReceiptStore.create()).removeEntry(id);
  } catch (_) {}
}

// Every other delete follows the same shape: remember what is about to go,
// delete it, offer Undo. The messenger is read first, since the widget that
// asked for the delete is often gone by the time it finishes.

String _named(String name, String kind) =>
    name.trim().isEmpty ? '$kind deleted' : '${name.trim()} deleted';

Future<void> deleteCategoryWithUndo(
  BuildContext context,
  ExpenseStore store,
  Category category, {
  VoidCallback? onRestored,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.categories.indexWhere((c) => c.id == category.id);
  final entries = {
    for (final t in store.transactions)
      if (t.categoryId == category.id) t.id,
  };
  final bills = {
    for (final b in store.bills)
      if (b.categoryId == category.id) b.id,
  };
  final emoji = store.categoryEmoji[category.id];
  if (!await store.deleteCategory(category.id)) return;
  _deletedSnack(
    messenger,
    _named(category.name, 'Category'),
    onUndo: () async {
      await store.restoreCategory(
        category,
        index: index,
        entryIds: entries,
        billIds: bills,
        emoji: emoji,
      );
      onRestored?.call();
    },
  );
}

/// One account's budget for a category; the category itself stays.
Future<void> removeBudgetWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  Category category, {
  required String ledgerId,
}) async {
  final old = store.budgetFor(category.id, ledgerId: ledgerId);
  if (old <= 0) return;
  await store.setBudget(category.id, 0, ledgerId: ledgerId);
  _deletedSnack(
    messenger,
    '${category.name.trim()} budget removed',
    onUndo: () => store.setBudget(category.id, old, ledgerId: ledgerId),
  );
}

Future<void> removeMonthlyLimitWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store, {
  required String ledgerId,
}) async {
  final old = store.monthlyLimitOf(ledgerId);
  if (old <= 0) return;
  await store.setMonthlyLimit(0, ledgerId: ledgerId);
  _deletedSnack(
    messenger,
    'Monthly limit removed',
    onUndo: () => store.setMonthlyLimit(old, ledgerId: ledgerId),
  );
}

void deleteGroupKindWithUndo(
  BuildContext context,
  ExpenseStore store,
  GroupKind kind,
) {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.groupKinds.indexWhere((k) => k.id == kind.id);
  if (!store.deleteGroupKind(kind.id)) return;
  _deletedSnack(
    messenger,
    _named(kind.name, 'Type'),
    onUndo: () => store.restoreGroupKind(kind, index: index),
  );
}

Future<void> deleteEventWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  String id,
) async {
  final index = store.projects.indexWhere((p) => p.id == id);
  if (index < 0) return;
  final project = store.projects[index];
  final entries = {
    for (final t in store.transactions)
      if (t.projectId == id) t.id,
  };
  await store.deleteProject(id);
  _deletedSnack(
    messenger,
    _named(project.name, 'Event'),
    onUndo: () =>
        store.restoreProject(project, index: index, entryIds: entries),
  );
}

/// An "account" in the app: whose book an entry belongs to.
Future<void> deleteLedgerWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  String id,
) async {
  final ledger = store.ledgerOf(id);
  final index = store.ledgers().indexWhere((l) => l.id == id);
  // Undo removes only the budget keys the delete added to Personal.
  final mergedBudgetKeys = store.budgetKeysMergedByDelete(id);
  final entries = {
    for (final t in store.transactions)
      if (t.ledgerId == id) t.id,
  };
  final loans = {
    for (final l in store.loans)
      if (l.ledgerId == id) l.id,
  };
  final bills = {
    for (final b in store.bills)
      if (b.ledgerId == id) b.id,
  };
  final goals = {
    for (final g in store.goals)
      if (g.ledgerId == id) g.id,
  };
  final wasCurrent = store.currentLedgerId == id;
  if (!await store.deleteLedger(id)) return;
  _deletedSnack(
    messenger,
    _named(ledger.name, 'Account'),
    onUndo: () => store.restoreLedger(
      ledger,
      index: index,
      mergedBudgetKeys: mergedBudgetKeys,
      entryIds: entries,
      loanIds: loans,
      billIds: bills,
      goalIds: goals,
      wasCurrent: wasCurrent,
    ),
  );
}

/// A payment method. Returns false when it can no longer be deleted.
Future<bool> deletePaymentWithUndo(
  BuildContext context,
  ExpenseStore store,
  Account account,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.accounts.indexWhere((a) => a.id == account.id);
  if (!await store.deleteAccount(account.id)) return false;
  _deletedSnack(
    messenger,
    _named(account.name, 'Payment method'),
    onUndo: () => store.restoreAccount(account, index: index),
  );
  return true;
}

Future<void> deleteLoanWithUndo(
  BuildContext context,
  ExpenseStore store,
  Loan loan,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.loans.indexWhere((l) => l.id == loan.id);
  await store.deleteLoan(loan.id);
  _deletedSnack(
    messenger,
    loan.person.trim().isEmpty ? 'Loan deleted' : '${loan.person} loan deleted',
    onUndo: () => store.restoreLoan(loan, index: index),
  );
}

/// A goal and its moves. Never an entry: no money is touched.
Future<void> deleteGoalWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  Goal goal,
) async {
  final index = store.goals.indexWhere((g) => g.id == goal.id);
  if (index < 0) return;
  // The stored goal: it may be newer than the caller's copy.
  final stored = store.goals[index];
  final moves = store.movesOf(stored.id);
  await store.deleteGoal(stored.id);
  _deletedSnack(
    messenger,
    _named(stored.name, 'Goal'),
    onUndo: () => store.restoreGoal(stored, index: index, moves: moves),
  );
}

/// One move of a goal. Refused when money from it was already taken out, so
/// the saved amount never drops below zero.
Future<void> deleteGoalMoveWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  GoalMove move,
) async {
  if (!await store.deleteGoalMove(move.id)) {
    AppSnackBar.showOn(
      messenger,
      "Can't delete this. Some of it was already taken out.",
    );
    return;
  }
  _deletedSnack(
    messenger,
    move.amount < 0 ? 'Take out deleted' : 'Added money deleted',
    onUndo: () => store.restoreGoalMove(move),
  );
}

/// The entries a bill already paid are kept.
Future<void> deleteBillWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  Bill bill,
) async {
  final index = store.bills.indexWhere((b) => b.id == bill.id);
  if (index < 0) return;
  // The stored bill: its skips may be newer than the caller's copy.
  final stored = store.bills[index];
  await store.deleteBill(stored.id);
  _deletedSnack(
    messenger,
    _named(stored.name, 'Bill'),
    onUndo: () => store.restoreBill(stored, index: index),
  );
}

Future<void> deleteGroupExpenseWithUndo(
  BuildContext context,
  ExpenseStore store,
  Group group,
  GroupExpense expense,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = group.expenses.indexWhere((e) => e.id == expense.id);
  await store.deleteGroupExpense(group.id, expense.id);
  _deletedSnack(
    messenger,
    _named(expense.title, 'Expense'),
    onUndo: () =>
        store.restoreGroupExpense(group.id, expense, index: index),
  );
}

Future<void> deleteGroupPaymentWithUndo(
  BuildContext context,
  ExpenseStore store,
  Group group,
  GroupSettlement settlement,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = group.settlements.indexWhere((s) => s.id == settlement.id);
  await store.deleteGroupSettlement(group.id, settlement.id);
  _deletedSnack(
    messenger,
    'Payment deleted',
    onUndo: () =>
        store.restoreGroupSettlement(group.id, settlement, index: index),
  );
}

Future<void> deleteGroupWithUndo(
  BuildContext context,
  ExpenseStore store,
  Group group,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.groups.indexWhere((g) => g.id == group.id);
  await store.deleteGroup(group.id);
  _deletedSnack(
    messenger,
    _named(group.name, 'Group'),
    onUndo: () => store.restoreGroup(group, index: index),
  );
}

/// Returns false when the member has shares or payments and must stay.
Future<bool> removeGroupMemberWithUndo(
  BuildContext context,
  ExpenseStore store,
  Group group,
  String memberId,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = group.members.indexWhere((m) => m.id == memberId);
  if (index < 0) return false;
  final member = group.members[index];
  if (!await store.removeGroupMember(group.id, memberId)) return false;
  _deletedSnack(
    messenger,
    _named(member.name, 'Member'),
    onUndo: () => store.restoreGroupMember(group.id, member, index: index),
  );
  return true;
}

Future<void> deleteQrCardWithUndo(
  BuildContext context,
  ExpenseStore store,
  QrCard card,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.qrCards.indexWhere((c) => c.id == card.id);
  await store.deleteQrCard(card.id, keepImage: true);
  _deletedSnack(
    messenger,
    _named(card.label, 'QR card'),
    onUndo: () => store.restoreQrCard(card, index: index),
    onExpire: () => unawaited(store.purgeQrImage(card.imagePath)),
  );
}

Future<void> deleteCategoryRuleWithUndo(
  BuildContext context,
  ExpenseStore store,
  CategoryRule rule,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final index = store.categoryRules.indexWhere((r) => r.id == rule.id);
  await store.deleteCategoryRule(rule.id);
  _deletedSnack(
    messenger,
    'Rule deleted',
    onUndo: () => store.restoreCategoryRule(rule, index: index),
  );
}

void removeSmsSenderWithUndo(
  BuildContext context,
  ExpenseStore store,
  String sender,
) {
  final before = [...store.smsSenders];
  store.setSmsSenders([
    for (final s in before)
      if (s != sender) s,
  ]);
  _deletedSnack(
    ScaffoldMessenger.of(context),
    '$sender removed',
    onUndo: () => store.setSmsSenders(before),
  );
}
