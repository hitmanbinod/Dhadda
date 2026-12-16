// Visual check PNGs for the History event card and filter chips, in both
// themes: expanded/collapsed event, open three-dot menu, delete confirmation
// and an active filter chip. Structural assertions live in
// history_event_card_test.dart; these files are for visual review only.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/screens/history_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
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

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.setOneHanded(false);
    final now = DateTime.now();
    final projectId = await store.addProject('Chapakot night out', 'Weekend');
    for (var i = 0; i < 3; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 2500 + i * 100,
        categoryId: i == 1 ? 'food' : 'travel',
        date: DateTime(now.year, now.month, 14 - i, 12),
        note: const ['6 person stay package', 'Minmart Groceries', 'Jeep'][i],
        mode: i == 1 ? 'card' : 'cash',
        projectId: projectId,
      );
    }
    return store;
  }

  Future<void> capture(WidgetTester tester, String name) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('history-shot-boundary')),
    );
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = Directory('build/visual_checks/history_events');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('History visual check: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();
      final projectId = store.projects.first.id;

      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('history-shot-boundary'),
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

      final tag = brightness.name;
      await capture(tester, 'expanded_$tag');

      await tester.tap(find.byKey(ValueKey('event-title-$projectId')));
      await tester.pumpAndSettle();
      await capture(tester, 'collapsed_$tag');

      await tester.tap(find.byKey(ValueKey('event-title-$projectId')));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(ValueKey('event-title-$projectId')));
      await tester.pumpAndSettle();
      await capture(tester, 'menu_$tag');

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await capture(tester, 'delete_$tag');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Type'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      await capture(tester, 'active_chip_$tag');
    });
  }
}
