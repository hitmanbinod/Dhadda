// The explanation before Android's SMS question, and the Privacy page.
import 'dart:io';

import 'package:expense/screens/privacy_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/screens/tracking_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/sync/sms_scan.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:expense/widgets/sms_consent_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pay_apps_support.dart';

const _refused = 'SMS permission needed - enable it to scan texts.';
const _title = 'Read your bank SMS?';
const _autoLine = 'With Auto on, it checks when you open Dhadda';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('expense/sms');
  final calls = <String>[];
  var granted = false;
  var allow = true;

  // Real letter widths, so "nothing cut" means what it does on the phone.
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    final loader = FontLoader('Roboto');
    final fonts = Directory('$root/bin/cache/artifacts/material_fonts');
    for (final f in fonts.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last.toLowerCase();
      if (!name.startsWith('roboto-') || !name.endsWith('.ttf')) continue;
      loader.addFont(Future.value(ByteData.view(f.readAsBytesSync().buffer)));
    }
    await loader.load();
  });

  setUp(() {
    noPayApps();
    calls.clear();
    granted = false;
    allow = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          calls.add(call.method);
          if (call.method == 'hasPermission') return granted;
          if (call.method == 'ensurePermission') return granted = allow;
          if (call.method == 'readInbox') return <Object?>[];
          return null;
        });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, null),
  );

  Future<ExpenseStore> pump(
    WidgetTester tester, {
    Widget Function(ExpenseStore store, LinkEngine engine)? home,
    Size size = const Size(420, 900),
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home:
              home?.call(store, engine) ??
              Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => scanSmsNow(context, store),
                    child: const Text('scan'),
                  ),
                ),
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> scan(WidgetTester tester) async {
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();
  }

  Future<void> answer(WidgetTester tester, String key) async {
    final button = find.byKey(Key(key));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  group('consent', () {
    testWidgets('explains first, and Continue scans', (tester) async {
      await pump(tester);
      await scan(tester);
      expect(find.text(_title), findsOneWidget);
      expect(find.textContaining(_autoLine), findsNothing);
      expect(calls, ['hasPermission']);
      await answer(tester, 'sms-consent-continue');
      expect(calls.take(3), ['hasPermission', 'ensurePermission', 'readInbox']);
      expect(find.text(_title), findsNothing);
      expect(find.text('No new bank/wallet SMS found.'), findsOneWidget);
    });

    testWidgets('refused by Android: the way to settings', (tester) async {
      allow = false;
      await pump(tester);
      await scan(tester);
      await answer(tester, 'sms-consent-continue');
      expect(calls, ['hasPermission', 'ensurePermission']);
      expect(find.text(_refused), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);
    });

    testWidgets('Not now, back, swipe and outside are a no', (tester) async {
      await pump(tester);
      final ways = <Future<void> Function()>[
        () => answer(tester, 'sms-consent-not-now'),
        () async => tester.binding.handlePopRoute(),
        () => tester.fling(find.text(_title), const Offset(0, 500), 2000),
        () => tester.tapAt(const Offset(10, 10)),
      ];
      for (final no in ways) {
        // Shown again after every no.
        await scan(tester);
        expect(find.text(_title), findsOneWidget);
        await no();
        await tester.pumpAndSettle();
        expect(find.text(_title), findsNothing);
        expect(find.text(_refused), findsNothing);
      }
      expect(calls, List.filled(ways.length, 'hasPermission'));
    });

    testWidgets('already allowed: no sheet, no question', (tester) async {
      granted = true;
      await pump(tester);
      await scan(tester);
      expect(find.text(_title), findsNothing);
      expect(calls.take(2), ['hasPermission', 'readInbox']);
      expect(calls, isNot(contains('ensurePermission')));
    });

    testWidgets('asked twice at once opens one sheet', (tester) async {
      late BuildContext context;
      await pump(
        tester,
        home: (_, _) => Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      final first = askForSms(context);
      final second = askForSms(context);
      await tester.pumpAndSettle();
      expect(await second, isFalse);
      expect(find.text(_title), findsOneWidget);
      await answer(tester, 'sms-consent-not-now');
      expect(await first, isFalse);
      expect(find.text(_title), findsNothing);
    });

    testWidgets('Auto says so, and stays Manual on a no', (tester) async {
      final store = await pump(
        tester,
        size: const Size(420, 5200),
        home: (_, _) => const TrackingScreen(),
      );
      final auto = find.byKey(const Key('settings-sms-auto'));
      await tester.tap(auto);
      await tester.pumpAndSettle();
      expect(find.textContaining(_autoLine), findsOneWidget);
      await answer(tester, 'sms-consent-not-now');
      expect(store.smsMode, 'manual');
      expect(calls, isNot(contains('ensurePermission')));

      allow = false;
      await tester.tap(auto);
      await tester.pumpAndSettle();
      await answer(tester, 'sms-consent-continue');
      expect(store.smsMode, 'manual');
      expect(find.text(_refused), findsOneWidget);

      allow = true;
      await tester.tap(auto);
      await tester.pumpAndSettle();
      await answer(tester, 'sms-consent-continue');
      expect(store.smsMode, 'auto');
    });

    testWidgets('card and buttons end on the 20dp edges', (tester) async {
      await pump(tester);
      await scan(tester);
      final card = tester.getRect(
        find.ancestor(
          of: find.text('What it reads'),
          matching: find.byType(AppCard),
        ),
      );
      expect(card.left, 20);
      expect(card.right, 400);
      expect(tester.getTopLeft(find.text(_title)).dx, 20);
      expect(tester.getTopLeft(find.text('Not now')).dx, 20);
      expect(
        tester.getRect(find.byKey(const Key('sms-consent-continue'))).right,
        400,
      );
      await answer(tester, 'sms-consent-not-now');
    });

    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('320dp, ${scale}x, ${brightness.name}: nothing cut', (
          tester,
        ) async {
          await pump(
            tester,
            size: const Size(320, 640),
            scale: scale,
            brightness: brightness,
          );
          await scan(tester);
          expect(tester.takeException(), isNull);
          _expectNothingCut(tester, find.byType(BottomSheet));
          await tester.ensureVisible(find.text('Your choice'));
          await tester.pumpAndSettle();
          await answer(tester, 'sms-consent-continue');
          expect(tester.takeException(), isNull);
          expect(calls, contains('ensurePermission'));
        });
      }
    }
  });

  group('privacy', () {
    testWidgets('opens from Settings with every section', (tester) async {
      await pump(
        tester,
        size: const Size(420, 5200),
        home: (_, engine) => SettingsScreen(engine: engine),
      );
      await tester.tap(find.byKey(const Key('settings-private')));
      await tester.pumpAndSettle();
      for (final s in kPrivacySections) {
        expect(find.text(s.title), findsWidgets);
        expect(find.text(s.body), findsOneWidget);
        expect(tester.getTopLeft(find.text(s.body)).dx, 20);
        expect(
          tester.getRect(find.text(s.body)).right,
          lessThanOrEqualTo(400),
        );
      }
      await tester.tap(find.byKey(const Key('privacy-back')));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyScreen), findsNothing);
    });

    testWidgets('320dp at 2x scrolls to the end', (tester) async {
      await pump(
        tester,
        size: const Size(320, 640),
        scale: 2,
        home: (_, _) => const PrivacyScreen(),
      );
      await tester.ensureVisible(find.text(kPrivacySections.last.body));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      _expectNothingCut(tester, find.byType(SingleChildScrollView));
    });

    test('PRIVACY.md says what the page says', () {
      final text = File('PRIVACY.md').readAsStringSync().replaceAll('\r', '');
      final parts = text.split('\n## ');
      expect(parts.first, startsWith('# Dhadda privacy\n\nLast changed: '));
      expect([
        for (final part in parts.skip(1))
          (
            title: part.split('\n\n').first,
            body: part.split('\n\n').skip(1).join('\n\n').trim(),
          ),
      ], kPrivacySections);
    });
  });
}

/// No paragraph under [root] is shortened with an ellipsis or a line limit.
void _expectNothingCut(WidgetTester tester, Finder root) {
  final texts = find.descendant(of: root, matching: find.byType(RichText));
  for (final element in texts.evaluate()) {
    final paragraph = element.renderObject! as dynamic;
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: (element.widget as RichText).text.toPlainText(),
    );
  }
}
