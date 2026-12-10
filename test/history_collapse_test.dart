import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// History scrolls like every other tab (one scroll under the shared
/// collapsing bar), and its search + filter pills stay pinned under the bar
/// exactly like Insights pins its tabs and pills. The summary and entries
/// scroll beneath them.
void main() {
  testWidgets('search + filters stay pinned while the entries scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    // This audit is about the top search block; one-handed placement is
    // covered separately in one_handed_test.dart.
    await store.setOneHanded(false);
    // The default History date pillar is "This month", so entries must be
    // dated in the current month to build a scrollable list.
    final now = DateTime.now();
    for (var i = 0; i < 30; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 10.0 + i,
        categoryId: 'food',
        date: DateTime(now.year, now.month, i + 1),
        note: 'Entry $i',
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: const Scaffold(body: HistoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final filters = find.byKey(const Key('history-filter-bar'));
    final bar = find.byKey(CollapsingTopBar.surfaceKey);
    final restFilters = tester.getRect(filters);
    // At rest the filters sit directly under the expanded 156dp bar.
    expect(restFilters.top, closeTo(tester.getRect(bar).bottom, 0.5));
    expect(tester.getRect(bar).height, 156);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    // Scrolled: the bar has collapsed to 56dp and the filters are pinned
    // right under it, full height and still tappable.
    expect(tester.getRect(bar).height, 56);
    final pinned = tester.getRect(filters);
    expect(pinned.top, closeTo(56, 0.5));
    expect(pinned.height, closeTo(restFilters.height, 0.5));
    expect(
      find.byKey(const Key('history-search')).hitTestable(),
      findsOneWidget,
    );
    // The entries scrolled under the pinned filters.
    expect(find.text('Entry 29'), findsNothing);

    // Scrolling back restores the resting layout.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 800));
    await tester.pumpAndSettle();
    expect(tester.getRect(filters), restFilters);
  });
}
