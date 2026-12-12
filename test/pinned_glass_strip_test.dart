import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/pinned_glass_strip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pinned filter strip under the collapsed top bar is one surface with
/// it: opaque while nothing passes under it, the bar's glass once pinned.
void main() {
  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setOneHanded(false);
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
    of: find.byType(PinnedGlassStrip),
    matching: find.byType(BackdropFilter),
  );

  // Scrolls the pill row sideways and returns its offset.
  double nudgePills(WidgetTester tester) {
    final scrollable = find
        .descendant(
          of: find.byType(PinnedGlassStrip),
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
          of: find.byType(PinnedGlassStrip),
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
    await tester.pumpAndSettle();
    expect(blurs, findsNothing);

    // Pinned and at rest: the bar's glass.
    ctrl.jumpTo(pinnedAt);
    await tester.pumpAndSettle();
    expect(blurs, findsOneWidget);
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
    expect(blurs, findsOneWidget);
    expect(pillOffset(tester), pills);

    // Back to the top: opaque again, pills still where they were.
    ctrl.jumpTo(0);
    await tester.pumpAndSettle();
    expect(blurs, findsNothing);
    expect(pillOffset(tester), pills);
  }

  testWidgets('History strip: opaque until pinned, then the bar glass', (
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

  testWidgets('Insights strip: opaque until pinned, then the bar glass', (
    tester,
  ) async {
    await run(
      tester,
      const InsightsScreen(),
      TopBarTokens.collapseRange + TopBarTokens.collapsedHeight,
    );
  });

  testWidgets('Insights: measured tuck, glass only below the bar, tabs fade', (
    tester,
  ) async {
    final store = await readyStore();
    final ctrl = await pump(tester, const InsightsScreen(), store);
    final strip = find.byKey(const Key('insights-pill-row'));
    final tabs = find.byKey(const Key('insights-period'));
    const bar = TopBarTokens.collapsedHeight;

    // Measured: the strip slides until its top is at the viewport top, so
    // its first collapsedHeight dp are behind the bar.
    ctrl.jumpTo(TopBarTokens.collapseRange + bar);
    await tester.pumpAndSettle();
    final top = tester.getRect(find.byType(PinnedGlassStrip)).top;
    expect(top, closeTo(0, 0.01));
    expect(tester.getRect(find.byType(PinnedGlassStrip)).top + bar, bar);

    // Pinned: the glass fill starts exactly at the bar's bottom edge.
    expect(tester.getRect(strip).top, closeTo(bar, 0.01));
    expect(
      tester.getRect(strip).bottom,
      closeTo(tester.getRect(find.byType(PinnedGlassStrip)).bottom, 0.01),
    );
    expect(blurs, findsOneWidget);
    expect(
      tester
          .getRect(
            find.descendant(
              of: find.byType(PinnedGlassStrip),
              matching: find.byType(BackdropFilter),
            ),
          )
          .top,
      closeTo(bar, 0.01),
      reason: 'no blur behind the tucked tabs',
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
    await tester.pumpAndSettle();
    expect(blurs, findsNothing);
    expect(
      tester.getRect(strip),
      tester.getRect(find.byType(PinnedGlassStrip)),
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
}
