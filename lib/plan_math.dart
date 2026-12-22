// Bill due dates and "safe to spend" maths. No Flutter widgets, no store:
// `today` is always passed in, money is whole paisa, days are whole days.
import 'calendar/bs_calendar.dart' as bs;
import 'calendar/bs_data.dart' as bsdata;
import 'calendar/period.dart';
import 'models.dart' show Bill, Txn;
import 'money_math.dart';

/// Overdue occurrences older than this are no longer carried.
const kBillOverdueDays = 60;

/// How far ahead [nextOpenDue] looks.
const _kSearchDays = 1830;

String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final _isoRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Year, month, day of a 'yyyy-mm-dd' string in either calendar (BS days
/// reach 32). Null when malformed.
(int, int, int)? _parts(String s) {
  final m = _isoRe.firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  if (mo < 1 || mo > 12 || d < 1 || d > 32) return null;
  return (y, mo, d);
}

/// An AD 'yyyy-mm-dd' date (skips, billDue). Null when malformed.
DateTime? parseIsoDay(String s) {
  final p = _parts(s);
  if (p == null) return null;
  final date = DateTime(p.$1, p.$2, p.$3);
  return date.day == p.$3 ? date : null;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime _addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// The date [months] after the anchor in the bill's calendar, clamped to the
/// month's last day. Null past the end of the BS table.
DateTime? _monthStep((int, int, int) anchor, int months, bool isBs) {
  final index = anchor.$1 * 12 + anchor.$2 - 1 + months;
  final year = index ~/ 12, month = index % 12 + 1;
  if (isBs) {
    if (year < bsdata.bsFirstYear || year > bsdata.bsLastYear) return null;
    final length = bs.daysInBsMonth(year, month);
    final day = anchor.$3 < length ? anchor.$3 : length;
    return bs.bsToAd(bs.BsDate(year, month, day));
  }
  final length = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, anchor.$3 < length ? anchor.$3 : length);
}

DateTime? _anchorDate(Bill bill) {
  final p = _parts(bill.anchor);
  return p == null ? null : _monthStep(p, 0, bill.cal == 'bs');
}

/// Due dates of [bill] from [from] to [to], both inclusive, oldest first.
/// Each is computed from the anchor, never from the previous one. Ignores
/// `active`, payments and skips.
List<DateTime> billOccurrences(Bill bill, DateTime from, DateTime to) {
  final parts = _parts(bill.anchor);
  final first = _anchorDate(bill);
  if (parts == null || first == null) return const [];
  final isBs = bill.cal == 'bs';
  final start = _day(from), end = _day(to);
  final out = <DateTime>[];

  switch (bill.repeat) {
    case 'once':
      if (!first.isBefore(start) && !first.isAfter(end)) out.add(first);
    case 'week':
      final gap = daysBetween(first, start);
      for (var n = gap <= 0 ? 0 : (gap + 6) ~/ 7; ; n++) {
        final date = _addDays(first, 7 * n);
        if (date.isAfter(end) || (isBs && !bs.isSupported(date))) break;
        out.add(date);
      }
    default:
      final step = switch (bill.repeat) {
        'quarter' => 3,
        'year' => 12,
        _ => 1,
      };
      for (var n = 0; ; n += step) {
        final date = _monthStep(parts, n, isBs);
        if (date == null || date.isAfter(end)) break;
        if (!date.isBefore(start)) out.add(date);
      }
  }
  return out;
}

/// Which cycle of [bill] the date [due] belongs to. Payments and skips are
/// matched by this, so moving the due day keeps a paid month paid.
String billCycleKey(Bill bill, DateTime due) {
  if (bill.repeat == 'once') return 'once';
  if (bill.repeat == 'week') {
    final first = _anchorDate(bill);
    if (first != null) return 'w${(daysBetween(first, due) / 7).floor()}';
  }
  var year = due.year, month = due.month, tag = 'ad';
  if (bill.cal == 'bs' && bs.isSupported(due)) {
    final d = bs.adToBs(due);
    year = d.year;
    month = d.month;
    tag = 'bs';
  }
  return bill.repeat == 'year' ? '$tag$year' : '$tag$year-$month';
}

/// Cycle keys of [bill] that need nothing more: paid or skipped.
Set<String> _closedKeys(Bill bill, Iterable<Txn> txns) {
  final out = <String>{};
  void add(String? iso) {
    final date = iso == null ? null : parseIsoDay(iso);
    if (date != null) out.add(billCycleKey(bill, date));
  }

  for (final t in txns) {
    if (t.billId == bill.id && t.isExpense) add(t.billDue);
  }
  bill.skips.forEach(add);
  return out;
}

bool isBillPaid(Bill bill, DateTime due, Iterable<Txn> txns) {
  final key = billCycleKey(bill, due);
  return txns.any((t) {
    if (t.billId != bill.id || !t.isExpense || t.billDue == null) return false;
    final paid = parseIsoDay(t.billDue!);
    return paid != null && billCycleKey(bill, paid) == key;
  });
}

bool isBillSkipped(Bill bill, DateTime due) {
  final key = billCycleKey(bill, due);
  return bill.skips.any((s) {
    final date = parseIsoDay(s);
    return date != null && billCycleKey(bill, date) == key;
  });
}

/// One unpaid, unskipped occurrence.
class BillDue {
  final Bill bill;
  final DateTime due;
  const BillDue(this.bill, this.due);
}

/// Open occurrences of the active [bills] through [through] (inclusive),
/// overdue ones included back to [kBillOverdueDays] before [today].
List<BillDue> openBillDues(
  Iterable<Bill> bills,
  Iterable<Txn> txns, {
  required DateTime today,
  required DateTime through,
}) {
  final from = _addDays(today, -kBillOverdueDays);
  final out = <BillDue>[];
  for (final bill in bills) {
    if (!bill.active) continue;
    final dates = billOccurrences(bill, from, through);
    if (dates.isEmpty) continue;
    final closed = _closedKeys(bill, txns);
    for (final due in dates) {
      if (!closed.contains(billCycleKey(bill, due))) {
        out.add(BillDue(bill, due));
      }
    }
  }
  out.sort((a, b) {
    final c = a.due.compareTo(b.due);
    return c != 0 ? c : a.bill.id.compareTo(b.bill.id);
  });
  return out;
}

/// The earliest open due date of [bill] on or after [from] (default: the
/// overdue limit before [today]), or null.
DateTime? nextOpenDue(
  Bill bill,
  Iterable<Txn> txns, {
  required DateTime today,
  DateTime? from,
}) {
  if (!bill.active) return null;
  final first = _anchorDate(bill);
  if (first == null) return null;
  final base = first.isAfter(today) ? first : today;
  final closed = _closedKeys(bill, txns);
  for (final due in billOccurrences(
    bill,
    from ?? _addDays(today, -kBillOverdueDays),
    _addDays(base, _kSearchDays),
  )) {
    if (!closed.contains(billCycleKey(bill, due))) return due;
  }
  return null;
}

/// The next reminder of [bill] that is still ahead of [now]: the first open
/// occurrence from today on whose moment (due day less `remindDays`, at
/// `remindMinute`, local wall time) has not passed. Null when there is none.
({DateTime due, DateTime at})? nextBillReminder(
  Bill bill,
  Iterable<Txn> txns, {
  required DateTime now,
}) {
  if (!bill.active || bill.remindDays < 0) return null;
  final first = _anchorDate(bill);
  if (first == null) return null;
  final today = _day(now);
  final closed = _closedKeys(bill, txns);
  for (final due in billOccurrences(
    bill,
    today,
    _addDays(first.isAfter(today) ? first : today, _kSearchDays),
  )) {
    if (closed.contains(billCycleKey(bill, due))) continue;
    // Built from calendar fields, not a Duration, so DST cannot shift it.
    final at = DateTime(
      due.year,
      due.month,
      due.day - bill.remindDays,
      bill.remindMinute ~/ 60,
      bill.remindMinute % 60,
    );
    if (at.isAfter(now)) return (due: due, at: at);
  }
  return null;
}

class SafeToSpend {
  final double plan;
  final double spent;

  /// Open bills due by the period's last day.
  final double reserved;

  /// plan - spent - reserved (negative when over).
  final double left;
  final int daysLeft;

  /// Whole currency units; 0 when over.
  final double perDay;

  /// Today's spending that did not pay a bill.
  final double everydayToday;
  final bool over;
  final bool hasPlan;

  const SafeToSpend({
    required this.plan,
    required this.spent,
    required this.reserved,
    required this.left,
    required this.daysLeft,
    required this.perDay,
    required this.everydayToday,
    required this.over,
    required this.hasPlan,
  });

  double get todayLeft => roundMoney(perDay - everydayToday);
}

/// [expenses] may hold any entries (income is ignored, only those inside
/// [period] are summed). [paidFrom] is where bill payments are looked up when
/// that is wider than [expenses] (an entry moved to another book still paid
/// its bill).
SafeToSpend computeSafeToSpend({
  required double plan,
  required Iterable<Txn> expenses,
  required Iterable<Bill> bills,
  required Period period,
  required DateTime today,
  Iterable<Txn>? paidFrom,
}) {
  final day = _day(today);
  var spent = 0;
  var everyday = 0;
  for (final t in expenses) {
    if (!t.isExpense || !period.contains(t.dateTime)) continue;
    final cents = moneyCents(t.amount);
    spent += cents;
    if (t.billId == null && _day(t.dateTime) == day) everyday += cents;
  }
  var reserved = 0;
  for (final open in openBillDues(
    bills,
    paidFrom ?? expenses,
    today: day,
    through: _addDays(period.end, -1),
  )) {
    reserved += moneyCents(open.bill.amount);
  }
  final planCents = moneyCents(plan);
  final left = planCents - spent - reserved;
  final daysLeft = daysBetween(day, period.end).clamp(1, period.daysInPeriod);
  final base = left + everyday;
  return SafeToSpend(
    plan: planCents / 100,
    spent: spent / 100,
    reserved: reserved / 100,
    left: left / 100,
    daysLeft: daysLeft,
    perDay: base < 0 ? 0 : (base ~/ daysLeft ~/ 100).toDouble(),
    everydayToday: everyday / 100,
    over: base < 0,
    hasPlan: planCents > 0,
  );
}
