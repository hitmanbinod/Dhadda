// Part 2 UI gates: New group, split bill, Groups segment and settle up.
import 'package:expense/widgets/money_label.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/group_balances_screen.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/new_group_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/group_widgets.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tall enough that the whole form is on screen.
void tall(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 1400);
  addTearDown(tester.view.reset);
}

void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Widget shell(ExpenseStore store, Widget child) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: child),
        ),
      );

  /// Opens the split sheet and picks a way to split (0 Equally, 1 Amounts,
  /// 2 Percent, 3 Shares).
  Future<void> openSplit(WidgetTester tester, int method) async {
    await tester.tap(find.byKey(const Key('split-method')));
    await tester.pumpAndSettle();
    tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(method);
    await tester.pumpAndSettle();
  }

  VoidCallback? press(WidgetTester tester, Key key) =>
      tester.widget<FilledButton>(find.byKey(key)).onPressed;
  const done = Key('group-split-done');

  /// "Trip" with Ana, who owes you 10 of a 20 dinner you paid.
  Future<(String, String)> dinner(ExpenseStore store) async {
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final anaId = store.groups.single.members.last.id;
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 20,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: [
        const GroupShare(id: 'a', memberId: kYouMemberId, amount: 10),
        GroupShare(id: 'b', memberId: anaId, amount: 10),
      ],
    );
    return (id, anaId);
  }

  testWidgets('New group pre-adds You and saves typed member names', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    await tester.pumpWidget(shell(store, NewGroupScreen(store: store)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new-group-name')), 'Trip');
    await tester.enterText(find.byKey(const Key('group-member-input')), 'Ana');
    await tester.tap(find.byKey(const Key('group-member-add')));
    await tester.pumpAndSettle();
    expect(find.text('Ana'), findsWidgets);

    await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
    await tester.pumpAndSettle();

    expect(store.groups.length, 1);
    expect(store.groups.single.name, 'Trip');
    expect(store.groups.single.members.length, 2);
    expect(store.groups.single.members.first.name, kYouMemberName);
    expect(store.groups.single.members.last.name, 'Ana');
    expect(store.groups.single.kind, kGroupTrip);
    // The new group opens instead of dropping back to the list.
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    expect(find.byType(NewGroupScreen), findsNothing);
  });

  testWidgets('New group: type, remove, past names and a typed name', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    await store.addGroup('Flat', memberNames: ['Dipa', 'Chet']);
    await tester.pumpWidget(shell(store, NewGroupScreen(store: store)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('new-group-name')), 'Pokhara');
    await tester.tap(find.byKey(const ValueKey('group-kind-home')));
    await tester.enterText(find.byKey(const Key('group-member-input')), 'Typo');
    await tester.tap(find.byKey(const Key('group-member-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Typo'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-person-remove')));
    await tester.pumpAndSettle();
    expect(find.text('Typo'), findsNothing);

    await tester.tap(find.byKey(const Key('group-suggestion-Dipa')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group-suggestion-Dipa')), findsNothing);
    expect(find.text('People · 2'), findsOneWidget);

    // Typed but never added with +: it still joins.
    await tester.enterText(find.byKey(const Key('group-member-input')), 'Bina');
    await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
    await tester.pumpAndSettle();

    final group = store.groups.last;
    expect(group.kind, kGroupHome);
    expect(group.members.map((m) => m.name), [kYouMemberName, 'Dipa', 'Bina']);
  });

  testWidgets('equal split saves shares that add back to the total', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana', 'Bikash']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('amount-input')), '10');
    await tester.enterText(find.byKey(const Key('split-title')), 'Dinner');
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final expense = store.groups.single.expenses.single;
    expect(expense.title, 'Dinner');
    expect(expense.total, 10);
    expect(expense.shares.length, 3);
    expect(
      expense.shares.fold<double>(0.0, (a, s) => a + s.amount),
      10,
    );
    expect(
      expense.shares
          .firstWhere((s) => s.memberId == kYouMemberId)
          .amount,
      3.34,
    );
  });

  testWidgets('amounts: a blank shares the rest, too much blocks Done', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final anaId = store.groups.single.members.last.id;
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '10');
    await tester.pumpAndSettle();
    await openSplit(tester, 1);
    expect(press(tester, done), isNotNull);

    final yours = find.byKey(const Key('split-share-$kYouMemberId'));
    await tester.enterText(yours, '12');
    await tester.pumpAndSettle();
    expect(press(tester, done), isNull);
    expect(
      tester.widget<MoneyLabel>(find.byKey(const Key('split-summary'))).data,
      contains('more than the bill'),
    );

    await tester.enterText(yours, '4');
    await tester.pumpAndSettle();
    expect(
      tester.widget<MoneyLabel>(find.byKey(const Key('split-summary'))).data,
      contains('left'),
    );
    await tester.tap(find.byKey(done));
    await tester.pumpAndSettle();
    expect(find.text('By amount · 2 people'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final shares = store.groups.single.expenses.single.shares;
    expect({for (final x in shares) x.memberId: x.amount}, {
      kYouMemberId: 4,
      anaId: 6,
    });
  });

  testWidgets('percent split blocks over 100 and saves the shares', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final anaId = store.groups.single.members.last.id;
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '200');
    await tester.pumpAndSettle();
    await openSplit(tester, 2);
    await tester.enterText(
      find.byKey(const Key('split-share-$kYouMemberId')),
      '75',
    );
    await tester.enterText(find.byKey(Key('split-share-$anaId')), '50');
    await tester.pumpAndSettle();
    expect(press(tester, done), isNull);
    await tester.enterText(find.byKey(Key('split-share-$anaId')), '25');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(done));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final shares = store.groups.single.expenses.single.shares;
    expect({for (final x in shares) x.memberId: x.amount}, {
      kYouMemberId: 150,
      anaId: 50,
    });
  });

  testWidgets('a fresh form is quiet, then says what saving means for you', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana', 'Bikash']);
    final anaId = store.groups.single.members[1].id;
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('split-problem')), findsNothing);
    expect(find.byKey(const Key('split-for-you')), findsNothing);
    expect(find.text('Equally · 3 people'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const Key('amount-input')), '900');
    await tester.pumpAndSettle();
    expect(find.text('Your share'), findsOneWidget);
    expect(find.text('Others owe you'), findsOneWidget);

    await tester.tap(find.byKey(const Key('split-payer')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('group-pick-$anaId')));
    await tester.pumpAndSettle();
    expect(find.text('You owe Ana'), findsOneWidget);
    expect(find.text('Others owe you'), findsNothing);
  });

  testWidgets('a split that no longer fits the amount blocks Save and says so', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final anaId = store.groups.single.members.last.id;
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 10,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitExact,
      shares: [
        const GroupShare(id: 'a', memberId: kYouMemberId, amount: 4),
        GroupShare(id: 'b', memberId: anaId, amount: 6),
      ],
    );
    await tester.pumpWidget(
      shell(
        store,
        SplitBillScreen(
          store: store,
          groupId: id,
          editing: store.groups.single.expenses.single,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('split-problem')), findsNothing);
    await tester.enterText(find.byKey(const Key('amount-input')), '15');
    await tester.pumpAndSettle();
    expect(
      tester.widget<MoneyLabel>(find.byKey(const Key('split-problem'))).data,
      contains('still to assign'),
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('Groups segment shows summary and group rows; + offers both', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 300,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: const [
        GroupShare(id: 'a', memberId: kYouMemberId, amount: 150),
        GroupShare(id: 'b', memberId: 'unused', amount: 150),
      ],
    );
    final request = LoanAddRequest();
    addTearDown(request.dispose);
    await tester.pumpWidget(shell(store, LentScreen(addRequest: request)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();

    // Totals and rows use Ledger's loan words.
    expect(find.text('To receive'), findsWidgets);
    expect(find.text('To pay back'), findsOneWidget);
    expect(find.text('Owed to you'), findsNothing);
    expect(find.byKey(const Key('groups-split-bill')), findsNothing);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);

    request.requestAdd();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('groups-add-expense')));
    await tester.pumpAndSettle();
    expect(find.byType(SplitBillScreen), findsOneWidget);
    expect(find.byKey(const Key('split-group')), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    request.requestAdd();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('groups-add-group')));
    await tester.pumpAndSettle();
    expect(find.byType(NewGroupScreen), findsOneWidget);
  });

  test('expenseEffectOnYou: lent, borrowed or not involved', () {
    const paidByYou = GroupExpense(
      id: 'e1',
      title: '',
      total: 300,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      createdAt: 0,
      shares: [
        GroupShare(id: 'a', memberId: kYouMemberId, amount: 100),
        GroupShare(id: 'b', memberId: 'ana', amount: 200),
      ],
    );
    expect(expenseEffectOnYou(paidByYou), 200); // you lent 200
    final paidByAna = paidByYou.copyWith(paidByMemberId: 'ana');
    expect(expenseEffectOnYou(paidByAna), -100); // you borrowed 100
    final notYou = paidByAna.copyWith(
      shares: const [GroupShare(id: 'b', memberId: 'ana', amount: 300)],
    );
    expect(expenseEffectOnYou(notYou), isNull);
  });

  testWidgets('group page says who owes whom and lists payments', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    final (id, anaId) = await dinner(store);
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    expect(find.text('To receive'), findsOneWidget);
    expect(find.byType(SegmentedTabs), findsNothing);
    expect(find.byKey(Key('group-owes-$anaId')), findsOneWidget);
    expect(find.textContaining('Owes you'), findsOneWidget);
    expect(find.textContaining('Your share'), findsOneWidget);

    await tester.tap(find.byKey(const Key('group-all-balances')));
    await tester.pumpAndSettle();
    expect(find.text('Ana pays you'), findsOneWidget);
    expect(find.byKey(Key('group-member-balance-$anaId')), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    await store.addGroupSettlement(
      groupId: id,
      fromMemberId: anaId,
      toMemberId: kYouMemberId,
      amount: 10,
    );
    await tester.pumpAndSettle();
    // The page follows the store: the new balance and the payment show.
    expect(find.text('All settled up'), findsOneWidget);
    expect(find.byKey(Key('group-owes-$anaId')), findsNothing);
    expect(find.text('Ana paid you'), findsOneWidget);

    final paymentId = store.groups.single.settlements.single.id;
    await store.deleteGroupSettlement(id, paymentId);
    await tester.pumpAndSettle();
    expect(find.text('Ana paid you'), findsNothing);
    expect(find.byKey(Key('group-owes-$anaId')), findsOneWidget);
  });

  testWidgets('a big group lists three people, then points to the rest', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    final id = await store.addGroup(
      'Trek',
      memberNames: [for (var i = 1; i < 10; i++) 'Person $i'],
    );
    final ids = [for (final m in store.groups.single.members) m.id];
    await store.addGroupExpense(
      groupId: id,
      title: 'Permits',
      total: 1000,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: [
        for (final e in splitEqually(1000, ids, ids.first).entries)
          GroupShare(id: '', memberId: e.key, amount: e.value),
      ],
    );
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Owes you'), findsNWidgets(3));
    expect(find.text('6 more'), findsOneWidget);
    await tester.tap(find.byKey(const Key('group-all-balances')));
    await tester.pumpAndSettle();
    expect(find.textContaining('pays you'), findsNWidgets(9));
  });

  testWidgets('owing several people reads as yours to pay', (tester) async {
    tall(tester);
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana', 'Bikash']);
    final m = store.groups.single.members;
    for (final payer in [m[1], m[2]]) {
      await store.addGroupExpense(
        groupId: id,
        title: 'By ${payer.name}',
        total: 100,
        paidByMemberId: payer.id,
        splitMethod: kSplitExact,
        shares: const [
          GroupShare(id: '', memberId: kYouMemberId, amount: 100),
        ],
      );
    }
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    expect(find.text('To pay back'), findsOneWidget);
    expect(find.textContaining('You owe'), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('settle-pay-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('You pay '), findsOneWidget);
    await tester.tap(find.byKey(const Key('settle-save')));
    await tester.pumpAndSettle();
    expect(store.groups.single.settlements.single.fromMemberId, kYouMemberId);
    expect(groupNetForYou(store.groups.single), -100);
  });

  testWidgets('Settle opens filled in and a part payment leaves the rest', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    final (id, anaId) = await dinner(store);
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settle-pay-0')));
    await tester.pumpAndSettle();
    expect(find.text('Ana pays you'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('amount-input')), '4');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settle-save')));
    await tester.pumpAndSettle();
    expect(groupNetForYou(store.groups.single), 6);

    await tester.tap(find.byKey(const Key('settle-pay-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settle-save')));
    await tester.pumpAndSettle();
    final paid = store.groups.single.settlements;
    expect([for (final x in paid) x.amount], [4, 6]);
    expect(paid.every((x) => x.fromMemberId == anaId), isTrue);
    expect(groupNetForYou(store.groups.single), 0);
  });

  testWidgets('another payment asks who paid whom, and never the same person', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    final (id, anaId) = await dinner(store);
    await tester.pumpWidget(
      shell(store, GroupBalancesScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-other-payment')));
    await tester.pumpAndSettle();
    expect(press(tester, const Key('settle-save')), isNull);
    // From Ana to You; picking You as the payer swaps the two.
    await tester.tap(find.byKey(const Key('settle-from')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-pick-$kYouMemberId')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '5');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settle-save')));
    await tester.pumpAndSettle();
    final paid = store.groups.single.settlements.single;
    expect((paid.fromMemberId, paid.toMemberId), (kYouMemberId, anaId));
  });

  testWidgets('a quick double tap on Record payment records one', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    final (id, _) = await dinner(store);
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settle-pay-0')));
    await tester.pumpAndSettle();
    // Two presses before the first save finishes, as a fast double tap does.
    final save = press(tester, const Key('settle-save'))!;
    save();
    save();
    await tester.pumpAndSettle();
    expect(store.groups.single.settlements.length, 1);
    // The sheet closed, not the page behind it.
    expect(find.byType(GroupDetailScreen), findsOneWidget);
  });

  testWidgets('a quick double tap on split bill Save records one expense', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '10');
    await tester.enterText(find.byKey(const Key('split-title')), 'Dinner');
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    // Two presses before the first save finishes, as a fast double tap does.
    final press = tester.widget<FilledButton>(save).onPressed!;
    press();
    press();
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses.length, 1);
  });

  testWidgets('split by shares gives a couple two parts', (tester) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final anaId = store.groups.single.members.last.id;
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '900');
    await tester.pumpAndSettle();
    await openSplit(tester, 3);
    await tester.tap(find.byKey(Key('split-plus-$anaId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(done));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final expense = store.groups.single.expenses.single;
    expect(expense.splitMethod, kSplitShares);
    final byMember = {for (final s in expense.shares) s.memberId: s};
    expect(byMember[kYouMemberId]!.amount, 300);
    expect(byMember[anaId]!.amount, 600);
    expect(byMember[anaId]!.weight, 2);
  });

  testWidgets('an expense opens its shares and can be deleted', (tester) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final anaId = store.groups.single.members.last.id;
    final expenseId = await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 20,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: [
        const GroupShare(id: 'a', memberId: kYouMemberId, amount: 10),
        GroupShare(id: 'b', memberId: anaId, amount: 10),
      ],
    );
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('group-expense-$expenseId')));
    await tester.pumpAndSettle();
    expect(find.text('Split equally'), findsOneWidget);
    expect(find.byKey(Key('expense-share-$anaId')), findsOneWidget);

    await tester.tap(find.byKey(const Key('group-expense-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses, isEmpty);
    expect(find.text('Expense deleted'), findsNothing);
    expect(find.text('Dinner deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses.single.title, 'Dinner');
  });

  testWidgets('group types can be added, edited and deleted with Undo', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    await tester.pumpWidget(shell(store, NewGroupScreen(store: store)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('new-group-name')), 'Trek');

    // New type: it appears and is selected.
    await tester.tap(find.byKey(const Key('add-new-group-kind')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Hiking');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(store.groupKinds.last.id, kGroupOther);
    final hiking = store.groupKinds[store.groupKinds.length - 2];
    expect(hiking.name, 'Hiking');
    expect(store.groupKinds.length, kDefaultGroupKinds.length + 1);
    // Nine tiles still fit on one page of ten.
    expect(find.byKey(const ValueKey('group-kind-other')), findsOneWidget);
    expect(find.byKey(const Key('group-kind-dot-1')), findsNothing);

    // Hold a tile for edit mode, then tap it to edit.
    await tester.longPress(find.byKey(const ValueKey('group-kind-trip')));
    await tester.pumpAndSettle();
    expect(find.text('Tap to edit · Drag to reorder'), findsOneWidget);
    expect(find.byKey(const Key('group-kind-remove-other')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('group-kind-trip')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Tour');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.pumpAndSettle();
    expect(store.groupKindOf(kGroupTrip).name, 'Tour');
    expect(store.groupKindOf(kGroupTrip).icon, 0);

    // Delete and undo.
    await tester.tap(find.byKey(const Key('group-kind-remove-home')));
    await tester.pumpAndSettle();
    expect(store.groupKinds.any((k) => k.id == kGroupHome), isFalse);
    expect(store.groupKindOf(kGroupHome).id, kGroupOther);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.groupKinds[1].id, kGroupHome);

    await tester.tap(find.byKey(const Key('add-new-group-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
    await tester.pumpAndSettle();
    expect(store.groups.single.kind, hiking.id);
  });

  test('group types survive a reload and travel in backups', () async {
    final store = await freshStore();
    expect(store.toSnapshot().groupKinds, isEmpty);
    final id = store.addGroupKind('Hiking', emoji: '🥾');
    store.moveGroupKind(id, 0);
    expect(store.deleteGroupKind(kGroupOther), isFalse);

    final decoded = Snapshot.decode(store.exportJson());
    expect(decoded.groupKinds.first.name, 'Hiking');
    expect(decoded.groupKinds.first.emoji, '🥾');

    await Future<void>.delayed(const Duration(milliseconds: 50));
    final again = ExpenseStore();
    await again.load();
    expect(again.groupKinds.first.id, id);
    expect(again.groupKinds.length, kDefaultGroupKinds.length + 1);
  });

  testWidgets('a group expense picks its category from the sheet', (
    tester,
  ) async {
    tall(tester);
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    Future<void> food() async {
      await tester.tap(find.byKey(const Key('split-category')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('category-food')));
      await tester.pumpAndSettle();
    }

    expect(find.text('None'), findsOneWidget);
    await food();
    expect(find.text('None'), findsNothing);
    // Tapping the chosen category again clears it.
    await food();
    expect(find.text('None'), findsOneWidget);
    await food();
    await tester.enterText(find.byKey(const Key('amount-input')), '100');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses.single.categoryId, 'food');
  });

  Future<String> openPeople(
    WidgetTester tester,
    ExpenseStore store,
    String id,
  ) async {
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-people')));
    await tester.pumpAndSettle();
    return id;
  }

  List<String> names(ExpenseStore store) => [
    for (final m in store.groups.single.members) m.name,
  ];

  testWidgets('People adds names from the group page', (tester) async {
    final store = await freshStore();
    final (id, _) = await dinner(store);
    await openPeople(tester, store, id);
    final input = find.byKey(const Key('group-member-input'));
    final add = find.byKey(const Key('group-member-add'));
    expect(find.text('People · 2'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);

    // Empty, Add opens the keyboard instead of doing nothing.
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.enterText(input, ' Chet ');
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('People · 3'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);

    // The keyboard's own check adds too, and the box is ready again.
    await tester.enterText(input, 'Dipa');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, isEmpty);
    expect(names(store), [kYouMemberName, 'Ana', 'Chet', 'Dipa']);
    // Newest right under the box, You last.
    double y(String name) => tester.getTopLeft(find.text(name).last).dy;
    expect(y('Dipa') < y('Chet') && y('Chet') < y('Ana'), isTrue);
    expect(y('Ana') < y(kYouMemberName), isTrue);

    // Done keeps a name that was typed but not added.
    await tester.enterText(input, 'Esha');
    await tester.tap(find.byKey(const Key('group-people-done')));
    await tester.pumpAndSettle();
    expect(names(store).last, 'Esha');
    expect(input, findsNothing);
    // The dinner before them is unchanged.
    expect(store.groups.single.expenses.single.shares.length, 2);
  });

  testWidgets('a name that is taken says so', (tester) async {
    final store = await freshStore();
    final (id, _) = await dinner(store);
    await openPeople(tester, store, id);
    final input = find.byKey(const Key('group-member-input'));
    await tester.enterText(input, 'ana');
    await tester.tap(find.byKey(const Key('group-people-done')));
    await tester.pumpAndSettle();
    expect(find.text('Ana is already here'), findsOneWidget);
    expect(names(store).length, 2);
    await tester.enterText(input, 'you');
    await tester.pumpAndSettle();
    expect(find.text('Ana is already here'), findsNothing);
    await tester.tap(find.byKey(const Key('group-member-add')));
    await tester.pumpAndSettle();
    expect(find.text('You are already here'), findsOneWidget);
  });

  testWidgets('a person is renamed everywhere, and no amount moves', (
    tester,
  ) async {
    final store = await freshStore();
    final (id, anaId) = await dinner(store);
    await store.addGroupMember(id, 'Bina');
    final before = groupBalances(store.groups.single);
    await openPeople(tester, store, id);
    await tester.tap(find.byKey(Key('group-person-$anaId')));
    await tester.pumpAndSettle();
    // Part of the dinner: she stays, and the sheet says why.
    expect(find.byKey(const Key('group-person-remove')), findsNothing);
    expect(find.textContaining('can’t be removed'), findsOneWidget);

    final name = find.byKey(const Key('group-person-name'));
    final save = find.byKey(const Key('group-person-save'));
    await tester.enterText(name, 'bina');
    await tester.pumpAndSettle();
    expect(find.text('Bina is already here'), findsOneWidget);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(name, 'Anish');
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(names(store), [kYouMemberName, 'Anish', 'Bina']);
    expect(store.groups.single.members[1].id, anaId);
    expect(groupBalances(store.groups.single), before);
    await tester.tap(find.byKey(const Key('group-people-done')));
    await tester.pumpAndSettle();
    expect(find.text('Anish'), findsOneWidget);
    expect(find.text('Ana'), findsNothing);
  });

  testWidgets('someone without expenses can be removed', (tester) async {
    final store = await freshStore();
    final (id, _) = await dinner(store);
    await store.addGroupMember(id, 'Chet');
    await openPeople(tester, store, id);
    Future<void> remove() async {
      await tester.tap(find.text('Chet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-person-remove')));
      await tester.pumpAndSettle();
    }

    await remove();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(names(store), contains('Chet'));
    await remove();
    await tester.tap(find.byKey(const Key('group-person-remove-confirm')));
    await tester.pumpAndSettle();
    expect(names(store), [kYouMemberName, 'Ana']);
    expect(find.text('People · 2'), findsOneWidget);
  });

  testWidgets('renaming refuses blank and taken names, and You', (
    tester,
  ) async {
    final store = await freshStore();
    final (id, anaId) = await dinner(store);
    expect(await store.renameGroupMember(id, anaId, '  '), isFalse);
    expect(await store.renameGroupMember(id, anaId, 'You'), isFalse);
    expect(await store.renameGroupMember(id, kYouMemberId, 'Me'), isFalse);
    expect(await store.renameGroupMember(id, anaId, 'ANA'), isTrue);
    expect(names(store), [kYouMemberName, 'ANA']);
  });

  testWidgets('New group: the round check adds the name, and Create explains', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 873);
    addTearDown(tester.view.reset);
    final store = await freshStore();
    await tester.pumpWidget(shell(store, NewGroupScreen(store: store)));
    await tester.pumpAndSettle();
    const hint = 'Give the group a name to create it';
    expect(find.text(hint), findsNothing);

    final input = find.byKey(const Key('group-member-input'));
    await tester.ensureVisible(input);
    await tester.enterText(input, 'Ram');
    tester.view.viewInsets = const FakeViewPadding(bottom: 285);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Done'));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.text('People · 2'), findsOneWidget);
    expect(find.text(hint), findsOneWidget);

    // The row's edge, not just its text, opens the keyboard.
    final name = find.byKey(const Key('new-group-name'));
    await tester.ensureVisible(name);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getRect(name).centerRight + const Offset(10, 20));
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(name, 'Flat');
    await tester.pumpAndSettle();
    expect(find.text(hint), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
    await tester.pumpAndSettle();
    expect(names(store), [kYouMemberName, 'Ram']);
  });

  testWidgets('Edit group is only the name and type', (tester) async {
    final store = await freshStore();
    await dinner(store);
    await tester.pumpWidget(
      shell(store, NewGroupScreen(store: store, editing: store.groups.single)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('group-member-input')), findsNothing);
    expect(find.textContaining('People'), findsNothing);
  });

  testWidgets('the name box stays above the keyboard as people are added', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 873);
    tester.view.viewInsets = const FakeViewPadding(bottom: 285);
    addTearDown(tester.view.reset);
    final store = await freshStore();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: NewGroupScreen(store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byKey(const Key('group-member-input'));
    for (final name in ['Ana', 'Bikash', 'Chet', 'Dipa']) {
      await tester.enterText(input, name);
      // Typed first, then Enter: typing alone also scrolls to the box.
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // All of the box, not just its top edge.
      final view = tester.getRect(
        find.ancestor(of: input, matching: find.byType(Scrollable)).last,
      );
      expect(
        tester.getRect(input).bottom,
        lessThanOrEqualTo(view.bottom),
        reason: 'after $name',
      );
    }
    expect(
      tester.getSize(find.widgetWithText(GroupRow, kYouMemberName)).height,
      tester.getSize(find.widgetWithText(GroupRow, 'Ana')).height,
    );
  });

  testWidgets('a group of one asks for people first', (tester) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip');
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add people'));
    await tester.pumpAndSettle();
    // Ready to type.
    expect(find.text('Who shares the costs'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a group with no expenses is listed as active', (tester) async {
    final store = await freshStore();
    await store.addGroup('Trip', memberNames: ['Ana']);
    expect(groupIsSettled(store.groups.single), isFalse);
    await tester.pumpWidget(shell(store, LentScreen(addRequest: null)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('No expenses'), findsOneWidget);
    expect(find.text('You, Ana'), findsOneWidget);
  });

  testWidgets('a group can be edited and deleted from its menu', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('group-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-menu-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('new-group-name')), 'Pokhara');
    await tester.tap(find.byKey(const ValueKey('group-kind-couple')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(store.groups.single.name, 'Pokhara');
    expect(store.groups.single.kind, kGroupCouple);

    await tester.tap(find.byKey(const Key('group-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-menu-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(store.groups, isEmpty);
  });
}
