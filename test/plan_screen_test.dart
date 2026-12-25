import 'package:expense/app_dates.dart';
import 'package:expense/models.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/widgets/check_circle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

void main() {
  testWidgets('three segments, bills grouped under their headings', (
    tester,
  ) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Top-up', '2026-12-13');
    await addBill(tester, store, 'इन्टरनेट', '2026-12-16');
    await addBill(tester, store, 'Insurance', '2027-01-20', repeat: 'year');
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();

    expect(find.text('Budgets'), findsOneWidget);
    expect(find.text('Bills'), findsOneWidget);
    expect(find.text('Goals'), findsOneWidget);
    expect(find.text('To pay'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('2 days late · Dec 13'), findsOneWidget);
    expect(find.text('Due tomorrow · Dec 16'), findsOneWidget);
    expect(find.text('Jan 20 · Yearly'), findsOneWidget);
    expect(find.text('Left to pay in December'), findsOneWidget);
    expect(find.textContaining('2 bills left'), findsOneWidget);
    // Upcoming has no Pay, and no row has the old empty circle.
    expect(find.byKey(const Key('bill-row-pay')), findsNWidgets(2));
    expect(find.byType(CheckCircle), findsNothing);
    // To pay, late first, above upcoming.
    double top(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(top('To pay'), lessThan(top('Top-up')));
    expect(top('Top-up'), lessThan(top('इन्टरनेट')));
    expect(top('इन्टरनेट'), lessThan(top('Upcoming')));
  });

  testWidgets('a weekly bill lists once under Upcoming', (tester) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Milk', '2027-01-05', repeat: 'week');
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
  });

  testWidgets('BS months head the list by their Nepali name', (tester) async {
    final store = await planStore(tester);
    setAppCalendar('bs');
    await addBill(tester, store, 'Rent', '2083-08-29', cal: 'bs');
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();
    expect(find.text('Left to pay in Mangsir'), findsOneWidget);
    expect(find.textContaining('Due today'), findsOneWidget);
  });

  testWidgets('Pay records once, and Undo takes it back', (tester) async {
    final store = await planStore(tester);
    final id = await addBill(tester, store, 'Internet', '2026-12-16');
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('bill-row-pay')));
    await tester.pumpAndSettle();
    expect(find.text('Pay Internet'), findsOneWidget);
    // Nothing is written until Pay.
    expect(store.transactions, isEmpty);
    await tester.tap(find.byKey(const Key('pay-save')));
    await tester.tap(find.byKey(const Key('pay-save')), warnIfMissed: false);
    await settle(tester);

    final paid = store.transactions.where((t) => t.billId == id).toList();
    expect(paid, hasLength(1));
    expect(paid.single.billDue, '2026-12-16');
    expect(paid.single.note, 'Internet');
    expect(find.text('Internet paid'), findsOneWidget);
    expect(find.text('Paid in December · 1'), findsOneWidget);
    expect(find.textContaining('nothing left'), findsOneWidget);
    // Still reachable, under Upcoming.
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Jan 16 · Monthly'), findsOneWidget);

    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.transactions.where((t) => t.billId == id), isEmpty);
    expect(find.byKey(const Key('bill-row-pay')), findsOneWidget);
  });

  testWidgets(
    'paying a different amount updates the bill amount and Undo restores it',
    (tester) async {
      final store = await planStore(tester);
      final id = await addBill(tester, store, 'Internet', '2026-12-16');
      await tester.pumpWidget(planApp(store));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('bill-row-pay')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount-input')), '1340');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pay-save')));
      await settle(tester);

      expect(store.transactions.single.amount, 1340);
      expect(store.transactions.single.billId, id);
      expect(store.bills.single.amount, 1340);

      await tester.tap(find.byKey(const Key('undo-action')));
      await settle(tester);
      expect(store.transactions, isEmpty);
      expect(store.bills.single.amount, 1500);

      // The next Pay starts from what was paid last.
      await tester.tap(find.byKey(const Key('bill-row-pay')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount-input')), '1600');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pay-save')));
      await settle(tester);
      await tester.tap(find.text('Internet'));
      await settle(tester);
      await tester.tap(find.byKey(const Key('bill-pay')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const Key('amount-input')),
                matching: find.byType(EditableText),
                matchRoot: true,
              ),
            )
            .controller
            .text,
        '1,600',
      );
    },
  );

  testWidgets('paid and finished start closed and open', (tester) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-16');
    await addBill(tester, store, 'Course', '2026-11-01', repeat: 'once');
    await tester.runAsync(
      () => store.payBill(
        store.bills.last.id,
        DateTime(2026, 11, 1),
        date: DateTime(2026, 11, 1),
      ),
    );
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();
    expect(find.text('Finished · 1'), findsOneWidget);
    expect(find.text('Course'), findsNothing);
    await tester.tap(find.byKey(const Key('plan-finished')));
    await tester.pumpAndSettle();
    expect(find.text('Course'), findsOneWidget);

    await tester.tap(find.byKey(const Key('bill-row-pay')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay-save')));
    await settle(tester);
    expect(find.text('Paid Dec 15 · Bank'), findsNothing);
    await tester.tap(find.byKey(const Key('plan-paid')));
    await tester.pumpAndSettle();
    expect(find.text('Paid Dec 15 · Bank'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan-paid')));
    await tester.pumpAndSettle();
    expect(find.text('Paid Dec 15 · Bank'), findsNothing);
  });

  testWidgets('long press: the menu, skip with Undo, delete with Undo', (
    tester,
  ) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-16');
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();

    Future<void> menu() async {
      await tester.longPress(find.text('Internet'));
      await settle(tester);
    }

    await menu();
    for (final label in const [
      'Edit bill',
      'Pay a different amount',
      'Skip this time',
      'Delete',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Skip this time'));
    await settle(tester);
    expect(store.bills.single.skips, ['2026-12-16']);
    expect(find.text('Internet skipped'), findsOneWidget);
    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.bills.single.skips, isEmpty);

    await menu();
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(store.bills, isEmpty);
    expect(find.text('Internet deleted'), findsOneWidget);
    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.bills.single.name, 'Internet');
  });

  testWidgets('a different amount goes through Add and still pays the bill', (
    tester,
  ) async {
    final store = await planStore(tester);
    final id = await addBill(tester, store, 'Electricity', '2026-12-16');
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('Electricity'));
    await settle(tester);
    await tester.tap(find.text('Pay a different amount'));
    await tester.pumpAndSettle();
    expect(find.byType(AddScreen), findsOneWidget);
    expect(find.text('1,500'), findsWidgets);

    await tester.enterText(find.byKey(const Key('amount-input')), '1340');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-save')));
    await settle(tester);
    await settle(tester);

    final entry = store.transactions.single;
    expect(entry.amount, 1340);
    expect(entry.billId, id);
    expect(entry.billDue, '2026-12-16');
    expect(entry.effectiveAccountId, 'acct_bank');
    expect(entry.categoryId, 'bills');
    // A one-off: the bill keeps its amount.
    expect(store.bills.single.amount, 1500);
    expect(find.byType(AddScreen), findsNothing);
    expect(
      isBillPaid(store.bills.single, DateTime(2026, 12, 16), [entry]),
      isTrue,
    );
  });

  testWidgets('empty Bills suggests recurring spends, never adds one', (
    tester,
  ) async {
    final store = await planStore(tester);
    store.transactions = [
      for (var m = 0; m < 5; m++)
        txn(
          'n$m',
          DateTime(2026, 12 - m, 3),
          amount: 1500,
          note: 'Worldlink',
          categoryId: 'bills',
        ),
    ];
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();
    expect(find.text('No bills yet'), findsOneWidget);
    expect(find.text('From your entries'), findsOneWidget);
    expect(find.textContaining('5 of 6 months'), findsOneWidget);
    expect(store.bills, isEmpty);

    await tester.tap(find.byKey(const Key('plan-suggest-Worldlink')));
    await tester.pumpAndSettle();
    expect(find.text('New bill'), findsOneWidget);
    expect(find.text('Worldlink'), findsWidgets);
    await tester.tap(find.byKey(const Key('bill-save')));
    await settle(tester);
    expect(store.bills.single.name, 'Worldlink');
    expect(store.bills.single.amount, 1500);
    // Already paid this month: due a month after the last payment.
    final last = store.transactions
        .where((t) => t.note == 'Worldlink' || t.merchant == 'Worldlink')
        .map((t) => t.dateTime)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final due = parseIsoDay(store.bills.single.anchor)!;
    expect(due.isAfter(last) && !due.isBefore(DateTime(2026, 12, 15)), isTrue);
    expect(due.day, last.day);
  });

  Widget budgets(ExpenseStore store) =>
      planApp(store, home: PlanScreen(now: () => kToday));

  testWidgets('budgets: total, offer of a limit, add through the picker', (
    tester,
  ) async {
    final store = await planStore(tester);
    await tester.runAsync(() => store.setBudget('food', 10000));
    store.transactions = [
      txn('a', DateTime(2026, 12, 3), amount: 2500),
      txn('b', DateTime(2026, 12, 4), amount: 700, categoryId: 'bills'),
    ];
    await tester.pumpWidget(budgets(store));
    await tester.pumpAndSettle();
    expect(find.text('December budgets'), findsOneWidget);
    expect(find.textContaining('spent · 17 days'), findsOneWidget);
    expect(find.text('Set a monthly limit'), findsOneWidget);
    expect(find.text('Categories'), findsOneWidget);
    expect(
      find.textContaining('Other spending, not budgeted'),
      findsOneWidget,
    );

    await tester.tap(find.text('Add budget'));
    await tester.pumpAndSettle();
    expect(find.text('Choose category'), findsOneWidget);
    expect(find.text('Faded ones already have a budget.'), findsOneWidget);
    // A budgeted category cannot be picked again.
    await tester.tap(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();
    expect(find.text('Choose category'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('category-travel')));
    await tester.pumpAndSettle();
    expect(find.text('Travel budget'), findsOneWidget);
    // Nothing to remove yet.
    expect(find.byKey(const Key('form-sheet-delete')), findsNothing);
    await tester.enterText(find.byKey(const Key('amount-input')), '1500');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(store.budgetFor('travel', ledgerId: kPersonalLedgerId), 1500);
  });

  testWidgets('Plan has its own account and never moves Home', (tester) async {
    final store = await planStore(tester);
    await tester.runAsync(store.selectAllAccounts);
    await tester.pumpWidget(budgets(store));
    await settle(tester);

    Future<void> menu() async {
      await tester.tap(find.byKey(const Key('plan-account')));
      await tester.pumpAndSettle();
    }

    await menu();
    expect(find.byKey(const Key('account-all')), findsNothing);
    expect(find.byKey(const Key('account-add')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('account-$kBusinessLedgerId')));
    await settle(tester);
    expect(store.allAccounts, isTrue);

    await tester.tap(find.text('Add budget'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '900');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(store.budgetsIn(kBusinessLedgerId), {'food': 900});
    expect(store.budgetsIn(kPersonalLedgerId), isEmpty);
    expect(store.allAccounts, isTrue);

    // Opened again from All accounts: the last one used here.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(budgets(store));
    await settle(tester);
    expect(find.textContaining('900'), findsWidgets);
  });

  testWidgets('the monthly limit: set, over, removed with Undo', (
    tester,
  ) async {
    final store = await planStore(tester);
    store.transactions = [txn('a', DateTime(2026, 12, 3), amount: 2500)];
    await tester.pumpWidget(budgets(store));
    await tester.pumpAndSettle();
    expect(find.text('No budgets yet'), findsOneWidget);

    await tester.tap(find.text('Set a monthly limit'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly limit'), findsOneWidget);
    expect(find.textContaining('this month · last month'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('amount-input')), '2000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(store.monthlyLimitOf(kPersonalLedgerId), 2000);
    expect(find.text('December limit'), findsOneWidget);
    expect(find.text('over'), findsOneWidget);

    await tester.tap(find.byKey(const Key('plan-limit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-sheet-delete')));
    await settle(tester);
    expect(store.monthlyLimitOf(kPersonalLedgerId), 0);
    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.monthlyLimitOf(kPersonalLedgerId), 2000);
  });

  testWidgets('a budget row opens its sheet and swipes away with Undo', (
    tester,
  ) async {
    final store = await planStore(tester);
    await tester.runAsync(() => store.setBudget('food', 10000));
    await tester.pumpWidget(budgets(store));
    await tester.pumpAndSettle();

    final row = find.byKey(const Key('home-budget-food'));
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.textContaining(' budget'), findsWidgets);
    expect(find.text('Edit category'), findsNothing);
    await tester.tap(find.byKey(const Key('form-sheet-cancel')));
    await tester.pumpAndSettle();
    expect(store.budgetFor('food'), 10000);

    await tester.drag(row, const Offset(-200, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(AppIcons.delete));
    await settle(tester);
    expect(store.budgetFor('food'), 0);
    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.budgetFor('food'), 10000);
  });

  testWidgets('Bills: a new bill joins the shown account, with no popup', (
    tester,
  ) async {
    final store = await planStore(tester);
    await tester.pumpWidget(planApp(store));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('plan-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-$kBusinessLedgerId')));
    await settle(tester);

    await tester.tap(find.byKey(const Key('plan-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bill-name')), 'Rent');
    await tester.enterText(find.byKey(const Key('amount-input')), '900');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill-save')));
    await settle(tester);

    expect(store.bills.single.ledgerId, kBusinessLedgerId);
    expect(store.currentLedgerId, kPersonalLedgerId);
    // The card says it; no snackbar repeats it.
    expect(find.byKey(const Key('plan-late-reminders')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a tapped reminder reuses the open Plan page', (tester) async {
    final store = await planStore(tester);
    final id = await addBill(tester, store, 'Internet', '2026-12-16');
    expect(PlanScreen.showBill(id), isFalse);
    await tester.pumpWidget(
      planApp(store, home: PlanScreen(now: () => kToday)),
    );
    await tester.pumpAndSettle();
    expect(PlanScreen.showBill(id), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(PlanScreen), findsOneWidget);
    expect(find.text('Internet'), findsOneWidget);
    // A bill that is gone just shows Bills.
    expect(PlanScreen.showBill('gone'), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Internet'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('targets, labels and contrast ($brightness)', (tester) async {
      final handle = tester.ensureSemantics();
      final store = await planStore(tester);
      await tester.runAsync(() => store.setBudget('food', 10000));
      await addBill(tester, store, 'Top-up', '2026-12-13', remindDays: 1);
      await addBill(tester, store, 'Internet', '2026-12-16');
      await tester.pumpWidget(planApp(store, brightness: brightness));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Pay Internet'), findsOneWidget);
      for (final segment in const ['Bills', 'Budgets']) {
        await tester.tap(find.text(segment));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      handle.dispose();
    });
  }

  testWidgets('2x text on a 360dp phone does not overflow', (tester) async {
    final store = await planStore(tester, size: const Size(360, 740));
    await tester.runAsync(() => store.setBudget('food', 10000000));
    await addBill(
      tester,
      store,
      'विद्यालय शुल्क र बस भाडा',
      '2026-12-13',
      amount: 12345678.5,
      remindDays: 1,
    );
    await addBill(tester, store, 'Internet', '2027-01-16');
    await tester.pumpWidget(planApp(store, textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
