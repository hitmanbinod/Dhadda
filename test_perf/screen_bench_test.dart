// Bench code is test code: it may use test-only store and prefs hooks.
// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
// Rebuild cost per tab, each mounted alone, with the synthetic ledger.
//   flutter test test_perf/screen_bench_test.dart
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui_bench_test.dart' show synthetic;

void main() {
  final screens = <String, Widget Function()>{
    'home': () => HomeScreen(onAdd: () {}),
    'history': () => const HistoryScreen(),
    'insights': () => const InsightsScreen(),
    'ledger': () => const LentScreen(),
  };
  for (final e in screens.entries) {
    testWidgets('screen bench: ${e.key}', (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await tester.runAsync(store.load);
      store.transactions = synthetic(store);
      final first = Stopwatch()..start();
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
            home: Scaffold(body: e.value()),
          ),
        ),
      );
      first.stop();
      await tester.pumpAndSettle();
      final xs = <double>[];
      for (var i = 0; i < 5; i++) {
        final sw = Stopwatch()..start();
        store.notifyListeners();
        await tester.pump();
        xs.add(sw.elapsedMicroseconds / 1000);
      }
      xs.sort();
      // ignore: avoid_print
      print('SCREEN ${e.key.padRight(9)} first ${(first.elapsedMicroseconds / 1000).toStringAsFixed(1)} ms, rebuild ${xs[2].toStringAsFixed(1)} ms');
    });
  }
}
