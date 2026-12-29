import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../plan_math.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'bill_labels.dart';
import 'money_label.dart';
import 'segmented_tabs.dart';
import 'tab_carry.dart';

/// Marks the day cells for accessibility tooling: a month grid's days are 44dp
/// rows, not 48dp targets.
const String kCalendarDaySemantics = 'calendar-day';

/// Accent alpha of the four spending steps.
const List<double> kCalendarTints = [0.16, 0.30, 0.48, 0.72];

const double _rowHeight = 44;
const double _rowGap = 2;
const double _boxSize = 40;
const double _boxRadius = 12;
const double _outline = 2;

/// The bill dot with its 1dp ring, and where it ends in the 44dp row. BS days
/// carry a second line, so theirs is smaller.
const double _dot = 8;
const double _dotBs = 6;
const double _dotBottom = 40;
const double _lineHeight = 56;
const double _amountMax = 160;

/// The fill of a day at [step] (1-4).
Color calendarTint(AppColors colors, int step) =>
    colors.accent.withValues(alpha: kCalendarTints[step - 1]);

/// Text on a day at [step] (1-4): the primary ink, or on-accent where that is
/// too faint and on-accent reads better. Either is nudged only as far as it
/// needs to reach 4.5:1.
Color calendarInk(AppColors colors, int step) {
  final fill = Color.alphaBlend(calendarTint(colors, step), colors.card);
  final onPrimary = contrastRatio(colors.textPrimary, fill);
  final ink =
      onPrimary < 4.5 && contrastRatio(colors.onAccent, fill) > onPrimary
      ? colors.onAccent
      : colors.textPrimary;
  final lighter = ink.computeLuminance() > fill.computeLuminance();
  return SegmentedTabs.legibleOn(
    ink,
    fill,
    HSLColor.fromColor(ink).withLightness(lighter ? 1 : 0).toColor(),
  );
}

/// The Insights calendar: a month grid tinted by each day's spending, with a
/// dot where a bill is due, and the lines of the selected day under it.
class SpendingCalendar extends StatefulWidget {
  const SpendingCalendar({
    super.key,
    required this.month,
    required this.today,
    required this.hidden,
    required this.resetKey,
    this.picked,
    this.onPicked,
    this.onOpenDay,
    this.onOpenBill,
  });

  final CalendarMonth month;
  final DateTime today;

  /// The hide-amounts eye: figures are masked, tints stay.
  final bool hidden;

  /// Changes when the period, pills or calendar do: the selection starts over.
  final String resetKey;

  /// The day picked earlier under this [resetKey], kept by the screen.
  final DateTime? picked;
  final ValueChanged<DateTime>? onPicked;

  /// The day's spending line was tapped.
  final ValueChanged<DateTime>? onOpenDay;

  /// A bill line was tapped.
  final ValueChanged<String>? onOpenBill;

  @override
  State<SpendingCalendar> createState() => _SpendingCalendarState();
}

class _SpendingCalendarState extends State<SpendingCalendar> {
  late DateTime? _picked = widget.picked;

  /// Set by the first tap, so the outline does not fade in on arrival.
  bool _tapped = false;

  @override
  void didUpdateWidget(SpendingCalendar old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) _picked = widget.picked;
  }

  DateTime get _today =>
      DateTime(widget.today.year, widget.today.month, widget.today.day);

  /// The picked day, else today, else the last day with spending, else the
  /// period's last day.
  CalendarDay get _selected {
    final days = widget.month.days.where((d) => d.inRange).toList();
    for (final want in [_picked, _today]) {
      for (final d in days) {
        if (d.date == want) return d;
      }
    }
    return days.lastWhere((d) => d.count > 0, orElse: () => days.last);
  }

  void _select(CalendarDay day) {
    if (day.date == _selected.date) return;
    Haptics.selection();
    setState(() {
      _picked = day.date;
      _tapped = true;
    });
    widget.onPicked?.call(day.date);
  }

  String _money(int cents) => moneyOrHidden(cents / 100, widget.hidden);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final selected = _selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _weekdays(colors),
        const SizedBox(height: _rowGap),
        // Painted apart, so the lines below can move without redrawing it.
        RepaintBoundary(child: _grid(context, colors, selected)),
        _legend(colors),
        _dayLines(context, colors, selected),
      ],
    );
  }

  /// The selected day's lines: a new day's fade in while the card eases to
  /// their height, quick to start.
  Widget _dayLines(BuildContext context, AppColors colors, CalendarDay d) {
    final lines = AnimatedSwitcher(
      duration: Motion.of(context, Motion.fast),
      reverseDuration: Duration.zero,
      layoutBuilder: (current, previous) => Stack(
        children: [
          for (final w in previous)
            Positioned(top: 0, left: 0, right: 0, child: w),
          ?current,
        ],
      ),
      child: Column(
        key: ValueKey(d.date),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _lines(colors, d),
      ),
    );
    // A zero-length AnimatedSize would re-dirty its own layout.
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return lines;
    return AnimatedSize(
      alignment: Alignment.topCenter,
      duration: Motion.base,
      curve: Motion.ease,
      child: lines,
    );
  }

  Widget _weekdays(AppColors colors) => ExcludeSemantics(
    child: Row(
      children: [
        for (final letter in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 24),
              child: Center(
                child: Text(
                  letter,
                  style: AppType.caption.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _grid(BuildContext context, AppColors colors, CalendarDay selected) {
    final month = widget.month;
    final dot = appIsBs ? _dotBs : _dot;
    final rows = (month.leading + month.days.length + 6) ~/ 7;
    const pitch = _rowHeight + _rowGap;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = constraints.maxWidth / 7;
        final box = math.min(_boxSize, cell);
        int column(CalendarDay d) => (month.leading + d.day - 1) % 7;
        double top(CalendarDay d) => (month.leading + d.day - 1) ~/ 7 * pitch;
        return SizedBox(
          height: rows * pitch - _rowGap,
          child: Stack(
            children: [
              for (final d in month.days)
                Positioned(
                  key: ValueKey(d.day),
                  left: column(d) * cell,
                  top: top(d),
                  width: cell,
                  height: _rowHeight,
                  child: _cell(colors, d, box, d.date == selected.date),
                ),
              // The outline appears on the tapped day at once: a glide across
              // the grid started slowly and crossed other days.
              Positioned(
                left: column(selected) * cell + (cell - box) / 2,
                top: top(selected) + (_rowHeight - box) / 2,
                width: box,
                height: box,
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('ring-${selected.date}'),
                    tween: Tween(begin: _tapped ? 0 : 1, end: 1),
                    duration: Motion.of(context, Motion.fast),
                    curve: Curves.easeOut,
                    builder: (context, opacity, child) =>
                        Opacity(opacity: opacity, child: child),
                    child: DecoratedBox(
                      key: const Key('calendar-selection'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_boxRadius),
                        border: Border.all(
                          color: colors.textPrimary,
                          width: _outline,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Under the number, inside the day, clear of both outlines.
              for (final d in month.days)
                if (d.due.isNotEmpty)
                  Positioned(
                    left: column(d) * cell + (cell - dot) / 2,
                    top: top(d) + _dotBottom - dot,
                    width: dot,
                    height: dot,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        key: Key('calendar-due-${d.day}'),
                        decoration: BoxDecoration(
                          color: colors.warn,
                          shape: BoxShape.circle,
                          // Separates it from the darkest day tints.
                          border: Border.all(color: colors.card),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _cell(AppColors colors, CalendarDay d, double box, bool selected) {
    final muted = Theme.of(context).brightness == Brightness.dark
        ? DesignTokens.darkTextThree
        : DesignTokens.lightTextThree;
    final step = d.inRange ? d.step : 0;
    final future = d.date.isAfter(_today);
    final off = !d.inRange || future;
    final ink = step > 0
        ? calendarInk(colors, step)
        : off
        ? muted
        : colors.textPrimary;
    final sub = step > 0
        ? ink
        : off
        ? muted
        : colors.textSecondary;
    final face = Center(
      child: Container(
        key: Key('calendar-face-${d.day}'),
        width: box,
        height: box,
        padding: const EdgeInsets.all(_outline),
        decoration: BoxDecoration(
          color: step > 0 ? calendarTint(colors, step) : null,
          borderRadius: BorderRadius.circular(_boxRadius),
        ),
        // Over the padding, so today's outline takes no room from the text.
        foregroundDecoration: d.date == _today
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(_boxRadius),
                border: Border.all(color: muted, width: _outline),
              )
            : null,
        // Large text fills the box and no further.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${d.day}',
                style: AppType.amount.copyWith(
                  fontSize: 14,
                  height: 16 / 14,
                  color: ink,
                ),
              ),
              if (appIsBs)
                Text(
                  '${d.date.day}',
                  style: AppType.caption.copyWith(
                    fontSize: 9,
                    height: 10 / 9,
                    color: sub,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!d.inRange) return ExcludeSemantics(child: face);
    return Semantics(
      key: Key('calendar-day-${d.day}'),
      container: true,
      identifier: kCalendarDaySemantics,
      button: true,
      selected: selected,
      label: [
        appDayWithWeekday(d.date),
        if (d.cents > 0 && !widget.hidden) _money(d.cents),
        if (d.due.isNotEmpty) 'bill due',
      ].join(', '),
      onTap: () => _select(d),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(_boxRadius),
        onTap: () => _select(d),
        child: face,
      ),
    );
  }

  Widget _legend(AppColors colors) {
    final style = AppType.caption.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: colors.textSecondary,
    );
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 12),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Spacing.md,
          runSpacing: Spacing.xs,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Less', style: style),
                  for (var step = 1; step <= kCalendarTints.length; step++)
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.only(left: Spacing.xs),
                      decoration: BoxDecoration(
                        color: calendarTint(colors, step),
                        borderRadius: BorderRadius.circular(Spacing.xs),
                      ),
                    ),
                  const SizedBox(width: Spacing.xs),
                  Text('More', style: style),
                ],
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: colors.warn,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('Bill due', style: style),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _lines(AppColors colors, CalendarDay d) {
    final date = appDayWithWeekday(d.date);
    final spent = d.cents > 0;
    final openDay = widget.onOpenDay;
    final openBill = widget.onOpenBill;
    // A dot left on a past day is a bill still unpaid, worded and coloured as
    // on the bill and Plan screens.
    final late = d.date.isBefore(_today) ? billDueIn(_today, d.date) : null;
    final lines = <Widget>[
      if (spent)
        _line(
          colors,
          key: const Key('calendar-line-spent'),
          title: date,
          caption: d.count == 1 ? '1 entry' : '${d.count} entries',
          amount: _money(d.cents),
          onTap: openDay == null ? null : () => openDay(d.date),
        ),
      for (final bill in d.due)
        _line(
          colors,
          key: Key('calendar-line-bill-${bill.id}'),
          title: !spent
              ? date
              : bill.name.toLowerCase().endsWith('bill')
              ? bill.name
              : '${bill.name} bill',
          caption: spent
              ? late ?? 'Due this day'
              : late == null
              ? '${bill.name} due'
              : '${bill.name}, $late',
          captionColor: late == null ? colors.warn : colors.expense,
          amount: moneyOrHidden(bill.amount, widget.hidden),
          onTap: openBill == null ? null : () => openBill(bill.id),
        ),
      if (!spent && d.due.isEmpty)
        _line(
          colors,
          key: const Key('calendar-line-none'),
          title: date,
          caption: d.date.isAfter(_today) ? 'Nothing due' : 'No spending',
        ),
    ];
    return [
      for (final line in lines) ...[
        Divider(height: 1, thickness: 1, color: colors.hairline),
        line,
      ],
    ];
  }

  Widget _line(
    AppColors colors, {
    required Key key,
    required String title,
    required String caption,
    Color? captionColor,
    String? amount,
    VoidCallback? onTap,
  }) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _lineHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  CarryLabel(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.amount.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      fontWeight: FontWeight.w500,
                      color: captionColor ?? colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (amount != null) ...[
              const SizedBox(width: Spacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _amountMax),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MoneyLabel(
                    amount,
                    style: AppType.amount.copyWith(color: colors.textPrimary),
                  ),
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: Spacing.sm),
              Icon(
                AppIcons.chevronRight,
                size: 20,
                color: colors.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
    return MergeSemantics(
      key: key,
      child: onTap == null
          ? row
          : Semantics(
              button: true,
              child: Builder(
                builder: (context) => InkWell(
                  onTap: () => TabCarry.from(context, onTap),
                  child: row,
                ),
              ),
            ),
    );
  }
}
