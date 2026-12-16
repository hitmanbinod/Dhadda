import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Migrator;
import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/money_math.dart';
import 'package:expense/split_math.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

/// "Split with": the nullable `splitOf` link on loans, the store operations
/// and the equal / by-amount maths.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model', () {
    test('splitOf survives a JSON round trip', () {
      const loan = Loan(
        id: 'l1',
        person: 'Asha',
        lent: 33.34,
        dateLent: 1000,
        splitOf: 't1',
      );
      final back = Loan.fromJson(
        jsonDecode(jsonEncode(loan.toJson())) as Map<String, dynamic>,
      );
      expect(back.splitOf, 't1');
      expect(back.lent, 33.34);
    });

    test('old JSON without the field reads null and writes no key', () {
      final old = Loan.fromJson({
        'id': 'l1',
        'person': 'Asha',
        'lent': 10,
        'dateLent': 5,
      });
      expect(old.splitOf, isNull);
      expect(old.toJson().containsKey('splitOf'), isFalse);
    });

    test('copyWith keeps, sets and clears the link', () {
      const loan = Loan(
        id: 'l1',
        person: 'A',
        lent: 1,
        dateLent: 1,
        splitOf: 't1',
      );
      expect(loan.copyWith(lent: 2).splitOf, 't1');
      expect(loan.copyWith(clearSplitOf: true).splitOf, isNull);
      expect(loan.copyWith(person: 'B').person, 'B');
    });
  });

  group('migration', () {
    test('v12 database upgrades to v13 and old loans read null', () async {
      expect(AppDb.dbSchemaVersion, 13);
      final dir = await Directory.systemTemp.createTemp('split_mig');
      final file = File('${dir.path}/app.sqlite');
      try {
        final fresh = AppDb(NativeDatabase(file));
        await DriftDomainStore(fresh).replaceAll(
          const DomainData(
            categories: [],
            transactions: [],
            loans: [
              Loan(
                id: 'old',
                person: 'Ram',
                lent: 50,
                dateLent: 1,
                splitOf: 'gone',
              ),
            ],
            projects: [],
          ),
        );
        await fresh.close();

        final raw = sqlite3.sqlite3.open(file.path);
        raw.execute('ALTER TABLE loans DROP COLUMN split_of');
        raw.execute('PRAGMA user_version = 12');
        raw.close();

        final upgraded = AppDb(NativeDatabase(file));
        var data = await DriftDomainStore(upgraded).loadDomain();
        expect(data.loans.single.person, 'Ram');
        expect(data.loans.single.splitOf, isNull);

        // Idempotent: running the step again on an upgraded file is safe.
        await upgraded.migration.onUpgrade(Migrator(upgraded), 12, 13);

        // And the column round-trips real values after the upgrade.
        final backend = DriftDomainStore(upgraded);
        await backend.upsertLoan(
          const Loan(
            id: 'new',
            person: 'Sita',
            lent: 5,
            dateLent: 2,
            splitOf: 't9',
          ),
        );
        data = await backend.loadDomain();
        expect(data.loans.firstWhere((l) => l.id == 'new').splitOf, 't9');
        await upgraded.close();
      } finally {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
    });
  });

  group('maths', () {
    test('splitMoney of 100 among 3 is 33.34 / 33.33 / 33.33', () {
      expect(splitMoney(100, 3), [33.34, 33.33, 33.33]);
    });

    test('equal split: 100 among 3 people + you', () {
      final s = equalSplit(100, 3);
      expect(s.people, [25, 25, 25]);
      expect(s.you, 25);
    });

    test('equal split with remainder cents puts you last', () {
      final s = equalSplit(100, 2);
      expect(s.people, [33.34, 33.33]);
      expect(s.you, 33.33);
      expect(sumMoney([...s.people, s.you]), 100);
      final t = equalSplit(100, 6);
      expect(sumMoney([...t.people, t.you]), 100);
    });

    test('by amount: your part is the rest and must stay >= 0', () {
      expect(yourPart(900, [300, 300]), 300);
      expect(yourPart(900, [450, 450]), 0);
      expect(yourPart(900, [500, 450]), lessThan(0));
      expect(splitIsValid(900, [450, 450]), isTrue);
      expect(splitIsValid(900, [500, 450]), isFalse);
      expect(splitIsValid(900, [0, 100]), isFalse, reason: 'empty part');
      expect(splitIsValid(900, const []), isFalse);
    });
  });

  group('store', () {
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

    Future<String> addExpense({double amount = 900, String type = 'expense'}) async {
      final known = {for (final t in store.transactions) t.id};
      await store.addTransaction(
        type: type,
        amount: amount,
        categoryId: type == 'income' ? 'salary' : 'food',
        date: DateTime(2026, 12, 1),
        note: 'Dinner',
      );
      return store.transactions.firstWhere((t) => !known.contains(t.id)).id;
    }

    test('splitTransaction creates one lent loan per person', () async {
      final id = await addExpense();
      final txn = store.transactions.firstWhere((t) => t.id == id);
      final ok = await store.splitTransaction(id, const [
        SplitPart('Asha', 300),
        SplitPart('Binod', 300),
      ]);
      expect(ok, isTrue);
      final loans = store.splitsOf(id);
      expect(loans.map((l) => l.person), ['Asha', 'Binod']);
      expect(loans.every((l) => l.kind == 'lent'), isTrue);
      expect(loans.every((l) => l.splitOf == id), isTrue);
      expect(loans.first.dateLent, txn.date);
      expect(loans.first.note, 'Split · Dinner');
      expect(loans.first.ledgerId, txn.ledgerId);
      // The money rule: the transaction keeps the full amount.
      expect(store.transactions.firstWhere((t) => t.id == id).amount, 900);
      // Persisted, with the link.
      final stored = (await backend.loadDomain()).loans;
      expect(stored.where((l) => l.splitOf == id), hasLength(2));
    });

    test('note falls back to the category name', () async {
      final known = {for (final t in store.transactions) t.id};
      await store.addTransaction(
        type: 'expense',
        amount: 100,
        categoryId: 'food',
        date: DateTime(2026, 12, 1),
      );
      final id = store.transactions.firstWhere((t) => !known.contains(t.id)).id;
      await store.splitTransaction(id, const [SplitPart('Asha', 50)]);
      expect(
        store.splitsOf(id).single.note,
        'Split · ${store.categoryOf('food').name}',
      );
    });

    test('incomes and bad parts are refused', () async {
      final inc = await addExpense(type: 'income');
      expect(await store.splitTransaction(inc, const [SplitPart('A', 1)]), isFalse);
      final id = await addExpense();
      expect(await store.splitTransaction(id, const [SplitPart('A', 901)]), isFalse);
      expect(
        await store.splitTransaction(id, const [
          SplitPart('A', 1),
          SplitPart(' a ', 1),
        ]),
        isFalse,
      );
      expect(await store.splitTransaction(id, const [SplitPart('A', 0)]), isFalse);
      expect(store.splitsOf(id), isEmpty);
    });

    test('editing updates, adds and removes the linked loans', () async {
      final id = await addExpense();
      await store.splitTransaction(id, const [
        SplitPart('Asha', 300),
        SplitPart('Binod', 300),
      ]);
      final asha = store.splitsOf(id).first.id;
      await store.splitTransaction(id, const [
        SplitPart('Asha', 250),
        SplitPart('Chitra', 100),
      ]);
      final loans = store.splitsOf(id);
      expect(loans.map((l) => l.person).toSet(), {'Asha', 'Chitra'});
      expect(loans.firstWhere((l) => l.person == 'Asha').id, asha);
      expect(loans.firstWhere((l) => l.person == 'Asha').lent, 250);
      expect(store.loans.where((l) => l.person == 'Binod'), isEmpty);
      final stored = (await backend.loadDomain()).loans;
      expect(stored.where((l) => l.person == 'Binod'), isEmpty);
    });

    test('removing a person with repayments needs confirmation', () async {
      final id = await addExpense();
      await store.splitTransaction(id, const [
        SplitPart('Asha', 300),
        SplitPart('Binod', 300),
      ]);
      final binod = store.splitsOf(id).firstWhere((l) => l.person == 'Binod');
      await store.addRepayment(binod.id, 100, DateTime(2026, 12, 2), '');
      const keepAsha = [SplitPart('Asha', 300)];
      expect(
        store.splitRemovalsWithActivity(id, keepAsha).map((l) => l.person),
        ['Binod'],
      );
      expect(await store.splitTransaction(id, keepAsha), isFalse);
      expect(store.splitsOf(id), hasLength(2));
      expect(await store.splitTransaction(id, keepAsha, confirmRemovals: true), isTrue);
      expect(store.splitsOf(id).single.person, 'Asha');
    });

    test('delete with loans, Undo restores both', () async {
      final id = await addExpense();
      await store.splitTransaction(id, const [
        SplitPart('Asha', 300),
        SplitPart('Binod', 300),
      ]);
      final done = await store.deleteTransactionWithSplits(id, deleteLoans: true);
      expect(done, isNotNull);
      expect(store.transactions.any((t) => t.id == id), isFalse);
      expect(store.loans, isEmpty);
      await store.restoreSplitDeletion(done!);
      expect(store.transactions.any((t) => t.id == id), isTrue);
      expect(store.splitsOf(id), hasLength(2));
      final stored = await backend.loadDomain();
      expect(stored.loans.where((l) => l.splitOf == id), hasLength(2));
    });

    test('delete keeping loans unlinks them; Undo relinks', () async {
      final id = await addExpense();
      await store.splitTransaction(id, const [SplitPart('Asha', 300)]);
      final done = await store.deleteTransactionWithSplits(id, deleteLoans: false);
      expect(store.loans.single.person, 'Asha');
      expect(store.loans.single.splitOf, isNull);
      await store.restoreSplitDeletion(done!);
      expect(store.splitsOf(id).single.person, 'Asha');
    });

    test('snapshot JSON and sync v2 carry splitOf; old peers read null', () async {
      final id = await addExpense();
      await store.splitTransaction(id, const [SplitPart('Asha', 300)]);

      // Backup / snapshot JSON.
      final snap = Snapshot.decode(store.exportJson());
      expect(snap.loans.single.splitOf, id);

      // Sync v2 into a fresh phone.
      final other = DriftDomainStore(AppDb(NativeDatabase.memory()));
      final b = ExpenseStore(domainOverride: other);
      await b.load();
      b.deviceId = 'laptop';
      await b.importSnapshotV2(store.exportSnapshotV2());
      expect(b.loans.single.splitOf, id);
      await other.close();

      // A record from a peer that predates the field.
      final map = jsonDecode(store.exportSnapshotV2()) as Map<String, dynamic>;
      for (final r in (map['records'] as List).cast<Map<String, dynamic>>()) {
        if (r['t'] == 'loan') {
          (r['d'] as Map<String, dynamic>).remove('splitOf');
        }
      }
      final third = DriftDomainStore(AppDb(NativeDatabase.memory()));
      final c = ExpenseStore(domainOverride: third);
      await c.load();
      c.deviceId = 'old';
      await c.importSnapshotV2(jsonEncode(map));
      expect(c.loans.single.splitOf, isNull);
      expect(c.loans.single.person, 'Asha');
      await third.close();
    });
  });
}
