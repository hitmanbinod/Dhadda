// History caches its filtered list and day groups. The cache must refresh
// after every kind of change and must not recompute on a plain rebuild.
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('cache refreshes after add, edit, delete and a filter change', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setOneHanded(false);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day, 12);
    await store.addTransaction(
      type: 'expense',
      amount: 120,
      categoryId: 'food',
      date: day,
      note: 'Alpha',
      mode: 'cash',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const Scaffold(body: HistoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);

    // An unrelated rebuild reuses the cache.
    final passes = historyFilterPasses;
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const Scaffold(body: HistoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(historyFilterPasses, passes);

    // Add.
    await tester.runAsync(
      () => store.addTransaction(
        type: 'expense',
        amount: 80,
        categoryId: 'travel',
        date: day,
        note: 'Bravo',
        mode: 'card',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Bravo'), findsOneWidget);
    expect(historyFilterPasses, greaterThan(passes));

    // Edit.
    final bravo = store.transactions.firstWhere((t) => t.note == 'Bravo');
    await tester.runAsync(() => store.updateTransaction(bravo.id, note: 'Zulu'));
    await tester.pumpAndSettle();
    expect(find.text('Bravo'), findsNothing);
    expect(find.text('Zulu'), findsOneWidget);

    // Filter change: search narrows the list.
    await tester.enterText(find.byType(TextField).first, 'alp');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Zulu'), findsNothing);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Zulu'), findsOneWidget);

    // Delete.
    await tester.runAsync(() => store.deleteTransaction(bravo.id));
    await tester.pumpAndSettle();
    expect(find.text('Zulu'), findsNothing);
    expect(find.text('Alpha'), findsOneWidget);
  });

  testWidgets('one list item per row: a long day builds lazily', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setOneHanded(false);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day, 12);
    for (var i = 0; i < 60; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 10.0 + i,
        categoryId: 'food',
        date: day.subtract(Duration(minutes: i)),
        note: 'Row $i',
        mode: 'cash',
      );
    }
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const Scaffold(body: HistoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Row 0'), findsOneWidget);
    expect(find.text('Row 59'), findsNothing);
    expect(find.textContaining('Row '), findsWidgets);
    expect(find.byKey(ValueKey('history-day-total-${DateTime(now.year, now.month, now.day)}')), findsOneWidget);
  });
}
