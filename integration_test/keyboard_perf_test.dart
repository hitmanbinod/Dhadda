// Keyboard open/close smoothness on a real device, with 500 synthetic entries.
//
// Run in profile mode (debug timings are meaningless). It installs as
// com.dhadda.expense.bench, apart from the .dev and production apps:
//   flutter build apk --profile --target-platform android-arm64 \
//     --android-project-arg bench=true -t integration_test/keyboard_perf_test.dart
// Each case prints one line, `PERF kb <case> {json}`, then `PERF kb done`.
//   frames      frames drawn while the keyboard opened and closed
//   dropped     vsync slots that showed no new frame while it moved
//   build_*     UI-thread build/layout time per frame (ms)
//   raster_*    raster-thread time per frame (ms)
//   inset       keyboard height seen (0 means it never came up)
//
// Data stays in memory: the synthetic entries are never saved.
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print
import 'dart:convert';
import 'dart:math' as math;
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

double _round(double v) => (v * 100).round() / 100;

Map<String, Object> _summary(List<FrameTiming> frames, double refreshHz) {
  final slot = 1e6 / refreshHz; // microseconds per vsync
  final builds = [for (final f in frames) f.buildDuration.inMicroseconds / 1000]
    ..sort();
  final rasters = [
    for (final f in frames) f.rasterDuration.inMicroseconds / 1000,
  ]..sort();
  var dropped = 0;
  for (var i = 1; i < frames.length; i++) {
    final gap =
        frames[i].timestampInMicroseconds(FramePhase.rasterFinish) -
        frames[i - 1].timestampInMicroseconds(FramePhase.rasterFinish);
    if (gap > 100000) continue; // the keyboard was at rest
    dropped += ((gap / slot).round() - 1).clamp(0, 1000);
  }
  double avg(List<double> xs) =>
      xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;
  return {
    'frames': frames.length,
    'dropped': dropped,
    'build_avg': _round(avg(builds)),
    'build_p90': _round(_pct(builds, .9)),
    'build_p99': _round(_pct(builds, .99)),
    'raster_avg': _round(avg(rasters)),
    'raster_p90': _round(_pct(rasters, .9)),
    'raster_p99': _round(_pct(rasters, .99)),
  };
}

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('keyboard smoothness', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    store.transactions = synthetic(store).take(500).toList();
    final refreshHz = PlatformDispatcher.instance.displays.first.refreshRate;

    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: kRootNavigatorKey,
          theme: AppTheme.build(Color(store.accent), Brightness.dark),
          home: const RootShell(),
        ),
      ),
    );
    await _wait(2000);

    Future<void> measure(String name, Finder field) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await _wait(1200);
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> t) => frames.addAll(t);
      SchedulerBinding.instance.addTimingsCallback(collect);
      var inset = 0.0;
      for (var i = 0; i < 5; i++) {
        await tester.tap(field);
        await _wait(900);
        inset = math.max(inset, tester.view.viewInsets.bottom);
        FocusManager.instance.primaryFocus?.unfocus();
        await _wait(900);
      }
      // Timings arrive in batches; let the last batch land.
      await _wait(1200);
      SchedulerBinding.instance.removeTimingsCallback(collect);
      final result = {..._summary(frames, refreshHz), 'inset': inset.round()};
      print('PERF kb $name ${jsonEncode(result)}');
    }

    await tester.tap(find.byKey(const Key('nav-history')));
    await _wait(1200);
    await measure('history-search', find.byKey(const Key('history-search')));

    await tester.tap(find.byKey(const Key('home-add')));
    await _wait(1500);
    await measure('add-amount', find.byKey(const Key('amount-value')));

    print('PERF kb done');
  });
}
