import 'package:expense/main.dart';
import 'package:expense/screens/privacy_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/updates/update_controller.dart';
import 'package:expense/updates/update_download.dart';
import 'package:expense/widgets/glass_surface.dart';
import 'package:expense/widgets/notice_card.dart';
import 'package:expense/widgets/update_action.dart';
import 'package:expense/widgets/update_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'update_support.dart';

void main() {
  late FakePlatform platform;
  late UpdateController updates;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    platform = FakePlatform();
    updates = useUpdates(platform);
  });
  tearDown(() {
    appUpdates = UpdateController();
    updateCardOpen = false;
  });

  void phone(WidgetTester tester, [Size size = const Size(393, 851)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> openCard(WidgetTester tester, {double text = 1}) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF28638A), Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showUpdateCard(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<ExpenseStore> store() async {
    final s = ExpenseStore();
    await s.load();
    await s.completeOnboarding();
    return s;
  }

  testWidgets('the card says what is new and follows the download', (
    tester,
  ) async {
    platform.folder = 'folder';
    await updates.ensureSupported();
    updates.debugState = UpdateAvailable(testUpdate);
    await openCard(tester);
    expect(find.text('Software update'), findsOneWidget);
    expect(find.text('Dhadda 9.1.0 · 31 MB'), findsOneWidget);
    expect(find.text('Import a statement'), findsOneWidget);
    expect(find.text('Download now'), findsOneWidget);
    final card = find.descendant(
      of: find.byType(NoticeCard),
      matching: find.byType(Material),
    );
    expect(tester.getSize(card.first).width, 270);

    updates.debugState = UpdateDownloading(testUpdate, 12400000);
    await tester.pump();
    expect(find.text('Downloading · 12 of 31 MB'), findsOneWidget);
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Cancel download'), findsOneWidget);
    updates.debugState = UpdateDownloading(testUpdate, testUpdate.size);
    await tester.pump();
    expect(find.text('Checking the download'), findsOneWidget);
    updates.debugState = UpdateFailed(testUpdate, UpdateProblem.offline);
    await tester.pump();
    expect(
      find.text('Couldn’t download. Check your internet.'),
      findsOneWidget,
    );
    updates.debugState = UpdateReady(testUpdate);
    await tester.pump();
    expect(find.text('Dhadda 9.1.0 is ready to install.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('update-install')));
    await tester.pumpAndSettle();
    expect(platform.installed.single, 'folder/dhadda-9.1.0.apk');
  });

  testWidgets('the card is the same glass and width in every state', (
    tester,
  ) async {
    updates.debugState = UpdateAvailable(testUpdate);
    await openCard(tester);
    for (final (state, alpha) in [
      (UpdateAvailable(testUpdate), DesignTokens.noticeLightFillAlpha),
      (
        UpdateDownloading(testUpdate, 12400000),
        DesignTokens.noticeLightFillAlpha,
      ),
      (UpdateReady(testUpdate), DesignTokens.noticeLightFillAlpha),
      (
        UpdateFailed(testUpdate, UpdateProblem.offline),
        DesignTokens.glassPlainAlpha,
      ),
    ]) {
      updates.debugState = state;
      await tester.pumpAndSettle();
      final glass = find.descendant(
        of: find.byType(NoticeCard),
        matching: find.byType(GlassSurface),
      );
      final reason = '${state.runtimeType}';
      expect(tester.widget<GlassSurface>(glass).glassAlpha, alpha);
      expect(
        find.descendant(of: glass, matching: find.byType(BackdropFilter)),
        findsOneWidget,
        reason: reason,
      );
      expect(tester.getSize(glass).width, 270, reason: reason);
    }
  });

  testWidgets('tapping outside puts it off like Later', (tester) async {
    updates.debugState = UpdateAvailable(testUpdate);
    await openCard(tester);
    expect(await updates.shouldOffer(), isTrue);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Software update'), findsNothing);
    expect(await updates.shouldOffer(), isFalse);
  });

  testWidgets('Android’s question is explained once', (tester) async {
    platform.allowed = false;
    updates.debugState = UpdateReady(testUpdate);
    await openCard(tester);
    await tester.tap(find.byKey(const Key('update-install')));
    await tester.pumpAndSettle();
    expect(find.text('One thing first'), findsOneWidget);
    expect(platform.installed, isEmpty);
    await tester.tap(find.byKey(const Key('update-permission')));
    await tester.pumpAndSettle();
    expect(platform.opened, 1);
  });

  testWidgets('large text scrolls and keeps the buttons', (tester) async {
    updates.debugState = UpdateAvailable(testUpdate);
    await openCard(tester, text: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Later').hitTestable(), findsOneWidget);
    expect(find.text('Download now').hitTestable(), findsOneWidget);
  });

  testWidgets('the ring is on every tab, only while there is a download', (
    tester,
  ) async {
    phone(tester);
    platform.folder = 'folder';
    await updates.ensureSupported();
    final s = await store();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: s,
        child: MaterialApp(
          navigatorKey: kRootNavigatorKey,
          theme: AppTheme.build(Color(s.accent), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ring = find.byKey(const Key('header-update'));
    expect(ring, findsNothing);
    updates.debugState = UpdateAvailable(testUpdate);
    await tester.pump();
    expect(ring, findsNothing, reason: 'only the dot in Settings');

    updates.debugState = UpdateDownloading(testUpdate, 12400000);
    await tester.pumpAndSettle();
    for (final tab in ['Home', 'History', 'Insights', 'Ledger']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(ring.hitTestable(), findsOneWidget, reason: tab);
      expect(
        tester.getSize(ring.hitTestable()).width,
        48,
        reason: 'as wide as its siblings on $tab',
      );
      expect(tester.takeException(), isNull, reason: tab);
    }

    updates.debugState = UpdateReady(testUpdate);
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsOneWidget);
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();
    expect(platform.installed, hasLength(1));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('progress repaints the ring alone', (tester) async {
    phone(tester);
    var builds = 0;
    final s = await store();
    updates.debugState = UpdateDownloading(testUpdate, 0);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: s,
        child: MaterialApp(
          theme: AppTheme.build(Color(s.accent), Brightness.light),
          home: Builder(
            builder: (context) {
              builds++;
              return const Scaffold(body: UpdateAction());
            },
          ),
        ),
      ),
    );
    for (var i = 1; i <= 100; i++) {
      updates.debugState = UpdateDownloading(testUpdate, 310000 * i);
      await tester.pump();
    }
    expect(builds, 1);
  });

  testWidgets('About: a dot on the version row, only for an update', (
    tester,
  ) async {
    phone(tester, const Size(393, 3000));
    final s = await store();
    final engine = LinkEngine(s);
    addTearDown(engine.stop);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: s,
        child: MaterialApp(
          theme: AppTheme.build(Color(s.accent), Brightness.light),
          home: SettingsScreen(engine: engine),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final dot = find.byKey(const Key('settings-update-dot'));
    final row = find.byKey(const Key('settings-version'));
    expect(dot, findsNothing);
    expect(find.text("What's new"), findsNothing);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Dhadda is up to date.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('whats-new-done')));
    updates.debugState = UpdateAvailable(testUpdate);
    await tester.pumpAndSettle();
    expect(dot, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Software update'), findsOneWidget);
  });

  testWidgets('Privacy: the switch is there only when the copy updates itself',
      (tester) async {
    phone(tester, const Size(393, 1600));
    Future<void> open() async {
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.build(const Color(0xFF28638A), Brightness.light),
          home: const PrivacyScreen(),
        ),
      );
      await tester.pumpAndSettle();
    }

    final row = find.byKey(const Key('privacy-update-checks'));
    await open();
    expect(row, findsNothing);

    platform.folder = 'unused';
    updates = useUpdates(platform);
    await open();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    // Below the fold, under the text above it.
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(await updates.checksOn, isFalse);
  });
}
