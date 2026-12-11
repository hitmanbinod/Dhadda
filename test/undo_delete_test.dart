import 'dart:io';

import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/receipts.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Undo puts back what each delete removed, and a restored record must also
/// survive a sync with a peer that saw it deleted.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DriftDomainStore backend;
  late ExpenseStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = DriftDomainStore(AppDb(NativeDatabase.memory()));
    store = ExpenseStore(domainOverride: backend);
    await store.load();
    store.deviceId = 'phone';
  });

  tearDown(() async => backend.close());

  Future<String> addEntry({
    String category = 'food',
    String? project,
    String? ledger,
  }) async {
    final known = {for (final t in store.transactions) t.id};
    await store.addTransaction(
      type: 'expense',
      amount: 100,
      categoryId: category,
      date: DateTime(2026, 12, 1),
      merchant: 'Cafe',
      projectId: project ?? '',
      ledgerId: ledger,
    );
    return store.transactions.firstWhere((t) => !known.contains(t.id)).id;
  }

  /// Merges what a peer would send back: the state right after the delete.
  Future<void> syncDeletion(String afterDelete) async {
    await store.importSnapshotV2(afterDelete);
  }

  Future<ExpenseStore> reopen() async {
    final next = ExpenseStore(domainOverride: backend);
    await next.load();
    return next;
  }

  // Control for the tests below: that merge really does apply a deletion.
  test('a peer deletion is applied by the merge', () async {
    final id = await store.addCategory('Pets');
    final before = store.exportSnapshotV2();
    await store.deleteCategory(id);
    final deleted = store.exportSnapshotV2();

    SharedPreferences.setMockInitialValues({});
    final other = DriftDomainStore(AppDb(NativeDatabase.memory()));
    addTearDown(other.close);
    final peer = ExpenseStore(domainOverride: other);
    await peer.load();
    peer.deviceId = 'laptop';
    await peer.importSnapshotV2(before);
    expect(peer.categories.any((c) => c.id == id), isTrue);
    await peer.importSnapshotV2(deleted);
    expect(peer.categories.any((c) => c.id == id), isFalse);
  });

  test('category returns to its place with its entries and emoji', () async {
    final id = await store.addCategory('Pets');
    await store.setCategoryEmoji(id, '🐶');
    final category = store.categories.firstWhere((c) => c.id == id);
    final index = store.categories.indexOf(category);
    final entry = await addEntry(category: id);

    expect(await store.deleteCategory(id), isTrue);
    final deleted = store.exportSnapshotV2();
    await store.restoreCategory(
      category,
      index: index,
      entryIds: {entry},
      emoji: '🐶',
    );
    await syncDeletion(deleted);

    final fresh = await reopen();
    expect(fresh.categories.any((c) => c.id == id), isTrue);
    expect(fresh.transactions.single.categoryId, id);
    expect(fresh.transactions.single.merchant, 'Cafe');
    expect(fresh.categoryEmoji[id], '🐶');
  });

  test('event returns and its entries are tagged again', () async {
    final id = await store.addProject('Trip', '');
    final project = store.projects.single;
    final entry = await addEntry(project: id);

    await store.deleteProject(id);
    expect(store.transactions.single.projectId, '');
    final deleted = store.exportSnapshotV2();
    await store.restoreProject(project, index: 0, entryIds: {entry});
    await syncDeletion(deleted);

    final fresh = await reopen();
    expect(fresh.projects.single.name, 'Trip');
    expect(fresh.transactions.single.projectId, id);
  });

  test('account returns with its entries; merchant names are kept', () async {
    final id = await store.addLedger('Shop');
    final ledger = store.ledgerOf(id);
    final entry = await addEntry(ledger: id);

    expect(await store.deleteLedger(id), isTrue);
    expect(store.transactions.single.merchant, 'Cafe');
    final deleted = store.exportSnapshotV2();
    await store.restoreLedger(
      ledger,
      index: 2,
      mergedBudgetKeys: const {},
      entryIds: {entry},
      loanIds: const {},
      wasCurrent: false,
    );
    await syncDeletion(deleted);

    final fresh = await reopen();
    expect(fresh.ledgers().any((l) => l.id == id), isTrue);
    expect(fresh.transactions.single.ledgerId, id);
  });

  test('payment method returns', () async {
    final id = await store.addAccount('Coop', 'bank');
    final account = store.accounts.firstWhere((a) => a.id == id);
    final index = store.accounts.indexOf(account);

    expect(await store.deleteAccount(id), isTrue);
    final deleted = store.exportSnapshotV2();
    await store.restoreAccount(account, index: index);
    await syncDeletion(deleted);

    final fresh = await reopen();
    expect(fresh.accounts.any((a) => a.id == id), isTrue);
  });

  test('loan returns with its repayments', () async {
    await store.addLoan(
      person: 'Ram',
      amount: 500,
      date: DateTime(2026, 12, 1),
    );
    await store.addRepayment(
      store.loans.single.id,
      100,
      DateTime(2026, 12, 2),
      '',
    );
    final loan = store.loans.single;

    await store.deleteLoan(loan.id);
    final deleted = store.exportSnapshotV2();
    await store.restoreLoan(loan, index: 0);
    await syncDeletion(deleted);

    final fresh = await reopen();
    expect(fresh.loans.single.person, 'Ram');
    expect(fresh.loans.single.repayments.single.amount, 100);
  });

  test('group member, expense and payment return to their places', () async {
    final id = await store.addGroup('Flat', memberNames: ['Sita', 'Hari']);
    var group = store.groups.single;
    final member = group.members[1];

    expect(await store.removeGroupMember(id, member.id), isTrue);
    await store.restoreGroupMember(id, member, index: 1);
    expect(store.groups.single.members[1].id, member.id);

    await store.addGroupSettlement(
      groupId: id,
      fromMemberId: member.id,
      toMemberId: group.members.first.id,
      amount: 20,
    );
    group = store.groups.single;
    final payment = group.settlements.single;
    await store.deleteGroupSettlement(id, payment.id);
    await store.restoreGroupSettlement(id, payment, index: 0);
    expect(store.groups.single.settlements.single.id, payment.id);
  });

  test('category rule returns', () async {
    await store.addCategoryRule(text: 'cafe', categoryId: 'food');
    final rule = store.categoryRules.single;
    await store.deleteCategoryRule(rule.id);
    store.restoreCategoryRule(rule, index: 0);
    expect(store.categoryRules.single.id, rule.id);
  });

  test('deleting a category keeps the entry payment method, also on Undo', () async {
    final pay = await store.addAccount('Coop', 'bank');
    final id = await store.addCategory('Pets');
    final category = store.categories.firstWhere((c) => c.id == id);
    final index = store.categories.indexOf(category);
    await store.addTransaction(
      type: 'expense',
      amount: 100,
      categoryId: id,
      date: DateTime(2026, 12, 1),
      mode: 'bank',
      accountId: pay,
      merchant: 'Cafe',
      note: 'Lunch',
    );
    final entry = store.transactions.single.id;

    expect(await store.deleteCategory(id), isTrue);
    var t = store.transactions.single;
    expect(t.categoryId, 'other');
    expect(t.accountId, pay);
    expect((t.mode, t.merchant, t.note), ('bank', 'Cafe', 'Lunch'));

    await store.restoreCategory(category, index: index, entryIds: {entry});
    t = store.transactions.single;
    expect(t.categoryId, id);
    expect(t.accountId, pay);
  });

  test('deleting an event keeps the entry payment method, also on Undo', () async {
    final pay = await store.addAccount('Coop', 'bank');
    final id = await store.addProject('Trip', '');
    final project = store.projects.single;
    await store.addTransaction(
      type: 'expense',
      amount: 100,
      categoryId: 'food',
      date: DateTime(2026, 12, 1),
      mode: 'bank',
      accountId: pay,
      projectId: id,
      merchant: 'Cafe',
    );
    final entry = store.transactions.single.id;

    await store.deleteProject(id);
    var t = store.transactions.single;
    expect(t.projectId, '');
    expect(t.accountId, pay);
    expect(t.merchant, 'Cafe');

    await store.restoreProject(project, index: 0, entryIds: {entry});
    t = store.transactions.single;
    expect(t.projectId, id);
    expect(t.accountId, pay);
  });

  test('deleting an account raises the revision of what moved to Personal', () async {
    final id = await store.addLedger('Shop');
    final moved = await addEntry(ledger: id);
    final stays = await addEntry();
    await store.addLoan(
      person: 'Ram',
      amount: 20,
      date: DateTime(2026, 12, 1),
      ledgerId: id,
    );
    await store.addLoan(
      person: 'Sita',
      amount: 30,
      date: DateTime(2026, 12, 1),
    );
    final movedLoan = store.loans.firstWhere((l) => l.person == 'Ram').id;
    final staysLoan = store.loans.firstWhere((l) => l.person == 'Sita').id;
    final before = await backend.loadRecordMeta();

    expect(await store.deleteLedger(id), isTrue);
    final after = await backend.loadRecordMeta();

    expect(after['txn/$moved']!.rev, greaterThan(before['txn/$moved']!.rev));
    expect(
      after['loan/$movedLoan']!.rev,
      greaterThan(before['loan/$movedLoan']!.rev),
    );
    expect(after['txn/$moved']!.by, 'phone');
    // Only records that moved are bumped.
    expect(after['txn/$stays']!.rev, before['txn/$stays']!.rev);
    expect(after['loan/$staysLoan']!.rev, before['loan/$staysLoan']!.rev);
    expect(store.transactions.firstWhere((t) => t.id == moved).ledgerId,
        kPersonalLedgerId);
  });

  test('Undo of a deleted account keeps budgets set on Personal meanwhile', () async {
    final food = store.categories[0].id;
    final fuel = store.categories[1].id;
    final shop = await store.addLedger('Shop');
    final trip = await store.addLedger('Trip');
    await store.setCurrentLedger(shop);
    await store.setBudget(food, 100);
    await store.setCurrentLedger(trip);
    await store.setBudget(fuel, 200);
    await store.setCurrentLedger(kPersonalLedgerId);

    final shopBook = store.ledgerOf(shop);
    final merged = store.budgetKeysMergedByDelete(shop);
    expect(merged, {food});
    expect(await store.deleteLedger(shop), isTrue);
    expect(store.ledgerOf(kPersonalLedgerId).budgets, {food: 100});

    // While the Undo prompt shows, another delete adds a Personal budget.
    expect(await store.deleteLedger(trip), isTrue);
    expect(store.ledgerOf(kPersonalLedgerId).budgets, {food: 100, fuel: 200});

    await store.restoreLedger(
      shopBook,
      index: 2,
      mergedBudgetKeys: merged,
      entryIds: const {},
      loanIds: const {},
      wasCurrent: false,
    );
    // Only the key the delete added leaves Personal; the later one stays.
    expect(store.ledgerOf(kPersonalLedgerId).budgets, {fuel: 200});
    expect(store.ledgerOf(shop).budgets, {food: 100});
  });

  test('discarded receipts can be brought back, or are erased', () async {
    final root = await Directory.systemTemp.createTemp('dhadda-undo-');
    addTearDown(() async {
      try {
        await root.delete(recursive: true);
      } catch (_) {}
    });
    final receipts = ReceiptStore(root);
    await receipts.ensure();
    final photo = File('${receipts.incoming().path}/gallery-1.jpg')
      ..writeAsBytesSync([1, 2, 3]);
    final saved = await receipts.attach('entry', [photo.path]);

    final first = await receipts.discard(saved);
    expect(await receipts.hasFor('entry'), isFalse);
    await first.restore();
    expect(await receipts.forEntryPaths('entry'), saved);

    final second = await receipts.discard(saved);
    await second.purge();
    expect(await receipts.hasFor('entry'), isFalse);
    expect(receipts.incoming().listSync(), isEmpty);
  });
}
