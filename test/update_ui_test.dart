import 'dart:convert';

import 'package:expense/contact.dart';
import 'package:expense/main.dart';
import 'package:expense/screens/about_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/updates/update_controller.dart';
import 'package:expense/updates/update_download.dart';
import 'package:expense/version.dart';
import 'package:expense/widgets/glass_surface.dart';
import 'package:expense/widgets/notice_card.dart';
import 'package:expense/widgets/update_action.dart';
import 'package:expense/widgets/update_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(AboutScreen), findsOneWidget);
    // A store's copy has no update rows.
    expect(find.byKey(const Key('about-check')), findsNothing);
    expect(find.byKey(const Key('about-update-checks')), findsNothing);
    await tester.tap(find.byKey(const Key('about-whats-new')));
    await tester.pumpAndSettle();
    expect(find.text('Dhadda is up to date.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('whats-new-done')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('about-back')));
    updates.debugState = UpdateAvailable(testUpdate);
    await tester.pumpAndSettle();
    expect(dot, findsOneWidget);
    expect(find.text('9.1.0 is out'), findsOneWidget);
  });

  group('About', () {
    Future<void> open(WidgetTester tester, {double text = 1}) async {
      phone(tester, const Size(393, 1000));
      platform.folder = 'unused';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF28638A), Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: const AboutScreen(),
        ),
      );
      await tester.pumpAndSettle();
    }

    UpdateController answering(String version, void Function() onAsk) =>
        appUpdates = UpdateController(
          platform: platform,
          client: () => MockClient((_) async {
            onAsk();
            return http.Response(
              jsonEncode({
                'version': version,
                'notes': <Object>[],
                'files': [
                  {
                    'name': 'dhadda-v$version-arm64-v8a.apk',
                    'size': 31000000,
                    'sha256': 'a' * 64,
                  },
                ],
              }),
              200,
            );
          }),
        );

    testWidgets('opening it asks, and a tap asks again at once', (
      tester,
    ) async {
      var asked = 0;
      answering('1.0.0', () => asked++);
      await open(tester);
      expect(asked, 1);
      expect(find.text('Up to date · checked just now'), findsOneWidget);
      await tester.tap(find.byKey(const Key('about-check')));
      await tester.pumpAndSettle();
      expect(asked, 2);
    });

    testWidgets('no answer is said, and can be tried again', (tester) async {
      appUpdates = UpdateController(
        platform: platform,
        client: () => MockClient((_) async => http.Response('', 503)),
      );
      await open(tester);
      expect(find.textContaining('Couldn’t check'), findsOneWidget);
      expect(find.textContaining('Up to date'), findsNothing);
    });

    testWidgets('a newer version takes the row and opens the card', (
      tester,
    ) async {
      answering('9.1.0', () {});
      appUpdates.debugState = UpdateAvailable(testUpdate);
      await open(tester);
      expect(find.text('Dhadda 9.1.0'), findsOneWidget);
      await tester.tap(find.byKey(const Key('about-update')));
      await tester.pumpAndSettle();
      expect(find.text('Software update'), findsOneWidget);
    });

    testWidgets('switched off, only a tap asks', (tester) async {
      var asked = 0;
      updates = answering('1.0.0', () => asked++);
      await updates.setChecksOn(false);
      await open(tester);
      expect(asked, 0);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await tester.tap(find.byKey(const Key('about-check')));
      await tester.pumpAndSettle();
      expect(asked, 1);
      await tester.tap(find.byKey(const Key('about-update-checks')));
      await tester.pumpAndSettle();
      expect(await updates.checksOn, isTrue);
    });

    testWidgets('the email opens the mail app, or is copied', (tester) async {
      var hasMail = true;
      final sent = <Map<Object?, Object?>>[];
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(Contact.channel, (call) async {
        if (call.method == 'phone') {
          return {'model': 'Redmi Note 13', 'android': '15'};
        }
        sent.add(call.arguments as Map<Object?, Object?>);
        return hasMail;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(Contact.channel, null);
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      await open(tester);
      await tester.tap(find.byKey(const Key('about-email')));
      await tester.pumpAndSettle();
      expect(sent.single['to'], kDeveloperEmail);
      expect(copied, isNull);

      await tester.tap(find.byKey(const Key('about-report')));
      await tester.pumpAndSettle();
      final body = sent.last['body']! as String;
      expect(body, contains(kBuildStamp));
      expect(body, contains('Android 15'));
      expect(body, contains('Redmi Note 13'));

      hasMail = false;
      await tester.tap(find.byKey(const Key('about-email')));
      await tester.pumpAndSettle();
      expect(copied, kDeveloperEmail);
      expect(find.text('No mail app here. Address copied.'), findsOneWidget);
    });

    testWidgets('large text fits', (tester) async {
      answering('1.0.0', () {});
      await open(tester, text: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
