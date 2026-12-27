// Home's money bar opens: Spent and Income go to History for the month on show,
// Lent out to the loans still owed to the owner. Made-up data only.
import 'package:expense/app_dates.dart';
import 'package:expense/main.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ExpenseStore store;

  Future<void> start(WidgetTester tester, {String calendar = 'ad'}) async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await tester.runAsync(store.load);
    await tester.runAsync(() => store.setCalendarSystem(calendar));
  }

  tearDown(() async => store.setCalendarSystem('ad'));

  Future<void> add(
    WidgetTester tester,
    DateTime date,
    double amount, {
    String type = 'expense',
  }) => tester
      .runAsync(
        () => store.addTransaction(
          type: type,
          amount: amount,
          categoryId: type == 'income' ? 'salary' : 'food',
          date: date,
          note: 'Tea',
        ),
      )
      .then((_) {});

  /// An entry on the first and last second of the period [offset] months
  /// from today's, so a wrong edge shows in the totals.
  Future<void> fill(WidgetTester tester, int offset, double base) async {
    var period = appCalendar.periodOf(DateTime.now());
    for (var i = 0; i < offset.abs(); i++) {
      period = offset < 0
          ? appCalendar.previous(period)
          : appCalendar.next(period);
    }
    final last = period.end.subtract(const Duration(seconds: 1));
    await add(tester, period.start, base);
    await add(tester, last, base + 1);
    await add(tester, period.start, base * 10, type: 'income');
    await add(tester, last, 2, type: 'income');
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await settle(tester);
  }

  StatStrip bar(WidgetTester tester, Type screen) => tester.widget<StatStrip>(
    find
        .descendant(of: find.byType(screen), matching: find.byType(StatStrip))
        .first,
  );

  Future<void> tapCell(WidgetTester tester, String label) async {
    await tester.tap(
      find.descendant(
        of: find.descendant(
          of: find.byType(HomeScreen),
          matching: find.byType(StatStrip),
        ),
        matching: find.text(label),
      ),
    );
    await settle(tester);
  }

  Future<void> goHome(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('nav-home')));
    await settle(tester);
  }

  /// Home pages by [months]; a drag to the left is the next month.
  Future<void> page(WidgetTester tester, int months) async {
    for (var i = 0; i < months.abs(); i++) {
      final title = tester.getCenter(find.byKey(const Key('home-month-title')));
      final side = months < 0 ? -60.0 : 60.0;
      await tester.dragFrom(title + Offset(side, 0), Offset(-side * 2, 0));
      await settle(tester);
    }
  }

  /// A filter pill in History reading [text].
  Finder chip(String text) => find.descendant(
    of: find.byType(AppFilterChip),
    matching: find.text(text),
  );

  for (final calendar in ['ad', 'bs']) {
    testWidgets('History totals are the number tapped ($calendar)', (
      tester,
    ) async {
      await start(tester, calendar: calendar);
      for (final (offset, base) in [(0, 100.0), (-1, 200.0), (-2, 300.0)]) {
        await fill(tester, offset, base);
      }
      await fill(tester, 1, 400);
      await open(tester);

      // This month, last month, two back, one ahead.
      var at = 0;
      for (final (offset, pill) in [
        (0, 'This month'),
        (-1, 'Last month'),
        (-2, null),
        (1, null),
      ]) {
        await goHome(tester);
        await page(tester, offset - at);
        at = offset;
        for (final (label, index, type) in [
          ('Spent', 0, 'Expense'),
          ('Income', 1, 'Income'),
        ]) {
          await goHome(tester);
          final home = bar(tester, HomeScreen).items[index].value;
          expect(home, greaterThan(0));
          var period = appCalendar.periodOf(DateTime.now());
          if (offset == 1) period = appCalendar.next(period);
          for (var i = 0; i < -offset; i++) {
            period = appCalendar.previous(period);
          }
          await tapCell(tester, label);
          final history = bar(tester, HistoryScreen).items;
          expect(history[index].value, home, reason: '$label $offset');
          expect(history[1 - index].value, 0);
          expect(chip(type), findsOneWidget);
          expect(chip(pill ?? appMonthStr(period.start)), findsOneWidget);
        }
      }
    });
  }

  testWidgets('a second tap applies again over changed filters and search', (
    tester,
  ) async {
    await start(tester);
    await fill(tester, 0, 100);
    await open(tester);
    await tapCell(tester, 'Spent');
    await tester.tap(find.byType(TextField).hitTestable());
    await tester.enterText(find.byType(TextField).hitTestable(), 'nothing');
    await tester.pump(const Duration(milliseconds: 400));
    await settle(tester);
    expect(bar(tester, HistoryScreen).items[0].value, 0);

    await goHome(tester);
    await tapCell(tester, 'Spent');
    expect(bar(tester, HistoryScreen).items[0].value, 201);
    expect(find.text('nothing'), findsNothing);
    expect(chip('Expense'), findsOneWidget);
  });

  testWidgets('only the current account is counted', (tester) async {
    await start(tester);
    await fill(tester, 0, 100);
    await tester.runAsync(() async {
      final shop = await store.addLedger('Shop');
      await store.addTransaction(
        type: 'expense',
        amount: 999,
        categoryId: 'food',
        date: DateTime.now(),
        note: 'Stock',
        ledgerId: shop,
      );
    });
    await open(tester);
    await tapCell(tester, 'Spent');
    expect(bar(tester, HistoryScreen).items[0].value, 201);
  });

  testWidgets('Lent out opens the loans still owed to you', (tester) async {
    await start(tester);
    await tester.runAsync(() async {
      await store.addLoan(person: 'Sita', amount: 700, date: DateTime.now());
      await store.addLoan(person: 'Hari', amount: 300, date: DateTime.now());
      await store.setHideBalance(true);
    });
    await open(tester);
    final owed = bar(tester, HomeScreen).items[2].value;
    expect(owed, 1000);

    // Hidden amounts: the cell still opens.
    await tapCell(tester, 'Lent out');
    expect(find.byType(LentScreen), findsOneWidget);
    expect(find.text('Sita'), findsOneWidget);
    expect(find.text('Hari'), findsOneWidget);

    // Again, after the filter was changed there.
    await tester.tap(find.byKey(const Key('ledger-summary-borrowed')));
    await settle(tester);
    expect(find.text('Sita'), findsNothing);
    await goHome(tester);
    await tapCell(tester, 'Lent out');
    expect(find.text('Sita'), findsOneWidget);
  });

  testWidgets('each cell is a button that says where it goes', (tester) async {
    final handle = tester.ensureSemantics();
    await start(tester);
    await add(tester, DateTime.now(), 9640);
    await open(tester);
    for (final (label, goes) in [
      ('Spent', 'opens History'),
      ('Income', 'opens History'),
      ('Lent out', 'opens Ledger'),
    ]) {
      final node = find.bySemanticsLabel(RegExp('^$label, .*, $goes\$'));
      expect(node, findsOneWidget);
      expect(
        tester.getSemantics(node),
        matchesSemantics(
          label: tester.getSemantics(node).label,
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(tester.getSize(node).height, greaterThanOrEqualTo(48));
    }
    expect(
      find.bySemanticsLabel('Spent, रू 9,640, opens History'),
      findsOneWidget,
    );
    handle.dispose();
  });
}
