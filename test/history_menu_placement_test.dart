import 'package:expense/theme/app_theme.dart';
import 'package:expense/widgets/history_filter_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The History filter menu hugs its widest row, so it is placed after its real
/// size is known: it keeps the anchor's left edge when it fits, otherwise
/// shifts left to stay 16dp inside the right edge. It is never cut off.
const _edge = 20.0;

const _longItems = [
  HistoryMenuItem(value: 'all', label: 'All events'),
  HistoryMenuItem(
    value: 'long',
    label: 'Annual company retreat and team offsite weekend',
  ),
  HistoryMenuItem(value: 'x', label: 'Birthday'),
];

const _shortItems = [
  HistoryMenuItem(value: 'a', label: 'Newest'),
  HistoryMenuItem(value: 'b', label: 'Oldest'),
];

Future<Rect> _open(
  WidgetTester tester, {
  required double width,
  required Rect anchor,
  required List<HistoryMenuItem> items,
  bool alignRight = false,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(const Color(0xFF009688), Brightness.dark),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showHistoryMenu(
                context: context,
                anchorRect: anchor,
                items: items,
                selected: items.first.value,
                alignRight: alignRight,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return tester.getRect(find.byType(HistoryMenuCard));
}

void main() {
  for (final width in [360.0, 393.0]) {
    group('width $width', () {
      testWidgets('long menu from a mid-screen anchor stays in the gutters', (
        tester,
      ) async {
        final card = await _open(
          tester,
          width: width,
          anchor: Rect.fromLTWH(width / 2, 120, 90, 36),
          items: _longItems,
        );
        expect(card.width, greaterThan(200));
        expect(card.left, greaterThanOrEqualTo(_edge));
        expect(card.right, lessThanOrEqualTo(width - _edge + 0.01));
      });

      testWidgets('long menu from a right-edge anchor stays in the gutters', (
        tester,
      ) async {
        final card = await _open(
          tester,
          width: width,
          anchor: Rect.fromLTWH(width - 16 - 90, 120, 90, 36),
          items: _longItems,
        );
        expect(card.left, greaterThanOrEqualTo(_edge));
        expect(card.right, lessThanOrEqualTo(width - _edge + 0.01));
      });

      testWidgets('long menu with alignRight ends 20dp from the right', (
        tester,
      ) async {
        final card = await _open(
          tester,
          width: width,
          anchor: Rect.fromLTWH(width - 16 - 40, 120, 40, 36),
          items: _longItems,
          alignRight: true,
        );
        expect(card.right, closeTo(width - _edge, 0.01));
        expect(card.left, greaterThanOrEqualTo(_edge));
      });

      testWidgets('short menu keeps the anchor left edge when it fits', (
        tester,
      ) async {
        final card = await _open(
          tester,
          width: width,
          anchor: const Rect.fromLTWH(60, 120, 90, 36),
          items: _shortItems,
        );
        expect(card.left, 60);
        expect(card.top, 120 + 36 + 8);
      });

      testWidgets('short menu near the right edge sits at the right gutter', (
        tester,
      ) async {
        final card = await _open(
          tester,
          width: width,
          anchor: Rect.fromLTWH(width - 16 - 90, 120, 90, 36),
          items: _shortItems,
        );
        expect(card.right, closeTo(width - _edge, 0.01));
        expect(card.width, greaterThanOrEqualTo(160));
      });
    });
  }
}
