import 'package:expense/home_layout.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/widgets/safe_to_spend_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

const _data = SafeToSpend(
  plan: 30000,
  spent: 12000,
  reserved: 4500,
  left: 13500,
  daysLeft: 10,
  perDay: 1350,
  everydayToday: 0,
  over: false,
  hasPlan: true,
);

void main() {
  Widget card(
    SafeToSpend data, {
    bool hidden = false,
    VoidCallback? onTap,
    Brightness brightness = Brightness.dark,
    double textScale = 1,
  }) => Builder(
    builder: (context) => MaterialApp(
      home: MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: SafeToSpendCard(
              data: data,
              hidden: hidden,
              onTap: onTap ?? () {},
              onAddBudget: () {},
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> show(WidgetTester tester, Widget Function() build) async {
    final store = await planStore(tester, size: const Size(360, 800));
    final inner = build() as Builder;
    await tester.pumpWidget(
      planApp(
        store,
        home: Builder(
          builder: (context) => (inner.builder(context) as MaterialApp).home!,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('normal: per day, what is left and what bills take', (
    tester,
  ) async {
    var tapped = 0;
    await show(tester, () => card(_data, onTap: () => tapped++));
    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.text('/ day'), findsOneWidget);
    expect(find.textContaining('left this month'), findsOneWidget);
    expect(find.textContaining('4,500 in bills'), findsOneWidget);
    await tester.tap(find.text('Safe to spend'));
    expect(tapped, 1);
  });

  testWidgets('over plan: how far over, no daily figure', (tester) async {
    await show(
      tester,
      () => card(
        const SafeToSpend(
          plan: 30000,
          spent: 28000,
          reserved: 4300,
          left: -2300,
          daysLeft: 1,
          perDay: 0,
          everydayToday: 0,
          over: true,
          hasPlan: true,
        ),
      ),
    );
    expect(find.text('over plan'), findsOneWidget);
    expect(find.text('/ day'), findsNothing);
    expect(find.textContaining('1 day left'), findsOneWidget);
  });

  testWidgets('no budgets: asks for a plan, shows no figure', (tester) async {
    await show(
      tester,
      () => card(
        const SafeToSpend(
          plan: 0,
          spent: 100,
          reserved: 0,
          left: -100,
          daysLeft: 10,
          perDay: 0,
          everydayToday: 0,
          over: true,
          hasPlan: false,
        ),
      ),
    );
    expect(find.text('Set a monthly plan'), findsOneWidget);
    expect(find.text('Add budget'), findsOneWidget);
    expect(find.text('over plan'), findsNothing);
  });

  testWidgets('hidden amounts: figures masked, bar stays', (tester) async {
    await show(tester, () => card(_data, hidden: true));
    expect(find.textContaining('1,350'), findsNothing);
    expect(find.textContaining('4,500', findRichText: true), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PlanBarPainter,
      ),
      findsOneWidget,
    );
  });

  testWidgets('2x text does not overflow', (tester) async {
    await show(tester, () => card(_data, textScale: 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home: the card and Today give the same daily figure', (
    tester,
  ) async {
    final store = await planStore(tester, size: const Size(412, 2400));
    await tester.runAsync(() => store.setBudget('food', 30000));
    await tester.runAsync(
      () => store.setHomeLayout([
        for (final s in defaultHomeLayout()) s.copyWith(visible: true),
      ]),
    );
    final now = DateTime.now();
    store.transactions = [txn('a', now, amount: 100)];
    await tester.pumpWidget(
      planApp(store, home: Scaffold(body: HomeScreen(onAdd: () {}))),
    );
    await tester.pumpAndSettle();

    final safe = safeToSpendFor(store, now);
    final card = tester.widget<SafeToSpendCard>(find.byType(SafeToSpendCard));
    expect(card.data.perDay, safe.perDay);
    final left = safe.perDay - safe.everydayToday;
    expect(
      find.descendant(
        of: find.byKey(const Key('home-today-card')),
        matching: find.textContaining('left today'),
      ),
      findsOneWidget,
    );
    final footnote = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byKey(const Key('home-today-card')),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data ?? '')
        .firstWhere((t) => t.endsWith('left today'));
    expect(
      double.parse(footnote.replaceAll(RegExp(r'[^0-9.]'), '')),
      closeTo(left, 0.01),
    );

    // "See all" on Budgets opens Plan.
    await tester.tap(find.text('See all').first);
    await tester.pumpAndSettle();
    expect(find.byType(PlanScreen), findsOneWidget);
  });

  group('saved layouts', () {
    const old =
        '[{"id":"balance","visible":true},{"id":"categories","visible":true},'
        '{"id":"stats","visible":false},{"id":"recent","visible":true}]';

    test('a layout without the card gets it, visible, after Stats', () {
      final layout = decodeHomeLayout(old);
      final ids = [for (final s in layout) s.section];
      expect(
        ids.indexOf(HomeSection.safeToSpend),
        ids.indexOf(HomeSection.stats) + 1,
      );
      expect(layout[ids.indexOf(HomeSection.safeToSpend)].visible, isTrue);
      expect(ids.toSet().length, HomeSection.values.length);
    });

    test('once saved, a hidden card stays hidden and keeps its place', () {
      final layout = [
        for (final s in decodeHomeLayout(old))
          s.section == HomeSection.safeToSpend
              ? s.copyWith(visible: false)
              : s,
      ];
      expect(decodeHomeLayout(encodeHomeLayout(layout)), layout);
    });
  });
}
