// The Dart side of the payment-app channel. The channel is mocked.
import 'dart:io';

import 'package:expense/store.dart';
import 'package:expense/sync/pay_apps.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pay_apps_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(payChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('a phone without the channel reads as not available', () async {
    payApps.reset();
    await payApps.refresh();
    expect(payApps.available, isFalse);
    expect(payApps.on, isFalse);
    expect(await payApps.waiting(), isEmpty);
    await payApps.drop(['a']);
    await payApps.openAccess();
    expect(await payApps.openAutostart(), isFalse);
    await payApps.clear();
  });

  test('off Android nothing is asked', () async {
    final phone = twoApps();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await payApps.refresh();
    await payApps.waiting();
    await payApps.clear();
    expect(phone.calls, isEmpty);
    expect(payApps.available, isFalse);
  });

  test('status and apps are read, and a switch is passed on', () async {
    final phone = twoApps()..app('com.example.bank', 'Eurobank', known: false);
    await payApps.refresh();
    expect(payApps.reading, isTrue);
    expect(payApps.chosen, 2);
    expect(payApps.autostart, 'off');
    expect(payApps.apps.map((a) => a.label), ['eSewa', 'Khalti', 'Eurobank']);
    await payApps.choose('com.khalti', false);
    expect(payApps.chosen, 1);
    expect(payApps.apps[1].chosen, isFalse);
    expect(phone.calls, contains('choose'));
    expect(phone.calls, isNot(contains('reconnect')));
  });

  test('any installed app can be switched on', () async {
    final phone = twoApps()
      ..installed.addAll({
        'com.f1soft.esewa': 'eSewa',
        'com.example.zoo': 'zoo Bank',
        'com.example.city': 'City Bank',
      });
    await payApps.refresh();
    expect(payApps.every.map((a) => a.label), ['eSewa', 'Khalti']);
    await payApps.loadInstalled();
    expect(payApps.every.map((a) => a.label), [
      'City Bank',
      'eSewa',
      'Khalti',
      'zoo Bank',
    ]);
    expect(payApps.every[1].chosen, isTrue);
    await payApps.choose('com.example.city', true);
    expect(phone.apps.last['chosen'], isTrue);
    expect(payApps.every.first.chosen, isTrue);
    expect(payApps.chosen, 3);
  });

  test('what waits comes back as notices', () async {
    twoApps().notice('n1', 'You paid Rs 5', date: DateTime(2026, 12, 1));
    final waiting = await payApps.waiting();
    expect(waiting.single.id, 'n1');
    expect(waiting.single.package, 'com.f1soft.esewa');
  });

  test('a listener that is off is asked to reconnect', () async {
    final phone = twoApps(connected: false);
    await payApps.refresh();
    expect(phone.calls, contains('reconnect'));
    expect(payApps.stopped, isFalse);
  });

  test('stopped when it stays off', () async {
    twoApps(connected: false, reconnects: false);
    await payApps.refresh();
    expect(payApps.stopped, isTrue);
  });

  test('not stopped with no app switched on', () async {
    FakePhone(connected: false, reconnects: false);
    await payApps.refresh();
    expect(payApps.stopped, isFalse);
  });

  test('the phone says when the listener connects', () async {
    final phone = twoApps(connected: false, reconnects: false);
    await payApps.refresh();
    expect(payApps.stopped, isTrue);
    phone.connected = true;
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          payChannel.name,
          payChannel.codec.encodeMethodCall(const MethodCall('changed')),
          (_) {},
        );
    expect(payApps.stopped, isFalse);
  });

  test('the manifest names exactly the payment apps Dhadda knows', () {
    const main = 'android/app/src/main';
    final manifest = File('$main/AndroidManifest.xml').readAsStringSync();
    final store = File('$main/kotlin/com/dhadda/expense/PaymentStore.kt')
        .readAsStringSync();
    final known = RegExp(r'KNOWN = listOf\(([\s\S]*?)\n    \)')
        .firstMatch(store)![1]!;
    List<String> all(String pattern, String from) => [
      for (final m in RegExp(pattern).allMatches(from)) m[1]!,
    ];
    final ids = all('"([^"]+)"', known);
    expect(ids, contains('com.f1soft.esewa'));
    expect(ids.toSet(), hasLength(ids.length));
    expect(all('<package android:name="([^"]+)"', manifest), ids);
    // Apps that can be opened are seen through an intent, not this permission.
    expect(manifest, contains('android.intent.category.LAUNCHER'));
    expect(manifest, isNot(contains('QUERY_ALL_PACKAGES')));
  });

  test('a refresh during a refresh reads once more', () async {
    final phone = twoApps();
    final first = payApps.refresh();
    phone.allowed = false;
    await Future.wait([first, payApps.refresh()]);
    expect(payApps.allowed, isFalse);
  });

  test('erasing everything clears the phone store and the yes', () async {
    SharedPreferences.setMockInitialValues({});
    final phone = twoApps()
      ..notice('n1', 'You paid Rs 5', date: DateTime(2026, 12, 1));
    final store = ExpenseStore();
    await store.load();
    await payApps.refresh();
    await store.eraseAll();
    expect(phone.calls, contains('clear'));
    expect(phone.waiting, isEmpty);
    expect(payApps.agreed, isFalse);
  });
}
