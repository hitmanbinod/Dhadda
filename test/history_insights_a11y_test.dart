import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/spending_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The 48dp target rule, less the calendar card's day cells: seven columns of
/// 44dp rows (checked at 44dp in spending_calendar_test).
class _TapTargets extends MinimumTapTargetGuideline {
  const _TapTargets()
    : super(
        size: const Size(48, 48),
        link: 'https://support.google.com/accessibility/android/answer/7101858',
      );

  @override
  bool shouldSkipNode(SemanticsNode node) =>
      node.getSemanticsData().identifier == kCalendarDaySemantics ||
      super.shouldSkipNode(node);
}

/// Accessibility on History and Insights: 48dp targets, a name on every
/// tappable control, readable text in both themes, and no overflow at 2.0x
/// text.
void main() {
  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = ExpenseStore(domainOverride: PrefsDomainStore(prefs));
    await store.load();
    await store.setInsightLayout([
      for (final c in InsightCard.values)
        InsightCardSetting(card: c, visible: true),
    ]);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day, 9);
    await store.addTransaction(
      type: 'expense',
      amount: 1250,
      categoryId: 'food',
      date: day,
      note: 'Lunch',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 400,
      categoryId: 'travel',
      date: day,
      note: 'Bus',
      mode: 'card',
    );
    await store.addTransaction(
      type: 'income',
      amount: 90000,
      categoryId: 'other',
      date: day,
      note: 'Pay',
      mode: 'bank',
    );
    for (var m = 1; m <= 3; m++) {
      await store.addTransaction(
        type: 'expense',
        amount: 1200,
        categoryId: 'other',
        date: DateTime(now.year, now.month - m, 2, 9),
        note: 'Rent',
      );
    }
    await store.addLoan(person: 'Ram', amount: 1000, date: day);
    return store;
  }

  final surfaces = <String, Widget Function()>{
    'History': () => const HistoryScreen(),
    'Insights': () => const InsightsScreen(),
  };

  Future<void> pump(
    WidgetTester tester,
    ExpenseStore store,
    Widget child,
    Brightness brightness, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          builder: (context, app) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: app!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final entry in surfaces.entries) {
      testWidgets('${entry.key} meets the guidelines (${brightness.name})', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final store = await seeded();
        await pump(tester, store, entry.value(), brightness);
        await expectLater(tester, meetsGuideline(const _TapTargets()));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      });
    }
  }

  for (final entry in surfaces.entries) {
    testWidgets('${entry.key} has no overflow at 2.0x text', (tester) async {
      final store = await seeded();
      await pump(tester, store, entry.value(), Brightness.light, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
