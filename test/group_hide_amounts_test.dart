// Hide amounts reaches every group screen: with the eye on, no figure of the
// sample data may appear as text on Group detail, Group expense, Settle up,
// Split bill or Entry details' Split with. Typed fields stay visible.
import 'package:expense/models.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/group_expense_screen.dart';
import 'package:expense/screens/group_balances_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/form/form.dart' show AmountField;
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/split_with_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The digits of every sample amount, grouped as the app prints them.
const _leaks = [
  '7,777', '2,592', '5,184', '1,357', '4,321', '1,440', '2,880', '9,999',
  '3,333', '6,666',
];

void main() {
  late ExpenseStore store;
  late String groupId;
  late String expenseId;
  late String paymentId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    groupId = await store.addGroup('Trip', memberNames: ['Ana', 'Bikash']);
    final group = store.groups.firstWhere((g) => g.id == groupId);
    final ids = group.members.map((m) => m.id).toList();
    expenseId = await store.addGroupExpense(
      groupId: groupId,
      title: 'Dinner',
      total: 7777,
      paidByMemberId: ids.first,
      splitMethod: kSplitEqual,
      shares: [
        for (final e in splitEqually(7777, ids, ids.first).entries)
          GroupShare(id: '', memberId: e.key, amount: e.value),
      ],
      date: DateTime(2026, 12, 3),
    );
    await store.addGroupSettlement(
      groupId: groupId,
      fromMemberId: ids[1],
      toMemberId: ids.first,
      amount: 1357,
      date: DateTime(2026, 12, 4),
    );
    paymentId = store.groups
        .firstWhere((g) => g.id == groupId)
        .settlements
        .single
        .id;
    await store.setHideBalance(true);
  });

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Every drawn string that is not the content of a text field.
  List<String> drawn(WidgetTester tester) {
    bool typed(Finder f) =>
        find.ancestor(of: f, matching: find.byType(EditableText)).evaluate()
            .isNotEmpty ||
        find.ancestor(of: f, matching: find.byType(AmountField)).evaluate()
            .isNotEmpty;
    final out = <String>[];
    for (final w in tester.widgetList<RichText>(find.byType(RichText))) {
      if (typed(find.byWidget(w))) continue;
      out.add(w.text.toPlainText());
    }
    return out;
  }

  void expectMasked(WidgetTester tester) {
    final text = drawn(tester);
    for (final leak in _leaks) {
      expect(
        text.where((t) => t.contains(leak)),
        isEmpty,
        reason: 'amount $leak is visible',
      );
    }
    expect(text.any((t) => t.contains('•')), isTrue, reason: 'no dots shown');
  }

  testWidgets('Group detail, Balances, Settle and the delete-payment dialog', (
    tester,
  ) async {
    await pump(tester, GroupDetailScreen(store: store, groupId: groupId));
    expectMasked(tester);

    await tester.tap(find.byKey(const Key('settle-pay-0')));
    await tester.pumpAndSettle();
    expectMasked(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('group-payment-$paymentId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-payment-delete')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expectMasked(tester);
  });

  testWidgets('Group expense shows masked shares', (tester) async {
    await pump(
      tester,
      GroupExpenseScreen(
        store: store,
        groupId: groupId,
        expenseId: expenseId,
      ),
    );
    expectMasked(tester);
  });

  testWidgets('Balances are masked', (tester) async {
    await pump(tester, GroupBalancesScreen(store: store, groupId: groupId));
    expectMasked(tester);
  });

  testWidgets('Split bill rows, captions and summary are masked', (
    tester,
  ) async {
    await pump(tester, SplitBillScreen(store: store, groupId: groupId));
    await tester.enterText(find.byKey(const Key('amount-input')), '4321');
    await tester.pumpAndSettle();
    expectMasked(tester);
    await tester.tap(find.byKey(const Key('split-method')));
    await tester.pumpAndSettle();
    for (var method = 0; method < 4; method++) {
      tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(method);
      await tester.pumpAndSettle();
      final text = drawn(tester);
      for (final leak in _leaks) {
        expect(text.where((t) => t.contains(leak)), isEmpty, reason: leak);
      }
    }
  });

  testWidgets('Split with rows are masked', (tester) async {
    await tester.runAsync(
      () => store.addTransaction(
        type: 'expense',
        amount: 9999,
        categoryId: 'food',
        date: DateTime(2026, 12, 14, 12),
        note: 'Dinner',
      ),
    );
    final txn = store.transactions.first;
    await tester.runAsync(
      () => store.splitTransaction(txn.id, const [
        SplitPart('Asha', 3333),
        SplitPart('Binod', 3333),
      ]),
    );
    await pump(
      tester,
      Scaffold(body: SplitWithSection(store: store, txn: txn)),
    );
    expect(find.text('Asha'), findsOneWidget);
    expectMasked(tester);
  });
}
