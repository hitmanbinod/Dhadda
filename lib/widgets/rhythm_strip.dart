import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'glance_card.dart' show GlanceMetrics;
import 'money_label.dart';
import 'tab_carry.dart';

/// Home's Daily rhythm: one round bar per day of the month over quiet dates.
///
/// Heights use the 90th percentile so rent does not flatten the rest. The
/// biggest day is in the text colour, today in the accent with its amount over
/// it, and a dashed line marks the usual day. Dates stand under day 1, 10, 20
/// and today. A tap on a bar or the date below it opens that day, and the bar
/// itself travels to History's date filter (see [TabCarry]).
class RhythmStrip extends StatelessWidget {
  const RhythmStrip({
    super.key,
    required this.daily,
    required this.todayIndex,
    required this.semanticsLabel,
    this.todayAmount = '',
    this.onOpenDay,
  });

  /// Spending per day, first to last day of the period.
  final List<double> daily;

  /// Index of today, or -1 when the period is not the current one.
  final int todayIndex;

  final String semanticsLabel;

  /// Written over today's bar. Empty: nothing spent today, or no today.
  final String todayAmount;

  /// Called with the index of the tapped day.
  final ValueChanged<int>? onOpenDay;

  static const double _bar = 6;
  static const double _radius = _bar / 2;
  static const double _empty = 5;
  static const double _tallest = 72;
  static const double _bubble = 24;
  static const double _dateWidth = 32;

  /// Days that get a date: 1, 10, 20 ... and today. A date that would touch
  /// today's, or a neighbour's, gives way.
  static List<int> datedDays(int days, int todayIndex) => [
    for (var i = 0; i < days; i++)
      if (i == todayIndex ||
          ((i == 0 || (i + 1) % 10 == 0) &&
              (todayIndex < 0 || (i - todayIndex).abs() >= 3)))
        i,
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final metrics = GlanceMetrics.of(context);
    final datesHeight = 16 * metrics.scale;
    final chartHeight = metrics.graphic - datesHeight - Spacing.xs;
    const barsHeight = _tallest;
    final days = daily.length;
    final spend = daily.fold(0.0, (sum, v) => sum + v);
    final elapsed = todayIndex >= 0 ? todayIndex + 1 : days;
    final average = elapsed > 0 ? spend / elapsed : 0.0;
    final positives = daily.where((v) => v > 0).toList()..sort();
    final p90 = positives.isEmpty
        ? 0.0
        : positives[((positives.length * 0.9).ceil() - 1).clamp(
            0,
            positives.length - 1,
          )];
    var most = 0;
    for (var i = 1; i < days; i++) {
      if (daily[i] > daily[most]) most = i;
    }

    bool none(int i) =>
        (todayIndex >= 0 && i > todayIndex) || daily[i] <= 0 || p90 <= 0;
    double heightOf(int i) => none(i)
        ? _empty
        : (daily[i] / p90).clamp(0.0, 1.0) * (barsHeight - _bar) + _bar;
    Color colorOf(int i) => none(i)
        ? colors.track
        : i == todayIndex
        ? colors.accent
        : i == most
        ? colors.textPrimary
        : colors.held;

    final date = AppType.small.copyWith(
      fontFeatures: AppType.tabular,
      color: colors.textSecondary,
    );
    final usual = p90 <= 0
        ? 0.0
        : (average / p90).clamp(0.0, 1.0) * (barsHeight - _bar) + _bar;
    return LayoutBuilder(
      builder: (context, constraints) {
        final slot = constraints.maxWidth / days;
        return Semantics(
          label: semanticsLabel,
          child: GestureDetector(
            key: const Key('home-rhythm-chart'),
            behavior: HitTestBehavior.opaque,
            // On release: a scroll that starts on the chart opens nothing.
            onTapUp: onOpenDay == null || slot <= 0
                ? null
                : (details) {
                    final i = (details.localPosition.dx / slot).floor().clamp(
                      0,
                      days - 1,
                    );
                    Haptics.selection();
                    TabCarry.from(
                      context,
                      () => onOpenDay!(i),
                      rect: Rect.fromLTWH(
                        (i + 0.5) * slot - _bar / 2,
                        chartHeight - heightOf(i),
                        _bar,
                        heightOf(i),
                      ),
                      fill: colorOf(i),
                      radius: _radius,
                    );
                  },
            child: ExcludeSemantics(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: chartHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _BarsPainter(
                              heights: [
                                for (var i = 0; i < days; i++) heightOf(i),
                              ],
                              colors: [
                                for (var i = 0; i < days; i++) colorOf(i),
                              ],
                              usual: usual,
                              guide: colors.textSecondary,
                            ),
                          ),
                        ),
                        if (todayAmount.isNotEmpty && !none(todayIndex))
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: heightOf(todayIndex) + Spacing.xs,
                            child: _amount(
                              colors,
                              slot * (todayIndex + 0.5) / constraints.maxWidth,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  SizedBox(
                    height: datesHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final i in datedDays(days, todayIndex))
                          Positioned(
                            left: i == 0
                                ? slot / 2 - _bar / 2
                                : (i + 0.5) * slot - _dateWidth / 2,
                            width: _dateWidth,
                            child: Text(
                              '${i + 1}',
                              key: ValueKey('rhythm-date-${i + 1}'),
                              textAlign: i == 0
                                  ? TextAlign.start
                                  : TextAlign.center,
                              maxLines: 1,
                              style: i == todayIndex
                                  ? date.copyWith(
                                      color: colors.accent,
                                      fontWeight: FontWeight.w700,
                                    )
                                  : date,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Today's amount, centred on its bar as far as the card's edges allow.
  Widget _amount(AppColors colors, double at) => SizedBox(
    height: _bubble,
    child: CustomSingleChildLayout(
      delegate: _OverBar(at),
      child: Container(
        height: _bubble,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
        decoration: BoxDecoration(
          color: colors.accent,
          borderRadius: BorderRadius.circular(8),
        ),
        // As wide as its amount, not as the card.
        child: Center(
          widthFactor: 1,
          child: MoneyLabel(
            todayAmount,
            maxLines: 1,
            textScaler: TextScaler.noScaling,
            style: AppType.small.copyWith(
              fontWeight: FontWeight.w500,
              color: colors.onAccent,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Puts the bubble over [at], a share of the width, and keeps it inside.
class _OverBar extends SingleChildLayoutDelegate {
  const _OverBar(this.at);

  final double at;

  @override
  Size getSize(BoxConstraints constraints) =>
      Size(constraints.maxWidth, RhythmStrip._bubble);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
    (size.width * at - child.width / 2).clamp(
      0.0,
      math.max(0.0, size.width - child.width),
    ),
    0,
  );

  @override
  bool shouldRelayout(_OverBar old) => old.at != at;
}

/// The bars and the dashed line of a usual day behind them.
class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.heights,
    required this.colors,
    required this.usual,
    required this.guide,
  });

  final List<double> heights;
  final List<Color> colors;
  final double usual;
  final Color guide;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / heights.length;
    final paint = Paint();
    for (final (i, height) in heights.indexed) {
      paint.color = colors[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            (i + 0.5) * slot - RhythmStrip._bar / 2,
            size.height - height,
            RhythmStrip._bar,
            height,
          ),
          const Radius.circular(RhythmStrip._radius),
        ),
        paint,
      );
    }
    if (usual <= 0) return;
    final at = size.height - usual;
    final dash = Paint()
      ..color = guide
      ..strokeWidth = 1;
    for (var from = 0.0; from < size.width; from += 7) {
      canvas.drawLine(
        Offset(from, at),
        Offset(math.min(from + 3, size.width), at),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.usual != usual ||
      old.guide != guide ||
      !listEquals(old.heights, heights) ||
      !listEquals(old.colors, colors);
}
