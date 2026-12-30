import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../insight_data.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'chart_key.dart';
import 'money_label.dart';

/// The next round figure at or above [value], for the top gridline.
double niceCeiling(double value) {
  if (value <= 0) return 1;
  final unit = math
      .pow(10, (math.log(value) / math.ln10).floorToDouble())
      .toDouble();
  const steps = [1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 5.0, 6.0, 8.0, 10.0];
  for (final step in steps) {
    if (step * unit >= value - 1e-9) return step * unit;
  }
  return 10 * unit;
}

/// A gridline's figure in as few characters as read: 750, 1.75k, 3.5k, 2M.
String shortAmount(double value) {
  String trim(double v) {
    var s = v.toStringAsFixed(2);
    while (s.endsWith('0')) {
      s = s.substring(0, s.length - 1);
    }
    return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
  }

  if (value >= 1e12) return '${trim(value / 1e12)}T';
  if (value >= 1e9) return '${trim(value / 1e9)}B';
  if (value >= 1000000) return '${trim(value / 1000000)}M';
  if (value >= 1000) return '${trim(value / 1000)}k';
  return trim(value);
}

/// The Insights bar chart (Cash flow, Monthly rhythm, Weekday pattern): spent
/// (and, when there is income, earned) per bucket. Two dashed gridlines carry
/// their amount at the right; without an [axis] the bars stand alone. Spent is
/// half strength; the [current] bucket, if any, is drawn full.
class CashFlowChart extends StatelessWidget {
  const CashFlowChart({
    super.key,
    required this.buckets,
    required this.labels,
    this.current,
    required this.hidden,
    required this.shrinkLabels,
    this.axis = true,
  });

  final List<InsightBucket> buckets;

  /// One x label per bucket.
  final List<String> labels;

  /// The bucket to draw full (the busiest weekday), or null.
  final int? current;

  final bool hidden;

  /// Day ranges shrink to fit their slot; month names are cut off instead.
  final bool shrinkLabels;

  /// The gridlines and their amounts.
  final bool axis;

  static const double _plot = 110;
  static const Duration _data = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final earned = buckets.any((b) => b.income > 0);
    final top = niceCeiling(
      buckets.fold<double>(
        0,
        (m, b) => math.max(m, math.max(b.spend, b.income)),
      ),
    );
    final style = AppType.small.inFont(context).copyWith(
      color: colors.textSecondary,
    );
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
    final marks = axis
        ? [
            hidden ? '••••' : shortAmount(top),
            hidden ? '••••' : shortAmount(top / 2),
          ]
        : const <String>[];
    var axisWidth = 0.0;
    final lineHeight = scaler.scale(16);
    for (final text in marks) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      axisWidth = math.max(axisWidth, painter.width);
      painter.dispose();
    }
    if (axis) axisWidth = math.max(32, axisWidth.ceilToDouble() + Spacing.sm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          // The top amount is centred on its line.
          height: _plot + lineHeight / 2,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              if (axis)
                Positioned(
                  left: 0,
                  right: axisWidth,
                  bottom: 0,
                  height: _plot,
                  child: CustomPaint(
                    painter: _GridPainter(color: colors.hairline),
                  ),
                ),
              for (var i = 0; i < marks.length; i++)
                Positioned(
                  right: 0,
                  top: i * _plot / 2,
                  child: MoneyLabel(
                    marks[i],
                    maxLines: 1,
                    textScaler: scaler,
                    style: style,
                  ),
                ),
              Positioned(
                left: 0,
                right: axisWidth,
                bottom: 0,
                height: _plot,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < buckets.length; i++)
                      Expanded(
                        child: _column(
                          context,
                          buckets[i],
                          top: top,
                          spent: i == current ? colors.accent : colors.held,
                          income: colors.earned,
                          earned: earned,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Padding(
          padding: EdgeInsets.only(right: axisWidth),
          child: Row(
            children: [
              for (final label in labels)
                Expanded(
                  child: shrinkLabels
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(label, maxLines: 1, style: style),
                          ),
                        )
                      : Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                ),
            ],
          ),
        ),
        if (earned) ...[
          const SizedBox(height: Spacing.md),
          ChartKey(
            series: [
              (colors.held, 'Spent', ChartMark.bar),
              (colors.earned, 'Earned', ChartMark.bar),
            ],
          ),
        ],
      ],
    );
  }

  Widget _column(
    BuildContext context,
    InsightBucket bucket, {
    required double top,
    required Color spent,
    required Color income,
    required bool earned,
  }) {
    return Tooltip(
      triggerMode: TooltipTriggerMode.tap,
      message: hidden
          ? 'Amounts hidden'
          : earned
          ? 'Spent ${money(bucket.spend)} · Earned ${money(bucket.income)}'
          : 'Spent ${money(bucket.spend)}',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slot = constraints.maxWidth;
          // Two bars share a slot; one alone may be wider and rounder.
          final width = math.max(
            2.0,
            earned
                ? math.min(16.0, (slot * 0.84 - _gap) / 2)
                : math.min(28.0, slot * 0.64),
          );
          final round = earned ? 5.0 : 8.0;
          final foot = earned ? 2.0 : 3.0;
          Widget bar(double value, Color color) =>
              TweenAnimationBuilder<double>(
                tween: Tween<double>(
                  begin: 0,
                  end: value <= 0 ? 0 : math.max(4, value / top * _plot),
                ),
                duration: Motion.of(context, _data),
                curve: Motion.ease,
                builder: (context, h, _) => Container(
                  width: width,
                  height: h,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(math.min(round, width / 2)),
                      bottom: Radius.circular(math.min(foot, width / 2)),
                    ),
                  ),
                ),
              );
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // A bar without a partner stands over its label.
              if (bucket.spend > 0 || !earned) bar(bucket.spend, spent),
              if (bucket.spend > 0 && bucket.income > 0)
                const SizedBox(width: _gap),
              if (earned && bucket.income > 0) bar(bucket.income, income),
            ],
          );
        },
      ),
    );
  }

  static const double _gap = 4;
}

/// Dashed lines at the top and halfway; the bars stand on nothing.
class _GridPainter extends CustomPainter {
  const _GridPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i < 2; i++) {
      final y = i * size.height / 2 + 0.5;
      for (var x = 0.0; x < size.width; x += 6) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 3, size.width), y),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.color != color;
}
