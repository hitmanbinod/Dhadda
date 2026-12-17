import 'package:expense/app_dates.dart';
import 'package:expense/format.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// History's totals card pins under the pills and morphs into
/// [date | Spent | Income] for the day whose header has scrolled up to it.
void main() {
  late ExpenseStore store;
  final now = DateTime.now();

  // Day d (1..14): one expense of d*100 + 5 and one income of d.
  double spentOf(int d) => d * 100.0 + 5;
  double incomeOf(int d) => d.toDouble();

  DateTime dayAt(int d) {
    final start = appCalendar.periodOf(now).start;
    return DateTime(start.year, start.month, start.day + d - 1);
  }

  Future<void> pump(WidgetTester tester, {bool bs = false}) async {
    tester.view.physicalSize = const Size(400, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    store = ExpenseStore();
    await store.load();
    if (bs) await store.setCalendarSystem('bs');
    for (var d = 1; d <= 14; d++) {
      final date = dayAt(d);
      await store.addTransaction(
        type: 'expense',
        amount: spentOf(d),
        categoryId: 'food',
        date: date,
        note: 'Spend $d',
      );
      await store.addTransaction(
        type: 'income',
        amount: incomeOf(d),
        categoryId: 'salary',
        date: date,
        note: 'Earn $d',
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
  }

  final card = find.byKey(const Key('history-totals-card'));
  final dateValue = find.byKey(const Key('stat-date-value'));
  final net = find.text('Net');

  double offset(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .pixels;

  Future<void> scrollDown(WidgetTester tester) async {
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
  }

  String dateText(WidgetTester tester) => tester
      .widget<RichText>(
        find.descendant(of: dateValue, matching: find.byType(RichText)).first,
      )
      .text
      .toPlainText();

  testWidgets('at rest: totals of the range, Net shown, no date', (
    tester,
  ) async {
    await pump(tester);
    final rect = tester.getRect(card);
    expect(tester.getRect(net).right, lessThan(rect.right));
    expect(tester.getRect(dateValue).right, lessThanOrEqualTo(rect.left));
    // Nothing is hidden at rest.
    for (final f
        in find
            .byWidgetPredicate(
              (w) =>
                  w is AnimatedOpacity &&
                  w.key.toString().contains('history-day-total-fade'),
            )
            .evaluate()) {
      expect((f.widget as AnimatedOpacity).opacity, 1);
    }
  });

  testWidgets('scrolled: card shows the day in view, Net is gone', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await scrollDown(tester);

    final rect = tester.getRect(card);
    // Date cell is the first slot; Net slid past the right edge.
    expect(
      tester.getRect(dateValue).center.dx,
      lessThan(rect.left + rect.width / 3),
    );
    expect(tester.getRect(net).left, greaterThanOrEqualTo(rect.right - 0.5));

    // The date is a real day of the data and the figures are that day's.
    final shown = dateText(tester);
    final day = List.generate(
      14,
      (i) => i + 1,
    ).firstWhere((d) => appDayMonth(dayAt(d)) == shown);
    final date = dayAt(day);
    final label = tester.getSemantics(card).label;
    expect(label, contains('spent ${money(spentOf(day))}'));
    expect(label, contains('income ${money(incomeOf(day))}'));
    expect(label, contains('Double tap to go to the top.'));

    // Only that day's header total is hidden.
    var hidden = 0;
    var shownTotals = 0;
    for (final e
        in find
            .byWidgetPredicate(
              (w) =>
                  w is AnimatedOpacity &&
                  w.key.toString().contains('history-day-total-fade'),
            )
            .evaluate()) {
      final w = e.widget as AnimatedOpacity;
      if (w.key.toString().contains('$date')) {
        expect(w.opacity, 0);
        hidden++;
      } else {
        expect(w.opacity, 1);
        shownTotals++;
      }
    }
    expect(hidden, 1);
    expect(shownTotals, greaterThan(0));
    handle.dispose();
  });

  testWidgets('tapping the pinned card goes back to the top', (tester) async {
    await pump(tester);
    await scrollDown(tester);
    expect(offset(tester), greaterThan(300));
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(offset(tester), 0);
    final rect = tester.getRect(card);
    expect(tester.getRect(net).right, lessThan(rect.right));
    expect(tester.getRect(dateValue).right, lessThanOrEqualTo(rect.left));
  });

  testWidgets('hidden amounts: figures masked, date still shows', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await store.setHideBalance(true);
    await tester.pumpAndSettle();
    await scrollDown(tester);
    expect(dateText(tester), isNotEmpty);
    final label = tester.getSemantics(card).label;
    expect(label, contains(hiddenMoney()));
    expect(label, isNot(contains(money(spentOf(14)))));
    handle.dispose();
  });

  testWidgets('BS mode: the date uses the BS day and month', (tester) async {
    addTearDown(() => setAppCalendar('ad'));
    await pump(tester, bs: true);
    await scrollDown(tester);
    final shown = dateText(tester);
    final expected = [for (var d = 1; d <= 14; d++) appDayMonth(dayAt(d))];
    expect(expected, contains(shown));
    expect(
      shown,
      isNot(
        matches(
          RegExp(r'^\d+ (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)$'),
        ),
      ),
    );
  });

  testWidgets('reduced motion: end states appear at once', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pump(tester);
    await scrollDown(tester);
    final rect = tester.getRect(card);
    expect(tester.getRect(net).left, greaterThanOrEqualTo(rect.right - 0.5));
  });
}
