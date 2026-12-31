// Correcting a loan from the Ledger: what was entered changes, what happened
// since (repayments, top-ups, the reminder) stays.
import 'package:drift/native.dart';
import 'package:expense/data/app_db.dart';
import 'package:expense/data/drift_domain_store.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an edit is kept, with everything that happened since', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = DriftDomainStore(AppDb(NativeDatabase.memory()));
    addTearDown(backend.close);
    final store = ExpenseStore(domainOverride: backend);
    await store.load();
    await store.addLoan(
      person: 'Ana',
      amount: 500,
      date: DateTime(2026, 12, 1),
    );
    final id = store.loans.single.id;
    await store.addRepayment(id, 100, DateTime(2026, 12, 5), 'cash');
    await store.lendMore(id, 50, DateTime(2026, 12, 6), '');
    final remind = DateTime.now().add(const Duration(days: 3));
    await store.setReminderAt(id, remind);

    await store.updateLoan(
      id,
      person: 'Anna',
      amount: 700,
      date: DateTime(2026, 11, 30),
      note: 'Rent',
      borrowed: true,
      ledgerId: kPersonalLedgerId,
    );

    final reopened = ExpenseStore(domainOverride: backend);
    await reopened.load();
    for (final loan in [store.loans.single, reopened.loans.single]) {
      expect(loan.id, id);
      expect(loan.person, 'Anna');
      expect(loan.lent, 700);
      expect(loan.dateLent, DateTime(2026, 11, 30).millisecondsSinceEpoch);
      expect(loan.note, 'Rent');
      expect(loan.isBorrowed, isTrue);
      expect(loan.repayments.single.amount, 100);
      expect(loan.topups.single.amount, 50);
      expect(loan.pending, 650);
      expect(loan.remindAt, remind.millisecondsSinceEpoch);
    }
  });

  Future<ExpenseStore> ledger(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 900);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    await store.addLoan(person: 'Ana', amount: 500, date: DateTime.now());
    await store.addRepayment(
      store.loans.single.id,
      200,
      DateTime.now(),
      '',
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const Scaffold(body: LentScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('Edit opens the form filled in and saves the change', (
    tester,
  ) async {
    final store = await ledger(tester);
    final id = store.loans.single.id;
    await tester.tap(find.byKey(Key('loan-header-$id')));
    await tester.pumpAndSettle();
    // Both words end on one line, though "Edit" is the shorter.
    expect(
      tester.getRect(find.text('Edit')).right,
      closeTo(tester.getRect(find.text('Change')).right, 0.5),
    );
    await tester.tap(find.byKey(Key('loan-edit-$id')));
    await tester.pumpAndSettle();

    expect(find.byType(AddLoanScreen), findsOneWidget);
    expect(find.text('Edit loan'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Ana'), findsOneWidget);
    expect(find.widgetWithText(TextField, '500'), findsOneWidget);
    // The reminder has its own row in the Ledger.
    expect(find.byKey(const Key('add-loan-remind')), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Ana'), 'Anna');
    await tester.enterText(find.widgetWithText(TextField, '500'), '650');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.byType(AddLoanScreen), findsNothing);
    final loan = store.loans.single;
    expect((loan.id, loan.person, loan.lent), (id, 'Anna', 650));
    expect(loan.repayments, hasLength(1));
    expect(find.text('Anna'), findsOneWidget);
  });

  testWidgets('the amount cannot go below what is already repaid', (
    tester,
  ) async {
    final store = await ledger(tester);
    final id = store.loans.single.id;
    await tester.tap(find.byKey(Key('loan-header-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('loan-edit-$id')));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '500'), '150');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    expect(find.textContaining('already repaid'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.loans.single.lent, 500);
  });
}
