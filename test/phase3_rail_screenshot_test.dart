// Wide-layout NavigationRail visual check for Phase 3a. Run with
// --dart-define=SHOT_TAG=before / after.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (!dir.existsSync()) return;
    final loader = FontLoader('Roboto');
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.ttf') || f.path.contains('condensed')) continue;
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
    final icons = File('${dir.path}/materialicons-regular.otf');
    if (icons.existsSync()) {
      final iconLoader = FontLoader('MaterialIcons');
      final bytes = await icons.readAsBytes();
      iconLoader.addFont(Future.value(ByteData.view(bytes.buffer)));
      await iconLoader.load();
    }
  });

  const tag = String.fromEnvironment('SHOT_TAG', defaultValue: 'capture');

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('wide rail: ${brightness.name}', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(
        tester.platformDispatcher.clearPlatformBrightnessTestValue,
      );
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});

      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(key: key, child: const ExpenseApp()),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
      final data = await tester.runAsync(
        () async => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      expect(data, isNotNull);
      final out = Directory('build/visual_checks/phase3');
      if (!out.existsSync()) out.createSync(recursive: true);
      File('${out.path}/${tag}_rail_${brightness.name}.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}
