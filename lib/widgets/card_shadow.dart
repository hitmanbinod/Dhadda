import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// The soft shadow of a rounded card, as a small mesh with the blur worked out
/// at its points. It looks like `MaskFilter.blur`, which costs over a
/// millisecond a frame on a long list; the mesh costs next to nothing and is
/// kept for the next card of the same size.
abstract final class CardShadow {
  static final Map<(double, double, double, int, bool, bool), Vertices> _kept = {};
  static const int _keep = 64;

  /// Distances from the shadow's edge, inwards, where the mesh has a line.
  static const List<double> _lines = [
    -30, -25, -20, -16, -12, -8, -4, 0, 4, 8, 12, 16, 21, 27, 34, 42, 50, 58, //
  ];

  /// Paints the shadow of [card] (corners of [radius]) in [color], [drop]
  /// lower. An open end goes on as if the card did: the shadow of a card's
  /// first, middle and last rows meets without a seam.
  static void paint(
    Canvas canvas,
    Rect card, {
    required double radius,
    required Color color,
    required double sigma,
    required double drop,
    bool openTop = false,
    bool openBottom = false,
  }) {
    if (color.a == 0 || card.isEmpty) return;
    final key = (
      card.width,
      card.height,
      radius,
      color.toARGB32(),
      openTop,
      openBottom,
    );
    var mesh = _kept.remove(key);
    if (mesh == null) {
      mesh = _mesh(card.size, radius, color, sigma, drop, openTop, openBottom);
      if (_kept.length >= _keep) _kept.remove(_kept.keys.first);
    }
    _kept[key] = mesh;
    canvas
      ..save()
      ..translate(card.left, card.top)
      // The points carry the colour, its alpha included: renderers differ in
      // what they make of the paint's own beside them.
      ..drawVertices(mesh, BlendMode.dst, Paint())
      ..restore();
  }

  /// The share of a normal curve below [z].
  static double _below(double z) {
    if (z < -4) return 0;
    if (z > 4) return 1;
    final t = 1 / (1 + 0.2316419 * z.abs());
    final tail =
        0.3989422804 *
        math.exp(-z * z / 2) *
        t *
        (0.319381530 +
            t *
                (-0.356563782 +
                    t * (1.781477937 + t * (-1.821255978 + t * 1.330274429))));
    return z > 0 ? 1 - tail : tail;
  }

  /// [_lines] in from both ends of [from]..[to]; an open end has none.
  static List<double> _grid(
    double from,
    double to, {
    bool openStart = false,
    bool openEnd = false,
  }) {
    final middle = (from + to) / 2;
    final startLimit = openEnd ? to : middle;
    final endLimit = openStart ? from : middle;
    return [
      if (openStart) from else
        for (final d in _lines)
          if (from + d < startLimit) from + d,
      if (!openStart && !openEnd) middle,
      if (openEnd) to else
        for (final d in _lines.reversed)
          if (to - d > endLimit) to - d,
    ];
  }

  static Vertices _mesh(
    Size size,
    double radius,
    Color color,
    double sigma,
    double drop,
    bool openTop,
    bool openBottom,
  ) {
    final width = size.width;
    final height = size.height;
    final r = math.min(radius, math.min(width, height) / 2);
    final top = openTop ? double.negativeInfinity : drop;
    final bottom = openBottom ? double.infinity : height + drop;
    final xs = _grid(0, width);
    // The rows of a card are cut at their own ends, not at the shadow's.
    final ys = [
      for (final y in _grid(
        openTop ? 0 : drop,
        openBottom ? height : height + drop,
        openStart: openTop,
        openEnd: openBottom,
      ))
        if ((!openTop || y >= 0) && (!openBottom || y <= height)) y,
    ];

    /// How far the shadow's side is in at height [v], for its corners.
    double inset(double v) {
      final edge = math.min(v - top, bottom - v);
      if (edge >= r) return 0;
      final up = r - math.max(edge, 0);
      return r - math.sqrt(math.max(0, r * r - up * up));
    }

    const steps = 24;
    final reach = 3.2 * sigma;
    final points = Float32List(xs.length * ys.length * 2);
    final colors = Int32List(xs.length * ys.length);
    final weights = Float64List(steps);
    final insets = Float64List(steps);
    for (var j = 0; j < ys.length; j++) {
      final y = ys[j];
      for (var k = 0; k < steps; k++) {
        final a = y - reach + 2 * reach * k / steps;
        final b = a + 2 * reach / steps;
        final from = math.max(a, top);
        final to = math.min(b, bottom);
        weights[k] = to <= from
            ? 0
            : _below((to - y) / sigma) - _below((from - y) / sigma);
        insets[k] = to <= from ? 0 : inset((from + to) / 2);
      }
      for (var i = 0; i < xs.length; i++) {
        final n = j * xs.length + i;
        points[2 * n] = xs[i];
        points[2 * n + 1] = y;
        // The left half mirrors.
        if (i > xs.length ~/ 2) {
          colors[n] = colors[j * xs.length + xs.length - 1 - i];
          continue;
        }
        var share = 0.0;
        for (var k = 0; k < steps; k++) {
          if (weights[k] == 0) continue;
          share +=
              weights[k] *
              (_below((xs[i] - insets[k]) / sigma) -
                  _below((xs[i] - width + insets[k]) / sigma));
        }
        colors[n] = color
            .withValues(alpha: color.a * share.clamp(0.0, 1.0))
            .toARGB32();
      }
    }

    // What the card itself covers is left out.
    bool covered(double x0, double y0, double x1, double y1) {
      if (x0 < 0 || x1 > width) return false;
      if (!openTop && y0 < 0 || !openBottom && y1 > height) return false;
      final side = x0 < r && x1 < width - r
          ? r - x0
          : x1 > width - r && x0 > r
          ? x1 - (width - r)
          : x0 < r
          ? r
          : 0.0;
      final end = !openTop && y0 < r
          ? r - y0
          : !openBottom && y1 > height - r
          ? y1 - (height - r)
          : 0.0;
      return side <= 0 || end <= 0 || side * side + end * end < (r - 1) * (r - 1);
    }

    final triangles = <int>[];
    for (var j = 0; j + 1 < ys.length; j++) {
      for (var i = 0; i + 1 < xs.length; i++) {
        if (covered(xs[i], ys[j], xs[i + 1], ys[j + 1])) continue;
        final a = j * xs.length + i;
        final c = a + xs.length;
        triangles.addAll([a, a + 1, c, a + 1, c + 1, c]);
      }
    }
    return Vertices.raw(
      VertexMode.triangles,
      points,
      colors: colors,
      indices: Uint16List.fromList(triangles),
    );
  }
}
