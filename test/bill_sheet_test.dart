import 'package:expense/app_dates.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/widgets/bill_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    ExpenseStore store, {
    Bill? bill,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      planApp(
        store,
        textScale: textScale,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showBillSheet(context, store, bill: bill, today: kToday),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('bill-save')));
    await settle(tester);
  }

  bool enabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const Key('bill-save')))
          .onPressed !=
      null;

  testWidgets('Create waits for a name and an amount above 0', (tester) async {
    final store = await planStore(tester);
    await open(tester, store);
    expect(find.text('New bill'), findsOneWidget);
    expect(enabled(tester), isFalse);
    await tester.enterText(find.byKey(const Key('bill-name')), 'Internet');
    await tester.pump();
    expect(enabled(tester), isFalse);
    await tester.enterText(find.byKey(const Key('amount-input')), '0');
    await tester.pump();
    expect(enabled(tester), isFalse);
    await tester.enterText(find.byKey(const Key('amount-input')), '1000+500');
    await tester.pump();
    expect(enabled(tester), isTrue);
    await save(tester);
    expect(store.bills.single.amount, 1500);
  });

  testWidgets('AD: a new bill is due today, anchored in AD', (tester) async {
    final store = await planStore(tester);
    await open(tester, store);
    expect(
      find.text(
        'On the 15th of every month. Shorter months use their last day.',
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('bill-name')), 'Internet');
    await tester.enterText(find.byKey(const Key('amount-input')), '1500');
    await tester.pump();
    await save(tester);
    final bill = store.bills.single;
    expect((bill.cal, bill.anchor), ('ad', '2026-12-15'));
    expect((bill.repeat, bill.remindDays, bill.remindMinute), ('month', 1, 540));
    expect(bill.categoryId, 'bills');
  });

  testWidgets('BS: the anchor is stored as a BS date', (tester) async {
    final store = await planStore(tester);
    setAppCalendar('bs');
    await open(tester, store);
    expect(
      find.text(
        'On the 29th of every BS month. Months with fewer days use their '
        'last day.',
      ),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('bill-name')), 'भाडा');
    await tester.enterText(find.byKey(const Key('amount-input')), '12000');
    await tester.pump();
    await save(tester);
    final bill = store.bills.single;
    expect((bill.cal, bill.anchor), ('bs', '2083-08-29'));
  });

  testWidgets('editing keeps the calendar and anchor after a calendar switch', (
    tester,
  ) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Rent', '2083-05-32', cal: 'bs');
    final before = store.bills.single;
    await open(tester, store, bill: before);
    expect(find.text('Edit bill'), findsOneWidget);
    expect(find.textContaining('32nd of every BS month'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bill-name')), 'House rent');
    await tester.pump();
    await save(tester);
    final after = store.bills.single;
    expect(after.name, 'House rent');
    expect((after.cal, after.anchor), ('bs', '2083-05-32'));
    expect(after.amount, before.amount);
  });

  testWidgets('repeat and reminder come from their menus', (tester) async {
    final store = await planStore(tester);
    await open(tester, store);
    await tester.tap(find.byKey(const Key('bill-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(find.text('Every Tuesday.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bill-remind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bill-name')), 'Milk');
    await tester.enterText(find.byKey(const Key('amount-input')), '200');
    await tester.pump();
    await save(tester);
    expect(
      (store.bills.single.repeat, store.bills.single.remindDays),
      ('week', -1),
    );
  });

  testWidgets('Delete sits on the title row and can be undone', (tester) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-16');
    await open(tester, store, bill: store.bills.single);
    await tester.tap(find.byKey(const Key('form-sheet-delete')));
    await settle(tester);
    expect(store.bills, isEmpty);
    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.bills.single.name, 'Internet');
  });

  testWidgets('targets and labels, and 2x text on a 360dp phone', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final store = await planStore(tester, size: const Size(360, 1400));
    await open(tester, store);
    // Each control of the sheet's own. (The shared text field's semantic box
    // is its 20dp text line on every sheet, so the whole-screen tap target
    // guideline cannot be used on a sheet this tall.)
    for (final key in const [
      ValueKey('bill-kind-electricity'),
      ValueKey('bill-kind-water'),
      ValueKey('bill-kind-other'),
      ValueKey('bill-varies'),
      ValueKey('bill-category'),
      ValueKey('bill-ledger'),
      ValueKey('bill-payment'),
      ValueKey('bill-repeat'),
      ValueKey('bill-due'),
      ValueKey('bill-ends'),
      ValueKey('bill-remind'),
      ValueKey('bill-time'),
      ValueKey('bill-save'),
    ]) {
      expect(
        tester.getSize(find.byKey(key)).height,
        greaterThanOrEqualTo(48),
        reason: key.value,
      );
    }
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    Navigator.of(tester.element(find.byType(BillSheet))).pop();
    await tester.pumpAndSettle();
    await open(tester, store, textScale: 2);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
