// Smoothness of a tap that opens History and of Home's card stack, on a real
// phone: taps Home's Spent and an Insights category, comes back with Back,
// swipes the stack both ways, and records real frame timings. Run in profile mode:
//   flutter run --profile --android-project-arg bench=true \
//     -t integration_test/carry_perf_test.dart -d <id>
// Prints `PERF carry <name> {json}`; scroll_perf_test.dart explains the fields.
// Data stays in memory: the synthetic entries are never saved.
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print
import 'dart:convert';
import 'dart:ui';

import 'package:expense/home_layout.dart';
import 'package:expense/main.dart';
import 'package:expense/models.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/whats_new.dart';
import 'package:expense/widgets/share_row.dart';
import 'package:expense/widgets/whats_new_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;
import 'frame_summary.dart';

/// Every stretch of motion as `length:` and its late frames, each as
/// `when+gap(build/raster)` in ms. A late frame at the very start is the wait
/// before the motion; one inside it is a stutter.
List<String> _late(List<FrameTiming> frames, double refreshHz) {
  int end(FrameTiming f) => f.timestampInMicroseconds(FramePhase.rasterFinish);
  final out = <String>[];
  var start = 0;
  var late = <String>[];
  for (var i = 1; i <= frames.length; i++) {
    final gap = i == frames.length
        ? 1 << 30
        : end(frames[i]) - end(frames[i - 1]);
    if (gap > 100000) {
      final length = (end(frames[i - 1]) - end(frames[start])) ~/ 1000;
      out.add('$length:[${late.join(',')}]');
      start = i;
      late = [];
    } else if (gap > 1.5e6 / refreshHz) {
      final f = frames[i];
      late.add(
        '${(end(f) - end(frames[start])) ~/ 1000}+${gap ~/ 1000}'
        '(${f.buildDuration.inMilliseconds}/${f.rasterDuration.inMilliseconds})',
      );
    }
  }
  return out;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('carry smoothness', semanticsEnabled: false, (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    // Small amounts: a total too long for the money bar glides for seconds and
    // would water down the numbers.
    store.transactions = [
      for (final t in synthetic(store))
        Txn(
          id: t.id,
          type: t.type,
          amount: (t.amount / 40).roundToDouble(),
          categoryId: t.categoryId,
          date: t.date,
          note: t.note,
          mode: t.mode,
          merchant: t.merchant,
        ),
    ];
    // First on Home, so that it is on screen without scrolling.
    final stacked = withHomeStack(store.homeLayout, [
      for (final s in store.homeLayout)
        if (s.section.stacks) s.section,
    ]);
    store.homeLayout = moveHomeSectionInLayout(
      stacked,
      homeRows(stacked).indexWhere((row) => row.first.stacked),
      1,
    );
    final refreshHz = PlatformDispatcher.instance.displays.first.refreshRate;
    Future<void> show(Brightness brightness) => tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: kRootNavigatorKey,
          theme: AppTheme.build(Color(store.accent), brightness),
          home: const RootShell(),
        ),
      ),
    );
    await show(Brightness.light);
    await tester.pumpAndSettle();

    Future<void> tapAndBack(Finder source) async {
      await tester.tap(source);
      await tester.pumpAndSettle();
      await binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    Future<void> measure(String name, Future<void> Function() round) async {
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> t) => frames.addAll(t);
      SchedulerBinding.instance.addTimingsCallback(collect);
      for (var i = 0; i < 6; i++) {
        await round();
      }
      // Timings arrive in batches; let the last batch land.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      SchedulerBinding.instance.removeTimingsCallback(collect);
      print('PERF carry $name ${jsonEncode(frameSummary(frames, refreshHz))}');
      print('PERF late $name ${_late(frames, refreshHz).join(' ')}');
    }

    await measure(
      'home-spent',
      () => tapAndBack(find.text('Spent').hitTestable().first),
    );
    await show(Brightness.dark);
    await tester.pumpAndSettle();
    await measure(
      'home-spent-dark',
      () => tapAndBack(find.text('Spent').hitTestable().first),
    );
    final deck = find.byKey(const Key('home-card-stack'));
    await tester.ensureVisible(deck);
    await tester.pumpAndSettle();
    await measure('stack-swipe', () async {
      for (final dx in [-220.0, 220.0]) {
        await tester.timedDrag(
          deck,
          Offset(dx, 0),
          const Duration(milliseconds: 220),
        );
        await tester.pumpAndSettle();
      }
    });
    await measure('whats-new', () async {
      showWhatsNewSheet(
        kRootNavigatorKey.currentContext!,
        version: latestWhatsNewVersion,
        items: whatsNewFor(latestWhatsNewVersion)!,
      );
      await tester.pumpAndSettle();
      await binding.handlePopRoute();
      await tester.pumpAndSettle();
    });
    await tester.tap(find.text('Insights').hitTestable().last);
    await tester.pumpAndSettle();
    final rows = find.byType(ShareRow);
    final row = rows.first;
    for (var i = 0; i < 20 && rows.hitTestable().evaluate().isEmpty; i++) {
      await tester.dragFrom(const Offset(190, 600), const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await measure('insights-category', () => tapAndBack(row));
  });
}
