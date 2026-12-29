import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import 'package:intl/intl.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';

/// An inclusive range of calendar days (both at 00:00) returned by
/// [showRangePickerDialog]. A single day has [start] == [end].
@immutable
class DateRangeSelection {
  const DateRangeSelection({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

/// Opens the compact, centred range picker. Unlike Flutter's
/// `showDateRangePicker` it is a dialog rather than a full-screen route, so
/// the History list stays behind the 60% scrim. `Dialog` supplies the
/// Material/DefaultTextStyle ancestor the picker's text needs.
Future<DateRangeSelection?> showRangePickerDialog({
  required BuildContext context,
  required DateTime initialStart,
  required DateTime initialEnd,
}) {
  final colors = AppColors.of(context);
  return showGeneralDialog<DateRangeSelection>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss range picker',
    barrierColor: colors.shadow.withValues(alpha: 0.6),
    transitionDuration: Duration.zero,
    pageBuilder: (ctx, _, _) => Dialog(
      backgroundColor: colors.card,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16),
      shape: RoundedRectangleBorder(
        borderRadius: AppShape.of(context).cornerRadius(28),
        side: BorderSide(color: colors.cardBorder),
      ),
      child: SingleChildScrollView(
        child: _RangePickerDialog(
          initialStart: initialStart,
          initialEnd: initialEnd,
        ),
      ),
    ),
  );
}

class _RangePickerDialog extends StatefulWidget {
  const _RangePickerDialog({
    required this.initialStart,
    required this.initialEnd,
  });

  final DateTime initialStart;
  final DateTime initialEnd;

  @override
  State<_RangePickerDialog> createState() => _RangePickerDialogState();
}

class _RangePickerDialogState extends State<_RangePickerDialog> {
  // The dialog follows the active theme: muted/on-accent are semantic roles,
  // the surface is the Dialog's background and the accent follows the seed.
  Color get _muted => AppColors.of(context).textSecondary;
  Color get _onAccent => AppColors.of(context).onAccent;
  static const double _rowInset = 8;
  static const double _cellHeight = 40;
  static const double _daySize = 38;
  static const double _bandRadius = 20;
  static final DateFormat _monthFmt = DateFormat('MMMM y');
  static final DateFormat _dayFmt = DateFormat('MMM d');
  static const List<String> _weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

  late DateTime _start;
  DateTime? _end;
  late DateTime _month;
  bool _selectingStart = true;

  @override
  void initState() {
    super.initState();
    _start = _dayOf(widget.initialStart);
    final end = _dayOf(widget.initialEnd);
    _end = end.isBefore(_start) ? null : end;
    _month = DateTime(_start.year, _start.month);
  }

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  /// First tap sets start and clears end; second tap sets end, except that an
  /// earlier (or equal) day becomes the new start instead.
  void _pickDay(DateTime day) {
    setState(() {
      if (_selectingStart) {
        _start = day;
        _end = null;
        _selectingStart = false;
      } else if (day.isBefore(_start) || _sameDay(day, _start)) {
        _start = day;
        _end = null;
        _selectingStart = false;
      } else {
        _end = day;
        _selectingStart = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = Theme.of(context).textTheme;
    final accent = colors.accent;
    final end = _end;
    final last = end ?? _start;
    final days = last.difference(_start).inDays + 1;
    final headline = end == null
        ? _dayFmt.format(_start)
        : '${_dayFmt.format(_start)} – ${_dayFmt.format(end)}';

    return Padding(
      padding: const EdgeInsets.only(
        top: 22,
        left: 16,
        right: 16,
        bottom: 14,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: _rowInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'SELECT RANGE',
              style: text.labelSmall!.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: _muted,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 36,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    headline,
                    style: text.displaySmall!.copyWith(
                      fontSize: 28,
                      height: 36 / 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      color: colors.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  Text(
                    _monthFmt.format(_month),
                    style: text.titleSmall!.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    AppIcons.chevronDown,
                    size: 14,
                    color: _muted,
                  ),
                  const Spacer(),
                  _monthArrow(AppIcons.chevronLeft, () => _changeMonth(-1)),
                  const SizedBox(width: 18),
                  _monthArrow(AppIcons.chevronRight, () => _changeMonth(1)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 24,
              child: Row(
                children: [
                  for (final label in _weekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          label,
                          style: text.labelSmall!.copyWith(
                            fontSize: 12,
                            color: _muted,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final week in _weeks())
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    _dayCell(week[col], col, accent, text),
                ],
              ),
            const SizedBox(height: 16),
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  Text(
                    '$days ${days == 1 ? 'day' : 'days'}',
                    style: text.bodyMedium!.copyWith(
                      fontSize: 14,
                      color: _muted,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const Spacer(),
                  _footerButton('Cancel', () => Navigator.of(context).pop()),
                  const SizedBox(width: 24),
                  _footerButton('OK', () {
                    Navigator.of(
                      context,
                    ).pop(DateRangeSelection(start: _start, end: last));
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _monthArrow(IconData icon, VoidCallback onTap) {
    return SizedBox(
      width: 20,
      height: 24,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Icon(icon, size: 20, color: _muted),
        ),
      ),
    );
  }

  Widget _footerButton(String label, VoidCallback onTap) {
    final colors = AppColors.of(context);
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge!.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: colors.accent,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }

  /// Sunday-first weeks. Empty slots keep the seven equal columns aligned.
  List<List<DateTime?>> _weeks() {
    final first =
        DateTime(_month.year, _month.month, 1).weekday % 7; // Sun == 0
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    final slots = first + count;
    final rows = (slots / 7).ceil();
    return [
      for (var row = 0; row < rows; row++)
        [
          for (var col = 0; col < 7; col++)
            () {
              final day = row * 7 + col - first + 1;
              return day >= 1 && day <= count
                  ? DateTime(_month.year, _month.month, day)
                  : null;
            }(),
        ],
    ];
  }

  Widget _dayCell(DateTime? day, int col, Color accent, TextTheme text) {
    if (day == null) {
      return const Expanded(child: SizedBox(height: _cellHeight));
    }

    final end = _end;
    final isStart = _sameDay(day, _start);
    final isEnd = end != null && _sameDay(day, end);
    final between = end != null && day.isAfter(_start) && day.isBefore(end);
    final single = end == null || _sameDay(_start, end);

    // A start day's band covers only the right half of its cell; an end day's
    // covers only the left half; in-between days get the whole cell. A single
    // day gets no band at all.
    final bandRightHalf = isStart && !single;
    final bandLeftHalf = isEnd && !single;
    final bandFull = between;
    final hasBand = bandRightHalf || bandLeftHalf || bandFull;

    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final roundLeft = col == 0 || day.day == 1;
    final roundRight = col == 6 || day.day == daysInMonth;

    return Expanded(
      child: SizedBox(
        height: _cellHeight,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => _pickDay(day),
            child: Stack(
              children: [
                if (hasBand)
                  // The Align is what puts the half band on the correct side:
                  // FractionallySizedBox.alignment only aligns its own child.
                  Positioned.fill(
                    child: Align(
                      alignment: bandRightHalf
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: bandRightHalf || bandLeftHalf ? 0.5 : 1,
                        heightFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.horizontal(
                              left: (bandFull || bandLeftHalf) && roundLeft
                                  ? const Radius.circular(_bandRadius)
                                  : Radius.zero,
                              right: (bandFull || bandRightHalf) && roundRight
                                  ? const Radius.circular(_bandRadius)
                                  : Radius.zero,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Center(
                  child: isStart || isEnd
                      ? Container(
                          width: _daySize,
                          height: _daySize,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${day.day}',
                            style: text.bodyMedium!.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: _onAccent,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        )
                      : Text(
                          '${day.day}',
                          style: text.bodyMedium!.copyWith(
                            fontSize: 14,
                            color: AppColors.of(context).textPrimary,
                            decoration: TextDecoration.none,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
