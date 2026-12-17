import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/pinned_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pinned filter strip under the collapsed top bar is one surface with
/// it: the same solid background before and after it pins, never glass.
void main() {
  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    for (var i = 0; i < 30; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 10.0 + i,
        categoryId: 'food',
        date: DateTime(now.year, now.month, (i % 27) + 1),
        note: 'Entry $i',
      );
    }
    return store;
  }

  Future<ScrollController> pump(
    WidgetTester tester,
    Widget screen,
    ExpenseStore store,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: Scaffold(body: screen),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester
        .widget<CustomScrollView>(find.byType(CustomScrollView).first)
        .controller!;
  }

  final blurs = find.descendant(
    of: find.byType(PinnedStrip),
    matching: find.byType(BackdropFilter),
  );

  // Scrolls the pill row sideways and returns its offset.
  double nudgePills(WidgetTester tester) {
    final scrollable = find
        .descendant(
          of: find.byType(PinnedStrip),
          matching: find.byType(Scrollable),
        )
        .evaluate()
        .map((e) => tester.state<ScrollableState>(find.byWidget(e.widget)))
        .firstWhere((s) => s.position.axis == Axis.horizontal);
    expect(scrollable.position.maxScrollExtent, greaterThan(20));
    scrollable.position.jumpTo(20);
    return scrollable.position.pixels;
  }

  double pillOffset(WidgetTester tester) => tester
      .stateList<ScrollableState>(
        find.descendant(
          of: find.byType(PinnedStrip),
          matching: find.byType(Scrollable),
        ),
      )
      .firstWhere((s) => s.position.axis == Axis.horizontal)
      .position
      .pixels;

  Future<void> run(WidgetTester tester, Widget screen, double pinnedAt) async {
    final store = await readyStore();
    final ctrl = await pump(tester, screen, store);

    expect(blurs, findsNothing, reason: 'not pinned: opaque, no blur');
    final pills = nudgePills(tester);
    await tester.pump();

    // Still short of the pin point.
    ctrl.jumpTo(pinnedAt - 10);
    // Not settled: a jump into the tuck zone would snap to its end.
    await tester.pump();
    expect(blurs, findsNothing);

    // Pinned and at rest: solid like the bar.
    ctrl.jumpTo(pinnedAt);
    await tester.pumpAndSettle();
    expect(blurs, findsNothing, reason: 'solid, never glass');
    expect(pillOffset(tester), pills, reason: 'pills keep their scroll');

    // A held drag is flat; settling brings the blur back.
    final gesture = await tester.startGesture(const Offset(160, 400));
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    expect(blurs, findsNothing, reason: 'a list is moving');
    await tester.pump(const Duration(seconds: 1));
    expect(blurs, findsNothing, reason: 'still held down');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(blurs, findsNothing, reason: 'solid, never glass');
    expect(pillOffset(tester), pills);

    // Back to the top: opaque again, pills still where they were.
    ctrl.jumpTo(0);
    await tester.pumpAndSettle();
    expect(blurs, findsNothing);
    expect(pillOffset(tester), pills);
  }

  testWidgets('History strip: solid before and after it pins', (
    tester,
  ) async {
    await run(
      tester,
      const HistoryScreen(),
      TopBarTokens.collapseRange +
          TopBarTokens.titleToFirstSection +
          DesignTokens.searchHeight,
    );
  });

  testWidgets('Insights strip: solid before and after it pins', (
    tester,
  ) async {
    await run(
      tester,
      const InsightsScreen(),
      TopBarTokens.collapseRange +
          TopBarTokens.titleToFirstSection +
          TopBarTokens.collapsedHeight,
    );
  });

  testWidgets('Insights: measured tuck, fill only below the bar, tabs fade', (
    tester,
  ) async {
    final store = await readyStore();
    final ctrl = await pump(tester, const InsightsScreen(), store);
    final strip = find.byKey(const Key('insights-pill-row'));
    final tabs = find.byKey(const Key('insights-period'));
    const bar = TopBarTokens.collapsedHeight;

    // Measured: the strip slides until its top is at the viewport top, so
    // its first collapsedHeight dp are behind the bar (the title gap above
    // it has scrolled away first).
    ctrl.jumpTo(
      TopBarTokens.collapseRange + TopBarTokens.titleToFirstSection + bar,
    );
    await tester.pumpAndSettle();
    final top = tester.getRect(find.byType(PinnedStrip)).top;
    expect(top, closeTo(0, 0.01));
    expect(tester.getRect(find.byType(PinnedStrip)).top + bar, bar);

    // Pinned: the glass fill starts exactly at the bar's bottom edge.
    expect(tester.getRect(strip).top, closeTo(bar, 0.01));
    expect(
      tester.getRect(strip).bottom,
      closeTo(tester.getRect(find.byType(PinnedStrip)).bottom, 0.01),
    );
    expect(blurs, findsNothing, reason: 'solid, never glass');
    // The pills sit the shared strip gap under the bar, like History's.
    expect(
      tester.getRect(find.byKey(const Key('insights-pills'))).top,
      closeTo(bar + TopBarTokens.pinnedStripGap, 0.5),
    );
    expect(
      tester
          .getRect(
            find
                .descendant(
                  of: find.byType(PinnedStrip),
                  matching: find.byType(ColoredBox),
                )
                .first,
          )
          .top,
      closeTo(bar, 0.01),
      reason: 'the fill starts at the bar, not behind the tucked tabs',
    );
    // Tabs are hidden and take no taps.
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: tabs, matching: find.byType(Opacity)).first,
          )
          .opacity,
      0,
    );
    expect(tabs.hitTestable(), findsNothing);

    // One step short of pinned: still opaque over the whole strip.
    ctrl.jumpTo(TopBarTokens.collapseRange + bar - 4);
    await tester.pump();
    expect(blurs, findsNothing);
    expect(
      tester.getRect(strip),
      tester.getRect(find.byType(PinnedStrip)),
    );

    // Back at the top the tabs are fully shown and tappable.
    ctrl.jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: tabs, matching: find.byType(Opacity)).first,
          )
          .opacity,
      1,
    );
    expect(tabs.hitTestable(), findsOneWidget);
  });

  /// Presses at the pin point, drags [by] up, holds still, and lets go.
  Future<void> dragAndRelease(
    WidgetTester tester,
    ScrollController ctrl,
    double by,
  ) async {
    ctrl.jumpTo(TopBarTokens.collapseRange);
    await tester.pumpAndSettle();
    final g = await tester.startGesture(const Offset(160, 500));
    // The first move gets past the touch slop.
    await g.moveBy(const Offset(0, -20));
    await g.moveBy(Offset(0, -by));
    await tester.pump(const Duration(milliseconds: 200));
    expect(ctrl.offset, closeTo(TopBarTokens.collapseRange + by, 1));
    await g.up();
    await tester.pumpAndSettle();
  }

  double tabsOpacity(WidgetTester tester) => tester
      .widget<Opacity>(
        find
            .ancestor(
              of: find.byKey(const Key('insights-period')),
              matching: find.byType(Opacity),
            )
            .first,
      )
      .opacity;

  const full =
      TopBarTokens.collapseRange +
      TopBarTokens.titleToFirstSection +
      TopBarTokens.collapsedHeight;

  testWidgets('Insights: released at 110 settles at 100, tabs shown', (
    tester,
  ) async {
    final ctrl = await pump(tester, const InsightsScreen(), await readyStore());
    await dragAndRelease(tester, ctrl, 10);
    expect(ctrl.offset, TopBarTokens.collapseRange);
    expect(tabsOpacity(tester), 1);
  });

  testWidgets('Insights: released at 140 settles at 164, tabs hidden', (
    tester,
  ) async {
    final ctrl = await pump(tester, const InsightsScreen(), await readyStore());
    await dragAndRelease(tester, ctrl, 40);
    expect(ctrl.offset, full);
    expect(tabsOpacity(tester), 0);
  });

  group('TuckSnap', () {
    Future<ScrollController> harness(
      WidgetTester tester, {
      required double content,
      bool reduceMotion = false,
    }) async {
      tester.view.physicalSize = const Size(400, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ctrl = ScrollController();
      addTearDown(ctrl.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(400, 600),
              disableAnimations: reduceMotion,
            ),
            child: _SnapHarness(controller: ctrl, content: content),
          ),
        ),
      );
      return ctrl;
    }

    Future<void> release(
      WidgetTester tester,
      ScrollController ctrl,
      double offset,
    ) async {
      final g = await tester.startGesture(const Offset(200, 300));
      await g.moveBy(const Offset(0, -20));
      await g.moveBy(Offset(0, -offset));
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
    }

    testWidgets('a short list settles at its reachable end and stops', (
      tester,
    ) async {
      // Scroll extent 130: the full tuck (156) cannot be reached.
      final ctrl = await harness(tester, content: 600 + 130);
      ctrl.jumpTo(TopBarTokens.collapseRange);
      await tester.pump();
      await release(tester, ctrl, 0);
      await tester.pumpAndSettle();
      expect(ctrl.position.maxScrollExtent, 130);
      expect(ctrl.offset, 130);
      // Nothing is left to do: no frames are scheduled.
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('reduce motion jumps', (tester) async {
      final ctrl = await harness(
        tester,
        content: 600 + 400,
        reduceMotion: true,
      );
      ctrl.jumpTo(TopBarTokens.collapseRange);
      await tester.pump();
      await release(tester, ctrl, 10);
      await tester.pump();
      await tester.pump();
      // The harness tucks over collapsedHeight only.
      expect(
        ctrl.offset,
        TopBarTokens.collapseRange + TopBarTokens.collapsedHeight,
      );
    });
  });
}

class _SnapHarness extends StatefulWidget {
  const _SnapHarness({required this.controller, required this.content});
  final ScrollController controller;
  final double content;

  @override
  State<_SnapHarness> createState() => _SnapHarnessState();
}

class _SnapHarnessState extends State<_SnapHarness> {
  late final TuckSnap snap = TuckSnap(
    state: this,
    controller: widget.controller,
    start: TopBarTokens.collapseRange,
    extent: TopBarTokens.collapsedHeight,
  );

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollEndNotification>(
      onNotification: (_) {
        snap.settle();
        return false;
      },
      child: SizedBox(
        height: 600,
        child: ListView(
          controller: widget.controller,
          children: [SizedBox(height: widget.content)],
        ),
      ),
    );
  }
}
