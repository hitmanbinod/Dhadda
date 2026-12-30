import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../plan_math.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'bill_labels.dart';
import 'money_label.dart';
import 'tab_carry.dart';

/// Marks the day cells for accessibility tooling: a seventh of a narrow phone
/// is less than 48dp wide.
const String kCalendarDaySemantics = 'calendar-day';

/// A day: its bar, a gap, and the number in a circle.
const double _cellHeight = 72;
const double _barMax = 40;
const double _barMin = 3;
const double _barWidth = 12;
const double _barGap = 2;
const double _circle = 28;

/// BS days carry the AD day under the number.
const double _bsLine = 12;

/// The bill dot, with 1dp of card around it where it meets a bar.
const double _dot = 6;
const double _lineHeight = 60;
const double _amountMax = 160;

/// The Insights calendar: a month grid with a bar over each day, as high as its
/// share of the busiest day, a dot where a bill is due, and the lines of the
/// selected day in a panel under it. It brings the card's inner padding.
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

  /// The hide-amounts eye: figures are masked, bars stay.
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
    setState(() => _picked = day.date);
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
        Padding(
          // The seven columns reach 8dp past the title on either side.
          padding: const EdgeInsets.fromLTRB(
            Spacing.cardInset - Spacing.sm,
            Spacing.md,
            Spacing.cardInset - Spacing.sm,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _weekdays(colors),
              // Painted apart, so the lines below can move without
              // redrawing it.
              RepaintBoundary(child: _grid(context, colors, selected)),
            ],
          ),
        ),
        _legend(colors),
        Container(
          margin: const EdgeInsets.fromLTRB(
            Spacing.sm - 1,
            Spacing.md,
            Spacing.sm - 1,
            Spacing.sm - 1,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: colors.track.withValues(alpha: colors.track.a * 0.38),
            borderRadius: AppShape.of(context).innerRadius,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: _dayLines(context, colors, selected),
          ),
        ),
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
                  style: AppType.small.copyWith(color: colors.textSecondary),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _grid(BuildContext context, AppColors colors, CalendarDay selected) {
    final month = widget.month;
    final rows = (month.leading + month.days.length + 6) ~/ 7;
    var busiest = 1;
    for (final d in month.days) {
      if (d.inRange) busiest = math.max(busiest, d.cents);
    }
    return Column(
      children: [
        for (var row = 0; row < rows; row++)
          SizedBox(
            height: _cellHeight + (appIsBs ? _bsLine : 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: _slot(
                      colors,
                      row * 7 + column - month.leading,
                      busiest,
                      selected,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _slot(AppColors colors, int i, int busiest, CalendarDay selected) {
    final days = widget.month.days;
    if (i < 0 || i >= days.length) return const SizedBox.shrink();
    final d = days[i];
    return KeyedSubtree(
      key: ValueKey(d.day),
      child: _cell(colors, d, d.cents / busiest, d.date == selected.date),
    );
  }

  Widget _cell(AppColors colors, CalendarDay d, double share, bool selected) {
    final future = d.date.isAfter(_today);
    // A day still to come has no bar, a day without spending a stub.
    final spent = d.inRange && d.cents > 0;
    final bar = !d.inRange || (future && !spent)
        ? null
        : spent
        ? math.max(_barMin, share * _barMax)
        : _barMin;
    final ink = selected
        ? colors.onAccent
        : spent
        ? colors.textPrimary
        : colors.textSecondary;
    final duration = Motion.of(context, Motion.fast);
    final face = Column(
      key: Key('calendar-face-${d.day}'),
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: _barMax,
          width: _barWidth,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              if (bar != null)
                AnimatedContainer(
                  key: Key('calendar-bar-${d.day}'),
                  duration: duration,
                  width: _barWidth,
                  height: bar,
                  decoration: BoxDecoration(
                    color: !spent
                        ? colors.track
                        : selected
                        ? colors.accent
                        : colors.held,
                    borderRadius: BorderRadius.circular(
                      spent ? math.min(4, bar / 2) : 1.5,
                    ),
                  ),
                ),
              if (d.due.isNotEmpty)
                Positioned(
                  // Over the bar, or where a bar would begin.
                  bottom: math.min(
                    _barMax - _dot - 2,
                    bar == null ? 1 : bar + 1,
                  ),
                  child: Container(
                    key: Key('calendar-due-${d.day}'),
                    width: _dot + 2,
                    height: _dot + 2,
                    decoration: BoxDecoration(
                      color: colors.warn,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.card),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: _barGap),
        AnimatedContainer(
          key: selected ? const Key('calendar-selection') : null,
          duration: duration,
          width: _circle,
          height: _circle,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected
                ? colors.accent
                : colors.accent.withValues(alpha: 0),
            // Today keeps a ring while another day is picked.
            border: d.date == _today && !selected
                ? Border.all(color: colors.accent, width: 1.5)
                : null,
          ),
          // Large text fills the circle and no further.
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${d.day}',
                style: AppType.label.copyWith(
                  fontWeight: spent || selected
                      ? FontWeight.w500
                      : FontWeight.w400,
                  color: ink,
                ),
              ),
            ),
          ),
        ),
        if (appIsBs)
          SizedBox(
            height: _bsLine,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${d.date.day}',
                style: AppType.small.copyWith(
                  fontSize: 10,
                  height: 1.2,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
      ],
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
        borderRadius: BorderRadius.circular(Spacing.md),
        onTap: () => _select(d),
        child: face,
      ),
    );
  }

  /// What the dot means, and the day when there is one.
  Widget _legend(AppColors colors) {
    final due = [
      for (final d in widget.month.days)
        if (d.due.isNotEmpty) d.date,
    ];
    if (due.isEmpty) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.cardInset,
          Spacing.sm,
          Spacing.cardInset,
          0,
        ),
        child: Row(
          children: [
            Container(
              width: _dot,
              height: _dot,
              decoration: BoxDecoration(
                color: colors.warn,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                due.length == 1
                    ? 'Bill due ${appDayWithWeekday(due.single)}'
                    : 'Bill due',
                style: AppType.small.copyWith(color: colors.textSecondary),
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
    return lines;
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
        padding: EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.sm,
          onTap == null ? Spacing.lg : Spacing.sm,
          Spacing.sm,
        ),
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
                      style: AppType.value.copyWith(color: colors.textPrimary),
                    ),
                  ),
                  Text(
                    caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(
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
                    style: AppType.value.copyWith(color: colors.textPrimary),
                  ),
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: Spacing.sm),
              Icon(
                AppIcons.chevronRight,
                size: AppIconSize.nav,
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
