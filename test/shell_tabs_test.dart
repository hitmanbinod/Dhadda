// The shell builds only the open tab on the first frame, warms the others one
// per frame, builds a tab opened early at once, keeps every tab built, and
// does not rebuild hidden tabs on a tab hop.
import 'package:expense/main.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> boot(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    // The PIN check is a real async call; the tabs show once it is done.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
  }

  Finder tab<T>() => find.byType(T, skipOffstage: false);

  testWidgets('first frame builds only Home; the rest warm up one per frame', (
    tester,
  ) async {
    await boot(tester);
    expect(tab<HomeScreen>(), findsOneWidget);
    expect(tab<HistoryScreen>(), findsNothing);
    expect(tab<InsightsScreen>(), findsNothing);
    expect(tab<LentScreen>(), findsNothing);

    int count() => [
      tab<HistoryScreen>(),
      tab<InsightsScreen>(),
      tab<LentScreen>(),
    ].where((f) => f.evaluate().isNotEmpty).length;
    final seen = <int>[];
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      seen.add(count());
    }
    // Home's entrance (450 ms) has the thread to itself.
    expect(seen.take(26), everyElement(0), reason: '$seen');
    // Never more than one new tab per frame, and all of them in the end.
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i] - seen[i - 1], lessThanOrEqualTo(1), reason: '$seen');
    }
    expect(seen.last, 3, reason: '$seen');
  });

  testWidgets('a tab tapped before warm-up is built at once and kept', (
    tester,
  ) async {
    await boot(tester);
    await tester.tap(find.byKey(const Key('nav-ledger')));
    await tester.pump();
    expect(tab<LentScreen>(), findsOneWidget);
    await tester.pumpAndSettle();
    expect(tab<HistoryScreen>(), findsOneWidget);
    expect(tab<InsightsScreen>(), findsOneWidget);
    // Insights' cards come in one after another, on timers.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a tab hop does not rebuild the hidden tabs', (tester) async {
    await boot(tester);
    await tester.pumpAndSettle();
    final rebuilt = <String>{};
    debugOnRebuildDirtyWidget = (element, _) =>
        rebuilt.add('${element.widget.runtimeType}');
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await tester.tap(find.byKey(const Key('nav-history')));
    await tester.pumpAndSettle();
    debugOnRebuildDirtyWidget = null;
    expect(rebuilt, contains('RootShell'));
    for (final name in const ['HomeScreen', 'InsightsScreen', 'LentScreen']) {
      expect(rebuilt, isNot(contains(name)), reason: '$rebuilt');
    }
  });
}
