import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/section_header.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The page rhythm, measured on screen: 16 under the title, 16 between
/// controls, cards and day groups, 24 above a section with its own title.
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
    visible(find.byKey(CollapsingTopBar.surfaceKey)),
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
    final search = rect(tester, find.byKey(const Key('history-search-field')));
    final pill = rect(tester, visible(find.byType(AppFilterChip)));
    final summary = rect(tester, visible(find.byType(StatStrip)));
    final cards = [
      for (final e in visible(find.byType(AppCard)).evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ]..sort((a, b) => a.top.compareTo(b.top));
    final days = cards.where((c) => c.top >= summary.bottom).toList();
    // Day labels (single-entry days have no total, so the label is the anchor).
    final dayTotals = [
      for (final e
          in find
              .byWidgetPredicate(
                (w) =>
                    w is Text &&
                    w.style?.letterSpacing ==
                        DesignTokens.historyDayLabelSpacing,
              )
              .evaluate())
        tester.getRect(find.byWidget(e.widget)),
    ]..sort((a, b) => a.top.compareTo(b.top));

    expect(search.top - barBottom(tester), 8, reason: 'title to search');
    expect(pill.top - search.bottom, Spacing.block, reason: 'search to pills');
    expect(summary.top - pill.bottom, Spacing.block, reason: 'pills to bar');
    expect(
      dayTotals[0].top - summary.bottom,
      moreOrLessEquals(Spacing.block, epsilon: 1),
      reason: 'bar to first day',
    );
    expect(
      dayTotals[1].top - days[0].bottom,
      moreOrLessEquals(Spacing.block, epsilon: 1),
      reason: 'day to day',
    );
  });

  testWidgets('Home: 24 above every section title', (tester) async {
    await pumpShell(tester);
    final gaps = aboveTitles(tester);
    expect(gaps, isNotEmpty);
    // Layout sums can land a float ulp off a whole number.
    expect(gaps, everyElement(closeTo(Spacing.section, 0.001)));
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
    expect(tabs.top - barBottom(tester), 8, reason: 'title to tabs');
    expect(pill.top - tabs.bottom, Spacing.block, reason: 'tabs to pills');
    expect(first.top - pill.bottom, Spacing.block, reason: 'pills to content');
    final gaps = aboveTitles(tester);
    expect(gaps, isNotEmpty);
    expect(gaps, everyElement(Spacing.section));
  });

  testWidgets('Ledger: summary, tabs, filters and list', (tester) async {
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
    final summary = cards.first;
    final list = cards.firstWhere((c) => c.top > chip.bottom);
    expect(summary.top - barBottom(tester), 8, reason: 'title to summary');
    expect(tabs.top - summary.bottom, Spacing.block, reason: 'summary to tabs');
    expect(chip.top - tabs.bottom, Spacing.block, reason: 'tabs to filters');
    expect(list.top - chip.bottom, Spacing.block, reason: 'filters to list');
  });
}
