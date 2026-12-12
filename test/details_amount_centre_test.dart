import 'package:expense/models.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The details hero: the symbol and the number are one centred unit, the
/// symbol as large as the digits, on the same baseline.
void main() {
  Future<ExpenseStore> store(String currency) async {
    SharedPreferences.setMockInitialValues({});
    final s = ExpenseStore();
    await s.load();
    await s.setCurrency(currency);
    return s;
  }

  const widths = [360.0, 393.0];
  const amounts = {
    '85': 85.0,
    '900': 900.0,
    '123450.5': 123450.5,
    'long': 98765432109876.5,
  };

  for (final width in widths) {
    for (final type in ['expense', 'income']) {
      for (final currency in ['NPR', 'AUD']) {
        testWidgets('amount is centred: $type $currency at $width', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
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
                  home: EntryDetailsScreen(store: s, txn: txn),
                ),
              ),
            );
            await tester.pumpAndSettle();

            final sym = find.text(symbol).first;
            final digits = find.byWidgetPredicate(
              (w) =>
                  w is Text &&
                  w.data != null &&
                  w.data != symbol &&
                  RegExp(r'^\d+(\.\d+)?$').hasMatch(w.data!),
            );
            expect(digits, findsOneWidget, reason: e.key);
            final visible = tester
                .getRect(sym)
                .expandToInclude(tester.getRect(digits));
            expect(
              visible.center.dx,
              closeTo(width / 2, 1.0),
              reason: '${e.key}: symbol and number centred on the screen',
            );
            final symStyle = tester.widget<Text>(sym).style!;
            final numStyle = tester.widget<Text>(digits).style!;
            expect(symStyle.fontSize, numStyle.fontSize);
            expect(symStyle.fontWeight, numStyle.fontWeight);
            expect(symStyle.color, numStyle.color);
            // Same baseline: the boxes share a bottom edge for one style.
            expect(
              tester.getRect(sym).bottom,
              closeTo(tester.getRect(digits).bottom, 0.5),
            );
          }
        });
      }
    }
  }
}
