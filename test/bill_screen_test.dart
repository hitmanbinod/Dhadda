// The bill page: what it shows, paying early, skipping and its history.
import 'package:expense/theme/app_icons.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/bill_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await settle(tester);
}

Finder _key(String key) => find.byKey(Key(key));

Future<void> _open(
  WidgetTester tester,
  ExpenseStore store,
  String id, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) async {
  await tester.pumpWidget(
    planApp(
      store,
      brightness: brightness,
      textScale: textScale,
      home: BillScreen(billId: id, now: () => kToday),
    ),
  );
  await settle(tester);
}

void main() {
  testWidgets('head, Skip and the facts that are set', (tester) async {
    final store = await planStore(tester);
    final id = await addBill(tester, store, 'Internet', '2026-12-18');
    await _open(tester, store, id);

    expect(find.text('Due Dec 18 · in 3 days'), findsOneWidget);
    expect(find.text('Pay'), findsOneWidget);
    expect(find.text('Skip this time'), findsOneWidget);
    for (final label in const ['Repeats', 'Reminder', 'Paid from']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Bank · Personal'), findsOneWidget);
    for (final label in const ['Category', 'Ends', 'Note']) {
      expect(find.text(label), findsNothing, reason: label);
    }

    await tester.runAsync(
      () => store.updateBill(
        store.bills.single.copyWith(note: 'Flat 2', endCount: 3),
      ),
    );
    await settle(tester);
    expect(find.text('Ends'), findsOneWidget);
    expect(find.text('After 3 payments'), findsOneWidget);
    expect(find.text('Flat 2'), findsOneWidget);
  });

  testWidgets('an upcoming bill: Pay early says which cycle', (tester) async {
    final store = await planStore(tester);
    final id = await addBill(tester, store, 'Internet', '2027-01-07');
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    // Upcoming rows have no Pay.
    expect(_key('bill-row-pay'), findsNothing);
    await _tap(tester, find.text('Internet'));
    expect(find.text('Pay early'), findsOneWidget);
    await _tap(tester, _key('bill-pay'));
    expect(find.text('This pays the Jan 7 bill early.'), findsOneWidget);
    await _tap(tester, _key('pay-save'));
    expect(store.transactions.single.billDue, '2027-01-07');
    expect(store.transactions.single.billId, id);
    // The page moves on to the next cycle and lists this one.
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.textContaining('Feb 7'), findsOneWidget);
    expect(find.byType(BillScreen), findsOneWidget);
    expect(find.byType(PlanScreen), findsNothing);
  });

  testWidgets('skip, history swipe and deletion', (tester) async {
    final store = await planStore(tester);
    final id = await addBill(tester, store, 'Internet', '2026-12-16');
    await _open(tester, store, id);

    await _tap(tester, _key('bill-skip'));
    expect(store.bills.single.skips, ['2026-12-16']);
    expect(find.text('Skipped'), findsOneWidget);
    await tester.drag(find.text('Skipped'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await _tap(tester, find.byIcon(drawnIcon(Icons.delete_outline)).last);
    expect(store.bills.single.skips, isEmpty);

    await tester.runAsync(() => store.deleteBill(id));
    await settle(tester);
    expect(find.text('Internet'), findsNothing);
  });

  testWidgets('a new bill keeps its repeat and end', (tester) async {
    final store = await planStore(tester);
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    await _tap(tester, _key('plan-add'));
    await tester.enterText(_key('bill-name'), 'Internet');
    await tester.enterText(_key('amount-input'), '1200');
    await tester.pumpAndSettle();

    await _tap(tester, _key('bill-repeat'));
    await _tap(tester, find.text('Custom…'));
    await tester.enterText(_key('bill-number'), '2');
    await _tap(tester, _key('bill-number-done'));
    await _tap(tester, _key('bill-more'));
    await _tap(tester, _key('bill-ends'));
    await _tap(tester, find.text('After a number of payments'));
    await tester.enterText(_key('bill-number'), '3');
    await _tap(tester, _key('bill-number-done'));
    await _tap(tester, _key('bill-save'));

    final Bill bill = store.bills.single;
    expect((bill.repeat, bill.every, bill.endCount), ('month', 2, 3));
  });

  for (final brightness in Brightness.values) {
    testWidgets('bill page targets, labels and contrast ($brightness)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final store = await planStore(tester);
      final id = await addBill(tester, store, 'Internet', '2026-12-16');
      await tester.runAsync(
        () => store.payBill(id, DateTime(2026, 11, 16), amount: 1100),
      );
      await _open(tester, store, id, brightness: brightness);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }

  testWidgets('2x text on a 360dp phone: page and Pay sheet', (tester) async {
    final store = await planStore(tester, size: const Size(360, 740));
    final id = await addBill(tester, store, 'Internet', '2026-12-16');
    await _open(tester, store, id, textScale: 2);
    expect(tester.takeException(), isNull);
    await _tap(tester, _key('bill-pay'));
    expect(find.text('Pay Internet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
