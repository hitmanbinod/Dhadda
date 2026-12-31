import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'goal_card.dart' show GoalGlyph;
import 'meter_fill.dart';
import 'money_label.dart';

/// The pictures on Home's small cards. Every one that is as wide as its card
/// fills [GlanceMetrics.graphic]; the words that say the same are beside it,
/// so a screen reader skips the drawing.

/// The month's plan as a row of ticks: spent, held for bills, still left.
class TickGauge extends StatelessWidget {
  const TickGauge({
    super.key,
    required this.meterKey,
    required this.spent,
    required this.held,
    required this.over,
    this.height = 28,
  });

  final String meterKey;

  /// Shares of the plan.
  final double spent;
  final double held;

  /// Past the plan: every tick in the expense colour.
  final bool over;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ExcludeSemantics(
      child: MeterFill(
        meterKey: meterKey,
        value: 1,
        builder: (context, shown) => SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: TickGaugePainter(
              spent: (over ? 1 : spent) * shown,
              held: over ? 0 : held * shown,
              spentColor: over ? colors.expense : colors.accent,
              heldColor: colors.held,
              track: colors.track,
            ),
          ),
        ),
      ),
    );
  }
}

class TickGaugePainter extends CustomPainter {
  const TickGaugePainter({
    required this.spent,
    required this.held,
    required this.spentColor,
    required this.heldColor,
    required this.track,
  });

  final double spent;
  final double held;
  final Color spentColor;
  final Color heldColor;
  final Color track;

  static const double tick = 4;
  static const double step = 7;

  /// How many of [count] ticks are spent and how many are held. Whatever is
  /// more than nothing shows at least one, and a plan that is not used up
  /// keeps one empty.
  static (int, int) split(int count, double spent, double held) {
    var a = (spent * count).round();
    if (spent > 0 && a == 0) a = 1;
    if (spent < 1 && a >= count) a = count - 1;
    var b = (held * count).round();
    if (held > 0 && b == 0) b = 1;
    if (spent + held < 1 && a + b >= count) b = count - a - 1;
    return (a.clamp(0, count), b.clamp(0, count - a));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final count = math.max(2, ((size.width + step - tick) / step).floor());
    // The first and the last tick end on the card's edges.
    final pitch = (size.width - tick) / (count - 1);
    final (a, b) = split(count, spent, held);
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      paint.color = i < a
          ? spentColor
          : i < a + b
          ? heldColor
          : track;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * pitch, 0, tick, size.height),
          const Radius.circular(tick / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(TickGaugePainter old) =>
      old.spent != spent ||
      old.held != held ||
      old.spentColor != spentColor ||
      old.heldColor != heldColor ||
      old.track != track;
}

/// One entry of a legend: its colour, its name, its amount.
typedef GlanceKey = ({Color color, String name, String amount});

/// A line of [DayLegend]: [short] ("रू 5.7B") stands in for [amount] when the
/// list has no room for the whole figures.
typedef DayKey = ({Color color, String name, String amount, String short});

/// The dot in front of a name. [hollow] is for what is not there yet: a ring.
class GlanceDot extends StatelessWidget {
  const GlanceDot(this.color, {super.key, this.hollow = false});

  final Color color;
  final bool hollow;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 8,
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: hollow ? AppColors.of(context).track : color,
        border: hollow ? Border.all(color: color, width: 1) : null,
      ),
    ),
  );
}

/// The plan's gauge over its three figures.
class PlanGauge extends StatelessWidget {
  const PlanGauge({
    super.key,
    required this.spent,
    required this.held,
    required this.over,
    required this.legend,
  });

  final double spent;
  final double held;
  final bool over;

  /// Spent, bills, left. The last one is drawn as what is still open.
  final List<GlanceKey> legend;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Spacing.screen),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => TickGauge(
              meterKey: 'home-plan-gauge',
              spent: spent,
              held: held,
              over: over,
              height: constraints.maxHeight,
            ),
          ),
        ),
        const SizedBox(height: Spacing.screen),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final (i, key) in legend.indexed) ...[
              if (i > 0) const SizedBox(width: Spacing.sm),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GlanceDot(key.color, hollow: i == legend.length - 1),
                        const SizedBox(width: 6),
                        Flexible(child: _name(colors, key.name)),
                      ],
                    ),
                    _amount(colors, key.amount),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

Widget _name(AppColors colors, String text, {Color? color}) => MoneyLabel(
  text,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: AppType.label.copyWith(color: color ?? colors.textSecondary),
);

/// An amount in a legend: a row's value on the label's 20dp line.
Widget _amount(AppColors colors, String text, {Color? color}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: MoneyLabel(
    text,
    maxLines: 1,
    style: AppType.value.copyWith(
      height: 20 / 16,
      color: color ?? colors.textPrimary,
    ),
  ),
);

/// Today's spending as slices of the day's allowance, the rest as track.
class DayRing extends StatelessWidget {
  const DayRing({
    super.key,
    required this.parts,
    required this.figure,
    required this.caption,
    this.alert = false,
  });

  /// Shares of the whole ring, clockwise from the top.
  final List<(double, Color)> parts;
  final String figure;
  final String caption;
  final bool alert;

  static const double stroke = 18;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return MeterFill(
      meterKey: 'home-today',
      value: 1,
      builder: (context, shown) => CustomPaint(
        painter: DayRingPainter(
          parts: parts,
          track: colors.track,
          shown: shown,
        ),
        child: Padding(
          // Inside the hole, away from its edge.
          padding: const EdgeInsets.symmetric(horizontal: stroke + 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: MoneyLabel(
                  figure,
                  maxLines: 1,
                  style: AppType.value.copyWith(
                    fontSize: 20,
                    height: 26 / 20,
                    color: alert ? colors.expense : colors.textPrimary,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: _name(colors, caption),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DayRingPainter extends CustomPainter {
  const DayRingPainter({
    required this.parts,
    required this.track,
    this.shown = 1,
  });

  final List<(double, Color)> parts;
  final Color track;
  final double shown;

  /// Between two slices, along the middle of the ring.
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide - DayRing.stroke) / 2;
    final box = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = DayRing.stroke;
    const whole = 2 * math.pi;
    final used = parts.fold(0.0, (sum, p) => sum + p.$1).clamp(0.0, 1.0);
    if (used * shown <= 0) {
      canvas.drawArc(box, 0, whole, false, paint..color = track);
      return;
    }
    final gap = _gap / radius;
    // One slice that fills the ring has no neighbour to keep away from.
    final alone = parts.length == 1 && used * shown >= 1;
    var at = -math.pi / 2;
    for (final (share, color) in [
      ...parts.map((p) => (p.$1 * shown, p.$2)),
      if (used * shown < 0.995) (1 - used * shown, track),
    ]) {
      final sweep = share * whole;
      final cut = alone ? 0.0 : math.min(gap, sweep * 0.5);
      canvas.drawArc(
        box,
        at + cut / 2,
        sweep - cut,
        false,
        paint..color = color,
      );
      at += sweep;
    }
  }

  @override
  bool shouldRepaint(DayRingPainter old) =>
      old.shown != shown || old.track != track || !_same(old.parts, parts);

  static bool _same(List<(double, Color)> a, List<(double, Color)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Today's biggest categories, at the foot of the card.
class DayLegend extends StatelessWidget {
  const DayLegend({super.key, required this.keys, this.empty = ''});

  final List<DayKey> keys;

  /// Said instead when there is nothing.
  final String empty;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (keys.isEmpty) {
      return Align(
        alignment: Alignment.bottomLeft,
        child: Text(
          empty,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.label.copyWith(color: colors.textSecondary),
        ),
      );
    }
    final style = AppType.label.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.textPrimary,
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Every amount in the same size: whole while all of them fit, short
        // when one does not.
        final room = (box.maxWidth - _dot - 6 - 6) * 6 / 11;
        final short = keys.any((k) => _width(context, k.amount, style) > room);
        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final key in keys)
              Padding(
                padding: const EdgeInsets.only(top: Spacing.sm),
                child: Row(
                  children: [
                    GlanceDot(key.color),
                    const SizedBox(width: 6),
                    Expanded(flex: 5, child: _name(colors, key.name)),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 6,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: MoneyLabel(
                          short ? key.short : key.amount,
                          maxLines: 1,
                          style: style,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  static const double _dot = 8;

  static double _width(BuildContext context, String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style.inFont(context)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

/// A month's running total to today, dotted on to where it is heading, with
/// the plan as a dashed line.
class PaceChart extends StatelessWidget {
  const PaceChart({
    super.key,
    required this.totals,
    required this.days,
    required this.start,
    required this.end,
    this.projected,
    this.plan,
    this.planLabel = '',
  });

  /// Running total per day, from the first day to today.
  final List<double> totals;
  final int days;
  final double? projected;
  final double? plan;

  /// "Plan रू 35,000", over its line.
  final String planLabel;

  /// Under the chart: its first day, and how much is still to come.
  final String start;
  final String end;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final small = AppType.small.copyWith(color: colors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: CustomPaint(
              painter: _PacePainter(
                totals: totals,
                days: days,
                projected: projected,
                plan: plan,
                planLabel: planLabel,
                line: colors.accent,
                guide: colors.textSecondary,
                card: colors.card,
                label: small.inFont(context),
                scaler: MediaQuery.textScalerOf(context),
              ),
            ),
          ),
        ),
        Row(
          children: [
            Expanded(child: Text(start, maxLines: 1, style: small)),
            Text(end, maxLines: 1, style: small),
          ],
        ),
      ],
    );
  }
}

class _PacePainter extends CustomPainter {
  const _PacePainter({
    required this.totals,
    required this.days,
    required this.projected,
    required this.plan,
    required this.planLabel,
    required this.line,
    required this.guide,
    required this.card,
    required this.label,
    required this.scaler,
  });

  final List<double> totals;
  final int days;
  final double? projected;
  final double? plan;
  final String planLabel;
  final Color line;
  final Color guide;
  final Color card;
  final TextStyle label;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    if (totals.isEmpty) return;
    final limit = plan;
    final goal = projected;
    var most = 1.0;
    for (final v in [totals.last, ?limit, ?goal]) {
      if (v > most) most = v;
    }
    final text = limit == null
        ? null
        : (TextPainter(
            text: maskedSpan(planLabel, label.fontSize!, style: label),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
            ellipsis: '…',
          )..layout(maxWidth: size.width));
    const above = 12.0;
    // Room over the highest line for the plan's words or today's marker.
    final top = above + (text == null ? 6 : text.height + Spacing.xs);
    final bottom = size.height - 2;
    double x(int day) => days <= 1 ? 0 : day / (days - 1) * size.width;
    double y(double v) => bottom - v / most * (bottom - top);

    if (limit != null) {
      final at = y(limit);
      final dash = Paint()
        ..color = guide
        ..strokeWidth = 1;
      for (var from = 0.0; from < size.width; from += 8) {
        canvas.drawLine(
          Offset(from, at),
          Offset(math.min(from + 4, size.width), at),
          dash,
        );
      }
      text!.paint(canvas, Offset(0, at - text.height - Spacing.xs));
      text.dispose();
    }

    final points = [
      for (final (i, v) in totals.indexed) Offset(x(i), y(v)),
    ];
    final now = points.last;
    final path = _smooth(points);
    canvas.drawPath(
      Path.from(path)
        ..lineTo(now.dx, bottom)
        ..lineTo(points.first.dx, bottom)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [line.withValues(alpha: 0.32), line.withValues(alpha: 0)],
        ).createShader(Rect.fromLTRB(0, now.dy, size.width, bottom)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    if (goal != null) {
      final way = Offset(x(days - 1), y(goal)) - now;
      final dot = Paint()..color = line;
      for (var d = 14.0; d <= way.distance; d += 6) {
        canvas.drawCircle(now + way * (d / way.distance), 1.5, dot);
      }
    }
    // Kept whole when today is the first or the last day.
    final marker = Offset(now.dx.clamp(7.0, size.width - 7), now.dy);
    canvas.drawCircle(marker, 9, Paint()..color = line.withValues(alpha: 0.25));
    canvas.drawCircle(marker, 7, Paint()..color = card);
    canvas.drawCircle(marker, 5, Paint()..color = line);
  }

  /// A running total only rises: a curve that is level at both ends of every
  /// step never dips below it.
  static Path _smooth(List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final middle = (a.dx + b.dx) / 2;
      path.cubicTo(middle, a.dy, middle, b.dy, b.dx, b.dy);
    }
    return path;
  }

  @override
  bool shouldRepaint(_PacePainter old) =>
      !identical(old.totals, totals) ||
      old.days != days ||
      old.projected != projected ||
      old.plan != plan ||
      old.planLabel != planLabel ||
      old.line != line ||
      old.guide != guide ||
      old.card != card ||
      old.label != label ||
      old.scaler != scaler;
}

/// The next days in a row, those something is due on in its colour, over the
/// first few of them by name.
class DueStrip extends StatelessWidget {
  const DueStrip({
    super.key,
    required this.weekdays,
    required this.dates,
    required this.due,
    required this.legend,
  });

  /// One letter and one date per day; the first is today.
  final List<String> weekdays;
  final List<int> dates;

  /// By day: the colour of what is due then.
  final Map<int, Color> due;
  final List<GlanceKey> legend;

  static const double _cell = 18;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < dates.length; i++)
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _cell),
                    child: _day(colors, i),
                  ),
                ),
            ],
          ),
        ),
        const Spacer(),
        Row(
          mainAxisAlignment: legend.length > 2
              ? MainAxisAlignment.spaceBetween
              : MainAxisAlignment.start,
          children: [
            for (final (i, key) in legend.indexed) ...[
              if (i > 0) SizedBox(width: legend.length > 2 ? 8 : 24),
              Flexible(
                // A long name gets more of the line than a short one.
                flex: key.name.length + 3,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      left: BorderSide(color: key.color, width: 3),
                    ),
                  ),
                  padding: const EdgeInsets.only(left: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _amount(colors, key.amount),
                      _name(colors, key.name),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _day(AppColors colors, int i) {
    final color = due[i];
    final today = i == 0;
    final ink = color != null
        ? inkOn(color)
        : today
        ? colors.accent
        : colors.textPrimary;
    Widget fit(String text, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, maxLines: 1, style: style),
    );
    return Column(
      children: [
        const SizedBox(height: Spacing.lg),
        fit(
          weekdays[i],
          AppType.small.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: Spacing.xs),
        AspectRatio(
          aspectRatio: 0.5,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
              border: today
                  ? Border.all(color: colors.accent, width: 1.5)
                  : null,
            ),
            child: Center(
              child: fit(
                '${dates[i]}',
                AppType.small.copyWith(
                  fontWeight: color != null || today ? FontWeight.w700 : null,
                  fontFeatures: AppType.tabular,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A goal as a slab that fills up with its own colour, over what is missing.
class GoalSlab extends StatelessWidget {
  const GoalSlab({
    super.key,
    required this.goal,
    required this.tint,
    required this.share,
    required this.by,
    required this.legend,
  });

  final Goal goal;
  final Color tint;
  final double share;

  /// "by June 2027", or empty.
  final String by;

  /// What is missing: names and amounts. Their colours are not drawn.
  final List<GlanceKey> legend;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final shape = AppShape.of(context);
    final title = AppType.value.copyWith(color: colors.textPrimary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Spacing.md),
        ClipRRect(
          borderRadius: shape.innerRadius,
          child: SizedBox(
            height: 64 * scale,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ColoredBox(color: tint.withValues(alpha: 0.14)),
                ),
                Positioned.fill(
                  child: MeterFill(
                    meterKey: 'home-goal-${goal.id}',
                    value: share,
                    builder: (context, shown) => FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: shown.clamp(0.0, 1.0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.34),
                          borderRadius: shape.innerRadius,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(
                            shape.tileAt(Radii.input, 40),
                          ),
                        ),
                        child: GoalGlyph(
                          goal: goal,
                          size: 22,
                          color: inkOn(tint),
                        ),
                      ),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              goal.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: title,
                            ),
                            if (by.isNotEmpty)
                              _name(
                                colors,
                                by,
                                color: colors.textPrimary.withValues(
                                  alpha: 0.78,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Text('${(share * 100).floor()}%', style: title),
                      const SizedBox(width: Spacing.xs),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        Row(
          children: [
            for (final (i, key) in legend.indexed) ...[
              if (i > 0) const SizedBox(width: 40),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _name(colors, key.name),
                    _amount(colors, key.amount),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// What comes back and what is owed, over the people it is with.
class SettleTiles extends StatelessWidget {
  const SettleTiles({
    super.key,
    required this.receive,
    required this.owe,
    required this.people,
    required this.note,
    this.noteAlert = false,
  });

  final String receive;
  final String owe;

  /// Everyone's name, those due first in front.
  final List<String> people;
  final String note;
  final bool noteAlert;

  static const int _faces = 5;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final shape = AppShape.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    Widget tile(IconData icon, String name, String amount, Color color) =>
        Expanded(
          child: Container(
            height: 72 * scale,
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.11),
              borderRadius: shape.innerRadius,
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.20),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(renderIcon(icon), size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _name(colors, name),
                      _amount(colors, amount, color: color),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
    return Column(
      children: [
        const SizedBox(height: Spacing.lg),
        Row(
          children: [
            tile(
              AppIcons.arrowIn,
              'To receive',
              receive,
              colors.income,
            ),
            const SizedBox(width: Spacing.sm),
            tile(
              AppIcons.arrowOut,
              'To pay back',
              owe,
              colors.expense,
            ),
          ],
        ),
        const Spacer(),
        Row(
          children: [
            _facesRow(colors),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: AppType.label.copyWith(
                  color: noteAlert ? colors.expense : colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _facesRow(AppColors colors) {
    final more = people.length - _faces;
    final shown = [
      for (final p in people.take(_faces))
        p.trim().isEmpty ? '?' : p.trim().characters.first.toUpperCase(),
      if (more > 0) '+$more',
    ];
    return ExcludeSemantics(
      child: SizedBox(
        width: 32.0 + (shown.length - 1) * 24,
        height: 32,
        child: Stack(
          children: [
            // Each one overlaps the one before it.
            for (final (i, text) in shown.indexed)
              Positioned(
                left: i * 24.0,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      colors.accent.withValues(alpha: 0.18),
                      colors.card,
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.card,
                      width: 2,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                  child: Text(
                    text,
                    textScaler: TextScaler.noScaling,
                    style: AppType.small.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.accent,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
