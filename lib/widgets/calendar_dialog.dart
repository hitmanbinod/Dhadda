import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../calendar/bs_calendar_system.dart';
import '../calendar/bs_data.dart' as data;
import '../calendar/period.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import 'settings_row.dart' show PillSegments;

/// An inclusive range of calendar days (both at 00:00) returned by
/// [showRangePickerDialog]. A single day has [start] == [end].
@immutable
class DateRangeSelection {
  const DateRangeSelection({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

/// Picks one day, between [firstDate] and [lastDate].
Future<DateTime?> showDayPickerDialog({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? label,
}) async {
  final first = DateUtils.dateOnly(firstDate);
  final last = DateUtils.dateOnly(lastDate);
  var day = DateUtils.dateOnly(initialDate);
  if (day.isAfter(last)) day = last;
  if (day.isBefore(first)) day = first;
  final picked = await _show(
    context,
    CalendarDialog(
      start: day,
      end: day,
      first: first,
      last: last,
      label: label ?? 'Choose date',
    ),
  );
  return picked?.start;
}

/// Picks a month of the calendar chosen in Settings: one tap on it is enough.
/// Gives its first day.
Future<DateTime?> showMonthPickerDialog({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  required String label,
}) async {
  final day = DateUtils.dateOnly(initialDate);
  final picked = await _show(
    context,
    CalendarDialog(
      start: day,
      end: day,
      first: DateUtils.dateOnly(firstDate),
      last: DateUtils.dateOnly(lastDate),
      label: label,
      monthOnly: true,
    ),
  );
  return picked?.start;
}

/// Picks a first and a last day.
Future<DateRangeSelection?> showRangePickerDialog({
  required BuildContext context,
  required DateTime initialStart,
  required DateTime initialEnd,
}) => _show(
  context,
  CalendarDialog(
    start: DateUtils.dateOnly(initialStart),
    end: DateUtils.dateOnly(initialEnd),
    range: true,
    label: 'Choose dates',
  ),
);

Future<DateRangeSelection?> _show(BuildContext context, Widget dialog) {
  return showGeneralDialog<DateRangeSelection>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close the calendar',
    barrierColor: AppColors.of(context).shadow.withValues(alpha: 0.6),
    transitionDuration: Motion.of(context, Motion.fast),
    pageBuilder: (_, _, _) => dialog,
    transitionBuilder: (_, animation, _, child) {
      final eased = CurvedAnimation(parent: animation, curve: Motion.ease);
      return FadeTransition(
        opacity: eased,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(eased),
          child: child,
        ),
      );
    },
  );
}

/// The one calendar of Dhadda: a centred card for a single day or a [range].
///
/// AD | BS at the top right shows the same days in the other calendar, in this
/// card only: it opens in the one chosen in Settings and never changes it.
/// Always six weeks tall, so nothing moves under the finger from month to
/// month. A tap on the month name lists the year's months, and the arrows then
/// move a year.
class CalendarDialog extends StatefulWidget {
  const CalendarDialog({
    super.key,
    required this.start,
    required this.end,
    required this.label,
    this.first,
    this.last,
    this.range = false,
    this.monthOnly = false,
  });

  final DateTime start;
  final DateTime end;

  /// The days that can be picked; null means no limit.
  final DateTime? first;
  final DateTime? last;
  final bool range;

  /// Only the months are listed, and a tap on one is the answer. [label] is the
  /// title then, and there is no AD | BS: the page behind has one of them.
  final bool monthOnly;

  /// What is being picked, for TalkBack.
  final String label;

  @override
  State<CalendarDialog> createState() => _CalendarDialogState();
}

class _CalendarDialogState extends State<CalendarDialog> {
  static const double _row = 40;
  static const double _day = 38;
  static const double _weekdays = 24;
  static const double _tap = 44;
  static const double _bandAlpha = 0.16;
  static const double _offAlpha = 0.38;
  static const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  static final DateTime _bsFirst = data.bsFirstYearStartAd;
  static final DateTime _bsLast = bs.bsToAd(
    bs.BsDate(data.bsLastYear, 12, bs.daysInBsMonth(data.bsLastYear, 12)),
  );

  final DateTime _today = DateUtils.dateOnly(DateTime.now());
  late DateTime _start = widget.start;
  late DateTime? _end = widget.end.isBefore(widget.start) ? null : widget.end;

  /// Range: the next tap is a first day.
  bool _fresh = true;
  late bool _months = widget.monthOnly;

  /// Which way the days come in: -1 and 1 from a side, 0 in place.
  int _from = 0;

  late CalendarSystem _calendar = appIsBs && bs.isSupported(_start)
      ? const BsCalendarSystem()
      : const GregorianCalendarSystem();
  late Period _month = _calendar.periodOf(_start);

  bool get _isBs => _calendar.isBs;

  /// The first and last day the shown calendar can go to.
  DateTime? get _lo {
    final first = widget.first;
    if (!_isBs) return first;
    return first == null || first.isBefore(_bsFirst) ? _bsFirst : first;
  }

  DateTime? get _hi {
    final last = widget.last;
    if (!_isBs) return last;
    return last == null || last.isAfter(_bsLast) ? _bsLast : last;
  }

  bool _allowed(DateTime day) {
    final lo = _lo, hi = _hi;
    return !(lo != null && day.isBefore(lo)) &&
        !(hi != null && day.isAfter(hi));
  }

  /// Whether the month [index] has a day that can be picked. Asked before the
  /// month itself, which BS does not have outside its table.
  bool _hasMonth(int index) {
    final lo = _lo, hi = _hi;
    return !(lo != null && index < _calendar.periodOf(lo).index) &&
        !(hi != null && index > _calendar.periodOf(hi).index);
  }

  /// The month [step] away; in the list of months, the same month of another
  /// year, or the nearest one that year has.
  int? _stepTo(int step) {
    if (!_months) {
      final to = _month.index + step;
      return _hasMonth(to) ? to : null;
    }
    final to = _month.index + step * 12;
    final january = to - to % 12;
    for (var away = 0; away < 12; away++) {
      for (final index in [to - away, to + away]) {
        if (index >= january && index < january + 12 && _hasMonth(index)) {
          return index;
        }
      }
    }
    return null;
  }

  void _move(int step) {
    final to = _stepTo(step);
    if (to == null) return;
    setState(() {
      _from = step;
      _month = _calendar.periodByIndex(to);
    });
  }

  void _useCalendar(bool toBs) {
    if (toBs == _isBs) return;
    // The month with the chosen day when it is on show, else its first day.
    final anchor = _month.contains(_start) ? _start : _month.start;
    if (toBs && !bs.isSupported(anchor)) return;
    setState(() {
      _from = 0;
      _calendar = toBs
          ? const BsCalendarSystem()
          : const GregorianCalendarSystem();
      _month = _calendar.periodOf(anchor);
      // A month can lie outside the limits in one calendar only.
      final lo = _lo, hi = _hi;
      if (lo != null && !_hasMonth(_month.index)) {
        _month = _calendar.periodOf(anchor.isBefore(lo) ? lo : hi ?? lo);
      }
    });
  }

  /// A range: the first tap starts it, the second ends it. A day before the
  /// start (or the same one) starts it again.
  void _pick(DateTime day) {
    Haptics.selection();
    setState(() {
      if (!widget.range) {
        _start = _end = day;
      } else if (_fresh || !day.isAfter(_start)) {
        _start = day;
        _end = null;
        _fresh = false;
      } else {
        _end = day;
        _fresh = true;
      }
    });
  }

  String _headline() {
    final end = _end ?? _start;
    final text = appDayRange(_start, end, calendar: _calendar);
    final now = _yearOf(_today);
    final year = _yearOf(end);
    // The year only when it is not this one.
    if (year == null || (year == now && _yearOf(_start) == now)) return text;
    return _isBs ? '$text $year' : '$text, $year';
  }

  int? _yearOf(DateTime day) =>
      _calendar.supports(day) ? _calendar.periodOf(day).index ~/ 12 : null;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final days = daysBetween(_start, _end ?? _start) + 1;
    return Dialog(
      backgroundColor: colors.card,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.lg,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: AppShape.of(context).cornerRadius(28),
        side: BorderSide(color: colors.cardBorder),
      ),
      child: Semantics(
        namesRoute: true,
        scopesRoute: true,
        explicitChildNodes: true,
        label: widget.label,
        // The rows have set heights: larger text may fill them, not burst them.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _title(colors, text),
                const SizedBox(height: Spacing.xs),
                _monthRow(colors, text),
                _body(colors, text),
                const SizedBox(height: Spacing.sm),
                _footer(colors, text, days),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(AppColors colors, TextTheme text) => SizedBox(
    height: 40,
    child: Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                liveRegion: true,
                child: Text(
                  widget.monthOnly ? widget.label : _headline(),
                  key: const Key('picker-headline'),
                  maxLines: 1,
                  style: text.displaySmall!.copyWith(
                    fontSize: 28,
                    height: 36 / 28,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!widget.monthOnly) ...[
          const SizedBox(width: Spacing.md),
          PillSegments(
            compact: true,
            labels: const ['AD', 'BS'],
            keys: const [Key('picker-ad'), Key('picker-bs')],
            selected: _isBs ? 1 : 0,
            onChanged: (i) => _useCalendar(i == 1),
          ),
        ],
      ],
    ),
  );

  Widget _monthRow(AppColors colors, TextTheme text) {
    final year = '${_month.index ~/ 12}';
    final style = text.titleSmall!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: colors.textPrimary,
    );
    return SizedBox(
      height: _tap,
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  button: !widget.monthOnly,
                  expanded: widget.monthOnly ? null : _months,
                  hint: widget.monthOnly
                      ? null
                      : _months
                      ? 'Shows the days'
                      : 'Lists the months',
                  child: InkWell(
                    key: const Key('picker-month'),
                    borderRadius: BorderRadius.circular(Spacing.sm),
                    onTap: widget.monthOnly
                        ? null
                        : () => setState(() {
                            _from = 0;
                            _months = !_months;
                          }),
                    child: SizedBox(
                      height: _tap,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _months ? year : _month.label,
                                style: style,
                              ),
                            ),
                          ),
                          if (!widget.monthOnly) ...[
                            const SizedBox(width: Spacing.xs),
                            AnimatedRotation(
                              turns: _months ? 0.5 : 0,
                              duration: Motion.of(context, Motion.fast),
                              child: Icon(
                                AppIcons.chevronDown,
                                size: 14,
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: Spacing.sm),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _arrow(colors, AppIcons.chevronLeft, -1),
            _arrow(colors, AppIcons.chevronRight, 1),
          ],
        ),
      ),
    );
  }

  Widget _arrow(AppColors colors, IconData icon, int step) {
    final on = _stepTo(step) != null;
    final what = _months ? 'year' : 'month';
    return Semantics(
      button: true,
      enabled: on,
      label: step < 0 ? 'Previous $what' : 'Next $what',
      child: InkResponse(
        key: Key(step < 0 ? 'picker-previous' : 'picker-next'),
        radius: 20,
        onTap: on ? () => _move(step) : null,
        child: SizedBox.square(
          dimension: _tap,
          child: Icon(
            icon,
            size: 20,
            color: on
                ? colors.textPrimary
                : colors.textSecondary.withValues(alpha: _offAlpha),
          ),
        ),
      ),
    );
  }

  Widget _body(AppColors colors, TextTheme text) => GestureDetector(
    onHorizontalDragEnd: (drag) {
      final speed = drag.primaryVelocity ?? 0;
      if (speed.abs() > 200) _move(speed < 0 ? 1 : -1);
    },
    child: SizedBox(
      height: _weekdays + _row * 6,
      // One sheet of ink for every day, not one each.
      child: Material(
        type: MaterialType.transparency,
        child: _Arrive(
          key: ValueKey((_isBs, _months, _month.index)),
          from: _from,
          child: _months ? _monthList(colors, text) : _dayGrid(colors, text),
        ),
      ),
    ),
  );

  Widget _monthList(AppColors colors, TextTheme text) {
    final first = _month.index - _month.index % 12;
    return Column(
      children: [
        for (var row = 0; row < 4; row++)
          Expanded(
            child: Row(
              children: [
                for (var col = 0; col < 3; col++)
                  Expanded(
                    child: Center(
                      child: _monthCell(colors, text, first + row * 3 + col),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _monthCell(AppColors colors, TextTheme text, int index) {
    final on = _hasMonth(index);
    final chosen = index == _month.index;
    final radius = BorderRadius.circular(_row / 2);
    return Semantics(
      button: true,
      enabled: on,
      selected: chosen,
      child: InkWell(
        key: Key('picker-month-${index % 12 + 1}'),
        borderRadius: radius,
        onTap: !on
            ? null
            : () {
                Haptics.selection();
                if (widget.monthOnly) {
                  final day = _calendar.periodByIndex(index).start;
                  Navigator.of(context)
                      .pop(DateRangeSelection(start: day, end: day));
                  return;
                }
                setState(() {
                  _from = 0;
                  _months = false;
                  _month = _calendar.periodByIndex(index);
                });
              },
        child: Ink(
          height: _row,
          width: 96,
          decoration: chosen
              ? BoxDecoration(color: colors.accent, borderRadius: radius)
              : null,
          child: Center(
            child: Text(
              appCalendarMonthName(index % 12 + 1, bikram: _isBs),
              maxLines: 1,
              style: text.bodyMedium!.copyWith(
                fontSize: 14,
                fontWeight: chosen ? FontWeight.w700 : null,
                color: chosen
                    ? colors.onAccent
                    : on
                    ? colors.textPrimary
                    : colors.textSecondary.withValues(alpha: _offAlpha),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayGrid(AppColors colors, TextTheme text) {
    // Sunday first, in both calendars.
    final lead = _month.start.weekday % 7;
    return Column(
      children: [
        SizedBox(
          height: _weekdays,
          child: ExcludeSemantics(
            child: Row(
              children: [
                for (final letter in _letters)
                  Expanded(
                    child: Center(
                      child: Text(
                        letter,
                        style: text.labelSmall!.copyWith(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        for (var row = 0; row < 6; row++)
          SizedBox(
            height: _row,
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: _dayCell(colors, text, row * 7 + col - lead, col),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// The day [n] days into the month.
  Widget _dayCell(AppColors colors, TextTheme text, int n, int col) {
    if (n < 0 || n >= _month.daysInPeriod) return const SizedBox.shrink();
    final from = _month.start;
    final day = DateTime(from.year, from.month, from.day + n);
    final end = _end;
    final on = _allowed(day);
    final isStart = DateUtils.isSameDay(day, _start);
    final isEnd = end != null && DateUtils.isSameDay(day, end);
    final chosen = isStart || isEnd;
    final today = DateUtils.isSameDay(day, _today);
    final banded =
        end != null &&
        _start.isBefore(end) &&
        !day.isBefore(_start) &&
        !day.isAfter(end);

    Widget cell = Center(
      child: Container(
        width: _day,
        height: _day,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: chosen ? colors.accent : null,
          border: today && !chosen
              ? Border.all(color: colors.accent, width: 1.5)
              : null,
        ),
        child: Text(
          '${n + 1}',
          style: text.bodyMedium!.copyWith(
            fontSize: 14,
            fontWeight: chosen ? FontWeight.w700 : null,
            color: chosen
                ? colors.onAccent
                : !on
                ? colors.textSecondary.withValues(alpha: _offAlpha)
                : today
                ? colors.accent
                : colors.textPrimary,
          ),
        ),
      ),
    );
    if (banded) {
      const round = Radius.circular(_row / 2);
      cell = Stack(
        fit: StackFit.expand,
        children: [
          // From the middle of the first day to the middle of the last, with
          // round ends where a week or the month breaks it.
          FractionallySizedBox(
            widthFactor: chosen ? 0.5 : 1,
            alignment: isStart ? Alignment.centerRight : Alignment.centerLeft,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: _bandAlpha),
                borderRadius: BorderRadius.horizontal(
                  left: !isStart && (col == 0 || n == 0) ? round : Radius.zero,
                  right: !isEnd && (col == 6 || n == _month.daysInPeriod - 1)
                      ? round
                      : Radius.zero,
                ),
              ),
            ),
          ),
          cell,
        ],
      );
    }
    return Semantics(
      button: true,
      enabled: on,
      selected: chosen,
      label:
          '${appWeekdayShort(day)} ${n + 1} ${_month.label}'
          '${today ? ', today' : ''}',
      excludeSemantics: true,
      onTap: on ? () => _pick(day) : null,
      child: InkResponse(
        key: Key('picker-day-${n + 1}'),
        radius: _row / 2,
        onTap: on ? () => _pick(day) : null,
        child: cell,
      ),
    );
  }

  Widget _footer(AppColors colors, TextTheme text, int days) {
    Widget button(String label, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
        minimumSize: const Size(48, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: text.labelLarge!.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: colors.accent,
        ),
      ),
    );
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          if (widget.range)
            Text(
              '$days ${days == 1 ? 'day' : 'days'}',
              style: text.bodyMedium!.copyWith(
                fontSize: 14,
                color: colors.textSecondary,
              ),
            ),
          const Spacer(),
          // The labels, not their tap areas, end on the card's edge.
          Transform.translate(
            offset: const Offset(Spacing.md, 0),
            child: Row(
              children: [
                button('Cancel', () => Navigator.of(context).pop()),
                if (!widget.monthOnly)
                  button(
                    'OK',
                    () => Navigator.of(context).pop(
                      DateRangeSelection(start: _start, end: _end ?? _start),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A month's days coming in: a short fade, with a step from the side they lie.
class _Arrive extends StatelessWidget {
  const _Arrive({super.key, required this.from, required this.child});

  final int from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = Motion.of(context, Motion.fast);
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      duration: duration,
      curve: Motion.ease,
      tween: Tween(begin: 0, end: 1),
      child: child,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(from * 16 * (1 - t), 0),
          child: child,
        ),
      ),
    );
  }
}
