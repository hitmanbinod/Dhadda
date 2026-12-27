// Insights v2: one pass over the filtered entries feeds every card and the
// exported report. Pure Dart - the store supplies the collections and the UI
// owns colours, formatting and navigation.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/material.dart';

import 'theme/app_icons.dart';

import 'analytics.dart' show projectSpend;
import 'app_dates.dart';
import 'calendar/period.dart';
import 'format.dart';
import 'models.dart';
import 'plan_math.dart' show openBillDues;

/// Which window the Compare pill uses, if any.
enum InsightCompare {
  previous,
  yearAgo,
  off;

  String get label => switch (this) {
    previous => 'Last month',
    yearAgo => 'Same month last year',
    off => 'Off',
  };

  static InsightCompare fromLabel(String label) => switch (label) {
    'Same month last year' => yearAgo,
    'Off' => off,
    _ => previous,
  };
}

/// All pill values in one immutable bundle. The string [key] is the stable
/// memo key for the filters; the screen appends the compare mode when it
/// builds its single cached pass.
@immutable
class InsightFilters {
  const InsightFilters({
    this.date = 'month',
    this.account = 'all',
    this.type = 'all',
    this.category = 'all',
    this.payment = 'all',
    this.customStart,
    this.customEnd,
    this.compare = InsightCompare.previous,
  });

  final String date;
  final String account;
  final String type;
  final String category;
  final String payment;
  final DateTime? customStart;
  final DateTime? customEnd;
  final InsightCompare compare;

  InsightFilters copyWith({
    String? date,
    String? account,
    String? type,
    String? category,
    String? payment,
    DateTime? customStart,
    DateTime? customEnd,
    InsightCompare? compare,
    bool clearCustom = false,
  }) {
    return InsightFilters(
      date: date ?? this.date,
      account: account ?? this.account,
      type: type ?? this.type,
      category: category ?? this.category,
      payment: payment ?? this.payment,
      customStart: clearCustom ? null : customStart ?? this.customStart,
      customEnd: clearCustom ? null : customEnd ?? this.customEnd,
      compare: compare ?? this.compare,
    );
  }

  String get key =>
      '$date|$account|$type|$category|$payment|'
      '${customStart?.millisecondsSinceEpoch ?? 0}-'
      '${customEnd?.millisecondsSinceEpoch ?? 0}';

  String dateLabel(DateTime now) {
    switch (date) {
      case 'lastMonth':
        return 'Last month';
      case 'last3':
        return 'Last 3 months';
      case 'last6':
        return 'Last 6 months';
      case 'year':
        return 'This year';
      case 'fy':
        final label = appCalendar.fiscalYearOf(now).label;
        return label.startsWith('FY ')
            ? 'Fiscal year ${label.substring(3)}'
            : 'Fiscal year';
      case 'all':
        return 'All time';
      case 'custom':
        if (customStart != null && customEnd != null) {
          final a = dayStr(customStart!);
          final b = dayStr(customEnd!);
          return a == b ? a : '$a – $b';
        }
        return 'Custom range';
      default:
        return 'This month';
    }
  }

  /// Name shown on the Range pill while a Range period is active (the
  /// caption and report use [dateLabel], which adds the fiscal year).
  String get rangeName {
    switch (date) {
      case 'lastMonth':
        return 'Last month';
      // 'last6' is the bar's "6 months" now: like Month, 3 months and Year
      // it leaves the pill reading "Range".
      case 'fy':
        return 'Fiscal year';
      case 'all':
        return 'All time';
      case 'custom':
        return dateLabel(DateTime.now());
      default:
        return 'Range';
    }
  }

  String get typeLabel => switch (type) {
    'expense' => 'Expense',
    'income' => 'Income',
    _ => 'All types',
  };
}

/// One cash-flow / trend bucket. Empty buckets are never created.
@immutable
class InsightBucket {
  const InsightBucket({
    required this.start,
    required this.end,
    required this.spend,
    required this.income,
  });

  final DateTime start;
  final DateTime end;
  final double spend;
  final double income;

  double get net => income - spend;
}

/// A ranked category change used by Category movers and Highlights.
@immutable
class InsightMover {
  const InsightMover({
    required this.id,
    required this.name,
    required this.current,
    required this.previous,
    required this.icon,
    required this.color,
  });

  final String id;
  final String name;
  final double current;
  final double previous;
  final int icon;
  final int color;

  /// Fractional change; null when there is no previous base.
  double? get change => previous > 0 ? (current - previous) / previous : null;
}

/// One repeating spend: a merchant (else a note) that shows up in several of
/// the last months.
@immutable
class RecurringSpend {
  const RecurringSpend({
    required this.name,
    required this.months,
    required this.window,
    required this.total,
  });

  /// As first seen (the earliest entry's merchant or note).
  final String name;

  /// Distinct calendar months it appears in.
  final int months;

  /// Months looked at (6).
  final int window;
  final double total;

  /// Typical monthly amount: total over the months it was present.
  double get perMonth => total / months;
}

/// Recurring spends: expenses of the last [window] calendar months of the app
/// calendar (independent of the period pills; [account] is the only filter),
/// grouped by merchant, else note (trimmed, case-insensitive). Groups present
/// in [minMonths] or more distinct months stay; sorted by monthly amount,
/// highest first, at most [limit].
List<RecurringSpend> computeRecurringSpends({
  required List<Txn> txns,
  required DateTime now,
  required String Function(Txn) ledgerOf,
  String account = 'all',
  int window = 6,
  int minMonths = 3,
  int limit = 5,
}) {
  final periods = appCalendar.window(now, window);
  final first = periods.first.start;
  final last = periods.last.end;
  final firstIndex = periods.first.index;
  final lastIndex = periods.last.index;
  final expenses = [
    for (final t in txns)
      if (t.isExpense &&
          (account == 'all' || ledgerOf(t) == account) &&
          !t.dateTime.isBefore(first) &&
          t.dateTime.isBefore(last))
        t,
  ]..sort((a, b) => a.date.compareTo(b.date));
  final groups = <String, ({String name, Set<int> months, double total})>{};
  for (final t in expenses) {
    final merchant = (t.merchant ?? '').trim();
    final label = merchant.isNotEmpty ? merchant : t.note.trim();
    if (label.isEmpty) continue;
    final index = appCalendar.periodOf(t.dateTime).index;
    if (index < firstIndex || index > lastIndex) continue;
    final key = label.toLowerCase();
    final old = groups[key];
    if (old == null) {
      groups[key] = (name: label, months: {index}, total: t.amount);
    } else {
      old.months.add(index);
      groups[key] = (
        name: old.name,
        months: old.months,
        total: old.total + t.amount,
      );
    }
  }
  final result = [
    for (final g in groups.values)
      if (g.months.length >= minMonths)
        RecurringSpend(
          name: g.name,
          months: g.months.length,
          window: window,
          total: g.total,
        ),
  ]..sort((a, b) => b.perMonth.compareTo(a.perMonth));
  return result.take(limit).toList();
}

/// Everything the Insights page can show, computed in a single pass.
class InsightData {
  InsightData({
    required this.filters,
    required this.start,
    required this.end,
    required this.compareStart,
    required this.compareEnd,
    required this.compareLabel,
    required this.periodLabel,
    required this.spend,
    required this.income,
    required this.previousSpend,
    required this.previousIncome,
    required this.byCategory,
    required this.previousByCategory,
    required this.byPayment,
    required this.byDay,
    required this.previousByDay,
    required this.trend,
    required this.previousTrend,
    required this.byMonth,
    required this.previousByMonth,
    required this.byWeekday,
    required this.byNote,
    required this.byMerchant,
    required this.byIncomeSource,
    required this.byLedger,
    required this.byEvent,
    required this.topExpenses,
    required this.txnCount,
    required this.expenseCount,
    required this.totalDays,
    required this.elapsedDays,
    required this.categories,
    this.recurring = const <RecurringSpend>[],
    this.paymentCounts = const <String, int>{},
    this.billsPaid = 0,
    this.billsDue = 0,
  });

  final InsightFilters filters;
  final DateTime start;
  final DateTime end;
  final DateTime? compareStart;
  final DateTime? compareEnd;
  final String compareLabel;
  final String periodLabel;

  /// [periodLabel] for the middle of a sentence. A custom range starts with a
  /// date, which keeps its capital.
  String get periodInline => filters.date == 'custom' || periodLabel.isEmpty
      ? periodLabel
      : periodLabel[0].toLowerCase() + periodLabel.substring(1);

  /// The headline over the spent figure.
  String get spentCaption => switch (filters.date) {
    'last3' || 'last6' => 'Spent in the $periodInline',
    'fy' || 'custom' => 'Spent in $periodInline',
    _ => 'Spent $periodInline',
  };

  final double spend;
  final double income;
  final double previousSpend;
  final double previousIncome;

  final Map<String, double> byCategory;
  final Map<String, double> previousByCategory;
  final Map<String, double> byPayment;

  /// How many expense entries make up each [byPayment] figure.
  final Map<String, int> paymentCounts;
  final Map<int, (double, double)> byDay;
  final Map<int, (double, double)> previousByDay;

  /// Cumulative spend, one point per day of the selected window. Computed once
  /// alongside the other analytics so charts never recompute on scroll.
  final List<double> trend;
  final List<double> previousTrend;
  final Map<int, (double, double)> byMonth;
  final Map<int, (double, double)> previousByMonth;
  final List<double> byWeekday;
  final Map<String, double> byNote;
  final Map<String, double> byMerchant;
  final Map<String, double> byIncomeSource;
  final Map<String, double> byLedger;
  final Map<String, double> byEvent;
  final List<Txn> topExpenses;
  final int txnCount;
  final int expenseCount;
  final int totalDays;
  final int elapsedDays;
  final List<Category> categories;

  /// Repeating spends of the last six months (the Recurring spends card).
  final List<RecurringSpend> recurring;

  /// The part of [spend] that paid bills, and the bills still open in the
  /// window. The projection counts each once.
  final double billsPaid;
  final double billsDue;

  double get net => income - spend;
  double get savingRate => income > 0 ? net / income : 0;
  double get averagePerDay => elapsedDays > 0 ? spend / elapsedDays : 0;

  /// Per-day figure under the hero: the full selected range, not just the
  /// elapsed part of an open month.
  double get perDay => totalDays > 0 ? spend / totalDays : 0;

  /// At most one concrete, data-derived highlight for the hero. Lines without
  /// a number are deliberately omitted.
  String? get heroHighlight {
    if (spend <= 0 || byCategory.length < 2) return null;
    final ranked = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = ranked.take(2).toList();
    final share = (top[0].value + top[1].value) / spend * 100;
    if (share < 25) return null;
    final names = top
        .map((e) {
          final name = categories.where((c) => c.id == e.key).firstOrNull?.name;
          return (name == null || name.isEmpty) ? 'Other' : name;
        })
        .join(' and ');
    return '$names made up ${share.round()}% of spending.';
  }

  double? get spendChange =>
      filters.compare != InsightCompare.off && previousSpend > 0
      ? (spend - previousSpend) / previousSpend
      : null;

  /// Month-end / period-end projection. The same rule as Home's Forecast.
  double? get projected =>
      elapsedDays > 0 && elapsedDays < totalDays && spend > 0
      ? projectSpend(
          spent: spend,
          billsPaid: billsPaid,
          billsDue: billsDue,
          elapsed: elapsedDays,
          days: totalDays,
        )
      : null;

  int get activeMonths {
    var n = 0;
    for (final entry in byMonth.entries) {
      if (entry.value.$1 > 0 || entry.value.$2 > 0) n++;
    }
    return n;
  }

  double get averageSavedPerMonth {
    final months = activeMonths;
    return months > 0 ? net / months : 0;
  }

  /// Distinct expense days in the selected window.
  int get spendDays => byDay.values.where((v) => v.$1 > 0).length;

  int get longestNoSpendStreak {
    if (totalDays <= 0) return 0;
    var best = 0;
    var run = 0;
    for (var i = 0; i < totalDays; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      final key = dayKey(day);
      final spent = byDay[key]?.$1 ?? 0;
      if (spent > 0) {
        run = 0;
      } else {
        run++;
        if (run > best) best = run;
      }
    }
    return best;
  }

  /// Highest-spend calendar day in the window.
  ({DateTime day, double amount})? get biggestDay {
    DateTime? bestDay;
    var best = 0.0;
    for (final entry in byDay.entries) {
      if (entry.value.$1 > best) {
        best = entry.value.$1;
        bestDay = DateTime.fromMillisecondsSinceEpoch(entry.key);
      }
    }
    return bestDay == null ? null : (day: bestDay, amount: best);
  }

  /// Bucket granularity: weeks only inside one calendar month, months for
  /// longer or multi-month ranges.
  bool get weeklyBuckets {
    if (filters.date == 'month' || filters.date == 'lastMonth') return true;
    if (filters.date != 'custom') return false;
    final last = end.subtract(const Duration(days: 1));
    return _monthStart(start) == _monthStart(last);
  }

  List<InsightBucket> get buckets => _buckets(byDay);

  /// Previous-period buckets aligned to the same bucket index.
  List<InsightBucket> get previousBuckets => _buckets(previousByDay);

  List<InsightBucket> _buckets(Map<int, (double, double)> source) {
    final result = <InsightBucket>[];
    void add(DateTime a, DateTime b, (double, double) v) {
      if (v.$1 > 0 || v.$2 > 0) {
        result.add(InsightBucket(start: a, end: b, spend: v.$1, income: v.$2));
      }
    }

    if (weeklyBuckets) {
      final startDay = DateTime(start.year, start.month, start.day);
      final first = startDay.subtract(Duration(days: startDay.weekday - 1));
      final last = DateTime(end.year, end.month, end.day - 1);
      final map = <int, (double, double)>{};
      for (final entry in source.entries) {
        final day = DateTime.fromMillisecondsSinceEpoch(entry.key);
        final monday = DateTime(
          day.year,
          day.month,
          day.day - (day.weekday - 1),
        );
        final old = map[dayKey(monday)] ?? (0.0, 0.0);
        map[dayKey(monday)] = (
          old.$1 + entry.value.$1,
          old.$2 + entry.value.$2,
        );
      }
      var cursor = first;
      while (!cursor.isAfter(last)) {
        final weekEnd = cursor.add(const Duration(days: 7));
        add(cursor, weekEnd, map[dayKey(cursor)] ?? (0.0, 0.0));
        cursor = weekEnd;
      }
    } else {
      var cursor = _monthStart(start);
      final last = _monthStart(end);
      while (!cursor.isAfter(last)) {
        final next = _nextMonthStart(cursor);
        var spend = 0.0;
        var income = 0.0;
        for (final entry in source.entries) {
          final day = DateTime.fromMillisecondsSinceEpoch(entry.key);
          if (!day.isBefore(cursor) && day.isBefore(next)) {
            spend += entry.value.$1;
            income += entry.value.$2;
          }
        }
        add(cursor, next, (spend, income));
        cursor = next;
      }
    }
    return result;
  }

  /// Last six months of the app calendar ending with the current one, empty
  /// hidden.
  List<InsightBucket> get rhythmBuckets {
    final now = DateTime.now();
    final result = <InsightBucket>[];
    var first = _months(now, 6).$1;
    for (var i = 0; i < 6; i++) {
      final next = _nextMonthStart(first);
      final totals = byMonth[dayKey(first)] ?? (0.0, 0.0);
      if (totals.$1 > 0 || totals.$2 > 0) {
        result.add(
          InsightBucket(
            start: first,
            end: next,
            spend: totals.$1,
            income: totals.$2,
          ),
        );
      }
      first = next;
    }
    return result;
  }

  List<InsightMover> get movers {
    final result = <InsightMover>[];
    for (final entry in byCategory.entries) {
      final previous = previousByCategory[entry.key] ?? 0;
      final c = categories.where((x) => x.id == entry.key).firstOrNull;
      result.add(
        InsightMover(
          id: entry.key,
          name: c?.name ?? 'Other',
          current: entry.value,
          previous: previous,
          icon: c?.icon ?? AppIcons.category.codePoint,
          color: c?.color ?? 0xFF607D8B,
        ),
      );
    }
    result.sort((a, b) {
      final av = (a.change ?? 0).abs();
      final bv = (b.change ?? 0).abs();
      return bv.compareTo(av);
    });
    return result
        .where((m) => m.change != null && m.change!.abs() >= 0.05)
        .take(3)
        .toList();
  }

  List<String> get highlights =>
      heroHighlight == null ? const <String>[] : <String>[heroHighlight!];
}

/// Whether [t] passes the pills, whatever its date. The one rule for what
/// Insights counts, shared by every card and the calendar.
bool insightPillsMatch(
  Txn t,
  InsightFilters f,
  String Function(Txn) ledgerOf,
) {
  if (f.account != 'all' && ledgerOf(t) != f.account) return false;
  if (f.type == 'expense' && !t.isExpense) return false;
  if (f.type == 'income' && t.isExpense) return false;
  if (f.category != 'all' && t.categoryId != f.category) return false;
  return f.payment == 'all' || t.mode == f.payment;
}

/// The same pills for a bill, which is spending still to come.
bool insightPillsMatchBill(Bill b, InsightFilters f) =>
    (f.account == 'all' || b.ledgerId == f.account) &&
    f.type != 'income' &&
    (f.category == 'all' || b.categoryId == f.category) &&
    (f.payment == 'all' || b.mode == f.payment);

/// The one month of the app calendar the Insights period lies in, with the
/// selected days of it ([start] inclusive, [end] exclusive), or null when the
/// period is longer. "Month" and "Last month" are that calendar's months, so
/// in BS mode they are BS months.
({Period month, DateTime start, DateTime end})? insightCalendarRange(
  InsightFilters f,
  CalendarSystem calendar,
  DateTime now,
) {
  switch (f.date) {
    case 'month' || 'lastMonth':
      if (!calendar.supports(now)) return null;
      var month = calendar.periodOf(now);
      if (f.date == 'lastMonth') month = calendar.previous(month);
      return (month: month, start: month.start, end: month.end);
    case 'custom':
      final from = f.customStart;
      final to = f.customEnd;
      if (from == null ||
          to == null ||
          !calendar.supports(from) ||
          !calendar.supports(to)) {
        return null;
      }
      final month = calendar.periodOf(from);
      if (calendar.periodOf(to).index != month.index) return null;
      return (
        month: month,
        start: DateTime(from.year, from.month, from.day),
        end: DateTime(to.year, to.month, to.day + 1),
      );
    default:
      return null;
  }
}

/// Computes the complete bundle in one pass. [txns] may span every account -
/// the account pill is applied here; [ledgers] lets an "all accounts" view
/// attribute an entry to its book.
InsightData computeInsightData({
  required List<Txn> txns,
  required InsightFilters filters,
  required DateTime now,
  required List<Category> categories,
  required List<Ledger> ledgers,
  required String Function(Txn) ledgerOf,
  List<Bill> bills = const [],
}) {
  final (windowStart, windowEnd, totalDays) = _window(filters, now, txns);
  final startMs = windowStart.millisecondsSinceEpoch;
  final endMs = windowEnd.millisecondsSinceEpoch;

  DateTime? compareStart;
  DateTime? compareEnd;
  var compareLabel = 'last month';
  if (filters.compare != InsightCompare.off && filters.date != 'all') {
    // A period made of whole months is compared with whole months: their
    // lengths differ, so counting days back would land mid-month. The fiscal
    // year starts mid-month in AD, so it still counts days there.
    final wholeMonths =
        filters.date != 'custom' &&
        (appCalendar.isBs || filters.date != 'fy') &&
        appCalendar.supports(windowStart);
    final lastDay = DateTime(windowEnd.year, windowEnd.month, windowEnd.day - 1);
    if (filters.compare == InsightCompare.yearAgo) {
      if (wholeMonths) {
        compareStart = _monthsBefore(windowStart, 12);
        compareEnd = _nextMonthStart(_monthsBefore(lastDay, 12));
      } else {
        compareStart = DateTime(windowStart.year - 1, windowStart.month, 1);
        compareEnd = DateTime(
          windowEnd.year - 1,
          windowEnd.month,
          windowEnd.day,
        );
      }
      compareLabel = 'the same month last year';
    } else {
      compareEnd = windowStart;
      compareStart = wholeMonths
          ? _monthsBefore(
              windowStart,
              appCalendar.periodOf(lastDay).index -
                  appCalendar.periodOf(windowStart).index +
                  1,
            )
          : windowStart.subtract(windowEnd.difference(windowStart));
      compareLabel = switch (filters.date) {
        'month' => 'last month',
        _ => 'the previous period',
      };
    }
  }
  final compareStartMs = compareStart?.millisecondsSinceEpoch;
  final compareEndMs = compareEnd?.millisecondsSinceEpoch;

  final sixStart = _months(now, 6).$1;
  final sixStartMs = sixStart.millisecondsSinceEpoch;

  var spend = 0.0;
  var billsPaid = 0.0;
  var income = 0.0;
  var previousSpend = 0.0;
  var previousIncome = 0.0;
  var txnCount = 0;
  var expenseCount = 0;
  final byCategory = <String, double>{};
  final previousByCategory = <String, double>{};
  final byPayment = <String, double>{};
  final paymentCounts = <String, int>{};
  final byDay = <int, (double, double)>{};
  final previousByDay = <int, (double, double)>{};
  final byMonth = <int, (double, double)>{};
  final previousByMonth = <int, (double, double)>{};
  final byWeekday = List<double>.filled(7, 0);
  final byNote = <String, double>{};
  final byMerchant = <String, double>{};
  final byIncomeSource = <String, double>{};
  final byLedger = <String, double>{};
  final byEvent = <String, double>{};
  final top = <Txn>[];
  final dayKeys = <int, int>{};
  final monthKeys = <int, int>{};

  void addTo(Map<int, (double, double)> map, int key, double s, double i) {
    final old = map[key] ?? (0.0, 0.0);
    map[key] = (old.$1 + s, old.$2 + i);
  }

  for (final t in txns) {
    if (!insightPillsMatch(t, filters, ledgerOf)) continue;

    final d = t.date;
    final s = t.isExpense ? t.amount : 0.0;
    final i = t.isExpense ? 0.0 : t.amount;
    // Building local DateTimes is the costly part of this loop; each calendar
    // day and month is converted once and reused for every entry on it.
    final dt = t.dateTime;
    final ymd = dt.year * 10000 + dt.month * 100 + dt.day;
    final day = dayKeys[ymd] ??= dayKey(dt);
    // One AD month holds parts of two BS months, so BS keys go by day.
    final month = monthKeys[appCalendar.isBs ? ymd : ymd ~/ 100] ??= dayKey(
      _monthStart(dt),
    );

    if (d >= sixStartMs) {
      addTo(byMonth, month, s, i);
    }
    if (d >= startMs && d < endMs) {
      txnCount++;
      if (t.isExpense) expenseCount++;
      if (t.isExpense) {
        spend += s;
        if (t.billId != null) billsPaid += s;
        byCategory[t.categoryId] = (byCategory[t.categoryId] ?? 0) + s;
        byPayment[t.mode] = (byPayment[t.mode] ?? 0) + s;
        paymentCounts[t.mode] = (paymentCounts[t.mode] ?? 0) + 1;
        final note = t.note.trim().toLowerCase();
        if (note.isNotEmpty) byNote[note] = (byNote[note] ?? 0) + s;
        final merchant = t.merchant;
        if (merchant != null) {
          byMerchant[merchant] = (byMerchant[merchant] ?? 0) + s;
        }
        if (t.projectId.isNotEmpty) {
          byEvent[t.projectId] = (byEvent[t.projectId] ?? 0) + s;
        }
        byWeekday[t.dateTime.weekday % 7] =
            byWeekday[t.dateTime.weekday % 7] + s;
        byLedger[ledgerOf(t)] = (byLedger[ledgerOf(t)] ?? 0) + s;
        if (top.length < 5 || s > top.last.amount) {
          top.add(t);
          top.sort((a, b) => b.amount.compareTo(a.amount));
          if (top.length > 5) top.removeLast();
        }
      } else {
        income += i;
        final source = t.note.trim().isEmpty ? 'Income' : t.note.trim();
        byIncomeSource[source] = (byIncomeSource[source] ?? 0) + i;
      }
      addTo(byDay, day, s, i);
    } else if (compareStartMs != null &&
        compareEndMs != null &&
        d >= compareStartMs &&
        d < compareEndMs) {
      if (t.isExpense) {
        previousSpend += s;
        previousByCategory[t.categoryId] =
            (previousByCategory[t.categoryId] ?? 0) + s;
      } else {
        previousIncome += i;
      }
      addTo(previousByDay, day, s, i);
      addTo(previousByMonth, month, s, i);
    }
  }

  final elapsed = _elapsed(windowStart, windowEnd, now, totalDays);
  final trend = _cumulativeSpend(byDay, windowStart, totalDays);
  final previousTrend = compareStart == null
      ? const <double>[]
      : _cumulativeSpend(previousByDay, compareStart, totalDays);
  return InsightData(
    filters: filters,
    start: windowStart,
    end: windowEnd,
    compareStart: compareStart,
    compareEnd: compareEnd,
    compareLabel: compareLabel,
    periodLabel: filters.dateLabel(now),
    spend: spend,
    income: income,
    previousSpend: previousSpend,
    previousIncome: previousIncome,
    byCategory: byCategory,
    previousByCategory: previousByCategory,
    byPayment: byPayment,
    paymentCounts: paymentCounts,
    billsPaid: billsPaid,
    billsDue: filters.date == 'month'
        ? _billsDue(bills, txns, filters, now, windowEnd)
        : 0,
    byDay: byDay,
    previousByDay: previousByDay,
    trend: trend,
    previousTrend: previousTrend,
    byMonth: byMonth,
    previousByMonth: previousByMonth,
    byWeekday: byWeekday,
    byNote: byNote,
    byMerchant: byMerchant,
    byIncomeSource: byIncomeSource,
    byLedger: byLedger,
    byEvent: byEvent,
    topExpenses: top,
    txnCount: txnCount,
    expenseCount: expenseCount,
    totalDays: totalDays,
    elapsedDays: elapsed,
    categories: categories,
    recurring: computeRecurringSpends(
      txns: txns,
      now: now,
      ledgerOf: ledgerOf,
      account: filters.account,
    ),
  );
}

/// Bills the pills let through that are still open in a running window.
double _billsDue(
  List<Bill> bills,
  List<Txn> txns,
  InsightFilters filters,
  DateTime now,
  DateTime end,
) => sumMoney(
  openBillDues(
    bills.where((b) => insightPillsMatchBill(b, filters)),
    txns,
    today: DateTime(now.year, now.month, now.day),
    through: DateTime(end.year, end.month, end.day - 1),
  ).map((d) => d.bill.amount),
);

/// One cumulative spend value per day, starting at [start]. Empty days keep
/// the running total flat so the trend reads as one continuous timeline.
List<double> _cumulativeSpend(
  Map<int, (double, double)> byDay,
  DateTime start,
  int days,
) {
  var total = 0.0;
  return [
    for (var i = 0; i < days; i++)
      total +=
          byDay[dayKey(DateTime(start.year, start.month, start.day + i))]?.$1 ??
          0,
  ];
}

int dayKey(DateTime d) =>
    DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;

/// The month of the app calendar holding [d]; a date outside the BS table
/// falls back to its Gregorian month.
CalendarSystem _monthsAround(DateTime d) =>
    appCalendar.supports(d) ? appCalendar : const GregorianCalendarSystem();

DateTime _monthStart(DateTime d) => _monthsAround(d).periodOf(d).start;

/// The start of the month after the one holding [d].
DateTime _nextMonthStart(DateTime d) => _monthsAround(d).periodOf(d).end;

/// The start of the month [count] months before the one holding [d].
DateTime _monthsBefore(DateTime d, int count) {
  final calendar = _monthsAround(d);
  return calendar.periodByIndex(calendar.periodOf(d).index - count).start;
}

/// [count] whole months, the last of them [back] months before [now]'s.
(DateTime, DateTime) _months(DateTime now, int count, {int back = 0}) {
  final calendar = _monthsAround(now);
  final last = calendar.periodByIndex(calendar.periodOf(now).index - back);
  return (calendar.periodByIndex(last.index - count + 1).start, last.end);
}

(DateTime, DateTime, int) _window(
  InsightFilters f,
  DateTime now,
  List<Txn> txns,
) {
  DateTime start;
  DateTime end;
  switch (f.date) {
    case 'lastMonth':
      (start, end) = _months(now, 1, back: 1);
      break;
    case 'last3':
      (start, end) = _months(now, 3);
      break;
    case 'last6':
      (start, end) = _months(now, 6);
      break;
    case 'year':
      // Follows the app calendar: AD Jan-Dec, BS Baisakh-Chaitra.
      if (appCalendar.isBs && appCalendar.supports(now)) {
        final p = appCalendar.yearPeriod(now);
        start = p.start;
        end = p.end;
      } else {
        start = DateTime(now.year, 1, 1);
        end = DateTime(now.year + 1, 1, 1);
      }
      break;
    case 'fy':
      final p = appCalendar.fiscalYearOf(now);
      start = p.start;
      end = p.end;
      break;
    case 'all':
      var earliest = now;
      for (final t in txns) {
        final d = t.dateTime;
        if (d.isBefore(earliest)) earliest = d;
      }
      start = DateTime(earliest.year, earliest.month, earliest.day);
      end = DateTime(now.year, now.month, now.day + 1);
      break;
    case 'custom':
      start = f.customStart ?? _monthStart(now);
      end = (f.customEnd ?? now).add(const Duration(days: 1));
      break;
    default:
      (start, end) = _months(now, 1);
  }
  // [end] is the first day after the period, so the difference is its length.
  final totalDays = math.max(
    1,
    DateTime(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime(start.year, start.month, start.day)).inDays,
  );
  return (start, end, totalDays);
}

int _elapsed(DateTime start, DateTime end, DateTime now, int totalDays) {
  final today = DateTime(now.year, now.month, now.day);
  final a = DateTime(start.year, start.month, start.day);
  final b = DateTime(end.year, end.month, end.day - 1);
  if (today.isBefore(a)) return 0;
  if (today.isAfter(b)) return totalDays;
  return today.difference(a).inDays + 1;
}
