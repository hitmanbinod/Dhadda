import 'dart:math' as math;
import 'dart:typed_data';

import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/app_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';

/// A swiped-open row inside a grouped card: the moving content and the action
/// pane are cut at the INNER edge of the 1dp border (outline minus the border
/// width, corner radius minus the border width), so the border stays visible
/// all the way round every corner and nothing paints over it. Rendered at a
/// 2.75 device pixel ratio, the phone's.
const _dpr = 2.75;
const _cardLeft = 20.0;
const _cardWidth = 320.0;
const _top = 24.0;
const _rowHeight = 64.0;
const _radius = 24.0; // Ledger's panel corner

class _Px {
  _Px(this.data, this.width);
  final ByteData data;
  final int width;
  Color at(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      data.getUint8(i + 3),
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  }
}

double _dist(Color a, Color b) {
  final dr = (a.r - b.r) * 255, dg = (a.g - b.g) * 255, db = (a.b - b.b) * 255;
  return math.sqrt(dr * dr + dg * dg + db * db);
}

Widget _row(Key key, Color panel) => Slidable(
  key: key,
  endActionPane: ActionPane(
    motion: const BehindMotion(),
    extentRatio: 0.32,
    children: [
      SlidableAction(
        onPressed: (_) {},
        backgroundColor: panel,
        foregroundColor: Colors.white,
        icon: Icons.delete,
        label: 'Delete',
      ),
    ],
  ),
  // A solid, loud row so any paint over the border or outside the card shows.
  child: const SizedBox(
    width: double.infinity,
    height: _rowHeight,
    child: ColoredBox(color: Color(0xFF00FF00)),
  ),
);

void main() {
  for (final dark in [false, true]) {
    for (final kind in ['segments', 'group', 'single']) {
      testWidgets('swiped rows meet the border smoothly: $kind '
          '(${dark ? 'dark' : 'light'}, dpr 2.75)', (tester) async {
        final n = kind == 'single' ? 1 : 3;
        tester.view.devicePixelRatio = _dpr;
        tester.view.physicalSize = Size(
          360 * _dpr,
          (_top * 2 + _rowHeight * n + n + 10) * _dpr,
        );
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final theme = AppTheme.build(
          const Color(0xFF009688),
          dark ? Brightness.dark : Brightness.light,
        );
        final colors = dark ? AppColors.dark : AppColors.light;
        final panel = colors.expense;
        final keys = [for (var i = 0; i < n; i++) Key('row$i')];
        final boundary = GlobalKey();

        Widget card() {
          if (kind == 'segments') {
            return Column(
              children: [
                for (var i = 0; i < n; i++)
                  AppCardSegment(
                    first: i == 0,
                    last: i == n - 1,
                    child: _row(keys[i], panel),
                  ),
              ],
            );
          }
          return AppCard.group(
            children: [for (var i = 0; i < n; i++) _row(keys[i], panel)],
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: RepaintBoundary(
                key: boundary,
                child: ColoredBox(
                  color: theme.scaffoldBackgroundColor,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _cardLeft,
                      _top,
                      360 - _cardLeft - _cardWidth,
                      0,
                    ),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: card(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        for (final k in keys) {
          await tester.drag(find.byKey(k), const Offset(-200, 0));
          await tester.pumpAndSettle();
        }

        final px = await tester.runAsync(() async {
          final ro =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await ro.toImage(pixelRatio: _dpr);
          final data = (await image.toByteData())!;
          return _Px(data, image.width);
        });
        final img = px!;

        // Geometry in device pixels.
        final left = _cardLeft * _dpr;
        final right = (_cardLeft + _cardWidth) * _dpr;
        final top = _top * _dpr;
        // One 1dp hairline between rows, and the 1dp border top and bottom.
        final bottom = (_top + _rowHeight * n + (n - 1) + 2) * _dpr;
        final bg = theme.scaffoldBackgroundColor;
        // The border colour as actually rendered: the centre of the left
        // border, sampled mid-height on the middle of the card.
        final midY = ((top + bottom) / 2).round();
        final borderLeftX = (left + _dpr / 2).round();
        final border = img.at(borderLeftX, midY);
        expect(
          _dist(border, bg),
          greaterThan(3),
          reason: 'border differs from the page',
        );
        expect(_dist(border, panel), greaterThan(20));

        // Nothing leaks outside the card (the row slid out under the left edge).
        for (var y = top.round() + 25; y < bottom.round() - 25; y += 7) {
          expect(
            _dist(img.at((left - 6).round(), y), bg),
            // The card's soft shadow is all there is: a leak would be loud.
            lessThan(9),
            reason: 'no paint left of the card at y=$y',
          );
        }
        // The border runs unbroken down both sides, in every row.
        for (var y = top.round() + 70; y < bottom.round() - 70; y += 5) {
          expect(
            _dist(img.at(borderLeftX, y), border),
            lessThan(6),
            reason: 'left border at y=$y',
          );
          expect(
            _dist(img.at((right - _dpr / 2).round(), y), border),
            lessThan(6),
            reason: 'right border at y=$y',
          );
        }

        // The border centre-line along each outer corner arc is border
        // coloured, never panel or row coloured.
        const rowColor = Color(0xFF00FF00);
        final r = _radius * _dpr;
        final ring = r - _dpr / 2;
        void arc(double cx, double cy, double fromDeg, String name) {
          for (var d = 4; d <= 86; d += 6) {
            final a = (fromDeg + d) * math.pi / 180;
            final got = img.at(
              (cx + ring * math.cos(a)).floor(),
              (cy + ring * math.sin(a)).floor(),
            );
            // The border ring is pale; a row or panel painted over it is not.
            expect(
              _dist(got, rowColor),
              greaterThan(150),
              reason: '$name arc at ${fromDeg + d} deg is covered by the row',
            );
            expect(
              _dist(got, panel),
              greaterThan(100),
              reason: '$name arc at ${fromDeg + d} deg is covered by the panel',
            );
          }
        }

        arc(right - r, top + r, 270, 'top-right');
        arc(left + r, top + r, 180, 'top-left');
        arc(right - r, bottom - r, 0, 'bottom-right');
        arc(left + r, bottom - r, 90, 'bottom-left');
      });
    }
  }
}
