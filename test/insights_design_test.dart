// The Insights cards' design: the half ring and its rows, the folded
// categories, the change line, cash flow and trend labels, "Show all", masked
// amounts and large text on a small screen.
import 'package:expense/app_dates.dart';
import 'package:expense/format.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/half_ring.dart';
import 'package:expense/widgets/share_row.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:expense/widgets/titled_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pinned day: Friday 25 December 2026.
DateTime _now() => DateTime(2026, 12, 25, 10);

/// Amounts per category this month, biggest first.
const _three = {'food': 600.0, 'travel': 300.0, 'shopping': 100.0};
const _eight = {
  'food': 3285.0,
  'bills': 1781.0,
  'shopping': 985.0,
  'travel': 640.0,
  'rent': 500.0,
  'health': 300.0,
  'fuel': 160.0,
  'other': 90.0,
};

Future<ExpenseStore> _store(
  Map<String, double> thisMonth, {
  Map<String, double> lastMonth = const {},
  double income = 0,
}) async {
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await store.load();
  await store.setInsightLayout([
    for (final c in InsightCard.values)
      InsightCardSetting(card: c, visible: true),
  ]);
  var day = 1;
  for (final e in thisMonth.entries) {
    await store.addTransaction(
      type: 'expense',
      amount: e.value,
      categoryId: e.key,
      date: DateTime(2026, 12, day, 9),
      note: 'note ${e.key}',
      mode: day.isOdd ? 'cash' : 'card',
    );
    // Five spend days and more, so the trend card shows.
    day = day % 24 + 2;
  }
  for (final e in lastMonth.entries) {
    await store.addTransaction(
      type: 'expense',
      amount: e.value,
      categoryId: e.key,
      date: DateTime(2026, 11, 5, 9),
      note: 'before ${e.key}',
      mode: 'cash',
    );
  }
  if (income > 0) {
    await store.addTransaction(
      type: 'income',
      amount: income,
      categoryId: 'income_salary',
      date: DateTime(2026, 12, 2, 9),
      note: 'Pay',
      mode: 'bank',
    );
  }
  return store;
}

Future<void> _show(
  WidgetTester tester,
  ExpenseStore store, {
  Size size = const Size(412, 5000),
  double textScale = 1,
  bool reduce = false,
  Brightness brightness = Brightness.dark,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  addTearDown(() => setAppCalendar('ad'));
  await tester.pumpWidget(
    ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduce,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: InsightsScreen(now: _now, onOpenCategory: (_) {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _ring = find.byKey(const Key('half-ring'));
final _card = find.byKey(const Key('insights-where-it-went'));
final _more = find.byKey(const Key('insights-more-categories'));

Finder _inCard(Finder matching) =>
    find.descendant(of: _card, matching: matching);

Finder _text(String text) => _inCard(find.text(text, findRichText: true));

/// The middle of the band, [sweep] radians from the ring's left end.
Offset _onRing(WidgetTester tester, double sweep) {
  final box = tester.getRect(_ring);
  final geometry = HalfRingGeometry.fit(box.width);
  final radius = (geometry.outer + geometry.inner) / 2;
  return box.topLeft +
      geometry.center +
      Offset.fromDirection(3.141592653589793 + sweep, radius);
}

List<double> _alphas(WidgetTester tester) => tester
    .widgetList<CustomPaint>(_inCard(find.byType(CustomPaint)))
    .map((p) => p.painter)
    .whereType<HalfRingPainter>()
    .single
    .alphas;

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
  test('a sliver of a slice is still seven degrees', () {
    final sweeps = halfRingSweeps([1000, 1, 1, 500]);
    expect(sweeps[1], kHalfRingMinSweep);
    expect(sweeps[2], kHalfRingMinSweep);
    expect(sweeps.reduce((a, b) => a + b), closeTo(3.141592653589793, 1e-9));
    expect(sweeps[0] / sweeps[3], closeTo(2, 1e-9));
  });

  testWidgets('a slice tap shows that category; again, the largest', (
    tester,
  ) async {
    await _show(tester, await _store(_three));
    // The largest part, in the centre and in its row; its amount in the row.
    expect(_text('60%'), findsNWidgets(2));
    expect(_text(money(600)), findsOneWidget);

    await tester.tapAt(_onRing(tester, 0.3));
    await tester.pumpAndSettle();
    expect(_text('60%'), findsNWidgets(2));
    expect(_text(money(600)), findsNWidgets(2), reason: 'centre and row');
    expect(_alphas(tester), [1.0, HalfRing.dimmed, HalfRing.dimmed]);

    await tester.tapAt(_onRing(tester, 0.3));
    await tester.pumpAndSettle();
    expect(_text(money(600)), findsOneWidget);
    expect(_alphas(tester), [1.0, 1.0, 1.0]);
  });

  testWidgets('another period or filter resets the picked slice', (
    tester,
  ) async {
    await _show(tester, await _store(_three));
    await tester.tapAt(_onRing(tester, 0.3));
    await tester.pumpAndSettle();
    expect(_text(money(600)), findsNWidgets(2));

    await _period(tester, '3 months');
    expect(_text(money(600)), findsOneWidget);
    await _period(tester, 'Month');
    expect(_text(money(600)), findsOneWidget);
    expect(_alphas(tester), [1.0, 1.0, 1.0]);
  });

  testWidgets('reduced motion dims at once', (tester) async {
    await _show(tester, await _store(_three), reduce: true);
    await tester.tapAt(_onRing(tester, 0.3));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(_alphas(tester), [1.0, HalfRing.dimmed, HalfRing.dimmed]);
  });

  testWidgets('more than six categories fold, open in place and fold again', (
    tester,
  ) async {
    await _show(tester, await _store(_eight));
    expect(_inCard(find.byType(ShareRow)), findsNWidgets(5));
    expect(_text('3 more categories'), findsOneWidget);
    expect(_alphas(tester), hasLength(6));

    // The grey slice is the last one, at the ring's right end.
    await tester.tapAt(_onRing(tester, 3.1));
    await tester.pumpAndSettle();
    expect(_text('3 more'), findsOneWidget);

    await tester.tap(_more);
    await tester.pumpAndSettle();
    expect(_inCard(find.byType(ShareRow)), findsNWidgets(8));
    expect(_more, findsNothing);
    expect(_alphas(tester), hasLength(6), reason: 'the ring stays grouped');

    await _period(tester, '3 months');
    expect(_inCard(find.byType(ShareRow)), findsNWidgets(5));
    expect(_more, findsOneWidget);
  });

  testWidgets('six categories all show', (tester) async {
    final six = Map.fromEntries(_eight.entries.take(6));
    await _show(tester, await _store(six));
    expect(_inCard(find.byType(ShareRow)), findsNWidgets(6));
    expect(_more, findsNothing);
  });

  testWidgets('the change line follows the comparison and Off hides it', (
    tester,
  ) async {
    final store = await _store(
      _eight,
      lastMonth: {'food': 2920, 'bills': 1936, 'shopping': 985},
    );
    await _show(tester, store);
    expect(_text('↑ 13% vs last month'), findsOneWidget);
    expect(_text('↓ 8% vs last month'), findsOneWidget);
    expect(_text('Same as last month'), findsOneWidget);
    expect(_text('New this month'), findsNWidgets(2));
    final trend = find.byKey(const Key('insights-trend'));
    expect(
      find.descendant(of: trend, matching: find.text('Last month')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('insights-compare')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Off').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('vs last month'), findsNothing);
    expect(find.textContaining('Same as'), findsNothing);
    expect(find.textContaining('New this month'), findsNothing);
    expect(
      find.descendant(of: trend, matching: find.text('Last month')),
      findsNothing,
    );
    expect(
      find.descendant(of: trend, matching: find.text('This month')),
      findsOneWidget,
    );
  });

  testWidgets('summary, cash flow and trend read as designed', (tester) async {
    await _show(tester, await _store(_eight));
    final card = find.byKey(const Key('insights-summary-card'));
    expect(find.byType(StatStrip), findsNothing);
    expect(
      find.descendant(of: card, matching: find.text('Per day')),
      findsOneWidget,
    );

    final flow = find.byKey(const Key('insights-cash-flow'));
    Finder inFlow(String t) =>
        find.descendant(of: flow, matching: find.text(t, findRichText: true));
    // December 2026 starts on a Tuesday; the running week ends today.
    expect(inFlow('1–6'), findsOneWidget);
    // Two gridlines with an amount; the bottom has neither.
    expect(inFlow('0'), findsNothing);
    // No income in the period: no key.
    expect(inFlow('Earned'), findsNothing);
    expect(inFlow('Spent'), findsNothing);
    expect(inFlow('Net'), findsNothing);

    final trend = find.byKey(const Key('insights-trend'));
    expect(
      find.descendant(
        of: trend,
        matching: find.textContaining('on pace for'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Cumulative spend'), findsNothing);
  });

  testWidgets('cash flow keeps Spent and Earned when there is income', (
    tester,
  ) async {
    await _show(tester, await _store(_three, income: 5000));
    final flow = find.byKey(const Key('insights-cash-flow'));
    for (final label in ['Spent', 'Earned']) {
      expect(
        find.descendant(of: flow, matching: find.text(label)),
        findsOneWidget,
      );
    }
  });

  testWidgets('lists show three rows until Show all', (tester) async {
    await _show(tester, await _store(_eight));
    final notes = find.ancestor(
      of: find.text('Top notes'),
      matching: find.byType(TitledCard),
    );
    Finder note(String name) =>
        find.descendant(of: notes, matching: find.text('note $name'));
    expect(note('food'), findsOneWidget);
    // The fourth biggest is folded away.
    expect(note('travel'), findsNothing);
    await tester.ensureVisible(find.text('Show all'));
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(note('travel'), findsOneWidget);
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(note('travel'), findsNothing);
  });

  testWidgets('hidden amounts stay masked, also for a picked slice', (
    tester,
  ) async {
    final store = await _store(_three, lastMonth: {'food': 450}, income: 5000);
    await store.setHideBalance(true);
    await _show(tester, store);
    void expectNoFigures() {
      for (final v in [1000.0, 600.0, 300.0, 100.0, 5000.0, 4000.0]) {
        expect(
          find.textContaining(money(v), findRichText: true),
          findsNothing,
          reason: '$v',
        );
      }
      expect(find.textContaining(RegExp(r'\dk$')), findsNothing);
    }

    expectNoFigures();
    expect(
      _inCard(find.textContaining('••••', findRichText: true)),
      findsWidgets,
    );
    await tester.tapAt(_onRing(tester, 0.3));
    await tester.pumpAndSettle();
    expect(_alphas(tester), [1.0, HalfRing.dimmed, HalfRing.dimmed]);
    expectNoFigures();
  });

  for (final hidden in [false, true]) {
    testWidgets(
      'no overflow at 320dp and 2x text${hidden ? ', amounts hidden' : ''}',
      (tester) async {
        final store = await _store(
          {for (final e in _eight.entries) e.key: e.value * 1000},
          lastMonth: {'food': 2920000, 'bills': 1936000},
          income: 9000000,
        );
        await store.setHideBalance(hidden);
        await store.setInsightLayout([
          for (final c in InsightCard.values)
            InsightCardSetting(card: c, visible: true),
        ]);
        await _show(
          tester,
          store,
          size: const Size(320, 9000),
          textScale: 2,
          brightness: Brightness.light,
        );
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_more);
        await tester.tap(_more);
        await tester.pumpAndSettle();
        await tester.tapAt(_onRing(tester, 0.3));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('BS mode: week labels in BS days', (tester) async {
    final store = await _store(const {});
    await store.setCalendarSystem('bs');
    // Poush 2083 starts on 16 December 2026.
    for (final (day, category) in [(17, 'food'), (22, 'travel')]) {
      await store.addTransaction(
        type: 'expense',
        amount: 100,
        categoryId: category,
        date: DateTime(2026, 12, day, 9),
        note: 'Tea',
        mode: 'cash',
      );
    }
    await _show(tester, store);
    final flow = find.byKey(const Key('insights-cash-flow'));
    for (final label in ['1–5', '6–10']) {
      expect(
        find.descendant(of: flow, matching: find.text(label)),
        findsOneWidget,
      );
    }
  });
}
