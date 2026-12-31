// Every main tab must scroll the same way: same physics, same snap, same fling, same overscroll, same collapsed
// title. Each tab is driven with identical gestures and the results must
// match. Run with `--dart-define=SCROLL_PROBE=true` to print the numbers.
// ignore_for_file: avoid_print, invalid_use_of_visible_for_testing_member
import 'package:expense/home_layout.dart';
import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:expense/widgets/app_screen.dart';
import 'package:expense/widgets/collapsing_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;

void main() {
  testWidgets('all main tabs scroll identically', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await tester.runAsync(store.load);
    // The gestures start mid screen and need a tappable row under them; with
    // Safe to spend shown, Home has a section title there instead.
    await tester.runAsync(
      () => store.setHomeLayout([
        for (final s in store.homeLayout)
          s.section == HomeSection.safeToSpend
              ? s.copyWith(visible: false)
              : s,
      ]),
    );
    final now = DateTime.now().millisecondsSinceEpoch;
    // Today always has rows down to the finger. Soon after midnight it would
    // have only a few, and the finger would land on a date heading.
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

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    List<ScrollableState> vertical() => tester
        .stateList<ScrollableState>(
          find.byWidgetPredicate(
            (w) =>
                w is Scrollable &&
                (w.axisDirection == AxisDirection.down ||
                    w.axisDirection == AxisDirection.up),
          ),
        )
        .toList();
    double offset() => vertical().fold(0.0, (s, v) => s + v.position.pixels);
    double bar() =>
        tester.getSize(find.byKey(CollapsingTopBar.surfaceKey)).height;
    Future<void> toTop() async {
      for (var pass = 0; pass < 3; pass++) {
        for (final s in vertical().reversed) {
          s.position.jumpTo(0);
        }
        await tester.pumpAndSettle();
      }
    }

    // The same row on every tab: Home's bar is one row taller.
    var y = 600.0;
    Offset centre() => Offset(206, y);

    final results = <String, Map<String, Object>>{};
    for (final tab in const ['home', 'history', 'insights', 'ledger']) {
      final r = results[tab] = <String, Object>{};
      y = tab == 'home' ? 600 : 544;
      await tester.tap(find.byKey(Key('nav-$tab')));
      await tester.pumpAndSettle();
      await toTop();
      final out = StringBuffer('PROBE $tab\n');
      r['titleScale'] =
          tester
              .widget<AppScreen>(find.byType(AppScreen))
              .titleScaleAtCollapsed ??
          'shared';
      r['physics'] = [
        for (final s in vertical()) '${s.position.physics.runtimeType}',
      ].join(',');
      r['scrollables'] = vertical().length;
      out.writeln(
        '  scrollables: ${[for (final s in vertical()) '${s.widget.runtimeType}/${s.position.physics.runtimeType}'
              '(${s.position.physics.parent?.runtimeType})'
              ' max=${s.position.maxScrollExtent.round()}']}',
      );
      out.writeln(
        '  at top: ${[for (final s in vertical()) s.position.pixels.round()]} bar=${bar().round()}',
      );
      out.writeln(
        '  overscroll: stretch=${find.byType(StretchingOverscrollIndicator).evaluate().length}'
        ' glow=${find.byType(GlowingOverscrollIndicator).evaluate().length}'
        ' refresh=${find.byType(RefreshIndicator).evaluate().length}',
      );

      // Collapse curve: one slow gesture in 10px steps.
      final g = await tester.startGesture(centre());
      await g.moveBy(const Offset(0, -20)); // past touch slop
      await tester.pump(const Duration(milliseconds: 50));
      final curve = <String>[];
      for (var i = 0; i < 14; i++) {
        await g.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 50));
        curve.add('${offset().round()}:${bar().round()}');
      }
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await tester.pumpAndSettle();
      out.writeln('  offset:bar ${curve.join(' ')}');
      r['curve'] = curve.join(' ');

      // Snap after a slow release mid-collapse.
      for (final dy in const [20.0, 45.0]) {
        await toTop();
        final s = await tester.startGesture(centre());
        await s.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 50));
        await s.moveBy(Offset(0, -dy));
        await tester.pump(const Duration(milliseconds: 400));
        await s.up();
        await tester.pumpAndSettle();
        out.writeln(
          '  release at ${dy.round()}: offset=${offset().round()} bar=${bar().round()}',
        );
        r['release$dy'] = '${offset().round()}/${bar().round()}';
      }

      // Fling: same gesture, how far does content travel and for how long.
      await toTop();
      final sw = Stopwatch()..start();
      var frames = 0;
      var scrollFrames = 0; // up to the last frame that moved the content
      var last = offset();
      await tester.flingFrom(centre(), const Offset(0, -150), 3000);
      while (tester.binding.hasScheduledFrame && frames < 600) {
        await tester.pump(const Duration(milliseconds: 16));
        frames++;
        if (offset() != last) {
          last = offset();
          scrollFrames = frames;
        }
      }
      sw.stop();
      out.writeln(
        '  fling 3000px/s: travelled=${offset().round()} frames=$frames scroll=$scrollFrames bar=${bar().round()}',
      );
      // A short tab (Home's dashboard) stops at its end; compare the rest.
      final maxExtent = vertical().first.position.maxScrollExtent;
      if (maxExtent > 2000) {
        r['fling'] = '${offset().round()}/$scrollFrames';
      }
      // A day total may still be rolling to its new number when the scroll
      // stops (that depends on the time of day), but nothing runs longer.
      expect(
        (frames - scrollFrames) * 16,
        lessThanOrEqualTo(DesignTokens.motionRollDuration + 48),
        reason: '$tab keeps animating after the fling',
      );

      // Overscroll at the top.
      await toTop();
      final o = await tester.startGesture(centre());
      await o.moveBy(const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 100));
      out.writeln(
        '  pull down at top: offset=${offset().round()} bar=${bar().round()}',
      );
      r['pull'] = '${offset().round()}/${bar().round()}';
      await o.up();
      await tester.pumpAndSettle();
      if (const bool.fromEnvironment('SCROLL_PROBE')) print(out);
    }

    final reference = results['ledger']!;
    for (final MapEntry(key: tab, value: r) in results.entries) {
      for (final MapEntry(:key, :value) in r.entries) {
        // Home's bar has a second row that scrolls away; the others stay 56dp
        // tall and settle over the control under them.
        if (const {'curve', 'pull', 'release20.0', 'release45.0'}
                .contains(key)) {
          final heights = RegExp(r'[:/](\d+)').allMatches('$value').map(
            (m) => m[1],
          );
          if (tab != 'home') {
            expect(heights.toSet(), {'56'}, reason: '$tab $key bar height');
          }
          final offsets = RegExp(r'(\d+)[:/]').allMatches('$value').map(
            (m) => int.parse(m[1]!),
          );
          if (key == 'release20.0') expect(offsets.single, 0, reason: tab);
          if (key == 'release45.0') {
            expect(offsets.single, inInclusiveRange(48, 56), reason: tab);
          }
          if (key == 'pull') expect(offsets.single, 0, reason: tab);
          continue;
        }
        if (key == 'fling' && !reference.containsKey('fling')) continue;
        expect(value, reference[key], reason: '$tab $key differs from ledger');
      }
    }
    expect(
      results['history']!['fling'],
      isNotNull,
      reason: 'History must be long enough to compare flings',
    );
  });
}
