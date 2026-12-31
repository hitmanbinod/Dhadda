import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../format.dart';
import '../plan_math.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'account_icon.dart' show singleAccountEmoji;
import 'app_card.dart';
import 'app_icon.dart';
import 'category_icon.dart';
import 'form/form_sheet.dart' show formIconFor;
import 'meter_fill.dart';
import 'money_label.dart';

/// The icon value a new goal starts with.
final String kGoalDefaultIcon = 'code:${Icons.savings_outlined.codePoint}';

/// The goal's stored colour, or the accent when it has none.
Color goalTint(int color, AppColors colors) =>
    color == 0 ? colors.accent : Color(color);

/// [goalTint] as ink on a card: lifted only when the saved colour would be too
/// faint to see. The stored value is never changed.
Color goalInk(BuildContext context, Goal goal) {
  final colors = AppColors.of(context);
  return glyphColorOnTile(
    goalTint(goal.color, colors),
    colors.card,
    Theme.of(context).brightness,
  );
}

/// The goal's emoji, else its icon.
class GoalGlyph extends StatelessWidget {
  const GoalGlyph({
    super.key,
    required this.goal,
    required this.size,
    required this.color,
  });

  final Goal goal;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final emoji = goal.iconType == kAccountIconTypeEmoji
        ? singleAccountEmoji(goal.iconValue)
        : '';
    if (emoji.isNotEmpty) return EmojiGlyph(emoji, size: size);
    return AppIcon(
      goal.iconValue.isEmpty || goal.iconType == kAccountIconTypeEmoji
          ? AppIcons.goal
          : formIconFor(goal.iconValue),
      size: size,
      color: color,
    );
  }
}

/// How far along a goal is, around [child]. It fills with the shared meter
/// motion; reduced motion draws the final arc.
class GoalRing extends StatelessWidget {
  const GoalRing({
    super.key,
    required this.meterKey,
    required this.progress,
    required this.size,
    required this.stroke,
    required this.color,
    required this.child,
  });

  final String meterKey;

  /// 0..1.
  final double progress;
  final double size;
  final double stroke;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final track = AppColors.of(context).track;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: MeterFill(
              meterKey: meterKey,
              value: progress,
              builder: (context, shown) => CustomPaint(
                painter: GoalRingPainter(
                  progress: shown,
                  color: color,
                  track: track,
                  stroke: stroke,
                ),
              ),
            ),
          ),
          Center(child: child),
        ],
      ),
    );
  }
}

class GoalRingPainter extends CustomPainter {
  const GoalRingPainter({
    required this.progress,
    required this.color,
    required this.track,
    required this.stroke,
  });

  final double progress;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    final paint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, paint);
    if (progress <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.min(progress, 1) * 2 * math.pi,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(GoalRingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.track != track ||
      old.stroke != stroke;
}

/// "Oct 2027", or "Chaitra 2083" in Bikram Sambat.
String goalMonthLabel(DateTime d) => appIsBs && bs.isSupported(d)
    ? appMonthStr(d)
    : DateFormat('MMM y').format(d);

/// Saved over target, 0..1.
double goalProgress(double saved, double target) {
  final cents = moneyCents(target);
  return cents <= 0 ? 0 : (moneyCents(saved) / cents).clamp(0.0, 1.0);
}

bool goalReached(double saved, double target) =>
    moneyCents(saved) >= moneyCents(target);

/// One goal on Plan: ring, name, saved of target, and what it takes.
class GoalCard extends StatelessWidget {
  const GoalCard({
    super.key,
    required this.goal,
    required this.saved,
    required this.monthly,
    required this.today,
    required this.hidden,
    required this.onTap,
  });

  final Goal goal;
  final double saved;

  /// What to set aside each month; null without a date or once reached.
  final double? monthly;
  final DateTime today;
  final bool hidden;
  final VoidCallback onTap;

  String _pace() {
    if (goalReached(saved, goal.target)) return 'Reached';
    final date = goal.targetDate == null
        ? null
        : parseIsoDay(goal.targetDate!);
    final need = monthly;
    if (date == null || need == null) return 'No date';
    if (date.isBefore(DateTime(today.year, today.month, today.day))) {
      return 'Date passed · ${goalMonthLabel(date)}';
    }
    return '${moneyOrHidden(need, hidden)} a month · '
        'by ${goalMonthLabel(date)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = goalInk(context, goal);
    final caption = AppType.caption.copyWith(
      fontSize: DesignTokens.listSubtitleSize,
      color: colors.textSecondary,
    );
    // Outside the card, so its tap and its words are one node.
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: AppCard(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.screen,
            vertical: Spacing.lg,
          ),
          onTap: onTap,
          child: Row(
            children: [
              ExcludeSemantics(
                child: GoalRing(
                  meterKey: 'goal-card-${goal.id}',
                  progress: goalProgress(saved, goal.target),
                  size: Sizes.minTap,
                  stroke: 5,
                  color: ink,
                  child: GoalGlyph(goal: goal, size: 20, color: ink),
                ),
              ),
              const SizedBox(width: DesignTokens.listGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      goal.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.listTitleSize,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    MoneyLabel(
                      '${moneyOrHidden(saved, hidden)} of '
                      '${moneyOrHidden(goal.target, hidden)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: caption,
                    ),
                    MoneyLabel(
                      _pace(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Icon(AppIcons.chevronRight, color: colors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
