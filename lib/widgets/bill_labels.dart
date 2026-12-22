// How a bill's cycles, repeats and ends are put into words, the same on the
// bill sheet, the Plan list and the bill page.
import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../calendar/period.dart' show daysBetween;
import '../models.dart';
import '../plan_math.dart';

const kBillRemindLabels = {
  -1: 'Off',
  0: 'On the day',
  1: '1 day before',
  3: '3 days before',
  7: '1 week before',
};

const kWeekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

String nthOf(int day) {
  final tail = day % 100;
  if (tail >= 11 && tail <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

/// "Monthly", "Every 2 months", "Weekly" and so on.
String repeatLabel(String repeat, [int every = 1]) => switch (repeat) {
  'week' => every > 1 ? 'Every $every weeks' : 'Weekly',
  'month' => every > 1 ? 'Every $every months' : 'Monthly',
  'quarter' => 'Every 3 months',
  'year' => 'Yearly',
  _ => 'Once',
};

/// The repeat with the day it falls on: "Monthly, on the 7th".
String billRepeatFact(Bill bill, DateTime? due) {
  final label = repeatLabel(bill.repeat, bill.every);
  final day = int.tryParse(bill.anchor.split('-').last);
  if (due == null || day == null) return label;
  return switch (bill.repeat) {
    'week' => '$label, on ${kWeekdayNames[due.weekday - 1]}',
    'month' || 'quarter' => '$label, on the ${nthOf(day)}',
    _ => '$label, ${appDayShort(due)}',
  };
}

/// "Never", "Dec 31, 2027" or "After 12 payments".
String billEndsLabel(String? endDate, int? endCount) {
  final date = endDate == null ? null : parseIsoDay(endDate);
  if (date != null) return appDayStr(date);
  if (endCount == null) return 'Never';
  return 'After $endCount ${endCount == 1 ? 'payment' : 'payments'}';
}

/// The cycle of [bill] that [due] belongs to, in the bill's own calendar:
/// "December 2026", "Mangsir 2083", "2027".
String billCycleLabel(Bill bill, DateTime due) {
  if (bill.repeat == 'week') return 'Week of ${appDayShort(due)}';
  if (bill.repeat == 'once') return appDayStr(due);
  if (bill.cal == 'bs' && bs.isSupported(due)) {
    final d = bs.adToBs(due);
    return bill.repeat == 'year'
        ? '${d.year}'
        : '${bs.bsMonthName(d.month)} ${d.year}';
  }
  if (bill.repeat == 'year') return '${due.year}';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[due.month - 1]} ${due.year}';
}

/// A cycle's day: the year only when it is far enough off to be mistaken for
/// this year's.
String billDay(DateTime today, DateTime due) =>
    daysBetween(today, due).abs() > 300 ? appDayStr(due) : appDayShort(due);

/// "4 days late", "Due today", "In 6 days".
String billDueIn(DateTime today, DateTime due) {
  final days = daysBetween(today, due);
  if (days < 0) return '${-days} ${days == -1 ? 'day' : 'days'} late';
  if (days == 0) return 'Due today';
  if (days == 1) return 'Due tomorrow';
  return 'In $days days';
}
