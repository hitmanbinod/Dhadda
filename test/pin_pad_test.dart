import 'package:expense/screens/lock_screen.dart';
import 'package:expense/security.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The keypad under real fingers: quick, sliding, overlapping, between keys.
void main() {
  late List<String> done;
  final pad = PinPadController();

  Future<void> pump(WidgetTester tester, {Widget? child}) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    done = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF28638A), Brightness.light),
        home: Scaffold(
          body:
              child ??
              Center(child: PinPad(controller: pad, onComplete: done.add)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Offset key(WidgetTester tester, String d) =>
      tester.getCenter(find.byKey(ValueKey('pin-$d')));

  testWidgets('a key acts on touch, and a sliding finger still counts', (
    tester,
  ) async {
    await pump(tester);
    for (final d in ['1', '2', '3', '4']) {
      final finger = await tester.startGesture(key(tester, d));
      await finger.moveBy(const Offset(0, 40));
      await finger.up();
    }
    expect(done, ['1234']);
    await tester.pumpAndSettle();
  });

  testWidgets('two thumbs can overlap', (tester) async {
    await pump(tester);
    final a = await tester.startGesture(key(tester, '1'), pointer: 1);
    final b = await tester.startGesture(key(tester, '6'), pointer: 2);
    await a.up();
    final c = await tester.startGesture(key(tester, '7'), pointer: 3);
    await b.up();
    await c.up();
    await tester.tapAt(key(tester, '0'));
    expect(done, ['1670']);
    await tester.pumpAndSettle();
  });

  testWidgets('no dead space between the keys', (tester) async {
    await pump(tester);
    final one = key(tester, '1');
    final two = key(tester, '2');
    final four = key(tester, '4');
    for (var t = 0.05; t < 1; t += 0.1) {
      for (final to in [two, four]) {
        pad.clear();
        done.clear();
        final at = Offset.lerp(one, to, t)!;
        for (var i = 0; i < 4; i++) {
          await tester.tapAt(at);
        }
        expect(done, hasLength(1), reason: '$at');
      }
    }
    await tester.pumpAndSettle();
  });

  testWidgets('the keys stay put, and typing does not build them again', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final vault = PinVault(await SharedPreferences.getInstance());
    await vault.setPin('1234');
    await pump(tester, child: LockScreen(vault: vault, onUnlock: () {}));
    final at = key(tester, '5');
    for (final d in '0000'.split('')) {
      await tester.tapAt(key(tester, d));
      await tester.pump(const Duration(milliseconds: 20));
      expect(key(tester, '5'), at);
    }
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Wrong PIN'), findsOneWidget);
    expect(key(tester, '5'), at);
    // Typing goes on while the dots are still red.
    await tester.tapAt(key(tester, '1'));
    await tester.pump();
    expect(find.bySemanticsLabel('PIN, 1 of 4 digits entered'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('PIN, 1 of 4 digits entered'), findsOneWidget);
  });

  testWidgets('the fingerprint key is there only when it is on', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final vault = PinVault(await SharedPreferences.getInstance());
    await vault.setPin('1234');
    final finger = find.byKey(const Key('pin-fingerprint'));
    await pump(tester, child: LockScreen(vault: vault, onUnlock: () {}));
    expect(finger, findsNothing);
    await vault.setBiometric(true);
    await pump(
      tester,
      child: LockScreen(key: UniqueKey(), vault: vault, onUnlock: () {}),
    );
    expect(finger, findsOneWidget);
  });

  for (final size in const [Size(320, 568), Size(851, 393)]) {
    testWidgets('every key is reachable at $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final vault = PinVault(await SharedPreferences.getInstance());
      await vault.setPin('1234');
      await pump(tester, child: LockScreen(vault: vault, onUnlock: () {}));
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('pin-0')));
      await tester.pumpAndSettle();
      expect(find.text('0').hitTestable(), findsOneWidget);
    });
  }
}
