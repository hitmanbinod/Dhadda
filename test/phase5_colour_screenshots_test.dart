// Before/after colour captures for Phase 5. Run twice with
// --dart-define=SHOT_TAG=before and =after. Output:
// build/visual_checks/phase5/<tag>_<name>_<brightness>.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/sync_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/event_thread_card.dart';
import 'package:expense/widgets/range_picker_dialog.dart';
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
      date: DateTime(2026, 12, 10, 12),
      note: 'Lunch',
      mode: 'cash',
      projectId: store.projects.first.id,
    );
    return store;
  }

  Future<void> write(
    WidgetTester tester,
    GlobalKey key,
    String name,
    Brightness brightness,
  ) async {
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = Directory('build/visual_checks/phase5');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${tag}_${name}_${brightness.name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('range dialog: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();
      final key = GlobalKey(debugLabel: 'shot-$tag');
      BuildContext? navContext;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(seed, brightness),
              home: Scaffold(
                body: Builder(
                  builder: (ctx) {
                    navContext = ctx;
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          ),
        ),
      );
      showRangePickerDialog(
        context: navContext!,
        initialStart: DateTime(2026, 12, 10),
        initialEnd: DateTime(2026, 12, 25),
      );
      await write(tester, key, 'range_dialog', brightness);
    });

    testWidgets('sync linked: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();
      store.linkId = 'peer-1';
      store.linkPin = '1234';
      store.linkPeer = 'My laptop';
      final key = GlobalKey(debugLabel: 'shot-$tag');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(seed, brightness),
              home: const SyncScreen(),
            ),
          ),
        ),
      );
      await write(tester, key, 'sync_linked', brightness);
    });

    testWidgets('add edit badge: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();
      final key = GlobalKey(debugLabel: 'shot-$tag');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(seed, brightness),
              home: AddScreen(
                onSaved: () {},
                txn: store.transactions.first,
              ),
            ),
          ),
        ),
      );
      await tester.longPress(find.byKey(const ValueKey('category-food')));
      await tester.pumpAndSettle();
      expect(find.text('Drag to reorder'), findsOneWidget);
      await write(tester, key, 'add_badge', brightness);
    });

    testWidgets('event glyph: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(420, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();
      final project = store.projects.first;
      final key = GlobalKey(debugLabel: 'shot-$tag');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(seed, brightness),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(20),
                  child: EventThreadCard(
                    store: store,
                    project: project,
                    txns: store.projectTxns(project.id).toList(),
                    expanded: true,
                    onToggle: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await write(tester, key, 'event_glyph', brightness);
    });
  }
}
