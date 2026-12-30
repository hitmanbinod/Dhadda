import 'dart:io';

import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_filter_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    // Use the same Roboto faces the app uses, so the golden is stable.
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

  Future<void> pumpChips(
    WidgetTester tester,
    Brightness brightness, {
    bool active = true,
  }) async {
    tester.view.physicalSize = const Size(360, 200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), brightness),
        home: Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: const Key('chip-shot'),
                  child: AppFilterChip(label: 'Expense', active: active),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('one opaque label, no fade or shadow, $brightness', (tester) async {
      await pumpChips(tester, brightness, active: true);

      final chip = find.byType(AppFilterChip);
      expect(
        find.descendant(of: chip, matching: find.byType(Text)),
        findsOneWidget,
      );
      final text = tester.widget<Text>(find.text('Expense'));
      expect(text.style, isNotNull);
      final color = text.style!.color!;
      expect((color.a * 255).round(), 255,
          reason: 'label must be fully opaque');
      expect(text.style!.shadows ?? const <Shadow>[], isEmpty);
      expect(text.style!.fontWeight, FontWeight.w500);

      expect(find.descendant(of: chip, matching: find.byType(Opacity)),
          findsNothing);
      expect(
        find.descendant(of: chip, matching: find.byType(AnimatedOpacity)),
        findsNothing,
      );
      expect(find.descendant(of: chip, matching: find.byType(ShaderMask)),
          findsNothing);
      for (final box in find
          .descendant(of: chip, matching: find.byType(DecoratedBox))
          .evaluate()) {
        final decoration = (box.widget as DecoratedBox).decoration;
        if (decoration is BoxDecoration) {
          expect(decoration.boxShadow ?? const <BoxShadow>[], isEmpty);
        }
      }
    });

    testWidgets('inactive label is opaque, the same weight, $brightness', (tester) async {
      await pumpChips(tester, brightness, active: false);
      final text = tester.widget<Text>(find.text('Expense'));
      expect((text.style!.color!.a * 255).round(), 255);
      expect(text.style!.fontWeight, FontWeight.w500);
    });
  }

  testWidgets('active state restyles immediately, no text animation',
      (tester) async {
    tester.view.physicalSize = const Size(360, 200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), Brightness.light),
        home: const Scaffold(body: Center(child: _ToggleChip())),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.text('Expense')).style!.fontWeight,
      FontWeight.w500,
    );

    await tester.tap(find.byType(AppFilterChip));
    // One frame is enough; there is no style/colour/weight transition.
    await tester.pump();
    expect(
      tester.widget<Text>(find.text('Expense')).style!.fontWeight,
      FontWeight.w500,
    );
    // No opacity or paint-effect widget of ours wraps the label. (Material's
    // own internal AnimatedDefaultTextStyle is not a label style animation.)
    final chip = find.byType(AppFilterChip);
    expect(find.descendant(of: chip, matching: find.byType(Opacity)),
        findsNothing);
    expect(find.descendant(of: chip, matching: find.byType(ShaderMask)),
        findsNothing);
  });

  testWidgets('golden: light active and inactive labels', (tester) async {
    await pumpChips(tester, Brightness.light, active: true);
    await expectLater(
      find.byKey(const Key('chip-shot')),
      matchesGoldenFile('goldens/app_filter_chip_light_active.png'),
    );

    await pumpChips(tester, Brightness.light, active: false);
    await expectLater(
      find.byKey(const Key('chip-shot')),
      matchesGoldenFile('goldens/app_filter_chip_light_inactive.png'),
    );
  });
}

class _ToggleChip extends StatefulWidget {
  const _ToggleChip();

  @override
  State<_ToggleChip> createState() => _ToggleChipState();
}

class _ToggleChipState extends State<_ToggleChip> {
  bool _active = false;

  @override
  Widget build(BuildContext context) => AppFilterChip(
        label: 'Expense',
        active: _active,
        onTap: () => setState(() => _active = !_active),
      );
}
