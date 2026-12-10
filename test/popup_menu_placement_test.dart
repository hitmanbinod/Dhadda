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
