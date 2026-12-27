import 'package:expense/screens/edit_home_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/lan_store_adapter.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/half_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home's "By category" card can draw the Insights half ring instead of the
/// bar. The choice sits under Categories in Edit home.
void main() {
  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    for (final (amount, category) in [(500.0, 'food'), (300.0, 'travel')]) {
      await store.addTransaction(
        type: 'expense',
        amount: amount,
        categoryId: category,
        date: DateTime(now.year, now.month, 1),
        note: '',
        mode: 'cash',
      );
    }
    return store;
  }

  Widget app(ExpenseStore store, Widget screen) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: screen),
        ),
      );

  void tall(WidgetTester tester, [double width = 420]) {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
  }

  testWidgets('Home draws the half ring until the bar is chosen', (
    tester,
  ) async {
    tall(tester);
    final store = await readyStore();
    await tester.pumpWidget(app(store, HomeScreen(onAdd: () {})));
    await tester.pumpAndSettle();
    expect(find.byType(HalfRing), findsOneWidget);

    await store.setHomeRing(false);
    await tester.pumpAndSettle();
    expect(find.byType(HalfRing), findsNothing);

    await store.setHomeRing(true);
    await tester.pumpAndSettle();
    expect(find.text('This month'), findsOneWidget);

    // A row picks its slice, and the middle of the ring names it.
    await tester.tap(find.byKey(const Key('home-cat-food')));
    await tester.pumpAndSettle();
    expect(tester.widget<HalfRing>(find.byType(HalfRing)).selected, 'food');
    expect(find.text('63% of spending'), findsOneWidget);
  });

  testWidgets('Edit home holds the choice; Reset and Undo follow it', (
    tester,
  ) async {
    tall(tester);
    final store = await readyStore();
    await tester.pumpWidget(app(store, const EditHomeScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bar'));
    await tester.pumpAndSettle();
    expect(store.homeRing, isFalse);
    final reloaded = ExpenseStore();
    await reloaded.load();
    expect(reloaded.homeRing, isFalse, reason: 'a choice is kept');

    await tester.tap(find.byKey(const Key('edit-home-reset')));
    await tester.pumpAndSettle();
    expect(store.homeRing, isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.homeRing, isFalse);

    // Nothing to choose while the section is off.
    await tester.tap(find.byKey(const Key('edit-home-switch-categories')));
    await tester.pumpAndSettle();
    expect(find.text('Half ring'), findsNothing);
  });

  test('a phone that saved the old default moves to the ring once', () async {
    final store = await readyStore();
    await store.setHomeRing(false);
    final prefs = await SharedPreferences.getInstance();
    // As versions before 1.13.0 wrote it: "bar", chosen or not.
    var found = 0;
    for (final key in prefs.getKeys()) {
      final raw = prefs.get(key);
      if (raw is! String || !raw.contains('"home_ring_v1":true')) continue;
      found++;
      await prefs.setString(key, raw.replaceAll(',"home_ring_v1":true', ''));
    }
    expect(found, 1);
    final moved = ExpenseStore();
    await moved.load();
    expect(moved.homeRing, isTrue);
    await moved.setHomeRing(false);
    final after = ExpenseStore();
    await after.load();
    expect(after.homeRing, isFalse);
  });

  testWidgets('the card and the choice fit a 320dp screen with large text', (
    tester,
  ) async {
    tall(tester, 320);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = await readyStore();
    await store.setHomeRing(true);
    await tester.pumpWidget(app(store, HomeScreen(onAdd: () {})));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The test font is far wider than Roboto, so the list's "Always on" row
    // needs a gentler size here.
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await tester.pumpWidget(app(store, const EditHomeScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Half ring'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the computer page reads the choice and can change it', () async {
    final store = await readyStore();
    store.deviceId = 'phone';
    final data = ExpenseLanDataStore(store);
    Object? sent() =>
        (data.rows().firstWhere(
              (r) => r['t'] == 'settings' && r['id'] == 'homeChart',
            )['data']
            as Map)['value'];
    expect(sent(), 'ring');
    await data.applyRows([
      {
        't': 'settings',
        'id': 'homeChart',
        'ua': DateTime.now().millisecondsSinceEpoch + 50000,
        'device_id': 'web',
        'd': 0,
        'data': {'value': 'bar'},
      },
    ]);
    expect(store.homeRing, isFalse);
    expect(sent(), 'bar');
  });
}
