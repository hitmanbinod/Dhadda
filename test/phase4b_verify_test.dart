// Phase 4b verification: row metrics + before/after screen captures.
// Run with --dart-define=SHOT_TAG=before4b / after4b.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/models.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/settings_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/account_switcher_sheet.dart';
import 'package:expense/widgets/app_list_row.dart';
import 'package:expense/widgets/event_thread_card.dart';
import 'package:expense/widgets/settings_row.dart';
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
    final projectId = await store.addProject('Trip', 'Weekend');
    for (var i = 0; i < 3; i++) {
      await store.addTransaction(
        type: 'expense',
        amount: 400 + i * 100,
        categoryId: i == 1 ? 'travel' : 'food',
        date: DateTime(2026, 11, 12 + i, 12),
        note: 'Entry $i',
        mode: i == 1 ? 'card' : 'cash',
        projectId: projectId,
      );
    }
    return store;
  }

  Future<void> pump(
    WidgetTester tester,
    ExpenseStore store,
    Brightness brightness,
    Widget child,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<ExpenseStore>.value(
        value: store,
        child: MaterialApp(
          theme: AppTheme.build(seed, brightness),
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    ExpenseStore store,
    Widget child,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.resetPhysicalSize);
    final key = GlobalKey();
    await pump(tester, store, brightness, RepaintBoundary(key: key, child: child));
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    final out = Directory('build/visual_checks/phase4b');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${tag}_${name}_${brightness.name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  testWidgets('measure affected rows', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    addTearDown(tester.view.resetPhysicalSize);
    final store = await seeded();
    final engine = LinkEngine(store);
    void report(String name, Rect r) => print('MEASURE|$name|${r.height}|${r.width}');

    await pump(
      tester,
      store,
      Brightness.light,
      const AppListRow(
        category: Category(id: 'food', name: 'Food', icon: 0, color: 0xFFEF6C00),
        title: 'Lunch',
        amount: '500',
      ),
    );
    report('AppListRow', tester.getRect(find.byType(AppListRow).first));

    await pump(
      tester,
      store,
      Brightness.light,
      SizedBox(
        width: 420,
        child: EventThreadCard(
          store: store,
          project: store.projects.first,
          txns: store.projectTxns(store.projects.first.id).toList(),
          expanded: true,
          onToggle: () {},
        ),
      ),
    );
    report('EventCard', tester.getRect(find.byType(EventThreadCard).first));
    final tiles = tester.widgetList<DecoratedBox>(find.byType(DecoratedBox));
    final tileRects = tiles
        .where((w) =>
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(12))
        .map((w) => tester.getRect(find.byWidget(w)))
        .toList();
    if (tileRects.isNotEmpty) report('EventMediumTile', tileRects.first);

    await pump(
      tester,
      store,
      Brightness.light,
      SettingsScreen(engine: engine),
    );
    if (find.byType(SettingsRow).evaluate().isNotEmpty) {
      report('SettingsRow', tester.getRect(find.byType(SettingsRow).first));
    }

    await pump(tester, store, Brightness.light, AddScreen(onSaved: () {}));
    report('CategoryListTile', tester.getRect(find.byKey(const Key('category-food'))));

    await pump(
      tester,
      store,
      Brightness.light,
      AccountSwitcherSheet(store: store),
    );
    final accountTiles = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .where((w) =>
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).borderRadius ==
                BorderRadius.circular(12))
        .map((w) => tester.getRect(find.byWidget(w)))
        .toList();
    if (accountTiles.isNotEmpty) report('AccountSwitcherTile', accountTiles.first);
    engine.stop();
  });

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('screens: ${brightness.name}', (tester) async {
      final store = await seeded();
      final engine = LinkEngine(store);
      await capture(tester, 'home', brightness, store, HomeScreen(onAdd: () {}, onSync: () async => 'ok'));
      await capture(tester, 'history', brightness, store, const HistoryScreen());
      await capture(tester, 'insights', brightness, store, const InsightsScreen());
      await capture(tester, 'settings', brightness, store, SettingsScreen(engine: engine));
      await capture(tester, 'add', brightness, store, AddScreen(onSaved: () {}));
      await capture(
        tester,
        'details',
        brightness,
        store,
        EntryDetailsScreen(store: store, txn: store.transactions.first),
      );
      await capture(
        tester,
        'event_card',
        brightness,
        store,
        SizedBox(
          width: 420,
          child: EventThreadCard(
            store: store,
            project: store.projects.first,
            txns: store.projectTxns(store.projects.first.id).toList(),
            expanded: true,
            onToggle: () {},
          ),
        ),
      );
      await capture(
        tester,
        'account_switcher',
        brightness,
        store,
        AccountSwitcherSheet(store: store),
      );
      // Account editor is opened via its public helper from a button.
      tester.view.physicalSize = const Size(420, 900);
      addTearDown(tester.view.resetPhysicalSize);
      await pump(
        tester,
        store,
        brightness,
        Center(
          child: TextButton(
            onPressed: () => showAccountEditSheet(
              tester.element(find.byType(TextButton)),
              store,
              store.ledgers().first,
            ),
            child: const Text('edit account'),
          ),
        ),
      );
      await tester.tap(find.text('edit account'));
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
      final data = await tester.runAsync(
        () async => image!.toByteData(format: ui.ImageByteFormat.png),
      );
      expect(data, isNotNull);
      final out = Directory('build/visual_checks/phase4b');
      File('${out.path}/${tag}_account_editor_${brightness.name}.png')
          .writeAsBytesSync(data!.buffer.asUint8List());
      engine.stop();
    });
  }
}
