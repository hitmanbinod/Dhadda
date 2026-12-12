import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:expense/widgets/pinned_strip.dart';
import 'package:expense/widgets/scroll_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The collapsing top bar and the pinned strip are solid `colors.background`
/// (alpha 1, no blur) at rest, while collapsing and while scrolling, in both
/// themes. Only the bottom navigation capsule is glass.
void main() {
  const stripKey = Key('strip-fill');
  late ScrollController controller;

  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  Widget harness([Brightness brightness = Brightness.dark]) => MaterialApp(
    theme: AppTheme.build(const Color(0xFF009688), brightness),
    home: MediaQuery(
      data: const MediaQueryData(size: Size(400, 700)),
      child: Scaffold(
        body: ScrollActivityScope(
          child: Stack(
            children: [
              CollapsingTopBarHost(
                controller: controller,
                child: CustomScrollView(
                  controller: controller,
                  slivers: [
                    CollapsingTopBar(
                      title: const TopBarTitle('History'),
                      trailing: const SizedBox(width: 48, height: 48),
                      controller: controller,
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 60,
                        child: PinnedStrip(
                          controller: controller,
                          pinnedOffset: TopBarTokens.collapseRange,
                          fillKey: stripKey,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                  ],
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: FloatingBottomBar(
                  selectedIndex: 0,
                  onDestinationSelected: (_) {},
                  onAdd: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Color fill(WidgetTester tester, Key key) =>
      tester.widget<ColoredBox>(find.byKey(key)).color;

  Future<void> collapse(
    WidgetTester tester, [
    Brightness brightness = Brightness.dark,
  ]) async {
    await tester.pumpWidget(harness(brightness));
    controller.jumpTo(TopBarTokens.collapseRange);
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets('bar and strip are solid, the nav keeps its blur: $brightness', (
      tester,
    ) async {
      await collapse(tester, brightness);
      final background = AppColors.of(
        tester.element(find.byType(CollapsingTopBar)),
      ).background;

      expect(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
        reason: 'no blur in the bar or the strip',
      );
      expect(fill(tester, CollapsingTopBar.surfaceKey), background);
      expect(fill(tester, stripKey), background);
      expect(fill(tester, stripKey).a, 1.0);
      expect(
        find.descendant(
          of: find.byType(FloatingBottomBar),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
        reason: 'the nav capsule keeps its glass at rest',
      );

      // Moving: still solid.
      final gesture = await tester.startGesture(const Offset(200, 300));
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      expect(fill(tester, CollapsingTopBar.surfaceKey), background);
      expect(fill(tester, stripKey), background);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('nothing shows through while the bar collapses: $brightness', (
      tester,
    ) async {
      await tester.pumpWidget(harness(brightness));
      for (final offset in [0.0, 10.0, 25.0, 40.0, TopBarTokens.collapseRange]) {
        controller.jumpTo(offset);
        await tester.pump();
        expect(fill(tester, CollapsingTopBar.surfaceKey).a, 1.0);
      }
    });
  }
}
