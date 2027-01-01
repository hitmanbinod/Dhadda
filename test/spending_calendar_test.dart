// The Insights calendar card on screen: when it shows, the selected day's
// lines, where their taps go, masked amounts, BS mode and large text.
import 'package:expense/app_dates.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/bill_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/widgets/spending_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

/// The pinned day: Tuesday 15 December 2026.
DateTime _now() => kToday;

Future<ExpenseStore> _store(
  WidgetTester tester, {
  Size size = const Size(412, 2400),
}) async {
  final store = await planStore(tester, size: size);
  await tester.runAsync(
    () => store.setInsightLayout([
      for (final s in defaultInsightLayout())
        s.copyWith(visible: s.card == InsightCard.calendar),
    ]),
  );
  return store;
}

Future<void> _add(
  WidgetTester tester,
  ExpenseStore store,
  DateTime date,
  double amount, {
  String note = 'Tea',
  String type = 'expense',
  String categoryId = 'food',
  String mode = 'cash',
  String ledgerId = kPersonalLedgerId,
}) async {
  await tester.runAsync(
    () => store.addTransaction(
      type: type,
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note,
      mode: mode,
      ledgerId: ledgerId,
    ),
  );
}

Future<void> _show(
  WidgetTester tester,
  ExpenseStore store, {
  void Function(InsightFilters, DateTime)? onOpenDay,
  double textScale = 1,
  bool reduceMotion = false,
}) async {
  await tester.pumpWidget(
    planApp(
      store,
      textScale: textScale,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: Scaffold(
            body: InsightsScreen(now: _now, onOpenDay: onOpenDay),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _day(int d) => find.byKey(Key('calendar-day-$d'));
final _card = find.byType(SpendingCalendar);
final _spentLine = find.byKey(const Key('calendar-line-spent'));
final _noneLine = find.byKey(const Key('calendar-line-none'));

Finder _in(Finder of, String text) =>
    find.descendant(of: of, matching: find.text(text, findRichText: true));

Offset _ring(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(const Key('calendar-selection')));

Future<void> _tapDay(WidgetTester tester, int d) async {
  await tester.tap(_day(d));
  await tester.pumpAndSettle();
}

/// Opens the pill reading [pill] and picks [value] from its menu.
Future<void> _pick(WidgetTester tester, String pill, String value) async {
  final chip = find.descendant(
    of: find.byKey(const Key('insights-pills')),
    matching: find.text(pill),
  );
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip);
  await tester.pumpAndSettle();
  await tester.tap(find.text(value).last);
  await tester.pumpAndSettle();
}

Future<void> _period(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byKey(const Key('insights-period')),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows for a one-month period with expenses only', (
    tester,
  ) async {
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 12, 4, 9), 300);
    await _add(tester, store, DateTime(2026, 11, 4, 9), 300);
    await _show(tester, store);
    expect(_card, findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('December'), findsOneWidget);
    // Nothing is due: no legend.
    expect(find.textContaining('Bill due'), findsNothing);

    for (final long in ['3 months', '6 months', 'Year']) {
      await _period(tester, long);
      expect(_card, findsNothing, reason: long);
    }
    await _period(tester, 'Month');
    expect(_card, findsOneWidget);

    await _pick(tester, 'Type', 'Income');
    expect(_card, findsNothing);
    await _pick(tester, 'Income', 'Expense');
    expect(_card, findsOneWidget);

    await _pick(tester, 'Range', 'Last month');
    expect(find.text('November'), findsOneWidget);
    // Not inside the period: the last day with spending.
    expect(_in(_spentLine, 'Nov 4 · Wed'), findsOneWidget);
  });

  testWidgets('hidden with nothing spent and no bill due', (tester) async {
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 11, 4, 9), 300);
    await _add(tester, store, DateTime(2026, 12, 4, 9), 9000, type: 'income');
    await _show(tester, store);
    expect(_card, findsNothing);

    await addBill(tester, store, 'Water', '2026-12-28');
    await tester.pumpAndSettle();
    expect(_card, findsOneWidget);
    expect(find.byKey(const Key('calendar-due-28')), findsOneWidget);
    expect(find.text('Bill due Dec 28 · Mon'), findsOneWidget);
    // Where a bar would begin, clear of the number.
    final face = tester.getRect(find.byKey(const Key('calendar-face-28')));
    final dot = tester.getRect(find.byKey(const Key('calendar-due-28')));
    expect(dot.center.dx, moreOrLessEquals(face.center.dx, epsilon: 0.01));
    expect(dot.top, greaterThan(face.top));
    expect(
      dot.bottom,
      lessThan(tester.getRect(_in(_day(28), '28')).top),
    );
    // Today, with nothing on it.
    expect(_in(_noneLine, 'Dec 15 · Tue'), findsOneWidget);
    expect(_in(_noneLine, 'No spending'), findsOneWidget);
  });

  testWidgets('selecting a day moves the outline and lines at once', (tester) async {
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 12, 4, 9), 300);
    await _add(tester, store, DateTime(2026, 12, 15, 8), 100);
    await _add(tester, store, DateTime(2026, 12, 15, 9), 40.5);
    await addBill(tester, store, 'Water', '2026-12-04', amount: 1100);
    await _show(tester, store);

    expect(_in(_spentLine, 'Dec 15 · Tue'), findsOneWidget);
    expect(_in(_spentLine, '2 entries'), findsOneWidget);
    expect(_in(_spentLine, 'रू 140.50'), findsOneWidget);

    final from = _ring(tester);
    await tester.tap(_day(4));
    await tester.pump();
    final first = _ring(tester);
    await tester.pumpAndSettle();
    expect(first, isNot(from));
    // No travel across the grid: the first frame is already in place.
    expect(first, _ring(tester));

    expect(_in(_spentLine, '1 entry'), findsOneWidget);
    expect(find.text('Water bill'), findsOneWidget);
    expect(find.text('11 days late'), findsOneWidget);
    expect(find.text('रू 1,100'), findsOneWidget);

    // A future day: selectable, with nothing due.
    await _tapDay(tester, 20);
    expect(_in(_noneLine, 'Dec 20 · Sun'), findsOneWidget);
    expect(_in(_noneLine, 'Nothing due'), findsOneWidget);

    // The pick holds through new data, and starts over with the pills.
    await _add(tester, store, DateTime(2026, 12, 2, 9), 10);
    await tester.pumpAndSettle();
    expect(_in(_noneLine, 'Dec 20 · Sun'), findsOneWidget);
    await _pick(tester, 'Payment', 'Cash');
    expect(_in(_spentLine, 'Dec 15 · Tue'), findsOneWidget);
  });

  testWidgets('reduced motion: the outline jumps', (tester) async {
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 12, 4, 9), 300);
    await _show(tester, store, reduceMotion: true);
    await tester.tap(_day(9));
    await tester.pump();
    await tester.pump();
    final at = _ring(tester);
    await tester.pumpAndSettle();
    expect(_ring(tester), at);
  });

  testWidgets('an unpaid bill on a past day says how late it is', (
    tester,
  ) async {
    final store = await _store(tester);
    await addBill(tester, store, 'Water', '2026-12-12', amount: 1100);
    await _show(tester, store);
    await _tapDay(tester, 12);
    expect(find.text('Water, 3 days late'), findsOneWidget);
    await _add(tester, store, DateTime(2026, 12, 12, 9), 230);
    await tester.pumpAndSettle();
    expect(find.text('3 days late'), findsOneWidget);
    expect(find.text('Due this day'), findsNothing);
  });

  testWidgets('a bill line opens that bill', (tester) async {
    final store = await _store(tester);
    final id = await addBill(tester, store, 'Water', '2026-12-28');
    await _show(tester, store);
    await _tapDay(tester, 28);
    expect(find.text('Water due'), findsOneWidget);
    await tester.tap(find.byKey(Key('calendar-line-bill-$id')));
    await tester.pumpAndSettle();
    expect(tester.widget<BillScreen>(find.byType(BillScreen)).billId, id);
  });

  for (final account in ['Business', 'All accounts']) {
    testWidgets('History lists exactly the day\'s sum: $account', (
      tester,
    ) async {
      final store = await _store(tester);
      Future<void> add(
        String note,
        double amount, {
        DateTime? at,
        String type = 'expense',
        String categoryId = 'food',
        String mode = 'cash',
        String ledgerId = kBusinessLedgerId,
      }) => _add(
        tester,
        store,
        at ?? DateTime(2026, 12, 12, 9),
        amount,
        note: note,
        type: type,
        categoryId: categoryId,
        mode: mode,
        ledgerId: ledgerId,
      );

      await add('first', 100.50);
      // The last instant of the day still belongs to it.
      await add('late', 200, at: DateTime(2026, 12, 12, 23, 59, 59, 900));
      await add('other method', 400, mode: 'bank');
      await add('other category', 800, categoryId: 'travel');
      await add('other book', 1600, ledgerId: kPersonalLedgerId);
      await add('income', 5000, type: 'income');
      await add('next day', 3200, at: DateTime(2026, 12, 13));

      final request = HistoryDayRequest();
      addTearDown(request.dispose);
      await _show(tester, store, onOpenDay: request.openSpendingDay);
      await _pick(tester, 'Personal', account);
      await _pick(tester, 'Category', 'Food & Drinks');
      await _pick(tester, 'Payment', 'Cash');
      await _tapDay(tester, 12);

      final every = account == 'All accounts';
      final total = every ? 'रू 1,900.50' : 'रू 300.50';
      expect(_in(_spentLine, total), findsOneWidget);
      expect(
        _in(_spentLine, every ? '3 entries' : '2 entries'),
        findsOneWidget,
      );

      await tester.tap(_spentLine);
      await tester.pumpAndSettle();
      expect(request.insightStart, DateTime(2026, 12, 12));
      expect(request.insightEnd, DateTime(2026, 12, 13));

      await tester.pumpWidget(
        planApp(
          store,
          home: Scaffold(body: HistoryScreen(dayRequest: request)),
        ),
      );
      await tester.pumpAndSettle();
      for (final shown in ['first', 'late']) {
        expect(find.textContaining(shown), findsWidgets, reason: shown);
      }
      expect(
        find.textContaining('other book'),
        every ? findsWidgets : findsNothing,
      );
      for (final gone in [
        'other method',
        'other category',
        'income',
        'next day',
      ]) {
        expect(find.textContaining(gone), findsNothing, reason: gone);
      }
      expect(find.textContaining(total, findRichText: true), findsWidgets);
      // The date chip names the day, not the month.
      expect(find.text('12 Dec'), findsOneWidget);
      expect(find.text('This month'), findsNothing);

      if (every) {
        // The chip says so, and Clear goes back to Home's account.
        expect(find.text('All accounts'), findsOneWidget);
        await tester.tap(find.textContaining('Clear'));
        await tester.pumpAndSettle();
        expect(find.text('All accounts'), findsNothing);
      }
    });
  }

  testWidgets('hidden amounts are masked and left out of labels', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 12, 15, 9), 540);
    await addBill(tester, store, 'Water', '2026-12-15', amount: 1100);
    await _show(tester, store);
    expect(
      tester.getSemantics(_day(15)),
      matchesSemantics(
        label: 'Dec 15 · Tue, रू 540, bill due',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );

    await tester.runAsync(() => store.setHideBalance(true));
    await tester.pumpAndSettle();
    expect(find.textContaining('540', findRichText: true), findsNothing);
    expect(find.textContaining('1,100', findRichText: true), findsNothing);
    expect(
      find.descendant(
        of: _card,
        matching: find.textContaining('••••', findRichText: true),
      ),
      findsNWidgets(2),
    );
    expect(tester.getSemantics(_day(15)).label, 'Dec 15 · Tue, bill due');
    // The bar stays.
    expect(
      tester.getSize(find.byKey(const Key('calendar-bar-15'))).height,
      40,
    );
    handle.dispose();
  });

  testWidgets('BS mode: the BS month, with the AD day under each number', (
    tester,
  ) async {
    final store = await _store(tester);
    await tester.runAsync(() => store.setCalendarSystem('bs'));
    // 20 December is 5 Poush; 15 December is 29 Mangsir.
    await _add(tester, store, DateTime(2026, 12, 20, 9), 300);
    await _add(tester, store, DateTime(2026, 12, 15, 9), 70);
    await tester.runAsync(() async => setAppCalendar('bs'));
    // Today is in Mangsir, its last day: "Month" is Mangsir here.
    await _show(tester, store);
    expect(find.text('Mangsir'), findsOneWidget);
    expect(_day(29), findsOneWidget);
    expect(_day(30), findsNothing);
    expect(_in(_spentLine, 'Mangsir 29 · Tue'), findsOneWidget);
    // 29 Mangsir with 15 December under it.
    expect(_in(_day(29), '15'), findsOneWidget);
  });

  testWidgets('no overflow at 360dp and 2x text', (tester) async {
    final store = await _store(tester, size: const Size(360, 2400));
    await _add(tester, store, DateTime(2026, 12, 15, 9), 1234567.89);
    await addBill(
      tester,
      store,
      'A very long bill name that wraps',
      '2026-12-15',
      amount: 9999999,
    );
    await _show(tester, store, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(_card, findsOneWidget);
    final card = tester.getRect(_card);
    for (final d in [1, 6, 15, 31]) {
      final r = tester.getRect(_day(d));
      expect(r.left, greaterThanOrEqualTo(card.left - 0.1));
      expect(r.right, lessThanOrEqualTo(card.right + 0.1));
      expect(r.height, 72);
    }
  });

  testWidgets('day cells are labelled targets of 44dp and more', (tester) async {
    final handle = tester.ensureSemantics();
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 12, 4, 9), 300);
    await _show(tester, store);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('a custom range mutes the rest of the month', (tester) async {
    final store = await _store(tester);
    await _add(tester, store, DateTime(2026, 12, 2, 9), 900);
    await _add(tester, store, DateTime(2026, 12, 6, 9), 100);
    await _show(tester, store);
    await _pick(tester, 'Range', 'Custom range');
    // The dialog opens on today's month; go back to December, pick 5-10.
    final now = DateTime.now();
    final back = (now.year - 2026) * 12 + now.month - 12;
    for (var i = 0; i < back; i++) {
      await tester.tap(find.byIcon(AppIcons.chevronLeft).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('5').last);
    await tester.tap(find.text('10').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(_day(5), findsOneWidget);
    expect(_day(2), findsNothing);
    expect(_day(11), findsNothing);
    expect(find.byKey(const Key('calendar-face-2')), findsOneWidget);
    expect(find.byKey(const Key('calendar-bar-2')), findsNothing);
    expect(find.byKey(const Key('calendar-bar-6')), findsOneWidget);
  });

  testWidgets('a saved layout without the card shows it after Cash flow', (
    tester,
  ) async {
    final store = await planStore(tester, size: const Size(412, 2400));
    await _add(tester, store, DateTime(2026, 12, 4, 9), 300);
    await tester.runAsync(
      () => store.setInsightLayout(
        decodeInsightLayout(
          '[{"id":"summary","visible":true},{"id":"cashFlow","visible":true},'
          '{"id":"whereItWent","visible":true}]',
        ),
      ),
    );
    await _show(tester, store);
    final flow = tester.getTopLeft(find.text('Cash flow')).dy;
    final calendar = tester.getTopLeft(find.text('Calendar')).dy;
    final where = tester.getTopLeft(find.text('Where it went')).dy;
    expect(calendar, greaterThan(flow));
    expect(where, greaterThan(calendar));
    expect(store.insightReportSections, isNot(contains('calendar')));
  });
}
