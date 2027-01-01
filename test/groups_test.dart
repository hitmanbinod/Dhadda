// Part 2 — phone-local groups: split maths, balances, backup round-trip and
// the guarded v8 -> v9 schema upgrade. VM-only for the SQLite case.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/domain_store.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/money_math.dart';
import 'package:expense/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

const _you = kYouMemberId;

Group _group() => Group(
  id: 'g1',
  name: 'Trip',
  createdAt: 1000,
  members: const [
    GroupMember(id: _you, name: kYouMemberName),
    GroupMember(id: 'm2', name: 'Ana'),
    GroupMember(id: 'm3', name: 'Bikash'),
  ],
);

void main() {
  group('equal splits', () {
    test('remainder goes to the payer first and shares sum to the total', () {
      final shares = splitEqually(10.0, [_you, 'm2', 'm3'], _you);
      expect(shares[_you], 3.34);
      expect(shares['m2'], 3.33);
      expect(shares['m3'], 3.33);
      expect(shares.values.fold<double>(0.0, (a, b) => a + b), 10.0);
    });

    test('a non-payer is first in the list but the payer still gets the paisa',
        () {
      final shares = splitEqually(100.01, ['m2', 'm3', _you, 'm4'], _you);
      expect(shares.values.fold<double>(0.0, (a, b) => a + b), 100.01);
      expect(shares[_you]! > shares['m2']!, isTrue);
    });

    test('empty member list is safe', () {
      expect(splitEqually(50, const [], _you), isEmpty);
    });
  });

  group('balances', () {
    test('payer is owed everyone else\'s shares; settlements reduce it', () {
      final expense = GroupExpense(
        id: 'e1',
        title: 'Dinner',
        total: 30,
        paidByMemberId: _you,
        splitMethod: kSplitEqual,
        createdAt: 1001,
        shares: const [
          GroupShare(id: 's1', memberId: _you, amount: 10),
          GroupShare(id: 's2', memberId: 'm2', amount: 10),
          GroupShare(id: 's3', memberId: 'm3', amount: 10),
        ],
      );
      var g = _group().copyWith(expenses: [expense]);
      var balances = groupBalances(g);
      expect(balances[_you], 20.0);
      expect(balances['m2'], -10.0);

      g = g.copyWith(
        settlements: const [
          GroupSettlement(
            id: 'set1',
            fromMemberId: 'm2',
            toMemberId: _you,
            amount: 10,
            createdAt: 1002,
          ),
        ],
      );
      balances = groupBalances(g);
      expect(balances['m2'], 0.0);
      expect(balances[_you], 10.0);
      expect(groupsOwedToYou([g]), 10.0);
      expect(groupsYouOwe([g]), 0.0);
    });

    test('debts simplify to the fewest transfers', () {
      final transfers = simplifyDebts({
        _you: 20.0,
        'm2': -10.0,
        'm3': -10.0,
      });
      expect(transfers.length, 2);
      expect(
        transfers.map((t) => '${t.from}->${t.to}:${t.amount}').toSet(),
        {'m2->$_you:10.0', 'm3->$_you:10.0'},
      );
    });

    test('a payment changes only the transfer it was for', () {
      final random = Random(7);
      Map<String, double> plan(Map<String, double> balances) => {
        for (final t in simplifyDebts(balances))
          '${t.from}->${t.to}': t.amount,
      };
      for (var round = 0; round < 300; round++) {
        final n = 2 + random.nextInt(8);
        final paisa = [for (var i = 0; i < n - 1; i++) random.nextInt(200001) - 100000];
        paisa.add(-paisa.fold(0, (a, b) => a + b));
        final balances = {
          for (final (i, p) in paisa.indexed) 'm$i': roundMoney(p / 100),
        };
        final transfers = simplifyDebts(balances);
        expect(transfers.length, lessThan(n));
        if (transfers.isEmpty) continue;
        final t = transfers[random.nextInt(transfers.length)];
        final part = roundMoney(t.amount * random.nextDouble());
        if (part < 0.02 || t.amount - part < 0.02) continue;
        final before = plan(balances);
        balances[t.from] = roundMoney(balances[t.from]! + part);
        balances[t.to] = roundMoney(balances[t.to]! - part);
        before['${t.from}->${t.to}'] = roundMoney(t.amount - part);
        expect(plan(balances), before);
      }
    });

    test('a settled group reports no transfers', () {
      final g = _group().copyWith(
        expenses: [
          GroupExpense(
            id: 'e1',
            title: 'Tea',
            total: 3,
            paidByMemberId: _you,
            splitMethod: kSplitEqual,
            createdAt: 1001,
            shares: [
              GroupShare(id: 's1', memberId: _you, amount: 1),
              GroupShare(id: 's2', memberId: 'm2', amount: 1),
              GroupShare(id: 's3', memberId: 'm3', amount: 1),
            ],
          ),
        ],
        settlements: [
          GroupSettlement(
            id: 'set1',
            fromMemberId: 'm2',
            toMemberId: _you,
            amount: 1,
            createdAt: 1002,
          ),
          GroupSettlement(
            id: 'set2',
            fromMemberId: 'm3',
            toMemberId: _you,
            amount: 1,
            createdAt: 1003,
          ),
        ],
      );
      expect(groupIsSettled(g), isTrue);
      expect(simplifyDebts(groupBalances(g)), isEmpty);
    });
  });

  group('backup format', () {
    test('groups survive a snapshot round-trip', () {
      final snap = Snapshot(
        version: kSnapshotVersion,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
        deviceId: 'd',
        deviceName: 'phone',
        categories: const [],
        transactions: const [],
        loans: const [],
        projects: const [],
        groups: [
          _group().copyWith(
            expenses: [
              GroupExpense(
                id: 'e1',
                title: 'Dinner',
                total: 30,
                paidByMemberId: _you,
                splitMethod: kSplitEqual,
                createdAt: 1001,
                shares: const [
                  GroupShare(id: 's1', memberId: _you, amount: 10),
                  GroupShare(id: 's2', memberId: 'm2', amount: 10),
                  GroupShare(id: 's3', memberId: 'm3', amount: 10),
                ],
              ),
            ],
          ),
        ],
      );
      final decoded = Snapshot.decode(snap.encode());
      expect(decoded.groups.length, 1);
      expect(decoded.groups.single.members.length, 3);
      expect(decoded.groups.single.expenses.single.shares.length, 3);
    });

    test('old backups without groups still decode', () {
      final old = {
        'version': 1,
        'updatedAt': '2026-01-01T00:00:00.000Z',
        'deviceId': 'd',
        'deviceName': 'phone',
        'categories': [],
        'transactions': [],
        'loans': [],
        'projects': [],
      };
      final decoded = Snapshot.fromJson(old);
      expect(decoded.groups, isEmpty);
      expect(jsonDecode(jsonEncode(decoded.toJson()))['groups'], isEmpty);
    });
  });

  group('boundaries and backup', () {
    Future<ExpenseStore> freshStore() async {
      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await store.load();
      return store;
    }

    test('group expenses never enter expense totals or transaction lists',
        () async {
      final store = await freshStore();
      await store.addTransaction(
        type: 'expense',
        amount: 25,
        categoryId: store.categories.first.id,
        date: DateTime.now(),
        note: 'real expense',
        mode: 'cash',
      );
      final before = store.ledgerTransactions.length;
      final totalBefore = store.ledgerTransactions.fold<double>(
        0.0,
        (sum, t) => sum + t.amount,
      );

      final id = await store.addGroup('Trip', memberNames: ['Ana']);
      await store.addGroupExpense(
        groupId: id,
        title: 'Shared dinner',
        total: 999,
        paidByMemberId: kYouMemberId,
        splitMethod: kSplitEqual,
        shares: const [
          GroupShare(id: 'a', memberId: kYouMemberId, amount: 499.5),
          GroupShare(id: 'b', memberId: 'unused', amount: 499.5),
        ],
      );

      expect(store.ledgerTransactions.length, before);
      expect(
        store.ledgerTransactions.fold<double>(0.0, (sum, t) => sum + t.amount),
        totalBefore,
      );
      expect(store.groups.single.totalExpenses, 999);
    });

    test('backup export/import carries groups and old backups stay readable',
        () async {
      final store = await freshStore();
      final id = await store.addGroup('Trip', memberNames: ['Ana', 'Bikash']);
      await store.addGroupExpense(
        groupId: id,
        title: 'Dinner',
        total: 30,
        paidByMemberId: kYouMemberId,
        splitMethod: kSplitEqual,
        shares: [
          for (final memberId in [kYouMemberId, 'm2', 'm3'])
            GroupShare(id: 's-$memberId', memberId: memberId, amount: 10),
        ],
      );

      final json = store.exportJson();
      expect(jsonDecode(json)['groups'], hasLength(1));

      final restored = await freshStore();
      final message = await restored.importSnapshotString(json, force: true);
      expect(message, isNot('Could not read that file.'));
      expect(restored.groups.length, 1);
      expect(restored.groups.single.members.length, 3);
      expect(restored.groups.single.expenses.single.shares.length, 3);

      final legacy = jsonDecode(json) as Map<String, dynamic>;
      legacy.remove('groups');
      final old = await freshStore();
      await old.importSnapshotString(jsonEncode(legacy), force: true);
      expect(old.groups, isEmpty);
    });
  });

  group('splits by shares', () {
    test('paisa left over goes to the payer first', () {
      final shares = splitByShares(100, {_you: 1, 'm2': 2, 'm3': 0}, _you);
      expect(shares[_you], 33.34);
      expect(shares['m2'], 66.66);
      expect(shares.containsKey('m3'), isFalse);
    });

    test('no shares at all splits nothing', () {
      expect(splitByShares(100, {_you: 0}, _you), isEmpty);
    });
  });

  group('shared summary', () {
    test('names the sender, never "You", and lists what to pay', () {
      final g = _group().copyWith(
        expenses: [
          const GroupExpense(
            id: 'e1',
            title: 'Dinner',
            total: 30,
            paidByMemberId: _you,
            splitMethod: kSplitEqual,
            createdAt: 0,
            shares: [
              GroupShare(id: 's1', memberId: _you, amount: 15),
              GroupShare(id: 's2', memberId: 'm2', amount: 15),
            ],
          ),
        ],
      );
      final text = groupSummaryText(
        g,
        youName: 'Binod',
        format: (v) => 'NPR ${v.toStringAsFixed(0)}',
        date: (d) => '1 Jan',
      );
      expect(text, contains('Ana pays Binod: NPR 15'));
      expect(text, contains('1 Jan, Dinner: NPR 30, paid by Binod'));
      expect(text, isNot(contains('You')));
    });
  });

  group('sqlite persistence', () {
    test('category, share count and payment note round-trip', () async {
      final db = AppDb(NativeDatabase.memory());
      final backend = DriftDomainStore(db);
      final g = _group().copyWith(
        expenses: [
          const GroupExpense(
            id: 'e1',
            title: 'Taxi',
            total: 30,
            paidByMemberId: _you,
            splitMethod: kSplitShares,
            createdAt: 5,
            categoryId: 'travel',
            shares: [
              GroupShare(id: 's1', memberId: _you, amount: 10, weight: 1),
              GroupShare(id: 's2', memberId: 'm2', amount: 20, weight: 2),
            ],
          ),
        ],
        settlements: const [
          GroupSettlement(
            id: 'p1',
            fromMemberId: 'm2',
            toMemberId: _you,
            amount: 20,
            createdAt: 6,
            note: 'eSewa',
          ),
        ],
      );
      await backend.saveGroups([g.copyWith(kind: kGroupTrip)]);
      final loaded = (await backend.loadDomain()).groups.single;
      expect(loaded.kind, kGroupTrip);
      expect(Group.fromJson(loaded.toJson()).kind, kGroupTrip);
      expect(loaded.expenses.single.categoryId, 'travel');
      expect(
        loaded.expenses.single.shares.map((s) => s.weight),
        unorderedEquals([1, 2]),
      );
      expect(loaded.settlements.single.note, 'eSewa');
      // Backups carry the same fields.
      final decoded = Group.fromJson(loaded.toJson());
      expect(decoded.expenses.single.categoryId, 'travel');
      expect(decoded.settlements.single.note, 'eSewa');
      await db.close();
    });

    test('several groups save and reload, each with its own You', () async {
      final db = AppDb(NativeDatabase.memory());
      final backend = DriftDomainStore(db);
      final second = Group(
        id: 'g2',
        name: 'Flat',
        createdAt: 2000,
        members: const [GroupMember(id: _you, name: kYouMemberName)],
      );
      await backend.saveGroups([_group(), second]);
      // A second write replaces the rows without tripping over the first.
      await backend.saveGroups([_group(), second]);
      final groups = (await backend.loadDomain()).groups;
      expect(groups.map((g) => g.id), unorderedEquals(['g1', 'g2']));
      for (final g in groups) {
        expect(g.members.where((m) => m.id == _you), hasLength(1));
      }
      await db.close();
    });
  });

  group('schema upgrade', () {
    test('v10 group rows gain the new columns and keep their data', () async {
      final dir = await Directory.systemTemp.createTemp('dhadda-groups-');
      final file = File('${dir.path}/app.sqlite');
      try {
        final fresh = AppDb(NativeDatabase(file));
        await DriftDomainStore(fresh).saveGroups([
          _group().copyWith(
            expenses: const [
              GroupExpense(
                id: 'e1',
                title: 'Dinner',
                total: 30,
                paidByMemberId: _you,
                splitMethod: kSplitEqual,
                createdAt: 5,
                shares: [GroupShare(id: 's1', memberId: _you, amount: 30)],
              ),
            ],
          ),
        ]);
        await fresh.close();

        final raw = sqlite3.sqlite3.open(file.path);
        raw.execute('ALTER TABLE groups DROP COLUMN kind');
        raw.execute('ALTER TABLE group_expenses DROP COLUMN category_id');
        raw.execute('ALTER TABLE group_expense_shares DROP COLUMN weight');
        raw.execute('ALTER TABLE group_settlements DROP COLUMN note');
        raw.execute('PRAGMA user_version = 10');
        raw.close();

        final upgraded = AppDb(NativeDatabase(file));
        final g = (await DriftDomainStore(upgraded).loadDomain()).groups.single;
        expect(g.kind, '');
        expect(g.expenses.single.title, 'Dinner');
        expect(g.expenses.single.categoryId, '');
        expect(g.expenses.single.shares.single.weight, 0);
        await upgraded.close();
      } finally {
        for (var i = 0; i < 20; i++) {
          try {
            if (await dir.exists()) await dir.delete(recursive: true);
            break;
          } catch (_) {
            await Future.delayed(const Duration(milliseconds: 100));
          }
        }
      }
    });

    test('v8 database upgrades to v9, creating group tables and keeping data',
        () async {
      final dir = await Directory.systemTemp.createTemp('dhadda-groups-');
      final file = File('${dir.path}/app.sqlite');
      try {
        // Fresh v9 database, then remove the new tables and mark it v8.
        final fresh = AppDb(NativeDatabase(file));
        final backend = DriftDomainStore(fresh);
        await backend.replaceAll(
          DomainData(
            categories: [
              Category(
                id: 'c1',
                name: 'Food',
                icon: 0,
                color: 0,
                budget: 0,
              ),
            ],
            transactions: [
              Txn(
                id: 't1',
                type: 'expense',
                amount: 12.5,
                categoryId: 'c1',
                date: 1234,
                note: 'keep me',
                mode: 'cash',
                projectId: '',
              ),
            ],
            loans: const [],
            projects: const [],
          ),
        );
        await fresh.close();

        final raw = sqlite3.sqlite3.open(file.path);
        raw.execute('PRAGMA foreign_keys = OFF');
        for (final table in [
          'group_expense_shares',
          'group_settlements',
          'group_expenses',
          'group_members',
          'groups',
        ]) {
          raw.execute('DROP TABLE IF EXISTS $table');
        }
        raw.execute('PRAGMA user_version = 8');
        raw.close();

        expect(AppDb.dbSchemaVersion, 17);
        final upgraded = AppDb(NativeDatabase(file));
        final data = await DriftDomainStore(upgraded).loadDomain();
        expect(data.transactions.single.note, 'keep me');
        expect(data.transactions.single.amount, 12.5);
        expect(data.categories.single.name, 'Food');
        expect(data.groups, isEmpty);

        final tables = await upgraded
            .customSelect("SELECT name FROM sqlite_master WHERE type='table'")
            .get();
        final names = tables.map((r) => r.read<String>('name')).toSet();
        expect(
          names,
          containsAll([
            'groups',
            'group_members',
            'group_expenses',
            'group_expense_shares',
            'group_settlements',
          ]),
        );
        await upgraded.close();
      } finally {
        for (var i = 0; i < 20; i++) {
          try {
            if (await dir.exists()) await dir.delete(recursive: true);
            break;
          } catch (_) {
            await Future.delayed(const Duration(milliseconds: 100));
          }
        }
      }
    });
  });
}
