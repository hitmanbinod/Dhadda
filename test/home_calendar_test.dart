// Home's Spending calendar: the week and day figures, two months in the same
// card, picking a day in either, and sharing the card stack.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/app_dates.dart';
import 'package:expense/home_glance.dart';
import 'package:expense/home_layout.dart';
import 'package:expense/month_dots.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/palette.dart';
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

    testWidgets('two months read by one measure, totals as on Home', (
      tester,
    ) async {
      final store = await planStore(tester);
      store.transactions = [
        txn('a', DateTime(2026, 12, 14, 9), amount: 1000),
        // Entered ahead: Home's Spent counts it, so the month does too.
        txn('b', DateTime(2026, 12, 28, 9), amount: 50.5),
        txn('c', DateTime(2026, 11, 10, 9), amount: 500),
        txn('d', DateTime(2026, 11, 30, 9), amount: 25),
      ];
      final d = _dots(store);
      final before = MonthDots.of(
        store.transactions,
        appCalendar.periodOf(DateTime(2026, 11, 30)),
        kToday,
        top: d.top,
      );
      expect((d.name, d.monthCents), ('December', 105050));
      expect((before.name, before.monthCents), ('November', 52500));
      expect(before.days.firstWhere((x) => x.number == 10).size, 0.5);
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

  /// The middle of a day in the open card: December 2026 on the right, or
  /// November, which starts on a Sunday, on the left.
  Offset day(WidgetTester tester, int number, {bool november = false}) {
    final box = tester.getRect(card).deflate(kGlancePadding.left);
    final i = (november ? 0 : 2) + number - 1;
    final half = (box.width - 21) / 2;
    final column = (half - 6 * 3) / 7 + 3;
    return Offset(
      box.left + (november ? 0 : half + 21) + (i % 7 + 0.5) * column - 1.5,
      box.top + 66 + 11.5 + (i ~/ 7) * 26,
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tapAt(tester.getRect(card).centerRight - const Offset(60, 0));
    await tester.pumpAndSettle();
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
    await store.setHideBalance(hide);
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
                        meta: 'note',
                      ),
                    ),
                  ],
                )
              else
                GlanceCard(title: 'Spending calendar', data: data),
              SizedBox(height: below),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('opens two months at the same height, a tap beside closes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester);
    final frame = find.byType(GlanceCard);
    final before = tester.getRect(frame);
    expect(before.height, 240);
    expect(find.text('This week'), findsOneWidget);
    expect(find.semantics.byLabel(RegExp('^November')), findsNothing);
    await shoot(tester, 'cal-closed');

    await tester.tap(card);
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.getRect(frame), before);
      if (i == 8) await shoot(tester, 'cal-half');
    }
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel(RegExp('^November')), findsOne);
    expect(find.semantics.byLabel(RegExp('^December, .*spent')), findsOne);
    await shoot(tester, 'cal-open');

    // The months' names are beside the days.
    await tester.tapAt(tester.getTopLeft(card) + const Offset(40, 24));
    await tester.pumpAndSettle();
    expect(find.semantics.byLabel(RegExp('^November')), findsNothing);
    expect(tester.getRect(frame), before);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('a day turns the card back with its own figure', (tester) async {
    DateTime? opened;
    await show(tester, onOpenDay: (d) => opened = d);
    final entries = find.byKey(const Key('home-calendar-entries'));
    await open(tester);
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    expect(find.text('2 entries'), findsOneWidget);
    await shoot(tester, 'cal-day');
    await tester.tap(entries);
    expect(opened, DateTime(2026, 12, 14));

    // The month before answers the same way, and stands on the right then.
    await open(tester);
    await tester.tapAt(day(tester, 12, november: true));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 150));
    await shoot(tester, 'cal-november-half');
    await tester.pumpAndSettle();
    expect(find.text('Thu, Nov 12'), findsOneWidget);
    await shoot(tester, 'cal-november');
    await tester.tap(entries);
    expect(opened, DateTime(2026, 11, 12));
    await open(tester);
    await shoot(tester, 'cal-november-open');

    // A day to come is not picked: the card closes as it was.
    await tester.tapAt(day(tester, 20));
    await tester.pumpAndSettle();
    expect(find.text('Thu, Nov 12'), findsOneWidget);

    // Nothing spent today: said, and nothing to open.
    await open(tester);
    await tester.tapAt(day(tester, 15));
    await tester.pumpAndSettle();
    expect(find.text('Nothing spent'), findsOneWidget);
    expect(entries, findsNothing);
    await open(tester);
    await shoot(tester, 'cal-empty-open');

    // Again gives the week back.
    await tester.tapAt(day(tester, 15));
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every day of both months can be tapped', (tester) async {
    await show(tester);
    for (final (november, last) in [(true, 30), (false, 15)]) {
      for (var n = 1; n <= last; n++) {
        await open(tester);
        await tester.tapAt(day(tester, n, november: november));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(RegExp(', ${november ? 'Nov' : 'Dec'} $n\$')),
          findsOneWidget,
        );
      }
    }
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
              children: [
                GlanceCard(title: 'Spending calendar', data: data),
              ],
            ),
            const Text('History'),
          ],
        ),
      ),
    );
    await tester.pumpWidget(home(0));
    await open(tester);
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    await tester.pumpWidget(home(1));
    await tester.pumpWidget(home(0));
    expect(find.text('Mon, Dec 14'), findsNothing);
    expect(find.text('This week'), findsOneWidget);
  });

  testWidgets('on Home nothing moves when it opens', (tester) async {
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
        const HomeSectionSetting(section: HomeSection.calendar, visible: true),
      ]),
    );
    var scrolled = 0;
    await tester.pumpWidget(
      planApp(
        store,
        home: Scaffold(
          body: NotificationListener<ScrollUpdateNotification>(
            onNotification: (_) {
              scrolled++;
              return false;
            },
            child: HomeScreen(onAdd: () {}, now: () => kToday),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final before = tester.getRect(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(tester.getRect(card), before);
    expect(scrolled, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in the stack: opens the card, a swipe closes it', (
    tester,
  ) async {
    await show(tester, stacked: true);
    final deck = find.byKey(const Key('home-card-stack'));
    expect(tester.getSize(deck).height, 240);
    await open(tester);
    expect(tester.getSize(deck).height, 240);
    await tester.tapAt(day(tester, 14));
    await tester.pumpAndSettle();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
    await open(tester);
    await shoot(tester, 'cal-stack');

    await tester.fling(deck, const Offset(-120, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('note'), findsOneWidget);
    expect(tester.getSize(deck).height, 240);

    await tester.fling(deck, const Offset(120, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    expect(tester.getSize(deck).height, 240);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hidden amounts stay hidden, everywhere it speaks', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await show(tester, hide: true);
    expect(find.textContaining('1,900'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('1,900')), findsNothing);
    await open(tester);
    expect(find.semantics.byLabel(RegExp(r'^December, .*\d')), findsNothing);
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
    expect(monday, findsNothing);
    tester.semantics.tap(find.semantics.byLabel('Spending calendar'));
    await tester.pumpAndSettle();
    expect(monday, findsOne);
    tester.semantics.tap(find.semantics.byLabel(RegExp('^November, ')));
    await tester.pumpAndSettle();
    expect(monday, findsNothing);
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
            body: ListView(
              children: [
                GlanceCard(title: 'Spending calendar', data: _data(store)),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(card);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tapAt(day(tester, 14));
    await tester.pump();
    await tester.pump();
    expect(find.text('Mon, Dec 14'), findsOneWidget);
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
