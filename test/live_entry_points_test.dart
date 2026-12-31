// After the Phase 6 dead-code removal: category create/edit/delete and event
// create/edit must still be reachable from live screens.
//  - category create: Add screen, "New" in the Category header
//  - category edit/delete: Add screen, long-press -> Edit mode -> tap a tile
//  - event create: Add screen, Event row -> PickerSheet -> "New event"
//  - event edit: History event card menu -> Edit
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    final project = await store.addProject('Weekend trip', 'Hills');
    await store.addTransaction(
      type: 'expense',
      amount: 450,
      categoryId: 'food',
      date: DateTime(now.year, now.month, now.day - 1, 12),
      note: 'Lunch',
      mode: 'cash',
      projectId: project,
    );
    return store;
  }

  Widget host(ExpenseStore store, Widget child) =>
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Scaffold(body: child),
        ),
      );

  testWidgets('category create, edit and delete are reachable from Add', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await seeded();
    await tester.pumpWidget(host(store, AddScreen(onSaved: () {})));
    await tester.pumpAndSettle();

    // Create: the "New" button in the Category header opens the sheet.
    expect(find.byKey(const Key('add-new-category')), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-new-category')));
    await tester.pumpAndSettle();
    expect(find.text('New category'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Edit + delete: long-press enters Edit mode; tapping opens the sheet and
    // the tile's badge deletes.
    await tester.longPress(find.byKey(const ValueKey('category-travel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('category-travel')));
    await tester.pumpAndSettle();
    expect(find.text('Edit category'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('category-remove-travel')));
    await tester.pumpAndSettle();
    expect(
      store.categories.any((c) => c.id == 'travel'),
      isFalse,
      reason: 'The badge removes the category',
    );
    expect(find.text('Edit category'), findsNothing);
  });

  testWidgets('event create is reachable from Add', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await seeded();
    await tester.pumpWidget(host(store, AddScreen(onSaved: () {})));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('add-event-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-event-row')));
    await tester.pumpAndSettle();
    expect(find.text('Weekend trip'), findsOneWidget);
    expect(find.text('New event'), findsOneWidget);
    await tester.tap(find.text('New event'));
    await tester.pumpAndSettle();
    expect(find.text('Event name'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('event edit is reachable from the History event card', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = await seeded();
    await tester.pumpWidget(host(store, const HistoryScreen()));
    await tester.pumpAndSettle();

    await tester.longPress(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('event-title-'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit event'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
