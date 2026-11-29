import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/category_palette.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Edit-category sheet and cross-page drag acceptance gates.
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
      tester.getCenter(find.byKey(const Key('drag-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Drag to reorder'), findsOneWidget);
  }

  testWidgets('edit sheet prefills, blocks duplicates and saves key + name', (
    tester,
  ) async {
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
    expect(find.byKey(const Key('form-sheet-delete')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('form-sheet-name')))
          .controller!
          .text,
      'Food',
    );
    for (final key in kCategoryColorKeys) {
      expect(find.byKey(Key('category-color-$key')), findsOneWidget);
    }

    // Case-insensitive duplicate of another category keeps Save disabled.
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'TRAVEL');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Food 2');
    await tester.tap(find.byKey(const Key('category-color-blue')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(store.categoryOf('food').name, 'Food 2');
    expect(store.categoryColorKeys['food'], 'blue');
    expect(store.categoryOf('food').colorValue, CategoryPalette.light[3]);
    expect(store.transactions.single.categoryId, 'food');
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
    expect(store.categoryColorKeys.containsKey('food'), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet Delete uses the existing category delete flow', (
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
    await tester.tap(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-sheet-delete')));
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
    final extra =
        await store.addCategory('Extra', type: 'expense');
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final pager = tester.getRect(find.byType(PageView).first);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('drag-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(Offset(pager.right - 12, pager.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('category-drag-edge-right')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PageView>(find.byType(PageView).first).controller!.page,
      1,
    );
    await gesture.up();
    await tester.pumpAndSettle();

    final order = store.categoriesOf('expense').map((c) => c.id).toList();
    expect(order.indexOf('food'), greaterThanOrEqualTo(8));
    expect(order, contains(extra));
    expect(tester.takeException(), isNull);
  });

  testWidgets('right edge of a full last page adds and removes a page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    expect(store.categoriesOf('expense').length, 8);
    await pumpAdd(tester, store);
    await enterEdit(tester);

    final pager = tester.getRect(find.byType(PageView).first);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('drag-food'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(Offset(pager.right - 12, pager.center.dy));
    await tester.pump(const Duration(milliseconds: 600));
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
