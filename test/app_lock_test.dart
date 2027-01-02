import 'package:expense/main.dart';
import 'package:expense/screens/lock_screen.dart';
import 'package:expense/security.dart';
import 'package:flutter/material.dart';
import 'package:expense/gestures.dart';
import 'package:expense/phone_motion.dart';
import 'package:expense/store.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The lock gate replaces `home`, but screens like SyncScreen and AddScreen are
/// pushed onto the root navigator, where they sit above the locked home and
/// stay mounted and interactive. Returning from the background used to leave
/// the pairing screen -- PIN and link secret on screen -- fully usable with no
/// PIN or biometric prompt at all.
/// Drives the real lifecycle transitions the platform would emit. The state
/// machine rejects skips (paused -> resumed), so both directions are spelled
/// out.
void _sendLifecycle(WidgetTester tester, List<AppLifecycleState> states) {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
}

void main() {
  testWidgets('backgrounding pops pushed routes so the lock screen shows', (
    tester,
  ) async {
    // Enable the lock before the app reads the vault at startup.
    SharedPreferences.setMockInitialValues({});
    final vault = PinVault(await SharedPreferences.getInstance());
    await vault.setPin('1234');

    await tester.pumpWidget(const ExpenseApp());
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget, reason: 'locked at boot');

    // Unlock so we can reach the shell.
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('3'));
    await tester.pump();
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing, reason: 'unlocked');

    // Push a screen the way the app bar's sync button does. This stands in
    // for SyncScreen/AddScreen/ScanScreen: anything above the locked home.
    final pushed = GlobalKey<NavigatorState>();
    expect(pushed, isNotNull);
    kRootNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('SECRET PAIRING VIEW')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('SECRET PAIRING VIEW'), findsOneWidget);

    // Background, then return: the app must re-lock AND drop the pushed
    // route, so the secret view is not what the user comes back to.
    _sendLifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.pumpAndSettle();
    _sendLifecycle(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pumpAndSettle();

    expect(
      find.text('SECRET PAIRING VIEW'),
      findsNothing,
      reason: 'pushed route must be popped when re-locking',
    );
    expect(find.byType(LockScreen), findsOneWidget, reason: 're-locked');
  });

  testWidgets('"Lock after" keeps the page for a short absence only', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final vault = PinVault(await SharedPreferences.getInstance());
    await vault.setPin('1234');
    await vault.setLockAfter(const Duration(minutes: 1));
    await tester.pumpWidget(const ExpenseApp());
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget, reason: 'locked at boot');
    for (final d in '1234'.split('')) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsNothing);
    kRootNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('HALF WRITTEN')),
      ),
    );
    await tester.pumpAndSettle();

    void leave() => _sendLifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    void comeBack() => _sendLifecycle(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);

    leave();
    await tester.pump(const Duration(seconds: 30));
    comeBack();
    await tester.pumpAndSettle();
    expect(find.text('HALF WRITTEN'), findsOneWidget);
    expect(find.byType(LockScreen), findsNothing);
    // The first absence does not count towards the second.
    await tester.pump(const Duration(seconds: 45));
    expect(find.byType(LockScreen), findsNothing);

    leave();
    await tester.pump(const Duration(seconds: 61));
    comeBack();
    await tester.pumpAndSettle();
    expect(find.text('HALF WRITTEN'), findsNothing);
    expect(find.byType(LockScreen), findsOneWidget);
  });

  testWidgets('a shake hides amounts, and nothing while locked', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final vault = PinVault(await SharedPreferences.getInstance());
    await vault.setPin('1234');
    await vault.prefs.setBool(Gestures.shakeKey, true);
    await vault.prefs.setBool(Gestures.faceDownKey, true);
    final asked = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(PhoneMotion.channel, (call) async {
      asked.add(call.method);
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(PhoneMotion.channel, null);
      Gestures.resetForTest();
    });
    Future<void> shake([String what = 'shake']) async {
      await messenger.handlePlatformMessage(
        PhoneMotion.channel.name,
        PhoneMotion.channel.codec.encodeMethodCall(MethodCall(what)),
        (_) {},
      );
      await tester.pump();
    }

    _sendLifecycle(tester, [AppLifecycleState.resumed]);
    await tester.pumpWidget(const ExpenseApp());
    await tester.pumpAndSettle();
    final store = Provider.of<ExpenseStore>(
      tester.element(find.byType(LockScreen)),
      listen: false,
    );
    await shake();
    expect(store.hideBalance, isFalse, reason: 'locked');
    expect(asked, isNot(contains('start')));

    for (final d in '1234'.split('')) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();
    expect(asked.last, 'start');
    asked.clear();
    await shake();
    expect(store.hideBalance, isTrue);
    expect(asked, contains('buzz'));
    await shake();
    expect(store.hideBalance, isFalse);
    expect(vault.prefs.getBool(Gestures.shakeToldKey), isTrue);

    await shake('faceDown');
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget, reason: 'locks at once');
    expect(asked.last, anyOf('stop', 'buzz'));
    expect(asked, contains('stop'));
    for (final d in '1234'.split('')) {
      await tester.tap(find.text(d));
    }
    await tester.pumpAndSettle();

    _sendLifecycle(tester, [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    await tester.pump();
    expect(asked.last, 'stop', reason: 'the sensor rests in the background');
    _sendLifecycle(tester, [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pumpAndSettle();
  });
}
