import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pins the shared One UI bar's exact geometry, transform-only title shrink,
/// hairline alpha, snapping and short-tab behaviour. These are the numbers
/// from the design spec; screens must not override any of them.
void main() {
  late ScrollController controller;

  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  Widget harness({
    required double width,
    bool reduceMotion = false,
    bool withContent = true,
    bool withHeader = true,
  }) {
    return MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 400),
            disableAnimations: reduceMotion,
          ),
          child: SizedBox(
            height: 400,
            child: CollapsingTopBarHost(
              controller: controller,
              child: CustomScrollView(
                controller: controller,
                slivers: [
                  CollapsingTopBar(
                    header: withHeader ? const SizedBox() : null,
                    title: const TopBarTitle('Insights'),
                    trailing: const SizedBox(width: 48, height: 48),
                    controller: controller,
                  ),
                  if (withContent)
                    const SliverToBoxAdapter(child: SizedBox(height: 800))
                  else
                    const SliverToBoxAdapter(child: SizedBox(height: 400)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder barFinder() => find.byKey(CollapsingTopBar.surfaceKey);

  /// Opacity of the bar's fill: always 1, the bar is solid.
  double barAlpha(WidgetTester tester) =>
      tester.widget<ColoredBox>(barFinder().first).color.a;

  /// The bar has no blur at all.
  Finder barBlur() => find.descendant(
    of: find.byType(CollapsingTopBar),
    matching: find.byType(BackdropFilter),
  );

  double barHeight(WidgetTester tester) =>
      tester.getRect(barFinder().first).height;

  double titleScale(WidgetTester tester) {
    final transforms = find
        .ancestor(of: find.text('Insights'), matching: find.byType(Transform))
        .evaluate()
        .map((e) => e.widget as Transform)
        .toList();
    // getMaxScaleOnAxis() includes the untouched z-axis (always 1.0), so read
    // the x scale directly. Ancestor finders may include unrelated enclosing
    // Transforms; the bar's own scale is the first non-identity one.
    double scaleOf(Transform t) => t.transform.storage[0];
    return scaleOf(
      transforms.firstWhere(
        (t) => scaleOf(t) != 1.0,
        orElse: () => transforms.first,
      ),
    );
  }

  Future<void> scrollTo(WidgetTester tester, double offset) async {
    controller.jumpTo(offset);
    await tester.pump();
  }

  /// A jump counts as scrolling: the bar is a flat fill for the grace period
  /// and then fades its glass back. Reading the material waits for that.
  Future<void> glassReturns(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 20));
  }

  testWidgets('rest: 112dp bar, 28sp bold title, opaque, no blur', (
    tester,
  ) async {
    await tester.pumpWidget(harness(width: 360));
    await tester.pumpAndSettle();

    expect(barHeight(tester), TopBarTokens.expandedHeight);
    final title = tester.widget<Text>(find.text('Insights'));
    final style = DefaultTextStyle.of(tester.element(find.text('Insights')))
        .style;
    expect(style.fontSize, TopBarTokens.titleFontSize);
    expect(style.fontWeight, FontWeight.w700);
    expect(style.letterSpacing, -0.4);
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(barAlpha(tester), 1);
    expect(barBlur(), findsNothing);
    expect(titleScale(tester), closeTo(1, 0.001));
    expect(
      find.ancestor(of: find.text('Insights'), matching: find.byType(Opacity)),
      findsNothing,
      reason: 'title never fades',
    );
  });

  testWidgets('mid-scroll derives everything linearly from the offset', (
    tester,
  ) async {
    await tester.pumpWidget(harness(width: 360));
    await tester.pumpAndSettle();

    await scrollTo(tester, TopBarTokens.collapseRange / 2);
    expect(
      barHeight(tester),
      closeTo((TopBarTokens.expandedHeight + TopBarTokens.collapsedHeight) / 2,
          0.01),
    );
    expect(titleScale(tester), closeTo((1 + 20 / 28) / 2, 0.01));
    expect(barAlpha(tester), 1);
  });

  testWidgets('fully collapsed: 56dp bar, 20sp title, solid', (
    tester,
  ) async {
    await tester.pumpWidget(harness(width: 360));
    await tester.pumpAndSettle();

    await scrollTo(tester, TopBarTokens.collapseRange);
    expect(barHeight(tester), TopBarTokens.collapsedHeight);
    expect(TopBarTokens.titleFontSize * titleScale(tester), closeTo(20, 0.01));
    await glassReturns(tester);
    expect(barAlpha(tester), 1);
    expect(barBlur(), findsNothing);
  });

  testWidgets('without a header: one row, only the title gets smaller', (
    tester,
  ) async {
    await tester.pumpWidget(harness(width: 360, withHeader: false));
    await tester.pumpAndSettle();
    for (final (offset, scale) in [
      (0.0, 1.0),
      (TopBarTokens.inlineTitleRange / 2, (1 + 20 / 28) / 2),
      (TopBarTokens.inlineTitleRange, 20 / 28),
    ]) {
      await scrollTo(tester, offset);
      expect(barHeight(tester), TopBarTokens.collapsedHeight);
      expect(titleScale(tester), closeTo(scale, 0.01));
      expect(tester.getRect(find.text('Insights')).left, closeTo(20, 0.01));
    }
  });

  testWidgets('snaps to expanded below 45% and collapsed at/above it', (
    tester,
  ) async {
    await tester.pumpWidget(harness(width: 360));
    await tester.pumpAndSettle();

    Future<void> slowDragBy(double distance) async {
      // A slow drag has no residual velocity, so the first ScrollEndNotification
      // comes from the user lifting their finger (not from a fling).
      await tester.timedDrag(
        find.byType(CustomScrollView),
        Offset(0, distance),
        const Duration(milliseconds: 400),
      );
      await tester.pumpAndSettle();
    }

    await slowDragBy(-22); // ~39%: expanded
    expect(controller.offset, 0);
    expect(barHeight(tester), TopBarTokens.expandedHeight);

    await slowDragBy(-53); // ~70%: collapsed
    expect(controller.offset, TopBarTokens.collapseRange);
    expect(barHeight(tester), TopBarTokens.collapsedHeight);
  });

  testWidgets('nested-scroll tabs snap with the same rule', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: CollapsingTopBarHost(
              controller: controller,
              child: NestedScrollView(
                controller: controller,
                headerSliverBuilder: (context, _) => [
                  CollapsingTopBar(
                    header: const SizedBox(),
                    title: const TopBarTitle('Lent'),
                    trailing: const SizedBox(width: 48, height: 48),
                    controller: controller,
                  ),
                ],
                body: ListView.builder(
                  itemCount: 40,
                  itemBuilder: (_, i) =>
                      SizedBox(height: 60, child: Text('$i')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.timedDrag(
      find.byType(NestedScrollView),
      const Offset(0, -53),
      const Duration(milliseconds: 400),
    );
    await tester.pumpAndSettle();
    expect(controller.offset, TopBarTokens.collapseRange);
  });

  testWidgets('reduced motion snaps instantly', (tester) async {
    await tester.pumpWidget(harness(width: 360, reduceMotion: true));
    await tester.pumpAndSettle();

    await tester.timedDrag(
      find.byType(CustomScrollView),
      const Offset(0, -53),
      const Duration(milliseconds: 400),
    );
    await tester.pump();
    expect(controller.offset, TopBarTokens.collapseRange);
  });

  testWidgets('short tab still collapses fully; geometry is width-stable', (
    tester,
  ) async {
    for (final width in [320.0, 400.0, 720.0]) {
      await tester.pumpWidget(harness(width: width, withContent: false));
      await tester.pumpAndSettle();
      expect(
        controller.position.maxScrollExtent,
        greaterThanOrEqualTo(TopBarTokens.collapseRange),
      );
      await scrollTo(tester, TopBarTokens.collapseRange);
      expect(barHeight(tester), TopBarTokens.collapsedHeight);
      expect(titleScale(tester), closeTo(20 / 28, 0.01));
    }
  });
}
