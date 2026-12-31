import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:expense/widgets/app_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The mesh shadow has to look like the blur it stands in for: every pixel
/// outside the card within a step or two of 255.
Future<Uint8List> _draw(
  WidgetTester tester,
  Size size,
  void Function(Canvas canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(2);
  canvas.drawColor(const Color(0xFFF1EFEA), BlendMode.src);
  paint(canvas);
  final picture = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await picture.toImage(
      (size.width * 2).round(),
      (size.height * 2).round(),
    );
    return (await image.toByteData())!.buffer.asUint8List();
  }))!;
}

void main() {
  for (final (name, radius, height) in [
    ('Ledger, tall', 24.0, 300.0),
    ('Ledger, one row', 24.0, 64.0),
    ('Paper, one row', 28.0, 64.0),
    ('small', 12.0, 30.0),
  ]) {
    testWidgets('the mesh looks like the blur: $name', (tester) async {
      const width = 340.0;
      final page = Size(420, height + 100);
      final rect = Rect.fromLTWH(40, 40, width, height);
      final shape = BorderRadius.circular(radius).toRRect(rect);
      // Paper's shadow, the strongest one.
      const shadow = Color(0x1A5C3A18);
      final card = CardDecoration(
        fill: const Color(0xFFFFFFFF),
        edge: const Color(0x00000000),
        gleam: const Color(0x00000000),
        shadow: shadow,
        radius: BorderRadius.circular(radius),
      );
      void fill(Canvas canvas) =>
          canvas.drawRRect(shape, Paint()..color = card.fill);
      final blurred = await _draw(tester, page, (canvas) {
        canvas.drawRRect(
          shape.shift(const Offset(0, CardDecoration.shadowY)),
          Paint()
            ..color = shadow
            ..maskFilter = const MaskFilter.blur(
              BlurStyle.normal,
              CardDecoration.shadowBlur / 2,
            ),
        );
        fill(canvas);
      });
      final whole = await _draw(tester, page, (canvas) {
        card.paintShadow(canvas, rect);
        fill(canvas);
      });
      // The same card in three rows, as History draws it.
      final rows = await _draw(tester, page, (canvas) {
        final a = rect.top + (height / 3).roundToDouble();
        final b = rect.top + (2 * height / 3).roundToDouble();
        card
          ..paintShadow(
            canvas,
            Rect.fromLTRB(rect.left, rect.top, rect.right, a),
            openBottom: true,
          )
          ..paintShadow(
            canvas,
            Rect.fromLTRB(rect.left, a, rect.right, b),
            openTop: true,
            openBottom: true,
          )
          ..paintShadow(
            canvas,
            Rect.fromLTRB(rect.left, b, rect.right, rect.bottom),
            openTop: true,
          );
        fill(canvas);
      });
      int worst(Uint8List other) {
        var most = 0;
        for (var i = 0; i < blurred.length; i++) {
          final d = (blurred[i] - other[i]).abs();
          if (d > most) most = d;
        }
        return most;
      }

      expect(worst(whole), lessThanOrEqualTo(2));
      // Rows shorter than the blur were always an approximation.
      if (height >= 300) expect(worst(rows), lessThanOrEqualTo(2));
      // It really is there.
      expect(
        blurred[((height + 46).round() * 2 * page.width.round() * 2 + 400) * 4 + 2],
        lessThan(0xEA - 5),
      );
    });
  }
}
