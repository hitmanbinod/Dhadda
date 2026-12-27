// Mock source shots: renders the real History and Insights screens at the
// Redmi Note 13's size (393 dp wide) with sample data, and writes PNGs plus
// the position of each section to build/mocks/. Run on demand only:
//   flutter test test_mock/screens_now_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/insight_layout.dart';
import 'package:expense/screens/history_screen.dart';
import 'package:expense/screens/insights_screen.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/section_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _width = 393.0;
const _ocean = Color(0xFF28638A);

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = Directory('$root/bin/cache/artifacts/material_fonts');
  if (!dir.existsSync()) return;
  // Styles without a family fall to the test font (boxes): give it Roboto
  // too. Devanagari (रू) comes from Windows' Mangal, as Android's Noto would.
  final devanagari = File(r'C:\Windows\Fonts\mangal.ttf');
  for (final family in ['Roboto', 'FlutterTest', 'Ahem']) {
    final loader = FontLoader(family);
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.endsWith('.ttf') || f.path.contains('condensed')) continue;
      final bytes = await f.readAsBytes();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
  if (devanagari.existsSync()) {
    final loader = FontLoader('Mangal');
    final bytes = await devanagari.readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
  final icons = File('${dir.path}/materialicons-regular.otf');
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    final bytes = await icons.readAsBytes();
    iconLoader.addFont(Future.value(ByteData.view(bytes.buffer)));
    await iconLoader.load();
  }
}

Future<ExpenseStore> _sampleStore() async {
  // This is a test, but the analyzer only counts files under test/ as tests.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  final store = ExpenseStore();
  await store.load();
  final now = DateTime.now();
  DateTime at(int monthsBack, int day, [int hour = 12]) {
    final d = DateTime(now.year, now.month - monthsBack, day, hour);
    return d.isAfter(now) ? now.subtract(Duration(hours: day)) : d;
  }

  Future<void> e(
    double amount,
    String cat,
    DateTime date, {
    String note = '',
    String mode = 'cash',
    String? merchant,
    String type = 'expense',
  }) => store.addTransaction(
    type: type,
    amount: amount,
    categoryId: cat,
    date: date,
    note: note,
    mode: mode,
    merchant: merchant,
  );

  for (var m = 0; m < 6; m++) {
    await e(45000, 'income_salary', at(m, 1, 9), type: 'income', mode: 'bank');
    await e(9000, 'rent', at(m, 1, 10), note: 'Rent', mode: 'bank');
    await e(1200, 'bills', at(m, 5), note: 'Netflix', mode: 'card');
    await e(2400, 'bills', at(m, 8), note: 'Electricity', mode: 'ewallet');
  }
  final today = now.day;
  for (var d = 1; d <= today; d += 2) {
    await e(350 + (d * 37) % 400, 'food', at(0, d, 13), note: 'Lunch');
  }
  await e(300, 'travel', now.subtract(const Duration(hours: 2)), note: 'Bus',
      mode: 'ewallet');
  await e(450, 'food', now.subtract(const Duration(hours: 1)), note: 'Lunch',
      merchant: 'Himalayan Java');
  await e(4500, 'shopping', at(0, 2, 18), note: 'Shoes', mode: 'card',
      merchant: 'Bhatbhateni');
  await e(1800, 'health', at(0, 3, 17), note: 'Pharmacy');
  await e(2600, 'fuel', at(0, 4, 8), mode: 'card');
  for (var m = 1; m < 3; m++) {
    for (var d = 2; d < 28; d += 3) {
      await e(400 + (d * 53) % 500, 'food', at(m, d, 13), note: 'Lunch');
    }
    await e(3200, 'shopping', at(m, 12, 18), mode: 'card');
  }
  await store.addLoan(person: 'Sita', amount: 2000, date: at(0, 2));
  await store.setInsightLayout([
    for (final s in store.insightLayout) s.copyWith(visible: true),
  ]);
  return store;
}

Widget _app(ExpenseStore store, Widget screen) => RepaintBoundary(
  key: const Key('mock-shot'),
  child: ChangeNotifierProvider<ExpenseStore>.value(
    value: store,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(_ocean, Brightness.light),
      home: Scaffold(body: screen),
    ),
  ),
);

Future<void> _shot(WidgetTester tester, String name, Map<String, Object> rects)
    async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const Key('mock-shot')),
  );
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  final data = await tester.runAsync(
    () async => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  final out = Directory('build/mocks')..createSync(recursive: true);
  File('${out.path}/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
  File('${out.path}/$name.json').writeAsStringSync(
    const JsonEncoder.withIndent(' ').convert(rects),
  );
}

List<double> _rect(WidgetTester tester, Finder f) {
  final r = tester.getRect(f.first);
  return [r.left, r.top, r.width, r.height];
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('History now', (tester) async {
    tester.view.physicalSize = const Size(_width, 873);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _sampleStore();
    await tester.pumpWidget(_app(store, const HistoryScreen()));
    await tester.pumpAndSettle();
    final rects = <String, Object>{
      'search': _rect(tester, find.byKey(const Key('history-search'))),
      'pills': _rect(tester, find.byKey(const Key('history-filter-bar'))),
      'today': _rect(tester, find.text('TODAY')),
    };
    await _shot(tester, 'history_now', rects);
  });

  testWidgets('Insights now (whole page)', (tester) async {
    tester.view.physicalSize = const Size(_width, 4200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final store = await _sampleStore();
    await tester.pumpWidget(_app(store, const InsightsScreen()));
    await tester.pumpAndSettle(const Duration(seconds: 1));
    final rects = <String, Object>{
      'summary': _rect(tester, find.byKey(const Key('insights-summary-card'))),
      'pills': _rect(tester, find.byKey(const Key('insights-pill-row'))),
      for (final c in InsightCard.values)
        if (c != InsightCard.summary &&
            find
                .widgetWithText(SectionHeader, c.title)
                .evaluate()
                .isNotEmpty)
          c.id: _rect(tester, find.widgetWithText(SectionHeader, c.title)),
      'customize': _rect(tester, find.text('Customize insights')),
    };
    await _shot(tester, 'insights_now', rects);
  });
}
