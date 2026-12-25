// The period review's figures. No widgets, no store: the month and the data
// are passed in, money is whole paisa, days are whole days.
import 'calendar/period.dart';
import 'models.dart' show Bill, Goal, GoalMove, Txn;
import 'money_math.dart';
import 'plan_math.dart';

/// Home offers the finished month's review for this many days of the new one.
const kReviewCardDays = 7;

/// True on the first [kReviewCardDays] days of [current].
bool reviewCardDue(DateTime today, Period current) {
  final day = daysBetween(current.start, today);
  return day >= 0 && day < kReviewCardDays;
}

/// The next "your review is ready" reminder: 9:00 on the first day of a month,
/// for the month that has just ended ([month] is that month's first day).
({DateTime at, DateTime month}) nextReviewNotice(
  DateTime now,
  CalendarSystem calendar,
) {
  DateTime nine(DateTime d) => DateTime(d.year, d.month, d.day, 9);
  final current = calendar.periodOf(now);
  final today = nine(current.start);
  return today.isAfter(now)
      ? (at: today, month: calendar.previous(current).start)
      : (at: nine(current.end), month: current.start);
}

/// One account's plan and entries, as the review reads them.
typedef ReviewBook = ({
  double limit,
  Map<String, double> budgets,
  Iterable<Txn> entries,
});

/// How a month went against the plan. Past plans are not stored, so this is
/// always today's limit and budgets.
class ReviewPlan {
  const ReviewPlan({
    required this.plan,
    required this.spent,
    this.monthlyLimit = false,
    this.budgets = 0,
    this.over = const [],
  });

  final double plan;

  /// What counts against [plan].
  final double spent;

  /// The plan is one account's monthly limit.
  final bool monthlyLimit;

  /// Category budgets looked at; 0 when the plan is shown as one total.
  final int budgets;

  /// The budgets that went over, the furthest over first.
  final List<({String categoryId, double budget, double used})> over;

  double get left => (moneyCents(plan) - moneyCents(spent)) / 100;
  int get within => budgets - over.length;
}

/// One account: its monthly limit, else each category budget. Several accounts
/// ([combined]): their plans and counted spending added up. Null without a plan.
ReviewPlan? reviewPlan(
  List<ReviewBook> books,
  Period month, {
  bool combined = false,
}) {
  var plan = 0, spent = 0;
  for (final book in books) {
    final used = <String, int>{};
    var all = 0;
    for (final t in book.entries) {
      if (!t.isExpense || !month.contains(t.dateTime)) continue;
      final cents = moneyCents(t.amount);
      all += cents;
      used[t.categoryId] = (used[t.categoryId] ?? 0) + cents;
    }
    if (book.limit > 0) {
      if (!combined) {
        return ReviewPlan(
          plan: book.limit,
          spent: all / 100,
          monthlyLimit: true,
        );
      }
      plan += moneyCents(book.limit);
      spent += all;
      continue;
    }
    if (book.budgets.isEmpty) continue;
    if (!combined) {
      final over = [
        for (final e in book.budgets.entries)
          if ((used[e.key] ?? 0) > moneyCents(e.value))
            (categoryId: e.key, budget: e.value, used: used[e.key]! / 100),
      ]..sort((a, b) => (b.used - b.budget).compareTo(a.used - a.budget));
      return ReviewPlan(
        plan: sumMoney(book.budgets.values),
        spent: sumMoney([for (final id in book.budgets.keys) (used[id] ?? 0) / 100]),
        budgets: book.budgets.length,
        over: over,
      );
    }
    for (final e in book.budgets.entries) {
      plan += moneyCents(e.value);
      spent += used[e.key] ?? 0;
    }
  }
  return plan <= 0 ? null : ReviewPlan(plan: plan / 100, spent: spent / 100);
}

/// A due date that was paid late or not at all.
class ReviewBillLine {
  const ReviewBillLine(this.bill, this.due, this.amount, this.daysLate);

  final Bill bill;
  final DateTime due;

  /// What was paid, else the bill's amount.
  final double amount;

  /// Null when not paid.
  final int? daysLate;
}

class ReviewBills {
  const ReviewBills(this.total, this.missed);

  /// Due dates counted.
  final int total;

  /// The ones not paid on time, by due date.
  final List<ReviewBillLine> missed;

  int get onTime => total - missed.length;
}

/// The bills of [bills] due in [month]. A due date counts from the day its bill
/// was added: when it was paid, or else when it is not skipped and the bill is
/// still active. [txns] is every entry that may have paid a bill.
ReviewBills reviewBills(
  Iterable<Bill> bills,
  Iterable<Txn> txns,
  Period month,
) {
  final last = DateTime(month.end.year, month.end.month, month.end.day - 1);
  var total = 0;
  final missed = <ReviewBillLine>[];
  for (final bill in bills) {
    // Each cycle's first payment, with the due date it paid.
    final paid = <String, ({Txn txn, DateTime due})>{};
    for (final t in txns) {
      if (t.billId != bill.id || !t.isExpense || t.billDue == null) continue;
      final due = parseIsoDay(t.billDue!);
      if (due == null) continue;
      final key = billCycleKey(bill, due);
      final old = paid[key];
      if (old == null || t.date < old.txn.date) paid[key] = (txn: t, due: due);
    }
    final dues = <String, DateTime>{
      for (final due in billOccurrences(bill, month.start, last))
        billCycleKey(bill, due): due,
      // A paid date the bill's present schedule no longer lands on.
      for (final e in paid.entries)
        if (month.contains(e.value.due)) e.key: e.value.due,
    };
    final created = bill.createdAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(bill.createdAt)
        : null;
    for (final e in dues.entries) {
      final payment = paid[e.key];
      // The bill's due day was moved: this cycle belongs to the month it paid.
      if (payment != null && !month.contains(payment.due)) continue;
      // A date from before the bill was added says nothing about being on time.
      final due = payment?.due ?? e.value;
      if (created != null && daysBetween(created, due) < 0) continue;
      if (payment == null) {
        if (!bill.active || isBillSkipped(bill, e.value)) continue;
        total++;
        missed.add(ReviewBillLine(bill, e.value, bill.amount, null));
        continue;
      }
      total++;
      final late = daysBetween(payment.due, payment.txn.dateTime);
      if (late > 0) {
        missed.add(
          ReviewBillLine(bill, payment.due, payment.txn.amount, late),
        );
      }
    }
  }
  missed.sort((a, b) {
    final c = a.due.compareTo(b.due);
    return c != 0 ? c : a.bill.id.compareTo(b.bill.id);
  });
  return ReviewBills(total, missed);
}

/// A goal that moved in the month.
class ReviewGoalLine {
  const ReviewGoalLine(this.goal, this.saved, this.moved);

  final Goal goal;

  /// In the goal when the month ended.
  final double saved;

  /// Added in the month, less what was taken out.
  final double moved;

  bool get reached =>
      goal.target > 0 && moneyCents(saved) >= moneyCents(goal.target);
}

class ReviewGoals {
  const ReviewGoals(this.setAside, this.lines);

  /// Net across [lines]; negative when more was taken out than added.
  final double setAside;
  final List<ReviewGoalLine> lines;
}

ReviewGoals reviewGoals(
  Iterable<Goal> goals,
  Iterable<GoalMove> moves,
  Period month,
) {
  var total = 0;
  final lines = <ReviewGoalLine>[];
  for (final goal in goals) {
    var before = 0, moved = 0, count = 0;
    for (final m in moves) {
      if (m.goalId != goal.id || !m.dateTime.isBefore(month.end)) continue;
      final cents = moneyCents(m.amount);
      if (m.dateTime.isBefore(month.start)) {
        before += cents;
      } else {
        moved += cents;
        count++;
      }
    }
    if (count == 0) continue;
    total += moved;
    final saved = before + moved;
    lines.add(
      ReviewGoalLine(goal, saved <= 0 ? 0 : saved / 100, moved / 100),
    );
  }
  // Reached first, then the most added.
  lines.sort((a, b) {
    if (a.reached != b.reached) return a.reached ? -1 : 1;
    final c = b.moved.compareTo(a.moved);
    return c != 0 ? c : a.goal.id.compareTo(b.goal.id);
  });
  return ReviewGoals(total / 100, lines);
}
