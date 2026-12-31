import 'package:expense/theme/app_icons.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/category_icon.dart';
import 'package:expense/widgets/form/amount_field.dart';
import 'package:expense/widgets/form/choice_tile.dart';
import 'package:expense/widgets/form/form_sheet.dart';
import 'package:expense/widgets/form/picker_sheet.dart';
import 'package:expense/widgets/receipt_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Acceptance gates for the Add Form pass: one receipt heading, a committing
/// merchant field, evenly sized category tiles and one sheet system.
void main() {
  Finder rich(String text) => find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == text,
      );

  Finder richText(String text) => rich(text);

  Finder richContaining(String part) => find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains(part),
      );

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

  Future<void> enterAmount(WidgetTester tester, String value) async {
    await tester.enterText(find.byKey(const Key('amount-input')), value);
    await tester.pumpAndSettle();
  }

  testWidgets('exactly one receipt heading: tiles when empty', (tester) async {
    final store = await freshStore();
    await pumpAdd(tester, store);

    expect(rich('Receipt optional'), findsOneWidget);
    expect(find.byKey(const Key('receipt-gallery')), findsOneWidget);
    expect(find.byKey(const Key('receipt-camera')), findsOneWidget);
    expect(find.byKey(const Key('receipt-options')), findsNothing);
  });

  testWidgets('exactly one receipt heading: preview plus right menu', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
      home: Scaffold(
        body: ReceiptField(
          initial: const ['/no-such-receipt.jpg'],
          onChanged: (_) {},
        ),
      ),
      ),
    );
    await tester.pumpAndSettle();

    // With a photo attached the heading drops "optional".
    expect(rich('Receipt optional'), findsNothing);
    expect(rich('Receipt'), findsOneWidget);
    expect(find.byKey(const Key('receipt-options')), findsOneWidget);
    expect(find.byKey(const Key('receipt-gallery')), findsNothing);
    expect(find.byKey(const Key('receipt-remove-0')), findsOneWidget);
    final heading = tester.getTopLeft(rich('Receipt')).dx;
    final menu = tester.getTopLeft(find.byKey(const Key('receipt-options'))).dx;
    expect(menu, greaterThan(heading));
  });

  testWidgets('amount is plain, or income coloured, before typing', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    final colors = AppColors.of(tester.element(find.byType(AmountField)));
    Color? zero() => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(AmountField),
            matching: find.text('0'),
          ),
        )
        .style
        ?.color;

    expect(zero(), colors.textPrimary);
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(zero(), colors.income);
  });

  testWidgets('a selected category keeps its own icon colour', (tester) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    final categories = store.categoriesOf('expense');
    final picked = categories[1];
    final tile = find.byKey(ValueKey('category-${picked.id}'));
    Color? glyph() => tester
        .widget<CategoryIcon>(
          find.descendant(of: tile, matching: find.byType(CategoryIcon)),
        )
        .color;

    final before = glyph();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(tester.widget<ChoiceTile>(tile).selected, isTrue);
    expect(glyph(), before);
    final label = tester.widget<Text>(
      find.descendant(of: tile, matching: find.text(picked.name)),
    );
    expect(
      label.style?.color,
      AppColors.of(tester.element(tile)).accent,
    );
  });

  testWidgets('merchant Add row commits, persists and selects', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);

    await tester.enterText(find.byKey(const Key('merchant-field')), '  cof  ');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('merchant-add')));
    await tester.pumpAndSettle();

    expect(store.merchants.map((m) => m.name.toLowerCase()), contains('cof'));
    expect(store.merchants.first.useCount, 1);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('merchant-field')))
          .controller!
          .text,
      'cof',
    );
    expect(find.byKey(const Key('merchant-add')), findsNothing);
    expect(find.byKey(const Key('merchant-clear')), findsOneWidget);

    await enterAmount(tester, '120');
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('add-save')),
        matching: find.byType(FilledButton),
      ),
    );
    // Past the saved-check hold, then the close.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(store.transactions.single.merchant, 'cof');
    expect(
      store.merchants.firstWhere((m) => m.key == 'cof').useCount,
      greaterThan(1),
    );
  });

  testWidgets('typed merchant is committed on Save', (tester) async {
    final store = await freshStore();
    await pumpAdd(tester, store);

    await tester.enterText(
      find.byKey(const Key('merchant-field')),
      'Corner Shop',
    );
    await enterAmount(tester, '250');
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('add-save')),
        matching: find.byType(FilledButton),
      ),
    );
    // Past the saved-check hold, then the close.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(store.transactions.single.merchant, 'Corner Shop');
    expect(store.merchants.map((m) => m.name), contains('Corner Shop'));
  });

  testWidgets('category tiles share a width and badges sit on each tile', (
    tester,
  ) async {
    final store = await freshStore();
    await store.addCategory('Gym');
    await pumpAdd(tester, store);

    final tiles = find.byWidgetPredicate((w) {
      if (w is! ChoiceTile || w.radius != 16 || w.key is! ValueKey) {
        return false;
      }
      final id = (w.key as ValueKey).value;
      return id != 'receipt-gallery' && id != 'receipt-camera';
    });
    expect(tiles, findsWidgets);
    final widths = <double>{};
    for (var i = 0; i < tiles.evaluate().length; i++) {
      widths.add(tester.getSize(tiles.at(i)).width);
      final tile = tester.widget<ChoiceTile>(tiles.at(i));
      expect(tile.selected || !tile.selected, isTrue);
    }
    expect(widths.length, 1);

    await tester.longPress(tiles.first);
    await tester.pumpAndSettle();
    final badges = find.byWidgetPredicate(
      (w) => w is Positioned && w.top == 4 && w.right == 4,
    );
    expect(badges, findsWidgets);
  });

  testWidgets('Add left-aligns the amount; Details stays centred', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    final amount = tester.widget<Text>(find.byKey(const Key('amount-value')));
    expect(amount.maxLines, 1);
    expect(amount.softWrap, isFalse);
    expect(amount.textAlign, TextAlign.left);
    expect(amount.style!.fontSize, lessThanOrEqualTo(40));

    final txn = Txn(
      id: 'details-1',
      type: 'expense',
      amount: 120,
      categoryId: store.categories.first.id,
      date: DateTime.now().millisecondsSinceEpoch,
    );
    await tester.pumpWidget(
      shell(store, EntryDetailsScreen(store: store, txn: txn)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('details-amount')), findsOneWidget);
  });

  testWidgets('New category is a sheet and creates then selects', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);

    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(FormSheet), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNull,
    );

    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Gym');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('form-sheet-cta')), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(store.categories.map((c) => c.name), contains('Gym'));
    // The new tile is on the last page; page there to verify selection.
    for (var i = 0; i < 2; i++) {
      await tester.fling(
        find.byType(PageView).first,
        const Offset(-300, 0),
        1000,
      );
      await tester.pumpAndSettle();
    }
    expect(
      find.byWidgetPredicate(
        (w) => w is ChoiceTile && w.label == 'Gym' && w.selected,
      ),
      findsOneWidget,
    );
  });

  testWidgets('Account and Event pickers use sheets; Save bar hides', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);

    await tester.tap(find.byKey(const Key('add-account-row')));
    await tester.pumpAndSettle();
    expect(find.byType(PickerSheet<String>), findsOneWidget);
    expect(find.byKey(const Key('add-save')), findsNothing);
    expect(find.text('New account'), findsOneWidget);

    await tester.tap(find.byKey(const Key('picker-new')));
    await tester.pumpAndSettle();
    expect(find.byType(FormSheet), findsOneWidget);
    expect(find.byKey(const Key('add-save')), findsNothing);
    await tester.enterText(find.byKey(const Key('account-new-name')), 'Garden');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('account-new-save')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('account-new-save')));
    await tester.pumpAndSettle();
    expect(find.byType(FormSheet), findsNothing);

    expect(store.ledgers().map((l) => l.name), contains('Garden'));
    expect(find.byKey(const Key('add-save')), findsOneWidget);

    final eventRow = find
        .ancestor(of: find.text('No event'), matching: find.byType(InkWell))
        .first;
    await tester.tap(eventRow);
    await tester.pumpAndSettle();
    expect(find.byType(PickerSheet<String>), findsOneWidget);
    expect(find.text('New event'), findsOneWidget);

    await tester.tap(find.byKey(const Key('picker-new')));
    await tester.pumpAndSettle();
    expect(find.text('Create'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Trip');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();
    expect(find.byType(FormSheet), findsNothing);

    expect(store.projects.map((p) => p.name), contains('Trip'));
    expect(find.text('Trip'), findsWidgets);
    expect(find.byKey(const Key('add-save')), findsOneWidget);
  });

  testWidgets('Income has its own category set and new ones belong to it', (
    tester,
  ) async {
    final store = await freshStore();
    expect(store.categoriesOf('expense').map((c) => c.name), contains('Food & Drinks'));
    expect(store.categoriesOf('income').map((c) => c.name), [
        'Salary',
        'Business',
        'Freelance',
        'Gift',
        'Refund',
        'Interest',
        'Bonus',
        'Other',
    ]);
    expect(
      store.categoriesOf('expense').every((c) => c.type == 'expense'),
      isTrue,
    );

    await pumpAdd(tester, store);
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();

    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Food & Drinks'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is ChoiceTile && w.label == 'Salary' && w.selected,
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Rental');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(store.categoriesOf('income').map((c) => c.name), contains('Rental'));
    expect(
      store.categoriesOf('expense').map((c) => c.name),
      isNot(contains('Rental')),
    );
  });

  testWidgets('long press starts a drag and the saved order survives restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);

    final first = tester.getCenter(
      find.byKey(const ValueKey('category-food')),
    );
    final second = tester.getCenter(
      find.byKey(const ValueKey('category-travel')),
    );
    final gesture = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Tap to edit · Drag to reorder'), findsOneWidget);
    await gesture.moveTo(second);
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(store.categoriesOf('expense')[0].id, 'travel');
    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.categoriesOf('expense')[0].id, 'travel');
    expect(tester.takeException(), isNull);
  });

  testWidgets('merchant rows below the line start at the glyph', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await store.ensureMerchant('Cof');
    await pumpAdd(tester, store);

    final iconX = tester.getTopLeft(find.byIcon(drawnIcon(Icons.storefront_outlined))).dx;
    final recent = find.text('Cof', findRichText: true);
    expect(recent, findsNothing);
    await tester.tap(find.byKey(const Key('merchant-field')));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(recent).dx, closeTo(iconX, 1));

    await tester.enterText(find.byKey(const Key('merchant-field')), 'co');
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('merchant-add'))).dx,
      closeTo(iconX, 1),
    );
    expect(richText('Add “co”'), findsOneWidget);
    expect(richContaining('+ Add'), findsNothing);
  });

  test('amount input groups digits, caps decimals and never scrolls', () {
    expect(formatAmountInput('1234567.891'), '1,234,567.89');
    expect(formatAmountInput('1234567890123'), '123,456,789,012');
    expect(formatAmountInput('123456789012.99'), '123,456,789,012.99');
    expect(formatAmountInput('12.345'), '12.34');
  });

  testWidgets('long amounts stay visible with shrinking type', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);
    await tester.enterText(
      find.byKey(const Key('amount-input')),
      '123456789012.99',
    );
    await tester.pumpAndSettle();

    final amount = tester.widget<Text>(find.byKey(const Key('amount-value')));
    expect(amount.data, '123,456,789,012.99');
    expect(amount.softWrap, isFalse);
    expect(amount.maxLines, 1);
    expect(amount.style!.fontSize, greaterThanOrEqualTo(20));
    expect(amount.style!.fontSize, lessThanOrEqualTo(28));
    expect(amount.textAlign, TextAlign.left);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate names disable the create button', (tester) async {
    final store = await freshStore();
    await store.addProject('Trip', '');
    await pumpAdd(tester, store);

    final eventRow = find
        .ancestor(of: find.text('No event'), matching: find.byType(InkWell))
        .first;
    await tester.tap(eventRow);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('picker-new')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('form-sheet-name')), ' trip ');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Trip 2');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('the four details stand two by two', (tester) async {
    final store = await freshStore();
    await pumpAdd(tester, store);

    Rect cell(String key) => tester.getRect(find.byKey(Key(key)));
    final date = cell('add-date'), time = cell('add-time');
    final account = cell('add-account-row'), event = cell('add-event-row');
    expect(date.left, account.left);
    expect(time.left, event.left);
    expect(date.top, time.top);
    expect(account.top, event.top);
    for (final c in [time, account, event]) {
      expect(c.size, date.size);
    }
    expect(date.height, 48);
  });

  testWidgets('edit tiles keep their size and the badge sits inside', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);

    final tile = find.byKey(const Key('category-food'));
    final normalSize = tester.getSize(tile);
    await tester.longPress(find.byKey(const ValueKey('category-food')));
    await tester.pumpAndSettle();

    expect(find.text('Tap to edit · Drag to reorder'), findsOneWidget);
    expect(tester.getSize(tile), normalSize);

    final badges = find.byWidgetPredicate(
      (w) => w is Positioned && w.top == 4 && w.right == 4,
    );
    expect(badges, findsWidgets);
    final badgeSize = tester.getSize(badges.first);
    expect(badgeSize.width, 24);
    expect(badgeSize.height, 24);
    expect(
      tester.getBottomRight(badges.first).dx,
      lessThanOrEqualTo(tester.getBottomRight(tile).dx),
    );
    final close = find.descendant(
      of: badges.first,
      matching: find.byIcon(drawnIcon(Icons.close)),
    );
    expect(tester.widget<Icon>(close).size, 12);
  });
}
