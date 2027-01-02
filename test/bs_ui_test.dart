import 'package:expense/app_dates.dart';
import 'package:expense/calendar/bs_calendar_system.dart';
import 'package:expense/calendar/period.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Step 3 widget coverage: the BS switch, the Home pager and the built-in
/// BS date picker. AD mode is covered by the unchanged Round 1 suite.
void main() {
  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.addTransaction(
      type: 'expense',
      amount: 250,
      categoryId: 'food',
      date: DateTime(2026, 11, 20),
      note: 'Momo',
      mode: 'cash',
    );
    return store;
  }

  Widget shell(ExpenseStore store, Widget child) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: SafeArea(child: child)),
        ),
      );

  String monthLabel(WidgetTester tester) {
    final text = tester.widget<Text>(find.byKey(const Key('home-month-label')));
    return text.data ?? text.textSpan!.toPlainText();
  }

  testWidgets('BS pager swipes between months and keeps AD dates stored', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    await store.setCalendarSystem('bs');
    await tester.pumpWidget(
      shell(store, HomeScreen(onAdd: () {}, onSync: () async => 'ok')),
    );
    await tester.pumpAndSettle();

    // Home opens on today's month, so the expected names follow the date.
    const calendar = BsCalendarSystem();
    final current = calendar.periodOf(DateTime.now());
    final next = calendar.next(current);
    expect(monthLabel(tester), current.label);
    final title = find.byKey(const Key('home-month-title'));
    final center = tester.getCenter(title);
    await tester.dragFrom(center + const Offset(60, 0), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(monthLabel(tester), next.label);
    await tester.dragFrom(center - const Offset(60, 0), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(monthLabel(tester), current.label);

    // Data stays Gregorian: the entry's stored date is untouched.
    expect(
      store.transactions.single.date,
      DateTime(2026, 11, 20).millisecondsSinceEpoch,
    );
  });

  testWidgets('tapping the month lists the BS months, one tap jumps', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    await store.setCalendarSystem('bs');
    await tester.pumpWidget(
      shell(store, HomeScreen(onAdd: () {}, onSync: () async => 'ok')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('home-month-title')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('picker-month-7')), findsOneWidget);
    expect(find.text('Mangsir'), findsWidgets);
    await tester.tap(find.byKey(const Key('picker-month-7')));
    await tester.pumpAndSettle();
    expect(find.text('Kartik 2083'), findsWidgets);
  });

  testWidgets('AD | BS in Home\'s months switches the whole app', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(() => setAppCalendar('ad'));
    final store = await readyStore();
    await store.setCalendarSystem('ad');
    await tester.pumpWidget(
      shell(store, HomeScreen(onAdd: () {}, onSync: () async => 'ok')),
    );
    await tester.pumpAndSettle();
    final date = store.transactions.single.date;
    const ad = GregorianCalendarSystem();
    const bikram = BsCalendarSystem();
    final now = DateTime.now();

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> open() => tap(find.byKey(const Key('home-month-title')));
    Future<void> key(String k) => tap(find.byKey(Key('picker-$k')));

    // Cancel changes nothing.
    await open();
    await key('bs');
    await tap(find.text('Cancel'));
    expect(store.calendarSystem, 'ad');
    expect(monthLabel(tester), ad.periodOf(now).label);

    // This month stays this month, both ways.
    await open();
    await key('bs');
    await tap(find.text('OK'));
    expect(store.calendarSystem, 'bs');
    expect(monthLabel(tester), bikram.periodOf(now).label);
    await open();
    await key('ad');
    await tap(find.text('OK'));
    expect(store.calendarSystem, 'ad');
    expect(monthLabel(tester), ad.periodOf(now).label);

    // A month picked in BS opens as that month, not as today's.
    await open();
    await key('bs');
    await key('previous');
    await key('month-3');
    final lastYear = bikram.periodOf(now).index ~/ 12 - 1;
    expect(monthLabel(tester), bikram.periodByIndex(lastYear * 12 + 2).label);

    // Another month comes back to itself from the other calendar.
    await open();
    await key('ad');
    await key('month-5');
    final may = monthLabel(tester);
    expect(may, startsWith('May'));
    await open();
    await key('bs');
    await tap(find.text('OK'));
    expect(monthLabel(tester), startsWith('Baisakh'));
    await open();
    await key('ad');
    await tap(find.text('OK'));
    expect(monthLabel(tester), may);

    expect(store.transactions.single.date, date, reason: 'entries stay');
  });

  testWidgets('Insights Fiscal year range works in both calendar modes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    for (final mode in ['ad', 'bs']) {
      final store = await readyStore();
      await store.setCalendarSystem(mode);
      await tester.pumpWidget(shell(store, InsightsScreen(key: ValueKey(mode))));
      await tester.pumpAndSettle();

      // Fiscal year lives in the Range pill (the tabs are Month to Year).
      expect(find.text('FY'), findsNothing, reason: mode);
      await tester.tap(find.text('Range'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fiscal year').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Spent in fiscal year'),
        findsOneWidget,
        reason: mode,
      );
      expect(tester.takeException(), isNull, reason: mode);
    }
  });

  testWidgets('Settings toggles AD/BS and persists the choice', (tester) async {
    tester.view.physicalSize = const Size(420, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(shell(store, SettingsScreen(engine: engine)));
    await tester.pumpAndSettle();

    final estimate = find.text(
      'Calendar data for 2084 onward is an estimate and may be corrected '
      'in an update.',
    );
    // The BS-only helper note stays hidden while AD is active.
    expect(estimate, findsNothing);
    await tester.tap(find.byKey(const Key('settings-calendar-bs')));
    await tester.pumpAndSettle();
    expect(store.calendarSystem, 'bs');
    expect(estimate, findsOneWidget);

    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.calendarSystem, 'bs');
    await reloaded.setCalendarSystem('ad');
    expect(reloaded.calendarSystem, 'ad');
  });
}
