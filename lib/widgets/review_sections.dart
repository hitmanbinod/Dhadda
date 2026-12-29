// What the period review shows about one finished month. The page and the
// shared picture draw the same widgets.
import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../calendar/period.dart';
import '../format.dart';
import '../insight_data.dart';
import '../review_math.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'app_list_row.dart';
import 'bill_tile.dart';
import 'budget_row.dart';
import 'category_icon.dart';
import 'goal_card.dart';
import 'money_label.dart';
import 'safe_to_spend_card.dart' show PlanBarPainter, planPeriod;
import 'section_header.dart';
import 'share_row.dart';
import 'spend_comparison.dart';
import 'stat_strip.dart';

/// The month of the app calendar that ended before the one holding [today].
Period finishedMonth(DateTime today) {
  final start = planPeriod(today).start;
  return planPeriod(DateTime(start.year, start.month, start.day - 1));
}

/// The account a review opened from Home or a reminder is about.
String reviewAccount(ExpenseStore store) =>
    store.allAccounts ? 'all' : store.currentLedgerId;

/// One finished month of one account ('all' for every account).
class ReviewData {
  ReviewData._({
    required this.month,
    required this.account,
    required this.accountName,
    required this.figures,
    required this.plan,
    required this.bills,
    required this.goals,
    required this.categoryOf,
  });

  factory ReviewData.of(ExpenseStore store, Period month, String account) {
    String ledgerOf(Txn t) =>
        t.ledgerId.isEmpty ? store.currentLedgerId : t.ledgerId;
    final ledgers = store.ledgers();
    final all = account == 'all';
    bool mine(String id) => all || id == account;
    // "Last month" as seen from the month after, so the month is compared with
    // the whole month before it.
    final figures = computeInsightData(
      txns: store.transactions,
      filters: InsightFilters(date: 'lastMonth', account: account),
      now: month.end,
      categories: store.categories,
      ledgers: ledgers,
      ledgerOf: ledgerOf,
    );
    var accountName = 'All accounts';
    for (final l in ledgers) {
      if (l.id == account) accountName = l.name;
    }
    return ReviewData._(
      month: month,
      account: account,
      accountName: accountName,
      figures: figures,
      plan: reviewPlan(
        [
          for (final l in ledgers)
            if (mine(l.id))
              (
                limit: store.monthlyLimitOf(l.id),
                budgets: store.budgetsIn(l.id),
                entries: store.transactions.where((t) => ledgerOf(t) == l.id),
              ),
        ],
        month,
        combined: all,
      ),
      bills: reviewBills(
        store.bills.where((b) => mine(b.ledgerId)),
        store.transactions,
        month,
      ),
      goals: reviewGoals(
        store.goals.where((g) => mine(g.ledgerId)),
        store.goalMoves,
        month,
      ),
      categoryOf: store.categoryOf,
    );
  }

  final Period month;
  final String account;
  final String accountName;
  final InsightData figures;
  final ReviewPlan? plan;
  final ReviewBills bills;
  final ReviewGoals goals;
  final Category Function(String id) categoryOf;

  String get monthName => appMonthName(month.start);
  String get previousName => appMonthName(
    DateTime(month.start.year, month.start.month, month.start.day - 1),
  );
  String get title => '$monthName in review';
  String get range => appDayRange(
    month.start,
    DateTime(month.end.year, month.end.month, month.end.day - 1),
  );
  /// In whole paisa, so a month that broke even reads as exactly nothing.
  double get kept =>
      (moneyCents(figures.income) - moneyCents(figures.spend)) / 100;
  int get noSpendDays => figures.totalDays - figures.spendDays;

  bool get isEmpty =>
      figures.txnCount == 0 && bills.total == 0 && goals.lines.isEmpty;
}

/// Home's offer of the finished month's review, with a button that puts it
/// away for that month.
class ReviewCard extends StatelessWidget {
  const ReviewCard({
    super.key,
    required this.data,
    required this.hidden,
    required this.onTap,
    required this.onDismiss,
  });

  final ReviewData data;
  final bool hidden;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final kept = data.kept;
    final figure = moneyOrHidden(kept.abs(), hidden);
    return AppCard(
      color: colors.review,
      padding: const EdgeInsets.fromLTRB(
        Spacing.cardInset,
        13,
        Spacing.sm - 3,
        13,
      ),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: AppIconTileSize.medium,
            height: AppIconTileSize.medium,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.accent,
              borderRadius: BorderRadius.circular(
                AppShape.of(context).tileAt(
                  AppIconTiles.medium.radius,
                  AppIconTileSize.medium,
                ),
              ),
            ),
            child: AppIcon(
              AppIcons.review,
              size: AppIconSize.nav,
              color: colors.onAccent,
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.title,
                  style: AppType.value.copyWith(color: colors.textPrimary),
                ),
                MoneyLabel(
                  kept < 0 ? 'Over income by $figure' : 'Kept $figure',
                  style: AppType.label.copyWith(color: colors.reviewMute),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('review-card-dismiss'),
            tooltip: 'Dismiss',
            onPressed: onDismiss,
            icon: const Icon(AppIcons.close, size: 20),
            color: colors.reviewMute,
          ),
        ],
      ),
    );
  }
}

/// Totals, plan, top categories, bills, goals and days, in that order. A
/// section with nothing to say is left out. Carries no side padding.
class ReviewSections extends StatelessWidget {
  const ReviewSections({
    super.key,
    required this.data,
    required this.hidden,
    this.onOpenDay,
  });

  final ReviewData data;
  final bool hidden;

  /// Null in the shared picture: nothing there can be tapped.
  final ValueChanged<DateTime>? onOpenDay;

  String _amount(double v) => moneyOrHidden(v, hidden);

  Widget _section(String title, Widget card) => Padding(
    padding: const EdgeInsets.only(top: Spacing.section),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title),
        const SizedBox(height: AppSpacing.headingToCard),
        card,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final figures = data.figures;
    final plan = data.plan;
    final biggest = figures.biggestDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        StatStrip(
          masked: hidden,
          items: [
            StatItem('Spent', figures.spend, colors.expense),
            StatItem('Income', figures.income, colors.income),
            StatItem(
              'Kept',
              data.kept.abs(),
              data.kept < 0 ? colors.expense : colors.income,
              negative: data.kept < 0,
            ),
          ],
        ),
        if (figures.previousSpend > 0) _comparison(colors),
        if (plan != null)
          _section('Against plan', _planCard(context, colors, plan)),
        if (figures.byCategory.isNotEmpty)
          _section('Top categories', _categoryCard(context)),
        if (data.bills.total > 0) _section('Bills', _billCard(context)),
        if (data.goals.lines.isNotEmpty)
          _section('Goals', _goalCard(context, colors)),
        _section(
          'Days',
          AppCard.group(
            children: [
              _ReviewRow(
                title: 'No-spend days',
                value: '${data.noSpendDays}',
              ),
              if (biggest != null)
                _ReviewRow(
                  key: const Key('review-biggest-day'),
                  title: 'Biggest day',
                  caption: appDayHead(biggest.day, sameYear: true),
                  value: _amount(biggest.amount),
                  onTap: onOpenDay == null
                      ? null
                      : () => onOpenDay!(biggest.day),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _comparison(AppColors colors) {
    final spent = data.figures.spend;
    final was = data.figures.previousSpend;
    final direction = moneyCents(spent).compareTo(moneyCents(was)).sign;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.insightGap),
      child: hidden
          ? Semantics(
              label: 'Comparison hidden',
              child: ExcludeSemantics(
                child: MoneyLabel(
                  '\u2022\u2022\u2022\u2022',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ),
            )
          : TrendLine(
              direction: direction,
              figure: money((spent - was).abs()),
              tail:
                  '${direction < 0 ? 'less' : 'more'} spent than '
                  '${data.previousName}',
              same: 'Same spending as ${data.previousName}',
            ),
    );
  }

  Widget _planCard(BuildContext context, AppColors colors, ReviewPlan plan) {
    final over = moneyCents(plan.left) < 0;
    final side = over ? 'over' : 'under';
    final headline = plan.budgets > 0
        ? 'Within plan in ${plan.within} of ${plan.budgets} '
              '${plan.budgets == 1 ? 'budget' : 'budgets'}'
        : '${_amount(plan.left.abs())} $side '
              '${plan.monthlyLimit ? 'your monthly limit' : 'plan'}';
    return AppCard(
      key: const Key('review-plan'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Spacing.lg),
            child: MoneyLabel(
              headline,
              style: AppType.body.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
          ),
          if (plan.budgets == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.lg,
                0,
                Spacing.lg,
                Spacing.lg,
              ),
              child: ExcludeSemantics(
                child: SizedBox(
                  height: 8,
                  child: CustomPaint(
                    painter: PlanBarPainter(
                      spent: (plan.spent / plan.plan).clamp(0.0, 1.0),
                      reserved: 0,
                      spentColor: over ? colors.expense : colors.accent,
                      reservedColor: colors.warn,
                      track: colors.track,
                    ),
                  ),
                ),
              ),
            ),
          for (final b in plan.over)
            BudgetRow(
              category: data.categoryOf(b.categoryId),
              budget: b.budget,
              used: b.used,
              masked: hidden,
              meterPrefix: 'review-budget',
            ),
        ],
      ),
    );
  }

  Widget _categoryCard(BuildContext context) {
    final figures = data.figures;
    final category = data.categoryOf;
    final top = figures.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return AppCard(
      // A share row pads itself 6dp, so the card gives that much less.
      padding: const EdgeInsets.symmetric(vertical: kShareRowInset - 6),
      child: Column(
        children: [
          for (final e in top.take(3))
            ShareRow(
              key: Key('review-category-${e.key}'),
              tint: category(e.key).colorValue,
              glyph: (ink) => CategoryIcon(
                category: category(e.key),
                size: 20,
                color: ink,
              ),
              title: category(e.key).name,
              subtitle: figures.previousSpend > 0
                  ? changeLine(
                      now: e.value,
                      was: figures.previousByCategory[e.key] ?? 0,
                      than: data.previousName,
                    )
                  : null,
              value: e.value,
              hidden: hidden,
              share: _percent(e.value, figures.spend),
              fraction: figures.spend <= 0 ? 0 : e.value / figures.spend,
            ),
        ],
      ),
    );
  }

  Widget _billCard(BuildContext context) {
    final category = data.categoryOf;
    final bills = data.bills;
    return AppCard.group(
      children: [
        _ReviewRow(title: '${bills.onTime} of ${bills.total} paid on time'),
        for (final line in bills.missed)
          AppListRow(
            category: category(line.bill.categoryId),
            leading: BillTile(
              bill: line.bill,
              category: category(line.bill.categoryId),
            ),
            title: line.bill.name,
            subtitle: switch (line.daysLate) {
              null => 'Not paid',
              1 => 'Paid 1 day late',
              final days => 'Paid $days days late',
            },
            subtitleColor: AppColors.of(context).expense,
            amount: _amount(line.amount),
          ),
      ],
    );
  }

  Widget _goalCard(BuildContext context, AppColors colors) {
    final goals = data.goals;
    final aside = goals.setAside;
    return AppCard.group(
      children: [
        _ReviewRow(
          title: aside < 0
              ? '${_amount(-aside)} taken out'
              : '${_amount(aside)} set aside',
        ),
        for (final line in goals.lines)
          _ReviewRow(
            leading: GoalRing(
              meterKey: 'review-goal-${line.goal.id}',
              progress: line.goal.target <= 0
                  ? 0
                  : (line.saved / line.goal.target).clamp(0.0, 1.0),
              size: 48,
              stroke: 5,
              color: goalInk(context, line.goal),
              child: line.reached
                  ? Icon(
                      AppIcons.check,
                      size: 20,
                      color: goalInk(context, line.goal),
                    )
                  : GoalGlyph(
                      goal: line.goal,
                      size: 20,
                      color: goalInk(context, line.goal),
                    ),
            ),
            title: line.goal.name,
            caption: line.reached
                ? 'Reached \u00b7 ${_amount(line.goal.target)}'
                : '${_amount(line.saved)} of ${_amount(line.goal.target)}',
            value:
                '${line.moved < 0 ? '\u2212' : '+'}'
                '${_amount(line.moved.abs())}',
          ),
      ],
    );
  }
}

/// "23%", and "<1%" for a sliver.
String _percent(double value, double total) {
  if (total <= 0) return '0%';
  final pct = value / total * 100;
  if (pct > 0 && pct < 1) return '<1%';
  return '${pct.round()}%';
}

/// A plain line of a review card: title and caption, a value, and a chevron
/// where a tap opens something.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    super.key,
    required this.title,
    this.leading,
    this.caption,
    this.value,
    this.onTap,
  });

  final Widget? leading;
  final String title;
  final String? caption;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final caption = this.caption;
    final value = this.value;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.sm,
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: Spacing.md),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MoneyLabel(
                    title,
                    style: AppType.body.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                  if (caption != null) ...[
                    const SizedBox(height: 2),
                    MoneyLabel(
                      caption,
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: Spacing.md),
              // As a list row's amount: capped, and shrinks to fit.
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: DesignTokens.listAmountMax,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: MoneyLabel(
                    value,
                    maxLines: 1,
                    style: AppType.amount.copyWith(color: colors.textPrimary),
                  ),
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: Spacing.xs),
              Icon(
                AppIcons.chevronRight,
                size: 20,
                color: colors.textSecondary,
              ),
            ],
          ],
        ),
      ),
    );
    return MergeSemantics(
      child: onTap == null
          ? row
          : Semantics(
              button: true,
              child: InkWell(onTap: onTap, child: row),
            ),
    );
  }
}
