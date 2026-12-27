// Does downloading an update slow the app down? Flings History with nothing
// going on, then with a real download (network, disk, SHA-256, ring) running.
// Run in profile mode:
//   flutter run --profile --android-project-arg bench=true \
//     -t integration_test/update_perf_test.dart -d <id>
// Prints `PERF update <idle|downloading> {json}`; scroll_perf_test.dart
// explains the fields. The file comes from this phone, from its own isolate,
// at about 4 MB/s, which costs more than a real server would.
// ignore_for_file: invalid_use_of_visible_for_testing_member, avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/updates/update_controller.dart';
import 'package:expense/updates/update_download.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/update_support.dart' show testUpdate;
import '../test_perf/ui_bench_test.dart' show synthetic;
import 'frame_summary.dart';

const _size = 200 * 1000 * 1000;

Future<void> _serve(SendPort ready) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  ready.send(server.port);
  final chunk = Uint8List(64 * 1024);
  await for (final r in server) {
    r.response.contentLength = _size;
    try {
      for (var sent = 0; sent < _size; sent += chunk.length) {
        final left = _size - sent;
        r.response.add(
          left < chunk.length ? Uint8List.sublistView(chunk, 0, left) : chunk,
        );
        await r.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      await r.response.close();
    } catch (_) {
      // Cancelled at the end of the measurement.
    }
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('scrolling during a download', semanticsEnabled: false, (
    tester,
  ) async {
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
    await tester.tap(find.byKey(const Key('nav-history')));
    await tester.pumpAndSettle();

    Future<void> measure(String name) async {
      final list = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .hitTestable()
          .first;
      final frames = <FrameTiming>[];
      void collect(List<FrameTiming> t) => frames.addAll(t);
      SchedulerBinding.instance.addTimingsCallback(collect);
      for (final dy in const [-500.0, -500.0, -500.0, 500.0, 500.0, 500.0]) {
        await tester.fling(list, Offset(0, dy), 2500);
        await tester.pumpAndSettle();
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      SchedulerBinding.instance.removeTimingsCallback(collect);
      print('PERF update $name ${jsonEncode(frameSummary(frames, refreshHz))}');
    }

    await measure('warm-up');
    await measure('idle');

    final ready = ReceivePort();
    final dir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('update_perf'),
    );
    final server = await tester.runAsync(
      () => Isolate.spawn(_serve, ready.sendPort),
    );
    final port = await tester.runAsync(() => ready.first);
    var events = 0;
    final download = UpdateDownload.start(
      url: Uri.parse('http://127.0.0.1:$port/x.apk'),
      path: '${dir!.path}/x.apk',
      size: _size,
      sha256: 'a' * 64,
    );
    final sub = download.events.listen((e) {
      if (e is DownloadProgress) {
        events++;
        appUpdates.debugState = UpdateDownloading(
          testUpdate,
          testUpdate.size * e.received ~/ _size,
        );
      }
    });
    while (events == 0) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await measure('downloading');
    print('PERF update progress-events $events');
    await sub.cancel();
    download.cancel();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    server!.kill(priority: Isolate.immediate);
    appUpdates.debugState = const UpdateNone();
    await tester.pumpAndSettle();
    await tester.runAsync(() => dir.delete(recursive: true));
  });
}
