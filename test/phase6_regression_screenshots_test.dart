// Phase 6 visual regression: ten screens at 360dp, light and dark, text scale
// 1.0 and 1.3. Output: build/visual_checks/phase6/<name>_<brightness>_<scale>.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/screens/accounts_screen.dart';
import 'package:expense/screens/add_screen.dart';
import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/screens/menu_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/sync/link_sync.dart';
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

  const seed = Color(0xFF009688);

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final project = await store.addProject('Weekend trip', 'Hills');
    for (final entry in [
      ('food', 750.0, 'Lunch', 'cash'),
      ('travel', 250.0, 'Bus', 'card'),
      ('shopping', 1200.0, 'Shoes', 'ewallet'),
    ]) {
      await store.addTransaction(
        type: 'expense',
        amount: entry.$2,
        categoryId: entry.$1,
        date: DateTime(2026, 12, 10, 12),
        note: entry.$3,
        mode: entry.$4,
        projectId: project,
      );
    }
    await store.addLoan(
      person: 'Sandesh',
      amount: 1000,
      date: DateTime(2026, 12, 3),
    );
    return store;
  }

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    double scale,
    ExpenseStore store,
    Widget home, {
    GlobalKey? key,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final boundary = key ?? GlobalKey(debugLabel: 'shot');
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ChangeNotifierProvider<ExpenseStore>.value(
          value: store,
          child: MaterialApp(
            theme: AppTheme.build(seed, brightness),
            home: home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final object =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => object.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull, reason: name);
    final out = Directory('build/visual_checks/phase6');
    if (!out.existsSync()) out.createSync(recursive: true);
    File(
      '${out.path}/${name}_${brightness.name}_${scale.toStringAsFixed(1)}.png',
    ).writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('screens ${brightness.name} @${scale}x', (tester) async {
        final store = await seeded();
        final engine = LinkEngine(store);
        addTearDown(engine.stop);

        await capture(tester, 'home', brightness, scale, store,
            Scaffold(body: HomeScreen(onAdd: () {}, onSync: () async => 'Up to date.')));
        await capture(tester, 'history', brightness, scale, store,
            const Scaffold(body: HistoryScreen()));
        await capture(tester, 'insights', brightness, scale, store,
            const Scaffold(body: InsightsScreen()));
        await capture(tester, 'lent', brightness, scale, store,
            const Scaffold(body: LentScreen()));
        await capture(tester, 'add_expense', brightness, scale, store,
            AddScreen(onSaved: () {}));
        await capture(tester, 'expense_details', brightness, scale, store,
            EntryDetailsScreen(store: store, txn: store.transactions.first));
        await capture(tester, 'settings', brightness, scale, store,
            MenuScreen(engine: engine));
        await capture(tester, 'accounts', brightness, scale, store,
            const AccountsScreen());

        // Category picker: the Edit category sheet from Add's grid.
        final catKey = GlobalKey(debugLabel: 'cat');
        await capture(tester, 'category_picker', brightness, scale, store,
            AddScreen(onSaved: () {}), key: catKey);
        await tester.longPress(find.byKey(const ValueKey('category-food')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('category-food')));
        await tester.pumpAndSettle();
        final catObject = catKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final catImage =
            await tester.runAsync(() => catObject.toImage(pixelRatio: 2));
        final catData = await tester.runAsync(
          () async => catImage!.toByteData(format: ui.ImageByteFormat.png),
        );
        expect(catData, isNotNull);
        File(
          'build/visual_checks/phase6/category_picker_${brightness.name}_'
          '${scale.toStringAsFixed(1)}.png',
        ).writeAsBytesSync(catData!.buffer.asUint8List());

        // Event picker: the shared PickerSheet opened from Add's Event row.
        final evtKey = GlobalKey(debugLabel: 'evt');
        await capture(tester, 'event_picker', brightness, scale, store,
            AddScreen(onSaved: () {}), key: evtKey);
        await tester.ensureVisible(find.byKey(const Key('add-event-row')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('add-event-row')));
        await tester.pumpAndSettle();
        expect(find.text('Weekend trip'), findsOneWidget,
            reason: 'the event picker sheet must be open');
        final evtObject = evtKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final evtImage =
            await tester.runAsync(() => evtObject.toImage(pixelRatio: 2));
        final evtData = await tester.runAsync(
          () async => evtImage!.toByteData(format: ui.ImageByteFormat.png),
        );
        expect(evtData, isNotNull);
        File(
          'build/visual_checks/phase6/event_picker_${brightness.name}_'
          '${scale.toStringAsFixed(1)}.png',
        ).writeAsBytesSync(evtData!.buffer.asUint8List());
      });
    }
  }
}
