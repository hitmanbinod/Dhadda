// Part 2 UI gates: New group, split bill, Groups segment and settle up.
import 'package:expense/widgets/money_label.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/new_group_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/app_theme.dart';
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
    await tester.tap(find.byTooltip('Remove Typo'));
    await tester.pumpAndSettle();
    expect(find.text('Typo'), findsNothing);

    await tester.tap(find.byKey(const Key('new-group-suggestion-Dipa')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-group-suggestion-Dipa')), findsNothing);
    expect(find.text('Members · 2'), findsOneWidget);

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

  testWidgets('exact split stays blocked until fully assigned', (tester) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '10');
    tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(1);
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tester.enterText(
      find.byKey(const Key('split-share-$kYouMemberId')),
      '4',
    );
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    final anaId = store.groups.single.members.last.id;
    await tester.enterText(find.byKey(Key('split-share-$anaId')), '6');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses.single.total, 10);
  });

  testWidgets('percent split blocks until 100 and saves proportional shares', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '200');
    tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(2);
    await tester.pumpAndSettle();

    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('split-share-$kYouMemberId')),
      '50',
    );
    final anaId = store.groups.single.members.last.id;
    await tester.enterText(find.byKey(Key('split-share-$anaId')), '50');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);

    await tester.tap(save);
    await tester.pumpAndSettle();
    final shares = store.groups.single.expenses.single.shares;
    expect(shares.length, 2);
    expect(
      shares.fold<double>(0.0, (a, s) => a + s.amount),
      200,
    );
  });

  testWidgets('Groups segment shows summary, split card and group rows', (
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
    await tester.pumpWidget(shell(store, LentScreen(addRequest: null)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();

    // Totals and rows use Ledger's loan words.
    expect(find.text('To receive'), findsWidgets);
    expect(find.text('To pay back'), findsOneWidget);
    expect(find.text('Owed to you'), findsNothing);
    expect(find.byKey(const Key('groups-split-bill')), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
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

  testWidgets('exact split shows how much is left to assign', (tester) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-input')), '10');
    tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(1);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('split-share-$kYouMemberId')),
      '4',
    );
    await tester.pumpAndSettle();
    final summary = tester.widget<MoneyLabel>(
      find.byKey(const Key('split-summary')),
    );
    expect(summary.data, contains('left'));
  });

  testWidgets('group page says who owes whom and lists payments', (
    tester,
  ) async {
    final store = await freshStore();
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
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    // The balance card and the expense row both say "To receive".
    expect(find.text('To receive'), findsNWidgets(2));
    expect(find.text('You are owed'), findsNothing);
    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    expect(find.text('Ana owes you'), findsOneWidget);
    // You get back (the balance card says it too), Ana pays back.
    expect(find.text('To receive'), findsNWidgets(2));
    expect(find.text('To pay back'), findsOneWidget);
    // Rows are ink; only the totals carry green and red.
    final amount = find.descendant(
      of: find.byKey(const Key('settle-amount-0')),
      matching: find.byType(MoneyLabel),
    );
    final context = tester.element(amount);
    expect(
      tester.widget<MoneyLabel>(amount).style?.color,
      AppColors.of(context).textPrimary,
    );
    expect(find.byKey(const Key('group-share')), findsNothing);

    await store.addGroupSettlement(
      groupId: id,
      fromMemberId: anaId,
      toMemberId: kYouMemberId,
      amount: 10,
    );
    await tester.pumpAndSettle();
    // The page follows the store: the new balance and the payment show.
    expect(find.text('All settled up'), findsOneWidget);
    expect(find.text('Ana owes you'), findsNothing);
    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Ana paid You'), findsOneWidget);

    final paymentId = store.groups.single.settlements.single.id;
    await store.deleteGroupSettlement(id, paymentId);
    await tester.pumpAndSettle();
    expect(find.text('Ana paid You'), findsNothing);
    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    expect(find.text('Ana owes you'), findsOneWidget);
  });

  testWidgets('Settle up records a settlement from the detail page', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 20,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: const [
        GroupShare(id: 'a', memberId: kYouMemberId, amount: 10),
        GroupShare(id: 'b', memberId: 'unused', amount: 10),
      ],
    );
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-settle-up')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    expect(store.groups.single.settlements.length, 1);
    expect(
      groupNetForYou(store.groups.single).abs() <= kGroupEpsilon,
      isTrue,
    );
  });

  testWidgets('a quick double tap on Settle up Save records one payment', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 20,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: const [
        GroupShare(id: 'a', memberId: kYouMemberId, amount: 10),
        GroupShare(id: 'b', memberId: 'unused', amount: 10),
      ],
    );
    await tester.pumpWidget(
      shell(store, GroupDetailScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('group-settle-up')));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    // Two presses before the first save finishes, as a fast double tap does.
    final press = tester.widget<FilledButton>(save).onPressed!;
    press();
    press();
    await tester.pumpAndSettle();
    expect(store.groups.single.settlements.length, 1);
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
    tester.widget<SegmentedTabs>(find.byType(SegmentedTabs)).onChanged(3);
    await tester.pumpAndSettle();
    final plus = find.byKey(Key('split-plus-$anaId'));
    await tester.ensureVisible(plus);
    await tester.tap(plus);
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

  testWidgets('a group expense picks its category from the grid', (
    tester,
  ) async {
    final store = await freshStore();
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    final food = find.byKey(const ValueKey('category-food'));
    expect(find.byKey(const Key('add-new-category')), findsOneWidget);

    // Tapping the chosen category again clears it.
    await tester.tap(food);
    await tester.pumpAndSettle();
    await tester.tap(food);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('split-title')), 'Dinner');
    await tester.enterText(find.byType(TextField).at(1), '300');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses.single.categoryId, '');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(food);
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(store.groups.single.expenses.last.categoryId, 'food');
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
