import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'money_label.dart';

/// Cumulative spending over a period: the accent line with a soft fill under
/// it, the comparison period dashed, the projection to the period's end
/// dotted, a dot with its value where the line stops, and date labels.
class TrendChart extends StatelessWidget {
  const TrendChart({
    super.key,
    required this.current,
    required this.days,
    required this.previous,
    required this.projected,
    required this.pointLabel,
    required this.startLabel,
    required this.endLabel,
    required this.todayInRange,
  });

  /// One running total per day, from the period's first day to the last one
  /// drawn (today, in an open period).
  final List<double> current;

  /// Days in the whole period, the width of the x axis.
  final int days;

  /// The comparison period's running totals over the same axis; empty when
  /// compare is off.
  final List<double> previous;

  /// The figure the period ends on at this pace, or null.
  final double? projected;

  /// The value written over the dot.
  final String pointLabel;

  final String startLabel;
  final String endLabel;

  /// The line stops at today, which gets its own label.
  final bool todayInRange;

  static const Duration _data = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
    final label = AppType.caption.inFont(context).copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w500,
      color: colors.textSecondary,
    );
    final end = days <= 1 || current.length >= days
        ? 1.0
        : math.max(0.0, (current.length - 1) / (days - 1));
    return SizedBox(
      // The labels grow with the text size; the plot keeps its height.
      height: 116 + scaler.scale(12) * 1.35 + scaler.scale(11) * 1.35,
      child: TweenAnimationBuilder<_Lines>(
        tween: _LinesTween(end: _Lines(current, previous, projected, end)),
        duration: Motion.of(context, _data),
        curve: Motion.ease,
        builder: (context, lines, _) => CustomPaint(
          painter: _TrendPainter(
            lines: lines,
            accent: colors.accent,
            compare: colors.textSecondary.withValues(alpha: 0.7),
            guide: colors.hairline,
            card: colors.card,
            pointLabel: pointLabel,
            pointStyle: AppType.caption.inFont(context).copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
            startLabel: startLabel,
            endLabel: endLabel,
            todayInRange: todayInRange,
            labelStyle: label,
            scaler: scaler,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter({
    required this.lines,
    required this.accent,
    required this.compare,
    required this.guide,
    required this.card,
    required this.pointLabel,
    required this.pointStyle,
    required this.startLabel,
    required this.endLabel,
    required this.todayInRange,
    required this.labelStyle,
    required this.scaler,
  });

  final _Lines lines;
  final Color accent;
  final Color compare;
  final Color guide;
  final Color card;
  final String pointLabel;
  final TextStyle pointStyle;
  final String startLabel;
  final String endLabel;
  final bool todayInRange;
  final TextStyle labelStyle;
  final TextScaler scaler;

  TextPainter _text(String text, TextStyle style) => TextPainter(
    text: maskedSpan(text, style.fontSize ?? 11, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 1,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final current = lines.current;
    if (current.isEmpty) return;
    var max = 1.0;
    for (final v in current) {
      max = math.max(max, v);
    }
    for (final v in lines.previous) {
      max = math.max(max, v);
    }
    max = math.max(max, lines.projected ?? 0.0);

    final start = _text(startLabel, labelStyle);
    final finish = _text(endLabel, labelStyle);
    final top = scaler.scale(12) * 1.35 + 8;
    final bottom = size.height - start.height - 8;
    double y(double v) => bottom - v / max * (bottom - top);

    final guidePaint = Paint()
      ..color = guide
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final at = bottom - i * (bottom - top) / 2;
      canvas.drawLine(Offset(0, at), Offset(size.width, at), guidePaint);
    }

    // Room for the dot when the line runs to the right edge.
    final width = size.width - 6;
    List<Offset> points(List<double> values, double span) => [
      for (var i = 0; i < values.length; i++)
        Offset(
          width * span * (values.length == 1 ? 1 : i / (values.length - 1)),
          y(values[i]),
        ),
    ];

    final line = points(current, lines.span);
    final last = line.last;
    final path = Path()..addPolygon(line, false);
    canvas.drawPath(
      Path.from(path)
        ..lineTo(last.dx, bottom)
        ..lineTo(line.first.dx, bottom)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: 0.28), accent.withValues(alpha: 0)],
        ).createShader(Rect.fromLTRB(0, top, size.width, bottom)),
    );

    if (lines.previous.isNotEmpty) {
      canvas.drawPath(
        _dashed(Path()..addPolygon(points(lines.previous, 1), false), 4, 4),
        Paint()
          ..color = compare
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    final projected = lines.projected;
    if (projected != null) {
      canvas.drawPath(
        _dashed(
          Path()..addPolygon([last, Offset(width, y(projected))], false),
          2,
          5,
        ),
        Paint()
          ..color = accent
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }

    canvas.drawCircle(last, 6, Paint()..color = card);
    canvas.drawCircle(last, 4, Paint()..color = accent);

    final value = _text(pointLabel, pointStyle);
    value.paint(
      canvas,
      Offset(
        // Left of the dot: the line so far is below it there, and the
        // projection leaves to the right.
        (last.dx - value.width + 4).clamp(
          0.0,
          math.max(0.0, size.width - value.width),
        ),
        math.max(0.0, last.dy - value.height - 8),
      ),
    );
    value.dispose();

    // Today wins where labels would run into each other.
    final labelsAt = size.height - start.height;
    var from = 0.0;
    var to = size.width;
    if (todayInRange) {
      final today = _text('Today', labelStyle);
      final double room = math.max(0.0, size.width - today.width);
      final x = (last.dx - today.width / 2).clamp(0.0, room);
      today.paint(canvas, Offset(x, labelsAt));
      from = x;
      to = x + today.width;
      today.dispose();
    }
    if (!todayInRange || from > start.width + 6) {
      start.paint(canvas, Offset(0, labelsAt));
    }
    if (!todayInRange || to < size.width - finish.width - 6) {
      finish.paint(canvas, Offset(size.width - finish.width, labelsAt));
    }
    start.dispose();
    finish.dispose();
  }

  Path _dashed(Path path, double dash, double space) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        result.addPath(
          metric.extractPath(d, math.min(d + dash, metric.length)),
          Offset.zero,
        );
        d += dash + space;
      }
    }
    return result;
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.lines != lines ||
      old.accent != accent ||
      old.compare != compare ||
      old.guide != guide ||
      old.card != card ||
      old.pointLabel != pointLabel ||
      old.startLabel != startLabel ||
      old.endLabel != endLabel ||
      old.todayInRange != todayInRange ||
      old.scaler != scaler;
}

/// What the chart draws; [span] is how far along the axis the line reaches.
@immutable
class _Lines {
  const _Lines(this.current, this.previous, this.projected, this.span);

  final List<double> current;
  final List<double> previous;
  final double? projected;
  final double span;

  @override
  bool operator ==(Object other) =>
      other is _Lines &&
      listEquals(other.current, current) &&
      listEquals(other.previous, previous) &&
      other.projected == projected &&
      other.span == span;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(current),
    Object.hashAll(previous),
    projected,
    span,
  );
}

class _LinesTween extends Tween<_Lines> {
  _LinesTween({super.end});

  @override
  _Lines lerp(double t) {
    final a = begin!;
    final b = end!;
    if (t >= 1) return b;
    final pa = a.projected;
    final pb = b.projected;
    return _Lines(
      _lerpSeries(a.current, b.current, t),
      _lerpSeries(a.previous, b.previous, t),
      pa != null && pb != null ? pa + (pb - pa) * t : pb,
      a.span + (b.span - a.span) * t,
    );
  }
}

/// [v] stretched or squeezed to [n] points (linear), for tweening series of
/// different lengths.
List<double> _resample(List<double> v, int n) {
  if (v.length == n) return v;
  if (v.isEmpty) return List<double>.filled(n, 0);
  if (v.length == 1) return List<double>.filled(n, v.first);
  return [
    for (var i = 0; i < n; i++)
      () {
        final x = n == 1 ? 0.0 : i * (v.length - 1) / (n - 1);
        final lo = x.floor();
        final hi = math.min(lo + 1, v.length - 1);
        return v[lo] + (v[hi] - v[lo]) * (x - lo);
      }(),
  ];
}

List<double> _lerpSeries(List<double> a, List<double> b, double t) {
  if (a.isEmpty || b.isEmpty) return b;
  final n = math.max(a.length, b.length);
  final x = _resample(a, n);
  final y = _resample(b, n);
  return [for (var i = 0; i < n; i++) x[i] + (y[i] - x[i]) * t];
}
