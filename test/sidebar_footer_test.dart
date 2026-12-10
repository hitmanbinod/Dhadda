// The wide-layout sidebar footer must read "Dhadda <version> · offline" with
// a real middle dot and no mojibake. Captures the wide layout for review.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/main.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/version.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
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

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('wide sidebar footer is clean text: ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await store.load();

      final key = GlobalKey(debugLabel: 'wide-footer');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(const Color(0xFF009688), brightness),
              home: const RootShell(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final footer = find.text('Dhadda $kAppVersion · offline');
      expect(footer, findsOneWidget);
      final data = tester.widget<Text>(footer).data!;
      for (final rune in data.runes) {
        expect(
          rune == 0x00B7 || (rune >= 0x20 && rune <= 0x7E),
          isTrue,
          reason:
              'U+${rune.toRadixString(16).toUpperCase()} is neither printable '
              'ASCII nor the middle dot: "$data"',
        );
      }

      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await tester.runAsync(() => boundary.toImage());
      final png = await tester.runAsync(
        () async => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      final out = Directory('build/visual_checks/sidebar_footer');
      if (!out.existsSync()) out.createSync(recursive: true);
      File('${out.path}/wide_footer_${brightness.name}.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
  }
}
