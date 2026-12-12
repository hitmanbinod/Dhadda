// Pixel guard for the History list structure. The list is rendered with a
// 1-row, a 3-row and a 5-row day, plus a day that mixes plain rows with an
// event card, in both themes, and compared with a golden file. The goldens
// were captured from the one-item-per-day list; the one-item-per-row list
// must reproduce them exactly. Do not regenerate them to make a change pass.
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setOneHanded(false);
    var n = 0;
    Future<void> add(int day, String note, {String? projectId}) async {
      n++;
      await store.addTransaction(
        type: n % 4 == 0 ? 'income' : 'expense',
        amount: 100.0 * n,
        categoryId: n.isEven ? 'food' : 'travel',
        // Fixed past dates: no "Today" labels and no clock dependence.
        date: DateTime(2020, 3, day, 8 + (n % 9)),
        note: note,
        mode: n % 3 == 0 ? 'card' : 'cash',
        projectId: projectId ?? '',
      );
    }

    // Day 10: one row.
    await add(10, 'Solo');
    // Day 9: three rows.
    for (var i = 0; i < 3; i++) {
      await add(9, 'Three $i');
    }
    // Day 8: five rows.
    for (var i = 0; i < 5; i++) {
      await add(8, 'Five $i');
    }
    // Day 7: plain rows around an event card.
    final event = await store.addProject('Trek', 'Weekend');
    await add(7, 'Before event');
    await add(7, 'Event one', projectId: event);
    await add(7, 'Event two', projectId: event);
    await add(7, 'After event');
    await add(7, 'After event two');
    return store;
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('History rows match the golden: ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();

      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.build(const Color(0xFF009688), brightness),
            home: const Scaffold(body: HistoryScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('This month'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All time'));
      await tester.pumpAndSettle();

      expect(find.text('Solo'), findsOneWidget);
      expect(find.text('Five 4'), findsOneWidget);
      expect(find.text('After event two'), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/history_rows_${brightness.name}.png'),
      );
    });
  }
}
