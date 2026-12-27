// Smoothness of a tap that opens History, on a real phone: taps Home's Spent
// and an Insights category, comes back with Back, and records real frame
// timings. Run in profile mode:
//   flutter run --profile --android-project-arg bench=true \
//     -t integration_test/carry_perf_test.dart -d <id>
// Prints `PERF carry <name> {json}`; scroll_perf_test.dart explains the fields.
// Data stays in memory: the synthetic entries are never saved.
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print
import 'dart:convert';
import 'dart:ui';

import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/share_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_perf/ui_bench_test.dart' show synthetic;
import 'frame_summary.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('carry smoothness', semanticsEnabled: false, (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    store.transactions = synthetic(store);
    final refreshHz = PlatformDispatcher.instance.displays.first.refreshRate;
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: kRootNavigatorKey,
          theme: AppTheme.build(Color(store.accent), Brightness.light),
          home: const RootShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> measure(String name, Finder source) async {
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> t) => frames.addAll(t);
      SchedulerBinding.instance.addTimingsCallback(collect);
      for (var i = 0; i < 6; i++) {
        await tester.tap(source);
        await tester.pumpAndSettle();
        await binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      // Timings arrive in batches; let the last batch land.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      SchedulerBinding.instance.removeTimingsCallback(collect);
      print('PERF carry $name ${jsonEncode(frameSummary(frames, refreshHz))}');
    }

    await measure('home-spent', find.text('Spent').hitTestable().first);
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
    await measure('insights-category', row);
  });
}
