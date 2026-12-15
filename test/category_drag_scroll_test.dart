import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Category drag on a phone-sized Add screen that has been scrolled: the tile
/// under the finger is the one that moves, and it lands where it is dropped.
void main() {
  Future<ExpenseStore> freshStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    return store;
  }

  Future<void> pumpScrolledAdd(WidgetTester tester, ExpenseStore store) async {
    tester.view.physicalSize = const Size(400, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: AddScreen(onSaved: () {})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Scroll the form the way a thumb does before reaching the grid.
    await tester.drag(
      find.byType(Scrollable).first,
      const Offset(0, -160),
    );
    await tester.pumpAndSettle();
  }

  Future<void> dragTile(WidgetTester tester, String from, String to) async {
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('category-$from'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(
      tester.getCenter(find.byKey(ValueKey('category-$to'))),
    );
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('after scrolling, the pressed tile is the one that moves', (
    tester,
  ) async {
    final store = await freshStore();
    final before = [for (final c in store.categoriesOf('expense')) c.id];
    await pumpScrolledAdd(tester, store);
    final from = before[5];
    final to = before[0];
    await dragTile(tester, from, to);
    final after = [for (final c in store.categoriesOf('expense')) c.id];
    expect(after.first, from);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the dropped order never flicks back to the old order', (
    tester,
  ) async {
    final store = await freshStore();
    final before = [for (final c in store.categoriesOf('expense')) c.id];
    await pumpScrolledAdd(tester, store);
    final from = before[5];
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('category-$from'))),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(
      tester.getCenter(find.byKey(ValueKey('category-${before[0]}'))),
    );
    await tester.pumpAndSettle();
    final held = tester.getTopLeft(find.byKey(ValueKey('category-$from')));
    await gesture.up();
    // Every frame of the drop: the tile heads for its new slot and never
    // returns to where it started.
    final start = tester.getTopLeft(find.byKey(ValueKey('category-${before[0]}')));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final now = tester.getTopLeft(find.byKey(ValueKey('category-$from')));
      expect((now - held).distance, lessThan(4),
          reason: 'frame $i: dropped tile jumped from $held to $now');
    }
    await tester.pumpAndSettle();
    expect(start, isNotNull);
    expect(tester.takeException(), isNull);
  });
}
