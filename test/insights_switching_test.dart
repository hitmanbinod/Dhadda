import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Period switching glides: the summary card changes height over 300 ms
/// instead of in one frame, and nothing swaps for a placeholder.
void main() {
  Future<ExpenseStore> store() async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    final now = DateTime.now();
    await s.addTransaction(
      type: 'expense',
      amount: 500,
      categoryId: 'food',
      date: DateTime(now.year, now.month, 1, 12),
      note: 'Momo',
      mode: 'cash',
    );
    await s.addTransaction(
      type: 'expense',
      amount: 1000,
      categoryId: 'shopping',
      date: DateTime(now.year, now.month - 1, 5, 12),
      note: 'Jacket',
      mode: 'cash',
    );
    return s;
  }

  Future<void> pump(WidgetTester tester, ExpenseStore s, bool reduce) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: s,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
            child: child!,
          ),
          home: const Scaffold(body: InsightsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double summaryHeight(WidgetTester tester) =>
      tester.getSize(find.byKey(const Key('insights-summary-card'))).height;

  testWidgets('summary card glides to its new height', (tester) async {
    final s = await store();
    await pump(tester, s, false);
    final month = summaryHeight(tester);
    expect(find.textContaining('than last month'), findsOneWidget);
    await tester.tap(find.text('Year'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = summaryHeight(tester);
    await tester.pumpAndSettle();
    final year = summaryHeight(tester);
    expect(year, isNot(month), reason: 'the card changes height');
    final lo = year < month ? year : month;
    final hi = year < month ? month : year;
    expect(mid, inExclusiveRange(lo, hi), reason: 'still gliding at 100 ms');
    expect(find.textContaining('Spent in'), findsOneWidget);
  });

  testWidgets('reduced motion jumps straight to the new height', (
    tester,
  ) async {
    final s = await store();
    await pump(tester, s, true);
    final month = summaryHeight(tester);
    await tester.tap(find.text('Year'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(summaryHeight(tester), isNot(month));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a Range period leaves no tab selected and shows its name', (
    tester,
  ) async {
    final s = await store();
    await pump(tester, s, false);
    await tester.tap(find.text('Range'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fiscal year').last);
    await tester.pumpAndSettle();
    expect(find.text('Range'), findsNothing);
    expect(find.text('Fiscal year'), findsOneWidget);
    expect(find.textContaining('Spent in Fiscal year'), findsOneWidget);
  });
}
