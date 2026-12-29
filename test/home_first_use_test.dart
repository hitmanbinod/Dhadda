import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/titled_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home on a new ledger shows the money header and one first-use card.
void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = ExpenseStore(domainOverride: PrefsDomainStore(prefs));
    await store.load();
    return store;
  }

  Future<void> pumpHome(WidgetTester tester, ExpenseStore store) async {
    resetHomeEntranceForTest();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: HomeScreen(onAdd: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a ledger with no entries shows one first-use card', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpHome(tester, store);

    expect(find.byKey(const Key('home-first-use')), findsOneWidget);
    expect(find.byType(BlankCard), findsOneWidget);
    expect(find.text('No entries yet'), findsOneWidget);
    expect(find.text('Your month fills in as you add.'), findsOneWidget);
    expect(find.text('Add transaction'), findsOneWidget);
    expect(find.text('By category'), findsNothing);
    expect(find.text('Recent'), findsNothing);
    expect(find.text('Today'), findsNothing);
  });

  testWidgets('entries in another month keep the usual sections', (
    tester,
  ) async {
    final store = await freshStore();
    final now = DateTime.now();
    await store.addTransaction(
      type: 'expense',
      amount: 120,
      categoryId: 'food',
      date: DateTime(now.year - 1, now.month, 10),
    );
    // Tall enough that Recent, under the Safe to spend card, is built.
    tester.view.physicalSize = const Size(412, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpHome(tester, store);

    expect(find.byKey(const Key('home-first-use')), findsNothing);
    expect(find.text('No spending yet'), findsOneWidget);
    expect(find.text('Recent'), findsOneWidget);
  });
}
