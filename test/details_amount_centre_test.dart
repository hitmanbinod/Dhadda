import 'package:expense/models.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense/widgets/money_text.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The details hero amount is the shared MoneyText: symbol, one space, number,
/// one style, centred on the screen, scaled down when long.
void main() {
  Future<ExpenseStore> store(String currency) async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    await s.setCurrency(currency);
    return s;
  }

  const amounts = {
    '85': 85.0,
    '900': 900.0,
    '99.5': 99.5,
    '123450.5': 123450.5,
    'long': 98765432109876.5,
  };
  const labels = {
    '85': '85',
    '900': '900',
    '99.5': '99.50',
    '123450.5': '123,450.50',
    'long': '98,765,432,109,876.50',
  };

  for (final width in [360.0, 393.0]) {
    for (final type in ['expense', 'income']) {
      for (final currency in ['NPR', 'AUD']) {
        testWidgets('amount is centred: $type $currency at $width', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final handle = tester.ensureSemantics();
          final s = await store(currency);
          final symbol = ExpenseStore.currencySymbols[currency]!;
          for (final e in amounts.entries) {
            final txn = Txn(
              id: 'd-${e.key}',
              type: type,
              amount: e.value,
              categoryId: type == 'income' ? 'other' : 'food',
              date: DateTime.now().millisecondsSinceEpoch,
            );
            await tester.pumpWidget(
              ChangeNotifierProvider<ExpenseStore>.value(
                value: s,
                child: MaterialApp(
                  theme: AppTheme.build(
                    const Color(0xFF009688),
                    Brightness.light,
                  ),
                  home: EntryDetailsScreen(
                    key: ValueKey(e.key),
                    store: s,
                    txn: txn,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final amount = find.byKey(const Key('details-amount'));
            expect(amount, findsOneWidget, reason: e.key);
            expect(
              tester.getRect(amount).center.dx,
              // The box sits right by half the symbol's overhang, so the ink
              // (which starts left of the box) is what is centred.
              closeTo(width / 2 + symbolOverhang(symbol, 48) / 2, 1.0),
              reason: '${e.key}: centred on the screen',
            );
            expect(
              find.bySemanticsLabel('$symbol ${labels[e.key]}'),
              findsOneWidget,
              reason: '${e.key}: the label reads the decimals',
            );
            final rich = tester.widget<RichText>(
              find.descendant(of: amount, matching: find.byType(RichText)),
            );
            expect(
              rich.text.toPlainText(),
              '$symbol ${labels[e.key]}',
              reason: '${e.key}: one space after the symbol',
            );
          }
          handle.dispose();
        });
      }
    }
  }
}
