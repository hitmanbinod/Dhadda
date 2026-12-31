import 'package:expense/main.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/welcome_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/version.dart';
import 'package:expense/whats_new.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// First run: Welcome on a fresh install, never on an upgrade; What's new once
/// after an update, never on a fresh install.
void main() {
  setUp(() {
    ExpenseStore.firstRunInTests = true;
    // A version that has notes, whatever kAppVersion is during development.
    appVersionOverride = '1.8.0';
  });
  tearDown(() {
    ExpenseStore.firstRunInTests = false;
    appVersionOverride = null;
  });

  Future<ExpenseStore> loadStore(WidgetTester tester) async {
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    return store;
  }

  Future<void> boot(WidgetTester tester, ExpenseStore store) async {
    tester.view.physicalSize = const Size(412, 900);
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
    // The PIN check is a real async call; the tabs show once it is done.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  /// Every word in the app's font, not Flutter's fallback for text whose
  /// style was made above the page's Scaffold.
  void expectAppFont(WidgetTester tester) {
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      expect(
        text.text.style?.fontFamily,
        isNot('monospace'),
        reason: text.text.toPlainText(),
      );
    }
  }

  test('versionIsBefore compares numbers, not text', () {
    expect(versionIsBefore('', '1.8.0'), isTrue);
    expect(versionIsBefore('1.7.0', '1.8.0'), isTrue);
    expect(versionIsBefore('1.9.0', '1.10.0'), isTrue);
    expect(versionIsBefore('1.8.0', '1.8.0'), isFalse);
    expect(versionIsBefore('1.8.1', '1.8.0'), isFalse);
  });

  testWidgets('a fresh install sees Welcome, Start ends it, no What\'s new', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = await loadStore(tester);
    await boot(tester, store);

    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.text('Welcome to Dhadda'), findsOneWidget);
    expect(find.text('Your spending, kept on this phone.'), findsOneWidget);
    expect(find.text('Restore a backup'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expectAppFont(tester);

    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text("What's new in 1.8"), findsNothing);
    expect(store.onboarded, isTrue);
    expect(store.lastSeenVersion, '1.8.0');

    // A restart: still no Welcome, still no What's new.
    final again = await loadStore(tester);
    expect(again.needsWelcome, isFalse);
    expect(again.lastSeenVersion, '1.8.0');
  });

  testWidgets('Welcome choices reach the store', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = await loadStore(tester);
    await boot(tester, store);

    await tester.ensureVisible(find.text('BS'));
    await tester.pump();
    await tester.tap(find.text('BS'));
    await tester.pump();
    expect(store.calendarSystem, 'bs');
    await tester.tap(find.text('AD'));
    await tester.pump();
    expect(store.calendarSystem, 'ad');
  });

  testWidgets('an upgrade with entries skips Welcome and sees What\'s new once',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    // An existing 1.7.0 install: entries, and no first-run settings at all.
    final old = ExpenseStore();
    await tester.runAsync(old.load);
    await tester.runAsync(
      () => old.addTransaction(
        type: 'expense',
        amount: 90,
        categoryId: 'food',
        date: DateTime.now(),
      ),
    );
    expect(old.onboarded, isFalse);

    final store = await loadStore(tester);
    expect(store.needsWelcome, isFalse);
    expect(store.onboarded, isTrue);
    await boot(tester, store);

    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text("What's new in 1.8"), findsOneWidget);
    expect(find.text('Share an entry'), findsOneWidget);
    expectAppFont(tester);

    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.8"), findsNothing);
    expect(store.lastSeenVersion, '1.8.0');

    // Next launch: not again.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    final again = await loadStore(tester);
    expect(again.lastSeenVersion, '1.8.0', reason: 'persisted');
    await boot(tester, again);
    expect(find.text("What's new in 1.8"), findsNothing);
  });
}
