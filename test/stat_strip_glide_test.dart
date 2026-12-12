import 'package:expense/format.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/rolling_amount.dart';
import 'package:expense/widgets/stat_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The money bar glides a number that does not fit, once, and otherwise stays
/// still. (The test font is as wide as it is tall, so only small amounts fit.)
void main() {
  tearDown(() => setDisplaySymbol('रू'));
  const red = Color(0xFFC62828);

  Widget app(
    Widget strip, {
    bool reduce = false,
    bool tickers = true,
    double textScale = 1,
  }) => MaterialApp(
    theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(400, 800),
        disableAnimations: reduce,
        textScaler: TextScaler.linear(textScale),
      ),
      child: TickerMode(
        enabled: tickers,
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(alignment: Alignment.topCenter, child: strip),
          ),
        ),
      ),
    ),
  );

  StatStrip strip(List<double> values, {bool masked = false}) => StatStrip(
    masked: masked,
    items: [
      StatItem('Spent', values[0], red),
      StatItem('Income', values[1], red),
      StatItem('Net', values[2], red, negative: values[2] > 100000),
    ],
  );

  Future<void> surface(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  final glide = find.byKey(const Key('stat-glide'));
  double offset(WidgetTester tester) => tester
      .widget<Transform>(
        find
            .descendant(of: glide.first, matching: find.byType(Transform))
            .first,
      )
      .transform
      .getTranslation()
      .x;
  bool running(WidgetTester tester) => tester.binding.transientCallbackCount > 0;

  testWidgets('every amount fits: nothing glides, no ticker runs', (
    tester,
  ) async {
    await surface(tester, 393);
    await tester.pumpWidget(app(strip([5, 9, 7])));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 700));
    expect(glide, findsNothing);
    expect(running(tester), isFalse);
  });

  for (final width in [360.0, 393.0]) {
    for (final symbol in ['रू', 'A\$']) {
      testWidgets('plays once and stops: $symbol $width', (tester) async {
        await surface(tester, width);
        setDisplaySymbol(symbol);
        await tester.pumpWidget(app(strip([0, 95, 13416968.5])));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(glide, findsOneWidget, reason: 'only the long cell glides');
        expect(running(tester), isTrue);
        expect(offset(tester), closeTo(0, 0.5), reason: 'starts at the beginning');
        // Holds 900 ms, then moves.
        await tester.pump(const Duration(milliseconds: 800));
        expect(offset(tester), closeTo(0, 0.5));
        await tester.pump(const Duration(milliseconds: 600));
        expect(offset(tester), lessThan(0));
        // Reaches the end and holds, then returns and rests at the start.
        await tester.pump(const Duration(milliseconds: 2500));
        final atEnd = offset(tester);
        expect(atEnd, lessThan(-5));
        await tester.pump(const Duration(milliseconds: 4000));
        await tester.pump(const Duration(milliseconds: 4000));
        expect(offset(tester), closeTo(0, 0.5));
        expect(running(tester), isFalse, reason: 'never loops');
        await tester.pump(const Duration(seconds: 10));
        expect(offset(tester), closeTo(0, 0.5));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('cells share one size, not below 0.82', (tester) async {
    await surface(tester, 360);
    await tester.pumpWidget(app(strip([0, 95, 13416968.5])));
    await tester.pump();
    final sizes = {
      for (final r in tester.widgetList<RollingAmount>(
        find.byType(RollingAmount),
      ))
        r.digitsStyle.fontSize!,
    };
    expect(sizes.length, 1);
    expect(sizes.single, closeTo(17 * 0.82, 0.01));
    await tester.pumpAndSettle();
  });

  testWidgets('a hidden tab does not play; selecting it does', (tester) async {
    await surface(tester, 360);
    await tester.pumpWidget(
      app(strip([0, 95, 13416968.5]), tickers: false),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(running(tester), isFalse);
    expect(offset(tester), closeTo(0, 0.5));
    await tester.pumpWidget(app(strip([0, 95, 13416968.5])));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(running(tester), isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('a changed amount replays after the roll; a tap replays', (
    tester,
  ) async {
    await surface(tester, 360);
    await tester.pumpWidget(app(strip([0, 95, 13416968.5])));
    await tester.pumpAndSettle();
    expect(running(tester), isFalse);
    await tester.pumpWidget(app(strip([0, 950, 13416969.5])));
    await tester.pump(const Duration(milliseconds: 100));
    // Rolling now; the glide waits for the roll to end.
    expect(offset(tester), closeTo(0, 0.5));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    expect(running(tester), isTrue);
    await tester.pumpAndSettle();
    expect(running(tester), isFalse);
    await tester.tap(glide.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(running(tester), isTrue);
    await tester.pumpAndSettle();
    expect(offset(tester), closeTo(0, 0.5));
  });

  testWidgets('reduced motion shrinks until everything fits, no glide', (
    tester,
  ) async {
    await surface(tester, 360);
    await tester.pumpWidget(
      app(strip([0, 95, 13416968.5]), reduce: true),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(glide, findsNothing);
    expect(running(tester), isFalse);
    final size = tester
        .widget<RollingAmount>(find.byType(RollingAmount).first)
        .digitsStyle
        .fontSize!;
    expect(size, lessThan(17 * 0.82));
    final cell = (360 - 40 - 2) / 3 - 32;
    for (var i = 0; i < 3; i++) {
      expect(
        tester.getSize(find.byType(RollingAmount).at(i)).width,
        lessThanOrEqualTo(cell + 0.5),
      );
    }
  });

  testWidgets('hidden balance never glides', (tester) async {
    await surface(tester, 360);
    await tester.pumpWidget(
      app(strip([0, 95, 13416968.5], masked: true)),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(glide, findsNothing);
    expect(running(tester), isFalse);
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('the height is the same at every size: x$scale', (
      tester,
    ) async {
      await surface(tester, 360);
      final heights = <double>[];
      final baselines = <double>[];
      for (final values in [
        [5.0, 9.0, 7.0],
        [0.0, 95.0, 13416968.5],
        [0.0, 95.0, 1234.0],
      ]) {
        await tester.pumpWidget(app(strip(values), textScale: scale));
        await tester.pump();
        heights.add(tester.getSize(find.byType(StatStrip)).height);
        baselines.add(tester.getRect(find.byType(RollingAmount).first).bottom -
            tester.getRect(find.byType(StatStrip)).top);
        await tester.pumpAndSettle();
      }
      expect(heights.toSet().length, 1, reason: '$heights');
      expect(
        baselines.map((b) => b.toStringAsFixed(1)).toSet().length,
        lessThanOrEqualTo(2),
        reason: '$baselines',
      );
    });
  }

  testWidgets('a long amount is read in full', (tester) async {
    await surface(tester, 360);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(strip([0, 95, 13416968.5])));
    await tester.pump();
    expect(find.bySemanticsLabel('−रू 13,416,968.50'), findsOneWidget);
    await tester.pumpAndSettle();
    handle.dispose();
  });
}
