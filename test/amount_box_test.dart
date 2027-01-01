import 'package:expense/format.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/widgets/group_settle_sheet.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/form/calculator_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The single-line amount box and the calculator keys on the four screens
/// that use them (Add, Lend/Borrow, Settle up, Split bill).
void main() {
  tearDown(() => setDisplaySymbol('रू'));

  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Widget shell(
    ExpenseStore store,
    Widget child, [
    Brightness brightness = Brightness.light,
  ]) => ChangeNotifierProvider<ExpenseStore>.value(
    value: store,
    child: MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), brightness),
      home: Scaffold(body: child),
    ),
  );

  void surface(WidgetTester tester, double width, [double height = 1400]) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
  }

  Future<String> groupWithDebt(ExpenseStore store) async {
    final id = await store.addGroup('Trip', memberNames: ['Ana']);
    final group = store.groups.single;
    final ids = group.members.map((m) => m.id).toList();
    await store.addGroupExpense(
      groupId: id,
      title: 'Dinner',
      total: 100,
      paidByMemberId: kYouMemberId,
      splitMethod: kSplitEqual,
      shares: [
        for (final e in splitEqually(100, ids, kYouMemberId).entries)
          GroupShare(id: '', memberId: e.key, amount: e.value),
      ],
      date: DateTime.now(),
    );
    return id;
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('amount-input')), text);
    await tester.pumpAndSettle();
  }

  String boxText(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('amount-input')))
      .controller!
      .text;

  final screens = <String, Future<Widget> Function(ExpenseStore)>{
    'add': (s) async => AddScreen(onSaved: () {}),
    'loan': (s) async => AddLoanScreen(store: s),
    'settle': (s) async {
      await groupWithDebt(s);
      return GroupSettleSheet(store: s, group: s.groups.single);
    },
    'split': (s) async => SplitBillScreen(
      store: s,
      groupId: await s.addGroup('Trip', memberNames: ['Ana']),
    ),
  };

  for (final width in [360.0, 393.0]) {
    for (final symbol in ['NPR', 'AUD']) {
      for (final brightness in Brightness.values) {
        testWidgets(
          'one 60dp line, left aligned, same height in every state: '
          '$symbol $width $brightness',
          (tester) async {
            surface(tester, width);
            for (final entry in screens.entries) {
              final store = await freshStore();
              await store.setCurrency(symbol);
              final screen = await entry.value(store);
              await tester.pumpWidget(shell(store, screen, brightness));
              await tester.pumpAndSettle();
              final sym = ExpenseStore.currencySymbols[symbol]!;
              final box = find.byKey(const Key('amount-box'));
              final heights = <double>{};
              final lefts = <double>{};
              for (final text in [
                '',
                '5',
                '1234.5',
                '250+120',
                '250+',
                '5÷0',
                '5-9',
                '9' * 12,
                List.filled(14, '99').join('+'),
              ]) {
                // (Split bill's per-person rows are not built for a 12-digit
                // total: a separate, older limit.)
                if (entry.key == 'split' && text.length > 8) continue;
                await type(tester, text);
                heights.add(tester.getSize(box).height);
                lefts.add(
                  tester
                      .getTopLeft(
                        find.descendant(of: box, matching: find.text(sym)),
                      )
                      .dx -
                      tester.getTopLeft(box).dx,
                );
                expect(tester.takeException(), isNull, reason: text);
              }
              expect(heights, {60.0}, reason: '${entry.key}: constant height');
              expect(lefts.length, 1, reason: '${entry.key}: symbol at left');
              expect(lefts.single, 17.0, reason: '16dp padding + 1dp border');
              expect(
                tester.getTopLeft(box).dx,
                20.0,
                reason: '${entry.key}: on the 20dp page edge',
              );
              expect(
                tester.getTopRight(box).dx,
                width - 20,
                reason: '${entry.key}: right edge',
              );
              // Symbol and number share one style.
              final number = tester.widget<Text>(
                find.byKey(const Key('amount-value')),
              );
              final symbolText = tester.widget<Text>(
                find.descendant(of: box, matching: find.text(sym)),
              );
              expect(symbolText.style!.fontSize, number.style!.fontSize);
              expect(symbolText.style!.fontWeight, number.style!.fontWeight);
              expect(symbolText.style!.color, number.style!.color);
            }
          },
        );
      }
    }
  }

  testWidgets('the live answer, the hints and the long-sum fade', (
    tester,
  ) async {
    surface(tester, 360);
    final store = await freshStore();
    await tester.pumpWidget(shell(store, AddScreen(onSaved: () {})));
    await tester.pumpAndSettle();
    Finder answer() => find.byKey(const Key('amount-answer'));
    await type(tester, '250');
    expect(answer(), findsNothing, reason: 'one number has no answer');
    await type(tester, '250+120+85');
    expect(boxText(tester), '250 + 120 + 85');
    expect(tester.widget<Text>(answer()).data, '= रू 455');
    // The answer ends on the box's inner right edge, whatever its length.
    for (final sum in ['250+120+85', '250+', '1250÷3']) {
      await type(tester, sum);
      expect(
        tester.getRect(answer()).right,
        closeTo(
          tester.getRect(find.byKey(const Key('amount-box'))).right - 17,
          1,
        ),
        reason: sum,
      );
    }
    await type(tester, '1250÷3');
    expect(tester.widget<Text>(answer()).data, '= रू 416.67');
    await type(tester, '250+');
    expect(tester.widget<Text>(answer()).data, 'Finish the sum');
    await type(tester, '5÷0');
    expect(tester.widget<Text>(answer()).data, "Can't divide by 0");
    await type(tester, '5-9');
    expect(tester.widget<Text>(answer()).data, 'Must be above 0');

    // A long sum shrinks to 20dp and keeps its end in view.
    await type(tester, List.filled(14, '99').join('+'));
    final value = find.byKey(const Key('amount-value'));
    expect(tester.widget<Text>(value).style!.fontSize, 20);
    final box = tester.getRect(find.byKey(const Key('amount-box')));
    expect(
      tester.getRect(value).right,
      closeTo(box.right - 16 - 1 - 8 - tester.getSize(answer()).width, 1.5),
      reason: 'the end is what stays in view',
    );
  });

  testWidgets('the keys show with the focus and the keyboard, and keep it', (
    tester,
  ) async {
    surface(tester, 393, 873);
    final store = await freshStore();
    await tester.pumpWidget(shell(store, AddScreen(onSaved: () {})));
    await tester.pumpAndSettle();
    final keys = find.byKey(const Key('calculator-keys'));
    expect(keys, findsNothing);

    await tester.tap(find.byKey(const Key('amount-box')));
    await tester.pumpAndSettle();
    expect(keys, findsNothing, reason: 'focused but no keyboard yet');

    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(keys, findsOneWidget);
    for (final k in ['plus', 'minus', 'times', 'divide', 'equals']) {
      expect(find.byKey(Key('calc-$k')), findsOneWidget);
      expect(tester.getSize(find.byKey(Key('calc-$k'))).height, 44);
    }
    final widths = {
      for (final k in ['plus', 'minus', 'times', 'divide', 'equals'])
        tester.getSize(find.byKey(Key('calc-$k'))).width,
    };
    expect(widths.length, 1, reason: 'five equal keys');
    final row = tester.getRect(keys);
    expect(row.left, 20);
    expect(row.right, 393 - 20);
    final done = tester.getRect(find.byKey(const Key('calc-done')));
    expect(done.size, const Size(44, 44), reason: 'round check, key height');
    expect(done.right, 393 - 20);
    expect(
      done.left - tester.getRect(find.byKey(const Key('calc-equals'))).right,
      closeTo(8, 0.5),
      reason: 'the check is one more key, 8dp on',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('add-save')),
        matching: find.byType(FilledButton),
      ),
      findsNothing,
      reason: 'the check replaces Save while the keyboard is up',
    );

    final focusBefore = FocusManager.instance.primaryFocus;
    await type(tester, '250');
    await tester.tap(find.byKey(const Key('calc-plus')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('calc-times')));
    await tester.pump();
    expect(boxText(tester), '250 × ');
    await type(tester, '250 × 2');
    await tester.tap(find.byKey(const Key('calc-equals')));
    await tester.pump();
    expect(boxText(tester), '500');
    expect(FocusManager.instance.primaryFocus, focusBefore);
    expect(keys, findsOneWidget, reason: 'still showing: focus kept');

    // An invalid sum: "=" does nothing.
    await type(tester, '5 ÷ 0');
    await tester.tap(find.byKey(const Key('calc-equals')));
    await tester.pump();
    expect(boxText(tester), '5 ÷ 0');

    // Another field takes the focus: the keys go.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(keys, findsNothing);
    // The keyboard closes: the keys go.
    await tester.tap(find.byKey(const Key('amount-box')));
    await tester.pumpAndSettle();
    expect(keys, findsOneWidget);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(keys, findsNothing);
  });

  testWidgets('the check applies the sum, drops the keyboard, never saves; '
      'a text field gets the check alone', (tester) async {
    surface(tester, 393, 873);
    var saved = false;
    final store = await freshStore();
    await tester.pumpWidget(
      shell(store, AddScreen(onSaved: () => saved = true)),
    );
    await tester.pumpAndSettle();
    final save = find.descendant(
      of: find.byKey(const Key('add-save')),
      matching: find.byType(FilledButton),
    );
    expect(save, findsOneWidget, reason: 'no keyboard: Save');
    expect(find.byKey(const Key('calc-done')), findsNothing);

    await tester.tap(find.byKey(const Key('amount-box')));
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(save, findsNothing);
    expect(find.byKey(const Key('calc-done')), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(const Key('calc-done'))),
      matchesSemantics(label: 'Done', isButton: true, hasTapAction: true),
    );

    final focusBefore = FocusManager.instance.primaryFocus;
    await type(tester, '250+120');
    await tester.tap(find.byKey(const Key('calc-done')));
    await tester.pumpAndSettle();
    expect(boxText(tester), '370');
    expect(saved, isFalse, reason: 'the check never saves');
    expect(FocusManager.instance.primaryFocus, isNot(focusBefore));
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('amount-input')))
          .focusNode
          ?.hasFocus,
      isNot(true),
      reason: 'unfocused',
    );

    // A text field: the check alone, on the right edge.
    await tester.tap(find.byType(TextField).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calculator-keys')), findsNothing);
    expect(find.byKey(const Key('keyboard-done-row')), findsOneWidget);
    expect(find.byKey(const Key('calc-plus')), findsNothing);
    final done = tester.getRect(find.byKey(const Key('calc-done')));
    expect(done.right, 393 - 20);
    expect(save, findsNothing);

    // The keyboard closes: Save is back.
    tester.view.resetViewInsets();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(save, findsOneWidget);
    expect(find.byKey(const Key('calc-done')), findsNothing);
  });

  testWidgets('Save uses the answer without "="; a bad sum stores nothing', (
    tester,
  ) async {
    surface(tester, 393, 1400);
    final store = await freshStore();
    await tester.pumpWidget(shell(store, AddScreen(onSaved: () {})));
    await tester.pumpAndSettle();
    await tester.tap(find.text(store.categories.first.name).first);
    await tester.pumpAndSettle();
    Future<void> save() async {
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('add-save')),
          matching: find.byType(FilledButton),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    for (final bad in ['250+', '5÷0', '5-9']) {
      await type(tester, bad);
      await save();
      expect(store.transactions, isEmpty, reason: bad);
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
          .clearSnackBars();
      await tester.pumpAndSettle();
    }
    await type(tester, '250+120+85');
    await save();
    expect(store.transactions.single.amount, 455);
    expect(boxText(tester), isEmpty, reason: 'only the result is stored');
  });

  testWidgets('Lend, Settle up and Split bill read the answer too', (
    tester,
  ) async {
    surface(tester, 393, 1400);

    // Lend: 1,250 ÷ 3.
    var store = await freshStore();
    await tester.pumpWidget(shell(store, AddLoanScreen(store: store)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Sita');
    await type(tester, '1250÷3');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(store.loans.single.lent, 416.67);
    expect(store.loans.single.pending, 416.67);

    // An unfinished sum stores nothing.
    store = await freshStore();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(shell(store, AddLoanScreen(store: store)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), 'Sita');
    await type(tester, '1250÷');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(store.loans, isEmpty);

    // Settle up: 30 + 20 of the 50 owed.
    store = await freshStore();
    await groupWithDebt(store);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      shell(store, GroupSettleSheet(store: store, group: store.groups.single)),
    );
    await tester.pumpAndSettle();
    await type(tester, '30+20');
    await tester.tap(find.byKey(const Key('settle-save')));
    await tester.pumpAndSettle();
    expect(store.groups.single.settlements.single.amount, 50);

    store = await freshStore();
    await groupWithDebt(store);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      shell(store, GroupSettleSheet(store: store, group: store.groups.single)),
    );
    await tester.pumpAndSettle();
    await type(tester, '30+');
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('settle-save'))).onPressed,
      isNull,
      reason: 'an unfinished sum disables Save, as an empty amount does',
    );
    expect(store.groups.single.settlements, isEmpty);

    // Split bill: the live total and the shares follow the answer.
    store = await freshStore();
    final gid = await store.addGroup('Trip', memberNames: ['Ana']);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      shell(store, SplitBillScreen(store: store, groupId: gid)),
    );
    await tester.pumpAndSettle();
    await type(tester, '10+0.5');
    await tester.enterText(find.byKey(const Key('split-title')), 'Tea');
    await tester.pumpAndSettle();
    expect(find.textContaining('5.25'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    final expense = store.groups.single.expenses.single;
    expect(expense.total, 10.5);
    expect(sumMoney(expense.shares.map((s) => s.amount)), 10.5);
  });

  for (final (width, height, textScale) in [
    (393.0, 873.0, 1.0),
    (360.0, 873.0, 1.0),
    (393.0, 873.0, 1.3),
  ]) {
    testWidgets('Add keeps its category rows above the keys: '
        '$width x $height, text x$textScale', (tester) async {
      surface(tester, width, height);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = await freshStore();
      await tester.pumpWidget(shell(store, AddScreen(onSaved: () {})));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('amount-box')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final keys = tester.getRect(find.byKey(const Key('calculator-keys')));
      final box = tester.getRect(find.byKey(const Key('amount-box')));
      final names = store.categories.take(8).map((c) => c.name);
      var visible = 0;
      for (final name in names) {
        final f = find.text(name);
        if (f.evaluate().isEmpty) continue;
        final r = tester.getRect(f.first);
        if (r.top >= box.bottom && r.bottom <= keys.top) visible++;
      }
      // All of the first eight names are drawn as text; both rows are above
      // the keys.
      expect(visible, 8, reason: 'two category rows');
    });
  }

  test('keys press through the host', () {
    final host = CalculatorHost();
    final controller = TextEditingController(text: '250');
    host.attach(CalculatorTarget(controller, null));
    host.press('+');
    expect(controller.text, '250 + ');
    host.press('×');
    expect(controller.text, '250 × ');
    host.press('+');
    controller.text = '5';
    host.equals();
    expect(controller.text, '5', reason: 'no operator: nothing to answer');
    controller.text = '';
    host.press('+');
    expect(controller.text, '', reason: 'an operator on an empty box');
    expect(SystemChannels.textInput, isNotNull);
  });
}
