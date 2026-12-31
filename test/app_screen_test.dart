import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/top_bar_tokens.dart';

import 'package:expense/widgets/app_screen.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/page.dart' show tabScrollBottomPadding;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regression cover for the "over-scroll into a blank screen" bug: the scroll
/// extent must be content height only, short tabs must not scroll, the pinned
/// bar must stay on screen, and the Lent empty state must not add slack.
void main() {
  Widget harness({
    required ScrollController controller,
    required double contentHeight,
  }) {
    return MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Scaffold(
        body: SizedBox(
          height: 600,
          child: AppScreen(
            controller: controller,
            title: const TopBarTitle('Insights'),
            trailing: const SizedBox(width: 48, height: 48),
            slivers: [
              SliverToBoxAdapter(child: SizedBox(height: contentHeight)),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('short tab has no scroll extent and keeps the bar pinned', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      harness(controller: controller, contentHeight: 100),
    );
    await tester.pumpAndSettle();

    expect(controller.position.maxScrollExtent, 0);
    expect(find.text('Insights'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Insights')).dy, lessThan(TopBarTokens.expandedHeight));

    final scroll = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView),
    );
    expect(scroll.physics, isA<ClampingScrollPhysics>());
  });

  testWidgets('long tab stops at content plus nav clearance, not slack', (
    tester,
  ) async {
    const viewport = 600.0;
    const content = 1200.0;
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(400, viewport)),
        child: harness(controller: controller, contentHeight: content),
      ),
    );
    await tester.pumpAndSettle();

    final clearance = tabScrollBottomPadding(
      tester.element(find.byType(CustomScrollView)),
    );
    expect(
      controller.position.maxScrollExtent,
      closeTo(
        TopBarTokens.expandedHeight + content + clearance - viewport,
        1,
      ),
    );

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Insights'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Insights')).dy, lessThan(TopBarTokens.expandedHeight));
  });

  // Phone bug (Ledger with one loan expanded): the list could scroll only
  // ~40dp, less than the collapse. The collapse snap aimed at its end,
  // stopped at the end, saw a new scroll end mid-range and snapped again,
  // forever; the list never went idle and every tap became a scroll.
  testWidgets('a list shorter than the collapse settles and takes taps', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    var taps = 0;
    Widget build(double content) => MediaQuery(
      data: const MediaQueryData(size: Size(400, 600)),
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            height: 600,
            child: AppScreen(
              controller: controller,
              title: const TopBarTitle('Ledger'),
              trailing: const SizedBox(width: 48, height: 48),
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: content,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: TextButton(
                        onPressed: () => taps++,
                        child: const Text('Tap me'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Size the content so the list can scroll exactly 70dp: past the 50dp
    // snap point, short of the full 108dp collapse.
    await tester.pumpWidget(build(600));
    await tester.pumpAndSettle();
    final content = 600 + 70 - controller.position.maxScrollExtent;
    await tester.pumpWidget(build(content));
    await tester.pumpAndSettle();
    expect(controller.position.maxScrollExtent, closeTo(70, 0.5));

    await tester.drag(find.text('Tap me'), const Offset(0, -110));
    // With the bug this never settles (pumpAndSettle times out).
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(70, 0.5));
    expect(controller.position.isScrollingNotifier.value, isFalse);

    await tester.tap(find.text('Tap me'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('Lent empty state does not scroll and centres its message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: const Scaffold(body: SafeArea(child: LentScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final message = find.text('Money you lend or borrow shows here.');
    expect(message, findsOneWidget);
    final scroll = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView),
    );
    expect(scroll.physics, isA<ClampingScrollPhysics>());
    expect(scroll.controller!.position.maxScrollExtent, 0);
    final centre = tester.getCenter(message).dy;
    expect(centre, greaterThan(164));
    expect(centre, lessThan(800));
  });
}
