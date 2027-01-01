import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Step 3 History: large title with a live count, segmented tabs, day
/// groups, flat search + quiet filter pills, and swipe-delete with Undo.
/// Editing, drill-down, CSV and events stay covered by the feature tests;
/// this file pins the redesigned surface.
void main() {
  Future<ExpenseStore> readyStore() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12);
    await store.addTransaction(
      type: 'expense',
      amount: 250,
      categoryId: 'food',
      date: today,
      note: 'Momo',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 700,
      categoryId: 'travel',
      date: today.subtract(const Duration(days: 1)),
      note: 'Bus',
      mode: 'card',
    );
    await store.addTransaction(
      type: 'income',
      amount: 2000,
      categoryId: 'other',
      date: today.subtract(const Duration(days: 2)),
      note: 'Salary',
      mode: 'bank',
    );
    return store;
  }

  Widget shell(
    ExpenseStore store, {
    Brightness brightness = Brightness.light,
    VoidCallback? onOpenSettings,
  }) {
    return ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(body: HistoryScreen(onOpenSettings: onOpenSettings)),
      ),
    );
  }

  /// Yesterday is last month on the 1st, and History opens on this month.
  Future<void> showAllTime(WidgetTester tester) async {
    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
  }

  testWidgets('large title, count, tabs, and day groups', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();

    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();
    await showAllTime(tester);
    expect(tester.takeException(), isNull);

    expect(find.text('History'), findsOneWidget);
    // The old Entries/Categories/Events tabs are gone: one list narrowed by
    // filter pills.
    expect(find.text('Category'), findsOneWidget);
    expect(find.text('Payment'), findsOneWidget);

    // Newest-first day groups: today, then yesterday, then the older day.
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Momo'), findsOneWidget);
    expect(find.text('Bus'), findsOneWidget);
    expect(find.text('Salary'), findsOneWidget);
  });

  testWidgets('type and category pills filter the day groups', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();

    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();
    await showAllTime(tester);

    // Filters are pills now: tap the pill, then pick a row from its popup.
    Future<void> pick(String pillLabel, String itemLabel) async {
      final pill = find.byWidgetPredicate(
        (w) => w is AppFilterChip && w.label == pillLabel,
      );
      // The Clear chip leads the row once a filter is on, pushing pills right.
      await tester.ensureVisible(pill);
      await tester.pumpAndSettle();
      await tester.tap(pill);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(HistoryMenuCard),
          matching: find.text(itemLabel),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pick('Type', 'Income');
    expect(find.text('Salary'), findsOneWidget);
    expect(find.text('Momo'), findsNothing);
    expect(find.text('Bus'), findsNothing);
    expect(find.text('Today'), findsNothing);

    await pick('Income', 'All types');
    expect(find.text('Momo'), findsOneWidget);

    // Category moves into a menu, but still narrows the list. The pill row
    // scrolls horizontally, so bring the chip into view first.
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(-160, 0),
    );
    await tester.pumpAndSettle();
    await pick('Category', 'Food & Drinks');
    expect(find.text('Momo'), findsOneWidget);
    expect(find.text('Bus'), findsNothing);

    await pick('Food & Drinks', 'All categories');
    expect(find.text('Momo'), findsOneWidget);
    expect(find.text('Bus'), findsOneWidget);
  });

  testWidgets('search is flat, debounced, and clearable', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();

    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();
    await showAllTime(tester);

    await tester.enterText(find.byKey(const Key('history-search')), 'momo');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Momo'), findsOneWidget);
    expect(find.text('Bus'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Momo'), findsOneWidget);
    expect(find.text('Bus'), findsOneWidget);
  });

  testWidgets('entry rows swipe-delete with Undo', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();
    final momo = store.transactions.firstWhere((t) => t.note == 'Momo');

    await tester.pumpWidget(shell(store));
    await tester.pumpAndSettle();

    final row = find.byKey(ValueKey(momo.id));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    // A real finger moves in steps; the swipe claims after 26dp sideways.
    await tester.timedDrag(
      row,
      const Offset(-300, 0),
      const Duration(milliseconds: 300),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(store.transactions.any((t) => t.id == momo.id), isFalse);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.transactions.any((t) => t.id == momo.id), isTrue);
  });

  testWidgets(
    'category pill narrows the list and event cards keep their menu',
    (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final store = await readyStore();
      final trek = await store.addProject('Trek', 'Annapurna');
      await store.addTransaction(
        type: 'expense',
        amount: 900,
        categoryId: 'travel',
        date: DateTime.now(),
        note: 'Jeep',
        projectId: trek,
      );

      await tester.pumpWidget(shell(store));
      await tester.pumpAndSettle();
      await showAllTime(tester);

      expect(find.text('Momo'), findsOneWidget);
      expect(find.text('Bus'), findsOneWidget);
      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Jeep'), findsOneWidget);

      // The Categories tab is gone: the pill narrows the same day list.
      final category = find.byWidgetPredicate(
        (w) => w is AppFilterChip && w.label == 'Category',
      );
      await tester.ensureVisible(category);
      await tester.pumpAndSettle();
      await tester.tap(category);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(HistoryMenuCard),
          matching: find.text('Travel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bus'), findsOneWidget);
      expect(find.text('Jeep'), findsOneWidget);
      expect(find.text('Momo'), findsNothing);
      expect(find.text('Salary'), findsNothing);

      final travel = find.byWidgetPredicate(
        (w) => w is AppFilterChip && w.label == 'Travel',
      );
      await tester.ensureVisible(travel);
      await tester.pumpAndSettle();
      await tester.tap(travel);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(HistoryMenuCard),
          matching: find.text('All categories'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Momo'), findsOneWidget);

      // Events live in day groups now, with the same Edit/Share/Delete menu.
      expect(find.text('Trek'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      await tester.longPress(find.text('Trek'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Share'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    },
  );

  testWidgets('top bar has Export CSV and avatar, but no sync or calendar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();

    await tester.pumpWidget(shell(store, onOpenSettings: () {}));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Sync'), findsNothing);
    // The old bar action is gone; the date pill owns date selection.
    expect(find.byTooltip('Jump to date'), findsNothing);
    expect(find.text('This month'), findsOneWidget);
    expect(find.byTooltip('Export CSV'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('history lays out at phone and desktop widths in both themes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await readyStore();

    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [const Size(360, 740), const Size(1280, 800)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(shell(store, brightness: brightness));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$size ${brightness.name}',
        );
      }
    }
  });
}
