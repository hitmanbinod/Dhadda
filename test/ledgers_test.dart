// Ledger ("Account") data model: seeding, schema migration, ledger-scoped
// queries and backup/import compatibility. VM-only tests (drift + dart:io).
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Migrator;
import 'package:drift/native.dart';
import 'package:expense/analytics.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> _freshStore([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues(values);
  final prefs = await SharedPreferences.getInstance();
  return ExpenseStore(domainOverride: PrefsDomainStore(prefs));
}

Future<ExpenseStore> _reloadStore() async =>
    ExpenseStore(domainOverride: PrefsDomainStore(await SharedPreferences.getInstance()));

void main() {
  test('fresh install seeds exactly Personal (default) and Business', () async {
    final store = await _freshStore();
    await store.load();

    expect(
      store.ledgers().map((l) => l.name).toList(),
      ['Personal', 'Business'],
    );
    expect(store.ledgers().first.id, kPersonalLedgerId);
    expect(store.ledgers().first.isDefault, isTrue);
    expect(store.ledgers().last.id, kBusinessLedgerId);
    expect(store.ledgers().last.isDefault, isFalse);
    expect(store.currentLedgerId, kPersonalLedgerId);
    expect(store.currentLedger.id, kPersonalLedgerId);

    final customId = await store.addLedger('  Travel  ');
    expect(customId, isNotEmpty);
    expect(store.ledgers().last.name, 'Travel');
    expect(await store.renameLedger(customId, 'Trips'), isTrue);
    expect(store.ledgers().last.name, 'Trips');
    expect(await store.renameLedger(customId, '  '), isFalse);
    expect(await store.setCurrentLedger(customId), isTrue);
    expect(store.currentLedger.name, 'Trips');
    expect(await store.setCurrentLedger('nope'), isFalse);
    expect(store.currentLedger.name, 'Trips');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('expense_ledgers_migrated_v1'), 1);
    final reloaded = await _reloadStore();
    await reloaded.load();
    expect(reloaded.ledgers().map((l) => l.name).toList(), [
      'Personal',
      'Business',
      'Trips',
    ]);
    expect(reloaded.currentLedgerId, customId);
  });

  test('old prefs schema migrates every entry and loan into Personal',
      () async {
    const catsKey = 'expense_cats_v1';
    const txnsKey = 'expense_txns_v1';
    const loansKey = 'expense_loans_v1';
    final store = await _freshStore({
      catsKey: jsonEncode([
        {'id': 'food', 'name': 'Food', 'icon': 0, 'color': 0},
      ]),
      txnsKey: jsonEncode([
        {
          'id': 'old-txn',
          'type': 'expense',
          'amount': 25,
          'categoryId': 'food',
          'date': 1788220800000,
        },
      ]),
      loansKey: jsonEncode([
        {
          'id': 'old-loan',
          'person': 'Asha',
          'lent': 100,
          'dateLent': 1788220800000,
        },
      ]),
    });

    await store.load();

    expect(store.transactions.single.ledgerId, kPersonalLedgerId);
    expect(store.loans.single.ledgerId, kPersonalLedgerId);
    expect(store.ledgers(), hasLength(2));
    expect(store.backups, isNotEmpty);
    expect(store.backups.first, contains('old-txn'));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('expense_ledgers_migrated_v1'), 1);

    // Idempotent: a second launch neither duplicates books nor rewrites data.
    final again = await _reloadStore();
    await again.load();
    expect(again.ledgers(), hasLength(2));
    expect(again.transactions.single.ledgerId, kPersonalLedgerId);
    expect(again.loans.single.ledgerId, kPersonalLedgerId);
  });

  test('SQLite v3 -> v4 seeds ledgers and backfills without losing rows',
      () async {
    final file = File(
      '${Directory.systemTemp.path}/dhadda_ledger_'
      '${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    final db = AppDb(NativeDatabase(file));
    try {
      // Build a v3-shaped database, then downgrade its version marker so the
      // normal onUpgrade path runs when it is reopened.
      await db.customStatement(
        "INSERT INTO categories (id,name,icon,color,budget,sort_order,rev,rev_by) "
        "VALUES ('food','Food',0,0,0,0,0,'')",
      );
      await db.customStatement(
        "INSERT INTO transactions "
        "(id,type,amount,category_id,date,note,mode,project_id,rev,rev_by) "
        "VALUES ('old-txn','expense',25,'food',1788220800000,'','cash','',0,'')",
      );
      await db.customStatement(
        "INSERT INTO loans "
        "(id,person,kind,principal,date_lent,note,remind_at,rev,rev_by) "
        "VALUES ('old-loan','Asha','lent',100,1788220800000,'',0,0,'')",
      );
      await db.customStatement('DROP INDEX IF EXISTS idx_transactions_ledger');
      await db.customStatement('DROP INDEX IF EXISTS idx_loans_ledger');
      await db.customStatement('ALTER TABLE transactions DROP COLUMN ledger_id');
      await db.customStatement('ALTER TABLE loans DROP COLUMN ledger_id');
      await db.customStatement('DROP TABLE ledgers');
      await db.customStatement('PRAGMA user_version = 3');
      await db.close();

      final upgraded = AppDb(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        try {
          await file.delete();
        } catch (_) {}
      });
      await upgraded.migration.onUpgrade(
        Migrator(upgraded),
        3,
        AppDb.dbSchemaVersion,
      );

      final txnRows = await upgraded
          .customSelect('SELECT id, amount, ledger_id FROM transactions')
          .get();
      expect(txnRows, hasLength(1));
      expect(txnRows.first.read<String>('id'), 'old-txn');
      expect(txnRows.first.read<double>('amount'), 25);
      expect(txnRows.first.read<String>('ledger_id'), kPersonalLedgerId);

      final loanRows = await upgraded
          .customSelect('SELECT id, ledger_id FROM loans')
          .get();
      expect(loanRows.single.read<String>('ledger_id'), kPersonalLedgerId);

      final books = await upgraded.select(upgraded.ledgers).get();
      expect(books.map((b) => b.name).toList(), ['Personal', 'Business']);
      expect(books.singleWhere((b) => b.id == kPersonalLedgerId).isDefault, 1);
      final indexes = await upgraded
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='index' AND name LIKE 'idx_%_ledger'",
          )
          .get();
      expect(indexes.map((r) => r.read<String>('name')), containsAll([
        'idx_transactions_ledger',
        'idx_loans_ledger',
      ]));
    } finally {
      try {
        await db.close();
      } catch (_) {}
    }
  });

  test('summary, categories, recent, history, insights and lent are scoped',
      () async {
    final store = await _freshStore();
    await store.load();
    final businessId = store.ledgers()
        .firstWhere((l) => l.name == 'Business')
        .id;
    final now = DateTime.now();

    await store.setCurrentLedger(businessId);
    await store.addTransaction(
      type: 'expense',
      amount: 300,
      categoryId: 'food',
      date: now,
    );
    await store.addLoan(person: 'Ram', amount: 500, date: now);

    await store.setCurrentLedger(kPersonalLedgerId);
    await store.addTransaction(
      type: 'expense',
      amount: 50,
      categoryId: 'food',
      date: now,
    );
    await store.addLoan(person: 'Hari', amount: 100, date: now);

    expect(store.transactions, hasLength(2)); // raw data keeps everything
    await store.setCurrentLedger(businessId);

    expect(store.ledgerTransactions.single.amount, 300);
    expect(store.recentTransactions().single.amount, 300);
    expect(store.monthTxns(now).single.amount, 300);
    expect(store.monthly(now).spend, 300);
    expect(store.spendByCategory(now)['food'], 300);
    expect(store.insights(InsightPeriod.month).spend, 300);
    expect(store.howYouPay(InsightPeriod.month).total, 300);
    expect(store.ledgerLoans.single.person, 'Ram');
    expect(store.pendingLoansTotal, 500);

    await store.setCurrentLedger(kPersonalLedgerId);
    expect(store.recentTransactions().single.amount, 50);
    expect(store.monthly(now).spend, 50);
    expect(store.pendingLoansTotal, 100);
    expect(store.ledgerLoans.single.person, 'Hari');
  });

  test('export/import round-trips ledgers; old backups land in Personal',
      () async {
    final a = await _freshStore();
    await a.load();
    final businessId = a.ledgers()
        .firstWhere((l) => l.name == 'Business')
        .id;
    await a.setCurrentLedger(businessId);
    await a.addTransaction(
      type: 'expense',
      amount: 777,
      categoryId: 'food',
      date: DateTime.now(),
    );
    await a.addLoan(person: 'Samip', amount: 900, date: DateTime.now());

    final json = a.exportJson();
    final payload = jsonDecode(json) as Map<String, dynamic>;
    expect(payload['ledgers'], hasLength(2));
    expect(payload['currentLedgerId'], businessId);
    expect(payload['transactions'].single['ledgerId'], businessId);
    expect(payload['loans'].single['ledgerId'], businessId);
    final v2 = jsonDecode(a.exportSnapshotV2()) as Map<String, dynamic>;
    expect(
      (v2['records'] as List)
          .where((r) => r['t'] == 'led')
          .map((r) => r['id']),
      containsAll([kPersonalLedgerId, kBusinessLedgerId]),
    );

    final b = await _freshStore();
    await b.load();
    final message = await b.importSnapshotString(json, force: true);
    expect(message, isNot(contains('Could not')));
    expect(b.ledgers().map((l) => l.name).toList(), ['Personal', 'Business']);
    expect(b.transactions.single.ledgerId, businessId);
    expect(b.loans.single.ledgerId, businessId);
    expect(b.currentLedgerId, businessId);
    expect(b.monthly(DateTime.now()).spend, 777);

    // A backup written before ledgers existed has no ledger keys at all.
    payload.remove('ledgers');
    payload.remove('currentLedgerId');
    for (final t in payload['transactions']) {
      (t as Map<String, dynamic>).remove('ledgerId');
    }
    for (final l in payload['loans']) {
      (l as Map<String, dynamic>).remove('ledgerId');
    }
    final c = await _freshStore();
    await c.load();
    await c.importSnapshotString(jsonEncode(payload), force: true);
    expect(c.ledgers().map((l) => l.name).toList(), ['Personal', 'Business']);
    expect(c.transactions.single.ledgerId, kPersonalLedgerId);
    expect(c.loans.single.ledgerId, kPersonalLedgerId);
    expect(c.currentLedgerId, kPersonalLedgerId);
  });

  test('SQLite v4 -> v5 adds account icon and budget columns', () async {
    final file = File(
      '${Directory.systemTemp.path}/dhadda_account_'
      '${DateTime.now().microsecondsSinceEpoch}.sqlite',
    );
    final db = AppDb(NativeDatabase(file));
    try {
      // Simulate a populated v4 book list before downgrading the marker.
      for (final l in defaultLedgers()) {
        await db.customStatement(
          "INSERT OR IGNORE INTO ledgers "
          "(id, name, is_default, sort_order, created_at, rev, rev_by) "
          "VALUES ('${l.id}', '${l.name}', ${l.isDefault ? 1 : 0}, "
          "${l.sortOrder}, ${l.createdAt}, 0, '')",
        );
      }
      await db.customStatement('ALTER TABLE ledgers DROP COLUMN icon');
      await db.customStatement('ALTER TABLE ledgers DROP COLUMN budgets');
      await db.customStatement('PRAGMA user_version = 4');
      await db.close();

      final upgraded = AppDb(NativeDatabase(file));
      addTearDown(() async {
        await upgraded.close();
        try {
          await file.delete();
        } catch (_) {}
      });
      await upgraded.migration.onUpgrade(
        Migrator(upgraded),
        4,
        AppDb.dbSchemaVersion,
      );
      final books = await upgraded.select(upgraded.ledgers).get();
      expect(books.map((b) => b.id), containsAll([
        kPersonalLedgerId,
        kBusinessLedgerId,
      ]));
      expect(
        books.singleWhere((b) => b.id == kPersonalLedgerId).icon,
        defaultLedgers().first.icon,
      );
      expect(
        books.singleWhere((b) => b.id == kBusinessLedgerId).icon,
        defaultLedgers().last.icon,
      );
    } finally {
      try {
        await db.close();
      } catch (_) {}
    }
  });

  test('ledger icons and per-book budgets survive JSON round-trip', () {
    final personal = defaultLedgers().first;
    final business = defaultLedgers().last;
    expect(personal.icon, isNonZero);
    expect(business.icon, isNot(personal.icon));
    final custom = Ledger(
      id: 'custom',
      name: 'Trip',
      icon: kIconChoices.first.codePoint,
      budgets: const {'food': 500},
    );
    final back = Ledger.fromJson(custom.toJson());
    expect(back.icon, custom.icon);
    expect(back.budgets['food'], 500);
    final legacy = Ledger.fromJson(const {'id': 'old'});
    expect(legacy.icon, 0);
    expect(legacy.budgets, isEmpty);
  });

  test('legacy category budgets migrate into Personal exactly once', () async {
    final store = await _freshStore({
      'expense_cats_v1': jsonEncode([
        Category(
          id: 'food',
          name: 'Food',
          icon: 0,
          color: 0,
          budget: 750,
        ).toJson(),
      ]),
      'expense_ledgers_migrated_v1': 1,
    });
    await store.load();
    expect(store.budgetFor('food'), 750);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('expense_ledger_accounts_migrated_v1'), 1);

    final again = await _reloadStore();
    await again.load();
    expect(again.budgetFor('food'), 750);
    expect(again.ledgers().first.budgets.length, 1);
  });

  test('budgets are per account and deleting one reassigns its data', () async {
    final store = await _freshStore();
    await store.load();
    final food = store.categories.first.id;
    await store.setBudget(food, 300);
    expect(store.budgetFor(food), 300);

    expect(await store.setCurrentLedger(kBusinessLedgerId), isTrue);
    expect(store.budgetFor(food), 0);
    await store.setBudget(food, 900);
    expect(store.budgetFor(food), 900);
    expect(await store.setCurrentLedger(kPersonalLedgerId), isTrue);
    expect(store.budgetFor(food), 300);

    final travel =
        await store.addLedger('Travel', icon: kIconChoices.first.codePoint);
    expect(store.ledgerOf(travel).icon, kIconChoices.first.codePoint);
    expect(await store.setCurrentLedger(travel), isTrue);
    await store.setBudget(food, 1500);
    await store.addTransaction(
      type: 'expense',
      amount: 10,
      categoryId: food,
      date: DateTime.now(),
      ledgerId: travel,
    );
    await store.addLoan(
      person: 'Ram',
      amount: 20,
      date: DateTime.now(),
      ledgerId: travel,
    );
    expect(store.ledgerTransactions.length, 1);
    expect(store.ledgerLoans.length, 1);

    expect(await store.deleteLedger(kPersonalLedgerId), isFalse);
    expect(await store.deleteLedger(travel), isTrue);
    expect(store.transactions.single.ledgerId, kPersonalLedgerId);
    expect(store.loans.single.ledgerId, kPersonalLedgerId);
    expect(store.budgetFor(food), 300);
    expect(store.ledgers().any((l) => l.id == travel), isFalse);
    expect(store.currentLedgerId, kPersonalLedgerId);
  });
}
