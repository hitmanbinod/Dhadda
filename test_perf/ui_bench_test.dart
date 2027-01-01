// Bench code is test code: it may use test-only store and prefs hooks.
// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
// UI cost benchmark with a large synthetic ledger. Not part of `flutter test`
// (it lives outside test/); run it on demand:
//
//   flutter test test_perf/ui_bench_test.dart
//
// Times are wall-clock CPU for building and laying out frames in the test
// (JIT, no GPU), so compare runs of this file with each other, not with the
// phone.
import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _n = 10000;
const _runs = 5;

List<Txn> synthetic(ExpenseStore store) {
  final now = DateTime.now();
  final cats = store.categories.map((c) => c.id).toList();
  const notes = ['momo', 'bus', 'tea', 'rent', 'groceries', 'fuel', 'movie'];
  const modes = ['cash', 'bank', 'card', 'ewallet'];
  // Screens open on this month: on its first day too it has enough to scroll.
  final month = DateTime(now.year, now.month);
  DateTime dated(int i) {
    final date = now.subtract(Duration(minutes: i * 52));
    return i < 40 && date.isBefore(month)
        ? month.add(Duration(seconds: 40 - i))
        : date;
  }

  final out = <Txn>[
    for (var i = 0; i < _n; i++)
      Txn(
        id: 'b$i',
        type: i % 9 == 0 ? 'income' : 'expense',
        amount: 50.0 + (i * 37) % 4000,
        categoryId: cats[i % cats.length],
        date: dated(i).millisecondsSinceEpoch, // ~1 year
        note: notes[i % notes.length],
        mode: modes[i % modes.length],
        merchant: i % 3 == 0 ? 'Shop ${i % 40}' : null,
      ),
  ]..sort((a, b) => b.date.compareTo(a.date));
  return out;
}

Future<double> _time(Future<void> Function() body) async {
  final sw = Stopwatch()..start();
  await body();
  return sw.elapsedMicroseconds / 1000;
}

double _median(List<double> xs) => (xs..sort())[xs.length ~/ 2];

void main() {
  testWidgets('ui bench: $_n entries', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    store.transactions = synthetic(store);

    Finder nav(String label) => find.descendant(
      of: find.byType(FloatingBottomBar),
      matching: find.text(label),
    );

    final results = <String, List<double>>{};
    void add(String k, double v) => (results[k] ??= []).add(v);

    for (var r = 0; r < _runs; r++) {
      add(
        'home first frame',
        await _time(() async {
          await tester.pumpWidget(
            ChangeNotifierProvider<ExpenseStore>.value(
              value: store,
              child: MaterialApp(
                key: ValueKey(r),
                theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
                home: const RootShell(),
              ),
            ),
          );
        }),
      );
      await tester.pumpAndSettle();
      add(
        'home rebuild',
        await _time(() async {
          store.notifyListeners();
          await tester.pump();
        }),
      );
      add(
        'open history',
        await _time(() async {
          await tester.tap(nav('History'));
          await tester.pump();
        }),
      );
      await tester.pumpAndSettle();
      add(
        'history rebuild',
        await _time(() async {
          store.notifyListeners();
          await tester.pump();
        }),
      );
      add(
        'history search keystroke',
        await _time(() async {
          await tester.enterText(find.byType(TextField).first, 'mo');
          await tester.pump();
        }),
      );
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      add(
        'open insights',
        await _time(() async {
          await tester.tap(nav('Insights'));
          await tester.pump();
        }),
      );
      await tester.pumpAndSettle();
      add(
        'insights rebuild',
        await _time(() async {
          store.notifyListeners();
          await tester.pump();
        }),
      );
      await tester.tap(nav('Home'));
      await tester.pumpAndSettle();
    }

    // ignore: avoid_print
    print('BENCH $_n entries, median of $_runs (ms):');
    for (final e in results.entries) {
      // ignore: avoid_print
      print(
        'BENCH ${e.key.padRight(26)} ${_median(e.value).toStringAsFixed(1)}',
      );
    }
    expect(tester.takeException(), isNull);
  });
}
