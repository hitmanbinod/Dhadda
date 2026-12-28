import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'money_label.dart';
import 'press_scale.dart';

/// Draws a card's whole inside. [open] says whether it is opened up, and is
/// null in a picture of the card; [padding] is the card's own.
typedef GlanceWhole =
    Widget Function(ValueNotifier<bool>? open, EdgeInsets padding);

/// One of Home's small cards: a figure, a picture of it, one line that
/// explains it. Every one has the same parts and the same height, so they line
/// up on Home and can share a [CardStack].
@immutable
class GlanceData {
  const GlanceData({
    required this.figure,
    required this.unit,
    required this.graphic,
    required this.note,
    this.meta = '',
    this.noteEnd = '',
    this.figureAlert = false,
    this.noteAlert = false,
    this.onTap,
  }) : whole = null;

  /// A card that draws itself and can open up where it stands. Open or closed,
  /// it is as tall as the others. [figure] and [unit] still say in words what it
  /// shows, for the stack's editor.
  const GlanceData.whole({
    required this.figure,
    required this.unit,
    required GlanceWhole this.whole,
  }) : meta = '',
       graphic = const SizedBox.shrink(),
       note = '',
       noteEnd = '',
       figureAlert = false,
       noteAlert = false,
       onTap = null;

  final String figure;

  /// What the figure is: "of रू 850", "by Dec 31".
  final String unit;

  /// Quiet text at the end of the figure's row.
  final String meta;

  /// Drawn [GlanceMetrics.graphic] high.
  final Widget graphic;

  final String note;
  final String noteEnd;

  /// Over plan, late: the figure or the note in the expense colour.
  final bool figureAlert;
  final bool noteAlert;

  final VoidCallback? onTap;

  final GlanceWhole? whole;
}

/// The parts' heights. They grow with the text size, up to [_maxScale]; cards
/// side by side in a stack always agree because all read them here.
class GlanceMetrics {
  const GlanceMetrics._(this.scale);

  factory GlanceMetrics.of(BuildContext context) => GlanceMetrics._(
    (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1.0, _maxScale),
  );

  static const double _maxScale = 1.6;

  final double scale;

  double get figure => 30 * scale;
  double get graphic => 56 * scale;
  double get note => 16 * scale;

  /// The whole card, its border included.
  double get card =>
      2 + 2 * Spacing.lg + figure + Spacing.md + graphic + Spacing.sm + note;
}

/// [data] in its own card.
class GlanceCard extends StatefulWidget {
  const GlanceCard({super.key, required this.data});

  final GlanceData data;

  @override
  State<GlanceCard> createState() => _GlanceCardState();
}

class _GlanceCardState extends State<GlanceCard> {
  final ValueNotifier<bool> _open = ValueNotifier(false);

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final card = AppCard(
      padding: EdgeInsets.zero,
      onTap: data.onTap,
      child: GlanceBody(data: data, open: _open, padding: kGlancePadding),
    );
    return data.whole == null ? card : GlancePress(open: _open, child: card);
  }
}

/// The app's press for a card that opens up: closed the whole card answers,
/// open only what is in it.
class GlancePress extends StatelessWidget {
  const GlancePress({super.key, required this.open, required this.child});

  final ValueNotifier<bool> open;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: open,
    child: child,
    builder: (context, open, child) =>
        PressScale(enabled: !open, child: child!),
  );
}

/// Between a small card's edge and its content.
const EdgeInsets kGlancePadding = EdgeInsets.all(Spacing.lg);

/// What is inside a [GlanceCard], without the card.
class GlanceBody extends StatelessWidget {
  const GlanceBody({
    super.key,
    required this.data,
    this.open,
    this.padding = EdgeInsets.zero,
  });

  final GlanceData data;

  /// See [GlanceWhole].
  final ValueNotifier<bool>? open;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => switch (data.whole) {
    final whole? => whole(open, padding),
    null => Padding(padding: padding, child: _parts(context)),
  };

  Widget _parts(BuildContext context) {
    final colors = AppColors.of(context);
    final metrics = GlanceMetrics.of(context);
    final quiet = AppType.caption.copyWith(color: colors.textSecondary);
    final small = quiet.copyWith(fontSize: 12);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: GlanceMetrics._maxScale,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: metrics.figure,
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.58,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: MoneyLabel(
                        data.figure,
                        maxLines: 1,
                        style: AppType.sectionTitle.copyWith(
                          fontSize: 24,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppType.tabular,
                          color: data.figureAlert
                              ? colors.expense
                              : colors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: MoneyLabel(
                      data.unit,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quiet,
                    ),
                  ),
                  if (data.meta.isNotEmpty) ...[
                    const SizedBox(width: Spacing.sm),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.34,
                      ),
                      child: Text(
                        data.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          SizedBox(height: metrics.graphic, child: data.graphic),
          const SizedBox(height: Spacing.sm),
          SizedBox(
            height: metrics.note,
            child: Row(
              children: [
                Expanded(
                  child: MoneyLabel(
                    data.note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: data.noteAlert
                        ? small.copyWith(color: colors.expense)
                        : small,
                  ),
                ),
                if (data.noteEnd.isNotEmpty) ...[
                  const SizedBox(width: Spacing.sm),
                  Text(data.noteEnd, maxLines: 1, style: small),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One entry of a [GlanceBar]'s legend: an amount over its name.
typedef GlanceKey = ({Color color, String name, String amount});

/// The usual picture: an 8dp bar over a legend of up to three amounts.
class GlanceBar extends StatelessWidget {
  const GlanceBar({super.key, required this.painter, required this.legend});

  final CustomPainter painter;
  final List<GlanceKey> legend;

  static const double height = 8;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ExcludeSemantics(
          child: Padding(
            // Room for the marks that stand out of the bar.
            padding: const EdgeInsets.only(top: 2),
            child: SizedBox(
              height: height,
              child: CustomPaint(painter: painter),
            ),
          ),
        ),
        Row(
          children: [
            for (final (i, key) in legend.indexed) ...[
              if (i > 0) const SizedBox(width: Spacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MoneyLabel(
                      key.amount,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.captionStrong.copyWith(
                        fontSize: 14,
                        height: 18 / 14,
                        fontFeatures: AppType.tabular,
                        color: colors.textPrimary,
                      ),
                    ),
                    Row(
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: key.color,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox.square(dimension: 8),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            key.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.caption.copyWith(
                              fontSize: 12,
                              height: 16 / 12,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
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

/// A rounded track filled from the left by [parts], shares of the whole width
/// with 2dp between them. [tick] marks a limit the parts run past.
class SharesPainter extends CustomPainter {
  const SharesPainter({
    required this.parts,
    required this.track,
    this.tick,
    this.tickColor,
    this.shown = 1,
  });

  final List<(double, Color)> parts;
  final Color track;
  final double? tick;
  final Color? tickColor;

  /// 0..1: how much of the fill is drawn, for [MeterFill].
  final double shown;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, radius));
    canvas.drawRect(Offset.zero & size, Paint()..color = track);
    var x = 0.0;
    for (final (i, (share, color)) in parts.indexed) {
      final to = x + size.width * share * shown;
      final gap = i < parts.length - 1 && to - x > 3 ? 2.0 : 0.0;
      canvas.drawRect(
        Rect.fromLTRB(x, 0, to - gap, size.height),
        Paint()..color = color,
      );
      x = to;
    }
    canvas.restore();
    final mark = tick;
    if (mark == null || tickColor == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * mark, size.height / 2),
          width: 2,
          height: size.height * 2,
        ),
        const Radius.circular(1),
      ),
      Paint()..color = tickColor!,
    );
  }

  @override
  bool shouldRepaint(SharesPainter old) =>
      old.shown != shown ||
      old.track != track ||
      old.tick != tick ||
      old.tickColor != tickColor ||
      !_same(old.parts, parts);

  static bool _same(List<(double, Color)> a, List<(double, Color)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// A track of days with a dot on each day something is due.
class DueTrackPainter extends CustomPainter {
  const DueTrackPainter({
    required this.dots,
    required this.track,
    required this.card,
  });

  /// Where (0..1) and in which colour, soonest first.
  final List<(double, Color)> dots;
  final Color track;
  final Color card;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ),
      Paint()..color = track,
    );
    // The soonest is drawn last, over any it touches.
    for (final (at, color) in dots.reversed) {
      final center = Offset(6 + (size.width - 12) * at, size.height / 2);
      canvas.drawCircle(center, 8, Paint()..color = card);
      canvas.drawCircle(center, 6, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(DueTrackPainter old) =>
      old.track != track ||
      old.card != card ||
      !SharesPainter._same(old.dots, dots);
}

/// A month's running total to today, dotted on to where it is heading, with
/// the plan as a dashed line.
class PaceChart extends StatelessWidget {
  const PaceChart({
    super.key,
    required this.totals,
    required this.days,
    this.projected,
    this.plan,
  });

  /// Running total per day, from the first day to today.
  final List<double> totals;
  final int days;
  final double? projected;
  final double? plan;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PacePainter(
          totals: totals,
          days: days,
          projected: projected,
          plan: plan,
          line: colors.accent,
          guide: colors.textSecondary,
          card: colors.card,
          label: AppType.caption.copyWith(
            fontSize: 11,
            color: colors.textSecondary,
          ),
          scaler: MediaQuery.textScalerOf(context),
        ),
      ),
    );
  }
}

class _PacePainter extends CustomPainter {
  const _PacePainter({
    required this.totals,
    required this.days,
    required this.projected,
    required this.plan,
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
    var top = 1.0;
    for (final v in [totals.last, ?limit, ?goal]) {
      if (v > top) top = v;
    }
    const inset = 5.0;
    final bottom = size.height - 1;
    double x(int day) =>
        days <= 1 ? 0 : day / (days - 1) * (size.width - inset);
    double y(double v) => bottom - v / top * (bottom - inset);

    if (limit != null) {
      final at = y(limit);
      final dash = Paint()
        ..color = guide.withValues(alpha: 0.6)
        ..strokeWidth = 1;
      for (var from = 0.0; from < size.width; from += 7) {
        canvas.drawLine(Offset(from, at), Offset(from + 4, at), dash);
      }
      final text = TextPainter(
        text: TextSpan(text: 'Plan', style: label),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      // Over the line, or under it when there is no room above.
      final above = at - text.height - 1;
      text.paint(canvas, Offset(0, above >= 0 ? above : at + 2));
      text.dispose();
    }

    final path = Path()..moveTo(x(0), y(totals.first));
    for (var i = 1; i < totals.length; i++) {
      path.lineTo(x(i), y(totals[i]));
    }
    final now = Offset(x(totals.length - 1), y(totals.last));
    canvas.drawPath(
      Path.from(path)
        ..lineTo(now.dx, bottom)
        ..lineTo(x(0), bottom)
        ..close(),
      Paint()..color = line.withValues(alpha: 0.12),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    if (goal != null) {
      final end = Offset(x(days - 1), y(goal));
      final way = end - now;
      final dot = Paint()..color = line;
      for (var d = 9.0; d < way.distance - 6; d += 6) {
        canvas.drawCircle(now + way * (d / way.distance), 1, dot);
      }
      canvas.drawCircle(end, 4, Paint()..color = card);
      canvas.drawCircle(
        end,
        3,
        Paint()
          ..color = line
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
    canvas.drawCircle(now, 5.5, Paint()..color = card);
    canvas.drawCircle(now, 4, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_PacePainter old) =>
      !identical(old.totals, totals) ||
      old.days != days ||
      old.projected != projected ||
      old.plan != plan ||
      old.line != line ||
      old.guide != guide ||
      old.card != card ||
      old.scaler != scaler;
}
