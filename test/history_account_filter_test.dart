// Account = whose ledger an entry belongs to; Payment = how it was paid.
// History's Account filter must match the ledger only, even when an entry's
// payment-method id happens to equal the selected ledger id.
import 'package:expense/models.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Account filter ignores payment-method ids', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    await tester.runAsync(store.selectAllAccounts);
    final today = DateTime.now();
    await tester.runAsync(() => store.addTransaction(
          type: 'expense',
          amount: 120,
          categoryId: 'food',
          date: today,
          note: 'Personal tea',
          ledgerId: kPersonalLedgerId,
          // A payment-method id that collides with the Business ledger id.
          accountId: kBusinessLedgerId,
        ));
    await tester.runAsync(() => store.addTransaction(
          type: 'expense',
          amount: 900,
          categoryId: 'food',
          date: today,
          note: 'Business lunch',
          ledgerId: kBusinessLedgerId,
        ));

    final request = HistoryDayRequest();
    await tester.pumpWidget(ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: Scaffold(body: HistoryScreen(dayRequest: request)),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Personal tea'), findsOneWidget);
    expect(find.text('Business lunch'), findsOneWidget);

    request.openAccount(kBusinessLedgerId);
    await tester.pumpAndSettle();
    expect(find.text('Business lunch'), findsOneWidget);
    expect(find.text('Personal tea'), findsNothing);
  });
}
