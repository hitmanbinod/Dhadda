import 'package:expense/models.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/spend_comparison.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Txn _spend(String id, double amount, DateTime date, {String ledgerId = 'p'}) =>
    Txn(
      id: id,
      type: 'expense',
      amount: amount,
      categoryId: 'food',
      date: date.millisecondsSinceEpoch,
      ledgerId: ledgerId,
    );

void main() {
  final now = DateTime(2026, 11, 26, 15);

  test('compares day 1 to today against the same span last month', () {
    final result = monthToDateComparison([
      _spend('a', 100, DateTime(2026, 11, 1)),
      _spend('b', 20, DateTime(2026, 11, 26, 9)),
      _spend('c', 500, DateTime(2026, 11, 30)), // after today: ignored
      _spend('d', 100, DateTime(2026, 10, 1)),
      _spend('e', 36, DateTime(2026, 10, 26, 8)),
      _spend('f', 900, DateTime(2026, 10, 30)), // after today: ignored
    ], now)!;
    expect(result.current, 120);
    expect(result.previous, 136);
    expect(result.direction, -1);
    expect(result.percent, 12);
  });

  test('higher spend uses the up direction; equal spend is "same"', () {
    final higher = monthToDateComparison([
      _spend('a', 200, DateTime(2026, 11, 2)),
      _spend('b', 100, DateTime(2026, 10, 2)),
    ], now)!;
    expect(higher.direction, 1);
    expect(higher.percent, 100);

    final same = monthToDateComparison([
      _spend('a', 100, DateTime(2026, 11, 2)),
      _spend('b', 100, DateTime(2026, 10, 2)),
    ], now)!;
    expect(same.direction, 0);
    expect(same.percent, 0);
  });

  test('no previous-month spending keeps a neutral no-baseline row', () {
    final result = monthToDateComparison([
      _spend('a', 50, DateTime(2026, 11, 2)),
    ], now)!;
    expect(result.hasBaseline, isFalse);
    expect(result.previous, 0);
    expect(result.percent, 0);
    expect(result.direction, 0);
  });

  test('no spending at all hides the line', () {
    expect(monthToDateComparison([], now), isNull);
  });

  testWidgets('renders the exact lower-spend wording', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: const Scaffold(
          body: SpendComparisonLine(
            comparison: SpendComparison(
              current: 88,
              previous: 100,
              percent: 12,
              direction: -1,
            ),
          ),
        ),
      ),
    );
    final rich = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('12%'),
    );
    expect(rich, findsOneWidget);
    expect(
      tester.widget<RichText>(rich).text.toPlainText(),
      '12% less than this time last month',
    );
    expect(find.byIcon(AppIcons.arrowDown), findsOneWidget);
  });

  testWidgets('renders the exact higher-spend wording', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: const Scaffold(
          body: SpendComparisonLine(
            comparison: SpendComparison(
              current: 120,
              previous: 100,
              percent: 20,
              direction: 1,
            ),
          ),
        ),
      ),
    );
    final rich = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('20%'),
    );
    expect(
      tester.widget<RichText>(rich).text.toPlainText(),
      '20% more than this time last month',
    );
    expect(find.byIcon(AppIcons.arrowUp), findsOneWidget);
  });

  testWidgets('renders the neutral no-baseline wording', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
        home: const Scaffold(
          body: SpendComparisonLine(
            comparison: SpendComparison(
              current: 50,
              previous: 0,
              percent: 0,
              direction: 0,
              hasBaseline: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text(kSpendComparisonNoBaseline), findsOneWidget);
    expect(find.byIcon(AppIcons.info), findsOneWidget);
  });
}
