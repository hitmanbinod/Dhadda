// The Add page: its order, the payment method it opens on, and the shared
// pieces it is made of (payment bar, five-across grid, details card).
import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/new_group_screen.dart';
import 'package:expense/screens/split_bill_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/looks.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/bill_pay_sheets.dart';
import 'package:expense/widgets/category_picker_sheet.dart';
import 'package:expense/widgets/form/form.dart';
import 'package:expense/widgets/payment_bar.dart';
import 'package:expense/widgets/receipt_preview.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'looks_support.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<void> open(
    WidgetTester tester,
    ExpenseStore store, {
    Widget? screen,
    Size size = const Size(393, 873),
    double scale = 1,
    Brightness brightness = Brightness.dark,
  }) async {
    setSize(tester, size);
    tester.view.padding = const FakeViewPadding(top: 32, bottom: 16);
    tester.view.viewPadding = const FakeViewPadding(top: 32, bottom: 16);
    await tester.pumpWidget(
      lookApp(
        store,
        AppLook.values.first,
        brightness,
        textScale: scale,
        screen: KeyedSubtree(
          key: UniqueKey(),
          child: screen ?? AddScreen(onSaved: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Merchant rows are rich text: the typed part is bold.
  Finder name(String n) => find.text(n, findRichText: true);

  String chosen(WidgetTester tester) =>
      tester.widget<PaymentBar>(find.byType(PaymentBar)).selectedId;

  Future<void> save(WidgetTester tester, String amount) async {
    await tester.enterText(find.byKey(const Key('amount-input')), amount);
    await tester.runAsync(() async {
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed!();
      await Future<void>.delayed(const Duration(milliseconds: 80));
    });
    await tester.pumpAndSettle();
  }

  Future<ExpenseStore> reopen(WidgetTester tester) async {
    late ExpenseStore store;
    await tester.runAsync(() async {
      store = ExpenseStore();
      await store.load();
    });
    return store;
  }

  testWidgets('amount, category, note, merchant, payment, details, receipt', (
    tester,
  ) async {
    final store = await sampleStore(tester);
    await tester.runAsync(() async {
      await store.ensureMerchant('City Mart');
      await store.ensureMerchant('Green Cafe');
    });
    await open(tester, store);
    final tops = [
      for (final f in [
        find.byKey(const Key('amount-box')),
        find.text('Category'),
        find.byKey(const Key('add-note')),
        find.byKey(const Key('merchant-field')),
        find.byType(PaymentBar),
        find.byType(DetailGrid),
        find.byType(ReceiptHeading),
      ])
        tester.getTopLeft(f).dy,
    ];
    expect(tops, [...tops]..sort());
    // Everything but the receipt is above the Save bar.
    expect(
      tester.getBottomLeft(find.byType(DetailGrid)).dy,
      lessThan(tester.getTopLeft(find.byType(PinnedSaveBar)).dy),
    );
    // The recents wait until Merchant is tapped, then list below it.
    expect(name('City Mart'), findsNothing);
    await shoot(tester, kPage, 'add-dark');
    final merchant = find.byKey(const Key('merchant-field'));
    await tester.tap(merchant);
    await tester.pump();
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    final line = tester.getRect(merchant);
    for (final n in ['City Mart', 'Green Cafe']) {
      final row = tester.getRect(name(n));
      expect(row.top, greaterThanOrEqualTo(line.bottom), reason: n);
      expect(row.bottom, lessThan(873 - 290), reason: '$n above the keyboard');
    }
    await shoot(tester, kPage, 'add-recents');
    await tester.tap(name('City Mart'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(name('Green Cafe'), findsNothing);
    expect(tester.widget<TextField>(merchant).controller!.text, 'City Mart');
    expect(find.byKey(const Key('merchant-clear')), findsOneWidget);
    await open(tester, store, brightness: Brightness.light);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -400),
    );
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'add-light-end');
  });

  testWidgets('a new entry opens on the method last used for its type', (
    tester,
  ) async {
    final store = await sampleStore(tester);
    await open(tester, store);
    expect(chosen(tester), 'acct_cash');
    await tester.tap(find.byKey(const Key('add-account-acct_ewallet')));
    await tester.pumpAndSettle();
    await save(tester, '120');
    expect(store.transactions.any((t) => t.accountId == 'acct_ewallet'), true);
    expect(store.startingPayment('income').id, 'acct_cash');

    // It holds after a restart, for expenses only.
    final again = await reopen(tester);
    await open(tester, again);
    expect(chosen(tester), 'acct_ewallet');
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(chosen(tester), 'acct_cash');
    await tester.tap(find.text('Expense'));
    await tester.pumpAndSettle();
    expect(chosen(tester), 'acct_ewallet');

    // A method chosen by hand stays when the type changes.
    await tester.tap(find.byKey(const Key('add-account-acct_card')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(chosen(tester), 'acct_card');

    // Gone from the list: back to the first one.
    await tester.runAsync(() => again.archiveAccount('acct_ewallet'));
    expect(again.startingPayment('expense').id, 'acct_cash');
  });

  testWidgets('editing and paying a bill are not remembered', (tester) async {
    final store = await sampleStore(tester);
    final txn = store.transactions.firstWhere((t) => t.mode == 'bank');
    await open(
      tester,
      store,
      screen: AddScreen(onSaved: () {}, txn: txn),
    );
    expect(chosen(tester), 'acct_bank');
    await tester.tap(find.byKey(const Key('add-account-acct_card')));
    await tester.pumpAndSettle();
    await save(tester, '75');
    expect(store.startingPayment('expense').id, 'acct_cash');

    final bill = store.bills.first;
    await open(
      tester,
      store,
      screen: AddScreen(
        onSaved: () {},
        billPayment: (bill: bill, due: DateTime.now()),
      ),
    );
    expect(chosen(tester), 'acct_bank');
    await save(tester, '80');
    expect(store.startingPayment('expense').id, 'acct_cash');
  });

  testWidgets('the keyboard goes from Note to Merchant and never saves', (
    tester,
  ) async {
    final store = await sampleStore(tester);
    final before = store.transactions.length;
    await open(tester, store);
    await tester.enterText(find.byKey(const Key('amount-input')), '50');
    await tester.showKeyboard(find.byKey(const Key('add-note')));
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    final merchant = tester.widget<TextField>(
      find.byKey(const Key('merchant-field')),
    );
    expect(merchant.focusNode!.hasFocus, isTrue);
    expect(store.transactions.length, before);
  });

  testWidgets('ten categories a page, four across when space is short', (
    tester,
  ) async {
    final store = await sampleStore(tester);
    await tester.runAsync(() async {
      for (final n in ['Pets', 'Fun', 'Gym']) {
        await store.addCategory(n);
      }
    });
    final ids = [for (final c in store.categoriesOf('expense')) c.id];
    Finder tile(int i) => find.byKey(ValueKey('category-${ids[i]}'));
    int across(WidgetTester tester) {
      final top = tester.getTopLeft(tile(0)).dy;
      return [
        for (var i = 0; i < 8; i++)
          if (tester.getTopLeft(tile(i)).dy == top) i,
      ].length;
    }

    for (final (size, scale, columns) in const [
      (Size(393, 873), 1.0, 5),
      (Size(360, 780), 1.0, 5),
      (Size(320, 640), 1.0, 4),
      (Size(393, 873), 1.6, 4),
    ]) {
      await open(tester, store, size: size, scale: scale);
      expect(across(tester), columns, reason: '$size x$scale');
      expect(tester.getSize(tile(0)).height, 72);
      expect(tester.takeException(), isNull);
    }
    await open(tester, store);
    expect(tile(9), findsOneWidget);
    expect(tile(10), findsNothing);
    // Mid swipe the next page keeps its distance, and the page that leaves
    // stays until it is off the screen.
    final swipe = await tester.startGesture(tester.getCenter(tile(4)));
    await swipe.moveBy(const Offset(-20, 0));
    await swipe.moveBy(const Offset(-100, 0));
    await tester.pump();
    expect(
      tester.getRect(tile(10)).left - tester.getRect(tile(4)).right,
      40,
    );
    await swipe.moveBy(const Offset(-255, 0));
    await tester.pump();
    expect(tile(4), findsOneWidget);
    expect(tester.getRect(tile(4)).right, inInclusiveRange(0, 20));
    await swipe.up();
    await tester.pumpAndSettle();
    expect(tile(10), findsOneWidget);
  });

  testWidgets('a dragged category lands in the fifth column', (tester) async {
    final store = await sampleStore(tester);
    await open(tester, store);
    List<String> ids() => [for (final c in store.categoriesOf('expense')) c.id];
    final first = ids().first;
    final fifth = ids()[4];
    final from = tester.getCenter(find.byKey(ValueKey('category-$first')));
    final to = tester.getCenter(find.byKey(ValueKey('category-$fifth')));
    final drag = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveTo(to);
    await tester.pump();
    await drag.up();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(ids()[4], first);
  });

  testWidgets('payment names are never cut: bar, then chips', (tester) async {
    final store = await sampleStore(tester);
    await open(tester, store);
    expect(tester.getSize(find.byType(PaymentBar)).height, 48);
    Finder inBar(Type t) =>
        find.descendant(of: find.byType(PaymentBar), matching: find.byType(t));
    expect(inBar(SegmentedTabs), findsOneWidget);
    expect(inBar(Icon), findsNWidgets(4));
    for (final size in const [Size(393, 873), Size(360, 780), Size(320, 640)]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        await open(tester, store, size: size, scale: scale);
        expect(tester.takeException(), isNull, reason: '$size x$scale');
        await shoot(tester, kPage, 'add-${size.width.round()}-$scale');
      }
    }
    await tester.runAsync(() async {
      final id = await store.addAccount('Himalayan Savings', 'bank');
      await store.rememberPayment('expense', id);
    });
    await open(tester, store);
    expect(inBar(SegmentedTabs), findsNothing);
    final chip = find.widgetWithText(AppFilterChip, 'Himalayan Savings');
    // The chosen one is in view, though it is last.
    expect(tester.getTopRight(chip).dx, lessThanOrEqualTo(393));
    expect(tester.widget<AppFilterChip>(chip).active, isTrue);
    await shoot(tester, kPage, 'add-five-methods');
  });

  testWidgets('details speak their names and show near dates in words', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final store = await sampleStore(tester);
    await open(tester, store);
    expect(find.text('Today'), findsOneWidget);
    expect(find.bySemanticsLabel('Date, Today'), findsOneWidget);
    expect(find.bySemanticsLabel('Account, Personal'), findsOneWidget);
    expect(find.bySemanticsLabel('Event, No event'), findsOneWidget);
    expect(find.bySemanticsLabel('Payment method'), findsOneWidget);
    final now = DateTime.now();
    Txn on(DateTime d) => Txn(
      id: 'old',
      type: 'expense',
      amount: 5,
      categoryId: 'food',
      date: d.millisecondsSinceEpoch,
    );
    await open(
      tester,
      store,
      screen: AddScreen(
        onSaved: () {},
        txn: on(DateTime(now.year, now.month, now.day - 1, 9)),
      ),
    );
    expect(find.text('Yesterday'), findsOneWidget);
    await open(
      tester,
      store,
      screen: AddScreen(onSaved: () {}, txn: on(DateTime(2026, 3, 4, 9))),
    );
    expect(find.text('Mar 4, 2026'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the bill sheet, groups and the picker follow', (tester) async {
    final store = await sampleStore(tester);
    Future<void> sheet(Future<Object?> Function(BuildContext) show) async {
      // Closes the sheet before it.
      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        store,
        screen: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => show(context),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await sheet(
      (c) => showPaySheet(
        c,
        store,
        bill: store.bills.first,
        due: DateTime.now(),
        today: DateTime.now(),
      ),
    );
    expect(tester.getSize(find.byType(PaymentBar)).height, 48);
    expect(find.byKey(const Key('pay-account-acct_bank')), findsOneWidget);
    await shoot(tester, kPage, 'pay-sheet');
    await sheet((c) => showCategoryPicker(c, store, type: 'expense'));
    expect(find.text('Choose category'), findsOneWidget);
    final tile = find.byKey(const ValueKey('category-food'));
    expect(tester.getSize(tile).height, 72);
    await shoot(tester, kPage, 'picker');
    await tester.pumpWidget(const SizedBox());
    await open(tester, store, screen: NewGroupScreen(store: store));
    await shoot(tester, kPage, 'new-group');
    await open(tester, store, screen: SplitBillScreen(store: store));
    await shoot(tester, kPage, 'split');
    await open(tester, store);
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    await shoot(tester, kPage, 'income');
    expect(tester.takeException(), isNull);
  });
}
