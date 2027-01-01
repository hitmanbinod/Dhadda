import 'package:expense/models.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/group_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Split with: its row on the details page, the Split sheet, the "Split with" section
/// and the delete choice.
void main() {
  late ExpenseStore store;

  Future<String> addTxn(
    WidgetTester tester, {
    String type = 'expense',
    double amount = 900,
    String note = 'Dinner',
  }) async {
    final known = {for (final t in store.transactions) t.id};
    await tester.runAsync(
      () => store.addTransaction(
        type: type,
        amount: amount,
        categoryId: type == 'income' ? 'salary' : 'food',
        date: DateTime(2026, 12, 14, 12),
        note: note,
      ),
    );
    return store.transactions.firstWhere((t) => !known.contains(t.id)).id;
  }

  /// Store writes run on real time; let them finish, then settle the UI.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String id) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final txn = store.transactions.firstWhere((t) => t.id == id);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EntryDetailsScreen(store: store, txn: txn),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('entry-details-more')));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
  });

  Future<void> openSplit(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('split-with-someone')));
    await tester.pumpAndSettle();
  }

  /// Types a name into the sheet's box and presses the keyboard's check.
  Future<void> addName(WidgetTester tester, String name) async {
    await tester.enterText(find.byKey(const Key('group-member-input')), name);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  /// Opens the ways to split and picks By amount.
  Future<void> byAmount(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('split-method')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Amounts'));
    await tester.pumpAndSettle();
  }

  VoidCallback? press(WidgetTester tester, String key) =>
      tester.widget<FilledButton>(find.byKey(Key(key))).onPressed;

  /// The part on a person's row.
  Finder part(String person, String digits) => find.descendant(
    of: find.ancestor(of: find.text(person), matching: find.byType(GroupRow)),
    matching: find.textContaining(digits),
  );

  testWidgets('Split stands on the page, not in the menu', (tester) async {
    final id = await addTxn(tester);
    await open(tester, id);
    expect(find.text('Split with someone'), findsOneWidget);
    expect(find.text('Split with'), findsNothing);
    await openMenu(tester);
    expect(find.text('Split'), findsNothing);
    final share = tester.getTopLeft(find.text('Share')).dy;
    final del = tester.getTopLeft(find.text('Delete transaction')).dy;
    expect(share, lessThan(del));
  });

  testWidgets('income cannot be split', (tester) async {
    final id = await addTxn(tester, type: 'income', note: 'Pay');
    await open(tester, id);
    expect(find.text('Split with someone'), findsNothing);
    expect(find.text('Split with'), findsNothing);
  });

  testWidgets('by amount: the parts cannot be more than the bill', (
    tester,
  ) async {
    await tester.runAsync(
      () => store.addLoan(
        person: 'Asha',
        amount: 10,
        date: DateTime(2026, 12, 1),
      ),
    );
    final id = await addTxn(tester);
    await open(tester, id);
    await openSplit(tester);
    // Nobody chosen yet.
    expect(press(tester, 'split-cta'), isNull);

    await tester.tap(find.byKey(const Key('group-suggestion-Asha')));
    await tester.pumpAndSettle();
    expect(press(tester, 'split-cta'), isNotNull);
    // Equal: Asha and you take 450 each.
    expect(part('Asha', '450'), findsOneWidget);
    expect(part('You', '450'), findsOneWidget);

    await byAmount(tester);
    final box = find.byKey(const Key('split-share-new-0'));
    await tester.enterText(box, '950');
    await tester.pumpAndSettle();
    expect(find.textContaining('more than the bill'), findsOneWidget);
    expect(press(tester, 'group-split-done'), isNull);
    await tester.enterText(box, '300');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-split-done')));
    await tester.pumpAndSettle();
    expect(part('You', '600'), findsOneWidget);
    await tester.tap(find.byKey(const Key('split-cta')));
    await settle(tester);

    final loans = store.splitsOf(id);
    expect(loans, hasLength(1));
    expect(loans.single.person, 'Asha');
    expect(loans.single.lent, 300);
    // The card appears: person row and Your part (the rest, 600).
    expect(find.text('Split with'), findsOneWidget);
    expect(find.text('Split with someone'), findsNothing);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Your part'), findsOneWidget);
    expect(find.textContaining('600'), findsWidgets);
  });

  testWidgets('typed names split equally; a name left in the box is shown first', (
    tester,
  ) async {
    final id = await addTxn(tester, amount: 100);
    await open(tester, id);
    await openSplit(tester);
    await addName(tester, 'Binod');
    await addName(tester, 'binod');
    expect(find.text('Binod is already here'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('group-member-input')),
      'Chitra',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('split-cta')));
    await settle(tester);
    expect(store.loans, isEmpty);
    expect(part('Chitra', '33.33'), findsOneWidget);
    await tester.tap(find.byKey(const Key('split-cta')));
    await settle(tester);
    final loans = store.splitsOf(id);
    expect(loans.map((l) => l.person), ['Binod', 'Chitra']);
    // The odd paisa is yours.
    expect(loans.map((l) => l.lent), [33.33, 33.33]);
  });

  testWidgets('taking everyone off a saved split undoes it', (tester) async {
    final id = await addTxn(tester);
    await tester.runAsync(
      () => store.splitTransaction(id, const [SplitPart('Asha', 450)]),
    );
    await open(tester, id);
    await tester.tap(find.byKey(const Key('split-with-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Asha'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('split-cta')));
    await settle(tester);
    expect(store.loans, isEmpty);
    expect(find.text('Split with someone'), findsOneWidget);
  });

  testWidgets('Split with rows: Pending, Settled, colours, opens the loan', (
    tester,
  ) async {
    final id = await addTxn(tester);
    await tester.runAsync(() => store.splitTransaction(id, const [
      SplitPart('Asha', 300),
      SplitPart('Binod', 300),
    ]));
    final binod = store.splitsOf(id).last;
    await tester.runAsync(() => store.addRepayment(binod.id, 300, DateTime(2026, 12, 15), ''));
    final request = LoanAddRequest();
    LoanAddRequest.current = request;
    addTearDown(() => LoanAddRequest.current = null);
    await open(tester, id);

    expect(find.text('Split with'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Settled'), findsOneWidget);
    final colors = AppColors.of(tester.element(find.text('Split with')));
    Color? amountColor(String rowKey, String digits) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(Key(rowKey)),
            matching: find.textContaining(digits),
          ),
        )
        .style
        ?.color;
    final asha = store.splitsOf(id).first;
    expect(amountColor('split-with-${asha.id}', '300'), colors.textPrimary);
    expect(amountColor('split-with-${binod.id}', '300'), colors.textSecondary);
    expect(amountColor('split-with-you', '300'), colors.textPrimary);

    await tester.tap(find.byKey(Key('split-with-${asha.id}')));
    await tester.pumpAndSettle();
    expect(request.pendingLoanId, asha.id);
    // Back on the first route (the shell in the app).
    expect(find.text('Transaction details'), findsNothing);
  });

  testWidgets('Edit reopens the sheet prefilled', (tester) async {
    final id = await addTxn(tester);
    await tester.runAsync(() => store.splitTransaction(id, const [SplitPart('Asha', 250)]));
    await open(tester, id);
    await tester.tap(find.byKey(const Key('split-with-edit')));
    await tester.pumpAndSettle();
    // 250 is not the equal share, so it opens by amount; yours is the rest.
    expect(find.textContaining('By amount'), findsOneWidget);
    expect(part('Asha', '250'), findsOneWidget);
    expect(part('You', '650'), findsOneWidget);
    await tester.tap(find.byKey(const Key('split-cta')));
    await settle(tester);
    expect(store.splitsOf(id).single.lent, 250);
  });

  testWidgets('deleting a split transaction asks; Undo restores the loans', (
    tester,
  ) async {
    final id = await addTxn(tester);
    await tester.runAsync(() => store.splitTransaction(id, const [SplitPart('Asha', 300)]));
    await open(tester, id);
    await openMenu(tester);
    await tester.tap(find.text('Delete transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Keep loans'), findsOneWidget);
    await tester.tap(find.byKey(const Key('split-delete-loans')));
    await settle(tester);
    expect(store.transactions.any((t) => t.id == id), isFalse);
    expect(store.loans, isEmpty);

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(store.transactions.any((t) => t.id == id), isTrue);
    expect(store.splitsOf(id).single.person, 'Asha');
  });

  testWidgets('cancelling the delete choice changes nothing', (tester) async {
    final id = await addTxn(tester);
    await tester.runAsync(() => store.splitTransaction(id, const [SplitPart('Asha', 300)]));
    await open(tester, id);
    await openMenu(tester);
    await tester.tap(find.text('Delete transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('split-delete-cancel')));
    await tester.pumpAndSettle();
    expect(store.transactions.any((t) => t.id == id), isTrue);
    expect(store.splitsOf(id), hasLength(1));
    expect(find.text('Transaction details'), findsOneWidget);
  });
}
