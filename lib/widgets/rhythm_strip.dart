import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'glance_card.dart' show GlanceMetrics;
import 'tab_carry.dart';

/// Home's Daily rhythm: one thin bar per day of the month over quiet dates.
///
/// Heights use the 90th percentile so rent does not flatten the rest; coral
/// marks days above twice the daily average. Dates stand under day 1 and every
/// fifth day, so any bar is at most two away from one, and under today in the
/// accent. A tap on a bar or the date below it opens that day, and the bar
/// itself travels to History's date filter (see [TabCarry]).
class RhythmStrip extends StatelessWidget {
  const RhythmStrip({
    super.key,
    required this.daily,
    required this.todayIndex,
    required this.semanticsLabel,
    this.onOpenDay,
  });

  /// Spending per day, first to last day of the period.
  final List<double> daily;

  /// Index of today, or -1 when the period is not the current one.
  final int todayIndex;

  final String semanticsLabel;

  /// Called with the index of the tapped day.
  final ValueChanged<int>? onOpenDay;

  static const double _radius = 2;
  static const double _dateSize = 11;
  static const double _dateWidth = 32;
  static const double _datesHeight = 16;

  /// Days that get a date: 1, 5, 10 ... and today. A date that would touch
  /// today's gives way to it.
  static List<int> datedDays(int days, int todayIndex) => [
    for (var i = 0; i < days; i++)
      if (i == todayIndex ||
          ((i == 0 || (i + 1) % 5 == 0) &&
              (todayIndex < 0 || (i - todayIndex).abs() >= 3)))
        i,
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final metrics = GlanceMetrics.of(context);
    final datesHeight = _datesHeight * metrics.scale;
    final chartHeight = metrics.graphic - datesHeight;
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
    final gap = days > 20 ? 1.0 : 2.0;

    double heightOf(int i) =>
        (todayIndex >= 0 && i > todayIndex) || daily[i] <= 0 || p90 <= 0
        ? 3
        : (daily[i] / p90).clamp(0.0, 1.0) * (chartHeight - 4) + 4;
    Color colorOf(int i) {
      if ((todayIndex >= 0 && i > todayIndex) || daily[i] <= 0) {
        return colors.track;
      }
      if (average > 0 && daily[i] > average * 2) return colors.expense;
      if (i == todayIndex) return colors.accent;
      return colors.textSecondary.withValues(alpha: 0.35);
    }

    final date = AppType.caption.copyWith(
      fontSize: _dateSize,
      height: _datesHeight / _dateSize,
      fontFeatures: AppType.tabular,
      color: colors.textSecondary,
    );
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
                        i * slot + gap,
                        chartHeight - heightOf(i),
                        slot - 2 * gap,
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
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < days; i++)
                          Expanded(
                            child: Container(
                              height: heightOf(i),
                              margin: EdgeInsets.symmetric(horizontal: gap),
                              decoration: BoxDecoration(
                                color: colorOf(i),
                                borderRadius: BorderRadius.circular(_radius),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: datesHeight,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final i in datedDays(days, todayIndex))
                          Positioned(
                            left: (i + 0.5) * slot - _dateWidth / 2,
                            width: _dateWidth,
                            child: Text(
                              '${i + 1}',
                              key: ValueKey('rhythm-date-${i + 1}'),
                              textAlign: TextAlign.center,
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
}
