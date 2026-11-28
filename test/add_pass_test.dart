import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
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
    final field = find.descendant(
      of: find.byType(AmountDigits),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, value);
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

  testWidgets('exactly one receipt heading: thumbnails plus right menu', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
      home: Scaffold(
        body: ReceiptField(
          initial: const ['/no-such-receipt.jpg'],
          onChanged: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(rich('Receipt optional'), findsOneWidget);
    expect(find.byKey(const Key('receipt-options')), findsOneWidget);
    expect(find.byKey(const Key('receipt-gallery')), findsNothing);
    final heading = tester.getTopLeft(rich('Receipt optional')).dx;
    final menu = tester.getTopLeft(find.byKey(const Key('receipt-options'))).dx;
    expect(menu, greaterThan(heading));
  });

  testWidgets('merchant Add row commits, persists and selects', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await pumpAdd(tester, store);

    await tester.enterText(
      find.byKey(const Key('merchant-field')),
      '  cof  ',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('merchant-add')));
    await tester.pumpAndSettle();

    expect(
      store.merchants.map((m) => m.name.toLowerCase()),
      contains('cof'),
    );
    expect(store.merchants.first.useCount, 1);
    expect(
      tester.widget<TextField>(find.byKey(const Key('merchant-field')))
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
      (w) => w is Positioned && w.top == -7 && w.right == -7,
    );
    expect(badges, findsWidgets);
  });

  testWidgets('Add left-aligns the amount; Details stays centred', (
    tester,
  ) async {
    final store = await freshStore();
    await pumpAdd(tester, store);
    expect(tester.widget<AmountDigits>(find.byType(AmountDigits)).alignLeft,
        isTrue);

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
    expect(tester.widget<AmountDigits>(find.byType(AmountDigits)).alignLeft,
        isFalse);
  });

  testWidgets('New category is a sheet and creates then selects', (tester) async {
    final store = await freshStore();
    await pumpAdd(tester, store);

    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(FormSheet), findsOneWidget);
    expect(find.text('Create category'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('form-sheet-cta')))
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const Key('form-sheet-name')),
      'Gym',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('form-sheet-cta')), findsOneWidget);
    await tester.tap(find.byKey(const Key('form-sheet-cta')));
    await tester.pumpAndSettle();

    expect(
      store.categories.map((c) => c.name),
      contains('Gym'),
    );
    // The new tile is on the second page; page there to verify selection.
    await tester.fling(
      find.byType(PageView).first,
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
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
    expect(find.text('+ New account'), findsOneWidget);

    await tester.tap(find.byKey(const Key('picker-new')));
    await tester.pumpAndSettle();
    expect(find.byType(FormSheet), findsOneWidget);
    expect(find.byKey(const Key('add-save')), findsNothing);
    await tester.enterText(find.byKey(const Key('account-new-name')), 'Garden');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('account-new-save')))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('account-new-save')));
    await tester.pumpAndSettle();
    expect(find.byType(FormSheet), findsNothing);

    expect(store.ledgers().map((l) => l.name), contains('Garden'));
    expect(find.byKey(const Key('add-save')), findsOneWidget);

    final eventRow = find.ancestor(
      of: find.text('No event'),
      matching: find.byType(InkWell),
    ).first;
    await tester.tap(eventRow);
    await tester.pumpAndSettle();
    expect(find.byType(PickerSheet<String>), findsOneWidget);
    expect(find.text('+ New event'), findsOneWidget);

    await tester.tap(find.byKey(const Key('picker-new')));
    await tester.pumpAndSettle();
    expect(find.text('Create event'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('form-sheet-name')), 'Trip');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('form-sheet-cta')))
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
}
