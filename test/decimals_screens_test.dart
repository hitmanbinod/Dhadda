import 'package:expense/format.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/file_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/rolling_amount.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Decimals end to end: typing, storing, showing, editing, loans, splits,
/// exports and the rolling amount.
void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Widget shell(ExpenseStore store, Widget child) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: child),
        ),
      );

  Future<void> save(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('add-save')),
        matching: find.byType(FilledButton),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  Future<void> typeKeys(WidgetTester tester, String keys) async {
    var text = tester
        .widget<TextField>(find.byKey(const Key('amount-input')))
        .controller!
        .text;
    for (final ch in keys.split('')) {
      text += ch;
      await tester.enterText(find.byKey(const Key('amount-input')), text);
      await tester.pump();
      text = tester
          .widget<TextField>(find.byKey(const Key('amount-input')))
          .controller!
          .text;
    }
    await tester.pumpAndSettle();
  }

  group('Add screen', () {
    testWidgets('type 99.50, save: stored 99.5, shown 99.50, edit prefills', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final store = await freshStore();
      await tester.pumpWidget(shell(store, AddScreen(onSaved: () {})));
      await tester.pumpAndSettle();
      await typeKeys(tester, '99.5');
      expect(
        tester.widget<Text>(find.byKey(const Key('amount-value'))).data,
        '99.5',
      );
      await typeKeys(tester, '0');
      expect(
        tester.widget<Text>(find.byKey(const Key('amount-value'))).data,
        '99.50',
      );
      await tester.tap(find.text(store.categories.first.name).first);
      await tester.pumpAndSettle();
      await save(tester);
      final txn = store.transactions.single;
      expect(txn.amount, 99.5);
      expect(money(txn.amount), 'रू 99.50');

      // Edit: the box is prefilled and saving unchanged keeps the value.
      await tester.pumpWidget(
        shell(
          store,
          AddScreen(key: const ValueKey('edit'), onSaved: () {}, txn: txn),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('amount-value'))).data,
        '99.50',
      );
    });

    testWidgets('an unchanged edit keeps an off-grid stored amount exactly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final store = await freshStore();
      await store.addTransaction(
        type: 'expense',
        amount: 12.345,
        categoryId: store.categories.first.id,
        date: DateTime(2026, 11, 20),
      );
      final txn = store.transactions.single;
      await tester.pumpWidget(
        shell(store, AddScreen(onSaved: () {}, txn: txn)),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('add-save')),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(store.transactions.single.amount, 12.345);
    });
  });

  group('loans settle at paisa precision', () {
    test('33.33 + 33.33 + 33.34 against 100', () async {
      final store = await freshStore();
      await store.addLoan(person: 'Sita', amount: 100, date: DateTime.now());
      final id = store.loans.single.id;
      for (final v in [33.33, 33.33]) {
        await store.addRepayment(id, v, DateTime.now(), '');
      }
      expect(store.loans.single.settled, isFalse);
      expect(store.loans.single.pending, 33.34);
      await store.addRepayment(id, 33.34, DateTime.now(), '');
      expect(store.loans.single.pending, 0);
      expect(store.loans.single.settled, isTrue);
      expect(store.pendingLoansTotal, 0);
    });
    test('0.1 + 0.2 repaid against 0.3 is settled', () async {
      final store = await freshStore();
      await store.addLoan(person: 'Ram', amount: 0.3, date: DateTime.now());
      final id = store.loans.single.id;
      await store.addRepayment(id, 0.1, DateTime.now(), '');
      await store.addRepayment(id, 0.2, DateTime.now(), '');
      expect(store.loans.single.settled, isTrue);
    });
  });

  group('splits add up exactly', () {
    test('equal split of 100 between three', () {
      final s = splitEqually(100, ['a', 'b', 'c'], 'b');
      expect(sumMoney(s.values), 100);
      expect(s['b'], 33.34);
      expect(s['a'], 33.33);
    });
    test('equal split of 0.10 between three', () {
      final s = splitEqually(0.10, ['a', 'b', 'c'], 'a');
      expect(sumMoney(s.values), 0.10);
    });
    test('percent split adds to the total, deterministic', () {
      final s = splitByPercent(100, {'a': 33.33, 'b': 33.33, 'c': 33.34}, 'a');
      expect(sumMoney(s.values), 100);
      expect(s['a'], 33.33);
      expect(s['c'], 33.34);
      final t = splitByPercent(
        100,
        {'a': 100 / 3, 'b': 100 / 3, 'c': 100 / 3},
        'b',
      );
      expect(sumMoney(t.values), 100);
      expect(t['b'], 33.34);
    });
    test('shares split adds to the total', () {
      final s = splitByShares(100, {'a': 1, 'b': 1, 'c': 1}, 'a');
      expect(sumMoney(s.values), 100);
    });
    test('splitMoney gives leftover paisa to the first shares', () {
      expect(splitMoney(100, 3), [33.34, 33.33, 33.33]);
      expect(sumMoney(splitMoney(0.07, 4)), 0.07);
    });
    test('group balances settle exactly', () async {
      final store = await freshStore();
      final id = await store.addGroup('Trip', memberNames: ['A', 'B']);
      final g = store.groups.firstWhere((x) => x.id == id);
      final ids = g.members.map((m) => m.id).toList();
      await store.addGroupExpense(
        groupId: id,
        title: 'Dinner',
        total: 100,
        paidByMemberId: ids.first,
        splitMethod: kSplitEqual,
        shares: [
          for (final e in splitEqually(100, ids, ids.first).entries)
            GroupShare(id: '', memberId: e.key, amount: e.value),
        ],
        categoryId: '',
        date: DateTime.now(),
      );
      final g2 = store.groups.firstWhere((x) => x.id == id);
      final transfers = simplifyDebts(groupBalances(g2));
      expect(transfers.length, 2);
      for (final t in transfers) {
        await store.addGroupSettlement(
          groupId: id,
          fromMemberId: t.from,
          toMemberId: t.to,
          amount: t.amount,
          note: '',
          date: DateTime.now(),
        );
      }
      expect(groupIsSettled(store.groups.firstWhere((x) => x.id == id)), isTrue);
    });
  });

  test('CSV writes whole amounts plain and others with two decimals', () async {
    final store = await freshStore();
    for (final a in [10.0, 99.5, 0.05]) {
      await store.addTransaction(
        type: 'expense',
        amount: a,
        categoryId: 'food',
        date: DateTime(2026, 11, 20),
      );
    }
    final lines = FileSync.buildCsv(
      (id) => 'Food',
      store.transactions,
    ).trim().split('\n');
    final amounts = lines.skip(1).map((l) => l.split(',')[2]).toSet();
    expect(amounts, {'10', '99.50', '0.05'});
  });

  group('RollingAmount', () {
    Widget host(double v) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: RollingAmount(
            value: v,
            digitsStyle: const TextStyle(fontSize: 24),
          ),
        ),
      ),
    );
    String text(WidgetTester tester) => tester
        .widgetList<RichText>(find.byType(RichText))
        .map((r) => r.text.toPlainText())
        .join();

    testWidgets('whole to decimal and back rolls and rests correctly', (
      tester,
    ) async {
      await tester.pumpWidget(host(900));
      expect(text(tester), 'रू 900');
      await tester.pumpWidget(host(900.5));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(text(tester), 'रू 900.50');
      await tester.pumpWidget(host(1234.56));
      await tester.pumpAndSettle();
      expect(text(tester), 'रू 1,234.56');
      await tester.pumpWidget(host(1235));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(text(tester), 'रू 1,235');
    });
  });
}
