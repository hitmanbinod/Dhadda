import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/swipe_to_delete.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

/// The shared swipe-to-delete row: claimed only by a clear sideways stroke,
/// follows the finger at 0.62x, opens past 60% (or on a flick past 40%), and
/// the panel is exactly 56dp whatever the screen width.
void main() {
  const rowKey = Key('row');
  var deletes = 0;
  late ScrollController scroll;

  setUp(() {
    deletes = 0;
    scroll = ScrollController();
  });
  tearDown(() => scroll.dispose());

  Future<void> pump(
    WidgetTester tester, {
    double width = 360,
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 800),
            disableAnimations: reduceMotion,
          ),
          child: Scaffold(
            body: ListView.builder(
              controller: scroll,
              itemCount: 40,
              itemBuilder: (context, i) => i == 3
                  ? SwipeToDelete(
                      key: rowKey,
                      onDelete: () => deletes++,
                      child: const SizedBox(
                        height: 64,
                        child: Center(child: Text('Target row')),
                      ),
                    )
                  : SizedBox(height: 64, child: Text('Row $i')),
            ),
          ),
        ),
      ),
    );
  }

  double rowX(WidgetTester tester) =>
      tester.getTopLeft(find.text('Target row')).dx;

  /// Moves a finger in 3dp steps, 16ms apart, then lets it rest 300ms so the
  /// release carries no velocity.
  Future<TestGesture> drag(
    WidgetTester tester,
    List<Offset> legs, {
    bool rest = true,
  }) async {
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(rowKey)),
    );
    for (final leg in legs) {
      final n = (leg.distance / 3).ceil().clamp(1, 1000);
      for (var i = 0; i < n; i++) {
        await g.moveBy(leg / n.toDouble());
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
    if (rest) await tester.pump(const Duration(milliseconds: 300));
    return g;
  }

  testWidgets('a 45 degree stroke scrolls the list and leaves the row at rest', (
    tester,
  ) async {
    await pump(tester);
    final x0 = rowX(tester);
    final g = await drag(tester, [const Offset(-80, -80)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(20));
    expect(rowX(tester), x0);
  });

  testWidgets('sideways first, then vertical, scrolls and leaves the row', (
    tester,
  ) async {
    await pump(tester);
    final x0 = rowX(tester);
    final g = await drag(tester, [const Offset(-20, 0), const Offset(0, -90)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(20));
    expect(rowX(tester), x0);
  });

  testWidgets('a clear sideways drag opens the panel; icon deletes', (
    tester,
  ) async {
    await pump(tester);
    final x0 = rowX(tester);
    final g = await drag(tester, [const Offset(-150, 6)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(x0 - rowX(tester), closeTo(DesignTokens.swipePanelWidth, 0.5));
    expect(scroll.offset, 0);
    await tester.tap(find.byTooltip('Delete'));
    expect(deletes, 1);
  });

  testWidgets('the row starts from rest, then follows at 0.62x', (
    tester,
  ) async {
    await pump(tester);
    final x0 = rowX(tester);
    // 30dp sideways: claimed at 27, so the row has barely moved.
    final g = await drag(tester, [const Offset(-30, 0)], rest: false);
    expect(x0 - rowX(tester), lessThan(3));
    await g.moveBy(const Offset(-20, 0));
    await tester.pump();
    expect(x0 - rowX(tester), closeTo(20 * 0.62, 3));
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('release at 50% closes, at 70% opens', (tester) async {
    await pump(tester);
    final x0 = rowX(tester);
    // Claim at ~27dp, then 45dp more: 45 * 0.62 = 27.9 = 50% of 56.
    var g = await drag(tester, [const Offset(-72, 0)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(rowX(tester), x0, reason: '50% slides back');

    // 64dp more: 39.7 = 71%.
    g = await drag(tester, [const Offset(-91, 0)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(x0 - rowX(tester), closeTo(56, 0.5), reason: '70% opens');
  });

  testWidgets('a fast flick below 40% closes; above 40% opens', (
    tester,
  ) async {
    await pump(tester);
    final x0 = rowX(tester);
    Future<void> flick(int steps) async {
      var t = Duration.zero;
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(rowKey)),
        kind: PointerDeviceKind.touch,
      );
      for (var i = 0; i < steps; i++) {
        t += const Duration(milliseconds: 2);
        await g.moveBy(const Offset(-3, 0), timeStamp: t);
        await tester.pump(const Duration(milliseconds: 2));
      }
      await g.up();
      await tester.pumpAndSettle();
    }

    // 51dp of finger: claimed at 27, then 24dp -> pos 14.9, about 27%.
    await flick(17);
    expect(rowX(tester), x0, reason: 'flick below 40% closes');

    // About 50%: 27 + 45 = 72dp -> pos 27.9; fast, so the flick opens it.
    await flick(24);
    expect(x0 - rowX(tester), closeTo(56, 0.5), reason: 'flick past 40% opens');
  });

  testWidgets('dragging an open row right closes it, as does scrolling', (
    tester,
  ) async {
    await pump(tester);
    final x0 = rowX(tester);
    var g = await drag(tester, [const Offset(-150, 0)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(x0 - rowX(tester), closeTo(56, 0.5));

    g = await drag(tester, [const Offset(60, 0)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(rowX(tester), x0, reason: 'dragged right: closed');

    g = await drag(tester, [const Offset(-150, 0)]);
    await g.up();
    await tester.pumpAndSettle();
    expect(x0 - rowX(tester), closeTo(56, 0.5));
    // A finger scrolling the list elsewhere closes it.
    final s = await tester.startGesture(const Offset(180, 600));
    for (var i = 0; i < 10; i++) {
      await s.moveBy(const Offset(0, -8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await s.up();
    await tester.pumpAndSettle();
    expect(rowX(tester), x0, reason: 'a scroll closes it');
  });

  for (final width in [360.0, 393.0]) {
    testWidgets('the panel is exactly 56dp at width $width, icon only', (
      tester,
    ) async {
      await pump(tester, width: width);
      final g = await drag(tester, [const Offset(-150, 0)]);
      await g.up();
      await tester.pumpAndSettle();
      final colors = AppColors.light;
      final panel = find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == colors.expense,
      );
      expect(tester.getSize(panel).width, closeTo(56, 0.01));
      expect(tester.getSize(panel).height, 64);
      expect(tester.getRect(panel).right, width);
      expect(find.byIcon(AppIcons.delete), findsOneWidget);
      expect(find.text('Delete'), findsNothing, reason: 'no text label');
    });
  }

  testWidgets('reduce motion settles at once', (tester) async {
    await pump(tester, reduceMotion: true);
    final x0 = rowX(tester);
    final g = await drag(tester, [const Offset(-150, 0)]);
    await g.up();
    await tester.pump();
    expect(x0 - rowX(tester), closeTo(56, 0.5), reason: 'no animation frames');
  });

  testWidgets('Delete is also a semantics action', (tester) async {
    await pump(tester);
    final handle = tester.ensureSemantics();
    final data = tester.getSemantics(find.byKey(rowKey)).getSemanticsData();
    expect(data.customSemanticsActionIds, isNotEmpty);
    final action = CustomSemanticsAction.getAction(
      data.customSemanticsActionIds!.first,
    );
    expect(action?.label, 'Delete');
    handle.dispose();
  });
}
