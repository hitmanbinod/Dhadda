// One central date layer. AD mode delegates to the exact Round 1 formatters;
// BS mode derives labels from bs_data.dart through the active calendar system.
// Stored dates stay Gregorian everywhere — this file only formats and picks.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'calendar/bs_calendar.dart' as bs;
import 'calendar/bs_calendar_system.dart';
import 'calendar/period.dart';
import 'widgets/calendar_dialog.dart';

CalendarSystem _active = const GregorianCalendarSystem();
CalendarSystem get appCalendar => _active;
bool get appIsBs => _active.isBs;

/// Called by the store when `calendar_system` loads or changes.
void setAppCalendar(String id) {
  _active = id == 'bs'
      ? const BsCalendarSystem()
      : const GregorianCalendarSystem();
}

final _dayFmt = DateFormat.yMMMd();
final _monthFmt = DateFormat.yMMMM();
final _monthNameFmt = DateFormat.MMMM();
final _shortFmt = DateFormat.MMM();
final _headFmt = DateFormat('EEE, MMM d');
final _headYearFmt = DateFormat('MMM d, yyyy');
final _weekdayFmt = DateFormat.E();

/// Long day label. AD: "Nov 20, 2026". BS: "Fri 4 Mangsir 2083".
String appDayStr(DateTime d) {
  if (!_active.isBs) return _dayFmt.format(d);
  final b = bs.adToBs(d);
  return '${_weekdayFmt.format(d)} ${b.day} ${bs.bsMonthName(b.month)} ${b.year}';
}

/// Short label: AD "Nov 20", BS "4 Mangsir".
String appDayShort(DateTime d, {CalendarSystem? calendar}) {
  // BS knows no day outside its table.
  final system = calendar ?? _active;
  if (!system.isBs || (calendar != null && !system.supports(d)))
    return DateFormat('MMM d').format(d);
  final b = bs.adToBs(d);
  return '${b.day} ${bs.bsMonthName(b.month)}';
}

/// Month [month] (1 to 12) of a year: "January", or "Baisakh" with [bikram].
String appCalendarMonthName(int month, {required bool bikram}) => bikram
    ? bs.bsMonthName(month)
    : _monthNameFmt.format(DateTime(2000, month));

/// "Today", "Yesterday", or the short date.
String appDayNear(DateTime d, DateTime now) {
  final ago = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  return switch (ago) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => appDayShort(d),
  };
}

/// The day of the month: AD 25, BS 10.
int appDayOfMonth(DateTime d) => _active.isBs ? bs.adToBs(d).day : d.day;

/// Month name alone: AD "December", BS "Poush".
String appMonthName(DateTime d) =>
    _active.isBs ? bs.bsMonthName(bs.adToBs(d).month) : _monthNameFmt.format(d);

/// One day with its weekday: AD "Dec 25 · Fri", BS "Poush 10 · Fri".
String appDayWithWeekday(DateTime d) {
  final String day;
  if (_active.isBs) {
    final b = bs.adToBs(d);
    day = '${bs.bsMonthName(b.month)} ${b.day}';
  } else {
    day = DateFormat('MMM d').format(d);
  }
  return '$day · ${_weekdayFmt.format(d)}';
}

/// Short weekday, "Sat" (the weekday is the same in both calendars).
String appWeekdayShort(DateTime d) => _weekdayFmt.format(d);

/// Day and month, day first: AD "21 Nov", BS "4 Mangsir".
String appDayMonth(DateTime d) {
  if (!_active.isBs) return DateFormat('d MMM').format(d);
  final b = bs.adToBs(d);
  return '${b.day} ${bs.bsMonthName(b.month)}';
}

/// Compact span of two days, in either order. One day: [appDayShort].
/// Same month: AD "Nov 14 – 16", BS "4 – 6 Mangsir". Otherwise
/// "Oct 27 – Nov 3" (BS "27 Kartik – 3 Mangsir").
/// [calendar] is the one to write it in, when not the app's own.
String appDayRange(DateTime a, DateTime b, {CalendarSystem? calendar}) {
  final from = a.isBefore(b) ? a : b;
  final to = a.isBefore(b) ? b : a;
  if (from.year == to.year && from.month == to.month && from.day == to.day) {
    return appDayShort(from, calendar: calendar);
  }
  final system = calendar ?? _active;
  if (!system.isBs || (calendar != null && !system.supports(from))) {
    if (from.year == to.year && from.month == to.month) {
      return '${DateFormat('MMM d').format(from)} – ${to.day}';
    }
    return '${appDayShort(from, calendar: calendar)} – '
        '${appDayShort(to, calendar: calendar)}';
  }
  final bf = bs.adToBs(from);
  if (calendar != null && !system.supports(to)) {
    return '${appDayShort(from, calendar: calendar)} – '
        '${appDayShort(to, calendar: calendar)}';
  }
  final bt = bs.adToBs(to);
  if (bf.year == bt.year && bf.month == bt.month) {
    return '${bf.day} – ${bt.day} ${bs.bsMonthName(bt.month)}';
  }
  return '${appDayShort(from, calendar: calendar)} – '
      '${appDayShort(to, calendar: calendar)}';
}

/// Month title: AD "November 2026", BS "Mangsir 2083".
String appMonthStr(DateTime d) {
  if (!_active.isBs) return _monthFmt.format(d);
  final b = bs.adToBs(d);
  return '${bs.bsMonthName(b.month)} ${b.year}';
}

/// History day header. [sameYear] keeps the Round 1 short form in AD mode.
String appDayHead(DateTime d, {required bool sameYear}) {
  if (!_active.isBs) {
    return sameYear ? _headFmt.format(d) : _headYearFmt.format(d);
  }
  return appDayStr(d);
}

String appTrendMonthShort(DateTime d) =>
    _active.isBs ? bs.bsMonthName(bs.adToBs(d).month) : _shortFmt.format(d);

String appTrendMonthFull(DateTime d) => appMonthStr(d);

/// The fiscal-year range line under the chip: AD dates in AD mode, BS dates
/// in BS mode, with the same "FY 2083/84" label in both.
String appFiscalRange(Period p) {
  final last = DateTime(p.end.year, p.end.month, p.end.day - 1);
  if (!_active.isBs) {
    final f = DateFormat('d MMM y');
    return '${p.label} · ${f.format(p.start)} to ${f.format(last)}';
  }
  final first = bs.adToBs(p.start);
  final end = bs.adToBs(last);
  return '${p.label} · ${first.day} ${bs.bsMonthName(first.month)} ${first.year}'
      ' to ${end.day} ${bs.bsMonthName(end.month)} ${end.year}';
}

/// FY is defined from the BS table, so hide the chip outside that range.
bool appFiscalSupported(DateTime date) => bs.isSupported(date);

/// Opens Dhadda's calendar on one day, in the calendar chosen in Settings.
Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) => showDayPickerDialog(
  context: context,
  initialDate: initialDate,
  firstDate: firstDate,
  lastDate: lastDate,
  label: helpText,
);
