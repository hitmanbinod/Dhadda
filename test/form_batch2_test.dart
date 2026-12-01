import 'package:expense/models.dart';
import 'package:expense/screens/accounts_screen.dart';
import 'package:expense/screens/category_rules_screen.dart';
import 'package:expense/screens/group_detail_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Batch 2 gates: the six former AlertDialogs are now shared FormSheets with
/// the same fields, validation and save logic. Added for this batch only.
void main() {
  void prepare(WidgetTester tester) {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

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

  void expectSheet(WidgetTester tester, String title, String cta) {
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byType(FormSheet), findsOneWidget);
    expect(
      find.descendant(of: find.byType(BottomSheet), matching: find.text(title)),
      findsWidgets,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Cancel'),
      ),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('form-sheet-cta')),
    );
    expect((button.child! as Text).data, cta);
  }

  Future<void> pumpLoanScreen(WidgetTester tester, ExpenseStore store) async {
    await tester.pumpWidget(shell(store, const LentScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('loan-header-${store.loans.single.id}')));
    await tester.pumpAndSettle();
  }

  Future<void> tapLoanAction(WidgetTester tester, String label) async {
    final labelFinder = find.text(label);
    expect(labelFinder, findsOneWidget);
    await tester.ensureVisible(labelFinder);
    await tester.tap(
      find.ancestor(of: labelFinder, matching: find.byType(TextButton)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openLoanAction(
    WidgetTester tester,
    ExpenseStore store,
    String label,
  ) async {
    await pumpLoanScreen(tester, store);
    await tapLoanAction(tester, label);
  }

  Future<void> tapCta(WidgetTester tester) async {
    final cta = find.byKey(const Key('form-sheet-cta'));
    await tester.ensureVisible(cta);
    await tester.tap(cta);
    await tester.pumpAndSettle();
  }

  Future<void> pickDate(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('form-sheet-date')));
    await tester.pumpAndSettle();
    final day = DateTime.now().day == 15 ? 16 : 15;
    final cell = find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text('$day'),
    );
    await tester.tap(cell.first);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('OK'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pickTime(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('form-sheet-time')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.byIcon(Icons.keyboard_outlined),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '3');
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '45');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text('OK'),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('loan actions', () {
    testWidgets('Lent more is a sheet with side-by-side Date/Time and saves them', (
      tester,
    ) async {
      prepare(tester);
      final now = DateTime.now();
      final store = await freshStore();
      await store.addLoan(
        person: 'Ana',
        amount: 1000,
        date: DateTime(2026, 11, 1),
      );
      await openLoanAction(tester, store, 'Lend more');
      expectSheet(tester, 'Lent more', 'Save');
      expect(find.text('Ana'), findsWidgets);
      expect(find.byKey(const Key('form-sheet-amount')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('form-sheet-amount')))
            .decoration!
            .prefixText,
        isNotEmpty,
      );
      expect(find.byKey(const Key('form-sheet-date')), findsOneWidget);
      expect(find.byKey(const Key('form-sheet-time')), findsOneWidget);
      final dateRect = tester.getRect(find.byKey(const Key('form-sheet-date')));
      final timeRect = tester.getRect(find.byKey(const Key('form-sheet-time')));
      expect(dateRect.right, lessThanOrEqualTo(timeRect.left));
      expect(dateRect.top, closeTo(timeRect.top, 1));
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(store.loans.single.topups, isEmpty);

      await tapLoanAction(tester, 'Lend more');
      await tester.enterText(find.byKey(const Key('form-sheet-amount')), '250');
      await tester.enterText(find.byKey(const Key('form-sheet-note')), 'extra');
      await pickDate(tester);
      await pickTime(tester);
      await tapCta(tester);
      await tester.pumpAndSettle();

      final topup = store.loans.single.topups.single;
      expect(topup.amount, 250);
      expect(topup.note, 'extra');
      final saved = DateTime.fromMillisecondsSinceEpoch(topup.date);
      expect(saved.minute, 45);
      expect(saved.hour, isNot(now.hour));
      expect(saved.day, DateTime.now().day == 15 ? 16 : 15);
    });

    testWidgets('Repayment prefills pending, cancels and saves', (tester) async {
      prepare(tester);
      final store = await freshStore();
      await store.addLoan(
        person: 'Ana',
        amount: 1000,
        date: DateTime(2026, 11, 1),
      );
      await openLoanAction(tester, store, 'Repayment');
      expectSheet(tester, 'Repayment', 'Save');
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('form-sheet-amount')))
            .controller!
            .text,
        '1,000',
      );
      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(store.loans.single.repayments, isEmpty);

      await tapLoanAction(tester, 'Repayment');
      await tester.enterText(find.byKey(const Key('form-sheet-amount')), '400');
      await tester.enterText(find.byKey(const Key('form-sheet-note')), 'part');
      await tapCta(tester);
      await tester.pumpAndSettle();
      expect(store.loans.single.repayments.single.amount, 400);
      expect(store.loans.single.repayments.single.note, 'part');
    });

    testWidgets('Remind me shows a switch and side-by-side Date/Time', (
      tester,
    ) async {
      prepare(tester);
      final store = await freshStore();
      await store.addLoan(
        person: 'Ana',
        amount: 1000,
        date: DateTime(2026, 11, 1),
      );
      await openLoanAction(tester, store, 'Change');
      expectSheet(tester, 'Remind me', 'Save');
      expect(find.byKey(const Key('form-sheet-switch')), findsOneWidget);
      final dateRect = tester.getRect(find.byKey(const Key('form-sheet-date')));
      final timeRect = tester.getRect(find.byKey(const Key('form-sheet-time')));
      expect(dateRect.right, lessThanOrEqualTo(timeRect.left));
      expect(dateRect.top, closeTo(timeRect.top, 1));

      // Switch off saves a cleared reminder; Cancel saves nothing.
      final switcher = tester.widget<Switch>(
        find.descendant(
          of: find.byKey(const Key('form-sheet-switch')),
          matching: find.byType(Switch),
        ),
      );
      expect(switcher.value, isFalse);
      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(store.loans.single.remindAt, 0);

      await tapLoanAction(tester, 'Change');
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('form-sheet-switch')),
          matching: find.byType(Switch),
        ),
      );
      await tester.pumpAndSettle();
      await pickDate(tester);
      await pickTime(tester);
      await tapCta(tester);
      await tester.pumpAndSettle();

      final when = DateTime.fromMillisecondsSinceEpoch(
        store.loans.single.remindAt,
      );
      expect(when.minute, 45);
      expect(when.hour, isNot(9));
      expect(when.day, DateTime.now().day == 15 ? 16 : 15);
    });
  });

  testWidgets('Settle up is a sheet with two picker rows and an amount', (
    tester,
  ) async {
    prepare(tester);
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
    expectSheet(tester, 'Settle up', 'Save');
    expect(find.byKey(const Key('settle-from-picker')), findsOneWidget);
    expect(find.byKey(const Key('settle-to-picker')), findsOneWidget);
    expect(find.byKey(const Key('form-sheet-amount')), findsOneWidget);

    // Selecting the same member on both rows disables Save.
    await tester.ensureVisible(find.byKey(const Key('settle-from-picker')));
    await tester.tap(find.byKey(const Key('settle-from-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('form-sheet-cancel')));
    await tester.pumpAndSettle();
    expect(store.groups.single.settlements, isEmpty);

    await tester.tap(find.byKey(const Key('group-settle-up')));
    await tester.pumpAndSettle();
    await tapCta(tester);
    await tester.pumpAndSettle();
    expect(store.groups.single.settlements, hasLength(1));
  });

  group('settings actions', () {
    testWidgets('New/Edit rule is a sheet; short text blocks Create', (
      tester,
    ) async {
      prepare(tester);
      final store = await freshStore();
      await tester.pumpWidget(
        shell(store, const CategoryRulesScreen()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rules-add')));
      await tester.pumpAndSettle();
      expectSheet(tester, 'New rule', 'Create');
      expect(find.byKey(const Key('rule-text')), findsOneWidget);
      expect(find.byKey(const Key('rule-category-picker')), findsOneWidget);
      expect(find.byKey(const Key('rule-type-picker')), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(store.categoryRules, isEmpty);

      await tester.tap(find.byKey(const Key('rules-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rule-text')), 'chai');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rule-type-picker')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AppPopupPanel),
          matching: find.text('Expense'),
        ),
      );
      await tester.pumpAndSettle();
      await tapCta(tester);
      await tester.pumpAndSettle();
      expect(store.categoryRules.single.text, 'chai');
      expect(store.categoryRules.single.type.name, 'expense');

      await tester.longPress(find.byKey(ValueKey(store.categoryRules.single.id)));
      await tester.pumpAndSettle();
      expectSheet(tester, 'Edit rule', 'Save');
      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(store.categoryRules.single.text, 'chai');
    });

    testWidgets('Merge is a sheet with one picker row and cancels cleanly', (
      tester,
    ) async {
      prepare(tester);
      final store = await freshStore();
      await tester.pumpWidget(shell(store, const AccountsScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Merge into another').first);
      await tester.pumpAndSettle();
      expectSheet(tester, 'Merge', 'Merge');
      expect(find.byKey(const Key('merge-target-picker')), findsOneWidget);

      await tester.tap(find.byKey(const Key('form-sheet-cancel')));
      await tester.pumpAndSettle();
      expect(store.accounts.length, 4);

      await tester.tap(find.byTooltip('Merge into another').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('merge-target-picker')));
      await tester.pumpAndSettle();
      final items = find.descendant(
        of: find.byType(AppPopupPanel),
        matching: find.byType(PopupMenuRow),
      );
      await tester.tap(items.last);
      await tester.pumpAndSettle();
      await tapCta(tester);
      await tester.pumpAndSettle();
      expect(store.activeAccounts.length, lessThan(4));
    });
  });
}
