// Before/after visuals for Phase 3 approvals. Run with --dart-define=SHOT_TAG=
// before / after. Add selector is captured at 360dp and 1.3x text; the event
// header is captured at 1.0x so the tile tint is easy to compare.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/screens/add_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/event_thread_card.dart';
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

  const tag = String.fromEnvironment('SHOT_TAG', defaultValue: 'capture');
  const seed = Color(0xFF009688);

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    await store.addProject('Weekend', 'Trip');
    await store.addTransaction(
      type: 'expense',
      amount: 750,
      categoryId: 'food',
      date: DateTime(2026, 11, 12, 12),
      note: 'Lunch',
      mode: 'cash',
    );
    await store.addTransaction(
      type: 'expense',
      amount: 1500,
      categoryId: 'shopping',
      date: DateTime(2026, 11, 13, 12),
      note: 'Groceries',
      mode: 'card',
    );
    return store;
  }

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    ExpenseStore store,
    Widget child,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(seed, brightness),
          home: Scaffold(body: RepaintBoundary(key: key, child: child)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = Directory('build/visual_checks/phase3');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${tag}_${name}_${brightness.name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('Add selector 360dp / 1.3x: ${brightness.name}', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      final store = await seeded();
      await capture(
        tester,
        'add_360_1.3x',
        brightness,
        store,
        SizedBox(width: 360, child: AddScreen(onSaved: () {})),
      );
    });

    testWidgets('Add selector 360dp / 1.0x: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      final store = await seeded();
      await capture(
        tester,
        'add_360_1.0x',
        brightness,
        store,
        SizedBox(width: 360, child: AddScreen(onSaved: () {})),
      );
    });

    testWidgets('Event header tile: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(420, 700);
      addTearDown(tester.view.resetPhysicalSize);
      final store = await seeded();
      final project = store.projects.first;
      await capture(
        tester,
        'event_header',
        brightness,
        store,
        SizedBox(
          width: 420,
          child: EventThreadCard(
            store: store,
            project: project,
            txns: store.projectTxns(project.id).toList(),
            expanded: true,
            onToggle: () {},
          ),
        ),
      );
    });
  }
}
