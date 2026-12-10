// Icon consistency visuals: Home (slice vs Recent), Ledger Events, History,
// Expense details and the three icon sheets, light and dark.
// Output: build/visual_checks/icon_consistency/<name>_<brightness>.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/screens/entry_details_screen.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/home_screen.dart';
import 'package:expense/screens/lent_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_icons.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/category_emoji.dart';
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

  const seed = Color(0xFF009688);

  Future<ExpenseStore> seeded() async {
    SharedPreferences.setMockInitialValues({});
    final store = ExpenseStore();
    await store.load();
    final project = await store.addProject('Chapakot night out', '');
    await store.updateProject(
      project,
      icon: kCategoryIconPages[1][3].codePoint,
    );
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
        projectId: entry.$1 == 'food' ? project : '',
      );
    }
    CategoryEmoji.values['food'] = '🚀';
    return store;
  }

  Future<void> capture(
    WidgetTester tester,
    String name,
    Brightness brightness,
    Widget home, {
    ExpenseStore? store,
    Future<void> Function()? beforeShot,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey(debugLabel: name);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ChangeNotifierProvider<ExpenseStore>.value(
          value: store ?? (throw StateError('store required')),
          child: MaterialApp(
            theme: AppTheme.build(seed, brightness),
            home: home,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (beforeShot != null) {
      await beforeShot();
      await tester.pumpAndSettle();
    }
    final object =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => object.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull, reason: name);
    final out = Directory('build/visual_checks/icon_consistency');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/${name}_${brightness.name}.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('screens ${brightness.name}', (tester) async {
      final store = await seeded();
      addTearDown(() => CategoryEmoji.values.remove('food'));

      await capture(
        tester,
        'home',
        brightness,
        Scaffold(
          body: HomeScreen(onAdd: () {}, onSync: () async => ''),
        ),
        store: store,
      );

      await capture(
        tester,
        'history',
        brightness,
        const Scaffold(body: HistoryScreen()),
        store: store,
      );

      await capture(
        tester,
        'ledger_events',
        brightness,
        const Scaffold(body: LentScreen()),
        store: store,
        beforeShot: () => tester.tap(find.text('Events')),
      );

      await capture(
        tester,
        'expense_details',
        brightness,
        EntryDetailsScreen(store: store, txn: store.transactions.first),
        store: store,
      );

      await capture(
        tester,
        'sheet_category',
        brightness,
        Scaffold(
          body: FormSheet(
            title: 'Edit category',
            namePlaceholder: 'Category name',
            iconSet: FormIconSet.category,
            cta: 'Save',
            initialName: 'Food',
            initialIconValue: 'code:${store.categories.first.icon}',
          ),
        ),
        store: store,
      );

      await capture(
        tester,
        'sheet_event',
        brightness,
        Scaffold(
          body: FormSheet(
            title: 'Edit event',
            namePlaceholder: 'Event name',
            iconSet: FormIconSet.event,
            cta: 'Save',
            initialName: 'Chapakot night out',
            initialIconValue: 'code:${kCategoryIconPages[1][3].codePoint}',
          ),
        ),
        store: store,
      );

      await capture(
        tester,
        'sheet_account',
        brightness,
        Scaffold(
          body: FormSheet(
            title: 'Edit account',
            namePlaceholder: 'Account name',
            iconSet: FormIconSet.account,
            cta: 'Save',
            initialName: 'Personal',
            initialIconValue: 'personal',
          ),
        ),
        store: store,
      );
    });
  }
}
