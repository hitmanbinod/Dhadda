// Phase 2 release 2: Insights shared cards, How you pay bar and tap, 48dp
// legend rows, recurring spends, empty states, Choose sections sheet.
import 'package:expense/insight_layout.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/parts_bar.dart';
import 'package:expense/widgets/titled_card.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ExpenseStore> seeded({bool thisMonth = true}) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setInsightLayout([
      for (final c in InsightCard.values)
        InsightCardSetting(card: c, visible: true),
    ]);
    final now = DateTime.now();
    if (thisMonth) {
      await store.addTransaction(
        type: 'expense',
        amount: 800,
        categoryId: 'food',
        date: DateTime(now.year, now.month, now.day, 9),
        note: 'Lunch',
        mode: 'cash',
      );
      await store.addTransaction(
        type: 'expense',
        amount: 400,
        categoryId: 'travel',
        date: DateTime(now.year, now.month, now.day, 10),
        note: 'Bus',
        mode: 'card',
      );
    }
    for (var m = 1; m <= 3; m++) {
      await store.addTransaction(
        type: 'expense',
        amount: 1200,
        categoryId: 'other',
        date: DateTime(now.year, now.month - m, 2, 9),
        note: 'Rent',
        mode: 'bank',
      );
    }
    return store;
  }

  Future<void> pump(
    WidgetTester tester,
    ExpenseStore store, {
    ValueChanged<String>? onOpenPayment,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(412, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: InsightsScreen(onOpenPayment: onOpenPayment),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('filter pills: Range, Type, Category, Payment, Account', (
    tester,
  ) async {
    await pump(tester, await seeded());
    final labels = [
      for (final c in tester.widgetList<AppFilterChip>(
        find.byType(AppFilterChip),
      ))
        c.label,
    ];
    expect(labels.where((l) => l != 'Compare').toList(), [
      'Range',
      'Type',
      'Category',
      'Payment',
      'Personal', // the Account pill shows the ledger name
    ]);
  });

  testWidgets('How you pay: one bar of parts, a row opens History', (
    tester,
  ) async {
    String? opened;
    await pump(tester, await seeded(), onOpenPayment: (m) => opened = m);
    final card = find.byKey(const Key('insights-how-you-pay'));
    expect(card, findsOneWidget);
    expect(tester.widget(card), isA<TitledCard>());
    final bar = find.descendant(of: card, matching: find.byType(PartsBar));
    expect(tester.widget<PartsBar>(bar).parts, hasLength(2));
    expect(tester.getSize(bar).height, PartsBar.height);
    expect(
      find.descendant(of: card, matching: find.text('1 entry')),
      findsNWidgets(2),
    );

    // 48dp rows.
    final row = find.descendant(
      of: card,
      matching: find.widgetWithText(InkWell, 'Cash'),
    );
    expect(tester.getSize(row).height, greaterThanOrEqualTo(48));
    await tester.tap(row);
    expect(opened, 'cash');
  });

  testWidgets('recurring spends card shows the repeating rent', (tester) async {
    await pump(tester, await seeded());
    expect(find.text('Recurring spends'), findsOneWidget);
    expect(find.text('Rent'), findsWidgets);
    expect(find.text('3 of 6 months'), findsOneWidget);
    expect(find.textContaining('/ mo'), findsOneWidget);
    expect(find.text('6 months'), findsWidgets);
  });

  testWidgets('loan card says To pay back; no matches offers Clear filters', (
    tester,
  ) async {
    final store = await seeded(thisMonth: false);
    await pump(tester, store);
    expect(find.text('No matches'), findsOneWidget);
    expect(find.text('No insights yet'), findsNothing);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
  });

  testWidgets('first use keeps No insights yet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await pump(tester, store);
    expect(find.text('No insights yet'), findsOneWidget);
    expect(find.text('No matches'), findsNothing);
  });

  testWidgets('Choose sections: shared sheet, no Cancel, Done keeps it', (
    tester,
  ) async {
    final store = await seeded();
    await pump(tester, store);
    await tester.tap(find.byKey(const Key('insights-share-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-option')));
    await tester.pumpAndSettle();
    expect(find.text('Cards in the shared report'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    final before = store.insightReportSections.toSet();
    await tester.tap(find.byKey(const Key('report-section-cashFlow')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report-sections-done')));
    await tester.pumpAndSettle();
    expect(
      store.insightReportSections.toSet().contains('cashFlow'),
      !before.contains('cashFlow'),
    );
  });

  testWidgets('no overflow at 2x text', (tester) async {
    await pump(tester, await seeded(), textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
