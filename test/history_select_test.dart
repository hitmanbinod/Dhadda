// Selecting several entries in History: entering and leaving, the bar at the
// top and bottom, the totals of the selection and the five actions with Undo.
import 'dart:io';

import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/receipts.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/floating_bottom_bar.dart';
import 'package:expense/widgets/selection_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Receipts extends ReceiptStore {
  _Receipts() : super(Directory('unused-receipts'));

  final List<String> removed = [];

  @override
  Future<void> removeEntry(String entryId) async => removed.add(entryId);
}

void main() {
  late ExpenseStore store;
  late _Receipts receipts;

  setUp(() {
    receipts = _Receipts();
    ReceiptStore.debugOverride(receipts);
  });
  tearDown(() => ReceiptStore.debugOverride(null));

  Future<String> add(
    String note,
    double amount, {
    String type = 'expense',
    String category = 'food',
    String project = '',
  }) async {
    final known = {for (final t in store.transactions) t.id};
    final now = DateTime.now();
    await store.addTransaction(
      type: type,
      amount: amount,
      categoryId: type == 'income' ? 'income_salary' : category,
      date: DateTime(now.year, now.month, now.day, 12),
      note: note,
      projectId: project,
    );
    return store.transactions.firstWhere((t) => !known.contains(t.id)).id;
  }

  Txn entry(String id) => store.transactions.firstWhere((t) => t.id == id);

  Future<void> start(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await tester.runAsync(store.load);
  }

  /// The whole shell on History.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(412, 900),
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          home: const RootShell(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-history')));
    await tester.pumpAndSettle();
  }

  Finder row(String title) => find.descendant(
    of: find.byType(HistoryScreen),
    matching: find.text(title),
  );

  Future<void> hold(WidgetTester tester, String title) async {
    await tester.longPress(row(title));
    await tester.pumpAndSettle();
  }

  Future<void> tapOn(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String title) =>
      tapOn(tester, row(title));

  Finder action(String name) => find.byKey(Key('bulk-$name'));

  Finder inTotals(String text) => find.descendant(
    of: find.byKey(const Key('history-totals-card')),
    matching: find.textContaining(text, findRichText: true),
  );

  Future<void> expireSnack(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  }

  testWidgets('tap opens details; hold selects, taps toggle, last one leaves', (
    tester,
  ) async {
    await start(tester);
    await add('Momo', 450);
    await add('Bus', 160);
    await open(tester);

    await tapRow(tester, 'Momo');
    expect(find.byType(EntryDetailsScreen), findsOneWidget);
    expect(find.textContaining('selected'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await hold(tester, 'Momo');
    expect(find.text('1 selected'), findsOneWidget);
    // No details opened over it.
    expect(find.byType(SelectionBar), findsOneWidget);
    expect(find.byType(FloatingBottomBar), findsNothing);
    expect(find.byTooltip('Export CSV'), findsNothing);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.byTooltip('Select all'), findsOneWidget);

    await tapRow(tester, 'Bus');
    expect(find.text('2 selected'), findsOneWidget);
    await hold(tester, 'Bus');
    expect(find.text('1 selected'), findsOneWidget);
    await tapRow(tester, 'Momo');
    expect(find.textContaining('selected'), findsNothing);
    expect(find.byType(FloatingBottomBar), findsOneWidget);
    expect(find.byType(SelectionBar), findsNothing);
    expect(find.byTooltip('Export CSV'), findsOneWidget);
  });

  testWidgets('a quick tap leaves no press tint behind', (tester) async {
    await start(tester);
    await add('Momo', 450);
    await add('Bus', 160);
    await open(tester);
    await hold(tester, 'Momo');
    await tapRow(tester, 'Bus');
    await tapRow(tester, 'Bus');
    await tapOn(tester, find.byTooltip('Close'));
    final tints = tester.widgetList<ColoredBox>(
      find.ancestor(of: row('Bus'), matching: find.byType(ColoredBox)),
    );
    final accent = tints.first.color.withValues(alpha: 1);
    for (final box in tints.where((b) => b.color.withValues(alpha: 1) == accent)) {
      expect(box.color.a, 0);
    }
  });

  testWidgets('event entry: hold selects; only the header opens the menu', (
    tester,
  ) async {
    await start(tester);
    final trip = await store.addProject('Pokhara trip', '');
    await add('Bus tickets', 2400, project: trip);
    await add('Lakeside dinner', 1800, project: trip);
    await open(tester);

    await hold(tester, 'Bus tickets');
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Share'), findsNothing);
    await tapRow(tester, 'Lakeside dinner');
    expect(find.text('2 selected'), findsOneWidget);

    // Under the last entry, still on the card: nothing.
    final card = tester.getRect(find.byKey(ValueKey('event-card-$trip')));
    await tester.longPressAt(Offset(card.center.dx, card.bottom - 4));
    await tester.pumpAndSettle();
    expect(find.text('Share'), findsNothing);

    // A header tap still folds, and the selection stays.
    await tapOn(tester, find.byKey(ValueKey('event-title-$trip')));
    expect(row('Bus tickets'), findsNothing);
    expect(find.text('2 selected'), findsOneWidget);

    await tester.longPress(find.byKey(ValueKey('event-title-$trip')));
    await tester.pumpAndSettle();
    expect(find.text('Share'), findsOneWidget);
  });

  testWidgets('totals follow the selection, at rest and pinned', (
    tester,
  ) async {
    await start(tester);
    await add('Pay', 45000, type: 'income');
    for (var i = 0; i < 20; i++) {
      await add('Item $i', 100.0 + i);
    }
    await open(tester);
    await hold(tester, 'Pay');
    expect(inTotals('45,000'), findsNWidgets(2));
    await tapRow(tester, 'Pay');

    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    final pinned = find.byKey(const Key('stat-date-value'));
    expect(pinned, findsOneWidget);
    await tester.longPress(find.text('Item 8'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    // Spent and Net of the one entry, no date cell slid in.
    expect(inTotals('108'), findsNWidgets(2));
    expect(inTotals('45,000'), findsNothing);
    expect(
      tester.getTopLeft(pinned).dx,
      lessThan(0),
      reason: 'the date cell is out of the strip while selecting',
    );
  });

  testWidgets('hidden amounts stay hidden in the selection totals', (
    tester,
  ) async {
    await start(tester);
    await add('Momo', 450);
    await store.setHideBalance(true);
    await open(tester);
    await hold(tester, 'Momo');
    expect(inTotals('450'), findsNothing);
    await tapOn(tester, action('delete'));
    expect(find.text('Delete 1 entry'), findsOneWidget);
    expect(find.text('You can undo this right after.'), findsOneWidget);
  });

  testWidgets('Select all takes the filtered entries, folded events too', (
    tester,
  ) async {
    await start(tester);
    final trip = await store.addProject('Pokhara trip', '');
    await add('Bus tickets', 2400, project: trip);
    await add('Momo', 450);
    await add('Pay', 45000, type: 'income');
    await open(tester);
    await tapOn(tester, find.byKey(ValueKey('event-title-$trip')));
    await tapOn(tester, find.text('Type'));
    await tapOn(tester, find.text('Expense').last);
    await hold(tester, 'Momo');
    await tapOn(tester, find.byTooltip('Select all'));
    expect(find.text('2 selected'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Unselect all'));
    expect(find.textContaining('selected'), findsNothing);
  });

  testWidgets('filtering an entry out unselects it, down to leaving', (
    tester,
  ) async {
    await start(tester);
    await add('Momo', 450);
    await add('Pay', 45000, type: 'income');
    await open(tester);
    await hold(tester, 'Momo');
    await tapRow(tester, 'Pay');
    await tapOn(tester, find.text('Type'));
    await tapOn(tester, find.text('Income').last);
    expect(find.text('1 selected'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('history-search')), 'zzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);
    expect(find.byType(SelectionBar), findsNothing);
  });

  testWidgets('Back, Escape, close and another tab leave selecting', (
    tester,
  ) async {
    await start(tester);
    await add('Momo', 450);
    await open(tester);

    await hold(tester, 'Momo');
    // A sheet on top closes first.
    await tapOn(tester, action('event'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);
    expect(find.byType(HistoryScreen), findsOneWidget);

    await hold(tester, 'Momo');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);

    await hold(tester, 'Momo');
    await tapOn(tester, find.byTooltip('Close'));
    expect(find.textContaining('selected'), findsNothing);

    await hold(tester, 'Momo');
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(find.byType(SelectionBar), findsNothing);
    expect(find.byType(FloatingBottomBar), findsOneWidget);
  });

  testWidgets('swipe to delete is off while selecting', (tester) async {
    await start(tester);
    await add('Momo', 450);
    await add('Bus', 160);
    await open(tester);
    await hold(tester, 'Momo');
    await tester.drag(row('Bus'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete'), findsNothing);
    await tapOn(tester, find.byTooltip('Close'));
    await tester.drag(row('Bus'), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete'), findsOneWidget);
  });

  testWidgets('mixed types dim Category; income dims Group; both say why', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await start(tester);
    await add('Momo', 450);
    await add('Pay', 45000, type: 'income');
    await open(tester);
    await hold(tester, 'Momo');
    await tapRow(tester, 'Pay');
    await tapOn(tester, action('category'));
    expect(
      find.text('Select expenses or income, not both'),
      findsOneWidget,
    );
    await tapOn(tester, action('group'));
    expect(find.text('Pick only expenses for a group'), findsOneWidget);
    expect(find.text('2 selected'), findsOneWidget);
    expect(
      tester.getSemantics(action('group')),
      isSemantics(
        isEnabled: false,
        hasEnabledState: true,
        hint: 'Pick only expenses for a group',
      ),
    );
    semantics.dispose();
  });

  testWidgets('Category moves the entries, and Undo puts them back', (
    tester,
  ) async {
    await start(tester);
    final a = await add('Momo', 450);
    final b = await add('Bus', 160);
    await open(tester);
    await hold(tester, 'Momo');
    await tapRow(tester, 'Bus');
    await tapOn(tester, action('category'));
    final other = store.categories.firstWhere(
      (c) => c.type == 'expense' && c.id != 'food',
    );
    await tapOn(tester, find.text(other.name).last);
    expect(entry(a).categoryId, other.id);
    expect(entry(b).categoryId, other.id);
    expect(find.text('2 entries moved to ${other.name}'), findsOneWidget);
    expect(find.textContaining('selected'), findsNothing);
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect(entry(a).categoryId, 'food');
    expect(entry(b).categoryId, 'food');
  });

  testWidgets('Account moves the entries, and Undo puts them back', (
    tester,
  ) async {
    await start(tester);
    final a = await add('Momo', 450);
    await store.addLedger('Shop');
    final before = entry(a).ledgerId;
    await open(tester);
    await hold(tester, 'Momo');
    await tapOn(tester, action('account'));
    await tapOn(tester, find.byKey(const ValueKey('picker-Shop')));
    expect(store.ledgerOf(entry(a).ledgerId).name, 'Shop');
    expect(find.text('1 entry moved to Shop'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect(entry(a).ledgerId, before);
  });

  testWidgets('Event adds and removes; an unchanged pick says nothing', (
    tester,
  ) async {
    await start(tester);
    final a = await add('Momo', 450);
    final b = await add('Bus', 160);
    final trip = await store.addProject('Pokhara trip', '');
    await open(tester);

    await hold(tester, 'Momo');
    await tapOn(tester, action('event'));
    await tapOn(tester, find.byKey(const ValueKey('picker-No event')));
    expect(find.textContaining('selected'), findsNothing);
    expect(find.byKey(const Key('undo-toast')), findsNothing);

    await hold(tester, 'Momo');
    await tapRow(tester, 'Bus');
    await tapOn(tester, action('event'));
    await tapOn(tester, find.byKey(const ValueKey('picker-Pokhara trip')));
    expect(entry(a).projectId, trip);
    expect(entry(b).projectId, trip);
    expect(find.text('2 entries added to Pokhara trip'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect(entry(a).projectId, '');

    await store.changeEntries([a], projectId: trip);
    await tester.pumpAndSettle();
    await hold(tester, 'Momo');
    await tapOn(tester, action('event'));
    await tapOn(tester, find.byKey(const ValueKey('picker-No event')));
    expect(find.text('1 entry removed from its event'), findsOneWidget);
    expect(entry(a).projectId, '');
  });

  testWidgets('Group adds, skips what is shared, and Undo removes', (
    tester,
  ) async {
    await start(tester);
    await add('Momo', 450);
    await add('Bus', 160);
    final shared = await add('Dinner', 900);
    await store.splitTransaction(shared, const [SplitPart('Ram', 400)]);
    final group = await store.addGroup('Flatmates', memberNames: ['Ram']);
    int expenses() =>
        store.groups.firstWhere((g) => g.id == group).expenses.length;
    await open(tester);

    await hold(tester, 'Momo');
    await tapRow(tester, 'Bus');
    await tapRow(tester, 'Dinner');
    await tapOn(tester, action('group'));
    expect(find.text('Add to group'), findsOneWidget);
    expect(find.text('New group'), findsOneWidget);
    await tapOn(tester, find.byKey(Key('bulk-group-$group')));
    expect(expenses(), 2);
    expect(
      find.text('2 entries added to Flatmates. 1 skipped: already shared'),
      findsOneWidget,
    );
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect(expenses(), 0);

    await hold(tester, 'Dinner');
    await tapOn(tester, action('group'));
    await tapOn(tester, find.byKey(Key('bulk-group-$group')));
    expect(find.text('Already shared, nothing added'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget);
  });

  testWidgets('a new group is used at once; cancelling adds nothing', (
    tester,
  ) async {
    await start(tester);
    await add('Momo', 450);
    await open(tester);
    await hold(tester, 'Momo');
    await tapOn(tester, action('group'));
    await tapOn(tester, find.byKey(const Key('bulk-group-new')));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(store.groups, isEmpty);
    expect(find.text('Add to group'), findsOneWidget);

    await tapOn(tester, find.byKey(const Key('bulk-group-new')));
    await tester.enterText(find.byType(TextField).last, 'Ram');
    await tester.enterText(find.byType(TextField).hitTestable().first, 'Flat');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Create group'));
    expect(store.groups.single.expenses, hasLength(1));
    expect(find.textContaining('1 entry added to'), findsOneWidget);
  });

  testWidgets('Delete asks, deletes all, Undo restores and keeps receipts', (
    tester,
  ) async {
    await start(tester);
    final a = await add('Momo', 450);
    final b = await add('Bus', 160);
    await open(tester);

    await hold(tester, 'Momo');
    await tapRow(tester, 'Bus');
    await tapOn(tester, action('delete'));
    expect(find.text('Delete 2 entries'), findsOneWidget);
    expect(
      find.textContaining('610 spent. You can undo this right after.'),
      findsOneWidget,
    );
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    expect(store.transactions, isEmpty);
    expect(find.text('2 entries deleted'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect({for (final t in store.transactions) t.id}, {a, b});
    await expireSnack(tester);
    expect(receipts.removed, isEmpty);

    await hold(tester, 'Momo');
    await tapRow(tester, 'Bus');
    await tapOn(tester, action('delete'));
    await tapOn(tester, find.widgetWithText(FilledButton, 'Delete'));
    await expireSnack(tester);
    expect(receipts.removed.toSet(), {a, b});
  });

  testWidgets('split entries ask once about their loans', (tester) async {
    await start(tester);
    final a = await add('Dinner', 900);
    await add('Bus', 160);
    await store.splitTransaction(a, const [SplitPart('Ram', 400)]);
    await open(tester);
    await hold(tester, 'Dinner');
    await tapRow(tester, 'Bus');

    await tapOn(tester, action('delete'));
    expect(find.text('Delete 2 entries'), findsOneWidget);
    expect(find.textContaining('Some were split with Ram'), findsOneWidget);
    await tapOn(tester, find.byKey(const Key('split-delete-cancel')));
    expect(find.text('2 selected'), findsOneWidget);

    await tapOn(tester, action('delete'));
    await tapOn(tester, find.byKey(const Key('split-delete-loans')));
    expect(store.transactions, isEmpty);
    expect(store.loans, isEmpty);
    await tapOn(tester, find.byKey(const Key('undo-action')));
    expect(store.loans.single.splitOf, a);
  });

  testWidgets('selecting 5,000 entries never runs the filter pass again', (
    tester,
  ) async {
    await start(tester);
    final now = DateTime.now();
    store.transactions = [
      for (var i = 0; i < 5000; i++)
        Txn(
          id: 't$i',
          type: 'expense',
          amount: 1,
          categoryId: 'food',
          note: 'N$i',
          date: DateTime(now.year, now.month, now.day, 12).millisecondsSinceEpoch,
        ),
    ];
    await open(tester);
    final passes = historyFilterPasses;
    await hold(tester, 'N0');
    await tapRow(tester, 'N1');
    await tapOn(tester, find.byTooltip('Select all'));
    expect(find.text('5000 selected'), findsOneWidget);
    await tapRow(tester, 'N1');
    expect(find.text('4999 selected'), findsOneWidget);
    expect(historyFilterPasses, passes);
  });

  for (final brightness in Brightness.values) {
    testWidgets('320dp at text scale 1.3 fits, ${brightness.name}', (
      tester,
    ) async {
      await start(tester);
      final trip = await store.addProject('Pokhara trip', '');
      await add('A very long note that has to be cut short somewhere', 123456);
      await add('Bus tickets', 2400, project: trip);
      await add('Pay', 45000, type: 'income');
      await open(
        tester,
        size: const Size(320, 640),
        brightness: brightness,
        textScale: 1.3,
      );
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await hold(tester, 'Bus tickets');
      await tapOn(tester, find.byTooltip('Select all'));
      expect(find.text('3 selected'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('wide window: a centred bar clear of the rail', (tester) async {
    await start(tester);
    await add('Momo', 450);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    await hold(tester, 'Momo');
    final bar = tester.getRect(find.byType(SelectionBar));
    expect(bar.width, 480);
    expect(bar.left, 224 + (1200 - 224 - 480) / 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home long press still opens details', (tester) async {
    await start(tester);
    await add('Momo', 450);
    // The bar is lower than the ring, so Recent is within reach.
    await store.setHomeRing(false);
    await open(tester);
    await tester.tap(find.byKey(const Key('nav-home')));
    await tester.pumpAndSettle();
    final momo = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.text('Momo'),
    );
    await tester.ensureVisible(momo);
    await tester.pumpAndSettle();
    await tester.longPress(momo);
    await tester.pumpAndSettle();
    expect(find.byType(EntryDetailsScreen), findsOneWidget);
    expect(find.byType(SelectionBar), findsNothing);
  });
}
