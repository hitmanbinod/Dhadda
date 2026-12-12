import 'package:expense/app_dates.dart';
import 'package:expense/widgets/popup_menu.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Anchored menus open below their anchor, flip above it when the floating
/// nav bar is in the way, and are never cut off.
void main() {
  const screen = Size(400, 800);
  const panel = Size(180, 160);

  PopupMenuPlacement at(Rect anchor) => PopupMenuPlacement(
    anchor: anchor,
    gap: 8,
    topLimit: 40,
    bottomLimit: 700,
    edgeMargin: 16,
    alignLeft: false,
  );

  test('opens 8dp below the anchor when there is room', () {
    final p = at(const Rect.fromLTWH(20, 200, 360, 64));
    expect(p.getPositionForChild(screen, panel), const Offset(204, 272));
  });

  test('flips 8dp above the anchor near the nav bar', () {
    final p = at(const Rect.fromLTWH(20, 600, 360, 64));
    final pos = p.getPositionForChild(screen, panel);
    expect(pos.dy + panel.height, 600 - 8);
  });

  test('stays inside the limits when neither side fits', () {
    final p = at(const Rect.fromLTWH(20, 60, 360, 620));
    final pos = p.getPositionForChild(screen, panel);
    expect(pos.dy, greaterThanOrEqualTo(40));
    expect(pos.dy + panel.height, lessThanOrEqualTo(700));
  });

  group('anchored at a point (long press)', () {
    PopupMenuPlacement point(Offset o) => PopupMenuPlacement(
      anchor: Rect.fromLTWH(o.dx, o.dy, 0, 0),
      gap: 8,
      topLimit: 40,
      bottomLimit: 700,
      edgeMargin: 16,
      alignLeft: false,
      centerOnAnchor: true,
    );

    test('opens 8dp below the point, centred on it', () {
      final pos = point(const Offset(200, 300))
          .getPositionForChild(screen, panel);
      expect(pos, const Offset(110, 308));
    });

    test('opens 8dp above the point when the room below is short', () {
      final pos = point(const Offset(200, 650))
          .getPositionForChild(screen, panel);
      expect(pos.dy + panel.height, 650 - 8);
    });

    test('is clamped to the margin on both sides', () {
      final left = point(const Offset(2, 300))
          .getPositionForChild(screen, panel);
      final right = point(const Offset(398, 300))
          .getPositionForChild(screen, panel);
      expect(left.dx, 16);
      expect(right.dx + panel.width, screen.width - 16);
    });

    test('an anchor above the top limit still opens inside it', () {
      final pos = point(const Offset(200, -300))
          .getPositionForChild(screen, panel);
      expect(pos.dy, 40);
    });
  });

  test('event date span labels', () {
    expect(
      appDayRange(DateTime(2026, 11, 16), DateTime(2026, 11, 14)),
      'Nov 14 – 16',
    );
    expect(
      appDayRange(DateTime(2026, 10, 27), DateTime(2026, 11, 3)),
      'Oct 27 – Nov 3',
    );
    expect(
      appDayRange(DateTime(2026, 11, 14, 9), DateTime(2026, 11, 14, 20)),
      'Nov 14',
    );
  });
}
