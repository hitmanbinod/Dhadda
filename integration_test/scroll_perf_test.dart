// Scroll smoothness benchmark on a real device, with 10k synthetic entries.
// Flings and slowly drags each tab and records real frame timings.
//
// Run in profile mode (debug timings are meaningless):
//   flutter run --profile -t integration_test/scroll_perf_test.dart -d <id>
// Each tab prints one line: `PERF <variant> <tab> {json}` with
//   fps        delivered frames per second while content is moving
//   dropped    vsync slots that showed no new frame while moving
//   build_*    UI-thread build/layout time per frame (ms)
//   raster_*   raster-thread time per frame (ms); on Vulkan this includes
//              waiting for a swapchain image, so read it with fps/dropped
//
// Data stays in memory: the synthetic entries are never saved.
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print
import 'dart:convert';
import 'dart:ui';

import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;

double _pct(List<double> sorted, double p) =>
    sorted.isEmpty ? 0 : sorted[((sorted.length - 1) * p).round()];

Map<String, Object> _summary(List<FrameTiming> frames, double refreshHz) {
  final slot = 1e6 / refreshHz; // microseconds per vsync
  final builds = [for (final f in frames) f.buildDuration.inMicroseconds / 1000]
    ..sort();
  final rasters = [
    for (final f in frames) f.rasterDuration.inMicroseconds / 1000,
  ]..sort();
  var movingMicros = 0;
  var movingFrames = 0;
  var dropped = 0;
  for (var i = 1; i < frames.length; i++) {
    final gap =
        frames[i].timestampInMicroseconds(FramePhase.rasterFinish) -
        frames[i - 1].timestampInMicroseconds(FramePhase.rasterFinish);
    if (gap > 100000) continue; // idle between gestures, not a stutter
    movingMicros += gap;
    movingFrames++;
    dropped += ((gap / slot).round() - 1).clamp(0, 1000);
  }
  double r(double v) => (v * 100).round() / 100;
  return {
    'hz': r(refreshHz),
    'frames': frames.length,
    'fps': movingMicros == 0 ? 0 : r(movingFrames * 1e6 / movingMicros),
    'dropped': dropped,
    'build_avg': r(
      builds.isEmpty ? 0 : builds.reduce((a, b) => a + b) / builds.length,
    ),
    'build_p90': r(_pct(builds, .9)),
    'build_p99': r(_pct(builds, .99)),
    'raster_avg': r(
      rasters.isEmpty ? 0 : rasters.reduce((a, b) => a + b) / rasters.length,
    ),
    'raster_p90': r(_pct(rasters, .9)),
    'raster_p99': r(_pct(rasters, .99)),
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('scroll smoothness per tab', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    store.transactions = synthetic(store);
    final refreshHz = PlatformDispatcher.instance.displays.first.refreshRate;

    Future<void> mount(String variant) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseStore>.value(
          key: ValueKey(variant),
          value: store,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            navigatorKey: kRootNavigatorKey,
            theme: AppTheme.build(Color(store.accent), Brightness.light),
            home: const RootShell(),
          ),
        ),
      );
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 20),
      );
    }

    Future<void> measureTab(String variant, String tab) async {
      await tester.tap(find.byKey(Key('nav-$tab')));
      await tester.pumpAndSettle();
      final scrollable = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first;
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> t) => frames.addAll(t);
      SchedulerBinding.instance.addTimingsCallback(collect);
      for (var i = 0; i < 3; i++) {
        await tester.fling(scrollable, const Offset(0, -500), 2500);
        await tester.pumpAndSettle();
      }
      for (var i = 0; i < 3; i++) {
        await tester.fling(scrollable, const Offset(0, 500), 2500);
        await tester.pumpAndSettle();
      }
      // Slow drag: the case where every frame must be on time.
      await tester.timedDrag(
        scrollable,
        const Offset(0, -600),
        const Duration(seconds: 2),
      );
      await tester.pumpAndSettle();
      // Timings arrive in batches; let the last batch land.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      SchedulerBinding.instance.removeTimingsCallback(collect);
      print('PERF $variant $tab ${jsonEncode(_summary(frames, refreshHz))}');
    }

    await mount('app');
    for (final tab in const ['home', 'history', 'insights', 'ledger']) {
      await measureTab('app', tab);
    }
  });
}
