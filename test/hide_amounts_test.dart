// The eye hides every amount on every screen: History rows, day totals and
// money bar, event cards, Home sections, transaction details. The header eye
// of History, Insights and Ledger flips the one shared switch.
import 'package:expense/format.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/hide_amounts_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('moneyOrHidden masks and keeps the symbol', () {
    expect(moneyOrHidden(1250, false), money(1250));
    expect(moneyOrHidden(1250, true), hiddenMoney());
    expect(moneyOrHidden(1250, true, r'$'), hiddenMoney(r'$'));
  });

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day, 9);
    await store.addTransaction(
      type: 'expense',
      amount: 777,
      categoryId: 'food',
      date: day,
      note: 'Lunch',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 333,
      categoryId: 'food',
      date: day,
      note: 'Tea',
    );
    final id = await store.addProject('Trek', 'Annapurna');
    await store.addTransaction(
      type: 'expense',
      amount: 6800,
      categoryId: 'travel',
      date: day,
      note: 'Stay',
      projectId: id,
    );
    return store;
  }

  Widget app(ExpenseStore store, Widget home) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: home),
        ),
      );

  testWidgets('History: the header eye masks rows, day totals, bar, events', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await seeded();
    await tester.pumpWidget(app(store, const HistoryScreen()));
    await tester.pumpAndSettle();
    expect(find.text('−${money(777)}'), findsOneWidget);
    expect(find.textContaining(money(6800)), findsWidgets);

    await tester.tap(find.byTooltip('Hide amounts'));
    await tester.pumpAndSettle();
    expect(store.hideBalance, isTrue);
    expect(find.textContaining('777'), findsNothing);
    expect(find.textContaining('333'), findsNothing);
    expect(find.textContaining('1,110'), findsNothing);
    expect(find.textContaining('6,800'), findsNothing);
    expect(find.textContaining('7,910'), findsNothing);
    expect(find.textContaining('••••'), findsWidgets);

    await tester.tap(find.byTooltip('Show amounts'));
    await tester.pumpAndSettle();
    expect(store.hideBalance, isFalse);
    expect(find.textContaining('6,800'), findsWidgets);
  });

  testWidgets('Insights and Ledger headers carry the same eye', (tester) async {
    tester.view.physicalSize = const Size(412, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await seeded();
    await tester.pumpWidget(app(store, const InsightsScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(HideAmountsAction), findsOneWidget);
    await tester.pumpWidget(app(store, const LentScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(HideAmountsAction), findsOneWidget);
  });

  testWidgets('Home sections and transaction details mask amounts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await seeded();
    await store.setHideBalance(true);
    await tester.pumpWidget(app(store, HomeScreen(onAdd: () {})));
    await tester.pumpAndSettle();
    expect(find.textContaining('777'), findsNothing);
    expect(find.textContaining('6,800'), findsNothing);
    expect(find.textContaining('7,910'), findsNothing);
    expect(find.textContaining('1,110'), findsNothing);

    final txn = store.transactions.firstWhere((t) => t.note == 'Lunch');
    await tester.pumpWidget(
      app(store, EntryDetailsScreen(store: store, txn: txn)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('777', findRichText: true), findsNothing);
    expect(
      find.textContaining('\u2022\u2022\u2022\u2022', findRichText: true),
      findsWidgets,
    );
  });
}
