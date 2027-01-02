import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../analytics.dart';
import '../app_dates.dart';
import '../calendar/period.dart';
import '../format.dart';
import '../home_glance.dart';
import '../home_layout.dart';
import '../plan_math.dart';
import '../review_math.dart';
import '../startup_timing.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/calendar_dialog.dart';
import '../widgets/half_ring.dart';
import '../widgets/account_picker_menu.dart';
import '../widgets/balance_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_screen.dart';
import '../widgets/category_tile.dart';
import '../widgets/budget_row.dart';
import '../widgets/card_stack.dart';
import '../widgets/glance_card.dart';
import '../widgets/safe_to_spend_card.dart';
import '../widgets/delete.dart';
import '../widgets/hold_to_peek.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/money_text.dart';
import '../widgets/rolling_amount.dart';
import '../widgets/entry_actions.dart';
import '../widgets/event_thread_card.dart';
import '../widgets/home_more_menu.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/profile_avatar.dart';
import '../widgets/review_sections.dart';
import '../widgets/spend_comparison.dart';
import '../widgets/stack_sheet.dart';
import '../widgets/stat_strip.dart';
import '../widgets/titled_card.dart';
import '../widgets/update_action.dart';
import '../updates/update_controller.dart';
import '../sync/sms_scan.dart';
import 'edit_home_screen.dart';
import 'plan_screen.dart';
import '../widgets/money_label.dart';

/// Dashboard: month totals, category distribution, budgets, recent entries.
/// Lets the shell page the Home month from anywhere (keyboard shortcuts).
class HomeMonthRequest extends ChangeNotifier {
  int _tick = 0;
  int get tick => _tick;
  int _direction = 1;
  int get direction => _direction;

  void page(int delta) {
    _direction = delta;
    _tick++;
    notifyListeners();
  }
}

class HomeScreen extends StatefulWidget {
  final VoidCallback onAdd;
  final Future<String> Function()? onSync;

  /// Opens the QR cards page from the more menu.
  final VoidCallback? onOpenQrCards;

  /// Opens Settings from the profile header.
  final VoidCallback? onOpenSettings;

  /// Opens the Link-to-PC flow from the overflow menu.
  final VoidCallback? onLinkToPc;

  /// Switches the shell to History.
  final VoidCallback? onSeeAll;

  /// Opens History filtered to one day (the rhythm strip).
  final ValueChanged<DateTime>? onOpenDay;

  /// Opens History on one type ('expense' or 'income') for the month from
  /// [start] up to [end] (the money bar's Spent and Income).
  final void Function(String type, DateTime start, DateTime end)? onOpenMonth;

  /// Opens the loans still owed to the owner (the money bar's Lent out).
  final VoidCallback? onOpenOwed;

  /// Opens Ledger, where every loan is (the To settle card).
  final VoidCallback? onOpenLedger;

  /// Shell-driven month paging (keyboard shortcuts).
  final HomeMonthRequest? monthRequest;

  /// Opens the review of the month starting on [monthStart].
  final void Function(String account, DateTime monthStart)? onOpenReview;

  /// The clock behind the review card; defaults to now.
  final DateTime Function()? now;

  const HomeScreen({
    super.key,
    required this.onAdd,
    this.onSync,
    this.onOpenQrCards,
    this.onOpenSettings,
    this.onLinkToPc,
    this.onSeeAll,
    this.onOpenDay,
    this.onOpenMonth,
    this.onOpenOwed,
    this.onOpenLedger,
    this.monthRequest,
    this.onOpenReview,
    this.now,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// One slice of the month's spending: a category, or the grouped tail.
class _Slice {
  final String id;
  final String name;
  final IconData icon;
  final Color color;
  final double value;

  /// The real category, so the glyph can honour a stored emoji. Null for the
  /// grouped "Others" tail.
  final Category? category;

  const _Slice({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.value,
    this.category,
  });
}

/// Tests: let Home's once-per-process entrance play again.
@visibleForTesting
void resetHomeEntranceForTest() => _HomeScreenState._entrancePlayed = false;

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  DateTime _month = appCalendar.periodOf(DateTime.now()).start;
  String? _spotlightId;
  String? _calendarId;
  double _monthDirection = 1;
  int _monthTick = 0;

  /// Events start collapsed on Home; each card reports its header taps here.
  final Set<String> _expandedEvents = <String>{};

  void _toggleEvent(String id) => setState(
    () => _expandedEvents.contains(id)
        ? _expandedEvents.remove(id)
        : _expandedEvents.add(id),
  );

  /// Single source of truth for the shared collapsing top bar.
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _monthTick = widget.monthRequest?.tick ?? 0;
    widget.monthRequest?.addListener(_onMonthRequest);
  }

  // Sections fade and rise in sequence the first time Home builds in this
  // process, then never again. Skipped under reduced motion.
  static const int _entranceSteps = 6;
  static final Duration _entranceStagger = Duration(
    milliseconds: DesignTokens.motionStaggerStep.round(),
  );
  static final Duration _entranceEach = Duration(
    milliseconds: DesignTokens.motionStaggerDuration.round(),
  );
  static bool _entrancePlayed = false;
  AnimationController? _entrance;
  bool _entranceChecked = false;

  void _maybeStartEntrance(BuildContext context) {
    if (_entranceChecked) return;
    _entranceChecked = true;
    if (_entrancePlayed) return;
    _entrancePlayed = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _entrance = AnimationController(
      vsync: this,
      duration: _entranceEach + _entranceStagger * (_entranceSteps - 1),
    )..forward().whenComplete(_dropEntrance);
  }

  /// Once the stagger has played, later builds get the plain sections.
  void _dropEntrance() {
    final c = _entrance;
    if (c == null) return;
    _entrance = null;
    if (!mounted) {
      c.dispose();
      return;
    }
    setState(() {});
    // Dispose after the rebuild has detached the transitions.
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  /// Wraps section [step] of the entrance (capped at the sixth step).
  Widget _enter(int step, Widget child) {
    final c = _entrance;
    if (c == null) return child;
    final total = c.duration!.inMicroseconds;
    final begin =
        _entranceStagger.inMicroseconds * step.clamp(0, _entranceSteps - 1);
    final t = c.drive(
      CurveTween(
        curve: Interval(
          begin / total,
          (begin + _entranceEach.inMicroseconds) / total,
          curve: Curves.easeOutCubic,
        ),
      ),
    );
    return FadeTransition(
      opacity: t,
      child: AnimatedBuilder(
        animation: t,
        child: child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, DesignTokens.motionStaggerRise * (1 - t.value)),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _entrance?.dispose();
    widget.monthRequest?.removeListener(_onMonthRequest);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onMonthRequest() {
    final request = widget.monthRequest;
    if (request == null || !mounted || request.tick == _monthTick) return;
    _monthTick = request.tick;
    _pageMonth(request.direction);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    return LoadingGate(
      loading: !store.loaded,
      placeholder: (_) => const _HomeSkeleton(),
      builder: (context) => _buildLoaded(context, store),
    );
  }

  Widget _buildLoaded(BuildContext context, ExpenseStore store) {
    // Cold-start log: the first frame that shows the user's numbers.
    WidgetsBinding.instance.addPostFrameCallback((_) => startupReport('home'));
    _maybeStartEntrance(context);
    final colors = AppColors.of(context);
    final now = DateTime.now();
    // Switching AD/BS re-anchors the pager on today's period in that system.
    if (_calendarId != null && _calendarId != appCalendar.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _month = appCalendar.periodOf(DateTime.now()).start);
        }
      });
    }
    _calendarId = appCalendar.id;
    final fallback = appCalendar.isBs && !appCalendar.supports(_month);
    final cal = fallback ? const GregorianCalendarSystem() : appCalendar;
    final period = cal.periodOf(_month);
    final isCurrentMonth = period.contains(now);
    final hidden = store.hideBalance;
    final layout = store.homeLayout;
    // Home follows the store's active books. setCurrentLedger notifies, so
    // switching accounts rebuilds the balance, categories and recent list.
    final scoped = store.ledgerTransactions;
    final analytics = computeMonthlyAnalytics(
      scoped,
      _month,
      periodStart: period.start,
      periodEnd: period.end,
    );
    final spend = analytics.spend;
    final income = analytics.income;
    final balance = income - spend;
    final byCat = analytics.byCategory;
    // Month-to-date insight for the currently selected account scope. The
    // comparison is deliberately independent of the paged month: it always
    // describes "this time last month" and is hidden for past months.
    final comparison = isCurrentMonth
        ? monthToDateComparison(scoped, now)
        : null;

    // Largest categories first, with the tail grouped so the bar and the
    // rows stay readable no matter how many categories exist.
    final sorted = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(6).toList();
    final others = sorted.skip(6).fold(0.0, (sum, e) => sum + e.value);
    final slices = <_Slice>[
      for (final e in top)
        _Slice(
          id: e.key,
          name: store.categoryOf(e.key).name,
          icon: renderIcon(store.categoryOf(e.key).iconData),
          color: store.categoryOf(e.key).colorValue,
          value: e.value,
          category: store.categoryOf(e.key),
        ),
      if (others > 0)
        _Slice(
          id: '__others__',
          name: 'Others',
          icon: AppIcons.moreHorizontal,
          color: colors.textSecondary,
          value: others,
        ),
    ];
    // No category is selected until the user taps a row or a bar segment.
    final _Slice? spotlight = slices.isEmpty || _spotlightId == null
        ? null
        : slices.firstWhere(
            (s) => s.id == _spotlightId,
            orElse: () => slices.first,
          );

    // This month's event activity: each event's entries collected under
    // one collapsible branch (transactions are newest-first globally, so
    // groups appear newest-event first).
    final monthEvents = <Project, List<Txn>>{};
    for (final t in scoped) {
      if (t.projectId.isEmpty) continue;
      final d = t.dateTime;
      // Use the active calendar's period, not raw Gregorian month fields:
      // in BS mode _month is the BS period's start, not a Gregorian month.
      if (!period.contains(d)) continue;
      final p = store.projectOf(t.projectId);
      if (p.id.isEmpty) continue;
      (monthEvents[p] ??= []).add(t);
    }

    final budgets = store.categories
        .where((c) => store.budgetFor(c.id) > 0)
        .toList(growable: false);
    // Event-tagged entries live in the Events branches, so Recent shows
    // only untagged activity.
    final recent = scoped
        .where((t) => t.projectId.isEmpty)
        .take(5)
        .toList(growable: false);

    final safe = isCurrentMonth ? _safeToSpend(store, now) : null;
    final glances = _glances(store, colors, period, now, safe, scoped);
    // The small cards that share one place, in the order of Edit home.
    final deck = <StackedCard>[
      for (final s in layout)
        if (s.stacked)
          if (glances[s.section] case final data?)
            (id: s.section.id, title: s.section.title, data: data),
    ];
    final stacked = {if (deck.length > 1) for (final c in deck) c.id};

    return LayoutBuilder(
      builder: (context, constraints) {
        // Local 20dp phone margin, centred and capped at 880dp. Computed
        // from the body's width (not the window) so the NavigationRail
        // does not shift the column on desktop.
        final hPad = math.max(
          Spacing.screen,
          (constraints.maxWidth - kPageMaxWidth) / 2,
        );

        final slivers = <Widget>[
          if (fallback)
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: Spacing.sm),
                  child: Text(
                    'Outside the BS table — showing Gregorian dates here.',
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ];
        void gap(double height) {
          if (height <= 0) return;
          slivers.add(SliverToBoxAdapter(child: SizedBox(height: height)));
        }

        var entranceStep = 0;
        void cardSection(Widget child) {
          slivers.add(
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              sliver: SliverToBoxAdapter(
                // On its own layer: a scroll moves the card, not redraws it.
                child: _enter(entranceStep++, RepaintBoundary(child: child)),
              ),
            ),
          );
        }

        // A ledger with no entries at all (not just none this month) shows
        // the money header and one first-use card; every section that would
        // only draw its own empty waits for the first entry.
        final firstUse = scoped.isEmpty;
        var firstSection = true;
        // The finished month's review sits under the money bar, for the first
        // days of a month, until it is put away.
        final review = isCurrentMonth ? _reviewDue(store, scoped) : null;
        final reviewAfter =
            [HomeSection.stats, HomeSection.balance].where(
              (s) => layout.any((e) => e.visible && e.section == s),
            ).firstOrNull;
        // Cards stand on one even gap; the bar already leaves its own above
        // the first.
        void nextCard() {
          if (!firstSection) gap(Spacing.md);
          firstSection = false;
        }

        void reviewCard() {
          nextCard();
          cardSection(
            ReviewCard(
              key: const Key('home-review-card'),
              data: review!,
              hidden: hidden,
              onTap: () => widget.onOpenReview?.call(
                review.account,
                review.month.start,
              ),
              onDismiss: () => store.dismissReview(isoDay(review.month.start)),
            ),
          );
        }

        if (review != null && reviewAfter == null) reviewCard();
        var stackShown = false;
        var moneyShown = false;
        final shown = [for (final s in layout) if (s.visible) s.section];
        final joined =
            (shown.indexOf(HomeSection.balance) -
                        shown.indexOf(HomeSection.stats))
                    .abs() ==
                1 &&
            shown.contains(HomeSection.balance) &&
            shown.contains(HomeSection.stats);
        final strip = _stats(
          colors,
          spend: spend,
          income: income,
          lent: store.pendingLoansTotal,
          masked: hidden,
          start: period.start,
          end: period.end,
          onHero: joined,
        );
        for (final setting in layout) {
          if (!setting.visible) continue;
          final section = setting.section;
          if (firstUse &&
              section != HomeSection.balance &&
              section != HomeSection.stats) {
            continue;
          }
          // Content-driven sections disappear cleanly when empty.
          if (section == HomeSection.budgets && budgets.isEmpty) continue;
          if (section == HomeSection.events && monthEvents.isEmpty) continue;
          // What is safe to spend is only about the current month.
          if (section == HomeSection.safeToSpend && !isCurrentMonth) continue;
          final glance = glances[section];
          if (section.stacks &&
              section != HomeSection.safeToSpend &&
              glance == null) {
            continue;
          }
          final inStack = stacked.contains(section.id);
          if (inStack && stackShown) continue;

          final money =
              section == HomeSection.balance || section == HomeSection.stats;
          // The money bar is a panel of the balance card when the two stand
          // together, whichever comes first.
          if (money && joined) {
            if (moneyShown) continue;
            moneyShown = true;
          }
          nextCard();

          if (inStack) {
            stackShown = true;
            cardSection(
              CardStack(
                key: const Key('home-stack'),
                cards: deck,
                onEdit: (id) =>
                    showStackSheet(context, selected: homeSectionFromId(id)),
              ),
            );
            continue;
          }
          switch (section) {
            case HomeSection.balance:
            case HomeSection.stats:
              cardSection(
                section == HomeSection.stats && !joined
                    ? strip
                    : _balanceHero(
                        store,
                        colors,
                        balance,
                        comparison,
                        panel: joined ? strip : null,
                      ),
              );
              break;
            case HomeSection.safeToSpend:
              cardSection(
                SafeToSpendCard(
                  key: const Key('home-safe-card'),
                  data: safe!,
                  hidden: hidden,
                  onTap: () => _openPlan(PlanSegment.budgets),
                  onAddBudget: store.allAccounts
                      ? null
                      : () => addBudget(context, store),
                ),
              );
              break;
            case HomeSection.categories:
              cardSection(
                _categoriesCard(
                  context,
                  colors,
                  slices: slices,
                  spotlight: spotlight,
                  spend: spend,
                  ring: store.homeRing,
                                  ),
              );
              break;
            case HomeSection.budgets:
              cardSection(
                TitledCard(
                  title: 'Budgets',
                  onSeeAll: () => _openPlan(PlanSegment.budgets),
                  children: [
                    for (final (i, c) in budgets.indexed) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: Spacing.cardInset,
                          endIndent: Spacing.cardInset,
                          color: colors.hairline,
                        ),
                      BudgetRow(
                        category: c,
                        budget: store.budgetFor(c.id),
                        used: byCat[c.id] ?? 0,
                        masked: hidden,
                        inset: Spacing.cardInset,
                      ),
                    ],
                  ],
                ),
              );
              break;
            case HomeSection.events:
              cardSection(
                TitledCard(
                  title: 'Events',
                  bottom: Spacing.sm,
                  children: [
                    const SizedBox(height: Spacing.sm - 2),
                    for (final e in monthEvents.entries)
                      EventThreadCard(
                        key: ValueKey('home-${e.key.id}'),
                        store: store,
                        project: e.key,
                        txns: e.value,
                        expanded: _expandedEvents.contains(e.key.id),
                        onToggle: () => _toggleEvent(e.key.id),
                        bare: true,
                      ),
                  ],
                ),
              );
              break;
            case HomeSection.recent:
              cardSection(
                recent.isEmpty
                    ? _blankRing(
                        colors,
                        title: 'No entries yet',
                        message: 'Your latest spending shows here.',
                      )
                    : TitledCard(
                        title: 'Recent',
                        onSeeAll: widget.onSeeAll,
                        bottom: Spacing.sm,
                        children: [
                          const SizedBox(height: Spacing.sm - 2),
                          for (final txn in recent)
                            _recentRow(context, colors, store, txn),
                        ],
                      ),
              );
              break;
            case HomeSection.todayRing:
            case HomeSection.rhythm:
            case HomeSection.forecast:
            case HomeSection.comingUp:
            case HomeSection.goals:
            case HomeSection.toSettle:
            case HomeSection.calendar:
              cardSection(
                GlanceCard(
                  key: Key('home-${_glanceKeys[section]}-card'),
                  title: section.title,
                  data: glance!,
                ),
              );
              break;
          }
          if (review != null && (joined && money || section == reviewAfter)) {
            reviewCard();
          }
        }

        if (firstUse) {
          nextCard();
          cardSection(
            _blankRing(
              colors,
              key: const Key('home-first-use'),
              title: 'No entries yet',
              message: 'Your month fills in as you add.',
            ),
          );
        }

        return AppScreen(
          controller: _scrollCtrl,
          title: Semantics(
            button: true,
            label: 'Choose month. Swipe left or right to browse months.',
            child: GestureDetector(
              key: const Key('home-month-title'),
              // Only the text itself receives taps; the empty right side
              // is inert.
              behavior: HitTestBehavior.deferToChild,
              onTap: _pickMonth,
              onHorizontalDragStart: _onMonthDragStart,
              onHorizontalDragUpdate: _onMonthDragUpdate,
              onHorizontalDragEnd: _onMonthDragEnd,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Sizes.minTap),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: _animatedMonthTitle(colors)),
                    const SizedBox(width: Spacing.xs),
                    Icon(
                      AppIcons.chevronDown,
                      size: DesignTokens.homeTitleChevron,
                      color: colors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          header: _accountRow(store, colors),
          smallTitle: true,
          // The 3 dots give way to the avatar as the page scrolls. It opens
          // the same menu, so every tab's scrolled bar ends on it.
          trailing: AccountPickerButton(
            store: store,
            semanticKey: const Key('home-account-switch'),
            keyed: true,
          ),
          restEnd: _moreMenu(buttonKey: const Key('home-more')),
          scrolledEnd: _moreMenu(
            buttonKey: const Key('home-more-avatar'),
            avatarStore: store,
          ),
          slivers: slivers,
          onRefresh: _doSync,
        );
      },
    );
  }

  (Object, int, String)? _safeKey;
  SafeToSpend? _safe;

  /// Reckoned again only when the data, the day or the calendar changes.
  SafeToSpend _safeToSpend(ExpenseStore store, DateTime now) {
    final key = (store, store.revision, '${isoDay(now)} ${appCalendar.id}');
    if (key != _safeKey) {
      _safeKey = key;
      _safe = safeToSpendFor(store, now);
    }
    return _safe!;
  }

  static const _glanceKeys = {
    HomeSection.todayRing: 'today',
    HomeSection.rhythm: 'rhythm',
    HomeSection.forecast: 'forecast',
    HomeSection.comingUp: 'coming',
    HomeSection.goals: 'goals',
    HomeSection.toSettle: 'settle',
    HomeSection.calendar: 'calendar',
  };

  Object? _glanceKey;
  final Map<HomeSection, GlanceData?> _glanceData = {};
  MonthDays? _monthDays;

  /// The small cards that are switched on, each reckoned once and again only
  /// when the data, the day, the month or the look changes. A card that is off
  /// costs nothing.
  Map<HomeSection, GlanceData?> _glances(
    ExpenseStore store,
    AppColors colors,
    Period period,
    DateTime now,
    SafeToSpend? safe,
    List<Txn> scoped,
  ) {
    final key = (
      store,
      store.revision,
      '${isoDay(now)} ${appCalendar.id} ${isoDay(period.start)}',
      store.hideBalance,
      displaySymbol(),
      colors,
    );
    if (key != _glanceKey) {
      _glanceKey = key;
      _glanceData.clear();
      _monthDays = null;
    }
    final on = [
      for (final s in store.homeLayout)
        if (s.visible && s.section.stacks) s.section,
    ];
    // Safe to spend has a card of its own; its small shape is for the stack.
    if (!homeStackOf(store.homeLayout).contains(HomeSection.safeToSpend)) {
      on.remove(HomeSection.safeToSpend);
    }
    if (on.isEmpty) return const {};
    final glance = HomeGlance(
      store: store,
      colors: colors,
      period: period,
      now: now,
      days: _monthDays ??= MonthDays.of(scoped, period, now),
      safe: safe,
    );
    return {
      for (final section in on)
        section: _glanceData.putIfAbsent(
          section,
          () => switch (section) {
            HomeSection.safeToSpend => glance.safeToSpend(
              onTap: () => _openPlan(PlanSegment.budgets),
            ),
            HomeSection.todayRing => glance.today(),
            HomeSection.rhythm => glance.rhythm(
              onOpenDay: (day) => widget.onOpenDay?.call(day),
            ),
            HomeSection.forecast => glance.forecast(),
            HomeSection.comingUp => glance.comingUp(
              onTap: () => _openPlan(PlanSegment.bills),
            ),
            HomeSection.goals => glance.goals(
              onTap: () => _openPlan(PlanSegment.goals),
            ),
            HomeSection.toSettle => glance.toSettle(
              onTap: () => widget.onOpenLedger?.call(),
            ),
            HomeSection.calendar => glance.calendar(
              onOpenDay: (day) => widget.onOpenDay?.call(day),
            ),
            _ => null,
          },
        ),
    };
  }

  (Object, int, String)? _reviewKey;
  ReviewData? _review;

  /// The finished month to offer, while the card is due and not put away.
  ReviewData? _reviewDue(ExpenseStore store, List<Txn> scoped) {
    final today = widget.now?.call() ?? DateTime.now();
    if (!reviewCardDue(today, planPeriod(today))) return null;
    final month = finishedMonth(today);
    if (store.reviewDismissed == isoDay(month.start)) return null;
    final account = reviewAccount(store);
    final key = (store, store.revision, '$account ${isoDay(month.start)}');
    if (key != _reviewKey) {
      _reviewKey = key;
      _review = scoped.any((t) => month.contains(t.dateTime))
          ? ReviewData.of(store, month, account)
          : null;
    }
    return _review;
  }

  void _openPlan(PlanSegment segment) =>
      Navigator.of(context).push(PlanScreen.route(segment: segment));

  void _openEditHome() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const EditHomeScreen()));
  }

  /// Whether the hide-amounts eye is on. Read where a figure is drawn; the
  /// screen watches the store, so a toggle rebuilds every section.
  bool get _hideAmounts => context.read<ExpenseStore>().hideBalance;

  /// The header at rest: [avatar] [greeting over the name]. The bar keeps the
  /// account switch and the 3 dots beside it. The greeting never
  /// carries an account suffix: the glyph is the account indicator.
  Widget _accountRow(ExpenseStore store, AppColors colors) {
    final name = store.userName.trim();
    return ValueListenableBuilder(
      valueListenable: appUpdates.state,
      builder: (context, update, child) => Padding(
        // Room for the actions of the bar.
        padding: EdgeInsets.only(
          right:
              TopBarTokens.horizontalPadding +
              TopBarTokens.homeActionsWidth(
                withUpdate: UpdateAction.shownFor(update),
              ),
        ),
        child: child,
      ),
      child: SizedBox(
        height: TopBarTokens.headerHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            button: true,
            label: 'Open settings',
            child: InkWell(
              key: const Key('home-profile'),
              onTap: widget.onOpenSettings,
              borderRadius: AppShape.of(context).cornerRadius(Radii.icon),
              child: SizedBox(
                height: TopBarTokens.headerHeight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AccountAvatarButton(store: store),
                    const SizedBox(width: DesignTokens.homeGap),
                    Flexible(
                      // Large accessibility fonts must never grow this row:
                      // the header stays exactly 48dp on every tab.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              homeGreeting('', DateTime.now()),
                              maxLines: 1,
                              style: AppType.label.copyWith(
                                fontSize: DesignTokens.homeGreetingSize,
                                color: colors.textSecondary,
                              ),
                            ),
                            Text(
                              name.isEmpty ? 'Set your name' : name,
                              maxLines: 1,
                              style: AppType.value.copyWith(
                                fontSize: DesignTokens.homeNameSize,
                                height: 20 / 16,
                                color: colors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A card with nothing in it yet and the way to start.
  Widget _blankRing(
    AppColors colors, {
    Key? key,
    required String title,
    required String message,
  }) => BlankCard(
    key: key,
    picture: const HalfRingGhost(),
    title: title,
    message: message,
    actionLabel: 'Add transaction',
    onAction: widget.onAdd,
  );

  Widget _moreMenu({
    Key? buttonKey,
    double height = TopBarTokens.actionTap,
    ExpenseStore? avatarStore,
  }) {
    return HomeMoreMenu(
      buttonKey: buttonKey,
      avatarStore: avatarStore,
      height: height,
      toCheck: context.read<ExpenseStore>().smsToCheck,
      onEditHome: _openEditHome,
      onPlan: () => _openPlan(PlanSegment.budgets),
      onQrCards: () => widget.onOpenQrCards?.call(),
      onScanMessages: () => scanSmsNow(context, context.read<ExpenseStore>()),
      onLinkToPc: widget.onLinkToPc ?? () {},
      onSettings: () => widget.onOpenSettings?.call(),
    );
  }

  /// Direction-aware month paging. The outgoing label leaves on the side
  /// opposite to where the incoming one enters, so the date reads as one
  /// surface sliding across instead of two independent fades. Eased in and
  /// out over the slow motion token, and fully off for reduced-motion users.
  Widget _animatedMonthTitle(AppColors colors) {
    final monthKey = ValueKey('month-${appCalendar.periodOf(_month).index}');
    final direction = _monthDirection;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.slow),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previousChildren, ?currentChild],
      ),
      transitionBuilder: (child, animation) {
        // AnimatedSwitcher drives the outgoing child with a reversed
        // animation (1 -> 0). Both tweens therefore end at the resting
        // value: the incoming child starts offset and settles, the outgoing
        // child starts at rest and leaves on the opposite side.
        final incoming = child.key == monthKey;
        final slide = Tween<Offset>(
          begin: Offset((incoming ? direction : -direction) * 0.4, 0),
          end: Offset.zero,
        ).animate(animation);
        final scale = Tween<double>(begin: 0.98, end: 1).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: slide,
            child: ScaleTransition(scale: scale, child: child),
          ),
        );
      },
      child: Container(key: monthKey, child: _monthTitle(colors)),
    );
  }

  /// Slide + fade keyed content in the direction of the last month change,
  /// matching [_animatedMonthTitle].
  Widget _monthSwitcher({required Key key, required Widget child}) {
    final direction = _monthDirection;
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.slow),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previousChildren, ?currentChild],
      ),
      transitionBuilder: (c, animation) {
        final incoming = c.key == key;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset((incoming ? direction : -direction) * 0.25, 0),
              end: Offset.zero,
            ).animate(animation),
            child: c,
          ),
        );
      },
      child: KeyedSubtree(key: key, child: child),
    );
  }

  Widget _monthTitle(AppColors colors) {
    final label = monthStr(_month);
    final split = label.lastIndexOf(' ');
    // No explicit size/weight here: the shared bar owns the title typography.
    if (split <= 0) {
      return Text(
        label,
        key: const Key('home-month-label'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: label.substring(0, split)),
          TextSpan(
            text: label.substring(split),
            style: TextStyle(color: colors.textSecondary),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      key: const Key('home-month-label'),
    );
  }

  /// The deep card: the month's balance, how it compares, and the money bar.
  Widget _balanceHero(
    ExpenseStore store,
    AppColors colors,
    double balance,
    SpendComparison? comparison, {
    Widget? panel,
  }) {
    final hidden = store.hideBalance;
    // Direction is carried by colour alone: red when more went out than came
    // in, green when more came in. No minus sign, and no hint while hidden.
    final figure = AppType.balance.copyWith(
      color: hidden || balance == 0
          ? colors.heroInk
          : balance < 0
          ? colors.heroSpent
          : colors.heroIncome,
    );
    const top = Spacing.screen - 2;
    const inset = EdgeInsets.fromLTRB(
      Spacing.screen - Spacing.sm,
      top,
      Spacing.screen - Spacing.sm,
      0,
    );
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Spacing.sm,
        0,
        Spacing.sm,
        Spacing.sm,
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: inset,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 24),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        heightFactor: 1,
                        child: Text(
                          'Balance',
                          style: AppType.label.copyWith(color: colors.heroMute),
                        ),
                      ),
                    ),
                    // The amount travels with the month title: same
                    // direction, same timing, so a swipe reads as one surface
                    // moving.
                    _monthSwitcher(
                      key: ValueKey('balance-${_month.year}-${_month.month}'),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: symbolOverhang(
                              displaySymbol(),
                              figure.fontSize!,
                            ),
                          ),
                          child: hidden
                              ? MoneyLabel(
                                  hiddenMoney(),
                                  maxLines: 1,
                                  style: figure,
                                )
                              : RollingAmount(
                                  value: balance.abs(),
                                  digitsStyle: figure,
                                  // Colour alone carries the sign on screen;
                                  // say it.
                                  semanticsLabel:
                                      'Balance ${balance < 0 ? 'minus ' : ''}'
                                      '${money(balance.abs())}',
                                ),
                        ),
                      ),
                    ),
                    if (comparison != null)
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 24),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          heightFactor: 1,
                          child: SpendComparisonLine(
                            key: const Key('home-spend-comparison'),
                            comparison: comparison,
                            hidden: hidden,
                            onHero: true,
                          ),
                        ),
                      ),
                    SizedBox(height: panel == null ? Spacing.md : 14),
                  ],
                ),
              ),
              if (panel != null) HeroPanel(child: panel),
            ],
          ),
          Positioned(
            // Its 48dp target is centred on the 24dp label line.
            top: top + (24 - DesignTokens.homeSectionsEyeTap) / 2,
            right: 0,
            child: _balanceEye(colors, store: store, hidden: hidden),
          ),
        ],
      ),
    );
  }

  /// Plain icon-only toggle at the end of the label line; no tinted tile.
  Widget _balanceEye(
    AppColors colors, {
    required ExpenseStore store,
    required bool hidden,
  }) {
    final tooltip = hidden ? 'Show balance' : 'Hide balance';
    return HoldToPeek(
      store: store,
      child: Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: InkResponse(
          key: const Key('home-balance-eye'),
          radius: DesignTokens.homeSectionsEyeTap / 2,
          onTap: () {
            Haptics.selection();
            store.setHideBalance(!hidden);
          },
          child: SizedBox(
            width: DesignTokens.homeSectionsEyeTap,
            height: DesignTokens.homeSectionsEyeTap,
            child: Icon(
              // The eye says how it is now: open while amounts show.
              hidden ? AppIcons.hidden : AppIcons.visible,
              size: DesignTokens.homeSectionsEyeIcon,
              color: colors.heroMute,
            ),
          ),
        ),
      ),
    ),
    );
  }

  /// Three equal columns: Spent, Income, Lent out. A card of its own, or the
  /// panel in the balance card.
  Widget _stats(
    AppColors colors, {
    required double spend,
    required double income,
    required double lent,
    required bool masked,
    required DateTime start,
    required DateTime end,
    required bool onHero,
  }) {
    final month = widget.onOpenMonth;
    VoidCallback? open(String type) =>
        month == null ? null : () => month(type, start, end);
    final items = [
        StatItem(
          'Spent',
          spend,
          onHero ? colors.heroSpent : colors.barSpent,
          onTap: open('expense'),
          hint: 'opens History',
        ),
        StatItem(
          'Income',
          income,
          onHero ? colors.heroIncome : colors.barIncome,
          onTap: open('income'),
          hint: 'opens History',
        ),
        StatItem(
          'Lent out',
          lent,
          onHero ? colors.heroInk : colors.barInk,
          onTap: widget.onOpenOwed,
          hint: 'opens Ledger',
        ),
      ];
    return onHero
        ? StatStrip.onHero(items: items, masked: masked)
        : StatStrip(items: items, masked: masked);
  }

  Widget _categoriesCard(
    BuildContext context,
    AppColors colors, {
    required List<_Slice> slices,
    required _Slice? spotlight,
    required double spend,
    required bool ring,
  }) {
    if (slices.isEmpty) {
      return const BlankCard(
        picture: HalfRingGhost(),
        title: 'No spending yet',
        message: 'Your spending by category shows here.',
      );
    }

    final selectedId = spotlight?.id;
    return TitledCard(
      title: 'By category',
      bottom: Spacing.sm,
      children: [
        Padding(
          padding: ring
              ? const EdgeInsets.fromLTRB(
                  Spacing.sm,
                  Spacing.lg,
                  Spacing.sm,
                  Spacing.md,
                )
              : const EdgeInsets.fromLTRB(
                  Spacing.cardInset,
                  Spacing.lg,
                  Spacing.cardInset,
                  Spacing.sm,
                ),
          child: ring
              ? _categoryRing(
                  colors,
                  slices: slices,
                  spend: spend,
                  selected: spotlight,
                )
              : _categoryBar(
                  colors,
                  slices: slices,
                  spend: spend,
                  selectedId: selectedId,
                ),
        ),
        for (final slice in slices)
          _categoryRow(
            context,
            colors,
            slice,
            spend: spend,
            selected: slice.id == selectedId,
          ),
      ],
    );
  }

  Widget _sliceTile(_Slice slice) {
    final category = slice.category;
    if (category != null) return CategoryTile(category: category);
    return AppIconTile(
      style: AppIconTiles.medium,
      tint: slice.color,
      alwaysFilled: true,
      child: AppIcon(
        slice.icon,
        size: AppIconSize.nav,
        color: glyphColorOnTile(
          slice.color,
          AppIconTile.fillOf(
            context,
            style: AppIconTiles.medium,
            tint: slice.color,
            alwaysFilled: true,
          ),
          Theme.of(context).brightness,
        ),
      ),
    );
  }

  /// The Insights half ring over the same slices as the rows.
  Widget _categoryRing(
    AppColors colors, {
    required List<_Slice> slices,
    required double spend,
    required _Slice? selected,
  }) {
    return HalfRing(
      slices: [
        for (final s in slices)
          HalfRingSlice(id: s.id, value: s.value, color: s.color),
      ],
      selected: selected?.id,
      // The ring gives its own selection haptic.
      onSelect: (id) => setState(() => _spotlightId = id),
      card: colors.card,
      center: HalfRingCentre(
        selected: selected?.id,
        title: selected?.name ?? 'Spent',
        value: selected?.value ?? spend,
        // The month is the screen's own title.
        caption: selected == null
            ? ''
            : '${_percent(selected.value, spend)} of spending',
        hidden: _hideAmounts,
      ),
    );
  }

  /// Proportional, tappable segment bar. With no selection every segment is
  /// fully vibrant; a selection dims the rest while the active one stays full.
  Widget _categoryBar(
    AppColors colors, {
    required List<_Slice> slices,
    required double spend,
    required String? selectedId,
  }) {
    if (spend <= 0) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = DesignTokens.homeSectionsCategoryBarGap;
        final minWidth = DesignTokens.homeSectionsCategoryBarMinWidth;
        final barHeight = DesignTokens.homeSectionsCategoryBarHeight;
        final count = slices.length;
        final available = math.max(
          0.0,
          constraints.maxWidth - gap * (count - 1),
        );
        final widths = _segmentWidths(slices, spend, available, minWidth);

        // Decorative: the rows below carry the same choice as 48dp targets.
        return ExcludeSemantics(
          child: SizedBox(
            height: barHeight,
            child: Row(
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  SizedBox(
                    width: widths[i],
                    height: barHeight,
                    child: _barSegment(
                      colors,
                      slices[i],
                      selected: selectedId == slices[i].id,
                      overview: selectedId == null,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Share-proportional widths with a minimum segment floor; shrink only
  /// segments that have room above the floor so tiny categories stay visible.
  List<double> _segmentWidths(
    List<_Slice> slices,
    double spend,
    double available,
    double minWidth,
  ) {
    if (available <= 0) return List.filled(slices.length, 0);
    var widths = [
      for (final s in slices) math.max(minWidth, s.value / spend * available),
    ];
    var total = widths.fold<double>(0, (sum, w) => sum + w);
    if (total <= available) {
      if (total < available) {
        // Spread spare room proportionally so the bar fills its track.
        final spare = available - total;
        widths = [for (final w in widths) w + (w / total) * spare];
      }
      return widths;
    }
    final excess = total - available;
    final reducible = widths
        .where((w) => w > minWidth)
        .fold<double>(0, (sum, w) => sum + (w - minWidth));
    if (reducible <= 0) {
      return List.filled(slices.length, available / slices.length);
    }
    widths = [
      for (final w in widths)
        w - (w > minWidth ? (w - minWidth) / reducible * excess : 0),
    ];
    total = widths.fold<double>(0, (sum, w) => sum + w);
    if (total > available) {
      final scale = available / total;
      widths = [for (final w in widths) w * scale];
    }
    return widths;
  }

  Widget _barSegment(
    AppColors colors,
    _Slice slice, {
    required bool selected,
    required bool overview,
  }) {
    final dim = !overview && !selected;
    return Semantics(
      button: true,
      selected: selected,
      label: slice.name,
      child: GestureDetector(
        key: Key('home-cat-bar-${slice.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _setSpotlight(slice.id),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.base),
          curve: Motion.ease,
          decoration: BoxDecoration(
            color: slice.color.withValues(
              alpha: dim ? DesignTokens.homeSectionsCategoryDimAlpha : 1.0,
            ),
            borderRadius: BorderRadius.circular(
              DesignTokens.homeSectionsCategoryBarRadius,
            ),
          ),
        ),
      ),
    );
  }

  void _setSpotlight(String id) {
    Haptics.selection();
    // Tapping the active category again returns to the full overview.
    setState(() => _spotlightId = _spotlightId == id ? null : id);
  }

  Widget _categoryRow(
    BuildContext context,
    AppColors colors,
    _Slice slice, {
    required double spend,
    required bool selected,
  }) {
    // Every row is as high picked as not, so nothing below it moves.
    return PickedRow(
      picked: selected,
      child: InkWell(
        key: Key('home-cat-${slice.id}'),
        onTap: () => _setSpotlight(slice.id),
        onLongPress: () => _setSpotlight(slice.id),
        borderRadius: AppShape.of(context).innerRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: DesignTokens.homeSectionsCategoryRowHeight,
          ),
          child: Row(
            children: [
              _sliceTile(slice),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slice.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.value.copyWith(color: colors.textPrimary),
                    ),
                    Text(
                      _percent(slice.value, spend),
                      maxLines: 1,
                      style: AppType.label.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.md),
              // The amount stops growing at 1.1x text and shrinks past the
              // list rows' cap; the name takes the rest and ellipsizes, so
              // the row never overflows.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: listAmountMax(context)),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: MoneyLabel(
                      moneyOrHidden(slice.value, _hideAmounts),
                      maxLines: 1,
                      style: AppType.value.copyWith(
                        fontFeatures: AppType.tabular,
                        color: colors.textPrimary,
                      ),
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

  String _percent(double value, double total) {
    if (total <= 0) return '0%';
    final pct = value / total * 100;
    if (pct > 0 && pct < 1) return '<1%';
    return '${pct.round()}%';
  }

  Widget _recentRow(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
    Txn txn,
  ) {
    final c = store.categoryOf(txn.categoryId);
    final income = txn.type == 'income';
    return SwipeToDelete(
      key: ValueKey('home-recent-${txn.id}'),
      // The delete itself fires REJECT.
      onDelete: () => deleteWithUndo(context, store, txn),
      child: AppListRow(
        category: c,
        title: txn.note.isEmpty ? c.name : txn.note,
        // The day stands under the amount. The account is named only when
        // Home shows more than one.
        subtitle: [
          if (txn.note.isNotEmpty) c.name,
          paymentModeLabel(txn.mode),
          if (store.allAccounts) store.accountName(txn.effectiveAccountId),
        ].join(' · '),
        amount:
            '${income ? '+' : '\u2212'}'
            '${moneyOrHidden(txn.amount, store.hideBalance)}',
        amountColor: income ? colors.income : colors.expense,
        amountCaption: appDayNear(txn.dateTime, DateTime.now()),
        inset: Spacing.cardInset,
        onTap: () => showEntryActions(context, store, txn),
        // The same sheet; AppListRow plays the icon hop first.
        onLongPress: () => showEntryActions(context, store, txn),
      ),
    );
  }

  /// Distance-based month paging: a slow swipe works as well as a fling,
  /// and a short tap still reaches the calendar.
  double _monthDragDx = 0;
  bool _monthSwiped = false;

  void _onMonthDragStart(DragStartDetails details) {
    _monthDragDx = 0;
    _monthSwiped = false;
  }

  void _onMonthDragUpdate(DragUpdateDetails details) {
    if (_monthSwiped) return;
    _monthDragDx += details.delta.dx;
    if (_monthDragDx.abs() < 56) return;
    _monthSwiped = true;
    Haptics.selection();
    _pageMonth(_monthDragDx < 0 ? 1 : -1);
  }

  /// Move one calendar period; shared by drag and the `[` / `]` shortcuts.
  void _pageMonth(int delta) {
    setState(() {
      _monthDirection = delta > 0 ? 1 : -1;
      final cal = appCalendar.isBs && !appCalendar.supports(_month)
          ? const GregorianCalendarSystem()
          : appCalendar;
      final current = cal.periodOf(_month);
      _month = delta > 0
          ? cal.next(current).start
          : cal.previous(current).start;
    });
  }

  void _onMonthDragEnd(DragEndDetails details) {
    _monthDragDx = 0;
    _monthSwiped = false;
  }

  /// Tapping the month lists the months, to jump to one directly. AD or BS
  /// there is the whole app's calendar, so that a month can be compared in both.
  Future<void> _pickMonth() async {
    final store = context.read<ExpenseStore>();
    final today = DateUtils.dateOnly(DateTime.now());
    final isNow =
        appCalendar.supports(_month) &&
        appCalendar.periodOf(_month).contains(today);
    final picked = await showMonthPickerDialog(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      // This month stays this month in the other calendar.
      initialDate: isNow ? today : _month,
      label: 'Jump to month',
    );
    if (picked == null || !mounted) return;
    unawaited(store.setCalendarSystem(picked.bikram ? 'bs' : 'ad'));
    setState(() {
      // The month is chosen already: no jump to today's for the new calendar.
      _calendarId = appCalendar.id;
      _monthDirection = picked.day.isBefore(_month) ? -1 : 1;
      _month = picked.day;
    });
  }

  /// Pull-to-refresh anywhere on Home forces a sync cycle.
  Future<void> _doSync() async {
    final fn = widget.onSync;
    if (fn == null) return;
    final msg = await fn();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }
}

/// Home's loading placeholder: the same 20 dp edges and rhythm as the real
/// screen (header row, month title, balance card, By category, Recent).
class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Spacing.screen,
        top + AppSpacing.headerTop,
        Spacing.screen,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            height: AppSpacing.header,
            child: Row(
              children: [
                LoadingBlock(
                  width: DesignTokens.homeAvatar,
                  height: DesignTokens.homeAvatar,
                  radius: Radii.chip,
                ),
                SizedBox(width: DesignTokens.homeGap),
                LoadingBlock(width: 120, height: 14, radius: Radii.icon),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.headerToTitle),
          const LoadingTitle(width: 220),
          const LoadingBlock(height: 212, radius: Radii.cardLarge),
          const SizedBox(height: Spacing.md),
          const LoadingBlock(height: 320, radius: Radii.cardLarge),
        ],
      ),
    );
  }
}
