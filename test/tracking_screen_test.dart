// The Automatic tracking page and its sheets, with and without the
// payment-app channel. Both channels are mocked.
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/screens/tracking_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/ask_alerts.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/sync/pay_apps.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ask_support.dart';
import 'looks_support.dart' show loadAppFonts;
import 'pay_apps_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const ch = MethodChannel('expense/sms');
  final sms = <String>[];
  var smsAllowed = true;

  // Real letter widths, so "no overflow" means what it does on the phone.
  setUpAll(loadAppFonts);

  setUp(() {
    noPayApps();
    sms.clear();
    smsAllowed = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ch, (call) async {
          sms.add(call.method);
          if (call.method == 'readInbox') return <Object?>[];
          return smsAllowed;
        });
  });
  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ch, null);
    messenger.setMockMethodCallHandler(payChannel, null);
    FakeAsk.remove();
    askAlerts.reset();
  });

  Future<ExpenseStore> pump(
    WidgetTester tester, {
    bool settings = false,
    Size size = const Size(420, 1400),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final engine = LinkEngine(store);
    addTearDown(engine.stop);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: settings
              ? SettingsScreen(engine: engine)
              : const TrackingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Finder inRow(String key, String text) =>
      find.descendant(of: find.byKey(Key(key)), matching: find.text(text));

  Future<void> resume(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('without the channel: SMS only', (tester) async {
    await pump(tester);
    expect(
      find.text('Dhadda finds payments in bank SMS, right on this phone.'),
      findsOneWidget,
    );
    expect(inRow('settings-sms-scan', 'Bank SMS'), findsOneWidget);
    expect(find.byKey(const Key('settings-sms-accounts')), findsOneWidget);
    expect(find.byKey(const Key('settings-sms-senders')), findsOneWidget);
    expect(find.text('App notifications'), findsNothing);
    expect(find.byKey(const Key('tracking-keep')), findsNothing);
  });

  testWidgets('before access: off, and Payment apps waits for it', (
    tester,
  ) async {
    final phone = FakePhone(agreed: false, allowed: false);
    await pump(tester);
    expect(inRow('tracking-access', 'Off'), findsOneWidget);
    expect(
      inRow('tracking-apps', 'Turn on notification access first'),
      findsOneWidget,
    );
    expect(inRow('tracking-apps', '0 on'), findsOneWidget);
    expect(find.byKey(const Key('tracking-keep')), findsNothing);
    expect(inRow('settings-sms-scan', 'Bank SMS'), findsOneWidget);

    await tap(tester, 'tracking-access');
    expect(find.text('Read notifications?'), findsOneWidget);
    expect(
      find.text(
        'Payments wait here until you check them, then their text is deleted. '
        'Never sent anywhere',
      ),
      findsOneWidget,
    );
    await tap(tester, 'notice-consent-not-now');
    expect(phone.calls, isNot(contains('agree')));
    expect(phone.calls, isNot(contains('openAccess')));

    await tap(tester, 'tracking-apps');
    await tap(tester, 'notice-consent-continue');
    expect(phone.agreed, isTrue);
    expect(phone.calls, contains('openAccess'));
    // Given there, and seen on the way back.
    phone.allowed = true;
    await resume(tester);
    expect(inRow('tracking-access', 'On'), findsOneWidget);
    expect(find.byKey(const Key('tracking-keep')), findsOneWidget);

    // With access it goes straight to Android's page, to take it away.
    phone.calls.clear();
    await tap(tester, 'tracking-access');
    expect(find.text('Read notifications?'), findsNothing);
    expect(phone.calls, contains('openAccess'));
  });

  testWidgets('access still off afterwards: how to unlock it', (tester) async {
    final phone = FakePhone(agreed: false, allowed: false)
      ..app('com.f1soft.esewa', 'eSewa');
    await pump(tester);
    await tap(tester, 'tracking-access');
    await tap(tester, 'notice-consent-continue');
    expect(find.text('Access is still off'), findsNothing);
    await resume(tester);
    expect(find.text('Access is still off'), findsOneWidget);

    await tap(tester, 'blocked-app-info');
    expect(phone.calls, contains('openAppInfo'));
    await resume(tester);
    phone.calls.clear();
    await tap(tester, 'blocked-access');
    expect(phone.calls, contains('openAccess'));
    // Locked again: the steps stay, once.
    await resume(tester);
    expect(find.text('Access is still off'), findsOneWidget);

    phone.allowed = true;
    await resume(tester);
    expect(find.text('Access is still off'), findsNothing);
    expect(find.byKey(const Key('pay-app-com.f1soft.esewa')), findsOneWidget);
    await tap(tester, 'pay-apps-done');
    expect(inRow('tracking-access', 'On'), findsOneWidget);
  });

  testWidgets('Done leaves access off, and it is offered again', (
    tester,
  ) async {
    FakePhone(allowed: false);
    await pump(tester);
    await tap(tester, 'tracking-access');
    await resume(tester);
    await tap(tester, 'blocked-done');
    expect(inRow('tracking-access', 'Off'), findsOneWidget);
    await resume(tester);
    expect(find.text('Access is still off'), findsNothing);
    await tap(tester, 'tracking-apps');
    await resume(tester);
    expect(find.text('Access is still off'), findsOneWidget);
  });

  testWidgets('no steps when access was taken away, or cannot be locked', (
    tester,
  ) async {
    final phone = twoApps();
    await pump(tester);
    await tap(tester, 'tracking-access');
    phone.allowed = false;
    await resume(tester);
    expect(inRow('tracking-access', 'Off'), findsOneWidget);
    expect(find.text('Access is still off'), findsNothing);

    phone.lockable = false;
    await tap(tester, 'tracking-access');
    await resume(tester);
    expect(find.text('Access is still off'), findsNothing);
  });

  testWidgets('the app lock closed the page: the steps come when it is next '
      'opened', (tester) async {
    FakePhone(allowed: false);
    await pump(tester, settings: true);
    await tap(tester, 'settings-tracking');
    await tap(tester, 'tracking-access');
    // What the lock does on the way out; the page is still closing on return.
    Navigator.of(tester.element(find.byType(TrackingScreen)))
        .popUntil((route) => route.isFirst);
    await resume(tester);
    expect(find.byType(TrackingScreen), findsNothing);
    expect(find.text('Access is still off'), findsNothing);

    await tap(tester, 'settings-tracking');
    expect(find.text('Access is still off'), findsOneWidget);
    await tap(tester, 'blocked-done');
    await tap(tester, 'tracking-back');
    await tap(tester, 'settings-tracking');
    expect(find.text('Access is still off'), findsNothing);
  });

  testWidgets('360dp at 2x text: the steps to unlock access', (tester) async {
    FakePhone(allowed: false);
    await pump(tester, size: const Size(360, 700), scale: 2);
    await tester.scrollUntilVisible(
      find.byKey(const Key('tracking-access')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, 'tracking-access');
    await resume(tester);
    expect(find.text('Access is still off'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('blocked-access')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('on: what is scanned, what is left and which apps', (
    tester,
  ) async {
    twoApps();
    final store = await pump(tester);
    expect(inRow('settings-sms-scan', 'SMS and notifications'), findsOneWidget);
    expect(inRow('tracking-keep', '1 left'), findsOneWidget);
    expect(inRow('tracking-apps', 'eSewa, Khalti'), findsOneWidget);
    expect(inRow('tracking-apps', '2 on'), findsOneWidget);
    store.smsToCheck = 5;
    await tester.pumpAndSettle();
    expect(inRow('settings-sms-scan', '5 to check'), findsOneWidget);
  });

  testWidgets('nothing left has no value', (tester) async {
    twoApps().autostart = 'on';
    await pump(tester);
    expect(find.textContaining(' left'), findsNothing);
  });

  testWidgets('stopped: red here and in Settings', (tester) async {
    twoApps(connected: false, reconnects: false);
    await pump(tester);
    expect(inRow('tracking-keep', 'Fix'), findsOneWidget);
    final line = find.text('Stopped by your phone');
    expect(
      tester.widget<Text>(line).style!.color,
      AppColors.of(tester.element(line)).expense,
    );
    await tap(tester, 'tracking-keep');
    expect(find.text('Stopped. Turn it off and on again'), findsOneWidget);
  });

  testWidgets('the Settings row', (tester) async {
    await pump(tester, settings: true);
    expect(inRow('settings-tracking', 'Automatic tracking'), findsOneWidget);
    expect(inRow('settings-tracking', 'Bank SMS'), findsOneWidget);
  });

  testWidgets('the Settings row with payment apps, stopped', (tester) async {
    final phone = twoApps();
    await pump(tester, settings: true);
    expect(inRow('settings-tracking', 'SMS and payment apps'), findsOneWidget);
    phone
      ..connected = false
      ..reconnects = false;
    await resume(tester);
    expect(inRow('settings-tracking', 'Stopped by your phone'), findsOneWidget);
  });

  testWidgets('no SMS access: apps are scanned, SMS is not asked for', (
    tester,
  ) async {
    smsAllowed = false;
    twoApps().notice(
      'n1',
      'You have transferred Rs. 320.0 to Hari Thapa',
      date: DateTime.now(),
    );
    await pump(tester);
    expect(inRow('settings-sms-scan', 'Notifications'), findsOneWidget);
    expect(find.text('Needs permission'), findsOneWidget);
    sms.clear();
    await tap(tester, 'settings-sms-scan');
    expect(find.text('Read your bank SMS?'), findsNothing);
    expect(find.text('New payments'), findsOneWidget);
    expect(sms, isNot(contains('readInbox')));
    await tap(tester, 'form-sheet-cancel');
    await tester.tap(find.text('SMS import'));
    await tester.pumpAndSettle();
    expect(find.text('Read your bank SMS?'), findsOneWidget);
    await tap(tester, 'sms-consent-not-now');
  });

  testWidgets('Payment apps: switches, and any other app by name', (
    tester,
  ) async {
    final phone = twoApps()
      ..app('com.example.wallet', 'Pocket', known: true)
      ..app('com.example.bank', 'Eurobank', known: false, seen: true);
    await pump(tester);
    await tap(tester, 'tracking-apps');
    expect(find.byKey(const Key('pay-app-com.example.wallet')), findsOneWidget);
    expect(find.byKey(const Key('pay-app-com.example.bank')), findsNothing);
    await tap(tester, 'pay-app-com.example.wallet');
    expect(phone.apps[2]['chosen'], isTrue);
    await tap(tester, 'pay-apps-add');
    await tap(tester, 'pay-app-com.example.bank');
    expect(phone.apps[3]['chosen'], isTrue);
  });

  testWidgets('Add another app lists every app and finds one by name', (
    tester,
  ) async {
    final phone = twoApps()
      ..app('com.example.chat', 'Chat', known: false, seen: true)
      ..installed.addAll({
        for (var i = 10; i < 99; i++) 'com.example.a$i': 'App $i',
        'com.example.city': 'City Bank',
        'com.example.nabil': 'Nabil Bank',
        'com.example.chat': 'Chat',
      });
    await pump(tester);
    await tap(tester, 'tracking-apps');
    await tap(tester, 'pay-apps-add');
    expect(find.text('Sent a notification'), findsOneWidget);
    expect(find.text('All apps'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('App 10'), findsOneWidget);
    // Rows are made as they scroll into view.
    expect(find.text('Nabil Bank'), findsNothing);

    await tester.enterText(find.byKey(const Key('app-search')), ' bank');
    await tester.pumpAndSettle();
    expect(find.text('All apps'), findsNothing);
    expect(find.text('Chat'), findsNothing);
    await tap(tester, 'pay-app-com.example.city');
    expect(phone.apps.last['package'], 'com.example.city');
    expect(phone.apps.last['chosen'], isTrue);
    expect(find.text('Nabil Bank'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('app-search')), 'qqq');
    await tester.pumpAndSettle();
    expect(find.text('No app with that name.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    // Switched on, it stays where it was in the list.
    expect(find.text('All apps'), findsOneWidget);
    await tap(tester, 'other-apps-done');
    expect(payApps.installed, isEmpty);
    // Back in Payment apps it is listed with the rest.
    expect(find.byKey(const Key('pay-app-com.example.city')), findsOneWidget);
  });

  testWidgets('Add another app fits 360dp at 2x text', (tester) async {
    twoApps()
      ..app('com.example.chat', 'Chat', known: false, seen: true)
      ..installed['com.example.long'] = 'Siddhartha BankSmart International';
    await pump(tester, size: const Size(360, 700), scale: 2);
    await tester.scrollUntilVisible(
      find.byKey(const Key('tracking-apps')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tap(tester, 'tracking-apps');
    await tester.ensureVisible(find.byKey(const Key('pay-apps-add')));
    await tap(tester, 'pay-apps-add');
    expect(find.byKey(const Key('app-search')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Keep it working opens the phone’s setting', (tester) async {
    final phone = twoApps();
    await pump(tester);
    await tap(tester, 'tracking-keep');
    expect(find.bySemanticsLabel('Done'), findsWidgets);
    await tap(tester, 'keep-autostart');
    expect(phone.calls, contains('openAutostart'));
    phone.autostart = 'none';
    await resume(tester);
    expect(find.byKey(const Key('keep-autostart')), findsNothing);
  });

  for (final sheet in [
    null,
    'tracking-keep',
    'tracking-apps',
    'tracking-access',
  ]) {
    testWidgets('360dp at 2x text: ${sheet ?? 'the page'}', (tester) async {
      final phone = twoApps(connected: false, reconnects: false)
        ..app('com.example.long', 'Siddhartha BankSmart');
      if (sheet == 'tracking-access') phone.agreed = false;
      smsAllowed = false;
      await pump(tester, size: const Size(360, 700), scale: 2);
      if (sheet != null) {
        await tester.scrollUntilVisible(
          find.byKey(Key(sheet)),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tap(tester, sheet);
        expect(find.byType(BottomSheet), findsOneWidget);
      } else {
        await tester.scrollUntilVisible(
          find.byKey(const Key('tracking-apps')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  group('Ask right away', () {
    Finder ask = find.byKey(const Key('tracking-ask'));

    testWidgets('no row without the channel', (tester) async {
      await pump(tester);
      expect(ask, findsNothing);
    });

    testWidgets('off until the explanation is accepted', (tester) async {
      final phone = FakeAsk();
      await pump(tester);
      expect(
        inRow('tracking-ask', 'A notification after each payment'),
        findsOneWidget,
      );
      await tap(tester, 'tracking-ask');
      expect(find.text('Ask right away?'), findsOneWidget);
      await tap(tester, 'ask-consent-not-now');
      expect(phone.on, isFalse);
      expect(phone.calls, isNot(contains('permit')));

      await tap(tester, 'tracking-ask');
      await tap(tester, 'ask-consent-continue');
      expect(phone.calls, contains('permit'));
      expect(phone.on, isTrue);

      await tap(tester, 'tracking-ask');
      expect(phone.on, isFalse);
      expect(phone.calls, contains('cancelAll'));
    });

    testWidgets('stays off without notification permission', (tester) async {
      final phone = FakeAsk()..grantNotify = false;
      await pump(tester);
      await tap(tester, 'tracking-ask');
      await tap(tester, 'ask-consent-continue');
      expect(phone.on, isFalse);
      expect(find.text('Notification permission needed.'), findsOneWidget);
    });

    testWidgets('stays off with neither SMS nor an app', (tester) async {
      final phone = FakeAsk()..grantSms = false;
      await pump(tester);
      await tap(tester, 'tracking-ask');
      await tap(tester, 'ask-consent-continue');
      expect(phone.on, isFalse);
      expect(find.textContaining('SMS permission needed'), findsOneWidget);
    });

    testWidgets('permission taken away later is said, and Keep it working '
        'has no notification access to offer', (tester) async {
      FakeAsk(on: true, notify: false);
      payApps.reset();
      FakePhone(agreed: false, allowed: false);
      await pump(tester);
      expect(inRow('tracking-ask', 'Needs permission'), findsOneWidget);
      await tap(tester, 'tracking-keep');
      expect(find.byKey(const Key('keep-access')), findsNothing);
      expect(find.byKey(const Key('keep-autostart')), findsOneWidget);
    });
  });
}
