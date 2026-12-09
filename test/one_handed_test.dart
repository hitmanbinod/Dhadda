import 'dart:convert';

import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ExpenseStore> ready({bool oneHanded = false}) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    if (oneHanded) await store.setOneHanded(true);
    return store;
  }

  Widget shell(ExpenseStore store, Widget child) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: SafeArea(child: child)),
        ),
      );

  test('one-handed mode is off by default and persists an explicit choice',
      () async {
    final store = await ready();
    expect(store.oneHanded, isFalse);
    await store.setOneHanded(true);
    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.oneHanded, isTrue);
    await reloaded.setOneHanded(false);
    expect(reloaded.oneHanded, isFalse);
  });

  test('a legacy stored value without an explicit choice stays off', () async {
    SharedPreferences.setMockInitialValues({
      'expense_meta_v1': jsonEncode({'one_handed_mode': true}),
    });
    final store = ExpenseStore();
    await store.load();
    expect(store.oneHanded, isFalse);
  });

  testWidgets('History shows filter pills, not tabs, in both one-handed modes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    for (final oneHanded in [false, true]) {
      final store = await ready(oneHanded: oneHanded);
      await tester.pumpWidget(shell(store, const HistoryScreen()));
      await tester.pumpAndSettle();
      // The old History tabs are gone: neither mode has a segmented control.
      expect(find.byType(SegmentedTabs), findsNothing);
      final pill = find.byWidgetPredicate(
        (w) => w is AppFilterChip && w.label == 'This month',
      );
      expect(pill, findsOneWidget);
      expect(tester.getTopLeft(pill).dy, lessThan(400));
    }
  });

  testWidgets('Insights keeps its pill row at the top in one-handed mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await ready(oneHanded: true);
    await tester.pumpWidget(shell(store, const InsightsScreen()));
    await tester.pumpAndSettle();
    // The period control and the pills stay under the title, not at the
    // bottom, in one-handed mode.
    expect(find.byKey(const Key('insights-period')), findsOneWidget);
    expect(find.byKey(const Key('insights-share-button')), findsOneWidget);
    final titleY = tester.getTopLeft(find.text('Insights')).dy;
    final periodY =
        tester.getTopLeft(find.byKey(const Key('insights-period'))).dy;
    final pillY = tester.getTopLeft(
      find.byWidgetPredicate(
        (w) => w is AppFilterChip && w.label == 'Range',
      ),
    ).dy;
    expect(periodY, greaterThan(titleY));
    expect(pillY, greaterThan(periodY));
    expect(tester.takeException(), isNull);
  });

  testWidgets('History filter pills never overlap the floating bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    for (final oneHanded in [false, true]) {
      final store = await ready(oneHanded: oneHanded);
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
            home: Scaffold(
              body: Stack(
                children: [
                  const HistoryScreen(),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 18,
                    child: SizedBox(
                      height: 64,
                      child: FloatingBottomBar(
                        selectedIndex: 1,
                        onDestinationSelected: (_) {},
                        onAdd: () {},
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final pillRect = tester.getRect(find.byType(SingleChildScrollView).first);
      final barRect = tester.getRect(find.byType(FloatingBottomBar));
      expect(
        pillRect.overlaps(barRect),
        isFalse,
        reason: 'oneHanded=$oneHanded pills=$pillRect bar=$barRect',
      );
      expect(pillRect.bottom, lessThan(barRect.top));
    }
  });

  testWidgets('Lent toggles move to the bottom', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await ready(oneHanded: true);
    await tester.pumpWidget(shell(store, const LentScreen()));
    await tester.pumpAndSettle();
    final titleY = tester.getTopLeft(find.text('Ledger').first).dy;
    final tabsY = tester.getTopLeft(find.byType(SegmentedTabs).first).dy;
    expect(tabsY, greaterThan(titleY));
    expect(tester.takeException(), isNull);
  });
}
