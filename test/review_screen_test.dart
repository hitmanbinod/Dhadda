// The period review's page, its two ways in and its switch. Entries sit in
// fixed months, except for Home's card, which follows the month on screen.
import 'dart:ui' as ui;

import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/review_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/report/report_page.dart';
import 'package:expense/report/report_render.dart';
import 'package:expense/report/share_report_sheet.dart';
import 'package:expense/widgets/review_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

Future<void> _entry(
  WidgetTester tester,
  ExpenseStore store,
  DateTime date,
  double amount, {
  String type = 'expense',
  String categoryId = 'food',
}) => tester.runAsync(
  () => store.addTransaction(
    type: type,
    amount: amount,
    categoryId: categoryId,
    date: date,
    note: '',
    mode: 'cash',
  ),
);

/// November 2026 with a budget gone over, an unpaid bill and a goal.
Future<ExpenseStore> _november(
  WidgetTester tester, {
  Size size = const Size(412, 3200),
}) async {
  final store = await planStore(tester, size: size);
  await _entry(tester, store, DateTime(2026, 11, 3, 12), 900);
  await _entry(
    tester,
    store,
    DateTime(2026, 11, 14, 12),
    2500,
    categoryId: 'travel',
  );
  await _entry(tester, store, DateTime(2026, 10, 9, 12), 4000);
  await _entry(
    tester,
    store,
    DateTime(2026, 11, 1, 12),
    20000,
    type: 'income',
    categoryId: 'other',
  );
  await tester.runAsync(() => store.setBudget('food', 500));
  // Added in October, paid three days late.
  final rent = await addBill(tester, store, 'Rent', '2026-11-05');
  store.bills[0] = store.bills[0].copyWith(
    createdAt: DateTime(2026, 10, 1).millisecondsSinceEpoch,
  );
  await tester.runAsync(
    () => store.payBill(
      rent,
      DateTime(2026, 11, 5),
      date: DateTime(2026, 11, 8, 12),
    ),
  );
  final goal = await tester.runAsync(
    () => store.addGoal(name: 'Bike', target: 30000),
  );
  await tester.runAsync(
    () => store.addGoalMove(goal!, 12000, date: DateTime(2026, 11, 20)),
  );
  return store;
}

Widget _review(
  ExpenseStore store, {
  double textScale = 1,
  void Function(String account, DateTime day)? onOpenDay,
}) => planApp(
  store,
  textScale: textScale,
  home: ReviewScreen(monthStart: DateTime(2026, 11), onOpenDay: onOpenDay),
);

void main() {
  testWidgets('the page shows the month, section by section', (tester) async {
    final store = await _november(tester);
    await tester.pumpWidget(_review(store));
    await settle(tester);

    expect(find.text('November in review'), findsOneWidget);
    expect(find.text('Personal \u00b7 Nov 1 \u2013 30'), findsOneWidget);
    for (final title in [
      'Against plan',
      'Top categories',
      'Bills',
      'Goals',
      'Days',
    ]) {
      // 'Bills' is also the paid bill's category.
      expect(find.text(title), findsWidgets, reason: title);
    }
    expect(find.text('0 of 1 paid on time'), findsOneWidget);
    expect(find.textContaining('Paid 3 days late'), findsOneWidget);
    expect(find.text('No-spend days'), findsOneWidget);
    expect(find.text('Biggest day'), findsOneWidget);
    expect(find.byKey(const Key('review-share')), findsOneWidget);
    await tester.tap(find.byKey(const Key('review-share')));
    await settle(tester);
    expect(find.text('Share review'), findsOneWidget);
    expect(find.byKey(const Key('report-save')), findsOneWidget);
    // One picture: nothing to choose between.
    expect(find.text('PDF'), findsNothing);
    expect(tester.takeException(), isNull);
    Navigator.of(tester.element(find.text('Share review'))).pop();
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the biggest day closes the page and names the day', (
    tester,
  ) async {
    final store = await _november(tester);
    final opened = <(String, DateTime)>[];
    await tester.pumpWidget(
      planApp(
        store,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              ReviewScreen.route(
                monthStart: DateTime(2026, 11),
                onOpenDay: (account, day) => opened.add((account, day)),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.tap(find.byKey(const Key('review-biggest-day')));
    await settle(tester);

    expect(opened, [(store.currentLedgerId, DateTime(2026, 11, 14))]);
    expect(find.byType(ReviewScreen), findsNothing);
  });

  testWidgets('a month with nothing in it says so and cannot be shared', (
    tester,
  ) async {
    final store = await planStore(tester);
    await tester.pumpWidget(_review(store));
    await settle(tester);

    expect(find.text('Nothing to review'), findsOneWidget);
    expect(find.text('No entries in November.'), findsOneWidget);
    expect(find.byKey(const Key('review-share')), findsNothing);
  });

  testWidgets('hidden amounts stay hidden', (tester) async {
    final store = await _november(tester);
    await tester.runAsync(() => store.setHideBalance(true));
    await tester.pumpWidget(_review(store));
    await settle(tester);

    for (final figure in ['20,000', '3,400', '2,500', '12,000', '30,000']) {
      expect(find.textContaining(figure), findsNothing, reason: figure);
    }
  });

  testWidgets('twice-size text on a narrow phone does not overflow', (
    tester,
  ) async {
    final store = await _november(tester, size: const Size(320, 6000));
    await tester.pumpWidget(_review(store, textScale: 2));
    await settle(tester);

    expect(tester.takeException(), isNull);
  });

  testWidgets('the shared picture paints at the phone width', (tester) async {
    final store = await _november(tester);
    final data = ReviewData.of(store, finishedMonth(kToday), 'all');
    ui.Image? image;
    await tester.runAsync(() async {
      image = await ReportRenderer(
        view: tester.view,
        theme: reportTheme(store),
      ).paint(ReviewImage(data: data, hidden: false), ReportPaper.pictureWidth);
    });

    expect(tester.takeException(), isNull);
    expect(image, isNotNull);
    expect(image!.width, ReportPaper.pictureWidth * ReportRenderer.pictureScale);
    expect(image!.height, greaterThan(image!.width));
    image!.dispose();
  });

  group('Home', () {
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, 1, 10);
    final lastMonth = DateTime(today.year, today.month - 1, 10, 12);
    const card = Key('home-review-card');

    Future<ExpenseStore> withLastMonth(WidgetTester tester) async {
      final store = await planStore(tester);
      await _entry(tester, store, lastMonth, 1200);
      return store;
    }

    Widget home(
      ExpenseStore store,
      DateTime now, {
      void Function(String account, DateTime monthStart)? onOpenReview,
    }) => planApp(
      store,
      home: Scaffold(
        body: HomeScreen(
          onAdd: () {},
          now: () => now,
          onOpenReview: onOpenReview,
        ),
      ),
    );

    testWidgets('offers last month and opens it', (tester) async {
      final store = await withLastMonth(tester);
      final opened = <(String, DateTime)>[];
      await tester.pumpWidget(
        home(
          store,
          first,
          onOpenReview: (account, start) => opened.add((account, start)),
        ),
      );
      await settle(tester);

      expect(find.byKey(card), findsOneWidget);
      expect(find.textContaining('Over income by'), findsOneWidget);
      await tester.tap(find.byKey(card));
      await settle(tester);
      expect(opened, [
        (store.currentLedgerId, DateTime(lastMonth.year, lastMonth.month)),
      ]);
    });

    testWidgets('put away, it stays away after a restart', (tester) async {
      final store = await withLastMonth(tester);
      await tester.pumpWidget(home(store, first));
      await settle(tester);
      await tester.tap(find.byTooltip('Dismiss'));
      await settle(tester);
      expect(find.byKey(card), findsNothing);

      final again = ExpenseStore();
      await tester.runAsync(again.load);
      expect(again.reviewDismissed, store.reviewDismissed);
      expect(again.reviewDismissed, isNotEmpty);
    });

    testWidgets('is gone after the seventh day', (tester) async {
      final store = await withLastMonth(tester);
      await tester.pumpWidget(
        home(store, DateTime(first.year, first.month, 8)),
      );
      await settle(tester);

      expect(find.byKey(card), findsNothing);
    });

    testWidgets('is not offered for a month with no entries', (tester) async {
      final store = await planStore(tester);
      await _entry(tester, store, first, 100);
      await tester.pumpWidget(home(store, first));
      await settle(tester);

      expect(find.byKey(card), findsNothing);
    });
  });

  testWidgets('Insights offers the review only for last month', (tester) async {
    final store = await _november(tester);
    final opened = <(String, DateTime)>[];
    await tester.pumpWidget(
      planApp(
        store,
        home: Scaffold(
          body: InsightsScreen(
            now: () => kToday,
            onOpenReview: (account, start) => opened.add((account, start)),
          ),
        ),
      ),
    );
    await settle(tester);
    const row = Key('insights-review');
    expect(find.byKey(row), findsNothing);

    await tester.tap(find.text('Range'));
    await settle(tester);
    await tester.tap(find.text('Last month').last);
    await settle(tester);

    expect(find.text('November in review'), findsOneWidget);
    await tester.tap(find.byKey(row));
    await settle(tester);
    expect(opened, [(store.currentLedgerId, DateTime(2026, 11))]);
  });

  testWidgets('Settings turns the monthly review on, and it stays on', (
    tester,
  ) async {
    final store = await planStore(tester, size: const Size(420, 2600));
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(
      planApp(store, home: SettingsScreen(engine: engine)),
    );
    await settle(tester);
    expect(store.reviewNotify, isFalse);

    await tester.tap(find.byKey(const Key('settings-review-notify')));
    await settle(tester);
    expect(store.reviewNotify, isTrue);

    final again = ExpenseStore();
    await tester.runAsync(again.load);
    expect(again.reviewNotify, isTrue);
  });
}
