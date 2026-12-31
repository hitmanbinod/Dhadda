// A bill's own icon or emoji: choosing it in the sheet, where it shows, and
// going back to the category's icon.
import 'package:expense/theme/app_icons.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/widgets/bill_tile.dart';
import 'package:expense/widgets/category_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'plan_support.dart';

Finder _key(String key) => find.byKey(Key(key));

/// Inside the tile of a bill shown in a list or on its page.
Finder _onTile(Finder matching) =>
    find.descendant(of: find.byType(BillTile), matching: matching);

/// Inside the sheet's preview tile.
Finder _onPreview(Finder matching) =>
    find.descendant(of: _key('form-preview-tile'), matching: matching);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _emoji(WidgetTester tester, String emoji) async {
  await _tap(tester, find.text('Emoji'));
  final cell = find.byKey(ValueKey('account-emoji-$emoji'));
  // The second page holds the emoji past the first ten.
  if (cell.evaluate().isEmpty) {
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
  }
  await _tap(tester, cell);
}

/// Plan > Bills with one bill due today, its sheet opened from the bill page.
Future<ExpenseStore> _editing(WidgetTester tester) async {
  final store = await planStore(tester);
  await addBill(tester, store, 'Internet', '2026-12-15');
  await tester.pumpWidget(planApp(store));
  await settle(tester);
  await _tap(tester, find.text('Internet'));
  await _tap(tester, _key('bill-edit'));
  return store;
}

Future<void> _save(WidgetTester tester) async {
  await _tap(tester, _key('bill-save'));
  await settle(tester);
}

void main() {
  testWidgets('a new bill keeps the icon chosen, and its row shows it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final store = await planStore(tester);
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    await _tap(tester, find.text('Add bill').last);

    final tile = _key('bill-icon');
    expect(tester.getSize(tile).shortestSide, greaterThanOrEqualTo(48));
    expect(
      tester.getSemantics(tile),
      isSemantics(label: 'Choose icon', isButton: true, hasTapAction: true),
    );
    expect(
      tester.getTopLeft(tile).dx,
      lessThan(tester.getTopLeft(_key('bill-name')).dx),
    );
    await tester.enterText(_key('bill-name'), 'Internet');
    await tester.enterText(_key('amount-input'), '1500');
    await tester.pump();

    await _tap(tester, tile);
    expect(find.text('Choose icon'), findsOneWidget);
    expect(_key('bill-icon-category'), findsOneWidget);
    await _tap(tester, _key('bill-icon-wifi'));
    await _tap(tester, _key('bill-icon-done'));
    expect(_onPreview(find.byIcon(renderIcon(Icons.wifi))), findsOneWidget);
    await _save(tester);

    final bill = store.bills.single;
    expect((bill.iconType, bill.iconValue), ('icon', 'wifi'));
    expect(_onTile(find.byIcon(renderIcon(Icons.wifi))), findsOneWidget);
    handle.dispose();
  });

  testWidgets('every bill icon and emoji can be picked', (tester) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-15');
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    await _tap(tester, find.text('Internet'));
    await _tap(tester, _key('bill-edit'));
    await _tap(tester, _key('bill-icon'));

    // Every icon at once: no pages to swipe.
    expect(find.byType(PageView), findsNothing);
    for (final key in kBillIconKeys) {
      expect(_key('bill-icon-$key'), findsOneWidget, reason: key);
    }
    expect({
      for (final k in kBillIconKeys) accountIconDataForKey(k),
    }, isNot(contains(null)));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an emoji persists and shows on the page and the row', (
    tester,
  ) async {
    final store = await _editing(tester);
    await _tap(tester, _key('bill-icon'));
    await _emoji(tester, '📺');
    await _tap(tester, _key('bill-icon-done'));
    expect(_onPreview(find.text('📺')), findsOneWidget);
    await _save(tester);

    final bill = store.bills.single;
    expect((bill.iconType, bill.iconValue), ('emoji', '📺'));
    // The bill page's head, then the list behind it.
    expect(_onTile(find.text('📺')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(_onTile(find.text('📺')), findsOneWidget);

    final again = ExpenseStore();
    await tester.runAsync(again.load);
    expect(again.bills.single, bill);
  });

  testWidgets('the first cell goes back to the category icon', (tester) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-15');
    await tester.runAsync(
      () => store.updateBill(
        store.bills.single.copyWith(iconType: 'emoji', iconValue: '📺'),
      ),
    );
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    expect(_onTile(find.text('📺')), findsOneWidget);

    await _tap(tester, find.text('Internet'));
    await _tap(tester, _key('bill-edit'));
    await _tap(tester, _key('bill-icon'));
    // Opens on the tab of what is chosen.
    expect(find.byKey(const ValueKey('account-emoji-📺')), findsOneWidget);
    await _tap(tester, find.text('Icons'));
    await _tap(tester, _key('bill-icon-category'));
    await _tap(tester, _key('bill-icon-done'));
    await _save(tester);

    final bill = store.bills.single;
    expect((bill.iconType, bill.iconValue), ('', ''));
    expect(_onTile(find.byType(CategoryIcon)), findsOneWidget);
    expect(_onTile(find.text('📺')), findsNothing);
  });

  testWidgets('Cancel and a look at the other tab change nothing', (
    tester,
  ) async {
    final store = await _editing(tester);
    await _tap(tester, _key('bill-icon'));
    await _tap(tester, _key('bill-icon-bolt'));
    await _tap(tester, find.text('Cancel').last);
    expect(_onPreview(find.byType(CategoryIcon)), findsOneWidget);

    await _tap(tester, _key('bill-icon'));
    await _tap(tester, _key('bill-icon-bolt'));
    await _tap(tester, find.text('Emoji'));
    await _tap(tester, _key('bill-icon-done'));
    await _save(tester);
    expect(store.bills.single.iconValue, 'bolt');
  });

  testWidgets('paid and finished rows keep the icon; history keeps its tick', (
    tester,
  ) async {
    final store = await planStore(tester);
    final rent = await addBill(tester, store, 'Rent', '2026-12-15');
    final once = await addBill(
      tester,
      store,
      'Repair',
      '2026-11-01',
      repeat: 'once',
    );
    for (final (id, value) in [(rent, 'home'), (once, 'build')]) {
      await tester.runAsync(
        () => store.updateBill(
          store.billById(id)!.copyWith(iconType: 'icon', iconValue: value),
        ),
      );
    }
    await tester.runAsync(
      () => store.payBill(rent, DateTime(2026, 12, 15), date: kToday),
    );
    await tester.runAsync(
      () =>
          store.payBill(once, DateTime(2026, 11, 1), date: DateTime(2026, 11)),
    );
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    await _tap(tester, _key('plan-paid'));
    await _tap(tester, _key('plan-finished'));
    // Rent: Upcoming and Paid in December. Repair: Finished.
    expect(_onTile(find.byIcon(renderIcon(Icons.home_outlined))), findsNWidgets(2));
    expect(_onTile(find.byIcon(renderIcon(Icons.build_outlined))), findsOneWidget);

    await tester.pumpWidget(
      planApp(
        store,
        home: BillScreen(billId: rent, now: () => kToday),
      ),
    );
    await settle(tester);
    expect(find.byType(BillTile), findsOneWidget);
    expect(find.byIcon(renderIcon(Icons.check)), findsOneWidget);
  });

  testWidgets('a key this version does not know draws the category icon', (
    tester,
  ) async {
    final store = await planStore(tester);
    await addBill(tester, store, 'Internet', '2026-12-15');
    await tester.runAsync(
      () => store.updateBill(
        store.bills.single.copyWith(iconType: 'icon', iconValue: 'from_later'),
      ),
    );
    await tester.pumpWidget(planApp(store));
    await settle(tester);
    expect(_onTile(find.byType(CategoryIcon)), findsOneWidget);
    // And it is left as stored.
    expect(store.bills.single.iconValue, 'from_later');
  });
}
