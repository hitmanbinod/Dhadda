import 'package:expense/gestures.dart';
import 'package:expense/phone_motion.dart';
import 'package:expense/main.dart';
import 'package:expense/screens/add_loan_screen.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/gestures_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/lock_screen.dart';
import 'package:expense/screens/new_group_screen.dart';
import 'package:expense/screens/quick_split_screen.dart';
import 'package:expense/security.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/hold_to_add.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'looks_support.dart';

const _size = Size(393, 851);
final _drops = find.byKey(const Key('add-drops'));
final _plus = find.byKey(const Key('home-add'));

/// The bar's button over a plain page.
class _Bar {
  final List<QuickAdd> picked = [];
  DropPick? last;
  int taps = 0;
  final open = ValueNotifier(false);

  Future<void> pump(
    WidgetTester tester, {
    List<QuickAdd> drops = Gestures.firstDrops,
    bool still = false,
    Size size = _size,
  }) async {
    setSize(tester, size);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(null, Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: still),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: HoldToAdd(
                drops: drops,
                rest: open,
                onPick: (p) {
                  picked.add(p.drop);
                  last = p;
                },
                child: Builder(
                  builder: (context) => InkWell(
                    key: const Key('home-add'),
                    onTap: () {
                      if (HoldToAdd.maybeOf(context)!.held) return;
                      taps++;
                    },
                    child: const SizedBox(width: 64, height: 64),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Settles without waiting for a ticker that never stops.
Future<void> _wait(WidgetTester tester, [int ms = 1200]) async {
  for (var i = 0; i < ms ~/ 16; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _drag(
  WidgetTester tester,
  Offset by, {
  int holdMs = 400,
  Offset? then,
}) async {
  final g = await tester.startGesture(tester.getCenter(_plus));
  await tester.pump(Duration(milliseconds: holdMs));
  for (var i = 1; i <= 8; i++) {
    await g.moveTo(tester.getCenter(_plus) + by * (i / 8));
    await tester.pump(const Duration(milliseconds: 8));
  }
  if (then != null) {
    await g.moveTo(tester.getCenter(_plus) + then);
    await tester.pump(const Duration(milliseconds: 50));
  }
  await g.up();
  await tester.pump();
}

void main() {
  setUp(Gestures.resetForTest);

  group('hold +', () {
    testWidgets('a tap is a tap', (t) async {
      final bar = _Bar();
      await bar.pump(t);
      await t.tap(_plus);
      await _wait(t, 400);
      expect((bar.taps, bar.picked.length), (1, 0));
      expect(_drops, findsNothing);
    });

    testWidgets('let go towards a drop picks it, short of it too', (t) async {
      final bar = _Bar();
      for (final (by, drop) in [
        (const Offset(0, -144), QuickAdd.expense),
        (const Offset(0, -60), QuickAdd.expense),
        (const Offset(-50, -55), QuickAdd.loan),
        (const Offset(-60, 4), QuickAdd.split),
      ]) {
        await bar.pump(t);
        await _drag(t, by);
        expect(bar.picked.last, drop);
        bar.last!.close();
        await _wait(t);
        expect(_drops, findsNothing);
        expect(bar.open.value, isFalse);
      }
      expect(bar.taps, 0);
    });

    testWidgets('a flick needs no hold', (t) async {
      final bar = _Bar();
      await bar.pump(t);
      await _drag(t, const Offset(0, -90), holdMs: 10);
      expect(bar.picked, [QuickAdd.expense]);
    });

    testWidgets('back in the middle, or the wrong way, cancels', (t) async {
      final bar = _Bar();
      await bar.pump(t);
      await _drag(t, const Offset(0, -120), then: const Offset(0, -5));
      await _wait(t);
      expect(_drops, findsNothing);
      await _drag(t, const Offset(20, 60));
      await _wait(t);
      expect(_drops, findsNothing);
      expect((bar.taps, bar.picked.length), (0, 0));
    });

    testWidgets('held only, the drops stay to be tapped', (t) async {
      final bar = _Bar();
      await bar.pump(t);
      Future<void> hold() async {
        final g = await t.startGesture(t.getCenter(_plus));
        await t.pump(const Duration(milliseconds: 400));
        await g.up();
        await _wait(t);
        expect(_drops, findsOneWidget);
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'drawn, at rest');
      }

      await hold();
      final plus = t.getCenter(_plus);
      await t.tapAt(plus + const Offset(0, -144));
      expect(bar.picked, [QuickAdd.expense]);
      bar.last!.close();
      await _wait(t);
      await hold();
      await t.tapAt(const Offset(30, 100));
      await _wait(t);
      expect(_drops, findsNothing);
      await hold();
      await t.binding.handlePopRoute();
      await _wait(t);
      expect(_drops, findsNothing, reason: 'Back closes them');
      expect((bar.taps, bar.picked.length), (0, 1));
    });

    testWidgets('taken by the system, it closes', (t) async {
      final bar = _Bar();
      await bar.pump(t);
      final g = await t.startGesture(t.getCenter(_plus));
      await t.pump(const Duration(milliseconds: 400));
      await g.moveBy(const Offset(0, -100));
      await g.cancel();
      await _wait(t);
      expect(_drops, findsNothing);
      expect(bar.picked, isEmpty);
      // Gone from the tree while open.
      final h = await t.startGesture(t.getCenter(_plus));
      await t.pump(const Duration(milliseconds: 400));
      await t.pumpWidget(const SizedBox());
      await h.up();
      await t.pump();
      expect(t.takeException(), isNull);
      expect(bar.open.value, isFalse);
    });

    testWidgets('one to four drops, on small and wide phones', (t) async {
      final bar = _Bar();
      for (final size in [const Size(320, 568), _size, const Size(820, 1180)]) {
        for (var n = 1; n <= 4; n++) {
          final drops = QuickAdd.values.take(n).toList();
          await bar.pump(t, drops: drops, size: size);
          bar.picked.clear();
          final plus = t.getCenter(_plus);
          for (var i = 0; i < n; i++) {
            final g = await t.startGesture(plus);
            await t.pump(const Duration(milliseconds: 400));
            await g.up();
            await _wait(t);
            // Every drop lies on the screen, where its own pull leads.
            await _drag(t, Offset.zero, holdMs: 0);
            await t.tapAt(const Offset(2, 2));
            await _wait(t);
          }
          for (final (i, degrees) in switch (n) {
            1 => const [135],
            2 => const [105, 165],
            3 => const [90, 135, 180],
            _ => const [90, 120, 150, 180],
          }.indexed) {
            await _drag(t, Offset.fromDirection(-degrees * 3.14159 / 180, 90));
            expect(bar.picked.last, drops[i]);
            final at = bar.last!.origin;
            expect(at.dx, greaterThan(28), reason: '$n on $size');
            expect(at.dy, greaterThan(28));
            bar.last!.hide();
            await t.pump();
          }
        }
      }
    });

    testWidgets('reduced motion: no springs, same choices', (t) async {
      final bar = _Bar();
      await bar.pump(t, still: true);
      await _drag(t, const Offset(0, -90));
      expect(bar.picked, [QuickAdd.expense]);
      bar.last!.close();
      await t.pump();
      await t.pump();
      expect(_drops, findsNothing);
    });

    testWidgets('TalkBack finds the choices as actions', (t) async {
      final handle = t.ensureSemantics();
      await _Bar().pump(t);
      final labels = <String>{};
      void visit(SemanticsNode n) {
        for (final id in n.getSemanticsData().customSemanticsActionIds ?? []) {
          labels.add(CustomSemanticsAction.getAction(id)!.label!);
        }
        n.visitChildren((c) {
          visit(c);
          return true;
        });
      }

      visit(t.getSemantics(_plus));
      expect(labels, containsAll(['Add expense', 'Add loan', 'Split a bill']));
      handle.dispose();
    });
  });

  testWidgets('in the app each drop opens its page, and Back returns', (
    t,
  ) async {
    setSize(t, _size);
    SharedPreferences.setMockInitialValues({
      Gestures.dropsKey: ['expense', 'loan', 'split', 'group'],
    });
    await t.pumpWidget(const ExpenseApp());
    await t.pumpAndSettle();
    if (_plus.evaluate().isEmpty) {
      // Welcome.
      for (final word in ['Start', 'Get started', 'Skip', 'Continue']) {
        final f = find.text(word);
        if (f.evaluate().isNotEmpty) {
          await t.tap(f.first);
          await t.pumpAndSettle();
        }
      }
    }
    for (final (degrees, page) in [
      (90, AddScreen),
      (120, AddLoanScreen),
      (150, QuickSplitScreen),
      (180, NewGroupScreen),
    ]) {
      await _drag(t, Offset.fromDirection(-degrees * 3.14159 / 180, 100));
      await _wait(t);
      expect(find.byType(page), findsOneWidget);
      expect(_drops, findsNothing);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(page), findsNothing);
      expect(_plus.hitTestable(), findsOneWidget);
    }
  });

  testWidgets('a lock while the drops are out leaves nothing behind', (
    t,
  ) async {
    setSize(t, _size);
    final store = await sampleStore(t, entries: false);
    final prefs = await SharedPreferences.getInstance();
    final vault = PinVault(prefs);
    await vault.setPin('1234');
    await prefs.setBool(Gestures.faceDownKey, true);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(const ExpenseApp());
    await t.pumpAndSettle();
    Future<void> enter() async {
      for (final d in '1234'.split('')) {
        await t.tap(find.text(d));
      }
      await t.pumpAndSettle();
    }

    await enter();
    final g = await t.startGesture(t.getCenter(_plus));
    await t.pump(const Duration(milliseconds: 400));
    await g.up();
    await _wait(t);
    expect(_drops, findsOneWidget);
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      PhoneMotion.channel.name,
      PhoneMotion.channel.codec.encodeMethodCall(const MethodCall('faceDown')),
      (_) {},
    );
    await t.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(_drops, findsNothing);
    await enter();
    expect(_plus.hitTestable(), findsOneWidget);
    expect(store.hidesAmounts, isFalse);
  });

  testWidgets('holding the eye shows amounts until it is let go', (t) async {
    setSize(t, _size);
    final store = await sampleStore(t);
    await store.setHideBalance(true);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(null, Brightness.dark),
          home: Scaffold(body: HomeScreen(onAdd: () {})),
        ),
      ),
    );
    await t.pumpAndSettle();
    final eye = find.byKey(const Key('home-balance-eye'));
    final lent = find.textContaining('1,200');
    expect(lent, findsNothing);

    Future<void> hold({required bool shows}) async {
      final g = await t.startGesture(t.getCenter(eye));
      await t.pump(const Duration(milliseconds: 260));
      await t.pumpAndSettle();
      expect(lent, shows ? findsWidgets : findsNothing);
      expect(store.hidesAmounts, isTrue, reason: 'nothing is saved');
      await g.up();
      await t.pumpAndSettle();
      expect(lent, findsNothing);
    }

    await hold(shows: true);
    Gestures.peek.value = false;
    await hold(shows: false);
    await t.tap(eye);
    await t.pumpAndSettle();
    expect(store.hidesAmounts, isFalse, reason: 'a tap is still a tap');
    expect(lent, findsWidgets);
  });

  testWidgets('the eye of a header stays under the finger', (t) async {
    setSize(t, _size);
    final store = await sampleStore(t);
    await store.setHideBalance(true);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(null, Brightness.dark),
          home: const Scaffold(body: HistoryScreen()),
        ),
      ),
    );
    await t.pumpAndSettle();
    final eye = find.byKey(const Key('header-show-amounts'));
    final g = await t.startGesture(t.getCenter(eye));
    await t.pump(const Duration(milliseconds: 260));
    await t.pumpAndSettle();
    expect((store.hideBalance, store.hidesAmounts), (false, true));
    expect(eye, findsOneWidget);
    await g.up();
    await t.pumpAndSettle();
    expect(store.hideBalance, isTrue);
    await t.tap(eye);
    await t.pumpAndSettle();
    expect(store.hidesAmounts, isFalse);
    expect(eye, findsNothing);
  });

  testWidgets('the Gestures page switches and remembers', (t) async {
    setSize(t, const Size(393, 1600));
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Gestures.load(prefs);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      PhoneMotion.channel,
      (call) async => call.method == 'supported' ? true : null,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        PhoneMotion.channel,
        null,
      ),
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(null, Brightness.dark),
        home: GesturesScreen(vault: PinVault(prefs)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Hold + shows · 3 of 4'), findsOneWidget);
    expect(find.text('Face down to hide'), findsOneWidget, reason: 'no PIN');

    Future<void> tap(String key) async {
      await t.tap(find.byKey(Key(key)));
      await t.pumpAndSettle();
    }

    await tap('gestures-drop-messages');
    expect(find.text('Hold + shows · 4 of 4'), findsOneWidget);
    await tap('gestures-drop-qr');
    expect(find.textContaining('Up to 4'), findsOneWidget);
    for (final id in ['expense', 'loan', 'split']) {
      await tap('gestures-drop-$id');
    }
    await tap('gestures-drop-messages');
    expect(Gestures.drops.value, [QuickAdd.messages], reason: 'one stays');
    await tap('gestures-shake');
    await tap('gestures-face-down');
    await tap('gestures-peek');
    await tap('gestures-hold-add');
    expect(find.byKey(const Key('gestures-drop-qr')), findsNothing);

    Gestures.resetForTest();
    Gestures.load(prefs);
    expect(Gestures.drops.value, [QuickAdd.messages]);
    expect(
      [
        Gestures.shake.value,
        Gestures.faceDown.value,
        Gestures.peek.value,
        Gestures.holdAdd.value,
      ],
      [true, true, false, false],
    );
  });

  test('a broken or unknown saved list still gives usable drops', () async {
    SharedPreferences.setMockInitialValues({
      Gestures.dropsKey: ['nope', 'bill', 'bill', 'qr'],
    });
    Gestures.load(await SharedPreferences.getInstance());
    expect(Gestures.drops.value, [QuickAdd.bill, QuickAdd.qr]);
  });
}
