import 'dart:typed_data' show ByteData;

import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/app_list_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A pressed expense row paints no box of its own: the padded edge and the
/// content area show the same background in every moment of a press and the
/// hop, and a tap on the padded edge opens the details.
void main() {
  const cat = Category(id: 'food', name: 'Food', icon: 0xe532, color: 0xFFEF6C00);
  const ms = Duration(milliseconds: 1);
  var taps = 0;
  var opens = 0;
  final boundary = GlobalKey();

  Future<void> pump(
    WidgetTester tester,
    Brightness b, {
    bool reduce = false,
  }) async {
    taps = 0;
    opens = 0;
    tester.view.physicalSize = const Size(400, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(const Color(0xFF009688), b),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(400, 400),
            disableAnimations: reduce,
          ),
          child: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 400,
                child: AppListRow(
                  category: cat,
                  title: 'Row',
                  amount: '100',
                  onTap: () => taps++,
                  onLongPress: () => opens++,
                ),
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }

  Future<void> advance(WidgetTester tester, int millis) async {
    for (var i = 0; i < millis ~/ 10; i++) {
      await tester.pump(ms * 10);
    }
  }

  /// Background colour at the padded edge (x = 3) and in the empty middle
  /// of the content (x = 200) at the row's mid height.
  Future<(Color, Color)> sample(WidgetTester tester) async {
    final size = tester.getSize(find.byType(AppListRow));
    final y = (size.height / 2).floor();
    final data = await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      final bytes = (await image.toByteData())!;
      return (bytes, image.width);
    });
    Color at(int x) {
      final (ByteData d, int w) = data!;
      final i = (y * w + x) * 4;
      return Color.fromARGB(
        d.getUint8(i + 3),
        d.getUint8(i),
        d.getUint8(i + 1),
        d.getUint8(i + 2),
      );
    }

    return (at(3), at(200));
  }

  for (final brightness in Brightness.values) {
    testWidgets('no boxed fill while pressed: $brightness', (tester) async {
      await pump(tester, brightness);
      final g = await tester.startGesture(const Offset(200, 28));
      var elapsed = 0;
      for (final at in [50, 200, 450, 520, 600, 800]) {
        await advance(tester, at - elapsed);
        elapsed = at;
        final (edge, middle) = await sample(tester);
        expect(edge, middle, reason: 'same background at ${at}ms');
      }
      await g.up();
      await tester.pumpAndSettle();
      final (edge, middle) = await sample(tester);
      expect(edge, middle, reason: 'same background after release');
      expect(opens, 1);
    });
  }

  testWidgets('a tap on the padded edge opens once', (tester) async {
    await pump(tester, Brightness.light);
    await tester.tapAt(const Offset(3, 28));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(opens, 0);
  });

  testWidgets('reduced motion paints no box either', (tester) async {
    await pump(tester, Brightness.dark, reduce: true);
    final g = await tester.startGesture(const Offset(200, 28));
    await advance(tester, 300);
    final (edge, middle) = await sample(tester);
    expect(edge, middle);
    await g.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a long press opens exactly one page', (tester) async {
    await pump(tester, Brightness.light);
    final g = await tester.startGesture(const Offset(200, 28));
    await advance(tester, 700);
    await g.up();
    await tester.pumpAndSettle();
    expect(opens, 1);
    expect(taps, 0);
  });
}
