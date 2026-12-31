// The header moves the same way on all four tabs: the large title and the
// buttons beside it glide up into the bar with the scroll, without a jump, and
// Home's 3 dots turn into the avatar. Every step is driven by a held finger, so what
// is measured is what the scroll does, not a snap.
import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/theme/top_bar_tokens.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:expense/widgets/loading_placeholder.dart';
import 'package:expense/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;

const _width = 412.0;
const _edge = _width - TopBarTokens.horizontalPadding;
const _range = TopBarTokens.collapseRange;

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(_width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Widget _app(ExpenseStore store, Widget home) =>
    ChangeNotifierProvider<ExpenseStore>.value(
      value: store,
      child: MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: home,
      ),
    );

Future<void> _pumpShell(WidgetTester tester) async {
  _phone(tester);
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await tester.runAsync(store.load);
  final now = DateTime.now().millisecondsSinceEpoch;
  store.transactions = [
    for (var i = 0; i < 14; i++)
      Txn(
        id: 'today$i',
        type: 'expense',
        amount: 100.0 + i,
        categoryId: store.categories.first.id,
        date: now,
      ),
    ...synthetic(store),
  ];
  store.loans = [
    for (var i = 0; i < 40; i++)
      Loan(
        id: 'l$i',
        person: 'Person $i',
        lent: 1000.0 + i,
        dateLent: now - i * 86400000,
        ledgerId: store.currentLedgerId,
      ),
  ];
  await tester.pumpWidget(_app(store, const RootShell()));
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String tab) async {
  await tester.tap(find.byKey(Key('nav-$tab')));
  await tester.pumpAndSettle();
}

/// The open tab's own scroll position.
ScrollPosition _position(WidgetTester tester) => tester
    .widget<CollapsingTopBar>(find.byType(CollapsingTopBar))
    .controller
    .position;

Finder _title(String tab) => tab == 'home'
    ? find.byKey(const Key('home-month-title'))
    : find.descendant(
        of: find.byType(CollapsingTopBar),
        matching: find.text(
          const {
            'history': 'History',
            'insights': 'Insights',
            'ledger': 'Ledger',
          }[tab]!,
        ),
      );

/// Puts a finger down past the touch slop, so that from here on the list
/// follows it one to one.
Future<TestGesture> _hold(WidgetTester tester) async {
  final g = await tester.startGesture(const Offset(_width / 2, 600));
  await g.moveBy(const Offset(0, -20));
  await tester.pump();
  return g;
}

const _tabs = ['home', 'history', 'insights', 'ledger'];

void main() {
  testWidgets('the title follows the finger evenly on every tab, both ways', (
    tester,
  ) async {
    await _pumpShell(tester);
    for (final tab in _tabs) {
      await _open(tester, tab);
      final title = _title(tab);
      final rest = tester.getRect(title);
      expect(rest.center.dy, closeTo(104, 1), reason: tab);
      // Home's month keeps its 28sp; the other three are 38sp.
      final size = tab == 'home' ? 28 : 38;
      final buttons = find.descendant(
        of: find.byType(CollapsingTopBar),
        matching: find.byType(ProfileAvatar),
      );
      final g = await _hold(tester);
      expect(_position(tester).pixels, 0, reason: tab);

      const step = 4.0;
      final steps = _range ~/ step;
      Future<void> check(int i) async {
        await tester.pump();
        final at = _position(tester).pixels;
        expect(at, closeTo(i * step, 0.01), reason: '$tab step $i');
        final now = tester.getRect(title);
        final where = '$tab at $at';
        // The same share of the way up and of the shrink.
        expect(
          now.center.dy,
          // The large titles start 1dp low, level with the icons.
          closeTo(rest.center.dy - 76 * at / _range, tab == 'home' ? 0.5 : 1),
          reason: where,
        );
        // On the three tabs the avatar stays on the title's line.
        if (tab != 'home') {
          expect(
            tester.getCenter(buttons).dy,
            closeTo(now.center.dy, TopBarTokens.titleDrop),
            reason: where,
          );
        }
        expect(
          now.height / rest.height,
          closeTo(1 - (1 - 20 / size) * at / _range, 0.001),
          reason: where,
        );
        final outdent = tab == 'home' ? 0 : TopBarTokens.titleOutdent;
        expect(
          now.left,
          closeTo(
            TopBarTokens.horizontalPadding - outdent * (1 - at / _range),
            // The test font is wide: a long title is shrunk, and this with it.
            outdent == 0 ? 0.01 : 0.2,
          ),
        );
        expect(
          tester.getSize(find.byKey(CollapsingTopBar.surfaceKey)).height,
          closeTo(TopBarTokens.expandedHeight - at, 0.01),
          reason: where,
        );
      }

      for (var i = 1; i <= steps; i++) {
        await g.moveBy(const Offset(0, -step));
        await check(i);
      }
      // Past the collapse the title stands still.
      final collapsed = tester.getRect(title);
      await g.moveBy(const Offset(0, -20));
      await tester.pump();
      expect(tester.getRect(title), collapsed, reason: tab);
      await g.moveBy(const Offset(0, 20));
      for (var i = steps - 1; i >= 0; i--) {
        await g.moveBy(const Offset(0, step));
        await check(i);
      }
      await g.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('what slides under the bar waits for the title', (tester) async {
    await _pumpShell(tester);
    for (final (tab, key) in const [
      ('history', Key('history-search')),
      ('insights', Key('insights-period')),
    ]) {
      await _open(tester, tab);
      double opacity() => tester
          .widget<Opacity>(
            find
                .ancestor(of: find.byKey(key), matching: find.byType(Opacity))
                .first,
          )
          .opacity;
      final g = await _hold(tester);
      await g.moveBy(const Offset(0, -_range));
      await tester.pump();
      expect(opacity(), 1, reason: '$tab: the title has just arrived');
      await g.moveBy(const Offset(0, -20));
      await tester.pump();
      expect(opacity(), lessThan(1), reason: tab);
      await g.up();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a half scroll settles to one end on every tab', (tester) async {
    await _pumpShell(tester);
    for (final tab in _tabs) {
      await _open(tester, tab);
      for (final (by, end) in const [(24.0, 0.0), (55.0, _range)]) {
        _position(tester).jumpTo(0);
        await tester.pumpAndSettle();
        final g = await _hold(tester);
        await g.moveBy(Offset(0, -by));
        await tester.pump(const Duration(milliseconds: 400));
        expect(_position(tester).pixels, closeTo(by, 0.01), reason: tab);
        await g.up();
        // One snap, one way: it never turns back or overshoots.
        var last = _position(tester).pixels;
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final now = _position(tester).pixels;
          expect(
            end == 0 ? now <= last : now >= last,
            isTrue,
            reason: '$tab released at $by went from $last to $now',
          );
          last = now;
        }
        await tester.pumpAndSettle();
        expect(_position(tester).pixels, end, reason: '$tab released at $by');
      }
    }
  });

  testWidgets("Home's month has the same room above and below it", (
    tester,
  ) async {
    await _pumpShell(tester);
    final avatar = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('home-profile')),
        matching: find.byType(ProfileAvatar),
      ),
    );
    final month = tester.getCenter(_title('home')).dy;
    // The capitals of a 28sp title are 20dp high.
    final above = month - 10 - avatar.bottom;
    final below = TopBarTokens.expandedHeight - (month + 10);
    expect(above, closeTo(below, 0.5));
    // The account icon is one 48dp step from the dots, on one line with them
    // and the avatar.
    final account = tester.getCenter(
      find.byKey(const Key('home-account-switch')),
    );
    final dots = tester.getCenter(find.byKey(const Key('home-more')));
    expect(dots.dx - account.dx, closeTo(TopBarTokens.actionTap, 0.01));
    expect(account.dy, closeTo(avatar.center.dy, 0.01));
    expect(dots.dy, closeTo(avatar.center.dy, 0.01));
  });

  testWidgets('Back closes an open menu and stays on the page', (tester) async {
    await _pumpShell(tester);
    var left = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') left++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final settings = find.text('Settings').hitTestable();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const Key('home-more')));
      await tester.pumpAndSettle();
      expect(settings, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(settings, findsNothing);
      expect(left, 0, reason: 'the app stays open');
    }
    // With no menu open, Back leaves the app as before.
    await tester.binding.handlePopRoute();
    expect(left, 1);
  });

  testWidgets("Home's 3 dots turn into the avatar, which opens the same menu", (
    tester,
  ) async {
    await _pumpShell(tester);
    final greeting = find.byKey(const Key('home-profile'));
    final dots = find.byKey(const Key('home-more'));
    final avatar = find.byKey(const Key('home-more-avatar'));
    final account = find.byKey(const Key('home-account-switch'));
    double opacity(Finder f) => tester
        .widget<Opacity>(
          find.ancestor(of: f, matching: find.byType(Opacity)).first,
        )
        .opacity;

    Future<List<String>> menu(Finder button) async {
      await tester.tap(button);
      await tester.pumpAndSettle();
      final labels = [
        for (final label in const [
          'Edit home',
          'Plan',
          'QR cards',
          'Scan messages',
          'Link to PC',
          'Settings',
        ])
          if (find.text(label).hitTestable().evaluate().isNotEmpty) label,
      ];
      await tester.tapAt(const Offset(40, 800));
      await tester.pumpAndSettle();
      return labels;
    }

    // At rest: the avatar and greeting on the left, the dots on the right.
    expect(greeting.hitTestable(), findsOneWidget);
    expect(dots.hitTestable(), findsOneWidget);
    expect(avatar.hitTestable(), findsNothing);
    final dotsMenu = await menu(dots);
    expect(dotsMenu, hasLength(6));

    final accountRect = tester.getRect(account);
    final g = await _hold(tester);
    for (var at = 4.0; at <= _range; at += 4) {
      await g.moveBy(const Offset(0, -4));
      await tester.pump();
      final t = at / _range;
      final where = 'at $at';
      expect(opacity(greeting), closeTo((1 - 2 * t).clamp(0, 1), 0.001));
      expect(opacity(dots), closeTo((1 - 2 * t).clamp(0, 1), 0.001));
      expect(opacity(avatar), closeTo((2 * t - 1).clamp(0, 1), 0.001));
      // It rises with its row, and moves over for the avatar.
      expect(
        tester.getRect(account).top,
        closeTo(accountRect.top - 26 * t, 0.01),
        reason: where,
      );
      expect(
        tester.getRect(account).left,
        closeTo(
          accountRect.left -
              (TopBarTokens.avatarGap + TopBarTokens.restEndShift) * t,
          0.01,
        ),
        reason: where,
      );
    }
    await g.up();
    await tester.pumpAndSettle();

    // Scrolled: only the avatar, on the 20dp edge.
    expect(greeting.hitTestable(), findsNothing);
    expect(dots.hitTestable(), findsNothing);
    final picture = tester.getRect(
      find.descendant(of: avatar, matching: find.byType(ProfileAvatar)),
    );
    expect(picture.right, closeTo(_edge, 0.01));
    expect(picture.width, DesignTokens.homeAvatar);
    expect(await menu(avatar), dotsMenu);

    // Back at the top everything is where it was.
    _position(tester).jumpTo(0);
    await tester.pumpAndSettle();
    expect(greeting.hitTestable(), findsOneWidget);
    expect(dots.hitTestable(), findsOneWidget);
    expect(avatar.hitTestable(), findsNothing);
  });

  testWidgets('the loading placeholders stand where the header will be', (
    tester,
  ) async {
    _phone(tester);
    SharedPreferences.setMockInitialValues({});
    for (final screen in <Widget>[
      HomeScreen(onAdd: () {}),
      const HistoryScreen(),
      const InsightsScreen(),
      const LentScreen(),
    ]) {
      final where = '${screen.runtimeType}';
      await tester.pumpWidget(
        _app(ExpenseStore(), Scaffold(key: UniqueKey(), body: screen)),
      );
      await tester.pump(const Duration(milliseconds: 250));
      final title = find.byType(LoadingTitle);
      expect(tester.getRect(title).bottom, TopBarTokens.expandedHeight,
          reason: where);
      expect(
        tester
            .getCenter(
              find
                  .descendant(of: title, matching: find.byType(LoadingBlock))
                  .first,
            )
            .dy,
        104,
        reason: where,
      );
    }
    await tester.pumpWidget(const SizedBox());
  });
}
