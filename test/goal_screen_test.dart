import 'package:expense/app_dates.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/goal_screen.dart';
import 'package:expense/screens/plan_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/widgets/category_icon.dart';
import 'package:expense/widgets/goal_card.dart';
import 'package:expense/widgets/meter_fill.dart';
import 'package:expense/widgets/tonal_pill_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

Widget _plan(ExpenseStore store, {double textScale = 1}) => planApp(
  store,
  textScale: textScale,
  home: PlanScreen(segment: PlanSegment.goals, now: () => kToday),
);

Future<String> _addGoal(
  WidgetTester tester,
  ExpenseStore store,
  String name,
  double target, {
  String? targetDate,
  double saved = 0,
  String? ledgerId,
  String iconType = kAccountIconTypeIcon,
  String iconValue = '',
}) async {
  final id = (await tester.runAsync(
    () => store.addGoal(
      name: name,
      target: target,
      targetDate: targetDate,
      ledgerId: ledgerId,
      iconType: iconType,
      iconValue: iconValue,
    ),
  ))!;
  if (saved > 0) {
    await tester.runAsync(() => store.addGoalMove(id, saved, date: kToday));
  }
  return id;
}

/// The amount box's hidden field.
Future<void> _typeAmount(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText).first, text);
  await tester.pumpAndSettle();
}

void main() {
  setUp(MeterFill.resetForTest);

  testWidgets('empty state, then a goal made on the sheet', (tester) async {
    final store = await planStore(tester);
    await tester.pumpWidget(_plan(store));
    await tester.pumpAndSettle();
    expect(find.text('No goals yet'), findsOneWidget);

    await tester.tap(find.text('New goal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('goal-name')), 'New phone');
    // The target's hidden field follows the name field.
    await tester.enterText(find.byType(EditableText).at(1), '60000');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('goal-save')));
    await tester.tap(find.byKey(const Key('goal-save')));
    await settle(tester);

    final goal = store.goals.single;
    expect((goal.name, goal.target, goal.targetDate), ('New phone', 60000, null));
    expect(goal.iconValue, kGoalDefaultIcon);
    expect(goal.ledgerId, kPersonalLedgerId);
    expect(find.text('Saved across 1 goal'), findsOneWidget);
    expect(find.text('No date'), findsOneWidget);
    // No money moved: never an entry.
    expect(store.transactions, isEmpty);
  });

  testWidgets('cards total up and say the monthly amount', (tester) async {
    final store = await planStore(tester);
    await _addGoal(
      tester,
      store,
      'Dashain',
      40000,
      targetDate: '2027-02-15',
      saved: 38000,
    );
    await _addGoal(tester, store, 'Old', 1000, targetDate: '2026-11-01');
    await _addGoal(tester, store, 'Done', 500, saved: 600);
    await _addGoal(
      tester,
      store,
      'धन',
      1000,
      iconType: kAccountIconTypeEmoji,
      iconValue: '🎯',
    );
    await tester.pumpWidget(_plan(store));
    await tester.pumpAndSettle();
    expect(find.text('Saved across 4 goals'), findsOneWidget);
    expect(find.textContaining('1,000 a month · by Feb 2027'), findsOneWidget);
    expect(find.text('Date passed · Nov 2026'), findsOneWidget);
    expect(find.text('Reached'), findsOneWidget);
    expect(find.byType(EmojiGlyph), findsOneWidget);

    await store.setHideBalance(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('38,000'), findsNothing);
  });

  testWidgets('goals in BS name the Nepali month', (tester) async {
    final store = await planStore(tester);
    setAppCalendar('bs');
    await _addGoal(tester, store, 'Trip', 9000, targetDate: '2027-03-20');
    await tester.pumpWidget(_plan(store));
    await tester.pumpAndSettle();
    expect(find.textContaining('by Chaitra 2083'), findsOneWidget);
  });

  testWidgets('the account switch applies to goals', (tester) async {
    final store = await planStore(tester);
    await tester.runAsync(() => store.addLedger('Shop'));
    final shop = store.ledgers().last.id;
    await _addGoal(tester, store, 'Stock', 9000, ledgerId: shop);
    await tester.pumpWidget(_plan(store));
    await tester.pumpAndSettle();
    expect(find.text('Stock'), findsNothing);
    await tester.tap(find.byKey(const Key('plan-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shop').last);
    await tester.pumpAndSettle();
    expect(find.text('Stock'), findsOneWidget);
  });

  testWidgets('add to reach, take out, and refuse too much', (tester) async {
    final store = await planStore(tester);
    final id = await _addGoal(tester, store, 'Phone', 1000);
    await tester.pumpWidget(_plan(store));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GoalCard));
    await tester.pumpAndSettle();
    expect(find.byType(GoalScreen), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('History'), findsNothing);
    final takeOut = find.byKey(const Key('goal-take-out'));
    expect(tester.widget<TonalPillButton>(takeOut).onPressed, isNull);

    await tester.tap(find.byKey(const Key('goal-add-money')));
    await tester.pumpAndSettle();
    expect(find.text('Add to Phone'), findsOneWidget);
    await _typeAmount(tester, '1000');
    await tester.ensureVisible(find.byKey(const Key('goal-move-save')));
    await tester.tap(find.byKey(const Key('goal-move-save')));
    await settle(tester);
    expect(store.goalSavedOf(id), 1000);
    expect(find.text('100%'), findsOneWidget);
    expect(find.textContaining('Reached'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(store.transactions, isEmpty);

    await tester.tap(takeOut);
    await tester.pumpAndSettle();
    await _typeAmount(tester, '1500');
    expect(find.textContaining('is saved.'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('goal-move-save')));
    await tester.tap(find.byKey(const Key('goal-move-save')));
    await tester.pumpAndSettle();
    // Still open, nothing written.
    expect(find.text('Take out of Phone'), findsOneWidget);
    expect(store.goalMoves, hasLength(1));
    await _typeAmount(tester, '400');
    await tester.tap(find.byKey(const Key('goal-move-save')));
    await settle(tester);
    expect(store.goalSavedOf(id), 600);
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('Taken out'), findsOneWidget);
  });

  testWidgets('swipe a move away with Undo; a needed one stays', (
    tester,
  ) async {
    final store = await planStore(tester);
    final id = await _addGoal(tester, store, 'Phone', 1000, saved: 500);
    await tester.runAsync(
      () => store.addGoalMove(
        id,
        -200,
        date: kToday.add(const Duration(minutes: 1)),
      ),
    );
    await tester.pumpWidget(
      planApp(store, home: GoalScreen(goalId: id, now: () => kToday)),
    );
    await tester.pumpAndSettle();

    Future<void> swipeAway(String title) async {
      await tester.drag(find.text(title), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete'));
      await settle(tester);
    }

    // Removing the money added would leave less than was taken out.
    await swipeAway('Added');
    expect(store.goalMoves, hasLength(2));
    expect(find.textContaining("Can't delete this"), findsOneWidget);
    await tester.drag(find.text('Added'), const Offset(200, 0));
    await tester.pumpAndSettle();

    await swipeAway('Taken out');
    expect(store.goalSavedOf(id), 500);
    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.goalSavedOf(id), 300);
  });

  testWidgets('edit, delete from the sheet, and Undo brings it back', (
    tester,
  ) async {
    final store = await planStore(tester);
    final id = await _addGoal(tester, store, 'Phone', 1000, saved: 250);
    await tester.pumpWidget(_plan(store));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GoalCard));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('goal-edit')));
    await tester.pumpAndSettle();
    expect(find.text('Edit goal'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('goal-name')), 'Laptop');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('goal-save')));
    await tester.tap(find.byKey(const Key('goal-save')));
    await settle(tester);
    expect(store.goals.single.name, 'Laptop');
    expect(store.goals.single.target, 1000);

    await tester.tap(find.byKey(const Key('goal-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-sheet-delete')));
    await settle(tester);
    expect(store.goals, isEmpty);
    expect(store.goalMoves, isEmpty);
    expect(find.byType(GoalScreen), findsNothing);
    expect(find.text('No goals yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('undo-action')));
    await settle(tester);
    expect(store.goalSavedOf(id), 250);
    expect(find.text('Laptop'), findsOneWidget);
  });

  testWidgets('tap targets, labels and no overflow at 2x text', (tester) async {
    final semantics = tester.ensureSemantics();
    final store = await planStore(tester, size: const Size(360, 800));
    await _addGoal(
      tester,
      store,
      'A rather long goal name for the phone',
      12000000,
      targetDate: '2027-06-30',
      saved: 1234567.5,
    );
    await tester.pumpWidget(_plan(store, textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.ensureVisible(find.byType(GoalCard));
    await tester.tap(find.byType(GoalCard));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    await tester.ensureVisible(find.byKey(const Key('goal-add-money')));
    await tester.tap(find.byKey(const Key('goal-add-money')));
    await tester.pumpAndSettle();
    semantics.dispose();
  });
}
