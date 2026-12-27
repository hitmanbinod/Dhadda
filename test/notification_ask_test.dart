// A refused notification question must not come back by itself.
//
// Android shows the question in a window of its own, so Dhadda pauses and
// resumes around every ask. After two refusals Android answers "no" at once
// without showing anything. Asking on resume therefore never ended: on a
// Galaxy S24 (Android 17) it opened 204 permission windows in 14 seconds and
// Android removed the app ("rapid activity launch"), which looked like a crash.
import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/reminders.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Refuses like a phone where the question was refused for good.
class _Refusing extends AndroidFlutterLocalNotificationsPlugin
    with MockPlatformInterfaceMixin {
  var asks = 0;

  /// Far past any right answer, so that a loop fails instead of hanging.
  static const _stop = 25;

  @override
  Future<bool?> requestNotificationsPermission() async {
    asks++;
    if (asks >= _stop) return false;
    final binding = WidgetsBinding.instance;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    // The answer reaches Dart after the app has resumed or just before; the
    // resume is sent apart from it, as Android does.
    Future<void>.delayed(
      const Duration(milliseconds: 5),
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    return false;
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      const [];

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async => null;

  @override
  Future<bool?> canScheduleExactNotifications() async => true;

  @override
  Future<void> cancel({required int id, String? tag}) async {}
}

void main() {
  const pluginCh = MethodChannel('dexterous.com/flutter/local_notifications');
  const tzCh = MethodChannel('flutter_timezone');

  testWidgets('a refusal is asked about once per start, not on every resume', (
    tester,
  ) async {
    final fake = _Refusing();
    FlutterLocalNotificationsPlatform.instance = fake;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      pluginCh,
      (call) async => call.method == 'initialize' ? true : null,
    );
    messenger.setMockMethodCallHandler(tzCh, (_) async => 'UTC');
    addTearDown(() {
      messenger.setMockMethodCallHandler(pluginCh, null);
      messenger.setMockMethodCallHandler(tzCh, null);
    });
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    try {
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
      Future<void> settle() async {
        for (var i = 0; i < 60; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 10));
        }
      }

      await settle();
      expect(fake.asks, 1, reason: 'asked again by itself after a refusal');

      // Leaving the app and coming back asks nothing either.
      for (var i = 0; i < 3; i++) {
        for (final s in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
        await settle();
      }
      expect(fake.asks, 1, reason: 'asked on resume');

      // A change that is not about reminders asks nothing.
      await tester.runAsync(
        () => store.addLoan(person: 'A', amount: 10, date: DateTime(2026)),
      );
      await settle();
      expect(fake.asks, 1, reason: 'asked for a loan without a reminder');

      // Turning a reminder on does ask, and only once.
      await tester.runAsync(() => Reminders.refresh(store, askPermission: true));
      await settle();
      expect(fake.asks, 2);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
