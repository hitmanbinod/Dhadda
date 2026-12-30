// "Clear · N" chip and the Type-aware Category menu, on History and Insights.
import 'package:expense/models.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ExpenseStore> _pump(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await tester.runAsync(store.load);
  await tester.runAsync(store.selectAllAccounts);
  await tester.pumpWidget(
    ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: Scaffold(body: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return store;
}

Future<void> _choose(WidgetTester tester, String pill, String item) async {
  await tester.tap(find.text(pill).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  final chip = find.byKey(const Key('filter-clear-chip'));

  for (final name in ['History', 'Insights']) {
    final Widget Function() screen = name == 'History'
        ? () => const HistoryScreen()
        : () => const InsightsScreen();

    testWidgets('$name: chip hidden at defaults, counts, resets', (t) async {
      final store = await _pump(t, screen());
      final food = store.categories.firstWhere((c) => c.type == 'expense');
      expect(chip, findsNothing);

      await _choose(t, 'Type', 'Expense');
      expect(chip, findsOneWidget);
      expect(find.text('Clear · 1'), findsOneWidget);

      await _choose(t, 'Category', food.name);
      expect(find.text('Clear · 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Clear 2 filters'), findsOneWidget);

      await t.tap(chip);
      await t.pumpAndSettle();
      expect(chip, findsNothing);
      expect(find.text('Type'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
    });

    testWidgets('$name: Category menu follows Type', (t) async {
      final store = await _pump(t, screen());
      final expense = store.categories.where((c) => c.type == 'expense');
      final income = store.categories.where((c) => c.type == 'income');
      expect(income, isNotEmpty);

      // All types: both kinds under two section headers.
      await t.tap(find.text('Category').first);
      await t.pumpAndSettle();
      expect(find.text('Expense'), findsOneWidget);
      // History's money bar has an Income of its own.
      expect(find.text('Income'), findsWidgets);
      expect(find.text('All categories'), findsOneWidget);
      await t.tapAt(const Offset(5, 890));
      await t.pumpAndSettle();

      await _choose(t, 'Type', 'Income');
      await t.tap(find.text('Category').first);
      await t.pumpAndSettle();
      expect(find.text('Expense'), findsNothing);
      expect(find.text(income.first.name), findsWidgets);
      expect(find.text(expense.first.name), findsNothing);
      await t.tapAt(const Offset(5, 890));
      await t.pumpAndSettle();

      await _choose(t, 'Income', 'Expense');
      await t.tap(find.text('Category').first);
      await t.pumpAndSettle();
      expect(find.text(expense.first.name), findsWidgets);
      expect(find.text(income.first.name), findsNothing);
    });

    testWidgets('$name: a category of the other kind resets silently', (
      t,
    ) async {
      final store = await _pump(t, screen());
      final income = store.categories.firstWhere((c) => c.type == 'income');
      await t.tap(find.text('Category').first);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text(income.name).last);
      await t.pumpAndSettle();
      await t.tap(find.text(income.name).last);
      await t.pumpAndSettle();
      expect(find.text('Clear · 1'), findsOneWidget);

      await _choose(t, 'Type', 'Expense');
      // Category fell back to 'all'; only Type counts now.
      expect(find.text('Clear · 1'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  test('categoryMenuItems groups only when Type is All', () {
    final cats = defaultCategories();
    final all = categoryMenuItems(cats, 'all');
    expect(all.where((i) => i.isHeader).map((i) => i.label), [
      'Expense',
      'Income',
    ]);
    expect(all.first.value, 'all');
    final exp = categoryMenuItems(cats, 'expense');
    expect(exp.any((i) => i.isHeader), isFalse);
    expect(
      exp
          .skip(1)
          .every(
            (i) => cats.firstWhere((c) => c.id == i.value).type == 'expense',
          ),
      isTrue,
    );
  });
}
