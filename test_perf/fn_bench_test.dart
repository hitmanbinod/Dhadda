// Bench code is test code: it may use test-only store and prefs hooks.
// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
// Per-function cost with the same synthetic ledger as ui_bench_test.dart.
//   flutter test test_perf/fn_bench_test.dart
import 'package:expense/analytics.dart';
import 'package:expense/app_dates.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/widgets/spend_comparison.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui_bench_test.dart' show synthetic;

double _ms(void Function() f, {int runs = 5}) {
  final xs = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    f();
    xs.add(sw.elapsedMicroseconds / 1000);
  }
  xs.sort();
  return xs[runs ~/ 2];
}

void main() {
  test('fn bench', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    store.transactions = synthetic(store);
    final now = DateTime.now();
    final period = appCalendar.periodOf(now);
    final all = store.ledgerTransactions;

    final rows = <String, double>{
      'ledgerTransactions': _ms(() => store.ledgerTransactions),
      'computeMonthlyAnalytics': _ms(
        () => computeMonthlyAnalytics(
          all,
          period.start,
          periodStart: period.start,
          periodEnd: period.end,
        ),
      ),
      'monthToDateComparison': _ms(() => monthToDateComparison(all, now)),
      'computeInsightData': _ms(
        () => computeInsightData(
          txns: all,
          filters: const InsightFilters(),
          now: now,
          categories: store.categories,
          ledgers: store.ledgers(),
          ledgerOf: (t) => t.ledgerId,
        ),
      ),
      'categoryOf x10k': _ms(() {
        for (final t in all) {
          store.categoryOf(t.categoryId);
        }
      }),
      'accountName x10k': _ms(() {
        for (final t in all) {
          store.accountName(t.effectiveAccountId);
        }
      }),
      'AppTheme.build light+dark': _ms(() {
        AppTheme.build(const Color(0xFF009688), Brightness.light);
        AppTheme.build(const Color(0xFF009688), Brightness.dark);
      }),
      'dateTime x10k': _ms(() {
        for (final t in all) {
          t.dateTime;
        }
      }),
    };
    for (final e in rows.entries) {
      // ignore: avoid_print
      print('FN ${e.key.padRight(26)} ${e.value.toStringAsFixed(2)} ms');
    }
  });
}
