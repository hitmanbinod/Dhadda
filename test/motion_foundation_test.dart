import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/haptics.dart';
import 'package:expense/theme/page_transition.dart';
import 'package:expense/theme/typography.dart';
import 'package:expense/widgets/meter_fill.dart';
import 'package:expense/widgets/money_text.dart';
import 'package:expense/widgets/rolling_amount.dart';
import 'package:expense/widgets/saved_check.dart';
import 'package:expense/widgets/spring_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {bool reduce = false, double scale = 1}) =>
    MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(body: Align(alignment: Alignment.topLeft, child: child)),
      ),
    );

double _baseline(WidgetTester tester, Finder f) {
  final box = tester.renderObject<RenderBox>(f);
  return box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
}

Finder _digit(String d) => find.byWidgetPredicate(
  (w) => w is RichText && w.text.toPlainText() == d,
);

void main() {
  setUp(MeterFill.resetForTest);

  group('RollingAmount at rest draws exactly like MoneyText', () {
    for (final entry in {
      'hero': AppType.heroAmount,
      'stat strip': AppType.statValue,
    }.entries) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('${entry.key} at text scale $scale', (tester) async {
          final style = entry.value;
          await tester.pumpWidget(
            _wrap(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MoneyText(value: 12345.5, digitsStyle: style),
                  RollingAmount(value: 12345.5, digitsStyle: style),
                  MoneyText(value: 450, digitsStyle: style, negative: true),
                  RollingAmount(value: 450, digitsStyle: style, negative: true),
                ],
              ),
              scale: scale,
            ),
          );
          final money = find.byType(MoneyText);
          expect(money, findsNWidgets(4));
          final first = money.at(0);
          final second = money.at(1);
          expect(tester.getSize(second), tester.getSize(first));
          expect(_baseline(tester, second), _baseline(tester, first));
          expect(
            tester.getSize(money.at(3)),
            tester.getSize(money.at(2)),
          );
          expect(_baseline(tester, money.at(3)), _baseline(tester, money.at(2)));
        });
      }
    }

    testWidgets('the roll keeps the same height and baseline as rest', (
      tester,
    ) async {
      final style = AppType.heroAmount;
      Widget amount(double v) => _wrap(
        RollingAmount(key: const Key('amt'), value: v, digitsStyle: style),
      );
      await tester.pumpWidget(amount(1234));
      final rest = tester.getSize(find.byKey(const Key('amt')));
      final restBase = _baseline(tester, find.byKey(const Key('amt')));
      await tester.pumpWidget(amount(1239));
      await tester.pump(const Duration(milliseconds: 150));
      final mid = tester.getSize(find.byKey(const Key('amt')));
      expect(mid.height, rest.height);
      expect(mid.width, rest.width);
      expect(_baseline(tester, find.byKey(const Key('amt'))), restBase);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byKey(const Key('amt'))), rest);
    });
  });

  group('RollingAmount behaviour', () {
    testWidgets('instant first build, rolls on change', (tester) async {
      const style = TextStyle(fontSize: 20);
      await tester.pumpWidget(
        _wrap(const RollingAmount(value: 1234, digitsStyle: style)),
      );
      await tester.pumpWidget(
        _wrap(const RollingAmount(value: 1235, digitsStyle: style)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      // Mid-roll both the old and the new units digit are on screen.
      expect(_digit('4'), findsOneWidget);
      expect(_digit('5'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MoneyText), findsOneWidget);
    });

    testWidgets('reduced motion jumps straight to the value', (tester) async {
      const style = TextStyle(fontSize: 20);
      await tester.pumpWidget(
        _wrap(const RollingAmount(value: 10, digitsStyle: style), reduce: true),
      );
      await tester.pumpWidget(
        _wrap(const RollingAmount(value: 20, digitsStyle: style), reduce: true),
      );
      // No roll row, no running animation: the final value at once.
      expect(tester.hasRunningAnimations, isFalse);
      expect(find.byType(MoneyText), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is RichText && w.text.toPlainText().endsWith('20'),
        ),
        findsOneWidget,
      );
    });
  });

  group('MeterFill', () {
    testWidgets('fills once per key, then does not replay', (tester) async {
      double? shown;
      Widget meter() => _wrap(
        MeterFill(
          meterKey: 'm',
          value: 0.8,
          builder: (_, v) {
            shown = v;
            return const SizedBox();
          },
        ),
      );
      await tester.pumpWidget(meter());
      expect(shown, 0);
      await tester.pump(const Duration(milliseconds: 700));
      expect(shown, closeTo(0.8, 1e-9));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(meter());
      expect(shown, closeTo(0.8, 1e-9));
    });

    testWidgets('reduced motion shows the final fill at once', (tester) async {
      double? shown;
      Widget meter(double v) => _wrap(
        MeterFill(
          meterKey: 'm-reduced',
          value: v,
          builder: (_, s) {
            shown = s;
            return const SizedBox();
          },
        ),
        reduce: true,
      );
      await tester.pumpWidget(meter(0.8));
      expect(shown, 0.8);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(meter(0.3));
      expect(shown, 0.3);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });

  group('SpringPillTrack', () {
    Widget track(int index, {int count = 4}) => _wrap(
      SizedBox(
        width: 320,
        height: 48,
        child: SpringPillTrack(
          index: index,
          count: count,
          pill: const ColoredBox(color: Colors.transparent, child: SizedBox()),
        ),
      ),
    );

    double pillLeft(WidgetTester tester) => tester
        .getTopLeft(
          find.descendant(
            of: find.byType(SpringPillTrack),
            matching: find.byType(FractionallySizedBox),
          ),
        )
        .dx;

    testWidgets('settles within about 350 ms with no long tail', (
      tester,
    ) async {
      await tester.pumpWidget(track(0));
      final origin = pillLeft(tester);
      await tester.pumpWidget(track(1));
      var ms = 0;
      while (tester.binding.hasScheduledFrame && ms < 1000) {
        await tester.pump(const Duration(milliseconds: 16));
        ms += 16;
      }
      expect(ms, inInclusiveRange(150, 380));
      // Exactly one cell (80 px) from where it started.
      expect(pillLeft(tester) - origin, closeTo(80, 0.01));
    });

    testWidgets('end tabs never leave the track', (
      tester,
    ) async {
      await tester.pumpWidget(track(0));
      final left = pillLeft(tester);
      await tester.pumpWidget(track(3));
      await tester.pumpAndSettle();
      expect(pillLeft(tester), greaterThan(left));
      // Hop back to the first tab and watch the whole trip.
      await tester.pumpWidget(track(0));
      double minX = double.infinity;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 8));
        final x = pillLeft(tester);
        minX = x < minX ? x : minX;
      }
      // Never further out than the soft wall (0.04 of a cell = 3.2 px).
      expect(minX, greaterThanOrEqualTo(left - 0.04 * 80 - 0.01));
    });

    test('softLimit is the identity inside and bounded outside', () {
      expect(SpringPillTrack.softLimit(1.5, 3), 1.5);
      expect(SpringPillTrack.softLimit(0, 3), 0);
      expect(SpringPillTrack.softLimit(3, 3), 3);
      expect(SpringPillTrack.softLimit(-5, 3), closeTo(-0.04, 1e-9));
      expect(SpringPillTrack.softLimit(9, 3), closeTo(3.04, 1e-9));
      // Monotonic and continuous at the edge.
      expect(SpringPillTrack.softLimit(3.001, 3), closeTo(3.001, 1e-4));
      expect(
        SpringPillTrack.softLimit(3.05, 3),
        greaterThan(SpringPillTrack.softLimit(3.02, 3)),
      );
    });

    testWidgets('one item is centred and never produces NaN', (tester) async {
      await tester.pumpWidget(track(0, count: 1));
      expect(tester.takeException(), isNull);
      final rect = tester.getRect(
        find.descendant(
          of: find.byType(SpringPillTrack),
          matching: find.byType(FractionallySizedBox),
        ),
      );
      expect(rect.center.dx.isFinite, isTrue);
      expect(rect.width, 320);
    });

    testWidgets('reduced motion snaps', (tester) async {
      Widget t(int i) => _wrap(
        SizedBox(
          width: 320,
          height: 48,
          child: SpringPillTrack(index: i, count: 4, pill: const SizedBox()),
        ),
        reduce: true,
      );
      await tester.pumpWidget(t(0));
      await tester.pumpWidget(t(2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(pillLeft(tester), closeTo(160, 0.01));
    });
  });

  testWidgets('page transition does nothing under reduced motion', (
    tester,
  ) async {
    const builder = AppPageTransitionsBuilder();
    late Widget built;
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) {
            built = builder.buildTransitions<void>(
              null,
              context,
              const AlwaysStoppedAnimation<double>(0.5),
              const AlwaysStoppedAnimation<double>(0),
              const Text('page'),
            );
            return const SizedBox();
          },
        ),
        reduce: true,
      ),
    );
    expect(built, isA<Text>());
  });

  testWidgets('SavedCheckSwap shows the check once checked', (tester) async {
    Widget swap(bool c) => _wrap(
      SavedCheckSwap(
        checked: c,
        size: 20,
        ink: Colors.black,
        child: const Text('glyph'),
      ),
    );
    await tester.pumpWidget(swap(false));
    await tester.pumpWidget(swap(true));
    await tester.pumpAndSettle();
    final opacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((o) => o.opacity)
        .toList();
    expect(opacities, [0.0, 1.0]);
  });

  testWidgets('selection haptics are de-duplicated within 80 ms', (
    tester,
  ) async {
    var calls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') calls++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    Haptics.resetForTest();
    Haptics.selection();
    Haptics.selection();
    await tester.pump();
    expect(calls, 1);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    Haptics.selection();
    await tester.pump();
    expect(calls, 2);
  });
}
