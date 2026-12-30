import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/slice_shade.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'money_label.dart';
import 'rolling_amount.dart';

/// One slice of a [HalfRing].
@immutable
class HalfRingSlice {
  const HalfRingSlice({
    required this.id,
    required this.value,
    required this.color,
  });

  final String id;
  final double value;

  /// The slice's own colour; the ring shades it itself ([SliceShade]).
  final Color color;
}

/// The smallest a slice is drawn, so it can still be seen and tapped.
const double kHalfRingMinSweep = 7 * math.pi / 180;

/// Sweeps (radians, summing to pi) for [values]: proportional, except that no
/// slice is thinner than [kHalfRingMinSweep]; the larger ones give up the room.
List<double> halfRingSweeps(List<double> values) {
  final total = values.fold<double>(0, (s, v) => s + v);
  if (total <= 0) return List<double>.filled(values.length, 0);
  final small = List<bool>.filled(values.length, false);
  while (true) {
    var fixed = 0.0;
    var rest = 0.0;
    for (var i = 0; i < values.length; i++) {
      if (small[i]) {
        fixed += kHalfRingMinSweep;
      } else {
        rest += values[i];
      }
    }
    final room = math.max(0.0, math.pi - fixed);
    var changed = false;
    for (var i = 0; i < values.length; i++) {
      if (small[i] || rest <= 0) continue;
      if (values[i] / rest * room < kHalfRingMinSweep) {
        small[i] = true;
        changed = true;
      }
    }
    if (changed) continue;
    return [
      for (var i = 0; i < values.length; i++)
        small[i]
            ? kHalfRingMinSweep
            : (rest <= 0 ? 0.0 : values[i] / rest * room),
    ];
  }
}

/// Outer and inner radius, centre and box of a half ring that has [width] to
/// sit in: 154 and 104dp, scaled down together on a narrower card.
@immutable
class HalfRingGeometry {
  const HalfRingGeometry._(this.outer);

  factory HalfRingGeometry.fit(double width) =>
      HalfRingGeometry._(math.max(40.0, math.min(maxOuter, width / 2 - 1)));

  static const double maxOuter = 154;
  static const double _innerShare = 104 / 154;
  static const double _gap = 4;
  static const double _corner = 6;

  final double outer;

  double get inner => outer * _innerShare;
  Size get size => Size(outer * 2 + 2, outer + 12);
  Offset get center => Offset(outer + 1, outer + 6);

  /// The outline of each slice, left to right, with 4dp parallel gaps and
  /// softly rounded corners.
  List<Path> slices(List<double> sweeps) {
    var at = math.pi;
    final paths = <Path>[];
    for (var i = 0; i < sweeps.length; i++) {
      final from = at;
      final to = at + sweeps[i];
      at = to;
      paths.add(_slice(from, to, first: i == 0, last: i == sweeps.length - 1));
    }
    return paths;
  }

  Path _slice(
    double from,
    double to, {
    required bool first,
    required bool last,
  }) {
    final big = outer;
    final small = inner;
    // Half the gap as an angle at each radius keeps the two sides parallel.
    final o0 = from + (first ? 0 : _gap / 2 / big);
    final o1 = to - (last ? 0 : _gap / 2 / big);
    final i0 = from + (first ? 0 : _gap / 2 / small);
    final i1 = to - (last ? 0 : _gap / 2 / small);
    if (i1 <= i0 || o1 <= o0) return Path();
    final c = math.min(_corner, (i1 - i0) * small / 2.2);
    final oc = c / big;
    final ic = c / small;
    Offset p(double radius, double angle) =>
        center + Offset(math.cos(angle), math.sin(angle)) * radius;
    final path = Path();
    void move(Offset to) => path.moveTo(to.dx, to.dy);
    void line(Offset to) => path.lineTo(to.dx, to.dy);
    void curve(Offset via, Offset to) =>
        path.quadraticBezierTo(via.dx, via.dy, to.dx, to.dy);
    move(p(big - c, o0));
    curve(p(big, o0), p(big, o0 + oc));
    path.arcTo(
      Rect.fromCircle(center: center, radius: big),
      o0 + oc,
      math.max(0.0, o1 - o0 - 2 * oc),
      false,
    );
    curve(p(big, o1), p(big - c, o1));
    line(p(small + c, i1));
    curve(p(small, i1), p(small, i1 - ic));
    path.arcTo(
      Rect.fromCircle(center: center, radius: small),
      i1 - ic,
      -math.max(0.0, i1 - i0 - 2 * ic),
      false,
    );
    curve(p(small, i0), p(small + c, i0));
    path.close();
    return path;
  }
}

/// A half ring of separate shaded slices with its own figures inside. Tapping
/// a slice selects it (the others fade over 150 ms); tapping it again, or the
/// empty middle, goes back to nothing selected. New data tweens over 300 ms.
/// Reduced motion: both jump.
///
/// The ring is a picture to a screen reader: the rows below it carry every
/// figure, and [center] is read as text.
class HalfRing extends StatelessWidget {
  const HalfRing({
    super.key,
    required this.slices,
    required this.selected,
    required this.onSelect,
    required this.card,
    required this.center,
  });

  final List<HalfRingSlice> slices;

  /// The id of the selected slice, or null.
  final String? selected;
  final ValueChanged<String?> onSelect;

  /// The surface under the ring; the slices are shaded toward it.
  final Color card;

  /// What sits inside the ring, bottom aligned; it shrinks to fit.
  final Widget center;

  static const double dimmed = 0.28;
  static const Duration _data = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = HalfRingGeometry.fit(constraints.maxWidth);
        final sweeps = halfRingSweeps([for (final s in slices) s.value]);
        final shape = _Shape(sweeps, [for (final s in slices) s.color]);
        final alphas = _Alphas([
          for (final s in slices)
            selected == null || selected == s.id ? 1.0 : dimmed,
        ]);
        return Center(
          child: SizedBox(
            width: geometry.size.width,
            height: geometry.size.height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    key: const Key('half-ring'),
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapUp: (details) =>
                        _tap(geometry, sweeps, details.localPosition),
                    child: TweenAnimationBuilder<_Shape>(
                      tween: _ShapeTween(end: shape),
                      duration: Motion.of(context, _data),
                      curve: Motion.ease,
                      builder: (context, shape, _) =>
                          TweenAnimationBuilder<_Alphas>(
                            tween: _AlphaTween(end: alphas),
                            duration: Motion.of(context, Motion.fast),
                            curve: Curves.easeOut,
                            builder: (context, alphas, _) => CustomPaint(
                              painter: HalfRingPainter(
                                geometry: geometry,
                                sweeps: shape.sweeps,
                                colors: shape.colors,
                                alphas: alphas.values,
                                card: card,
                              ),
                            ),
                          ),
                    ),
                  ),
                ),
                // The figures sit on the ring's flat side, inside the hole.
                Positioned(
                  left: geometry.center.dx - geometry.inner * 0.85,
                  width: geometry.inner * 1.7,
                  bottom: geometry.size.height - geometry.center.dy,
                  height: geometry.inner * 0.86,
                  child: IgnorePointer(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: geometry.inner * 1.7,
                        ),
                        child: center,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _tap(HalfRingGeometry geometry, List<double> sweeps, Offset at) {
    final paths = geometry.slices(sweeps);
    for (var i = 0; i < paths.length; i++) {
      if (!paths[i].contains(at)) continue;
      Haptics.selection();
      onSelect(slices[i].id == selected ? null : slices[i].id);
      return;
    }
    if (selected != null) {
      Haptics.selection();
      onSelect(null);
    }
  }
}

class HalfRingPainter extends CustomPainter {
  const HalfRingPainter({
    required this.geometry,
    required this.sweeps,
    required this.colors,
    required this.alphas,
    required this.card,
  });

  final HalfRingGeometry geometry;
  final List<double> sweeps;
  final List<Color> colors;

  /// One opacity per slice; 1 unless another slice is selected.
  final List<double> alphas;
  final Color card;

  @override
  void paint(Canvas canvas, Size size) {
    final paths = geometry.slices(sweeps);
    for (var i = 0; i < paths.length; i++) {
      final bounds = paths[i].getBounds();
      if (bounds.isEmpty) continue;
      final alpha = i < alphas.length ? alphas[i] : 1.0;
      Color faded(Color c) => c.withValues(alpha: c.a * alpha);
      canvas.drawPath(
        paths[i],
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              faded(SliceShade.top(colors[i])),
              faded(SliceShade.calm(colors[i], card)),
            ],
          ).createShader(bounds),
      );
      canvas.drawPath(
        paths[i],
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = faded(SliceShade.edge(colors[i])),
      );
    }
  }

  @override
  bool shouldRepaint(covariant HalfRingPainter old) =>
      old.geometry.outer != geometry.outer ||
      old.card != card ||
      !listEquals(old.sweeps, sweeps) ||
      !listEquals(old.colors, colors) ||
      !listEquals(old.alphas, alphas);
}

@immutable
class _Shape {
  const _Shape(this.sweeps, this.colors);

  final List<double> sweeps;
  final List<Color> colors;

  @override
  bool operator ==(Object other) =>
      other is _Shape &&
      listEquals(other.sweeps, sweeps) &&
      listEquals(other.colors, colors);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(sweeps), Object.hashAll(colors));
}

class _ShapeTween extends Tween<_Shape> {
  _ShapeTween({super.end});

  @override
  _Shape lerp(double t) {
    final a = begin!;
    final b = end!;
    if (t >= 1) return b;
    final n = math.max(a.sweeps.length, b.sweeps.length);
    double at(List<double> l, int i) => i < l.length ? l[i] : 0;
    return _Shape(
      [
        for (var i = 0; i < n; i++)
          at(a.sweeps, i) + (at(b.sweeps, i) - at(a.sweeps, i)) * t,
      ],
      [
        for (var i = 0; i < n; i++)
          Color.lerp(
            i < a.colors.length ? a.colors[i] : b.colors[i],
            i < b.colors.length ? b.colors[i] : a.colors[i],
            t,
          )!,
      ],
    );
  }
}

@immutable
class _Alphas {
  const _Alphas(this.values);

  final List<double> values;

  @override
  bool operator ==(Object other) =>
      other is _Alphas && listEquals(other.values, values);

  @override
  int get hashCode => Object.hashAll(values);
}

class _AlphaTween extends Tween<_Alphas> {
  _AlphaTween({super.end});

  @override
  _Alphas lerp(double t) {
    final a = begin!.values;
    final b = end!.values;
    if (t >= 1) return end!;
    return _Alphas([
      for (var i = 0; i < b.length; i++)
        (i < a.length ? a[i] : 1.0) + (b[i] - (i < a.length ? a[i] : 1.0)) * t,
    ]);
  }
}

/// The figures inside a [HalfRing]: what they are, the amount and a caption.
class HalfRingCentre extends StatelessWidget {
  const HalfRingCentre({
    super.key,
    required this.selected,
    required this.title,
    required this.value,
    required this.caption,
    required this.hidden,
    this.share,
  });

  /// Stands in the amount's place: "42%".
  final String? share;

  /// The id of the selected slice, or null; a change cross-fades the figures.
  final String? selected;
  final String title;
  final double value;
  final String caption;
  final bool hidden;

  static const Duration _swap = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final quiet = AppType.label.copyWith(color: colors.textSecondary);
    final figure = AppType.figure.copyWith(
      height: 34 / 28,
      color: colors.textPrimary,
    );
    return AnimatedSwitcher(
      duration: Motion.of(context, _swap),
      child: Column(
        key: ValueKey('ring-centre-$selected'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: quiet,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: share != null
                ? Text(share!, style: figure)
                : hidden
                ? MoneyLabel(hiddenMoney(), style: figure)
                : RollingAmount(value: value, digitsStyle: figure),
          ),
          if (caption.isNotEmpty)
            MoneyLabel(caption, maxLines: 1, style: quiet),
        ],
      ),
    );
  }
}

/// A half ring's outline before there is anything to draw: six empty slices.
class HalfRingGhost extends StatelessWidget {
  const HalfRingGhost({super.key, this.width = 160});

  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, width / 2 + 2),
    painter: _GhostPainter(AppColors.of(context).track),
  );
}

class _GhostPainter extends CustomPainter {
  const _GhostPainter(this.color);

  final Color color;

  static const List<double> _shares = [42, 24, 15, 10, 7, 3];

  @override
  void paint(Canvas canvas, Size size) {
    const full = HalfRingGeometry._(HalfRingGeometry.maxOuter);
    final scale = size.width / full.size.width;
    canvas
      ..save()
      ..scale(scale)
      ..translate(0, -6);
    for (final slice in full.slices(halfRingSweeps(_shares))) {
      canvas.drawPath(slice, Paint()..color = color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GhostPainter old) => old.color != color;
}
