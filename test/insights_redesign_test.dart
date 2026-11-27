import 'package:expense/format.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Insights v2: pill-driven windows, hero summary, category ring, rhythm,
/// loans and the shared collapsing top bar at both phone and desktop sizes.
void main() {
  Future<ExpenseStore> readyStore({String? currency}) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setUserName('Ram');
    await store.setOneHanded(false);
    final now = DateTime.now();
    DateTime day(int monthsAgo, int d) =>
        DateTime(now.year, now.month - monthsAgo, d, 12);

    await store.addTransaction(
      type: 'expense', amount: 500, categoryId: 'food',
      date: day(0, 4), note: 'Momo', mode: 'cash');
    await store.addTransaction(
      type: 'expense', amount: 300, categoryId: 'travel',
      date: day(0, 3), note: 'Bus', mode: 'cash');
    await store.addTransaction(
      type: 'income', amount: 2000, categoryId: 'other',
      date: day(0, 2), note: 'Salary', mode: 'bank');
    await store.addTransaction(
      type: 'expense', amount: 1000, categoryId: 'shopping',
      date: day(1, 5), note: 'Jacket', mode: 'card');
    if (currency != null) await store.setCurrency(currency);
    return store;
  }

  Widget shell(
    ExpenseStore store, {
    Brightness brightness = Brightness.light,
    VoidCallback? onOpenSettings,
  }) {
    return ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(body: InsightsScreen(onOpenSettings: onOpenSettings)),
      ),
    );
  }

  Future<void> pumpApp(
    WidgetTester tester,
    ExpenseStore store, {
    Size size = const Size(420, 1600),
    Brightness brightness = Brightness.light,
    VoidCallback? onOpenSettings,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      shell(store, brightness: brightness, onOpenSettings: onOpenSettings),
    );
    await tester.pumpAndSettle();
  }

  Finder pill(String label) => find.byWidgetPredicate(
    (w) => w is HistoryFilterPill && w.label == label,
  );

  testWidgets('summary, highlights, ring, rhythm, loans and date pill', (
    tester,
  ) async {
    final store = await readyStore();
    var settings = 0;
    await pumpApp(tester, store, onOpenSettings: () => settings++);
    expect(tester.takeException(), isNull);

    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Ram'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    expect(settings, 1);

    // Hero: 800 spent, 2000 income, 1200 net, 60% saved, 20% less.
    expect(find.text('Spent · This month'), findsOneWidget);
    expect(find.text(money(800)), findsWidgets);
    expect(find.text('Income'), findsOneWidget);
    expect(find.text(money(2000)), findsOneWidget);
    expect(find.text('Net'), findsOneWidget);
    expect(find.text(money(1200)), findsOneWidget);
    expect(find.textContaining('Daily average'), findsWidgets);
    expect(find.text('60%'), findsWidgets);
    expect(find.text('20% less than last month'), findsOneWidget);
    expect(find.text('Compare: Last month'), findsOneWidget);

    // Highlights + donut + rhythm + loans + largest expenses.
    expect(find.text('Highlights'), findsOneWidget);
    expect(find.text('Where it went'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('63%'), findsWidgets);
    expect(find.text('38%'), findsWidgets);
    expect(find.text('Monthly rhythm'), findsOneWidget);
    expect(find.text('Money on loan'), findsOneWidget);
    expect(
      find.text('All settled. Nothing to receive or return.'),
      findsOneWidget,
    );
    expect(find.text('Largest expenses'), findsOneWidget);
    expect(find.text('Customize insights'), findsOneWidget);

    // The Date pill opens the shared floating menu; no period tab bar exists.
    expect(find.text('3 months'), findsNothing);
    await tester.tap(pill('This month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last 3 months'));
    await tester.pumpAndSettle();
    expect(find.text('Spent · Last 3 months'), findsOneWidget);
    expect(find.text(money(1800)), findsWidgets);
    // With no previous three months there is no comparison sentence at all.
    expect(find.text('No previous spending to compare.'), findsNothing);
    expect(tester.takeException(), isNull);

    expect(find.textContaining('Jacket'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty period shows a quiet invitation and keeps loans', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await pumpApp(tester, store, size: const Size(400, 1200));

    expect(find.textContaining('Nothing here yet'), findsOneWidget);
    expect(find.text('Money on loan'), findsOneWidget);
    expect(find.text('All settled. Nothing to receive or return.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('currency follows the store, never a hard-coded symbol', (
    tester,
  ) async {
    final store = await readyStore(currency: 'USD');
    await pumpApp(tester, store);
    expect(find.text(money(800)), findsWidgets);
    expect(find.textContaining('\u0930\u0942'), findsNothing);
  });

  testWidgets('share menu offers image, PDF and section choice', (tester) async {
    final store = await readyStore();
    await pumpApp(tester, store);
    await tester.tap(find.byKey(const Key('insights-share-button')));
    await tester.pumpAndSettle();
    expect(find.text('Share as image'), findsOneWidget);
    expect(find.text('Save as PDF'), findsOneWidget);
    expect(find.text('Choose sections'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lays out at phone and desktop in both themes', (tester) async {
    final store = await readyStore();
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [const Size(360, 740), const Size(1280, 800)]) {
        await pumpApp(tester, store, size: size, brightness: brightness);
        expect(
          tester.takeException(),
          isNull,
          reason: '$size ${brightness.name}',
        );
      }
    }
  });
}
