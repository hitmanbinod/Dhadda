import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// History scrolls like every other tab (one scroll under the shared
/// collapsing bar). Its search row slides under the bar and becomes the bar's
/// search icon; the filter pills stay pinned under the bar exactly like
/// Insights pins its pills. The summary and entries scroll beneath them.
void main() {
  testWidgets('search folds into the bar icon; pills stay pinned', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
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
    final search = find.byKey(const Key('history-search'));
    // The visible field, 48dp high.
    final field = find.byKey(const Key('history-search-field'));
    final searchIcon = find.byKey(const Key('history-search-icon'));
    final bar = find.byKey(CollapsingTopBar.surfaceKey);
    final restFilters = tester.getRect(filters);
    // At rest the search row sits right under the one-row 56dp bar, the
    // pills under it, and the bar shows Export instead of search.
    expect(tester.getRect(bar).height, 56);
    expect(
      tester.getRect(field).top - tester.getRect(bar).bottom,
      closeTo(0, 0.5),
    );
    // The 4dp that scroll away; the pinned strip's own 8dp gap is inside the
    // strip.
    expect(restFilters.top, closeTo(tester.getRect(field).bottom + 4, 0.5));
    expect(find.byTooltip('Export CSV').hitTestable(), findsOneWidget);
    expect(searchIcon, findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
    await tester.pumpAndSettle();

    // Scrolled: the bar is as tall as before, the search row has slid under
    // it and handed over to the bar's search icon, and the pills are pinned
    // right under the bar at full height.
    expect(tester.getRect(bar).height, 56);
    final pinned = tester.getRect(filters);
    expect(pinned.top, closeTo(56, 0.5));
    expect(pinned.height, closeTo(restFilters.height, 0.5));
    expect(search.hitTestable(), findsNothing);
    expect(searchIcon.hitTestable(), findsOneWidget);
    expect(find.byTooltip('Export CSV').hitTestable(), findsNothing);
    expect(find.text('Entry 29'), findsNothing);

    // A drag that stops halfway through the search row settles to an end.
    final ctrl = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    ctrl.jumpTo(0);
    await tester.pump();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -20));
    await tester.pumpAndSettle();
    expect(ctrl.offset, anyOf(0, DesignTokens.searchHeight + 4));

    // The search icon brings the full search row back, focused.
    ctrl.jumpTo(400);
    await tester.pumpAndSettle();
    await tester.tap(searchIcon);
    await tester.pumpAndSettle();
    expect(ctrl.offset, 0);
    expect(tester.getRect(filters), restFilters);
    expect(tester.widget<TextField>(search).focusNode!.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    // Dismissing the keyboard leaves the field focused; the icon must still
    // bring the keyboard back.
    tester.testTextInput.hide();
    ctrl.jumpTo(400);
    await tester.pumpAndSettle();
    await tester.tap(searchIcon);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });
}
