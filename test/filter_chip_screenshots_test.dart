// Visual check PNGs for the History filter-chip row with "Expense" active,
// in light and dark, with and without its menu open. These are for visual
// review: structural assertions live in app_filter_chip_test.dart and
// history_event_card_test.dart.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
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

  Future<void> capture(WidgetTester tester, String name) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('chip-shot-boundary')),
    );
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = Directory('build/visual_checks/filter_chips');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('History chip row: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({});
      final store = ExpenseStore();
      await store.load();
      final tag = brightness.name;

      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('chip-shot-boundary'),
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(const Color(0xFF009688), brightness),
              home: const Scaffold(body: HistoryScreen()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Set the type filter to Expense.
      await tester.tap(find.text('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      await capture(tester, 'active_$tag');

      // Reopen that chip's menu; the label must stay crisp and undoubled.
      await tester.tap(find.byWidgetPredicate(
        (w) => w is AppFilterChip && w.label == 'Expense',
      ));
      await tester.pumpAndSettle();
      await capture(tester, 'menu_$tag');
    });
  }
}
