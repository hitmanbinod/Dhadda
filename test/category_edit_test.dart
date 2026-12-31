import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/category_emoji.dart';
import 'package:expense/widgets/emoji_picker.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Edit-category sheet and cross-page drag acceptance gates.
/// Adds categories until there are [count]; a page holds ten.
Future<void> fill(ExpenseStore store, int count) async {
  for (var i = store.categoriesOf('expense').length; i < count; i++) {
    await store.addCategory('Extra $i', type: 'expense');
  }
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

  Future<void> pumpAdd(WidgetTester tester, ExpenseStore store) async {
    await tester.pumpWidget(shell(store, AddScreen(onSaved: () {})));
    await tester.pumpAndSettle();
  }

  Future<void> enterEdit(WidgetTester tester) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('category-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Tap to edit · Drag to reorder'), findsOneWidget);
  }

  testWidgets(
    'edit sheet prefills, blocks duplicates and saves colour + name',
    (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await store.addTransaction(
      type: 'expense',
      amount: 12,
      categoryId: 'food',
      date: DateTime.now(),
      note: 'old entry',
      mode: 'cash',
      accountId: 'acct_cash',
      ledgerId: kPersonalLedgerId,
    );
    await pumpAdd(tester, store);
    await enterEdit(tester);

    // Tile sizes never change in edit mode.
    final tile = tester.getRect(find.byKey(const ValueKey('category-food')));
    expect(tile.height, 72);

    await tester.tap(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();
    expect(find.text('Edit category'), findsOneWidget);
    expect(find.byType(FormSheet), findsOneWidget);
    expect(find.byKey(const Key('form-sheet-delete')), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('form-sheet-name')))
          .controller!
          .text,
      'Food & Drinks',
    );
      for (final value in kColorChoices) {
        expect(find.byKey(Key('category-color-$value')), findsOneWidget);
    }

    // Case-insensitive duplicate of another category keeps Save disabled.
      await tester.enterText(
        find.byKey(const Key('form-sheet-name')),
        'TRAVEL',
      );
    await tester.pumpAndSettle();
    expect(
      tester
            .widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNull,
    );

      await tester.enterText(
        find.byKey(const Key('form-sheet-name')),
        'Food 2',
      );
      await tester.tap(find.byKey(Key('category-color-${kColorChoices[1]}')));
    await tester.pumpAndSettle();
    expect(
      tester
            .widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(store.categoryOf('food').name, 'Food 2');
      expect(store.categoryOf('food').color, kColorChoices[1]);
    expect(store.transactions.single.categoryId, 'food');
    expect(tester.takeException(), isNull);
    },
  );

  testWidgets('edit sheet saves emoji and centres tabs beside Cancel', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    await enterEdit(tester);
    await tester.tap(find.byKey(const ValueKey('category-health')));
    await tester.pumpAndSettle();

    expect(find.text('Cancel'), findsOneWidget);
    expect(find.byKey(const Key('form-sheet-delete')), findsNothing);
    expect(
      find.ancestor(
        of: find.text('Icons'),
        matching: find.byType(Center),
      ),
      findsWidgets,
    );
    expect(
      find.ancestor(
        of: find.text('Emoji'),
        matching: find.byType(Center),
      ),
      findsWidgets,
    );

    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    expect(find.byType(EmojiPicker), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('account-emoji-🚀')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(store.categoryEmoji['health'], '🚀');
    expect(CategoryEmoji.of('health'), '🚀');
    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.categoryEmoji['health'], '🚀');
    expect(tester.takeException(), isNull);
  });

  testWidgets('new category keeps the emoji chosen in the sheet', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('form-sheet-name')),
      'Rocket',
    );
    await tester.tap(find.text('Emoji'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('account-emoji-🚀')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    final created = store.categories.firstWhere((c) => c.name == 'Rocket');
    expect(store.categoryEmoji[created.id], '🚀');
    expect(CategoryEmoji.of(created.id), '🚀');
    // The new tile is on the last page; page there to see its emoji.
    await tester.fling(
      find.byType(PageView).first,
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('🚀'), findsOneWidget);
    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.categoryEmoji[created.id], '🚀');
    expect(tester.takeException(), isNull);
  });

  testWidgets('renaming a legacy category keeps its original colour', (
    tester,
  ) async {
    final store = await freshStore();
    final original = store.categoryOf('food').color;
    await pumpAdd(tester, store);
    await enterEdit(tester);
    await tester.tap(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Meals');
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(store.categoryOf('food').name, 'Meals');
    expect(store.categoryOf('food').color, original);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the tile badge uses the existing category delete flow', (
    tester,
  ) async {
    final store = await freshStore();
    await store.addTransaction(
      type: 'expense',
      amount: 8,
      categoryId: 'food',
      date: DateTime.now(),
      mode: 'cash',
      accountId: 'acct_cash',
      ledgerId: kPersonalLedgerId,
    );
    await pumpAdd(tester, store);
    await enterEdit(tester);
    await tester.tap(find.byKey(const Key('category-remove-food')));
    await tester.pumpAndSettle();

    expect(store.categories.any((c) => c.id == 'food'), isFalse);
    expect(store.transactions.single.categoryId, 'other');
    expect(find.byType(FormSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge hold pages forward and drops the tile in the new slot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await fill(store, 10);
    final extra = await store.addCategory('Extra', type: 'expense');
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final pager = tester.getRect(find.byType(PageView).first);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('category-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(Offset(pager.right - 12, pager.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    // No edge glow or chevron — the dots are the only page cue.
    expect(find.byKey(const Key('category-drag-edge-right')), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView).first).controller!.page,
      1,
    );
    await gesture.up();
    await tester.pumpAndSettle();

    final order = store.categoriesOf('expense').map((c) => c.id).toList();
    expect(order.indexOf('food'), greaterThanOrEqualTo(10));
    expect(order, contains(extra));
    expect(tester.takeException(), isNull);
  });

  testWidgets('plain swipe in edit mode pages the grid', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await fill(store, 11);
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final pager = find.byType(PageView).first;
    await tester.fling(pager, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(pager).controller!.page,
      1,
    );
    expect(find.byKey(const Key('category-dot-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tile label has no text decoration and no edge glow', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    await enterEdit(tester);
    final label = find.text('Food & Drinks');
    expect(label, findsOneWidget);
    expect(
      tester.widget<Text>(label).style?.decoration,
      TextDecoration.none,
    );
    expect(find.byKey(const Key('category-drag-edge-left')), findsNothing);
    expect(find.byKey(const Key('category-drag-edge-right')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag within a page persists and survives restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('category-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    // Both the dimmed source and the overlay copy stay undecorated.
    for (final label in find.text('Health').evaluate()) {
      expect((label.widget as Text).style?.decoration, TextDecoration.none);
    }
    await gesture.moveTo(
      tester.getCenter(find.byKey(const ValueKey('category-travel'))),
    );
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(store.categoriesOf('expense')[0].id, 'travel');
    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.categoriesOf('expense')[0].id, 'travel');
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag can cross pages and come back', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await fill(store, 11);
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final pager = tester.getRect(find.byType(PageView).first);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('category-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(Offset(pager.right - 12, pager.center.dy));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView).first).controller!.page,
      1,
    );
    await gesture.moveTo(Offset(pager.left + 12, pager.center.dy));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView).first).controller!.page,
      0,
    );
    await gesture.up();
    await tester.pumpAndSettle();

    expect(store.categoriesOf('expense').length, 11);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet icon grid swipes and its dots follow', (tester) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();

    final grid = find.descendant(
      of: find.byType(FormSheet),
      matching: find.byType(PageView),
    );
    expect(grid, findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(FormSheet),
        matching: find.byType(AnimatedContainer),
      ),
      findsWidgets,
    );
    await tester.fling(grid, const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(grid).controller!.page, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('right edge of a full last page adds and removes a page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await fill(store, 10);
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final pager = tester.getRect(find.byType(PageView).first);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('category-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(Offset(pager.right - 12, pager.center.dy));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView).first).controller!.page,
      1,
    );
    await gesture.up();
    await tester.pumpAndSettle();

    expect(store.categoriesOf('expense').last.id, 'food');
    // The empty page is gone after the drop.
    expect(
      tester.widget<PageView>(find.byType(PageView).first).controller!.page,
      0,
    );
    expect(tester.takeException(), isNull);
  });
}
