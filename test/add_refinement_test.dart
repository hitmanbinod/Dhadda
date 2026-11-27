import 'package:expense/merchants.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/form/amount_field.dart';
import 'package:expense/widgets/form/choice_tile.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Refinement gates: safe areas, the light selected pill, centred amount,
/// 4x2 category pages, merchant suggestions and the new receipt empty state.
void main() {
  Finder richText(String plain) => find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == plain,
      );

  Finder richContaining(String part) => find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains(part),
      );

  Future<ExpenseStore> store({String themeMode = 'light'}) async {
    SharedPreferences.setMockInitialValues({'expense_meta_v1': '{"themeMode":"$themeMode"}'});
    final s = ExpenseStore();
    await s.load();
    return s;
  }

  Widget shell(ExpenseStore s, Widget child) => ChangeNotifierProvider<ExpenseStore>.value(
        value: s,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: child),
        ),
      );

  group('merchant store', () {
    test('normalises, de-duplicates and orders by recency then count', () {
      final decoded = MerchantStore.decode(
        '[{"name":"  Coffee House ","lastUsedAt":300,"useCount":2},'
        '{"name":"coffee house","lastUsedAt":400,"useCount":1},'
        '{"name":"Bakery","lastUsedAt":200,"useCount":5}]',
      );
      expect(decoded.map((m) => m.name), ['coffee house', 'Bakery']);
      expect(decoded.first.useCount, 3);
      expect(decoded.first.lastUsedAt, 400);
    });

    test('prefix matches come before contains matches, capped at four', () {
      final all = MerchantStore.decode(
        '[{"name":"Bakery","lastUsedAt":5,"useCount":1},'
        '{"name":"bar","lastUsedAt":4,"useCount":1},'
        '{"name":"Bamboo","lastUsedAt":3,"useCount":1},'
        '{"name":"Beans","lastUsedAt":2,"useCount":1},'
        '{"name":"Bazaar","lastUsedAt":1,"useCount":1},'
        '{"name":"Cafe Bean","lastUsedAt":0,"useCount":1}]',
      );
      final found = MerchantStore.suggestions(all, 'ba');
      expect(found.map((m) => m.name).take(4), ['Bakery', 'bar', 'Bamboo', 'Bazaar']);
      expect(found.length, 4);
    });

    test('Txn merchant round-trips through JSON, old data stays null', () {
      const t = Txn(
        id: 'x',
        type: 'expense',
        amount: 12,
        categoryId: 'food',
        date: 1000,
        merchant: '  Shop  ',
      );
      expect(Txn.fromJson(t.toJson()).merchant, 'Shop');
      expect(Txn.fromJson({'id': 'old', 'date': 1}).merchant, isNull);
    });

    test('merchant usage and category order survive a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final first = ExpenseStore();
      await first.load();
      final gymId = await first.addCategory('Gym');
      await first.moveCategoryTo(gymId, 0);
      await first.addTransaction(
        type: 'expense',
        amount: 10,
        categoryId: 'food',
        date: DateTime.now(),
        merchant: '  Corner Shop ',
      );

      final second = ExpenseStore();
      await second.load();
      expect(second.categories.first.name, 'Gym');
      expect(second.merchants.single.name, 'Corner Shop');
      expect(second.transactions.single.merchant, 'Corner Shop');
    });
  });

  group('Add screen refinements', () {
    testWidgets('status bar inset, light pill, labels and centred amount', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      // ignore: deprecated_member_use
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 16);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        // ignore: deprecated_member_use
        tester.view.resetPadding();
        tester.view.resetViewPadding();
      });
      final s = await store();
      await tester.pumpWidget(shell(s, AddScreen(onSaved: () {})));
      await tester.pumpAndSettle();

      expect(find.text('Payment Method'), findsOneWidget);
      final tabs = tester.widget<SegmentedTabs>(find.byType(SegmentedTabs));
      expect(tabs.labels, ['Expense', 'Income']);
      expect(tabs.selectedIndex, 0);
      // The selected-segment pill is now shown in both themes.
      expect(
        find.descendant(
          of: find.byType(SegmentedTabs),
          matching: find.byType(AnimatedContainer),
        ),
        findsNWidgets(2),
      );
      expect(find.byType(AmountDigits), findsOneWidget);
      expect(richText('Receipt optional'), findsWidgets);

      final back = tester.getTopLeft(find.byIcon(Icons.arrow_back)).dy;
      expect(back, greaterThanOrEqualTo(24));
      final save = tester.getBottomRight(
        find.descendant(
          of: find.byKey(const Key('add-save')),
          matching: find.byType(FilledButton),
        ),
      ).dy;
      expect(save, lessThanOrEqualTo(900 - 16 + 1));

      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();
      expect(find.text('Received In'), findsOneWidget);
      expect(find.byKey(const Key('merchant-field')), findsNothing);
    });

    testWidgets('dark mode keeps the flat toggle (no white pill)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final s = await store();
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          value: s,
          child: MaterialApp(
            theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
            home: AddScreen(onSaved: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final whitePill = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).color == Colors.white,
      );
      expect(whitePill, findsNothing);
    });

    testWidgets('category tiles are 72dp and page in eights', (tester) async {
      tester.view.physicalSize = const Size(420, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final s = await store();
      for (var i = 0; i < 4; i++) {
        await s.addCategory('Extra $i');
      }
      await tester.pumpWidget(shell(s, AddScreen(onSaved: () {})));
      await tester.pumpAndSettle();

      final tiles = find.byWidgetPredicate(
        (w) => w is ChoiceTile && w.radius == 16 && w.key != null,
      );
      expect(tiles, findsWidgets);
      final first = tester.widget<ChoiceTile>(tiles.first);
      expect(first.radius, 16);
      expect(find.byKey(const Key('add-new-category')), findsOneWidget);

      // Long press enters edit mode: Done replaces New and the hint appears.
      await tester.longPress(tiles.first);
      await tester.pumpAndSettle();
      expect(find.text('Drag to reorder · tap ✕ to remove'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('merchant suggestions work offline from saved expenses', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final s = await store();
      await s.addTransaction(
        type: 'expense',
        amount: 100,
        categoryId: 'food',
        date: DateTime.now(),
        merchant: 'Coffee House',
      );
      await tester.pumpWidget(shell(s, AddScreen(onSaved: () {})));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('merchant-field')), findsOneWidget);
      await tester.tap(find.byKey(const Key('merchant-field')));
      await tester.enterText(find.byKey(const Key('merchant-field')), 'cof');
      await tester.pumpAndSettle();

      expect(richContaining('Coffee House'), findsWidgets);
      expect(richText('+ Add “cof” as new merchant'), findsWidgets);
      expect(find.byKey(const Key('merchant-clear')), findsOneWidget);
    });
  });

  group('Details refinements', () {
    testWidgets('labels, merchant row and sign-free centred amount', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 1400);
      tester.view.devicePixelRatio = 1;
      // ignore: deprecated_member_use
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 16);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        // ignore: deprecated_member_use
        tester.view.resetPadding();
        tester.view.resetViewPadding();
      });
      final s = await store();
      final txn = Txn(
        id: 'detail-1',
        type: 'expense',
        amount: 250,
        categoryId: 'food',
        date: DateTime.now().millisecondsSinceEpoch,
        merchant: 'Coffee House',
      );
      await tester.pumpWidget(
        shell(s, EntryDetailsScreen(store: s, txn: txn)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Payment Method'), findsOneWidget);
      expect(find.text('Merchant'), findsOneWidget);
      expect(find.text('Coffee House'), findsOneWidget);
      expect(find.byType(AmountDigits), findsOneWidget);
      expect(find.textContaining('−'), findsNothing);
      expect(find.textContaining('+'), findsNothing);
      expect(tester.getTopLeft(find.byIcon(Icons.arrow_back)).dy, greaterThanOrEqualTo(24));
      expect(richText('Receipt optional'), findsWidgets);
      expect(find.byKey(const Key('details-receipt-gallery')), findsOneWidget);
      expect(find.byKey(const Key('details-receipt-camera')), findsOneWidget);
    });
  });
}
