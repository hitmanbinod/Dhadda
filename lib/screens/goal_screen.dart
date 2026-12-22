import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/delete.dart';
import '../widgets/goal_card.dart';
import '../widgets/goal_sheet.dart';
import '../widgets/money_label.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/page_top_bar.dart';
import '../widgets/rolling_amount.dart';
import '../widgets/saved_check.dart';
import '../widgets/section_header.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/top_bar_action.dart';

/// The ring of the goal's own page.
const double _kRingSize = 148;
const double _kRingStroke = 12;

/// One goal: how far along it is, add or take out, and its history.
class GoalScreen extends StatefulWidget {
  const GoalScreen({super.key, required this.goalId, this.now});

  final String goalId;

  /// Tests pin the day.
  final DateTime Function()? now;

  static Route<void> route(String goalId, {DateTime Function()? now}) =>
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'goal'),
        builder: (_) => GoalScreen(goalId: goalId, now: now),
      );

  @override
  State<GoalScreen> createState() => _GoalScreenState();
}

class _GoalScreenState extends State<GoalScreen> {
  final _scroll = ScrollController();
  bool _leaving = false;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The goal is gone (deleted here or by a sync): so is its page.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null) return;
      if (route.isCurrent) {
        route.navigator?.pop();
      } else {
        route.navigator?.removeRoute(route);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    Goal? goal;
    for (final g in store.goals) {
      if (g.id == widget.goalId) goal = g;
    }
    if (goal == null) {
      _leave();
      return Scaffold(backgroundColor: colors.background);
    }
    final now = _now;
    final moves = store.movesOf(goal.id);
    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(Spacing.screen, (width - kPageMaxWidth) / 2);

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTopBar(
            title: goal.name,
            scrollController: _scroll,
            actions: [
              TopBarAction(
                key: const Key('goal-edit'),
                icon: AppIcons.edit,
                tooltip: 'Edit goal',
                onPressed: () =>
                    showGoalSheet(context, store, goal: goal, today: now),
              ),
            ],
          ),
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    TopBarTokens.titleToFirstSection,
                    hPad,
                    0,
                  ),
                  sliver: SliverToBoxAdapter(child: _head(store, goal, now)),
                ),
                if (moves.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    sliver: const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: Spacing.section,
                          bottom: AppSpacing.headingToCard,
                        ),
                        child: SectionHeader('History'),
                      ),
                    ),
                  ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  sliver: SliverList.builder(
                    itemCount: moves.length,
                    itemBuilder: (context, i) => AppCardSegment(
                      key: ValueKey('goal-move-${moves[i].id}'),
                      first: i == 0,
                      last: i == moves.length - 1,
                      child: _moveRow(store, colors, moves[i], now),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    // Room for the Undo prompt under the last row.
                    height:
                        MediaQuery.paddingOf(context).bottom +
                        Spacing.section * 3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _head(ExpenseStore store, Goal goal, DateTime now) {
    final colors = AppColors.of(context);
    final hidden = store.hideBalance;
    final saved = store.goalSavedOf(goal.id);
    final reached = goalReached(saved, goal.target);
    final progress = goalProgress(saved, goal.target);
    // Rounded down, so 100% means reached.
    final percent = reached ? 100 : math.min(99, (progress * 100).floor());
    final ink = goalInk(context, goal);
    final hero = AppType.largeTitle.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: AppType.tabular,
      color: colors.textPrimary,
    );
    final caption = AppType.caption.copyWith(color: colors.textSecondary);

    final date = goal.targetDate == null
        ? null
        : parseIsoDay(goal.targetDate!);
    final by = date == null ? '' : ' by ${goalMonthLabel(date)}';
    final toGo = (moneyCents(goal.target) - moneyCents(saved)) / 100;
    final line = reached
        ? 'of ${moneyOrHidden(goal.target, hidden)} · Reached'
        : 'of ${moneyOrHidden(goal.target, hidden)}$by · '
              '${moneyOrHidden(toGo, hidden)} to go';

    void move({required bool takeOut}) => showGoalMoveSheet(
      context,
      store,
      goal: goal,
      takeOut: takeOut,
      today: _now,
    );

    return AppCard(
      key: const Key('goal-head'),
      padding: const EdgeInsets.all(Spacing.screen),
      child: Column(
        children: [
          Semantics(
            label: reached ? 'Reached' : '$percent percent saved',
            excludeSemantics: true,
            child: GoalRing(
              meterKey: 'goal-page-${goal.id}',
              progress: progress,
              size: _kRingSize,
              stroke: _kRingStroke,
              color: ink,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SavedCheckSwap(
                    checked: reached,
                    size: AppIconSize.account,
                    ink: ink,
                    child: GoalGlyph(
                      goal: goal,
                      size: AppIconSize.account,
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    '$percent%',
                    // Inside a fixed ring.
                    textScaler: MediaQuery.textScalerOf(
                      context,
                    ).clamp(maxScaleFactor: 1.3),
                    style: AppType.body.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Spacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: hidden
                ? MoneyLabel(hiddenMoney(), maxLines: 1, style: hero)
                : RollingAmount(value: saved, digitsStyle: hero),
          ),
          const SizedBox(height: Spacing.xs),
          MoneyLabel(line, textAlign: TextAlign.center, style: caption),
          const SizedBox(height: Spacing.lg),
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(
              children: [
                Expanded(
                  child: TonalPillButton(
                    key: const Key('goal-add-money'),
                    icon: AppIcons.add,
                    label: 'Add money',
                    onPressed: () => move(takeOut: false),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: TonalPillButton(
                    key: const Key('goal-take-out'),
                    icon: AppIcons.minus,
                    label: 'Take out',
                    neutral: true,
                    // Nothing saved, nothing to take.
                    onPressed: saved <= 0 ? null : () => move(takeOut: true),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Dec 14", with the year once it is not this one.
  String _day(DateTime d, DateTime today) {
    final sameYear = appIsBs && bs.isSupported(d) && bs.isSupported(today)
        ? bs.adToBs(d).year == bs.adToBs(today).year
        : d.year == today.year;
    return sameYear ? appDayShort(d) : appDayStr(d);
  }

  /// Money in or out. Swiping it away removes it, with Undo.
  Widget _moveRow(
    ExpenseStore store,
    AppColors colors,
    GoalMove move,
    DateTime today,
  ) {
    final out = move.amount < 0;
    final tint = out ? colors.textSecondary : colors.income;
    final amount = moneyOrHidden(move.amount.abs(), store.hideBalance);
    return SwipeToDelete(
      onDelete: () => deleteGoalMoveWithUndo(
        ScaffoldMessenger.of(context),
        store,
        move,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: MergeSemantics(
          child: Row(
            children: [
              AppIconTile(
                style: AppIconTiles.medium,
                tint: tint,
                alwaysFilled: true,
                child: AppIcon(
                  out ? AppIcons.minus : AppIcons.add,
                  size: AppIconSize.row,
                  color: tint,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      move.note.isNotEmpty
                          ? move.note
                          : out
                          ? 'Taken out'
                          : 'Added',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      _day(move.dateTime, today),
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.md),
              // Capped as the list row's amount; large figures shrink.
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: DesignTokens.listAmountMax,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: MoneyLabel(
                    '${out ? '\u2212' : '+'}$amount',
                    maxLines: 1,
                    style: AppType.amount.copyWith(
                      color: out ? colors.textPrimary : colors.income,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
