// The spending calendar's pure parts: the month grid and tint steps, bills on
// their due days, which periods get a calendar, the saved card order and the
// text colours on the tints.
import 'dart:convert';

import 'package:expense/app_dates.dart';
import 'package:expense/calendar/bs_calendar_system.dart';
import 'package:expense/calendar/period.dart';
import 'package:expense/insight_data.dart';
import 'package:expense/insight_layout.dart';
import 'package:expense/models.dart';
import 'package:expense/plan_math.dart';
import 'package:expense/store.dart';
import 'package:expense/theme/looks.dart';

import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/spending_calendar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _bs = BsCalendarSystem();
const _ad = GregorianCalendarSystem();
final _today = DateTime(2026, 12, 25, 12);

Txn _txn(
  DateTime date,
  double amount, {
  String type = 'expense',
  String? billId,
  String? billDue,
}) => Txn(
  id: '${date.millisecondsSinceEpoch}-$amount',
  type: type,
  amount: amount,
  categoryId: 'food',
  date: date.millisecondsSinceEpoch,
  note: '',
  mode: 'cash',
  billId: billId,
  billDue: billDue,
);

Bill _bill(
  String id,
  String anchor, {
  List<String> skips = const [],
  bool active = true,
}) => Bill(
  id: id,
  name: id,
  amount: 1100,
  categoryId: 'bills',
  anchor: anchor,
  skips: skips,
  active: active,
);

CalendarMonth _cells(
  Period month, {
  List<Txn> txns = const [],
  List<Bill> bills = const [],
  DateTime? start,
  DateTime? end,
  DateTime? today,
}) => calendarMonthCells(
  month,
  txns: txns,
  bills: bills,
  payments: txns,
  today: today ?? _today,
  start: start,
  end: end,
);

/// The days of the month that carry a bill dot.
List<int> _dots(CalendarMonth m) => [
  for (final d in m.days)
    if (d.due.isNotEmpty) d.day,
];

void main() {
  tearDown(() => setAppCalendar('ad'));

  group('month grid', () {
    test('Poush 2083: 30 days from Wednesday 16 December 2026', () {
      final m = _cells(_bs.periodOf(_today));
      expect(m.days.length, 30);
      expect(m.leading, 3);
      expect(m.days.first.date, DateTime(2026, 12, 16));
      expect(m.days.first.day, 1);
      expect(m.days.last.date, DateTime(2027, 1, 14));
    });

    test('Mangsir 2083: 29 days from a Tuesday', () {
      final m = _cells(_bs.periodByIndex(2083 * 12 + 7));
      expect(m.days.length, 29);
      expect(m.leading, 2);
      expect(m.days.first.date.weekday, DateTime.tuesday);
    });

    test('Asar 2083 has 32 days', () {
      final month = _bs.periodByIndex(2083 * 12 + 2);
      final last = month.end.subtract(const Duration(hours: 12));
      final m = _cells(month, txns: [_txn(last, 10)]);
      expect(m.days.length, 32);
      expect(m.days.last.day, 32);
      expect(m.days.last.cents, 1000);
    });

    test('an AD month: December 2026 from a Tuesday', () {
      final m = _cells(_ad.periodOf(_today));
      expect(m.days.length, 31);
      expect(m.leading, 2);
    });

    test('a day sums in whole paisa and counts expenses only', () {
      final m = _cells(
        _ad.periodOf(_today),
        txns: [
          _txn(DateTime(2026, 12, 3), 0.1),
          _txn(DateTime(2026, 12, 3, 23, 59, 59, 999), 0.2),
          _txn(DateTime(2026, 12, 3, 9), 500, type: 'income'),
          _txn(DateTime(2026, 11, 30, 23, 59), 7),
          _txn(DateTime(2027, 1, 1), 7),
        ],
      );
      expect(m.days[2].cents, 30);
      expect(m.days[2].count, 2);
      expect(m.days.where((d) => d.count > 0).length, 1);
    });

    test('four tint steps against the busiest day, none for nothing', () {
      final amounts = [100.0, 25.0, 25.01, 50.0, 75.0, 75.01, 0.01];
      final m = _cells(
        _ad.periodOf(_today),
        txns: [
          for (var i = 0; i < amounts.length; i++)
            _txn(DateTime(2026, 12, i + 1, 9), amounts[i]),
        ],
      );
      expect(
        [for (final d in m.days.take(8)) d.step],
        [4, 1, 2, 2, 3, 4, 1, 0],
      );
    });

    test('a custom range leaves the other days out, and the busiest too', () {
      final m = _cells(
        _ad.periodOf(_today),
        start: DateTime(2026, 12, 5),
        end: DateTime(2026, 12, 11),
        txns: [
          _txn(DateTime(2026, 12, 2, 9), 9000),
          _txn(DateTime(2026, 12, 5, 9), 100),
          _txn(DateTime(2026, 12, 10, 9), 50),
          _txn(DateTime(2026, 12, 11, 9), 9000),
        ],
        bills: [_bill('in', '2026-12-07'), _bill('out', '2026-12-20')],
      );
      expect(
        [
          for (final d in m.days)
            if (d.inRange) d.day,
        ],
        [5, 6, 7, 8, 9, 10],
      );
      expect(m.days[1].cents, 0);
      expect(m.days[10].cents, 0);
      expect(m.days[4].step, 4);
      expect(m.days[9].step, 2);
      expect(_dots(m), [7]);
    });

    test('empty without spending or a bill', () {
      expect(_cells(_ad.periodOf(_today)).isEmpty, isTrue);
      expect(
        _cells(_ad.periodOf(_today), bills: [_bill('a', '2026-12-28')]).isEmpty,
        isFalse,
      );
    });
  });

  group('bill dots', () {
    final month = _ad.periodOf(_today);

    test('open bills show, overdue ones too', () {
      final m = _cells(
        month,
        bills: [_bill('late', '2026-12-03'), _bill('next', '2026-12-28')],
      );
      expect(_dots(m), [3, 28]);
    });

    test('paid, skipped and paused bills have none', () {
      final m = _cells(
        month,
        bills: [
          _bill('paid', '2026-12-05'),
          _bill('skipped', '2026-12-06', skips: ['2026-12-06']),
          _bill('paused', '2026-12-07', active: false),
        ],
        txns: [
          _txn(
            DateTime(2026, 12, 4, 9),
            1100,
            billId: 'paid',
            billDue: '2026-12-05',
          ),
        ],
      );
      expect(_dots(m), isEmpty);
    });

    test('a due older than the overdue limit is not carried', () {
      final m = _cells(
        _ad.periodOf(DateTime(2026, 9, 1)),
        bills: [_bill('old', '2026-09-10')],
      );
      expect(_dots(m), isEmpty);
    });
  });

  group('which periods get a calendar', () {
    ({Period month, DateTime start, DateTime end})? range(
      String date, {
      CalendarSystem calendar = _ad,
      DateTime? from,
      DateTime? to,
    }) => insightCalendarRange(
      InsightFilters(date: date, customStart: from, customEnd: to),
      calendar,
      _today,
    );

    test('month and last month, in the app calendar', () {
      expect(range('month')!.start, DateTime(2026, 12, 1));
      expect(range('lastMonth')!.start, DateTime(2026, 11, 1));
      expect(range('month', calendar: _bs)!.start, DateTime(2026, 12, 16));
      expect(range('lastMonth', calendar: _bs)!.end, DateTime(2026, 12, 16));
    });

    test('a custom range inside one month only', () {
      final inside = range(
        'custom',
        from: DateTime(2026, 12, 5),
        to: DateTime(2026, 12, 20),
      )!;
      expect(inside.start, DateTime(2026, 12, 5));
      expect(inside.end, DateTime(2026, 12, 21));
      // The same days straddle Mangsir and Poush.
      expect(
        range(
          'custom',
          calendar: _bs,
          from: DateTime(2026, 12, 5),
          to: DateTime(2026, 12, 20),
        ),
        isNull,
      );
      expect(
        range(
          'custom',
          from: DateTime(2026, 11, 30),
          to: DateTime(2026, 12, 1),
        ),
        isNull,
      );
    });

    test('longer periods have none', () {
      for (final date in ['last3', 'last6', 'year', 'fy', 'all']) {
        expect(range(date), isNull, reason: date);
      }
    });
  });

  group('saved card order', () {
    List<InsightCard> order(List<InsightCardSetting> layout) => [
      for (final s in layout) s.card,
    ];

    test('calendar sits after Cash flow by default, and is on', () {
      final layout = defaultInsightLayout();
      expect(order(layout).indexOf(InsightCard.calendar), 2);
      expect(layout[2].visible, isTrue);
    });

    test('an older saved layout gets it right after Cash flow', () {
      final saved = jsonEncode([
        {'id': 'trend', 'visible': true},
        {'id': 'cashFlow', 'visible': false},
        {'id': 'summary', 'visible': true},
      ]);
      final layout = decodeInsightLayout(saved);
      expect(order(layout).take(4), [
        InsightCard.trend,
        InsightCard.cashFlow,
        InsightCard.calendar,
        InsightCard.summary,
      ]);
      expect(layout[2].visible, isTrue);
      expect(layout.length, InsightCard.values.length);
    });

    test('a saved choice for it is kept', () {
      final saved = encodeInsightLayout([
        const InsightCardSetting(card: InsightCard.calendar, visible: false),
      ]);
      final layout = decodeInsightLayout(saved);
      expect(layout.first.card, InsightCard.calendar);
      expect(layout.first.visible, isFalse);
    });
  });

  test('day numbers read at 4.5:1 on every tint, in every theme', () {
    for (final look in AppLook.values) {
      for (final brightness in Brightness.values) {
        for (final seed in [null, ...ExpenseStore.accentChoices]) {
          final colors = AppColors.resolve(
            seed: seed == null ? null : Color(seed),
            brightness: brightness,
            look: look,
          );
          for (var step = 1; step <= kCalendarTints.length; step++) {
            final fill = Color.alphaBlend(
              calendarTint(colors, step),
              colors.card,
            );
            expect(
              contrastRatio(calendarInk(colors, step), fill),
              greaterThanOrEqualTo(4.5),
              reason:
                  '${look.id} ${brightness.name} '
                  '${seed?.toRadixString(16)} step $step',
            );
          }
        }
      }
    }
  });
}
