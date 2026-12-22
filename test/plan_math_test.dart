// Bill due dates, cycle keys and the safe-to-spend rules (lib/plan_math.dart).
import 'package:expense/calendar/bs_calendar.dart' as bs;
import 'package:expense/calendar/bs_data.dart';
import 'package:expense/calendar/bs_calendar_system.dart';
import 'package:expense/calendar/period.dart';
import 'package:expense/models.dart';
import 'package:expense/plan_math.dart';
import 'package:flutter_test/flutter_test.dart';

Bill _bill({
  String id = 'b1',
  double amount = 100,
  String repeat = 'month',
  String cal = 'ad',
  String anchor = '2026-01-15',
  bool active = true,
  List<String> skips = const [],
}) => Bill(
  id: id,
  name: 'Net',
  amount: amount,
  categoryId: 'bills',
  repeat: repeat,
  cal: cal,
  anchor: anchor,
  active: active,
  skips: skips,
);

int _n = 0;
Txn _spend(double amount, DateTime date, {String? billId, DateTime? due}) => Txn(
  id: 't${_n++}',
  type: 'expense',
  amount: amount,
  categoryId: 'food',
  date: date.millisecondsSinceEpoch,
  billId: billId,
  billDue: due == null ? null : isoDay(due),
);

List<String> _ad(Bill b, DateTime from, DateTime to) => [
  for (final d in billOccurrences(b, from, to)) isoDay(d),
];

DateTime _bsDay(int y, int m, int d) => bs.bsToAd(bs.BsDate(y, m, d));

const _gregorian = GregorianCalendarSystem();

void main() {
  group('occurrences', () {
    test('day 31 clamps in February and returns to 31', () {
      expect(
        _ad(
          _bill(anchor: '2026-01-31'),
          DateTime(2026, 1, 1),
          DateTime(2026, 4, 30),
        ),
        ['2026-01-31', '2026-02-28', '2026-03-31', '2026-04-30'],
      );
      expect(
        _ad(
          _bill(anchor: '2028-01-31'),
          DateTime(2028, 2, 1),
          DateTime(2028, 2, 29),
        ),
        ['2028-02-29'],
      );
    });

    test('BS months of 29, 30, 31 and 32 days', () {
      expect(bs.daysInBsMonth(2083, 8), 29);
      expect(bs.daysInBsMonth(2083, 9), 30);
      expect(bs.daysInBsMonth(2083, 3), 32);
      final b = _bill(cal: 'bs', anchor: '2083-03-32');
      final dates = billOccurrences(
        b,
        _bsDay(2083, 1, 1),
        _bsDay(2083, 12, 1),
      );
      final seen = <int>{};
      for (final d in dates) {
        final x = bs.adToBs(d);
        expect(x.day, bs.daysInBsMonth(x.year, x.month));
        seen.add(x.day);
      }
      expect(seen, containsAll([29, 30, 31, 32]));
      expect(bs.adToBs(dates.first).month, 3);
    });

    test('quarter steps three months from the anchor', () {
      expect(
        _ad(
          _bill(repeat: 'quarter', anchor: '2026-11-30'),
          DateTime(2026, 1, 1),
          DateTime(2027, 9, 1),
        ),
        ['2026-11-30', '2027-02-28', '2027-05-30', '2027-08-30'],
      );
    });

    test('yearly on Chaitra 30 clamps in a shorter Chaitra', () {
      final b = _bill(repeat: 'year', cal: 'bs', anchor: '2082-12-30');
      final dates = billOccurrences(
        b,
        _bsDay(2082, 1, 1),
        _bsDay(2085, 12, 1),
      );
      expect(dates.length, greaterThanOrEqualTo(3));
      for (var i = 0; i < 3; i++) {
        final x = bs.adToBs(dates[i]);
        final length = bs.daysInBsMonth(2082 + i, 12);
        expect(x.year, 2082 + i);
        expect(x.month, 12);
        expect(x.day, length < 30 ? length : 30);
      }
    });

    test('week, once, and nothing before the anchor', () {
      expect(
        _ad(
          _bill(repeat: 'week', anchor: '2026-03-25'),
          DateTime(2026, 1, 1),
          DateTime(2026, 4, 15),
        ),
        ['2026-03-25', '2026-04-01', '2026-04-08', '2026-04-15'],
      );
      expect(
        _ad(
          _bill(repeat: 'week', anchor: '2026-03-25'),
          DateTime(2026, 4, 2),
          DateTime(2026, 4, 9),
        ),
        ['2026-04-08'],
      );
      final once = _bill(repeat: 'once', anchor: '2026-03-25');
      expect(_ad(once, DateTime(2026, 1, 1), DateTime(2027, 1, 1)), [
        '2026-03-25',
      ]);
      expect(_ad(once, DateTime(2026, 3, 26), DateTime(2027, 1, 1)), isEmpty);
      expect(
        _ad(_bill(), DateTime(2025, 1, 1), DateTime(2025, 12, 31)),
        isEmpty,
      );
    });

    test('end of the BS table returns nothing further and never throws', () {
      final far = DateTime(2100, 1, 1);
      final last = _bsDay(bsLastYear, 12, 1);
      for (final repeat in kBillRepeats) {
        final b = _bill(
          repeat: repeat,
          cal: 'bs',
          anchor: '$bsLastYear-11-15',
        );
        final dates = billOccurrences(b, last, far);
        expect(dates.every(bs.isSupported), isTrue);
        nextOpenDue(b, const [], today: far);
      }
      for (final anchor in ['2099-01-01', '1999-01-01', 'junk', '']) {
        expect(
          billOccurrences(
            _bill(cal: 'bs', anchor: anchor),
            DateTime(2000),
            far,
          ),
          isEmpty,
        );
      }
    });
  });

  group('paid, skipped, overdue', () {
    test('editing the due day keeps the cycle paid', () {
      final paid = [
        _spend(
          100,
          DateTime(2026, 3, 15),
          billId: 'b1',
          due: DateTime(2026, 3, 15),
        ),
      ];
      final moved = _bill(anchor: '2026-01-20');
      expect(isBillPaid(moved, DateTime(2026, 3, 20), paid), isTrue);
      expect(
        openBillDues(
          [moved],
          paid,
          today: DateTime(2026, 3, 1),
          through: DateTime(2026, 3, 31),
        ).map((o) => isoDay(o.due)),
        ['2026-01-20', '2026-02-20'],
      );
    });

    test('BS month cycle uses the BS month, not the AD one', () {
      final b = _bill(cal: 'bs', anchor: '2083-01-01');
      // Poush 2083 runs from 16 Dec 2026 into January 2027.
      expect(
        billCycleKey(b, _bsDay(2083, 9, 1)),
        billCycleKey(b, _bsDay(2083, 9, 30)),
      );
      expect(_bsDay(2083, 9, 1), DateTime(2026, 12, 16));
    });

    test('skip closes one cycle', () {
      final b = _bill(skips: ['2026-02-15']);
      expect(isBillSkipped(b, DateTime(2026, 2, 15)), isTrue);
      expect(
        isoDay(nextOpenDue(b, const [], today: DateTime(2026, 2, 1),
            from: DateTime(2026, 2, 1))!),
        '2026-03-15',
      );
    });

    test('overdue ones stop 60 days back; inactive bills have none', () {
      final today = DateTime(2026, 6, 16);
      // 60 days before is 17 April, so 15 April has dropped off.
      expect(
        openBillDues(
          [_bill()],
          const [],
          today: today,
          through: DateTime(2026, 6, 30),
        ).map((o) => isoDay(o.due)),
        ['2026-05-15', '2026-06-15'],
      );
      expect(
        openBillDues(
          [_bill(repeat: 'once', anchor: '2026-04-17')],
          const [],
          today: today,
          through: today,
        ),
        hasLength(1),
      );
      expect(nextOpenDue(_bill(active: false), const [], today: today), isNull);
    });
  });

  group('safe to spend', () {
    final march = _gregorian.periodOf(DateTime(2026, 3, 1));
    final today = DateTime(2026, 3, 12);
    final rent = _bill(amount: 3000, anchor: '2026-03-20');

    SafeToSpend run(
      double plan,
      List<Txn> txns, {
      List<Bill> bills = const [],
      Period? period,
      DateTime? on,
    }) => computeSafeToSpend(
      plan: plan,
      expenses: txns,
      bills: bills,
      period: period ?? march,
      today: on ?? today,
    );

    test('no plan', () {
      final s = run(0, const []);
      expect(s.hasPlan, isFalse);
      expect(s.perDay, 0);
      expect(s.over, isFalse);
    });

    test('per day holds all day, then paying the bill moves nothing', () {
      final earlier = _spend(2000, DateTime(2026, 3, 2));
      final morning = run(10000, [earlier], bills: [rent]);
      expect(morning.reserved, 3000);
      expect(morning.left, 5000);
      expect(morning.daysLeft, 20);
      expect(morning.perDay, 250);

      final lunch = _spend(400, DateTime(2026, 3, 12, 13));
      final after = run(10000, [earlier, lunch], bills: [rent]);
      expect(after.perDay, 250);
      expect(after.everydayToday, 400);
      expect(after.todayLeft, -150);
      expect(after.left, 4600);

      final pay = _spend(
        3000,
        DateTime(2026, 3, 12, 15),
        billId: 'b1',
        due: DateTime(2026, 3, 20),
      );
      final paid = run(10000, [earlier, lunch, pay], bills: [rent]);
      expect(paid.reserved, 0);
      expect(paid.spent, 5400);
      expect(paid.left, after.left);
      expect(paid.perDay, after.perDay);
      expect(paid.everydayToday, 400);
    });

    test('future-dated entries in the period count as spent; others do not', () {
      final s = run(1000, [
        _spend(100, DateTime(2026, 3, 30)),
        _spend(999, DateTime(2026, 4, 1)),
        _spend(999, DateTime(2026, 2, 28)),
      ]);
      expect(s.spent, 100);
    });

    test('over', () {
      final s = run(1000, [_spend(1200, DateTime(2026, 3, 2))]);
      expect(s.over, isTrue);
      expect(s.left, -200);
      expect(s.perDay, 0);
    });

    test('last day of the period', () {
      final s = run(1000, const [], on: DateTime(2026, 3, 31));
      expect(s.daysLeft, 1);
      expect(s.perDay, 1000);
    });

    test('overdue from last period is reserved', () {
      final s = run(10000, const [], bills: [_bill(anchor: '2026-02-20')]);
      expect(s.reserved, 200);
    });

    test('BS period', () {
      final poush = const BsCalendarSystem().periodOf(DateTime(2026, 12, 20));
      final s = run(
        3000,
        const [],
        bills: [_bill(amount: 500, cal: 'bs', anchor: '2083-09-30')],
        period: poush,
        on: DateTime(2026, 12, 16),
      );
      expect(poush.daysInPeriod, 30);
      expect(s.daysLeft, 30);
      expect(s.reserved, 500);
      expect(s.perDay, 83);
    });

    test('paisa stay exact and per day rounds down', () {
      final s = run(100.30, [
        _spend(0.10, DateTime(2026, 3, 2)),
        _spend(0.20, DateTime(2026, 3, 3)),
      ], on: DateTime(2026, 3, 31));
      expect(s.spent, 0.3);
      expect(s.left, 100);
      expect(s.perDay, 100);
      expect(run(99.99, const [], on: DateTime(2026, 3, 31)).perDay, 99);
    });
  });

  test('Bill JSON round-trips, is lenient and keeps 12 skips', () {
    final b = _bill().copyWith(
      skips: normalizedSkips([for (var i = 1; i <= 14; i++) isoDay(DateTime(2026, i, 1))]),
    );
    expect(b.skips, hasLength(12));
    expect(b.skips.first, '2026-03-01');
    expect(Bill.fromJson(b.toJson()), b);
    final odd = Bill.fromJson({'id': 'x', 'repeat': 'daily', 'remindDays': 9});
    expect(odd.repeat, 'month');
    expect(odd.remindDays, 1);
    expect(odd.remindMinute, 540);
    expect(odd.active, isTrue);
    expect(daysBetween(DateTime(2026, 3, 1), DateTime(2026, 4, 1)), 31);
  });
}
