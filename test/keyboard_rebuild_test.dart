import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;

/// The keyboard moves over many frames. The shell, the four tabs and the two
/// bars must sit still through it, or typing stutters.
void main() {
  testWidgets('moving the keyboard rebuilds and resizes no tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    store.transactions = synthetic(store).take(60).toList();

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Build every tab once.
    for (final tab in const ['home', 'insights', 'ledger', 'history']) {
      await tester.tap(find.byKey(Key('nav-$tab')));
      await tester.pumpAndSettle();
    }

    // As Android reports it: the system inset gives way to the keyboard.
    Future<void> keyboard(double height) async {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      tester.view.viewPadding = const FakeViewPadding(bottom: 24);
      tester.view.padding = FakeViewPadding(bottom: height >= 24 ? 0 : 24);
      await tester.pump(const Duration(milliseconds: 16));
    }

    await keyboard(0);
    final tabs = find.byType(IndexedStack);
    final size = tester.getSize(tabs);

    final rebuilt = <String>{};
    debugOnRebuildDirtyWidget = (element, _) =>
        rebuilt.add('${element.widget.runtimeType}');
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (final height in const [40.0, 120.0, 200.0, 280.0, 300.0]) {
      await keyboard(height);
    }
    debugOnRebuildDirtyWidget = null;

    expect(tester.getSize(tabs), size);
    for (final type in [
      RootShell,
      IndexedStack,
      CollapsingTopBar,
      FloatingBottomBar,
    ]) {
      expect(rebuilt, isNot(contains('$type')), reason: '$rebuilt');
    }
    for (final screen in const [
      'HomeScreen',
      'HistoryScreen',
      'InsightsScreen',
      'LentScreen',
      'AppScreen',
      'CustomScrollView',
    ]) {
      expect(rebuilt, isNot(contains(screen)), reason: '$rebuilt');
    }

    // The last row can still be scrolled above the keyboard.
    final list = tester
        .state<ScrollableState>(
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .hitTestable()
              .first,
        )
        .position;
    for (var i = 0; i < 40; i++) {
      list.jumpTo(list.maxScrollExtent);
      await tester.pump();
    }
    expect(
      tester.getBottomLeft(find.textContaining('movie').hitTestable().last).dy,
      lessThan(900 - 300),
    );
  });
}
