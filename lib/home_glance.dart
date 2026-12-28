import 'package:flutter/material.dart';

import 'analytics.dart';
import 'app_dates.dart';
import 'calendar/period.dart';
import 'format.dart';
import 'home_layout.dart';
import 'month_dots.dart';
import 'plan_math.dart';
import 'store.dart';
import 'theme/palette.dart';
import 'widgets/glance_card.dart';
import 'widgets/goal_card.dart' show goalTint;
import 'widgets/home_calendar.dart';
import 'widgets/meter_fill.dart';
import 'widgets/rhythm_strip.dart';
import 'widgets/safe_to_spend_card.dart'
    show PlanBarPainter, planPeriod, safeToSpendFor;

/// The month's spending day by day: one pass, shared by Today, Daily rhythm
/// and Forecast.
class MonthDays {
  MonthDays._(this.daily, this.everyday, this.today);

  /// Spending per day of the period, and the part that paid no bill.
  final List<double> daily;
  final List<double> everyday;

  /// Today's expenses, in the order they are stored.
  final List<Txn> today;

  double get billsPaid => sumMoney(daily) - sumMoney(everyday);

  /// Running total of the first [days] days.
  List<double> totals(int days) {
    final out = <double>[];
    var sum = 0.0;
    for (var i = 0; i < days && i < daily.length; i++) {
      sum += daily[i];
      out.add(roundMoney(sum));
    }
    return out;
  }

  static MonthDays of(Iterable<Txn> txns, Period period, DateTime now) {
    final daily = List<double>.filled(period.daysInPeriod, 0);
    final everyday = List<double>.filled(period.daysInPeriod, 0);
    final today = <Txn>[];
    final todayIndex = period.contains(now) ? period.dayIndex(now) : -1;
    for (final t in txns) {
      if (!t.isExpense) continue;
      final d = t.dateTime;
      if (!period.contains(d)) continue;
      final i = period.dayIndex(d);
      daily[i] += t.amount;
      if (t.billId == null) everyday[i] += t.amount;
      if (i == todayIndex) today.add(t);
    }
    return MonthDays._(daily, everyday, today);
  }
}

/// Every small card as it is this month, for the stack's editor. Null: it has
/// nothing to show yet.
Map<HomeSection, GlanceData?> glancePreviews(
  ExpenseStore store,
  AppColors colors,
  DateTime now,
) {
  final period = planPeriod(now);
  final glance = HomeGlance(
    store: store,
    colors: colors,
    period: period,
    now: now,
    days: MonthDays.of(store.ledgerTransactions, period, now),
    safe: safeToSpendFor(store, now),
  );
  return {
    HomeSection.safeToSpend: glance.safeToSpend(),
    HomeSection.todayRing: glance.today(),
    HomeSection.rhythm: glance.rhythm(),
    HomeSection.forecast: glance.forecast(),
    HomeSection.comingUp: glance.comingUp(),
    HomeSection.goals: glance.goals(),
    HomeSection.toSettle: glance.toSettle(),
    HomeSection.calendar: glance.calendar(),
  };
}

/// Builds Home's small cards. Each returns null when it has nothing to show,
/// and is only called for a card that is switched on.
class HomeGlance {
  const HomeGlance({
    required this.store,
    required this.colors,
    required this.period,
    required this.now,
    required this.days,
    required this.safe,
  });

  final ExpenseStore store;
  final AppColors colors;
  final Period period;
  final DateTime now;
  final MonthDays days;

  /// Null outside the current month.
  final SafeToSpend? safe;

  bool get _hidden => store.hideBalance;
  bool get _current => period.contains(now);
  DateTime get _today => DateTime(now.year, now.month, now.day);
  String _money(double v) => moneyOrHidden(v, _hidden);

  /// An estimate, without paisa.
  String _about(double v) => _money(v.roundToDouble());

  static String _count(int n, String one, [String? many]) =>
      '$n ${n == 1 ? one : many ?? '${one}s'}';

  /// Safe to spend in the shared shape, for the stack.
  GlanceData? safeToSpend({VoidCallback? onTap}) {
    final s = safe;
    if (s == null || !s.hasPlan) return null;
    final over = s.left < 0;
    final spent = (s.spent / s.plan).clamp(0.0, 1.0);
    return GlanceData(
      figure: _money(over ? -s.left : s.perDay),
      unit: over ? 'over plan' : '/ day',
      meta: '${_count(s.daysLeft, 'day')} left',
      figureAlert: over,
      graphic: GlanceBar(
        painter: PlanBarPainter(
          spent: spent,
          reserved: (s.reserved / s.plan).clamp(0.0, 1.0 - spent),
          spentColor: colors.expense,
          reservedColor: colors.warn,
          track: colors.track,
        ),
        legend: [
          (color: colors.expense, name: 'Spent', amount: _money(s.spent)),
          (color: colors.warn, name: 'Bills', amount: _money(s.reserved)),
          (
            color: colors.textSecondary,
            name: over ? 'Over' : 'Left',
            amount: _money(s.left.abs()),
          ),
        ],
      ),
      note: 'Plan ${_money(s.plan)}',
      onTap: onTap,
    );
  }

  /// Today against the day's allowance, by category. With a plan these are the
  /// figures of Safe to spend, so bill payments are left out.
  GlanceData? today() {
    if (!_current) return null;
    final s = safe;
    final planned = s != null && s.hasPlan;
    final byCategory = <String, double>{};
    for (final t in days.today) {
      if (planned && !_countsToPlan(t)) continue;
      byCategory[t.categoryId] = (byCategory[t.categoryId] ?? 0) + t.amount;
    }
    final spent = planned ? s.everydayToday : sumMoney(byCategory.values);
    final allowed = planned ? s.perDay : 0.0;
    final over = planned && moneyCents(spent) > moneyCents(allowed);
    final whole = !planned || spent > allowed ? spent : allowed;

    final ranked = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final shown = ranked.take(ranked.length > 3 ? 2 : 3).toList();
    final rest = sumMoney(ranked.skip(shown.length).map((e) => e.value));
    final parts = <GlanceKey>[
      for (final e in shown)
        (
          color: store.categoryOf(e.key).colorValue,
          name: store.categoryOf(e.key).name,
          amount: _money(roundMoney(e.value)),
        ),
      if (rest > 0)
        (color: colors.textSecondary, name: 'Others', amount: _money(rest)),
    ];
    final shares = [
      for (final e in shown)
        (e.value / whole, store.categoryOf(e.key).colorValue),
      if (rest > 0) (rest / whole, colors.textSecondary),
    ];

    final String note;
    if (planned) {
      note = over
          ? '${_money(roundMoney(spent - allowed))} over today'
          : '${_money(s.todayLeft)} left today';
    } else if (period.dayIndex(now) case final before when before > 0) {
      final usual = sumMoney(days.everyday.take(before)) / before;
      note = 'Usual day ${_about(usual)}';
    } else {
      note = 'First day of the month';
    }
    return GlanceData(
      figure: _money(spent),
      unit: planned ? 'of ${_money(allowed)}' : 'today',
      meta: appDayShort(now),
      figureAlert: over,
      noteAlert: over,
      graphic: parts.isEmpty
          ? _empty('Nothing spent yet today')
          : MeterFill(
              meterKey: 'home-today',
              value: 1,
              builder: (context, shown) => GlanceBar(
                painter: SharesPainter(
                  parts: shares,
                  track: colors.track,
                  tick: over && allowed > 0 ? allowed / spent : null,
                  tickColor: colors.textPrimary,
                  shown: shown,
                ),
                legend: parts,
              ),
            ),
      note: note,
    );
  }

  /// The same rule as [computeSafeToSpend]: a monthly limit counts everything,
  /// category budgets count only their categories.
  bool _countsToPlan(Txn t) =>
      t.billId == null &&
      (store.monthlyLimitOf(t.ledgerId) > 0 ||
          store.budgetsIn(t.ledgerId).containsKey(t.categoryId));

  Widget _empty(String text) => GlanceBar(
    painter: SharesPainter(parts: const [], track: colors.track),
    legend: [(color: colors.track, name: text, amount: '')],
  );

  GlanceData? rhythm({ValueChanged<DateTime>? onOpenDay}) {
    final start = period.start;
    if (start.isAfter(now)) return null;
    final todayIndex = _current ? period.dayIndex(now) : -1;
    final elapsed = _current ? todayIndex + 1 : days.daily.length;
    final spent = sumMoney(days.daily);
    var most = 0;
    for (var i = 1; i < days.daily.length; i++) {
      if (days.daily[i] > days.daily[most]) most = i;
    }
    DateTime day(int i) => DateTime(start.year, start.month, start.day + i);
    return GlanceData(
      figure: _about(spent / elapsed),
      unit: _current ? 'a day so far' : 'a day',
      graphic: RhythmStrip(
        daily: days.daily,
        todayIndex: todayIndex,
        semanticsLabel:
            'Daily spending. Tap a bar to open that day in History.',
        onOpenDay: onOpenDay == null ? null : (i) => onOpenDay(day(i)),
      ),
      note: spent <= 0
          ? 'Nothing spent yet'
          : 'Most on ${appDayShort(day(most))}, '
                '${_money(roundMoney(days.daily[most]))}',
    );
  }

  /// The week and the month as dots. The only card with two sides: tapped, it
  /// shows the month before beside this one.
  GlanceData? calendar({ValueChanged<DateTime>? onOpenDay}) {
    if (period.start.isAfter(now)) return null;
    final dots = MonthDots.of(store.ledgerTransactions, period, now);
    final eve = DateTime(
      period.start.year,
      period.start.month,
      period.start.day - 1,
    );
    final earlier = appCalendar.supports(eve)
        ? MonthDots.of(
            store.ledgerTransactions,
            appCalendar.periodOf(eve),
            now,
            top: dots.top,
          )
        : null;
    return GlanceData.whole(
      figure: _money(dots.weekCents / 100),
      unit: _current ? 'this week' : 'in the biggest week',
      whole: (open, padding) => HomeCalendar(
        data: dots,
        earlier: earlier,
        hidden: _hidden,
        open: open,
        padding: padding,
        onOpenDay: onOpenDay,
      ),
    );
  }

  /// Where the month is heading: what is spent, the bills still due once each,
  /// and everyday spending at its pace so far.
  GlanceData? forecast() {
    if (period.start.isAfter(now)) return null;
    final spent = sumMoney(days.daily);
    final length = period.daysInPeriod;
    if (!_current) {
      return GlanceData(
        figure: _money(spent),
        unit: 'in the month',
        graphic: PaceChart(totals: days.totals(length), days: length),
        note: 'Closed month',
      );
    }
    final elapsed = period.dayIndex(now) + 1;
    final last = period.end.subtract(const Duration(hours: 12));
    final left = '${_count(length - elapsed, 'day')} left';
    final plan = safe != null && safe!.hasPlan ? safe!.plan : null;
    final projected = projectPeriodEndSpend(
      spent,
      period,
      asOf: now,
      billsPaid: days.billsPaid,
      billsDue: _billsDue(last),
    );
    final chart = PaceChart(
      totals: days.totals(elapsed),
      days: length,
      projected: projected,
      plan: plan,
    );
    if (projected == null) {
      return GlanceData(
        figure: _money(spent),
        unit: 'spent so far',
        graphic: chart,
        note: 'Forecast starts on day 5',
        noteEnd: left,
      );
    }
    final over = plan != null && projected.round() > plan.round();
    return GlanceData(
      figure: _about(projected),
      unit: 'by ${appDayShort(last)}',
      figureAlert: over,
      noteAlert: over,
      graphic: chart,
      note: plan == null
          ? 'At this pace'
          : '${_about((projected - plan).abs())} ${over ? 'over' : 'under'} '
                'your plan',
      noteEnd: left,
    );
  }

  double _billsDue(DateTime through) => sumMoney(
    openBillDues(
      store.ledgerBills,
      store.transactions,
      today: _today,
      through: DateTime(through.year, through.month, through.day),
    ).map((d) => d.bill.amount),
  );

  static const int _ahead = 14;

  GlanceData? comingUp({VoidCallback? onTap}) {
    if (!_current) return null;
    final dues = openBillDues(
      store.ledgerBills,
      store.transactions,
      today: _today,
      through: DateTime(now.year, now.month, now.day + _ahead),
    );
    if (dues.isEmpty) return null;
    Color tint(Bill b) => store.categoryOf(b.categoryId).colorValue;
    int away(BillDue d) => daysBetween(_today, d.due);
    final next = dues.first;
    final late = away(next) < 0;
    return GlanceData(
      figure: _money(sumMoney(dues.map((d) => d.bill.amount))),
      unit: 'in the next $_ahead days',
      graphic: GlanceBar(
        painter: DueTrackPainter(
          dots: [
            for (final d in dues)
              ((away(d) / _ahead).clamp(0.0, 1.0), tint(d.bill)),
          ],
          track: colors.track,
          card: colors.card,
        ),
        legend: [
          for (final d in dues.take(3))
            (
              color: tint(d.bill),
              name: '${d.bill.name}, ${appDayOfMonth(d.due)}',
              amount: _money(d.bill.amount),
            ),
        ],
      ),
      note: switch (away(next)) {
        < 0 => '${next.bill.name} is ${_count(-away(next), 'day')} late',
        0 => '${next.bill.name} is due today',
        1 => '${next.bill.name} is due tomorrow',
        final n => '${next.bill.name} is due in $n days',
      },
      noteAlert: late,
      noteEnd: _count(dues.length, 'bill'),
      onTap: onTap,
    );
  }

  /// The goal nearest its date, else the one nearest its target.
  GlanceData? goals({VoidCallback? onTap}) {
    if (!_current) return null;
    final open = [
      for (final g in store.ledgerGoals)
        if (g.target > 0)
          if (store.goalSavedOf(g.id) case final saved when saved < g.target)
            (goal: g, saved: saved),
    ];
    if (open.isEmpty) return null;
    open.sort((a, b) {
      final da = a.goal.targetDate, db = b.goal.targetDate;
      if (da != null && db != null && da != db) return da.compareTo(db);
      if ((da == null) != (db == null)) return da == null ? 1 : -1;
      return (b.saved / b.goal.target).compareTo(a.saved / a.goal.target);
    });
    final (:goal, :saved) = open.first;
    final share = (saved / goal.target).clamp(0.0, 1.0);
    final tint = goalTint(goal.color, colors);
    final monthly = store.goalMonthlyNeededOf(goal.id, today: now);
    final date = goal.targetDate == null ? null : parseIsoDay(goal.targetDate!);
    return GlanceData(
      figure: _money(saved),
      unit: 'of ${_money(goal.target)}',
      meta: '${(share * 100).floor()}%',
      graphic: GlanceBar(
        painter: SharesPainter(parts: [(share, tint)], track: colors.track),
        legend: [
          (
            color: colors.textSecondary,
            name: 'To go',
            amount: _money(roundMoney(goal.target - saved)),
          ),
          if (monthly != null)
            (
              color: tint,
              name: 'A month needed',
              amount: _money(monthly.ceilToDouble()),
            ),
        ],
      ),
      note: date == null ? goal.name : '${goal.name}, by ${monthStr(date)}',
      noteEnd: open.length > 1 ? '${open.length - 1} more' : '',
      onTap: onTap,
    );
  }

  /// Loans both ways. Groups have their own place in Ledger.
  GlanceData? toSettle({VoidCallback? onTap}) {
    if (!_current) return null;
    final open = [
      for (final l in store.ledgerLoans)
        if (!l.settled && l.pending > 0) l,
    ];
    if (open.isEmpty) return null;
    final receive = store.pendingLoansTotal;
    final owe = store.pendingBorrowedTotal;
    final net = roundMoney(receive - owe);
    final people = {for (final l in open) l.person.trim().toLowerCase()}.length;
    final dated = [
      for (final l in open)
        if (l.dueDate != null) l,
    ]..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

    var note = 'No due dates';
    var late = false;
    if (dated.isNotEmpty) {
      final l = dated.first;
      final due = DateTime.fromMillisecondsSinceEpoch(l.dueDate!);
      final sum = _money(l.pending);
      late = daysBetween(_today, due) < 0;
      note = l.isBorrowed
          ? 'You pay ${l.person} $sum'
          : '${l.person} pays you $sum';
      note += late ? ', due ${appDayShort(due)}' : ' by ${appDayShort(due)}';
    }
    return GlanceData(
      figure: _money(net.abs()),
      unit: net > 0
          ? 'in your favour'
          : net < 0
          ? 'you owe'
          : 'all even',
      graphic: GlanceBar(
        painter: SharesPainter(
          parts: [
            if (receive > 0) (receive / (receive + owe), colors.income),
            if (owe > 0) (owe / (receive + owe), colors.expense),
          ],
          track: colors.track,
        ),
        legend: [
          (color: colors.income, name: 'To receive', amount: _money(receive)),
          (color: colors.expense, name: 'To pay back', amount: _money(owe)),
        ],
      ),
      note: note,
      noteAlert: late,
      noteEnd: _count(people, 'person', 'people'),
      onTap: onTap,
    );
  }
}
