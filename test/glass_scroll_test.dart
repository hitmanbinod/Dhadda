import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:expense/widgets/scroll_activity.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The frosted bars drop their blur while a list moves and get it back (with
/// a short fade) once it stops. One collapsing top bar and one nav capsule
/// share a scope, as the shell does.
void main() {
  late ScrollController controller;

  setUp(() => controller = ScrollController());
  tearDown(() => controller.dispose());

  Widget harness({bool reduceMotion = false, bool scoped = true}) {
    final body = Stack(
      children: [
        CollapsingTopBarHost(
          controller: controller,
          child: CustomScrollView(
            controller: controller,
            slivers: [
              CollapsingTopBar(
                header: const SizedBox(),
                title: const TopBarTitle('History'),
                trailing: const SizedBox(width: 48, height: 48),
                controller: controller,
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 60,
                  child: ListView(
                    key: const Key('chips'),
                    scrollDirection: Axis.horizontal,
                    children: const [SizedBox(width: 2000, height: 60)],
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(key: Key('content'), height: 2000),
              ),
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
    );
    return MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(400, 700),
          disableAnimations: reduceMotion,
        ),
        child: Scaffold(
          body: scoped ? ScrollActivityScope(child: body) : body,
        ),
      ),
    );
  }

  /// Top bar (collapsed) and nav capsule.
  Finder blurs() => find.byType(BackdropFilter);

  Future<void> start(WidgetTester tester, {bool reduceMotion = false}) async {
    await tester.pumpWidget(harness(reduceMotion: reduceMotion));
    controller.jumpTo(TopBarTokens.collapseRange);
    await tester.pumpAndSettle();
  }

  const grace = Duration(milliseconds: 100);
  const restore = Duration(milliseconds: 150);

  testWidgets('glass at rest, flat while dragging, glass after it settles', (
    tester,
  ) async {
    await start(tester);
    expect(blurs(), findsOneWidget, reason: 'only the nav capsule is glass');

    final gesture = await tester.startGesture(const Offset(200, 300));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(blurs(), findsNothing, reason: 'a list is moving');
    await tester.pump(const Duration(seconds: 1));
    expect(blurs(), findsNothing, reason: 'still held down');

    await gesture.up();
    await tester.pump();
    // Scrolling ended; inside the grace period nothing comes back yet.
    expect(blurs(), findsNothing);
    await tester.pump(const Duration(milliseconds: 50));
    expect(blurs(), findsNothing);
    await tester.pump(grace);
    await tester.pump(const Duration(milliseconds: 30));
    expect(blurs(), findsOneWidget, reason: 'fade has started');
    await tester.pump(restore);
    expect(blurs(), findsOneWidget);
  });

  testWidgets('flat for the whole fling, glass after the last frame of it', (
    tester,
  ) async {
    await start(tester);
    await tester.flingFrom(const Offset(200, 300), const Offset(0, -300), 8000);
    await tester.pump(const Duration(milliseconds: 100));
    expect(blurs(), findsNothing, reason: 'ballistic scroll still running');
    // Frames continue until the fling and the restore are done.
    await tester.pumpAndSettle();
    expect(blurs(), findsOneWidget);
  });

  testWidgets('a new touch during the restore fade goes flat again at once', (
    tester,
  ) async {
    await start(tester);
    final first = await tester.startGesture(const Offset(200, 300));
    await first.moveBy(const Offset(0, -40));
    await tester.pump();
    await first.up();
    await tester.pump();
    await tester.pump(grace);
    await tester.pump(const Duration(milliseconds: 60));
    expect(blurs(), findsOneWidget, reason: 'mid-fade');

    final second = await tester.startGesture(const Offset(200, 300));
    await second.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(blurs(), findsNothing);
    await tester.pump(restore * 2);
    expect(blurs(), findsNothing, reason: 'the fade does not run while held');
    await second.up();
    await tester.pumpAndSettle();
    expect(blurs(), findsOneWidget);
  });

  testWidgets('a quick second fling inside the grace period never restores', (
    tester,
  ) async {
    await start(tester);
    final first = await tester.startGesture(const Offset(200, 300));
    await first.moveBy(const Offset(0, -40));
    await first.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final second = await tester.startGesture(const Offset(200, 300));
    await second.moveBy(const Offset(0, -40));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(blurs(), findsNothing);
    await second.up();
    await tester.pumpAndSettle();
    expect(blurs(), findsOneWidget);
  });

  testWidgets('a horizontal chip row does not drop the glass', (tester) async {
    await start(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('chips'))),
    );
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump();
    expect(blurs(), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(blurs(), findsOneWidget);
  });

  testWidgets('reduce motion brings the glass back at once', (tester) async {
    await start(tester, reduceMotion: true);
    expect(blurs(), findsOneWidget);
    final gesture = await tester.startGesture(const Offset(200, 300));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(blurs(), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(blurs(), findsOneWidget, reason: 'no grace, no fade');
  });

  testWidgets('flat fill is the same tint, more opaque, and fades back', (
    tester,
  ) async {
    await start(tester);
    double navFillAlpha() {
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(FloatingBottomBar),
          matching: find.byWidgetPredicate(
            (w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).border != null &&
                (w.decoration as BoxDecoration).borderRadius != null &&
                (w.decoration as BoxDecoration).color != null,
          ),
        ).first,
      );
      return (box.decoration as BoxDecoration).color!.a;
    }

    expect(navFillAlpha(), closeTo(DesignTokens.navCapsuleFillAlpha, 0.01));
    final gesture = await tester.startGesture(const Offset(200, 300));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(navFillAlpha(), closeTo(DesignTokens.glassPlainAlpha, 0.01));
    await gesture.up();
    await tester.pump();
    await tester.pump(grace);
    await tester.pump(restore ~/ 2);
    final mid = navFillAlpha();
    expect(mid, lessThan(DesignTokens.glassPlainAlpha));
    expect(mid, greaterThan(DesignTokens.navCapsuleFillAlpha));
    await tester.pump(restore);
    expect(navFillAlpha(), closeTo(DesignTokens.navCapsuleFillAlpha, 0.01));
  });

  testWidgets('flat while a sheet covers it, glass once the sheet has left', (
    tester,
  ) async {
    await start(tester);
    expect(blurs(), findsOneWidget);
    final nav = Navigator.of(tester.element(find.byType(FloatingBottomBar)));
    showModalBottomSheet<void>(
      context: nav.context,
      builder: (_) => const SizedBox(height: 200),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(blurs(), findsNothing, reason: 'flat from the first frame');
    await tester.pumpAndSettle();
    expect(blurs(), findsNothing, reason: 'flat for as long as it is covered');

    nav.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(blurs(), findsNothing, reason: 'the sheet is still leaving');
    await tester.pumpAndSettle();
    expect(blurs(), findsOneWidget);
  });

  testWidgets('a bar outside any scope keeps its glass (the top bar has its own)', (tester) async {
    await tester.pumpWidget(harness(scoped: false));
    controller.jumpTo(TopBarTokens.collapseRange);
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(const Offset(200, 300));
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
    expect(blurs(), findsOneWidget, reason: 'only the nav capsule');
    expect(
      find.descendant(
        of: find.byType(FloatingBottomBar),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
  });
}
