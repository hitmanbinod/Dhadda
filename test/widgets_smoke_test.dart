import 'dart:async';

import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/database_problem_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/lock_screen.dart';
import 'package:expense/screens/menu_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/security.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps every screen at phone + desktop widths and fails on any
/// layout exception (overflow, unbounded height, missing direction).
/// This is the automated padding/spacing audit.
Future<ExpenseStore> _readyStore() async {
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await store.load();
  await store.addTransaction(
    type: 'expense',
    amount: 500,
    categoryId: 'food',
    date: DateTime(2026, 9, 4),
    note: 'Daal',
    mode: 'cash',
  );
  await store.addLoan(
    person: 'Sandesh',
    amount: 1000,
    date: DateTime(2026, 9, 3),
  );
  return store;
}

Future<void> _pumpScreen(
  WidgetTester tester,
  ExpenseStore store,
  Widget screen, {
  Brightness brightness = Brightness.dark,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), brightness),
      home: ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: Scaffold(body: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('all screens lay out cleanly on a phone (360x740)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _readyStore();
    final engine = LinkEngine(store);

    await _pumpScreen(
      tester,
      store,
      HomeScreen(onAdd: () {}, onSync: () async => 'Up to date.'),
    );
    await _pumpScreen(tester, store, const InsightsScreen());
    await _pumpScreen(tester, store, const HistoryScreen());
    await _pumpScreen(tester, store, const LentScreen());
    await _pumpScreen(tester, store, MenuScreen(engine: engine));
    await _pumpScreen(tester, store, SettingsScreen(engine: engine));
    await _pumpScreen(tester, store, AddScreen(onSaved: () {}));
    await _pumpScreen(
      tester,
      store,
      LockScreen(
        vault: PinVault(await SharedPreferences.getInstance()),
        onUnlock: () {},
      ),
    );
    await _pumpScreen(
      tester,
      store,
      DatabaseProblemScreen(
        message: "Dhadda couldn't open the file holding your transactions.",
        onRetry: () {},
        onStartEmpty: () {},
        onRestore: (_) async {},
      ),
    );
    engine.stop();
  });

  testWidgets('the recovery screen offers every way out and reports the tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    var retried = 0;
    var startedEmpty = 0;
    final restoring = <Completer<void>>[];

    await tester.pumpWidget(
      MaterialApp(
        home: DatabaseProblemScreen(
          message: "Dhadda couldn't open the file holding your transactions.",
          onRetry: () => retried++,
          onStartEmpty: () => startedEmpty++,
          onRestore: (_) {
            restoring.add(Completer<void>());
            return restoring.last.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // The user must be able to tell what happened and that nothing was lost.
    expect(find.text('Your data could not be opened'), findsOneWidget);
    expect(find.textContaining('Nothing deleted'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(retried, 1);

    // While a restore runs nothing else may move the database.
    await tester.tap(find.text('Restore a backup'));
    await tester.pump();
    for (final label in [
      'Try again',
      'Restore a backup',
      'Start with an empty tracker',
    ]) {
      await tester.tap(find.text(label));
    }
    await tester.pump();
    expect((retried, restoring.length, startedEmpty), (1, 1, 0));
    restoring.single.complete();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start with an empty tracker'));
    await tester.pumpAndSettle();
    expect(startedEmpty, 1);
  });

  testWidgets('home + history lay out cleanly on desktop (1280x800)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _readyStore();
    await _pumpScreen(
      tester,
      store,
      HomeScreen(onAdd: () {}, onSync: () async => 'Up to date.'),
    );
    await _pumpScreen(tester, store, const InsightsScreen());
    await _pumpScreen(tester, store, const HistoryScreen());
    await _pumpScreen(tester, store, const LentScreen());
  });

  testWidgets('every screen survives 1.3x text at phone and desktop widths',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetPhysicalSize);

      for (final size in [const Size(360, 740), const Size(1280, 800)]) {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          tester.view.physicalSize = size;
          final store = await _readyStore();
          final engine = LinkEngine(store);
          final screens = <Widget>[
            HomeScreen(onAdd: () {}, onSync: () async => 'Up to date.'),
            const InsightsScreen(),
            const HistoryScreen(),
            const LentScreen(),
            MenuScreen(engine: engine),
            SettingsScreen(engine: engine),
            AddScreen(onSaved: () {}),
          ];
          for (final screen in screens) {
            await _pumpScreen(
              tester,
              store,
              screen,
              brightness: brightness,
            );
          }
          engine.stop();
        }
      }
    });
}
