import 'package:expense/app_dates.dart';
import 'package:expense/calendar/bs_calendar.dart' as bs;
import 'package:expense/insight_data.dart';
import 'package:expense/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// In BS mode Insights counts BS months, as History and the calendar do.
/// 25 Dec 2026 is 10 Poush 2083; Poush runs 16 Dec 2026 to 14 Jan 2027.
void main() {
  final now = DateTime(2026, 12, 25, 12);

  setUp(() => setAppCalendar('bs'));
  tearDown(() => setAppCalendar('ad'));

  Txn txn(String id, double amount, DateTime date) => Txn(
    id: id,
    type: 'expense',
    amount: amount,
    categoryId: 'food',
    date: date.millisecondsSinceEpoch,
    mode: 'cash',
    ledgerId: kPersonalLedgerId,
  );

  // One entry either side of each boundary that matters.
  final txns = [
    txn('kartik', 1, DateTime(2026, 11, 16)),
    txn('mangsirFirst', 10, DateTime(2026, 11, 17)),
    txn('mangsirLast', 100, DateTime(2026, 12, 15)),
    txn('poushFirst', 1000, DateTime(2026, 12, 16)),
    txn('poush', 10000, DateTime(2026, 12, 20)),
    txn('lastPoush', 100000, DateTime(2025, 12, 20)),
  ];

  InsightData compute(
    String date, [
    InsightCompare compare = InsightCompare.previous,
  ]) => computeInsightData(
    txns: txns,
    filters: InsightFilters(date: date, compare: compare),
    now: now,
    categories: defaultCategories(),
    ledgers: defaultLedgers(),
    ledgerOf: (t) => t.ledgerId,
  );

  DateTime start(int year, int month) => bs.bsMonthStartAd(year, month);

  test('Month is the BS month, compared with the whole month before', () {
    final data = compute('month');
    expect(data.start, DateTime(2026, 12, 16));
    expect(data.end, start(2083, 10));
    expect(data.spend, 11000);
    expect(data.compareStart, DateTime(2026, 11, 17));
    expect(data.compareEnd, DateTime(2026, 12, 16));
    expect(data.previousSpend, 110);
  });

  test('a year ago is the same BS month', () {
    final data = compute('month', InsightCompare.yearAgo);
    expect(data.compareStart, start(2082, 9));
    expect(data.compareEnd, start(2082, 10));
    expect(data.previousSpend, 100000);
  });

  test('Last month and 3 months are BS months, with a bar for each', () {
    final last = compute('lastMonth');
    expect(last.start, DateTime(2026, 11, 17));
    expect(last.end, DateTime(2026, 12, 16));
    expect(last.spend, 110);
    expect(last.compareStart, start(2083, 7));

    final three = compute('last3');
    expect(three.start, start(2083, 7));
    expect(three.compareStart, start(2083, 4));
    expect(
      [for (final b in three.buckets) (b.start, b.spend)],
      [
        (start(2083, 7), 1.0),
        (DateTime(2026, 11, 17), 110.0),
        (DateTime(2026, 12, 16), 11000.0),
      ],
    );
  });

  test('the calendar card adds up to the Month total', () {
    final range = insightCalendarRange(
      const InsightFilters(date: 'month'),
      appCalendar,
      now,
    )!;
    final data = compute('month');
    expect(range.start, data.start);
    expect(range.end, data.end);
  });

  test('AD months are unchanged', () {
    setAppCalendar('ad');
    final data = compute('month');
    expect(data.start, DateTime(2026, 12));
    expect(data.end, DateTime(2027));
    expect(data.spend, 11100);
    expect(
      data.compareStart,
      data.start.subtract(data.end.difference(data.start)),
    );
  });
}
