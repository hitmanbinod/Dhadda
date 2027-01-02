// Visual captures for the shared event thread card on Home (one expanded,
// one collapsed) and for the PNG shared from the event menu. Files are written
// under build/visual_checks/ (gitignored); assertions are structural only.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/report/event_report.dart';
import 'package:expense/report/report_render.dart';
import 'package:expense/report/share_report_sheet.dart';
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
    // Text widgets use Roboto; the canvas report uses the default Ahem
    // family, so register the same real faces under both names.
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.ttf') && !f.path.contains('condensed'))
        .toList();
    for (final family in ['Roboto', 'Ahem']) {
      final loader = FontLoader(family);
      for (final f in files) {
        final bytes = await f.readAsBytes();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      }
      await loader.load();
    }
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
    final now = DateTime.now();
    for (final entry in [
      ('Trek', 'Weekend in the hills', 10, 700.0),
      ('Outing', 'Day trip', 13, 300.0),
    ]) {
      final id = await store.addProject(entry.$1, entry.$2);
      await store.addTransaction(
        type: 'expense',
        amount: entry.$4,
        categoryId: 'travel',
        date: DateTime(now.year, now.month, entry.$3, 9),
        note: 'Shared costs',
        mode: 'cash',
        projectId: id,
      );
    }
    return store;
  }

  void write(String name, Uint8List bytes) {
    final out = Directory('build/visual_checks/event_thread');
    if (!out.existsSync()) out.createSync(recursive: true);
    File('${out.path}/$name.png').writeAsBytesSync(bytes);
  }

  Future<Uint8List> capture(WidgetTester tester) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('thread-shot-boundary')),
    );
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
    final data = await tester.runAsync(
      () async => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    expect(data, isNotNull);
    return data!.buffer.asUint8List();
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('Home event thread: ${brightness.name}', (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = await seeded();

      final first = store.projects.first;
      final second = store.projects.last;
      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('thread-shot-boundary'),
          child: ChangeNotifierProvider<ExpenseStore>.value(
            value: store,
            child: MaterialApp(
              theme: AppTheme.build(const Color(0xFF009688), brightness),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Home passes showMenu: false: no dots, no chevron.
                      EventThreadCard(
                        store: store,
                        project: first,
                        txns: store.projectTxns(first.id).toList(),
                        expanded: true,
                        onToggle: () {},
                      ),
                      const SizedBox(height: 8),
                      EventThreadCard(
                        store: store,
                        project: second,
                        txns: store.projectTxns(second.id).toList(),
                        expanded: false,
                        onToggle: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Shared costs'), findsOneWidget);
      write('home_${brightness.name}', await capture(tester));
    });
  }

  testWidgets('shared event image', (tester) async {
    final store = await seeded();
    final png = await tester.runAsync(
      () => ReportRenderer(view: tester.view, theme: reportTheme(store)).png(
        eventReport(
          store,
          store.projects.first,
          a4: false,
          received: const Color(0xFF00AA00),
        ),
      ),
    );
    expect(png, isNotNull);
    expect(png!.length, greaterThan(1000));
    write('share_image', png);
  });
}
