import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/category_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setCurrency('NPR');
    return store;
  }

  Category seed(ExpenseStore store, String id) =>
      store.categories.firstWhere((c) => c.id == id);

  test('no two income seeds draw the same glyph', () async {
    final store = await freshStore();
    final drawn = [
      for (final c in defaultIncomeCategories()) categoryGlyph(c).icon,
    ];
    expect(drawn.toSet(), hasLength(drawn.length));
    expect(
      categoryGlyph(seed(store, 'income_gift')).icon,
      Icons.card_giftcard_outlined,
    );
    expect(
      categoryGlyph(seed(store, 'income_bonus')).icon,
      Icons.emoji_events_outlined,
    );
  });

  test('Salary follows the display currency; a picked icon does not', () async {
    final store = await freshStore();
    final salary = seed(store, 'income_salary');
    expect(categoryGlyph(salary).symbol, 'रू');

    const material = {
      'INR': Icons.currency_rupee,
      'USD': Icons.attach_money,
      'EUR': Icons.euro,
      'GBP': Icons.currency_pound,
      'AUD': Icons.attach_money,
      'JPY': Icons.currency_yen,
    };
    for (final entry in material.entries) {
      await store.setCurrency(entry.key);
      expect(categoryGlyph(salary), (icon: entry.value, symbol: null));
    }
    await store.setCurrency('AED');
    expect(categoryGlyph(salary).symbol, 'AED');

    await store.updateCategory('income_salary', icon: Icons.savings.codePoint);
    expect(categoryGlyph(seed(store, 'income_salary')).symbol, isNull);
    await store.setCurrency('NPR');
  });

  testWidgets('saving an untouched edit sheet keeps the stored icons', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await freshStore();
    await store.ensureIncomeCategories();
    await store.setCurrency('USD');
    final stored = {
      for (final id in ['income_salary', 'income_gift', 'income_bonus'])
        id: seed(store, id).icon,
    };
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: Scaffold(body: AddScreen(onSaved: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();

    // Long press enters edit mode; a tap then opens the sheet.
    final hold = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('category-income_salary'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await hold.up();
    await tester.pumpAndSettle();

    for (final id in stored.keys) {
      await tester.tap(find.byKey(ValueKey('category-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('form-sheet-cta')));
      await tester.pumpAndSettle();
      expect(seed(store, id).icon, stored[id], reason: id);
    }
    await store.setCurrency('NPR');
  });
}
