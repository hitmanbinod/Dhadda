// What the owner sees when a change cannot be saved: a message, the form as it
// was, and no "deleted" with an Undo.
import 'package:expense/data/prefs_domain_store.dart';
import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/delete.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FullPhone extends PrefsDomainStore {
  _FullPhone(super.prefs);
  bool full = false;

  void _check() {
    if (full) throw StateError('full');
  }

  @override
  Future<void> upsertLoan(Loan loan, {int? rev, String? by}) async {
    _check();
    await super.upsertLoan(loan, rev: rev, by: by);
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _check();
    await super.deleteTransaction(id);
  }
}

void main() {
  late _FullPhone phone;
  late ExpenseStore store;

  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: screen),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Inside each test: a store made in setUp saves outside the test's clock.
  Future<void> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    phone = _FullPhone(await SharedPreferences.getInstance());
    store = ExpenseStore(domainOverride: phone);
    await store.load();
  }

  testWidgets('a loan that is not saved keeps its form, to try again', (
    tester,
  ) async {
    await freshStore();
    await open(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: AddLoanScreen(store: store)),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '500');
    await tester.enterText(find.byType(TextField).at(1), 'Asha');
    await tester.pumpAndSettle();

    phone.full = true;
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.byType(AddLoanScreen), findsOneWidget);
    expect(store.loans, isEmpty);

    phone.full = false;
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.byType(AddLoanScreen), findsNothing);
    expect(store.loans.single.person, 'Asha');
  });

  testWidgets('a delete that is not saved offers no Undo', (tester) async {
    await freshStore();
    await store.addTransaction(
      type: 'expense',
      amount: 120,
      categoryId: 'food',
      date: DateTime(2026, 12, 20),
    );
    bool? done;
    await open(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => done = await deleteWithUndo(
            context,
            store,
            store.transactions.single,
          ),
          child: const Text('delete'),
        ),
      ),
    );
    phone.full = true;
    await tester.tap(find.text('delete'));
    await tester.pumpAndSettle();
    expect(done, isFalse);
    expect(find.text('Undo'), findsNothing);
    expect(store.transactions, hasLength(1));
  });

  testWidgets('the app says that a change was not saved', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ExpenseApp());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    context.read<ExpenseStore>().saveFailures.value++;
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Nothing was changed.'), findsOneWidget);
  });
}
