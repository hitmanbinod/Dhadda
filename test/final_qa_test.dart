import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Final-QA layout matrix. Presentation only: no data or behaviour changes.
void main() {
  Future<ExpenseStore> readyStore({
    required bool empty,
    required bool oneHanded,
    required bool hidden,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    if (!empty) {
      await store.addTransaction(
        type: 'expense',
        amount: 250,
        categoryId: 'food',
        date: DateTime(2026, 11, 4, 12),
        note: 'Momo',
        mode: 'cash',
      );
      await store.addLoan(
        person: 'Ram',
        amount: 1000,
        date: DateTime(2026, 11, 3),
      );
    }
    if (oneHanded) await store.setOneHanded(true);
    if (hidden) await store.setHideBalance(true);
    return store;
  }

  Widget shell(ExpenseStore store, Brightness brightness, Color seed) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(seed, brightness),
          home: const RootShell(),
        ),
      );

  Finder navLabel(String label) => find.descendant(
        of: find.byType(FloatingBottomBar),
        matching: find.text(label),
      );

  testWidgets('phone QA matrix: four tabs, one bar and stable chrome', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final width in [360.0, 412.0]) {
      tester.view.physicalSize = Size(width, 820);
      tester.view.devicePixelRatio = 1.0;
      for (final brightness in Brightness.values) {
        for (final seed in const [Color(0xFF009688), Color(0xFF6750A4)]) {
          for (final config in [
            (empty: false, oneHanded: false, hidden: false, scaled: false),
            (empty: true, oneHanded: true, hidden: true, scaled: true),
          ]) {
            tester.platformDispatcher.textScaleFactorTestValue =
                config.scaled ? 1.15 : 1.0;
            final store = await readyStore(
              empty: config.empty,
              oneHanded: config.oneHanded,
              hidden: config.hidden,
            );
            await tester.pumpWidget(shell(store, brightness, seed));
            await tester.pumpAndSettle();

            for (final label in ['Home', 'History', 'Insights', 'Ledger']) {
              await tester.tap(navLabel(label));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: '$label $width $brightness $seed $config');
              expect(find.byType(FloatingBottomBar), findsOneWidget);
              expect(find.byKey(const Key('home-add')), findsOneWidget);
              if (label == 'Home') {
                expect(find.byKey(const Key('home-account-switch')), findsOneWidget);
                expect(find.byKey(const Key('home-more')), findsOneWidget);
              } else {
                expect(find.byTooltip('Settings'), findsOneWidget);
              }
            }
            // Dispose the shell before the next store/theme combination.
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpAndSettle();
          }
        }
      }
    }
    addTearDown(tester.view.resetPhysicalSize);
  });

  testWidgets('wide layout keeps the rail and hides the phone bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore(
      empty: false,
      oneHanded: false,
      hidden: false,
    );
    await tester.pumpWidget(shell(store, Brightness.light, const Color(0xFF009688)));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(FloatingBottomBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
