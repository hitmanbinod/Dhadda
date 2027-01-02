import 'dart:convert';
// Home's small cards: their figures, the forecast rule, the dates under Daily
// rhythm, and the stack they can share.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/analytics.dart';
import 'package:expense/app_dates.dart';
import 'package:expense/format.dart';

import 'package:expense/home_glance.dart';
import 'package:expense/home_layout.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/edit_home_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/card_stack.dart';
import 'package:expense/widgets/glance_card.dart';
import 'package:expense/widgets/glance_graphics.dart';

import 'package:expense/widgets/rhythm_strip.dart';
import 'package:expense/widgets/safe_to_spend_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'plan_support.dart';

/// Set to a folder to write what the cards look like.
const _shots = String.fromEnvironment('SHOTS');

Loan _loan(
  String person,
  double amount, {
  bool borrowed = false,
  DateTime? due,
}) => Loan(
  id: 'l-$person',
  person: person,
  lent: amount,
  dateLent: DateTime(2026, 12).millisecondsSinceEpoch,
  dueDate: due?.millisecondsSinceEpoch,
  kind: borrowed ? 'borrowed' : 'lent',
);

Txn _paid(String id, DateTime date, double amount, String bill) => Txn(
  id: id,
  type: 'expense',
  amount: amount,
  categoryId: 'bills',
  date: date.millisecondsSinceEpoch,
  mode: 'bank',
  billId: bill,
  billDue: '2026-12-01',
);

HomeGlance _glance(ExpenseStore store, {DateTime? now, DateTime? month}) {
  final day = now ?? kToday;
  final period = appCalendar.periodOf(month ?? day);
  return HomeGlance(
    store: store,
    colors: AppColors.dark,
    period: period,
    now: day,
    days: MonthDays.of(store.ledgerTransactions, period, day),
    safe: period.contains(day) ? safeToSpendFor(store, day) : null,
  );
}

String _digits(String s) => s.replaceAll(RegExp(r'[^0-9.]'), '');

void main() {
  setUpAll(() async {
    if (_shots.isEmpty) return;
    final root = Platform.environment['FLUTTER_ROOT'];
    final dir = '$root/bin/cache/artifacts/material_fonts';
    for (final (family, match) in [
      ('Roboto', RegExp(r'roboto-(regular|medium|bold)\.ttf$')),
      ('MaterialIcons', RegExp(r'materialicons.*\.otf$')),
    ]) {
      final loader = FontLoader(family);
      for (final f in Directory(dir).listSync().whereType<File>()) {
        if (!match.hasMatch(f.path.toLowerCase())) continue;
        loader.addFont(f.readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
      await loader.load();
    }
  });

  Future<void> shoot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    final layer =
        tester.renderObject(find.byType(MaterialApp)).debugLayer ??
        (tester.binding.renderViews.first.debugLayer!);
    await tester.runAsync(() async {
      final image = await (layer as OffsetLayer).toImage(
        Offset.zero & tester.view.physicalSize,
      );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  group('forecast', () {
    test('a bill counts once, everyday spending carries on', () {
      final period = appCalendar.periodOf(DateTime(2026, 12, 10));
      final now = DateTime(2026, 12, 10, 12);
      // 20,000 of rent and 5,000 over ten days; 2,000 of bills to come.
      expect(
        projectPeriodEndSpend(
          25000,
          period,
          asOf: now,
          billsPaid: 20000,
          billsDue: 2000,
        ),
        20000 + 2000 + 5000 / 10 * 31,
      );
      // Without bills it is the plain pace, as before.
      expect(
        projectPeriodEndSpend(5000, period, asOf: now),
        closeTo(5000 / 10 * 31, 1e-9),
      );
    });

    testWidgets('Home and Insights say the same', (tester) async {
      final store = await planStore(tester);
      final rent = await addBill(tester, store, 'Rent', '2026-12-01');
      await addBill(tester, store, 'Water', '2026-12-20', amount: 700);
      store.transactions = [
        for (var d = 1; d <= 15; d++)
          txn('t$d', DateTime(2026, 12, d, 9), amount: 200),
        _paid('rent', DateTime(2026, 12, 1, 9), 1500, rent),
      ];
      final forecast = _glance(store).forecast()!;
      expect(_digits(forecast.figure), '${31 * 200 + 1500 + 700}');
      expect(forecast.unit, 'by Dec 31');
      expect((forecast.graphic as PaceChart).end, '16 days left');
      final insights = computeInsightData(
        txns: store.transactions,
        filters: const InsightFilters(),
        now: kToday,
        categories: store.categories,
        ledgers: store.ledgers(),
        ledgerOf: (t) => t.ledgerId,
        bills: store.bills,
      );
      expect(insights.projected, closeTo(31 * 200 + 1500 + 700, 0.01));
    });

    testWidgets('quiet before day 5; a past month is its total', (
      tester,
    ) async {
      final store = await planStore(tester);
      store.transactions = [
        txn('a', DateTime(2026, 12, 2, 9), amount: 300),
        txn('b', DateTime(2026, 11, 9, 9), amount: 900),
      ];
      final early = _glance(store, now: DateTime(2026, 12, 3, 9)).forecast()!;
      expect(early.meta, 'Forecast starts on day 5');
      expect(_digits(early.figure), '300');
      final past = _glance(store, month: DateTime(2026, 11, 5));
      expect(_digits(past.forecast()!.figure), '900');
      expect(past.today(), isNull);
      expect(past.comingUp(), isNull);
      expect(
        _glance(store, month: DateTime(2027, 1, 5)).forecast(),
        isNull,
        reason: 'nothing to say about a month that has not begun',
      );
    });
  });

  testWidgets('Today: the figures of Safe to spend, split by category', (
    tester,
  ) async {
    final store = await planStore(tester);
    await tester.runAsync(() => store.setMonthlyLimit(30000));
    store.transactions = [
      txn('a', kToday, amount: 300),
      txn('b', kToday, amount: 150, categoryId: 'transport'),
      _paid('c', kToday, 9000, 'some-bill'),
    ];
    final safe = safeToSpendFor(store, kToday);
    final today = _glance(store).today()!;
    // Everything spent today, as in History; the bill is no part of the day's
    // allowance.
    expect(_digits(today.figure), '9450');
    expect(today.unit, 'today');
    final ring = today.aside! as DayRing;
    expect(ring.caption, 'left in plan');
    expect(_digits(ring.figure), _digits(money(safe.todayLeft)));
    expect(ring.alert, isFalse);

    store.transactions = [txn('a', kToday, amount: 29000)];
    final over = _glance(store).today()!;
    expect(over.figureAlert, isTrue);
    expect((over.aside! as DayRing).caption, 'over');
  });

  testWidgets('Today counts a category that has no budget', (tester) async {
    final store = await planStore(tester);
    await tester.runAsync(() => store.setBudget('food', 31000));
    store.transactions = [txn('a', kToday, amount: 300)];
    var today = _glance(store).today()!;
    var ring = today.aside! as DayRing;
    expect(_digits(today.figure), '300');
    expect(today.unit, startsWith('of '));
    expect(ring.caption, 'left');
    final left = ring.figure;

    store.transactions = [
      txn('a', kToday, amount: 300),
      txn('b', kToday, amount: 5000000000, categoryId: 'transport'),
    ];
    today = _glance(store).today()!;
    ring = today.aside! as DayRing;
    expect(_digits(today.figure), '5000000300');
    expect(today.unit, 'today');
    expect(today.figureAlert, isFalse);
    expect((today.graphic as DayLegend).keys, hasLength(2));
    expect((ring.figure, ring.caption), (left, 'left in plan'));
  });

  testWidgets('Today without a plan compares with the usual day', (
    tester,
  ) async {
    final store = await planStore(tester);
    store.transactions = [
      for (var d = 1; d <= 14; d++) txn('t$d', DateTime(2026, 12, d, 9)),
    ];
    final today = _glance(store).today()!;
    final ring = today.aside! as DayRing;
    expect(_digits(ring.figure), '500');
    expect(ring.caption, 'usual day');
    final legend = today.graphic as DayLegend;
    expect(legend.keys, isEmpty);
    expect(legend.empty, 'Nothing spent yet today');
  });

  testWidgets('Coming up, Goals and To settle hide until they have something', (
    tester,
  ) async {
    final store = await planStore(tester);
    expect(_glance(store).comingUp(), isNull);
    expect(_glance(store).goals(), isNull);
    expect(_glance(store).toSettle(), isNull);

    await addBill(tester, store, 'Internet', '2026-12-17', amount: 1200);
    await addBill(tester, store, 'Water', '2026-12-24', amount: 300);
    await addBill(tester, store, 'Far off', '2026-12-31', amount: 999);
    final coming = _glance(store).comingUp()!;
    expect(_digits(coming.figure), '1500');
    expect(coming.meta, '2 bills, first in 2 days');
    expect(
      (coming.graphic as DueStrip).legend.map((k) => k.name),
      ['Internet, Thu', 'Water, Dec 24'],
    );

    for (final (name, target, date) in [
      ('Trip', 9000.0, null),
      ('New phone', 45000.0, '2027-09-01'),
    ]) {
      final id = await tester.runAsync(
        () => store.addGoal(name: name, target: target, targetDate: date),
      );
      await tester.runAsync(
        () => store.addGoalMove('$id', 4500, date: kToday),
      );
    }
    final goals = _glance(store).goals()!;
    final slab = goals.graphic as GoalSlab;
    expect(slab.goal.name, 'New phone');
    expect(slab.by, 'by September 2027');
    expect(slab.share, closeTo(0.1, 1e-9));
    expect(goals.meta, '1 more');

    store.loans = [
      _loan('Hari', 1200, due: DateTime(2026, 12, 20)),
      _loan('Sita', 500, borrowed: true),
    ];
    final settle = _glance(store).toSettle()!;
    expect(_digits(settle.figure), '700');
    expect(settle.unit, 'in your favour');
    expect((settle.graphic as SettleTiles).note, 'Hari is due on Dec 20');
    expect(settle.meta, '2 people');
  });

  testWidgets('the eye hides every amount', (tester) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-17', amount: 1200);
    store.transactions = [txn('a', kToday, amount: 4321)];
    await store.setHideBalance(true);
    final g = _glance(store);
    for (final d in [g.today()!, g.rhythm()!, g.forecast()!, g.comingUp()!]) {
      final said = [d.figure, d.unit, d.meta, d.verdict].join(' ');
      expect(said, isNot(contains('4,321')));
      expect(d.figure, contains('•'));
    }
  });

  group('Daily rhythm', () {
    test('a date under 1, every tenth day and today, never touching', () {
      List<int> dates(int days, int today) => [
        for (final i in RhythmStrip.datedDays(days, today)) i + 1,
      ];
      expect(dates(31, -1), [1, 10, 20, 30]);
      expect(dates(31, 17), [1, 10, 18, 30]);
      expect(dates(31, 14), [1, 10, 15, 20, 30]);
      expect(dates(31, 1), [2, 10, 20, 30]);
    });

    testWidgets('a bar opens its own day, in BS months too', (tester) async {
      final store = await planStore(tester);
      await tester.runAsync(() => store.setCalendarSystem('bs'));
      DateTime? opened;
      final data = _glance(store).rhythm(onOpenDay: (d) => opened = d)!;
      await tester.pumpWidget(
        planApp(
          store,
          home: Scaffold(body: Center(child: GlanceCard(title: 'Daily rhythm', data: data))),
        ),
      );
      final start = appCalendar.periodOf(kToday).start;
      final chart = tester.getRect(find.byKey(const Key('home-rhythm-chart')));
      final days = appCalendar.periodOf(kToday).daysInPeriod;
      await tester.tapAt(
        Offset(chart.left + chart.width * 3.5 / days, chart.center.dy),
      );
      await tester.pump();
      expect(opened, DateTime(start.year, start.month, start.day + 3));
    });
  });

  testWidgets('every card is as tall as the others, at any text size', (
    tester,
  ) async {
    final store = await planStore(tester, size: const Size(393, 2000));
    await tester.runAsync(() => store.setMonthlyLimit(30000));
    await addBill(tester, store, 'Internet', '2026-12-17', amount: 1200);
    await addBill(tester, store, 'Netflix', '2026-12-20', amount: 490);
    await addBill(tester, store, 'Water', '2026-12-24', amount: 300);
    final id = await tester.runAsync(
      () => store.addGoal(
        name: 'New phone',
        target: 45000,
        targetDate: '2027-09-01',
      ),
    );
    await tester.runAsync(() => store.addGoalMove('$id', 18500, date: kToday));
    store.loans = [
      _loan('Hari', 1200, due: DateTime(2026, 12, 20)),
      _loan('Sita', 500, borrowed: true),
    ];
    store.transactions = [
      for (var d = 1; d < 15; d++)
        txn('t$d', DateTime(2026, 12, d, 9), amount: 200.0 + d * 97 % 900),
      txn('x', kToday, amount: 300),
      txn('y', kToday, amount: 150, categoryId: 'transport'),
      txn('z', kToday, amount: 90, categoryId: 'shopping'),
    ];
    final g = _glance(store);
    final cards = [
      g.safeToSpend()!,
      g.today()!,
      g.rhythm()!,
      g.forecast()!,
      g.comingUp()!,
      g.goals()!,
      g.toSettle()!,
    ];
    for (final (scale, height) in [(1.0, 240.0), (1.3, null), (2.0, null)]) {
      await tester.pumpWidget(
        planApp(
          store,
          textScale: scale,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                spacing: 16,
                children: [
                  for (final c in cards) GlanceCard(title: 'Card', data: c),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final sizes = {
        for (final e in find.byType(GlanceCard).evaluate()) e.size!.height,
      };
      expect(sizes, hasLength(1), reason: 'text scale $scale: $sizes');
      if (height != null) expect(sizes.single, height);
      await shoot(tester, 'cards-$scale');
    }
  });

  group('stack', () {
    GlanceData plain(String name) => GlanceData(
      figure: name,
      unit: '',
      graphic: const SizedBox(),
      meta: 'note of $name',
    );
    Future<void> show(
      WidgetTester tester,
      List<String> names, {
      Future<String?> Function(String)? onEdit,
    }) async {
      final store = await planStore(tester, size: const Size(393, 800));
      await tester.pumpWidget(
        planApp(
          store,
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                CardStack(
                  onEdit: onEdit,
                  cards: [
                    for (final n in names)
                      (id: n, title: 'Title $n', data: plain(n)),
                  ],
                ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      );
    }

    final deck = find.byKey(const Key('home-card-stack'));

    testWidgets('one card at rest; swipes go round both ways', (tester) async {
      await show(tester, ['A', 'B', 'C']);
      expect(find.byType(GlanceBody), findsOneWidget);
      expect(tester.getSize(deck).height, 240, reason: 'one flat card');
      expect(find.text('Title A'), findsOneWidget);

      await tester.fling(deck, const Offset(-120, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text('Title B'), findsOneWidget);
      expect(find.byType(GlanceBody), findsOneWidget);

      await tester.fling(deck, const Offset(120, 0), 900);
      await tester.pumpAndSettle();
      await tester.fling(deck, const Offset(120, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text('Title C'), findsOneWidget);
    });

    testWidgets('never more than two cards, and a short drag goes back', (
      tester,
    ) async {
      await show(tester, ['A', 'B', 'C', 'D']);
      final drag = await tester.startGesture(tester.getCenter(deck));
      await drag.moveBy(const Offset(-30, 0));
      await drag.moveBy(const Offset(-60, 0));
      await tester.pump();
      expect(find.byType(GlanceBody), findsNWidgets(2));
      await tester.pump(const Duration(milliseconds: 300));
      await drag.up();
      await tester.pumpAndSettle();
      expect(find.text('Title A'), findsOneWidget);
      expect(find.byType(GlanceBody), findsOneWidget);
    });

    testWidgets('the card stays still while its content slides', (
      tester,
    ) async {
      await show(tester, ['A', 'B']);
      final card = find.descendant(of: deck, matching: find.byType(AppCard));
      final at = tester.getRect(card);
      final drag = await tester.startGesture(tester.getCenter(deck));
      await tester.pump(const Duration(milliseconds: 400));
      await drag.moveBy(const Offset(-30, 0));
      await drag.moveBy(const Offset(-80, 0));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getRect(card), at);
      expect(find.text('note of B'), findsOneWidget);
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('dots stand under the card, the shown one wide', (
      tester,
    ) async {
      final dots = find.byKey(const Key('home-stack-dots'));
      List<double> widths() => [
        for (final e in find
            .descendant(of: dots, matching: find.byType(AnimatedContainer))
            .evaluate())
          e.size!.width,
      ];
      await show(tester, ['A', 'B']);
      // The second one's 6 beside it are a gap.
      expect(widths(), [18, 6 + 6]);
      expect(
        tester.getTopLeft(dots).dy,
        greaterThan(tester.getRect(find.byType(AppCard)).bottom),
      );
      await tester.fling(deck, const Offset(-120, 0), 900);
      await tester.pumpAndSettle();
      expect(widths(), [6, 6 + 18]);
    });

    testWidgets('a vertical drag scrolls Home', (tester) async {
      await show(tester, ['A', 'B']);
      final before = tester.getTopLeft(deck).dy;
      await tester.drag(deck, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(deck).dy, lessThan(before - 50));
    });

    testWidgets('a hold edits, and the card picked there is shown', (
      tester,
    ) async {
      final asked = <String>[];
      await show(
        tester,
        ['A', 'B', 'C'],
        onEdit: (id) async {
          asked.add(id);
          return 'C';
        },
      );
      await tester.longPress(deck);
      await tester.pumpAndSettle();
      expect(asked, ['A']);
      expect(find.text('Title C'), findsOneWidget);
    });

    testWidgets('the front card stays when others come and go', (tester) async {
      await show(tester, ['A', 'B', 'C']);
      await tester.fling(deck, const Offset(-120, 0), 900);
      await tester.pumpAndSettle();
      await show(tester, ['X', 'A', 'B']);
      await tester.pumpAndSettle();
      expect(find.text('Title B'), findsOneWidget);
      await show(tester, ['X', 'A']);
      await tester.pumpAndSettle();
      expect(find.text('Title X'), findsOneWidget);
    });
  });

  testWidgets('Home: apart by default, one place when stacked', (tester) async {
    final store = await planStore(tester, size: const Size(393, 2600));
    final now = DateTime.now();
    await tester.runAsync(() => store.setMonthlyLimit(30000));
    await tester.runAsync(
      () => store.setHomeLayout([
        for (final s in defaultHomeLayout()) s.copyWith(visible: true),
      ]),
    );
    store.transactions = [txn('a', now, amount: 100)];
    Widget home() =>
        planApp(store, home: Scaffold(body: HomeScreen(onAdd: () {})));
    await tester.pumpWidget(home());
    await tester.pumpAndSettle();
    expect(find.byType(CardStack), findsNothing);
    expect(find.byType(SafeToSpendCard), findsOneWidget);
    expect(find.byKey(const Key('home-today-card')), findsOneWidget);
    // Switched on, but with nothing to show.
    expect(find.text('To settle'), findsNothing);
    expect(find.text('Goals'), findsNothing);
    await shoot(tester, 'home-apart');

    await tester.runAsync(
      () => store.setHomeLayout(
        withHomeStack(store.homeLayout, [
          for (final s in store.homeLayout)
            if (s.section.stacks) s.section,
        ]),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CardStack), findsOneWidget);
    expect(find.byType(SafeToSpendCard), findsNothing);
    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.byType(GlanceBody), findsOneWidget);
    await shoot(tester, 'home-stacked');
    if (_shots.isNotEmpty) {
      final drag = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('home-card-stack'))),
      );
      await drag.moveBy(const Offset(-20, 0));
      await drag.moveBy(const Offset(-170, 0));
      await tester.pump();
      await shoot(tester, 'home-swiping');
      await drag.up();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    }
  });

  group('stack layout', () {
    const today = HomeSection.todayRing, rhythm = HomeSection.rhythm;
    const forecast = HomeSection.forecast, recent = HomeSection.recent;
    List<HomeSection> order(List<HomeSectionSetting> l) => [
      for (final s in l) s.section,
    ];
    bool visible(List<HomeSectionSetting> l, HomeSection s) =>
        l.firstWhere((e) => e.section == s).visible;

    test('its cards stand together and move as one row', () {
      final l = withHomeStack(defaultHomeLayout(), [rhythm, today]);
      expect(homeStackOf(l), [rhythm, today]);
      expect(order(l).indexOf(today), order(l).indexOf(rhythm) + 1);
      expect(decodeHomeLayout(encodeHomeLayout(l)), l);
      final rows = homeRows(l);
      final at = rows.indexWhere((r) => r.first.stacked);
      expect(rows[at], hasLength(2));
      final moved = moveHomeSectionInLayout(l, at, 1);
      expect(order(moved).take(3), [HomeSection.balance, rhythm, today]);
      expect(order(moved), hasLength(HomeSection.values.length));
    });

    test('taken out leaves Home; shown separately keeps its place', () {
      final l = withHomeStack(defaultHomeLayout(), [today, rhythm, forecast]);
      final out = withHomeStack(l, [today, forecast]);
      expect(homeStackOf(out), [today, forecast]);
      expect(visible(out, rhythm), isFalse);
      final apart = withHomeStack(l, const [], keep: true);
      expect(homeStackOf(apart), isEmpty);
      expect(visible(apart, rhythm), isTrue);
      expect(apart, hasLength(HomeSection.values.length));
    });

    test('a hidden card is not stacked, and only small cards are', () {
      final l = withHomeStack(defaultHomeLayout(), [today, rhythm]);
      final hidden = normalizeHomeLayout([
        for (final s in l) s.section == today ? s.copyWith(visible: false) : s,
      ]);
      expect(homeStackOf(hidden), [rhythm]);
      final odd = normalizeHomeLayout([
        for (final s in l) s.section == recent ? s.copyWith(stacked: true) : s,
      ]);
      expect(homeStackOf(odd), [today, rhythm]);
    });
  });

  testWidgets('the old one-switch stack is carried over', (tester) async {
    SharedPreferences.setMockInitialValues({
      'expense_meta_v1': jsonEncode({
        'home_stack_v1': true,
        'home_layout_v1': jsonEncode([
          {'id': 'balance', 'visible': true},
          {'id': 'safeToSpend', 'visible': true},
          {'id': 'todayRing', 'visible': true},
          {'id': 'rhythm', 'visible': false},
          {'id': 'forecast', 'visible': true},
        ]),
      }),
    });
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    expect(homeStackOf(store.homeLayout), [
      HomeSection.safeToSpend,
      HomeSection.todayRing,
      HomeSection.forecast,
    ]);
  });

  testWidgets('Edit home and Edit stack: add, take out, undo, apart, reset', (
    tester,
  ) async {
    final store = await planStore(tester, size: const Size(393, 1400));
    store.transactions = [txn('a', DateTime.now(), amount: 100)];
    await tester.pumpWidget(planApp(store, home: const EditHomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Stack small cards'), findsNothing);
    await tester.tap(find.text('Card stack'));
    await tester.pumpAndSettle();
    expect(find.text('Edit stack'), findsOneWidget);

    Future<void> move(HomeSection s) async {
      await tester.tap(find.byKey(Key('stack-move-${s.id}')));
      await settle(tester);
    }

    await move(HomeSection.todayRing);
    expect(find.textContaining('One card stands alone'), findsOneWidget);
    await move(HomeSection.rhythm);
    await move(HomeSection.forecast);
    List<HomeSection> stack() => homeStackOf(store.homeLayout);
    expect(stack(), [
      HomeSection.todayRing,
      HomeSection.rhythm,
      HomeSection.forecast,
    ]);
    await shoot(tester, 'stack-sheet');

    await move(HomeSection.rhythm);
    expect(stack(), [HomeSection.todayRing, HomeSection.forecast]);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(stack(), hasLength(3));

    // Drag the first row below the second.
    final handle = find.bySemanticsLabel('Reorder Today').hitTestable();
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 8; i++) {
      await drag.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await drag.up();
    await settle(tester);
    expect(stack().first, HomeSection.rhythm);

    final reloaded = ExpenseStore();
    await tester.runAsync(reloaded.load);
    expect(homeStackOf(reloaded.homeLayout), stack());

    await tester.tap(find.byKey(const Key('stack-done')));
    await tester.pumpAndSettle();
    expect(find.text('Daily rhythm, Today, Forecast'), findsOneWidget);
    await shoot(tester, 'edit-home');

    await tester.tap(find.text('Card stack'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('stack-apart')));
    await settle(tester);
    expect(find.text('Edit stack'), findsNothing);
    expect(stack(), isEmpty);
    expect(
      store.homeLayout
          .firstWhere((s) => s.section == HomeSection.rhythm)
          .visible,
      isTrue,
    );
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(stack(), hasLength(3));

    await tester.tap(find.byKey(const Key('edit-home-reset')));
    await settle(tester);
    expect(stack(), isEmpty);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(stack(), hasLength(3));
    expect(tester.takeException(), isNull);
  });
}
