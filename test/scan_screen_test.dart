import 'dart:math';

import 'package:expense/screens/scan_screen.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/tokens.dart';
import 'package:expense/widgets/page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_zxing/flutter_zxing.dart';

/// The torch button is the scanner package's own, so its place is easy to lose.
void main() {
  for (final (name, size, sides) in [
    ('phone', const Size(411, 914), 0.0),
    ('small phone', const Size(320, 568), 0.0),
    ('on its side', const Size(914, 411), 40.0),
    ('tablet', const Size(1000, 1400), 0.0),
  ]) {
    testWidgets('the torch is at the right, level with Back: $name', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = FakeViewPadding(top: 40, left: sides, right: sides);
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('expense/perm'),
        (_) async => true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: const ScanScreen(),
        ),
      );
      await tester.pump();
      await tester.pump();

      final back = tester.getRect(find.byTooltip('Back'));
      final torch = tester.getRect(
        find.descendant(
          of: find.byType(ReaderWidget),
          matching: find.byType(IconButton),
        ),
      );
      final gutter = pageInsets(tester.element(find.byType(ScanScreen))).left;
      expect(torch.overlaps(back), isFalse);
      expect(torch.right, size.width - sides - gutter);
      expect(torch.center.dy, back.center.dy);
      expect(torch.size, const Size.square(48));
      // Nothing of the title row lies over it, so it takes the tap.
      expect(
        torch.overlaps(tester.getRect(find.text('Scan sync code'))),
        isFalse,
      );
    });
  }

  // The package reads a square in the middle of the camera picture, and the
  // picture covers the screen. The frame has to lie inside that square.
  for (final (name, size, frame) in [
    ('phone', const Size(393, 873), 240.0),
    ('small phone', const Size(320, 568), 240.0),
    ('older phone', const Size(360, 640), 240.0),
    ('on its side', const Size(914, 411), 205.5),
    ('small, on its side', const Size(640, 360), 180.0),
    ('tablet', const Size(1000, 1400), 240.0),
  ]) {
    testWidgets('a code that fills the frame is read: $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('expense/perm'),
        (_) async => true,
      );
      const hint = 'Point at the QR on your PC';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
          home: const ScanScreen(
            acceptAny: true,
            hint: hint,
            subHint: 'It’s on the Dhadda page, under the code',
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final box = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: frame,
        height: frame,
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint && '${w.painter.runtimeType}'.contains('Frame'),
        ),
        paints
          ..path()
          ..rrect(
            rrect: RRect.fromRectAndRadius(
              box,
              const Radius.circular(Radii.cardLarge),
            ),
          ),
      );

      final reader = tester.widget<ReaderWidget>(find.byType(ReaderWidget));
      for (final ratio in [16 / 9, 4 / 3]) {
        final shortSide = max(size.shortestSide, size.longestSide / ratio);
        final read = Rect.fromCenter(
          center: size.center(Offset.zero),
          width: shortSide * reader.cropPercent,
          height: shortSide * reader.cropPercent,
        );
        expect(read.width, greaterThan(box.width));
      }
      expect(reader.cropPercent, inInclusiveRange(0.5, 1));

      final panel = find
          .ancestor(of: find.text(hint), matching: find.byType(Container))
          .first;
      expect(tester.getRect(panel).top, greaterThan(box.bottom));
    });
  }
}
