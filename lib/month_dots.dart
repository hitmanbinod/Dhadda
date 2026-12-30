import 'app_dates.dart';
import 'calendar/period.dart';
import 'format.dart';
import 'models.dart';
import 'money_math.dart';

/// One day in Home's Spending calendar.
class DotDay {
  const DotDay({
    required this.date,
    required this.number,
    required this.cents,
    required this.entries,
    required this.size,
    required this.future,
    required this.outside,
  });

  final DateTime date;

  /// The day of the month in the app's calendar.
  final int number;
  final int cents;

  /// Everything History lists on that day.
  final int entries;

  /// 0..1: how big the day is beside the others. 0: nothing spent.
  final double size;
  final bool future;

  /// Belongs to the month before or after, shown so that its week is whole.
  final bool outside;
}

/// A month as whole weeks from Sunday, and the week worth naming: this one, or
/// a past month's biggest. Worked out in one pass over the entries.
class MonthDots {
  const MonthDots._({
    required this.days,
    required this.today,
    required this.week,
    required this.weekCents,
    required this.label,
    required this.note,
    required this.name,
    required this.monthCents,
    required this.top,
  });

  /// Seven for every row.
  final List<DotDay> days;

  /// Index of today, or -1 when this is not the current month.
  final int today;

  /// The row of the named week, or -1 in a month without spending.
  final int week;
  final int weekCents;
  final String label;

  /// How the week compares, or its dates.
  final String note;

  /// The month's own name, and all that is entered in it: the same figure as
  /// Home's Spent.
  final String name;
  final int monthCents;

  /// The spending from which a day is as big as they get. Handed to the month
  /// beside this one, so that both are read by the same measure.
  final int top;

  int get rows => days.length ~/ 7;

  /// Days looked at to tell a big day from a usual one.
  static const int _span = 92;

  static MonthDots of(
    Iterable<Txn> txns,
    Period month,
    DateTime now, {
    int? top,
  }) {
    DateTime add(DateTime d, int days) =>
        DateTime(d.year, d.month, d.day + days);
    final lead = month.start.weekday % 7;
    final first = add(month.start, -lead);
    final cells = ((lead + month.daysInPeriod) / 7).ceil() * 7;
    final current = month.contains(now);
    final today = daysBetween(first, now);
    // The day after the last one that counts.
    final end = today + 1 < cells ? today + 1 : cells;
    final before = end - _span < -7 ? _span - end : 7;

    // Index [before] is the first cell; the days ahead of it size the dots.
    final cents = List<int>.filled(before + cells, 0);
    final entries = List<int>.filled(before + cells, 0);
    final from = add(first, -before).millisecondsSinceEpoch;
    final to = add(first, end).millisecondsSinceEpoch;
    final monthFrom = month.start.millisecondsSinceEpoch;
    final monthTo = month.end.millisecondsSinceEpoch;
    var monthCents = 0;
    for (final t in txns) {
      if (t.isExpense && t.date >= monthFrom && t.date < monthTo) {
        monthCents += moneyCents(t.amount);
      }
      if (t.date < from || t.date >= to) continue;
      final i = before + daysBetween(first, t.dateTime);
      entries[i]++;
      if (t.isExpense) cents[i] += moneyCents(t.amount);
    }
    int sum(int start, int days) {
      var total = 0;
      for (var i = start; i < start + days; i++) {
        total += cents[before + i];
      }
      return total;
    }

    // Rent must not flatten the rest: from the 90th percentile on, a day is
    // as big as they get.
    final spent = cents.where((c) => c > 0).toList()..sort();
    final most =
        top ?? (spent.isEmpty ? 1 : spent[(spent.length * 0.9).ceil() - 1]);

    final int week;
    final int weekCents;
    final String label;
    final String note;
    if (current) {
      week = today ~/ 7;
      final soFar = today % 7 + 1;
      weekCents = sum(week * 7, soFar);
      label = 'This week';
      note = _compare(weekCents, sum(week * 7 - 7, soFar));
    } else {
      var best = 0;
      for (var r = 1; r < cells ~/ 7; r++) {
        if (sum(r * 7, 7) > sum(best * 7, 7)) best = r;
      }
      weekCents = sum(best * 7, 7);
      final any = weekCents > 0;
      week = any ? best : -1;
      label = any ? 'Biggest week' : appMonthName(month.start);
      note = any
          ? appDayRange(add(first, best * 7), add(first, best * 7 + 6))
          : 'Nothing spent';
    }
    return MonthDots._(
      days: [
        for (var i = 0; i < cells; i++)
          () {
            final date = add(first, i);
            final outside = i < lead || i >= lead + month.daysInPeriod;
            final c = cents[before + i];
            return DotDay(
              date: date,
              number: outside ? appDayOfMonth(date) : i - lead + 1,
              cents: c,
              entries: entries[before + i],
              size: c <= 0 ? 0 : (c / most).clamp(0.0, 1.0),
              future: i >= end,
              outside: outside,
            );
          }(),
      ],
      today: current ? today : -1,
      week: week,
      weekCents: weekCents,
      label: label,
      note: note,
      name: appMonthName(month.start),
      monthCents: monthCents,
      top: most,
    );
  }

  /// This week so far beside last week up to the same day.
  static String _compare(int now, int then) {
    if (now <= 0) return 'Nothing spent yet';
    if (then <= 0) return '';
    final percent = ((now - then).abs() / then * 100).round();
    if (percent == 0) return 'Same as last week';
    if (percent > 999) return 'Far more than last week';
    return '${percentText(percent)} ${now > then ? 'more' : 'less'} than last week';
  }
}
