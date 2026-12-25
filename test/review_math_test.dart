// The period review's figures. Days and months are fixed; no clock is read.
import 'package:expense/calendar/bs_calendar.dart' as bs;
import 'package:expense/calendar/bs_calendar_system.dart';
import 'package:expense/calendar/period.dart';
import 'package:expense/models.dart';
import 'package:expense/review_math.dart';
import 'package:flutter_test/flutter_test.dart';

const _ad = GregorianCalendarSystem();
final _december = _ad.periodOf(DateTime(2026, 12, 10));

int _at(int year, int month, int day, [int hour = 12]) =>
    DateTime(year, month, day, hour).millisecondsSinceEpoch;

Txn _spend(
  String id,
  int date, {
  double amount = 100,
  String categoryId = 'food',
  String type = 'expense',
  String? billId,
  String? billDue,
}) => Txn(
  id: id,
  type: type,
  amount: amount,
  categoryId: categoryId,
  date: date,
  note: '',
  mode: 'cash',
  billId: billId,
  billDue: billDue,
);

Bill _bill(
  String id, {
  String anchor = '2026-10-05',
  bool active = true,
  int createdAt = 0,
  List<String> skips = const [],
}) => Bill(
  id: id,
  name: id,
  amount: 1500,
  categoryId: 'bills',
  anchor: anchor,
  active: active,
  createdAt: createdAt,
  skips: skips,
);

void main() {
  test('the card shows on the first seven days of a month only', () {
    final january = _ad.periodOf(DateTime(2027, 1, 1));
    expect(reviewCardDue(DateTime(2027, 1, 1, 0, 5), january), isTrue);
    expect(reviewCardDue(DateTime(2027, 1, 7, 23, 59), january), isTrue);
    expect(reviewCardDue(DateTime(2027, 1, 8), january), isFalse);
    expect(reviewCardDue(DateTime(2026, 12, 31), january), isFalse);
  });

  test('the reminder is 9:00 on the next first, for the month just ended', () {
    final mid = nextReviewNotice(DateTime(2026, 12, 25, 18), _ad);
    expect(mid.at, DateTime(2027, 1, 1, 9));
    expect(mid.month, DateTime(2026, 12));

    final early = nextReviewNotice(DateTime(2027, 1, 1, 8, 59), _ad);
    expect(early.at, DateTime(2027, 1, 1, 9));
    expect(early.month, DateTime(2026, 12));

    final after = nextReviewNotice(DateTime(2027, 1, 1, 9), _ad);
    expect(after.at, DateTime(2027, 2, 1, 9));
    expect(after.month, DateTime(2027));
  });

  test('in BS the reminder follows the BS month', () {
    const calendar = BsCalendarSystem();
    final now = DateTime(2026, 12, 25, 18);
    final current = calendar.periodOf(now);
    final notice = nextReviewNotice(now, calendar);
    expect(
      notice.at,
      DateTime(current.end.year, current.end.month, current.end.day, 9),
    );
    expect(notice.month, current.start);
    expect(bs.adToBs(notice.at).day, 1);
  });

  group('plan', () {
    final entries = [
      _spend('a', _at(2026, 12, 2), amount: 900),
      _spend('b', _at(2026, 12, 3), amount: 400, categoryId: 'fun'),
      _spend('c', _at(2026, 12, 4), amount: 50, categoryId: 'other'),
      _spend('d', _at(2026, 11, 30), amount: 5000),
      _spend('e', _at(2026, 12, 5), amount: 7000, type: 'income'),
    ];

    test('a monthly limit is measured against all the month spent', () {
      final plan = reviewPlan([
        (limit: 2000, budgets: {'food': 1}, entries: entries),
      ], _december)!;
      expect(plan.monthlyLimit, isTrue);
      expect(plan.spent, 1350);
      expect(plan.left, 650);
    });

    test('without one, budgets count and the furthest over comes first', () {
      final plan = reviewPlan([
        (
          limit: 0,
          budgets: {'fun': 300, 'food': 500, 'travel': 1000},
          entries: entries,
        ),
      ], _december)!;
      expect(plan.budgets, 3);
      expect(plan.within, 1);
      expect([for (final o in plan.over) o.categoryId], ['food', 'fun']);
      // 'other' has no budget, so it is not counted against the plan.
      expect(plan.spent, 1300);
    });

    test('several accounts add up into one total', () {
      final plan = reviewPlan(
        [
          (limit: 2000, budgets: {}, entries: entries),
          (limit: 0, budgets: {'food': 500}, entries: entries),
          (limit: 0, budgets: {}, entries: entries),
        ],
        _december,
        combined: true,
      )!;
      expect(plan.plan, 2500);
      expect(plan.spent, 2250);
      expect(plan.over, isEmpty);
    });

    test('no plan, no card', () {
      expect(
        reviewPlan([(limit: 0, budgets: {}, entries: entries)], _december),
        isNull,
      );
    });
  });

  group('bills', () {
    test('paid on time, paid late and not paid', () {
      final result = reviewBills(
        [_bill('rent'), _bill('net'), _bill('gym')],
        [
          _spend(
            'a',
            _at(2026, 12, 5, 23),
            billId: 'rent',
            billDue: '2026-12-05',
          ),
          _spend('b', _at(2026, 12, 8), billId: 'net', billDue: '2026-12-05'),
        ],
        _december,
      );
      expect(result.total, 3);
      expect(result.onTime, 1);
      expect([for (final m in result.missed) m.bill.id], ['gym', 'net']);
      expect(result.missed.first.daysLate, isNull);
      expect(result.missed.last.daysLate, 3);
    });

    test('a skipped, paused or not yet added bill is not a missed one', () {
      final result = reviewBills(
        [
          _bill('skipped', skips: ['2026-12-05']),
          _bill('paused', active: false),
          _bill('new', createdAt: _at(2026, 12, 6)),
        ],
        const [],
        _december,
      );
      expect(result.total, 0);
    });

    test('a payment still counts for a bill paused since', () {
      final result = reviewBills(
        [_bill('paused', active: false)],
        [
          _spend(
            'a',
            _at(2026, 12, 4),
            billId: 'paused',
            billDue: '2026-12-05',
          ),
        ],
        _december,
      );
      expect(result.total, 1);
      expect(result.onTime, 1);
    });

    test('a date from before the bill was added is not counted as late', () {
      final result = reviewBills(
        [_bill('new', createdAt: _at(2026, 12, 20))],
        [_spend('a', _at(2026, 12, 20), billId: 'new', billDue: '2026-12-05')],
        _december,
      );
      expect(result.total, 0);
    });

    test('a moved due day does not count one payment in two months', () {
      // Paid for 5 December, then the bill was moved to the 25th: in BS the
      // two dates are in different months.
      const calendar = BsCalendarSystem();
      final bill = _bill('rent', anchor: '2026-10-25');
      final paid = [
        _spend('a', _at(2026, 12, 5), billId: 'rent', billDue: '2026-12-05'),
      ];
      final earlier = calendar.periodOf(DateTime(2026, 12, 5));
      final later = calendar.periodOf(DateTime(2026, 12, 25));
      expect(earlier.start, isNot(later.start));
      // 25 November falls in the earlier month too, so it has two dates.
      expect(reviewBills([bill], paid, earlier).total, 2);
      expect(reviewBills([bill], paid, later).total, 0);
    });
  });

  test('goals that moved, with what was in them when the month ended', () {
    const bike = Goal(id: 'bike', name: 'Bike', target: 1000);
    const trip = Goal(id: 'trip', name: 'Trip', target: 5000);
    const idle = Goal(id: 'idle', name: 'Idle', target: 100);
    GoalMove move(String id, String goal, double amount, int date) =>
        GoalMove(id: id, goalId: goal, amount: amount, date: date);

    final result = reviewGoals(
      [trip, bike, idle],
      [
        move('1', 'bike', 700, _at(2026, 11, 1)),
        move('2', 'bike', 300, _at(2026, 12, 1)),
        move('3', 'trip', 900, _at(2026, 12, 2)),
        move('4', 'trip', -100, _at(2026, 12, 3)),
        move('5', 'trip', 4000, _at(2027, 1, 1)),
        move('6', 'idle', 50, _at(2026, 11, 2)),
      ],
      _december,
    );
    expect(result.setAside, 1100);
    expect([for (final l in result.lines) l.goal.id], ['bike', 'trip']);
    expect(result.lines.first.reached, isTrue);
    expect(result.lines.last.saved, 800);
    expect(result.lines.last.moved, 800);
  });
}
