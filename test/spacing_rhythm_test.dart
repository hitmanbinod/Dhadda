import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/widgets/goal_card.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/page_top_bar.dart';
import 'package:expense/widgets/section_header.dart';
import 'package:expense/widgets/pair_bar.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:expense/widgets/balance_card.dart';

import 'package:expense/widgets/titled_card.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The page rhythm, measured on screen: a tab starts right under its title,
/// 12 between controls, cards and day groups, 24 above a title of its own.
void main() {
  Future<void> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    final now = DateTime.now();
    Txn txn(String id, int daysAgo) => Txn(
      id: id,
      type: 'expense',
      amount: 100,
      categoryId: 'food',
      date: now.subtract(Duration(days: daysAgo)).millisecondsSinceEpoch,
      note: id,
      mode: 'cash',
    );
    store.transactions = [txn('first', 0), txn('second', 1)];
    store.loans = [
      Loan(
        id: 'l',
        person: 'Ram',
        lent: 500,
        dateLent: now.millisecondsSinceEpoch,
        ledgerId: store.currentLedgerId,
      ),
    ];
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Tabs built ahead (hidden, so their tickers are off) start their entrance
    // timers after the first settle: let them run out.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String tab) async {
    await tester.tap(find.byKey(Key('nav-$tab')));
    await tester.pumpAndSettle();
  }

  Finder visible(Finder finder) => finder.hitTestable();
  Rect rect(WidgetTester tester, Finder finder) => tester.getRect(finder.first);
  double barBottom(WidgetTester tester) => rect(
    tester,
    // Its top edge: a wide title may cover the middle.
    find
        .byKey(CollapsingTopBar.surfaceKey)
        .hitTestable(at: const Alignment(0, -0.95)),
  ).bottom;

  /// Every card on screen: the shared one, and Insights' own.
  final anyCard = find.byWidgetPredicate(
    (w) => w is AppCard || w.runtimeType.toString() == '_Card',
  );

  /// Space between the card above and each section title.
  List<double> aboveTitles(WidgetTester tester) {
    final cards = [
      for (final e in anyCard.evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];
    final gaps = <double>[];
    for (final e in visible(find.byType(SectionHeader)).evaluate()) {
      // The title text itself: a header with a 48dp "See all" row is taller
      // than its title and takes the extra from the gaps around it.
      final title = tester.getRect(
        find
            .descendant(
              of: find.byWidget(e.widget),
              matching: find.byType(Text),
            )
            .first,
      );
      final above = [
        for (final c in cards)
          if (c.bottom <= title.top) c.bottom,
      ];
      if (above.isEmpty) continue;
      gaps.add(title.top - above.reduce((a, b) => a > b ? a : b));
    }
    return gaps;
  }

  testWidgets('History: title, controls, summary and day groups', (
    tester,
  ) async {
    await pumpShell(tester);
    await open(tester, 'history');
    // On the 1st, yesterday's group is in last month.
    await tester.tap(find.text('This month').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    final search = rect(tester, find.byKey(const Key('history-search-field')));
    final pill = rect(tester, visible(find.byType(AppFilterChip)));
    final summary = rect(tester, visible(find.byType(StatStrip)));
    // A day card is drawn in segments, a title and then its rows.
    final segments = [
      for (final e in visible(find.byType(AppCardSegment)).evaluate())
        (
          rect: tester.getRect(find.byWidget(e.widget)),
          first: (e.widget as AppCardSegment).first,
        ),
    ]..sort((a, b) => a.rect.top.compareTo(b.rect.top));
    final days = <Rect>[];
    for (final (:rect, :first) in segments) {
      if (first) {
        days.add(rect);
      } else {
        days.last = days.last.expandToInclude(rect);
      }
    }
    expect(search.top - barBottom(tester), 0, reason: 'title to search');
    expect(pill.top - search.bottom, Spacing.block, reason: 'search to pills');
    expect(summary.top - pill.bottom, Spacing.block, reason: 'pills to bar');
    expect(
      days[0].top - summary.bottom,
      moreOrLessEquals(Spacing.block, epsilon: 1),
      reason: 'bar to first day',
    );
    expect(
      days[1].top - days[0].bottom,
      moreOrLessEquals(Spacing.block, epsilon: 1),
      reason: 'day to day',
    );
  });

  testWidgets('Home: 12 between every two cards', (tester) async {
    await pumpShell(tester);
    final cards = [
      for (final e in visible(
        find.byWidgetPredicate(
          (w) => w is AppCard || w is HeroCard || w is BlankCard,
        ),
      ).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ]..sort((a, b) => a.top.compareTo(b.top));
    expect(cards.length, greaterThan(1));
    for (var i = 1; i < cards.length; i++) {
      // A blank card is drawn with the shared card inside it.
      if (cards[i].top <= cards[i - 1].top + 1) continue;
      expect(cards[i].top - cards[i - 1].bottom, closeTo(Spacing.md, 0.001));
    }
  });

  testWidgets('Insights: title, pills and cards', (tester) async {
    await pumpShell(tester);
    await open(tester, 'insights');
    final tabs = rect(tester, visible(find.byKey(const Key('insights-period'))));
    final pill = rect(tester, visible(find.byType(AppFilterChip)));
    final first = rect(
      tester,
      find.byKey(const Key('insights-summary-card')),
    );
    expect(tabs.top - barBottom(tester), 0, reason: 'title to tabs');
    expect(pill.top - tabs.bottom, Spacing.block, reason: 'tabs to pills');
    expect(first.top - pill.bottom, Spacing.block, reason: 'pills to content');
    final cards = [
      for (final e in visible(find.byType(TitledCard)).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ]..sort((a, b) => a.top.compareTo(b.top));
    expect(cards.length, greaterThan(1));
    var above = first;
    for (final card in cards) {
      expect(card.top - above.bottom, moreOrLessEquals(Spacing.block));
      expect((card.left, card.right), (20.0, 392.0), reason: 'card edges');
      above = card;
    }
  });

  testWidgets('Ledger: tabs, summary, filters and list', (tester) async {
    await pumpShell(tester);
    await open(tester, 'ledger');
    final tabs = rect(tester, visible(find.byType(SegmentedTabs)));
    // The chip is a 48dp target around a 36dp look: measure the look.
    final target = rect(tester, visible(find.byType(AppFilterChip)));
    final inset = (AppFilterChip.targetHeight - AppFilterChip.height) / 2;
    final chip = Rect.fromLTRB(
      target.left,
      target.top + inset,
      target.right,
      target.bottom - inset,
    );
    final cards = [
      for (final e in visible(find.byType(AppCard)).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ]..sort((a, b) => a.top.compareTo(b.top));
    final summary = rect(tester, visible(find.byType(PairBar)));
    final list = cards.firstWhere((c) => c.top > chip.bottom);
    expect(tabs.top - barBottom(tester), 0, reason: 'title to tabs');
    expect(summary.top - tabs.bottom, Spacing.block, reason: 'tabs to summary');
    expect(chip.top - summary.bottom, Spacing.block, reason: 'summary to filters');
    expect(list.top - chip.bottom, Spacing.block, reason: 'filters to list');
  });

  testWidgets('Plan: title, tabs, content and section gaps', (tester) async {
    await pumpShell(tester);
    final context = tester.element(find.byType(RootShell));
    final store = context.read<ExpenseStore>();
    final now = DateTime.now();
    await tester.runAsync(() async {
      await store.setBudget('food', 5000);
      // Overdue and today under "To pay", one later under "Upcoming".
      for (final days in const [3, 0, -40]) {
        final due = DateTime(now.year, now.month, now.day - days);
        await store.addBill(
          name: 'Bill $days',
          amount: 100,
          categoryId: 'bills',
          anchor: isoDay(due),
          repeat: 'once',
        );
      }
    });
    Navigator.of(context).push(PlanScreen.route(segment: PlanSegment.bills));
    await tester.pumpAndSettle();
    final bar = rect(tester, find.byType(PageTopBar));
    final tabs = rect(tester, visible(find.byType(SegmentedTabs)));
    expect(tabs.top - bar.bottom, TopBarTokens.titleToFirstSection);
    expect((tabs.left, tabs.right), (20.0, 392.0), reason: 'tabs edges');
    expect(find.byKey(const Key('plan-bill-summary')), findsOneWidget);
    final cards = [
      for (final e in visible(find.byType(AppCard)).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];
    // The first card: the late-reminders row when shown, else the summary.
    expect(cards.first.top - tabs.bottom, Spacing.block, reason: 'tabs to list');
    for (final card in cards) {
      expect((card.left, card.right), (20.0, 392.0), reason: 'card edges');
    }
    final gaps = aboveTitles(tester);
    expect(gaps, isNotEmpty);
    expect(gaps, everyElement(closeTo(Spacing.section, 0.001)));

    await tester.tap(find.text('Budgets').hitTestable());
    await tester.pumpAndSettle();
    final total = rect(tester, find.byKey(const Key('plan-limit')));
    expect(total.top - tabs.bottom, Spacing.block, reason: 'tabs to total');
    expect((total.left, total.right), (20.0, 392.0), reason: 'limit edges');

    await tester.runAsync(() async {
      await store.addGoal(name: 'Phone', target: 60000);
      await store.addGoal(name: 'Trip', target: 20000);
    });
    await tester.tap(find.text('Goals').hitTestable());
    await tester.pumpAndSettle();
    final sum = rect(tester, find.byKey(const Key('plan-goals-total')));
    expect(sum.top - tabs.bottom, Spacing.block, reason: 'tabs to goals');
    final goals = [
      for (final e in visible(find.byType(GoalCard)).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ];
    expect(goals, hasLength(2));
    for (final card in [sum, ...goals]) {
      expect((card.left, card.right), (20.0, 392.0), reason: 'goal edges');
    }
    expect(goals[0].top - sum.bottom, Spacing.block, reason: 'total to goal');
    expect(goals[1].top - goals[0].bottom, Spacing.md, reason: 'goal gap');
  });
}
