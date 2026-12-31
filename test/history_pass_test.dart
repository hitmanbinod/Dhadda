// Phase 2 release 2: History filter order, day totals, sort accent, day
// header semantics, export file name.
import 'package:expense/app_dates.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('export file name follows the period shown', () {
    final now = DateTime(2026, 12, 16);
    setAppCalendar('ad');
    expect(historyExportName(dateKey: 'month', now: now), 'dhadda-2026-12.csv');
    expect(
      historyExportName(dateKey: 'lastMonth', now: now),
      'dhadda-2026-11.csv',
    );
    expect(historyExportName(dateKey: 'all', now: now), 'dhadda-all.csv');
    expect(
      historyExportName(
        dateKey: 'custom',
        now: now,
        customFrom: DateTime(2026, 12, 1),
        customTo: DateTime(2026, 12, 9),
      ),
      'dhadda-2026-12-01-to-2026-12-09.csv',
    );
    expect(
      historyExportName(dateKey: 'fy', now: now),
      startsWith('dhadda-fy-'),
    );
    setAppCalendar('bs');
    final bs = historyExportName(dateKey: 'month', now: now);
    setAppCalendar('ad');
    expect(bs, startsWith('dhadda-20'));
    expect(bs, isNot('dhadda-2026-12.csv'));
  });

  testWidgets('pill order, single-entry day, sort accent, header label', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final today = DateTime.now();
    final noon = DateTime(today.year, today.month, today.day, 12);
    await store.addTransaction(
      type: 'expense',
      amount: 750,
      categoryId: 'food',
      date: noon,
      note: 'Solo',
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

    final labels = [
      for (final c in tester.widgetList<AppFilterChip>(
        find.byType(AppFilterChip),
      ))
        c.label,
    ];
    expect(labels.sublist(1), [
      'Type',
      'Category',
      'Payment',
      'Account',
      'Event',
    ]);

    // A day with one entry has no total: it would say the same twice.
    expect(
      find.byKey(
        ValueKey(
          'history-day-total-${DateTime(today.year, today.month, today.day)}',
        ),
      ),
      findsNothing,
    );

    // Sort accent only while the order is not newest first.
    Color sortColor() => tester
        .widget<Icon>(
          find.descendant(
            of: find.byWidgetPredicate(
              (w) => w is IconButton && (w.tooltip ?? '').startsWith('Sort:'),
            ),
            matching: find.byType(Icon),
          ),
        )
        .color!;
    final ctx = tester.element(find.byType(HistoryScreen));
    final colors = AppColors.of(ctx);
    expect(sortColor(), colors.textSecondary);
    expect(find.byIcon(AppIcons.sort), findsOneWidget);
    await tester.tap(find.byTooltip('Sort: Newest first'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Highest amount'));
    await tester.pumpAndSettle();
    expect(sortColor(), colors.accent);
    expect(find.byTooltip('Sort: Highest amount'), findsOneWidget);

    // The day's title is read on its own when it has no total.
    expect(find.bySemanticsLabel('Today'), findsWidgets);
  });
}
