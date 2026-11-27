// Screenshots for every segmented control in docs/segmented-audit.md, with
// EVERY option selected in BOTH light and dark themes. PNGs land in
// build/visual_checks/segmented/; structural pass/fail lives in
// segmented_controls_test.dart.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/segmented_tabs.dart';
import 'package:expense/widgets/settings_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });

  Future<void> capture(
    WidgetTester tester,
    String name,
    String label,
    Brightness brightness,
    Widget control,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '$name · $label · ${brightness.name}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    control,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(
      () => boundary.toImage(pixelRatio: 2.0),
    );
    final data = await tester.runAsync(() async {
      if (image == null) return null;
      return image.toByteData(format: ui.ImageByteFormat.png);
    });
    expect(data, isNotNull);
    final out = File(
      'build/visual_checks/segmented/${name}_${label}_${brightness.name}.png',
    );
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(data!.buffer.asUint8List());
  }

  final controls = <(String, List<String>, Widget Function(int))>[
    (
      'avatar',
      const ['Initial', 'Character', 'Emoji', 'Photo'],
      (s) => SegmentedTabs(
        labels: const ['Initial', 'Character', 'Emoji', 'Photo'],
        selectedIndex: s,
        onChanged: (_) {},
      ),
    ),
    (
      'edit_account',
      const ['Icons', 'Emoji'],
      (s) => SegmentedTabs(
        labels: const ['Icons', 'Emoji'],
        selectedIndex: s,
        onChanged: (_) {},
      ),
    ),
    (
      'add_form',
      const ['Expense', 'Income'],
      (s) => SegmentedTabs(
        labels: const ['Expense', 'Income'],
        selectedIndex: s,
        onChanged: (_) {},
      ),
    ),
    (
      'add_loan',
      const ['Lent', 'Borrowed'],
      (s) => SegmentedTabs(
        labels: const ['Lent', 'Borrowed'],
        selectedIndex: s,
        onChanged: (_) {},
      ),
    ),
    (
      'lent_tab',
      const ['Lent', 'Borrowed'],
      (s) => SegmentedTabs(
        labels: const ['Lent', 'Borrowed'],
        selectedIndex: s,
        onChanged: (_) {},
      ),
    ),
    (
      'settings_theme',
      const ['Light', 'Auto', 'Dark'],
      (s) => PillSegments(
        labels: const ['Light', 'Auto', 'Dark'],
        selected: s,
        fullWidth: true,
        onChanged: (_) {},
      ),
    ),
    (
      'settings_calendar',
      const ['AD', 'BS'],
      (s) => PillSegments(
        labels: const ['AD', 'BS'],
        selected: s,
        compact: true,
        onChanged: (_) {},
      ),
    ),
    (
      'settings_sms',
      const ['Manual', 'Auto'],
      (s) => PillSegments(
        labels: const ['Manual', 'Auto'],
        selected: s,
        compact: true,
        onChanged: (_) {},
      ),
    ),
  ];

  for (final brightness in Brightness.values) {
    for (final (name, labels, build) in controls) {
      testWidgets('capture $name ($brightness)', (tester) async {
        for (var i = 0; i < labels.length; i++) {
          await capture(tester, name, labels[i], brightness, build(i));
        }
      });
    }
  }
}
