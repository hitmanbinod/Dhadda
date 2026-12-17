import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/pill_track.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(int index, {bool reduce = false, ValueChanged<int>? onChanged}) =>
    MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: Scaffold(
          body: SegmentedTabs(
            labels: const ['Month', '3 months', '6 months', 'Year'],
            selectedIndex: index,
            onChanged: onChanged ?? (_) {},
          ),
        ),
      ),
    );

double _opacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.descendant(
        of: find.byType(PillTrack),
        matching: find.byType(AnimatedOpacity),
      ),
    )
    .opacity;

double _left(WidgetTester tester) => tester
    .getTopLeft(
      find.descendant(
        of: find.byType(PillTrack),
        matching: find.byType(FractionallySizedBox),
      ),
    )
    .dx;

void main() {
  testWidgets('no selection fades the pill out in place over 150 ms', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(2));
    final left = _left(tester);
    expect(_opacity(tester), 1);
    await tester.pumpWidget(_wrap(-1));
    await tester.pump(const Duration(milliseconds: 75));
    final mid = tester
        .widget<FadeTransition>(
          find.descendant(
            of: find.byType(PillTrack),
            matching: find.byType(FadeTransition),
          ),
        )
        .opacity
        .value;
    expect(mid, inExclusiveRange(0.0, 1.0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_opacity(tester), 0);
    expect(_left(tester), left, reason: 'fades in place');
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('picking a segment fades the pill in on it, no glide', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(-1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(3));
    await tester.pump(const Duration(milliseconds: 1));
    final onFourth = _left(tester);
    await tester.pumpAndSettle();
    expect(_left(tester), onFourth);
    expect(_opacity(tester), 1);
  });

  testWidgets('moving between segments still glides', (tester) async {
    await tester.pumpWidget(_wrap(0));
    final a = _left(tester);
    await tester.pumpWidget(_wrap(1));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = _left(tester);
    await tester.pumpAndSettle();
    final b = _left(tester);
    expect(mid, greaterThan(a));
    expect(mid, lessThan(b));
  });

  testWidgets('reduced motion jumps', (tester) async {
    await tester.pumpWidget(_wrap(1, reduce: true));
    await tester.pumpWidget(_wrap(-1, reduce: true));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_opacity(tester), 0);
  });

  testWidgets('every segment is tappable with no selection', (tester) async {
    int? picked;
    await tester.pumpWidget(_wrap(-1, onChanged: (i) => picked = i));
    await tester.tap(find.text('Month'));
    expect(picked, 0);
  });
}
