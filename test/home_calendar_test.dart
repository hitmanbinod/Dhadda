// Home's Spending calendar: the week and day figures, the month opening in
// place, picking a day, and sharing the card stack.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/app_dates.dart';
import 'package:expense/home_glance.dart';
import 'package:expense/home_layout.dart';
import 'package:expense/month_dots.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/card_stack.dart';
import 'package:expense/widgets/glance_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

/// Set to a folder to write what the card looks like.
const _shots = String.fromEnvironment('SHOTS');

MonthDots _dots(ExpenseStore store, {DateTime? now, DateTime? month}) {
  final day = now ?? kToday;
  return MonthDots.of(
    store.transactions,
    appCalendar.periodOf(month ?? day),
    day,
  );
}

GlanceData _data(
  ExpenseStore store, {
  DateTime? month,
  AppColors? colors,
  ValueChanged<DateTime>? onOpenDay,
}) {
  final period = appCalendar.periodOf(month ?? kToday);
  return HomeGlance(
    store: store,
    colors: colors ?? AppColors.dark,
    period: period,
    now: kToday,
    days: MonthDays.of(store.ledgerTransactions, period, kToday),
    safe: null,
  ).calendar(onOpenDay: onOpenDay)!;
}

/// Tuesday 15 December 2026 is today: Dec 13 to 15 is this week so far.
void _fill(ExpenseStore store) => store.transactions = [
  for (var i = 0; i < 80; i++)
    if (i % 4 != 3)
      txn('d$i', DateTime(2026, 12, 12 - i, 9), amount: 150.0 + i * 377 % 1900),
  txn('sun', DateTime(2026, 12, 13, 9), amount: 400),
  txn('mon', DateTime(2026, 12, 14, 9), amount: 1200),
  txn('mon2', DateTime(2026, 12, 14, 20), amount: 300.5),
];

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
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & tester.view.physicalSize);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  group('figures', () {
    testWidgets('this week to today beside last week to the same day', (
      tester,
    ) async {
      final store = await planStore(tester);
      store.transactions = [
        txn('a', DateTime(2026, 12, 13, 9), amount: 500),
        txn('b', DateTime(2026, 12, 15, 23), amount: 250.25),
        // Last week: Sunday and Tuesday count, Friday does not yet.
        txn('c', DateTime(2026, 12, 6, 9), amount: 300),
        txn('d', DateTime(2026, 12, 8, 9), amount: 200),
        txn('e', DateTime(2026, 12, 11, 9), amount: 9000),
        // Entered ahead: not spent yet.
        txn('f', DateTime(2026, 12, 18, 9), amount: 7000),
      ];
      final d = _dots(store);
      expect(d.label, 'This week');
      expect(d.weekCents, 75025);
      expect(d.note, '50% more than last week');
      expect(d.week, 2);
      expect(d.days[d.today].date, DateTime(2026, 12, 15));
      expect(d.days.where((x) => x.future).first.date.day, 16);
      expect(d.days.firstWhere((x) => x.number == 18).cents, 0);
    });

    testWidgets('says so when there is nothing to compare', (tester) async {
      final store = await planStore(tester);
      expect(_dots(store).note, 'Nothing spent yet');
      expect(_dots(store).weekCents, 0);
      store.transactions = [txn('a', kToday)];
      expect(_dots(store).note, '');
      store.transactions = [
        txn('a', kToday),
        txn('b', DateTime(2026, 12, 7, 9)),
      ];
      expect(_dots(store).note, 'Same as last week');
      store.transactions = [
        txn('a', kToday, amount: 90000),
        txn('b', DateTime(2026, 12, 7, 9), amount: 1),
      ];
      expect(_dots(store).note, 'Far more than last week');
    });

    testWidgets('a past month names its biggest week, whole', (tester) async {
      final store = await planStore(tester);
      store.transactions = [
        txn('a', DateTime(2026, 11, 3, 9), amount: 800),
        txn('b', DateTime(2026, 11, 30, 9), amount: 500),
        // The same week as Nov 30, already December.
        txn('c', DateTime(2026, 12, 2, 9), amount: 400),
        txn('income', DateTime(2026, 11, 3, 9)),
      ];
      final d = _dots(store, month: DateTime(2026, 11, 9));
      expect(d.label, 'Biggest week');
      expect(d.weekCents, 130000);
      expect(d.week, 0);
      expect(d.note, 'Nov 1 – 7');
      expect(d.today, -1);
      expect(d.rows, 5);
      final last = d.days.last;
      expect((last.date, last.outside), (DateTime(2026, 12, 5), true));

      store.transactions = [];
      final empty = _dots(store, month: DateTime(2026, 11, 9));
      expect((empty.label, empty.note), ('November', 'Nothing spent'));
      expect(empty.week, -1);
    });

    testWidgets('rent does not flatten the other days', (tester) async {
      final store = await planStore(tester);
      store.transactions = [
        for (var i = 1; i < 30; i++)
          txn('$i', DateTime(2026, 12, 15 - i, 9), amount: 100.0 + i % 10 * 10),
        txn('rent', DateTime(2026, 12, 1, 8), amount: 50000),
      ];
      final d = _dots(store).days;
      expect(d.firstWhere((x) => x.number == 1 && !x.outside).size, 1);
      expect(d.firstWhere((x) => x.number == 14).size, greaterThan(0.5));
    });

    testWidgets('BS months start on their own weekday', (tester) async {
      final store = await planStore(tester);
      await tester.runAsync(() => store.setCalendarSystem('bs'));
      final month = appCalendar.periodOf(kToday);
      final d = _dots(store);
      expect(d.days.length % 7, 0);
      expect(d.days.first.date.weekday, DateTime.sunday);
      final inside = d.days.where((x) => !x.outside).toList();
      expect(inside, hasLength(month.daysInPeriod));
      expect(inside.first.date, month.start);
      expect(inside.last.number, month.daysInPeriod);
      expect(d.days[d.today].number, appDayOfMonth(kToday));
    });

    testWidgets('a month to come has no card', (tester) async {
      final store = await planStore(tester);
      final period = appCalendar.periodOf(DateTime(2027, 2));
      final glance = HomeGlance(
        store: store,
        colors: AppColors.dark,
        period: period,
        now: kToday,
        days: MonthDays.of(const [], period, kToday),
        safe: null,
      );
      expect(glance.calendar(), isNull);
    });
  });

  final card = find.byKey(const Key('home-calendar'));
  final close = find.byKey(const Key('home-calendar-close'));

  /// The middle of a day of December in the open month.
  Offset day(WidgetTester tester, int number, {int lead = 2}) {
    final box = tester.getRect(card).deflate(16);
    final i = lead + number - 1;
    return Offset(
      box.left + (i % 7 + 0.5) * box.width / 7,
      box.top + 114 + (i ~/ 7 + 0.5) * 48,
    );
  }

  Future<ExpenseStore> show(
    WidgetTester tester, {
    double above = 0,
    double below = 1200,
    double scale = 1,
    Size size = const Size(393, 852),
    Brightness brightness = Brightness.dark,
    DateTime? month,
    String cal = 'ad',
    bool hide = false,
    ValueChanged<DateTime>? onOpenDay,
    bool stacked = false,
  }) async {
    final store = await planStore(tester, size: size);
    if (cal == 'bs') {
      await tester.runAsync(() => store.setCalendarSystem('bs'));
    }
    store.hideBalance = hide;
    _fill(store);
    final data = _data(store, month: month, onOpenDay: onOpenDay);
    await tester.pumpWidget(
      planApp(
        store,
        brightness: brightness,
        textScale: scale,
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SizedBox(height: above),
              if (stacked)
                CardStack(
                  onEdit: (id) async => id,
                  cards: [
                    (id: 'c', title: 'Spending calendar', data: data),
                    (
                      id: 'o',
                      title: 'Other',
                      data: const GlanceData(
                        figure: 'Other',
                        unit: '',
                        graphic: SizedBox(),
                        note: 'note',
                      ),
                    ),
                  ],
                )
              else
                GlanceCard(data: data),
              SizedBox(height: below),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('closed as tall as the others, opens and closes in place', (
    tester,
  ) async {
    await show(tester);
    final frame = find.byType(GlanceCard);
    expect(tester.getSize(frame).height, 156);
    expect(find.text('This week'), findsOneWidget);
    await shoot(tester, 'cal-closed');

    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midway = tester.getSize(frame).height;
    expect(midway, inExclusiveRange(156, 390));
    await tester.pumpAndSettle();
    // December 2026 stands on five rows.
    expect(tester.getSize(frame).height, 2 + 32 + 124 + 5 * 48 - 8);
    await shoot(tester, 'cal-open');

    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(tester.getSize(frame).height, 156);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a day shows its own figure and opens its entries', (
    tester,
  ) async {
    DateTime? opened;
    await show(tester, onOpenDay: (d) => opened = d);
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    expect(find.text('2 entries'), findsOneWidget);
    await shoot(tester, 'cal-day');
    await tester.tap(find.byKey(const Key('home-calendar-entries')));
    expect(opened, DateTime(2026, 12, 14));

    // Days to come and other months' days are not picked.
    await tester.tapAt(day(tester, 20));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    await tester.tapAt(day(tester, 0));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);

    // Nothing spent today: said, and nothing to open.
    await tester.tapAt(day(tester, 15));
    await tester.pumpAndSettle();
    expect(find.text('Nothing spent'), findsOneWidget);
    expect(find.byKey(const Key('home-calendar-entries')), findsNothing);

    // Again gives the week back.
    await tester.tapAt(day(tester, 15));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);

    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
  });

  testWidgets('coming back to Home finds nothing marked', (tester) async {
    final store = await planStore(tester, size: const Size(393, 852));
    _fill(store);
    final data = _data(store, onOpenDay: (_) {});
    Widget home(int tab) => planApp(
      store,
      home: Scaffold(
        body: IndexedStack(
          index: tab,
          children: [
            ListView(
              padding: const EdgeInsets.all(20),
              children: [GlanceCard(data: data)],
            ),
            const Text('History'),
          ],
        ),
      ),
    );
    await tester.pumpWidget(home(0));
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    await tester.pumpWidget(home(1));
    await tester.pumpWidget(home(0));
    expect(find.text('Mon, Dec 14'), findsNothing);
    expect(find.text('This week'), findsOneWidget);
    // Still open, where it was left.
    expect(tester.getSize(find.byType(GlanceCard)).height, 390);
  });

  testWidgets('opened low on the page, it comes into view', (tester) async {
    await show(tester, above: 560);
    final before = tester.getTopLeft(card).dy;
    await tester.tap(card);
    await tester.pumpAndSettle();
    final box = tester.getRect(card);
    expect(box.top, lessThan(before));
    expect(box.bottom, lessThan(852 - 70));
    expect(tester.takeException(), isNull);
  });

  for (final still in [false, true]) {
    testWidgets('on Home it opens in one scroll and the page stays put, '
        '${still ? 'without' : 'with'} motion', (tester) async {
      final store = await planStore(tester, size: const Size(393, 700));
      _fill(store);
      await tester.runAsync(
        () => store.setHomeLayout([
          for (final s in defaultHomeLayout())
            if (s.section == HomeSection.balance ||
                s.section == HomeSection.stats)
              s
            else if (s.section != HomeSection.calendar)
              s.copyWith(visible: false),
          const HomeSectionSetting(
            section: HomeSection.calendar,
            visible: true,
          ),
        ]),
      );
      final offsets = <double>[];
      var ends = 0;
      await tester.pumpWidget(
        planApp(
          store,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still),
              child: Scaffold(
                body: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n is ScrollUpdateNotification) {
                      offsets.add(n.metrics.pixels);
                    }
                    if (n is ScrollEndNotification) ends++;
                    return false;
                  },
                  child: HomeScreen(onAdd: () {}, now: () => kToday),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(card);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(offsets, isNotEmpty);
      expect(offsets, [...offsets]..sort(), reason: 'never back');
      expect(ends, 1);
      expect(
        offsets.last,
        greaterThanOrEqualTo(TopBarTokens.collapseRange - 0.5),
      );
      expect(tester.getRect(card).bottom, lessThan(700 - 70));
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(tester.getSize(card).height, 154);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('also when it is the last thing on the page', (tester) async {
    await show(tester, above: 640, below: 120);
    final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
    page.position.jumpTo(page.position.maxScrollExtent);
    await tester.pump();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.getRect(card).bottom, lessThan(852 - 70));
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(page.position.outOfRange, isFalse);
  });

  testWidgets('a page that has room stays where it is', (tester) async {
    await show(tester, above: 40);
    final before = tester.getTopLeft(card).dy;
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(card).dy, before);
  });

  testWidgets('in the stack: opens the card, a swipe closes it', (
    tester,
  ) async {
    await show(tester, stacked: true);
    final deck = find.byKey(const Key('home-card-stack'));
    expect(tester.getSize(deck).height, 156);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.getSize(deck).height, 390);
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    await shoot(tester, 'cal-stack');

    await tester.fling(deck, const Offset(-120, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('note'), findsOneWidget);
    expect(tester.getSize(deck).height, 156);

    await tester.fling(deck, const Offset(120, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    expect(tester.getSize(deck).height, 156);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden amounts stay hidden, everywhere it speaks', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester, hide: true);
    expect(find.textContaining('1,900'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('1,900')), findsNothing);
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.textContaining('1,500'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('1,500')), findsNothing);
    handle.dispose();
  });

  testWidgets('a screen reader opens it, picks a day and closes it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    final shut = tester.getSemantics(
      find.bySemanticsLabel(RegExp('This week')),
    );
    expect(shut.label, contains('than last week'));
    tester.semantics.tap(find.semantics.byLabel(RegExp('^This week')));
    await tester.pumpAndSettle();
    final monday = find.semantics.byLabel(
      RegExp(r'^Dec 14 · Mon, .*2 entries'),
    );
    expect(monday, findsOne);
    expect(find.semantics.byLabel(RegExp('^Dec 16')), findsNothing);
    tester.semantics.tap(monday);
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    tester.semantics.tap(find.semantics.byLabel('Close the month'));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('without motion it is simply open', (tester) async {
    final store = await planStore(tester);
    _fill(store);
    await tester.pumpWidget(
      planApp(
        store,
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Scaffold(
            body: ListView(children: [GlanceCard(data: _data(store))]),
          ),
        ),
      ),
    );
    await tester.tap(card);
    await tester.pump();
    expect(tester.getSize(find.byType(GlanceCard)).height, 390);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('fits narrow phones, big text and long amounts', (tester) async {
    for (final (name, width, scale, cal, light, month) in [
      ('360', 360.0, 1.0, 'ad', true, null),
      ('360-big', 360.0, 1.3, 'bs', true, null),
      ('320-huge', 320.0, 2.0, 'bs', false, null),
      ('wide', 800.0, 1.0, 'ad', true, null),
      ('past', 393.0, 1.0, 'bs', true, DateTime(2026, 11, 20)),
      ('six', 393.0, 1.0, 'ad', false, DateTime(2026, 8, 20)),
    ]) {
      await show(
        tester,
        size: Size(width, 1100),
        scale: scale,
        cal: cal,
        month: month,
        brightness: light ? Brightness.light : Brightness.dark,
      );
      expect(tester.takeException(), isNull, reason: name);
      await shoot(tester, 'cal-$name-closed');
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: name);
      await shoot(tester, 'cal-$name-open');
      await tester.pumpWidget(const SizedBox());
      setAppCalendar('ad');
    }
  });

  test('off until switched on, and it can join the stack', () {
    const s = HomeSection.calendar;
    expect(s.title, 'Spending calendar');
    expect(s.stacks, isTrue);
    expect(
      defaultHomeLayout().firstWhere((e) => e.section == s).visible,
      isFalse,
    );
    final old = decodeHomeLayout('[{"id":"balance","visible":true}]');
    expect(old.firstWhere((e) => e.section == s).visible, isFalse);
  });
}
