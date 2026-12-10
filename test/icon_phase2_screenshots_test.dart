// Before/after visual record for Phase 2. Run with
// --dart-define=SHOT_TAG=before and again with =after; PNGs land in
// build/visual_checks/icon_phase2. Structural assertions stay in the widget
// tests; these files are for visual review of category/event/payment icons.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/form/form_sheet.dart';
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
  const seedColor = Color(0xFF009688);

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    // Default categories are already seeded by load(). Add one category per
    // legacy code point plus an emoji category, so every glyph is on screen.
    for (final icon in kIconChoices) {
      final id = await store.addCategory('Legacy ${icon.codePoint}');
      await store.updateCategory(id, icon: icon.codePoint);
    }
    final emojiId = await store.addCategory('Emoji pick');
    await store.setCategoryEmoji(emojiId, '🚀');
    final now = DateTime.now();
    final projectId = await store.addProject('Trip', 'Weekend');
    await store.addTransaction(
      type: 'expense',
      amount: 1250,
      categoryId: 'food',
      date: DateTime(now.year, now.month, 12, 12),
      note: 'Lunch',
      mode: 'card',
      projectId: projectId,
    );
    return store;
  }

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    ExpenseStore store,
    Widget screen,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('phase2-shot'),
        child: ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(seedColor, brightness),
            home: Scaffold(body: screen),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('phase2-shot')),
    );
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = Directory('build/visual_checks/icon_phase2');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${tag}_${name}_${brightness.name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('Phase 2 screens: ${brightness.name}', (tester) async {
      final store = await seeded();
      await capture(
        tester,
        'home',
        brightness,
        store,
        HomeScreen(onAdd: () {}, onSync: () async => 'Up to date.'),
      );
      await capture(
        tester,
        'history',
        brightness,
        store,
        const HistoryScreen(),
      );
      await capture(
        tester,
        'insights',
        brightness,
        store,
        const InsightsScreen(),
      );
      await capture(
        tester,
        'add',
        brightness,
        store,
        AddScreen(onSaved: () {}),
      );
      await capture(
        tester,
        'details',
        brightness,
        store,
        EntryDetailsScreen(store: store, txn: store.transactions.first),
      );
      await capture(
        tester,
        'category_picker',
        brightness,
        store,
        FormSheet(
          title: 'Edit category',
          namePlaceholder: 'Category name',
          iconSet: FormIconSet.category,
          cta: 'Save',
          initialName: 'Food',
          initialIconValue: 'code:${kIconChoices.first.codePoint}',
          showColorPicker: true,
          initialColorValue: kColorChoices[0],
        ),
      );
      await capture(
        tester,
        'event_picker',
        brightness,
        store,
        FormSheet(
          title: 'Edit event',
          namePlaceholder: 'Event name',
          iconSet: FormIconSet.event,
          cta: 'Save',
          initialName: 'Trip',
          initialIconValue: 'code:${kIconChoices.first.codePoint}',
          showColorPicker: true,
          initialColorValue: kColorChoices[5],
        ),
      );
    });
  }
}
