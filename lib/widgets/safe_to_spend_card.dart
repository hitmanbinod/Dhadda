import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../calendar/period.dart';
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'empty_state.dart';
import 'meter_fill.dart';
import 'money_label.dart';
import 'money_text.dart' show symbolOverhang;
import 'rolling_amount.dart';

/// The app calendar's month around [day] (Gregorian outside the BS table).
Period planPeriod(DateTime day) {
  final cal = appCalendar.isBs && !appCalendar.supports(day)
      ? const GregorianCalendarSystem()
      : appCalendar;
  return cal.periodOf(day);
}

/// The one "safe to spend" reckoning of the active books, so Home's card, the
/// Today card and Plan always agree. The plan is the sum of category budgets.
SafeToSpend safeToSpendFor(ExpenseStore store, DateTime now) =>
    computeSafeToSpend(
      plan: store.categories.fold<double>(
        0,
        (sum, c) => sum + math.max(0.0, store.budgetFor(c.id)),
      ),
      expenses: store.ledgerTransactions,
      bills: store.ledgerBills,
      period: planPeriod(now),
      today: now,
      paidFrom: store.transactions,
    );

/// Home's "Safe to spend": one figure per day, the plan as a bar (spent,
/// bills reserved, left) and a caption. Without a plan it asks for one and
/// never shows a made-up number.
class SafeToSpendCard extends StatelessWidget {
  const SafeToSpendCard({
    super.key,
    required this.data,
    required this.hidden,
    required this.onTap,
    this.onAddBudget,
  });

  final SafeToSpend data;
  final bool hidden;
  final VoidCallback onTap;

  /// Null leaves the action out (All accounts has no budgets to edit).
  final VoidCallback? onAddBudget;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (!data.hasPlan) {
      return AppCard(
        onTap: onTap,
        child: EmptyState(
          icon: AppIcons.monthlyPlan,
          title: 'Set a monthly plan',
          message:
              'Give categories a budget and Dhadda works out a daily '
              'amount.',
          actionLabel: onAddBudget == null ? null : 'Add budget',
          onAction: onAddBudget,
          padding: EdgeInsets.zero,
        ),
      );
    }

    final over = data.left < 0;
    final value = over ? -data.left : data.perDay;
    final unit = over ? 'over plan' : '/ day';
    final captionStyle = AppType.caption.copyWith(color: colors.textSecondary);
    final hero = AppType.largeTitle.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: AppType.tabular,
      color: over ? colors.expense : colors.textPrimary,
    );
    final spent = (data.spent / data.plan).clamp(0.0, 1.0);
    final reserved = (data.reserved / data.plan).clamp(0.0, 1.0 - spent);
    final bills = '${moneyOrHidden(data.reserved, hidden)} in bills';
    final days = '${data.daysLeft} ${data.daysLeft == 1 ? 'day' : 'days'} left';

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Safe to spend', style: captionStyle)),
              Icon(
                AppIcons.chevronRight,
                size: 20,
                color: colors.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: Spacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: symbolOverhang(displaySymbol(), hero.fontSize!),
                  ),
                  child: hidden
                      ? MoneyLabel(hiddenMoney(), maxLines: 1, style: hero)
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: RollingAmount(value: value, digitsStyle: hero),
                        ),
                ),
              ),
              const SizedBox(width: Spacing.xs),
              Text(
                unit,
                style: AppType.body.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.md),
          ExcludeSemantics(
            child: MeterFill(
              meterKey: 'home-safe-to-spend',
              value: 1,
              builder: (context, shown) => SizedBox(
                height: 8,
                child: CustomPaint(
                  painter: PlanBarPainter(
                    spent: spent * shown,
                    reserved: reserved * shown,
                    spentColor: colors.expense,
                    reservedColor: colors.warn,
                    track: colors.track,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          MoneyLabel(
            over
                ? '$days · $bills'
                : '${moneyOrHidden(data.left, hidden)} left this month · $bills',
            style: captionStyle,
          ),
        ],
      ),
    );
  }
}

/// The plan split into spent, bills reserved (hatched) and left (track).
/// [spent] and [reserved] are shares of the whole width.
@visibleForTesting
class PlanBarPainter extends CustomPainter {
  const PlanBarPainter({
    required this.spent,
    required this.reserved,
    required this.spentColor,
    required this.reservedColor,
    required this.track,
  });

  final double spent;
  final double reserved;
  final Color spentColor;
  final Color reservedColor;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    final a = size.width * spent;
    final b = a + size.width * reserved;
    canvas.drawRect(
      Rect.fromLTRB(0, 0, a, size.height),
      Paint()..color = spentColor,
    );
    if (b <= a) return;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(a, 0, b, size.height));
    canvas.drawRect(
      Rect.fromLTRB(a, 0, b, size.height),
      Paint()..color = reservedColor.withValues(alpha: 0.45),
    );
    final stripe = Paint()
      ..color = reservedColor
      ..strokeWidth = 3;
    for (var x = a - size.height; x < b + size.height; x += 6) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        stripe,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlanBarPainter old) =>
      old.spent != spent ||
      old.reserved != reserved ||
      old.spentColor != spentColor ||
      old.reservedColor != reservedColor ||
      old.track != track;
}
