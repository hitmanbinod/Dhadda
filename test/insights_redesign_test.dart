import 'package:expense/format.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Insights v2: pill-driven windows, quiet hero, ring, rhythm and loans, plus
/// the pinned filter row and the shared collapsing top bar at phone widths.
void main() {
  Future<ExpenseStore> readyStore({
    String? currency,
    bool withLoan = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setUserName('Ram');
    await store.setOneHanded(false);
    final now = DateTime.now();
    DateTime day(int monthsAgo, int d) =>
        DateTime(now.year, now.month - monthsAgo, d, 12);

    await store.addTransaction(
      type: 'expense',
      amount: 500,
      categoryId: 'food',
      date: day(0, 4),
      note: 'Momo',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 300,
      categoryId: 'travel',
      date: day(0, 3),
      note: 'Bus',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'income',
      amount: 2000,
      categoryId: 'other',
      date: day(0, 2),
      note: 'Salary',
      mode: 'bank',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 1000,
      categoryId: 'shopping',
      date: day(1, 5),
      note: 'Jacket',
      mode: 'card',
    );
    if (withLoan) {
      await store.addLoan(person: 'Ram', amount: 1000, date: day(0, 1));
    }
    if (currency != null) await store.setCurrency(currency);
    return store;
  }

  Widget shell(
    ExpenseStore store, {
    Brightness brightness = Brightness.light,
    bool disableAnimations = false,
    VoidCallback? onOpenSettings,
    ValueChanged<dynamic>? onOpenLargest,
  }) {
    return ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        builder: disableAnimations
            ? (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: true),
                  child: child ?? const SizedBox.shrink(),
                )
            : null,
        home: Scaffold(
          body: InsightsScreen(
            onOpenSettings: onOpenSettings,
            // The callback is typed; the shell below re-wraps it.
            onOpenLargest: onOpenLargest == null
                ? null
                : (data) => onOpenLargest(data),
          ),
        ),
      ),
    );
  }

  Future<void> pumpApp(
    WidgetTester tester,
    ExpenseStore store, {
    Size size = const Size(420, 1600),
    Brightness brightness = Brightness.light,
    bool disableAnimations = false,
    VoidCallback? onOpenSettings,
    ValueChanged<dynamic>? onOpenLargest,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      shell(
        store,
        brightness: brightness,
        disableAnimations: disableAnimations,
        onOpenSettings: onOpenSettings,
        onOpenLargest: onOpenLargest,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder pill(String label) =>
      find.byWidgetPredicate((w) => w is AppFilterChip && w.label == label);

  /// Amounts render through a RichText with an identical symbol/digit style.
  Finder amount(String label) => find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText() == label,
  );

  testWidgets('quiet hero, no Highlights card, ring, rhythm and loans', (
    tester,
  ) async {
    final store = await readyStore();
    var settings = 0;
    // Tall enough that the lazy card list builds every card at once.
    await pumpApp(
      tester,
      store,
      size: const Size(420, 4000),
      onOpenSettings: () => settings++,
      onOpenLargest: (_) {},
    );
    expect(tester.takeException(), isNull);

    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Ram'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    expect(settings, 1);

    // Hero: 800 spent, 2000 income, 1200 net, 20% less.
    expect(find.text('Spent in This month'), findsOneWidget);
    expect(amount(money(800)), findsWidgets);
    expect(find.text('Income'), findsOneWidget);
    expect(amount(money(2000)), findsWidgets);
    expect(find.text('Net'), findsOneWidget);
    expect(amount(money(1200)), findsWidgets);
    expect(find.text('Per day'), findsOneWidget);
    expect(find.text('Saved'), findsNothing);
    expect(find.text('20% less than last month'), findsOneWidget);
    expect(find.text('Compare'), findsOneWidget);
    expect(find.text('Highlights'), findsNothing);
    expect(find.textContaining('made up'), findsOneWidget);

    // Ring + six-month rhythm + current loan balance + largest expenses.
    expect(find.text('Where it went'), findsOneWidget);
    expect(find.text('Food'), findsWidgets);
    expect(find.text('Travel'), findsWidgets);
    expect(find.text('63%'), findsWidgets);
    expect(find.text('38%'), findsWidgets);
    expect(find.text('Monthly rhythm'), findsOneWidget);
    // The period tab and the rhythm card's trailing caption.
    expect(find.text('6 months'), findsNWidgets(2));
    expect(find.text('Average net'), findsOneWidget);
    expect(find.text('Money on loan'), findsOneWidget);
    // A created but unpaid loan shows both directions.
    expect(find.text('To receive'), findsOneWidget);
    expect(find.text('To pay back'), findsOneWidget);
    expect(find.text('Largest expenses'), findsOneWidget);
    expect(find.text('See all'), findsOneWidget);
    expect(find.text('Edit insights'), findsOneWidget);

    // Everyday periods are one tap on the segmented control; rarer ranges
    // stay in the Range pill.
    expect(find.byKey(const Key('insights-period')), findsOneWidget);
    expect(pill('Range'), findsOneWidget);
    await tester.tap(find.text('3 months'));
    await tester.pumpAndSettle();
    expect(find.text('Spent in Last 3 months'), findsOneWidget);
    expect(amount(money(1800)), findsWidgets);
    expect(find.textContaining('Jacket'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('See all sends the active filters to History', (tester) async {
    final store = await readyStore();
    Object? received;
    await pumpApp(
      tester,
      store,
      size: const Size(420, 2400),
      onOpenLargest: (data) => received = data,
    );
    await tester.ensureVisible(find.text('See all'));
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(received, isNotNull);
  });

  testWidgets('empty period shows a quiet invitation, no loan section', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await pumpApp(tester, store, size: const Size(400, 1200));

    expect(find.text('Add an entry to see where your money goes.'), findsOneWidget);
    expect(find.text('Money on loan'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('currency follows the store, never a hard-coded symbol', (
    tester,
  ) async {
    final store = await readyStore(currency: 'USD');
    await pumpApp(tester, store);
    expect(amount(money(800)), findsWidgets);
    expect(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('\u0930\u0942'),
      ),
      findsNothing,
    );
  });

  testWidgets('hidden amounts mask the whole page', (tester) async {
    final store = await readyStore();
    await store.setHideBalance(true);
    await pumpApp(tester, store);
    expect(find.text(hiddenMoney()), findsWidgets);
    // Income, Net and Per day must be masked too, not just the hero total.
    expect(amount(money(2000)), findsNothing);
    expect(amount(money(1200)), findsNothing);
    expect(amount(money(800)), findsNothing);
    expect(find.byTooltip('Spent 500.0 · Earned 0.0'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hero sits 16dp below the pinned pill row', (tester) async {
    final store = await readyStore();
    await pumpApp(
      tester,
      store,
      size: const Size(412, 900),
      disableAnimations: true,
    );
    final pillsBottom = tester.getBottomRight(pill('Range')).dy;
    final heroTop =
        tester.getTopLeft(find.byKey(const Key('insights-summary-card'))).dy;
    // The page's block gap; the pinned row ends where the pills do.
    expect(heroTop - pillsBottom, 16);
  });

  testWidgets('reduce motion removes the number cross-fades', (tester) async {
    final store = await readyStore();
    await pumpApp(tester, store, disableAnimations: true);
    final switchers = find.descendant(
      of: find.byKey(const Key('insights-summary-card')),
      matching: find.byType(AnimatedSwitcher),
    );
    expect(switchers, findsWidgets);
    for (final switcher in tester.widgetList<AnimatedSwitcher>(switchers)) {
      expect(switcher.duration, Duration.zero);
    }
  });

  testWidgets('filters stay pinned under the collapsed title', (tester) async {
    final store = await readyStore();
    await pumpApp(tester, store, size: const Size(412, 700));
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();
    // The period control and pills stay pinned under the collapsed title.
    expect(pill('Range'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('insights-period'))).dy,
      lessThan(140),
    );
    expect(tester.getTopLeft(pill('Range')).dy, lessThan(200));
  });

  testWidgets('share menu offers image, PDF and section choice', (
    tester,
  ) async {
    final store = await readyStore();
    await pumpApp(tester, store);
    await tester.tap(find.byKey(const Key('insights-share-button')));
    await tester.pumpAndSettle();
    expect(find.text('Share as image'), findsOneWidget);
    expect(find.text('Save as PDF'), findsOneWidget);
    expect(find.text('Choose sections'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lays out at 360 and 412 in both themes', (tester) async {
    final store = await readyStore();
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [
        const Size(360, 740),
        const Size(412, 915),
        const Size(1280, 800),
      ]) {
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
