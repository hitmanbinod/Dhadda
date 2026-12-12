import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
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
    expect(tester.getTopLeft(find.text('Insights')).dy, lessThan(160));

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
      closeTo(156 + content + clearance - viewport, 1),
    );

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(find.text('Insights'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Insights')).dy, lessThan(160));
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
    expect(centre, greaterThan(156));
    expect(centre, lessThan(800));
  });
}
