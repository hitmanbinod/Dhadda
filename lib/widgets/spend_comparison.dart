import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../app_dates.dart';
import '../calendar/period.dart';
import '../format.dart';
import '../models.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'money_label.dart';

/// The one place the Home insight wording lives. Change these strings to
/// reword the comparison everywhere it is shown.
const String kSpendComparisonLess = 'less than this time last month';
const String kSpendComparisonMore = 'more than this time last month';
const String kSpendComparisonSame = 'same as this time last month';
const String kSpendComparisonNoBaseline = 'No spending this time last month';

/// Month-to-date spending against the same span in the previous month.
class SpendComparison {
  const SpendComparison({
    required this.current,
    required this.previous,
    required this.percent,
    required this.direction,
    this.hasBaseline = true,
  });

  final double current;
  final double previous;

  /// Whole-number magnitude of the change.
  final int percent;

  /// -1 less, 0 same, +1 more.
  final int direction;

  /// False when last month's same span had no spending: the row then states
  /// that neutrally instead of hiding.
  final bool hasBaseline;
}

/// Compares day 1 through [now] inclusive with the same day span one month
/// earlier, in the app calendar's months (Gregorian outside the BS table).
/// Returns null when there is no spending on either side (the Home line is
/// hidden in that case).
SpendComparison? monthToDateComparison(Iterable<Txn> txns, DateTime now) {
  final calendar = appCalendar.isBs && !appCalendar.supports(now)
      ? const GregorianCalendarSystem()
      : appCalendar;
  final month = calendar.periodOf(now);
  final before = calendar.previous(month);
  final today = daysBetween(month.start, now);
  // A shorter month before is compared up to its last day.
  final day = math.min(today, before.daysInPeriod - 1);
  int after(DateTime first, int offset) => DateTime(
    first.year,
    first.month,
    first.day + offset + 1,
  ).millisecondsSinceEpoch;
  final start = month.start.millisecondsSinceEpoch;
  final end = after(month.start, today);
  final prevStart = before.start.millisecondsSinceEpoch;
  final prevEnd = after(before.start, day);

  var currentSpend = 0.0;
  var previousSpend = 0.0;
  for (final t in txns) {
    if (!t.isExpense) continue;
    final d = t.date;
    if (d >= start && d < end) {
      currentSpend += t.amount;
    } else if (d >= prevStart && d < prevEnd) {
      previousSpend += t.amount;
    }
  }
  if (previousSpend <= 0) {
    // No baseline: state it neutrally while there is current spending; with
    // nothing on either side the row stays hidden.
    if (currentSpend <= 0) return null;
    return SpendComparison(
      current: currentSpend,
      previous: 0,
      percent: 0,
      direction: 0,
      hasBaseline: false,
    );
  }

  final delta = currentSpend - previousSpend;
  final direction = delta.abs() < 0.005 ? 0 : (delta < 0 ? -1 : 1);
  final percent = (delta.abs() / previousSpend * 100).round();
  return SpendComparison(
    current: currentSpend,
    previous: previousSpend,
    percent: direction == 0 ? 0 : (percent == 0 ? 1 : percent),
    direction: direction,
  );
}

/// Small muted insight under the Balance amount: an arrow and one sentence
/// with the bold, colour-coded percentage. No filled pill.
class SpendComparisonLine extends StatelessWidget {
  const SpendComparisonLine({
    super.key,
    required this.comparison,
    this.hidden = false,
    this.onHero = false,
  });

  final SpendComparison comparison;

  /// While the hide-amounts eye is on, the trend would hint at the amounts,
  /// so the line becomes one muted run of the masked dots at the same height.
  final bool hidden;

  /// On the balance card, in its colours.
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final lower = comparison.direction < 0;
    final quiet = onHero ? colors.heroMute : colors.textSecondary;
    final muted = AppType.label.copyWith(color: quiet);
    if (hidden) {
      return Semantics(
        label: 'Comparison hidden',
        child: ExcludeSemantics(
          child: MoneyLabel(
            '\u2022\u2022\u2022\u2022',
            key: const Key('spend-comparison-hidden'),
            maxLines: 1,
            style: muted,
          ),
        ),
      );
    }
    if (!comparison.hasBaseline) {
      return Semantics(
        label: kSpendComparisonNoBaseline,
        child: Row(
          children: [
            Icon(AppIcons.info, size: 16, color: quiet),
            const SizedBox(width: AppSpacing.labelToValue),
            Expanded(
              child: Text(
                kSpendComparisonNoBaseline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          ],
        ),
      );
    }
    return TrendLine(
      direction: comparison.direction,
      figure: '${percentText(comparison.percent)} ${lower ? 'less' : 'more'}',
      tail: (lower ? kSpendComparisonLess : kSpendComparisonMore).substring(5),
      same: kSpendComparisonSame,
      onHero: onHero,
    );
  }
}

/// An arrow and one sentence with its figure in bold: green going down, plain
/// text going up, which is no alarm. Home's comparison and the period review
/// both draw it.
class TrendLine extends StatelessWidget {
  const TrendLine({
    super.key,
    required this.direction,
    required this.figure,
    required this.tail,
    required this.same,
    this.onHero = false,
  });

  /// -1 less, 0 same, +1 more.
  final int direction;
  final String figure;
  final String tail;

  /// The whole sentence when [direction] is 0.
  final String same;

  /// On the balance card, in its colours.
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tint = direction < 0
        ? (onHero ? colors.heroIncome : colors.income)
        : (onHero ? colors.heroInk : colors.textPrimary);
    final quiet = onHero ? colors.heroMute : colors.textSecondary;
    final muted = AppType.label.copyWith(color: quiet);
    return Semantics(
      label: direction == 0 ? same : '$figure $tail',
      child: ExcludeSemantics(
        child: Row(
          children: [
            Icon(
              direction > 0 ? AppIcons.arrowUp : AppIcons.arrowDown,
              size: 16,
              color: direction == 0 ? quiet : tint,
            ),
            const SizedBox(width: AppSpacing.labelToValue),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: direction == 0
                      ? [TextSpan(text: same, style: muted)]
                      : [
                          TextSpan(
                            text: figure,
                            style: muted.copyWith(
                              fontWeight: FontWeight.w500,
                              color: tint,
                            ),
                          ),
                          TextSpan(text: ' $tail', style: muted),
                        ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
