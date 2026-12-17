import 'package:expense/app_dates.dart';
import 'package:expense/calendar/bs_calendar.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 27, 12);
  final categories = defaultCategories();

  InsightData compute(String date) => computeInsightData(
    txns: const [],
    filters: InsightFilters(date: date),
    now: now,
    categories: categories,
    ledgers: defaultLedgers(),
    ledgerOf: (t) => kPersonalLedgerId,
  );

  tearDown(() => setAppCalendar('ad'));

  test('Year is January to December in AD', () {
    setAppCalendar('ad');
    final d = compute('year');
    expect(d.start, DateTime(2026, 1, 1));
    expect(d.end, DateTime(2027, 1, 1));
  });

  test('Year is Baisakh to Chaitra in BS', () {
    setAppCalendar('bs');
    final d = compute('year');
    final b = adToBs(now);
    expect(d.start, bsToAd(BsDate(b.year, 1, 1)));
    expect(d.end, bsToAd(BsDate(b.year + 1, 1, 1)));
    expect(d.start.isBefore(now) && d.end.isAfter(now), isTrue);
  });

  test('Fiscal year is 1 Shrawan to end of Asar in both calendars', () {
    for (final id in ['ad', 'bs']) {
      setAppCalendar(id);
      final d = compute('fy');
      expect(d.start, bsToAd(BsDate(2083, 4, 1)), reason: id);
      expect(d.end, bsToAd(BsDate(2084, 4, 1)), reason: id);
      expect(d.periodLabel, 'Fiscal year 2083/84', reason: id);
    }
  });

  test('range names and old keys stay valid', () {
    expect(const InsightFilters(date: 'month').rangeName, 'Range');
    expect(const InsightFilters(date: 'last6').rangeName, 'Last 6 months');
    expect(const InsightFilters(date: 'fy').rangeName, 'Fiscal year');
    expect(const InsightFilters(date: 'lastMonth').rangeName, 'Last month');
    expect(const InsightFilters(date: 'all').rangeName, 'All time');
    final d = compute('last6');
    expect(d.start, DateTime(2026, 6, 1));
    expect(d.periodLabel, 'Last 6 months');
  });
}
