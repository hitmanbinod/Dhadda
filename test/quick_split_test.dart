// Split a bill without a group: from Ledger's + to the loans it leaves.
import 'package:expense/models.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/quick_split_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/group_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ExpenseStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
  });

  /// Opens the form the way a user does, from Ledger > Groups > +.
  Future<void> open(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1400);
    addTearDown(tester.view.reset);
    final request = LoanAddRequest();
    addTearDown(request.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: LentScreen(addRequest: request)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    request.requestAdd();
    await tester.pumpAndSettle();
    // No group yet: a group expense is not offered, a split is.
    expect(find.text('Group expense'), findsNothing);
    expect(find.text('New group'), findsOneWidget);
    await tester.tap(find.byKey(const Key('groups-add-split')));
    await tester.pumpAndSettle();
    expect(find.byType(QuickSplitScreen), findsOneWidget);
  }

  Future<void> amount(WidgetTester tester, String value) async {
    await tester.enterText(find.byType(TextField).first, value);
    await tester.pumpAndSettle();
  }

  Future<void> addName(WidgetTester tester, String name) async {
    await tester.enterText(find.byKey(const Key('group-member-input')), name);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String row, String choice) async {
    await tester.tap(find.byKey(Key(row)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(choice).last);
    await tester.pumpAndSettle();
  }

  Finder save() => find.widgetWithText(FilledButton, 'Save');
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save()).onPressed != null;

  Future<void> tapSave(WidgetTester tester) async {
    await tester.tap(save());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('you paid: one expense, one loan each, shown in Loans', (
    tester,
  ) async {
    await open(tester);
    expect(canSave(tester), isFalse);
    await amount(tester, '1200');
    expect(find.text('Add who you split with'), findsOneWidget);
    await addName(tester, 'Anish');
    expect(find.text('Choose a category'), findsOneWidget);
    expect(canSave(tester), isFalse);
    await pick(
      tester,
      'split-category',
      store.categoryOf('food').name,
    );
    expect(find.textContaining('Anish owes you'), findsOneWidget);
    await addName(tester, 'Bina');
    expect(find.textContaining('Anish and Bina each owe you'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('split-title')),
      'Momo',
    );
    await tester.pumpAndSettle();
    await tapSave(tester);

    final txn = store.transactions.single;
    expect((txn.type, txn.amount, txn.categoryId), ('expense', 1200, 'food'));
    expect(txn.note, 'Momo');
    final loans = store.splitsOf(txn.id);
    expect(loans.map((l) => (l.person, l.lent)), [
      ('Anish', 400),
      ('Bina', 400),
    ]);
    expect(store.groups, isEmpty);
    // Back in Ledger, on Loans, where the parts went.
    expect(find.byType(QuickSplitScreen), findsNothing);
    expect(find.text('Anish'), findsOneWidget);
    expect(find.text('Bina'), findsOneWidget);
  });

  testWidgets('someone else paid: only what you owe them, no spending', (
    tester,
  ) async {
    await open(tester);
    await amount(tester, '900');
    await addName(tester, 'Anish');
    await addName(tester, 'Bina');
    await pick(tester, 'split-payer', 'Anish');
    // Choosing does not bring the keyboard back.
    expect(tester.testTextInput.isVisible, isFalse);
    // No category is needed: nothing is spent.
    expect(find.textContaining('You owe Anish'), findsOneWidget);
    await tapSave(tester);
    expect(store.transactions, isEmpty);
    final loan = store.loans.single;
    expect((loan.person, loan.lent, loan.isBorrowed), ('Anish', 300, true));
  });

  testWidgets('a person taken off no longer pays, or is the payer', (
    tester,
  ) async {
    await open(tester);
    await amount(tester, '900');
    await addName(tester, 'Anish');
    await addName(tester, 'Bina');
    await pick(tester, 'split-payer', 'Anish');
    await tester.tap(find.byTooltip('Remove Anish'));
    await tester.pumpAndSettle();
    final payer = find.byKey(const Key('split-payer'));
    expect(
      find.descendant(of: payer, matching: find.text('You')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('Bina'),
          matching: find.byType(GroupRow),
        ),
        matching: find.textContaining('450'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a known name keeps its spelling; You is refused', (
    tester,
  ) async {
    await tester.runAsync(
      () => store.addLoan(
        person: 'Anish',
        amount: 10,
        date: DateTime(2026, 12, 1),
      ),
    );
    await open(tester);
    expect(find.byKey(const Key('group-suggestion-Anish')), findsOneWidget);
    await addName(tester, 'anish');
    expect(find.byTooltip('Remove Anish'), findsOneWidget);
    expect(find.byKey(const Key('group-suggestion-Anish')), findsNothing);
    await addName(tester, 'you');
    expect(find.text('You are already here'), findsOneWidget);
  });

  test('trying again does not add the expense twice', () async {
    Future<bool> add() => store.addSplitBill(
      id: 'one',
      amount: 100,
      categoryId: 'food',
      date: DateTime(2027),
      note: '',
      mode: 'cash',
      accountId: 'cash',
      parts: const [SplitPart('Asha', 50)],
    );
    expect(await add(), isTrue);
    expect(await add(), isTrue);
    expect(store.transactions, hasLength(1));
    expect(store.loans, hasLength(1));
  });
}
