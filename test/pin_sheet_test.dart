import 'package:expense/security.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/backup_password.dart';
import 'package:expense/widgets/pin_pad_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The PIN sheet (set, repeat, change, disable) and the backup password
/// sheet: same vault calls and throttle as before, shared keypad.
void main() {
  late PinVault vault;
  late SharedPreferences prefs;
  PinSheetResult? result;
  var closed = false;

  Future<void> open(
    WidgetTester tester,
    PinSheetMode mode, {
    PinThrottle? throttle,
  }) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    result = null;
    closed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  result = await showPinPadSheet(
                    context,
                    vault: vault,
                    mode: mode,
                    throttle: throttle,
                  );
                  closed = true;
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String pin) async {
    for (final d in pin.split('')) {
      await tester.tap(find.text(d));
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    vault = PinVault(prefs);
  });

  testWidgets('set: Set PIN then Repeat PIN turns the lock on', (tester) async {
    await open(tester, PinSheetMode.set);
    expect(find.text('Set PIN'), findsOneWidget);
    await type(tester, '1234');
    expect(find.text('Repeat PIN'), findsOneWidget);
    await type(tester, '1234');
    expect(closed, isTrue);
    expect(result, PinSheetResult.enabled);
    expect(vault.isEnabled, isTrue);
    expect(vault.verify('1234'), isTrue);
  });

  testWidgets('a wrong repeat says so, clears and starts again', (
    tester,
  ) async {
    await open(tester, PinSheetMode.set);
    await type(tester, '1234');
    await type(tester, '4321');
    expect(find.text('PINs do not match.'), findsOneWidget);
    expect(find.text('Set PIN'), findsOneWidget);
    expect(closed, isFalse);
    expect(vault.isEnabled, isFalse);
    // Typing again drops the message and the flow completes.
    await type(tester, '2222');
    expect(find.text('PINs do not match.'), findsNothing);
    await type(tester, '2222');
    expect(vault.verify('2222'), isTrue);
  });

  testWidgets('change: current PIN is checked, then a new one set', (
    tester,
  ) async {
    await vault.setPin('1234');
    await open(tester, PinSheetMode.change);
    expect(find.text('Current PIN'), findsOneWidget);
    await type(tester, '0000');
    expect(find.text('Wrong PIN.'), findsOneWidget);
    expect(find.text('Current PIN'), findsOneWidget);
    await type(tester, '1234');
    expect(find.text('Set PIN'), findsOneWidget);
    await type(tester, '5678');
    expect(find.text('Repeat PIN'), findsOneWidget);
    await type(tester, '5678');
    expect(result, PinSheetResult.changed);
    expect(vault.verify('5678'), isTrue);
    expect(vault.verify('1234'), isFalse);
  });

  testWidgets('disable: the current PIN turns the lock and fingerprint off', (
    tester,
  ) async {
    await vault.setPin('1234');
    await vault.setBiometric(true);
    await open(tester, PinSheetMode.disable);
    await type(tester, '1234');
    expect(result, PinSheetResult.disabled);
    expect(vault.isEnabled, isFalse);
    expect(vault.biometric, isFalse);
  });

  testWidgets('wrong PINs count against the attempt throttle', (tester) async {
    await vault.setPin('1234');
    var now = DateTime(2030);
    final throttle = PinThrottle(prefs, now: () => now);
    await open(tester, PinSheetMode.disable, throttle: throttle);
    for (var i = 0; i < 5; i++) {
      await type(tester, '0000');
    }
    expect(throttle.failures, 5);
    await type(tester, '1234');
    expect(find.textContaining('Too many attempts'), findsOneWidget);
    expect(vault.isEnabled, isTrue);
    now = now.add(const Duration(minutes: 10));
    await type(tester, '1234');
    expect(vault.isEnabled, isFalse);
  });

  testWidgets('Cancel closes without changing anything', (tester) async {
    await open(tester, PinSheetMode.set);
    await tester.tap(find.byKey(const Key('pin-sheet-cancel')));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
    expect(vault.isEnabled, isFalse);
  });

  group('backup password sheet', () {
    String? password;
    var done = false;

    Future<void> openPassword(WidgetTester tester, {required bool confirm}) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      password = null;
      done = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    password = await askBackupPassword(
                      context,
                      confirm: confirm,
                    );
                    done = true;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    FilledButton save(WidgetTester tester) => tester.widget<FilledButton>(
      find.byKey(const Key('backup-password-save')),
    );

    testWidgets('mismatch shows live and Encrypt stays off until they match', (
      tester,
    ) async {
      await openPassword(tester, confirm: true);
      expect(find.text('Encrypt backup'), findsOneWidget);
      expect(
        find.text('Use a passphrase you will remember. It is not your PIN.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('backup-password-first')),
        'correct horse',
      );
      await tester.pump();
      expect(find.text('Passwords do not match.'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('backup-password-second')),
        'correct hors',
      );
      await tester.pump();
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(save(tester).onPressed, isNull);
      await tester.enterText(
        find.byKey(const Key('backup-password-second')),
        'correct horse',
      );
      await tester.pump();
      expect(find.text('Passwords do not match.'), findsNothing);
      expect(save(tester).onPressed, isNotNull);
      await tester.tap(find.text('Encrypt'));
      await tester.pumpAndSettle();
      expect(password, 'correct horse');
    });

    testWidgets('decrypt asks once and returns the password', (tester) async {
      await openPassword(tester, confirm: false);
      expect(find.text('Decrypt backup'), findsOneWidget);
      expect(find.byKey(const Key('backup-password-second')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('backup-password-first')),
        'secret',
      );
      await tester.pump();
      await tester.tap(find.text('Decrypt'));
      await tester.pumpAndSettle();
      expect(password, 'secret');
    });

    testWidgets('Cancel returns null', (tester) async {
      await openPassword(tester, confirm: true);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(password, isNull);
    });
  });
}
