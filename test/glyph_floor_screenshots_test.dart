// Before/after captures for the glyph contrast floor. Run twice with
// --dart-define=SHOT_TAG=before and =after.
// Output: build/visual_checks/glyph_floor/<tag>_<name>_<brightness>.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/menu_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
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
    final project = await store.addProject('Weekend trip', 'Hills');
    await store.addTransaction(
      type: 'expense',
      amount: 750,
      categoryId: 'food',
      date: DateTime(2026, 12, 10, 12),
      note: 'Lunch',
      mode: 'cash',
      projectId: project,
    );
    await store.addTransaction(
      type: 'expense',
      amount: 250,
      categoryId: 'travel',
      date: DateTime(2026, 12, 11, 12),
      note: 'Bus',
      mode: 'card',
      projectId: project,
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
    final out = Directory('build/visual_checks/glyph_floor');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${tag}_${name}_${brightness.name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  Widget swatchStrip(Brightness brightness) {
    final colors = AppTheme.build(seed, brightness).extension<AppColors>()!;
    final saved = [
      for (final value in kColorChoices) Color(value),
      ...DesignTokens.category,
    ];
    Widget cell(Color c) {
      final tile = Color.alphaBlend(c.withValues(alpha: 0.14), colors.card);
      final fixed = glyphColorOnTile(c, tile, brightness);
      return SizedBox(
        width: 170,
        height: 40,
        child: Row(
          children: [
            SizedBox(
              width: 66,
              child: Text(
                '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
                style: const TextStyle(fontSize: 9),
              ),
            ),
            _glyphTile(tile, c),
            const SizedBox(width: 4),
            _glyphTile(tile, fixed),
          ],
        ),
      );
    }

    return DefaultTextStyle(
      style: TextStyle(color: colors.textPrimary, fontSize: 10),
      child: Container(
        color: colors.card,
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('saved glyph                 adjusted glyph'),
            const SizedBox(height: 4),
            for (var i = 0; i < saved.length; i += 2)
              Row(
                children: [
                  cell(saved[i]),
                  cell(saved[i + 1]),
                ],
              ),
          ],
        ),
      ),
    );
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('Home: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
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
              home: Scaffold(
                body: HomeScreen(onAdd: () {}, onSync: () async => 'Up to date.'),
              ),
            ),
          ),
        ),
      );
      await write(tester, key, 'home', brightness);
    });

    testWidgets('Add expense and category picker: ${brightness.name}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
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
              home: AddScreen(onSaved: () {}),
            ),
          ),
        ),
      );
      await write(tester, key, 'add_expense', brightness);
      await tester.longPress(find.byKey(const ValueKey('category-food')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('category-food')));
      await write(tester, key, 'category_picker', brightness);
    });

    testWidgets('Insights: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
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
              home: const Scaffold(body: InsightsScreen()),
            ),
          ),
        ),
      );
      await write(tester, key, 'insights', brightness);
    });

    testWidgets('Settings: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();
      final engine = LinkEngine(store);
      addTearDown(engine.stop);
      final key = GlobalKey(debugLabel: 'shot-$tag');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(seed, brightness),
              home: MenuScreen(engine: engine),
            ),
          ),
        ),
      );
      await write(tester, key, 'settings', brightness);
    });

    testWidgets('Event card: ${brightness.name}', (tester) async {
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
      await write(tester, key, 'event_card', brightness);
    });

    testWidgets('Swatch strip: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key = GlobalKey(debugLabel: 'shot-$tag');
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            theme: AppTheme.build(seed, brightness),
            home: swatchStrip(brightness),
          ),
        ),
      );
      await write(tester, key, 'swatch_strip', brightness);
    });
  }
}

Widget _glyphTile(Color tile, Color glyph) => Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: tile, borderRadius: BorderRadius.circular(8)),
      child: Icon(Icons.star, size: 16, color: glyph),
    );
