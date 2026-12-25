import 'package:flutter/material.dart';

/// The shades of the "Where it went" half ring, mixed from a slice's own
/// colour. The stored category colour is never changed; only what is painted
/// is. Shading is allowed on those slices and nowhere else
/// (docs/DESIGN_SYSTEM.md, "Insights").
abstract final class SliceShade {
  static const double _topShare = 0.90;
  static const double _bottomShare = 0.68;
  static const double _edgeShare = 0.72;
  static const double _edgeAlpha = 0.45;

  /// The top of the slice's gradient: the colour, a touch lighter.
  static Color top(Color color) => Color.lerp(Colors.white, color, _topShare)!;

  /// The foot of the gradient, and the calm flat colour of share lines: the
  /// colour muted toward the card.
  static Color calm(Color color, Color card) =>
      Color.lerp(card, color, _bottomShare)!;

  /// The fine 1dp edge around a slice.
  static Color edge(Color color) => Color.lerp(
    Colors.white,
    color,
    _edgeShare,
  )!.withValues(alpha: _edgeAlpha);
}
