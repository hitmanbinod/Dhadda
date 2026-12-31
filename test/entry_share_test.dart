import 'package:expense/models.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Entry details: Share sends one plain line, and nothing says "Soon".
void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Txn txn({
    String note = '',
    String? merchant,
    String ledger = kPersonalLedgerId,
  }) => Txn(
    id: 't1',
    type: 'expense',
    amount: 450,
    categoryId: 'food',
    date: DateTime(2026, 12, 14, 12).millisecondsSinceEpoch,
    note: note,
    merchant: merchant,
    mode: 'cash',
    ledgerId: ledger,
  );

  test('share line: note, amount, category, date, payment', () async {
    final store = await freshStore();
    final text = entryShareText(store, txn(note: 'Lunch'));
    final parts = text.split(', ');
    expect(parts.first, 'Lunch');
    expect(parts[1], contains('450'));
    expect(parts[2], store.categoryOf('food').name);
    expect(parts.last, store.accountName('cash'));
    expect(text, isNot(contains('Soon')));
  });

  test('share line falls back to the merchant, then to none', () async {
    final store = await freshStore();
    expect(
      entryShareText(store, txn(merchant: 'Bhat-Bhateni')),
      startsWith('Bhat-Bhateni, '),
    );
    expect(
      entryShareText(store, txn()),
      startsWith(store.currencySymbol),
    );
  });

  test('account name only appears when it is not the default', () async {
    final store = await freshStore();
    final id = await store.addLedger('Shop');
    final text = entryShareText(store, txn(ledger: id));
    expect(text.endsWith(', Shop'), isTrue);
    expect(
      entryShareText(store, txn()).contains('Shop'),
      isFalse,
    );
  });

  testWidgets('the menu offers Share and no Split expense / Soon', (
    tester,
  ) async {
    final store = await freshStore();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: EntryDetailsScreen(
            store: store,
            txn: txn(note: 'Lunch'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The shared page bar: 48dp targets, the last icon on the 20dp page edge
    // (its target ends 8dp in), actions edge to edge.
    final screenW =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final more = tester.getRect(find.byKey(const Key('entry-details-more')));
    final edit = tester.getRect(find.byKey(const Key('entry-details-edit')));
    expect(more.size, const Size(48, 48));
    expect(more.right, screenW - TopBarTokens.iconEdge);
    expect(edit.right, more.left);
    await tester.tap(find.byKey(const Key('entry-details-more')));
    await tester.pumpAndSettle();
    expect(find.text('Share'), findsOneWidget);
    expect(find.text('Delete transaction'), findsOneWidget);
    expect(find.text('Split expense'), findsNothing);
    expect(find.text('Soon'), findsNothing);
  });
}
