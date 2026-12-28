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
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/half_ring.dart';
import '../widgets/account_picker_menu.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_screen.dart';
import '../widgets/category_icon.dart';
import '../widgets/budget_row.dart';
import '../widgets/card_stack.dart';
import '../widgets/glance_card.dart';
import '../widgets/safe_to_spend_card.dart';
import '../widgets/delete.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/money_text.dart';
import '../widgets/rolling_amount.dart';
import '../widgets/entry_actions.dart';
import '../widgets/event_thread_card.dart';
import '../widgets/home_more_menu.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/profile_avatar.dart';
import '../widgets/review_sections.dart';
import '../widgets/section_header.dart';
import '../widgets/spend_comparison.dart';
import '../widgets/stack_sheet.dart';
import '../widgets/stat_strip.dart';
import '../widgets/update_action.dart';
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
              sliver: SliverToBoxAdapter(child: _enter(entranceStep++, child)),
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
        void reviewCard() {
          gap(firstSection ? TopBarTokens.titleToFirstSection : Spacing.block);
          firstSection = false;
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

          // The first gap is smaller because the bar already reserves 8dp
          // below the fixed 48dp title row.
          final titled =
              inStack ||
              section != HomeSection.balance &&
                  section != HomeSection.stats &&
                  section != HomeSection.safeToSpend;
          // Recent's 48dp "See all" row borrows 12dp from the gap above it
          // and from the one below, so its title sits where the others do.
          final seeAllExtra = SectionHeader.extraEach(Sizes.minTap);
          gap(
            firstSection
                ? TopBarTokens.titleToFirstSection
                : titled
                ? Spacing.section -
                      (!inStack &&
                              (section == HomeSection.recent ||
                                  section == HomeSection.budgets)
                          ? seeAllExtra
                          : 0)
                : Spacing.block,
          );
          firstSection = false;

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
              cardSection(_balanceHero(store, colors, balance, comparison));
              break;
            case HomeSection.stats:
              cardSection(
                _stats(
                  colors,
                  spend: spend,
                  income: income,
                  lent: store.pendingLoansTotal,
                  masked: hidden,
                  start: period.start,
                  end: period.end,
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeader('By category'),
                    const SizedBox(height: AppSpacing.headingToCard),
                    _categoriesCard(
                      context,
                      colors,
                      slices: slices,
                      spotlight: spotlight,
                      spend: spend,
                      ring: store.homeRing,
                      period: isCurrentMonth ? 'This month' : monthStr(_month),
                    ),
                  ],
                ),
              );
              break;
            case HomeSection.budgets:
              cardSection(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      'Budgets',
                      minHeight: Sizes.minTap,
                      trailing: SectionHeaderAction(
                        'See all',
                        onPressed: () => _openPlan(PlanSegment.budgets),
                      ),
                    ),
                    SizedBox(
                      height:
                          AppSpacing.headingToCard -
                          SectionHeader.extraEach(Sizes.minTap),
                    ),
                    AppCard.group(
                      children: [
                        for (final c in budgets)
                          BudgetRow(
                            category: c,
                            budget: store.budgetFor(c.id),
                            used: byCat[c.id] ?? 0,
                            masked: hidden,
                          ),
                      ],
                    ),
                  ],
                ),
              );
              break;
            case HomeSection.events:
              cardSection(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SectionHeader('Events'),
                    const SizedBox(height: AppSpacing.headingToCard),
                    Column(
                      children: [
                        for (final e in monthEvents.entries) ...[
                          if (e.key != monthEvents.keys.first)
                            const SizedBox(height: Spacing.block),
                          EventThreadCard(
                            key: ValueKey('home-${e.key.id}'),
                            store: store,
                            project: e.key,
                            txns: e.value,
                            expanded: _expandedEvents.contains(e.key.id),
                            onToggle: () => _toggleEvent(e.key.id),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              );
              break;
            case HomeSection.recent:
              cardSection(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(
                      'Recent',
                      minHeight: Sizes.minTap,
                      trailing: SectionHeaderAction(
                        'See all',
                        onPressed: widget.onSeeAll,
                      ),
                    ),
                    SizedBox(
                      height:
                          AppSpacing.headingToCard -
                          SectionHeader.extraEach(Sizes.minTap),
                    ),
                    if (recent.isEmpty)
                      AppCard(
                        child: EmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'No entries yet',
                          message: 'Your latest spending shows here.',
                          actionLabel: 'Add transaction',
                          onAction: widget.onAdd,
                        ),
                      )
                    else
                      AppCard.group(
                        children: [
                          for (final txn in recent)
                            _recentRow(context, colors, store, txn),
                        ],
                      ),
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHeader(section.title),
                    const SizedBox(height: AppSpacing.headingToCard),
                    GlanceCard(
                      key: Key('home-${_glanceKeys[section]}-card'),
                      data: glance!,
                    ),
                  ],
                ),
              );
              break;
          }
          if (review != null && section == reviewAfter) reviewCard();
        }

        if (firstUse) {
          gap(
            firstSection ? TopBarTokens.titleToFirstSection : Spacing.section,
          );
          cardSection(
            AppCard(
              key: const Key('home-first-use'),
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No entries yet',
                message: 'Your month fills in as you add.',
                actionLabel: 'Add transaction',
                onAction: widget.onAdd,
              ),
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
          // The header slot fades out at 50% collapse. Keep both controls
          // reachable by fading the same pair into the trailing slot, so
          // the account sheet always opens regardless of scroll offset.
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _accountSwitchButton(
                store,
                key: const Key('home-account-switch-collapsed'),
              ),
              // Scrolled: the avatar takes the 3 dots' slot and opens the
              // same menu, so every tab's bar ends on the avatar.
              _moreMenu(avatarStore: store),
            ],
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

  /// Fixed 44dp header slot: [avatar] [name + greeting] ... [account] [dots].
  /// The greeting never carries an account suffix — the bare icon is the
  /// account indicator.
  Widget _accountRow(ExpenseStore store, AppColors colors) {
    final name = store.userName.trim();
    return SizedBox(
      height: TopBarTokens.headerHeight,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: 'Open settings',
              child: InkWell(
                key: const Key('home-profile'),
                onTap: widget.onOpenSettings,
                borderRadius: Radii.iconRadius,
                child: SizedBox(
                  height: Spacing.tapCompact,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AccountAvatarButton(store: store),
                      const SizedBox(width: DesignTokens.homeGap),
                      Flexible(
                        // Large accessibility fonts must never grow this row:
                        // the header stays exactly 44dp on every tab.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name.isEmpty ? 'Set your name' : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body.copyWith(
                                  fontSize: DesignTokens.homeNameSize,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                              Text(
                                // Greeting never carries the account (or the
                                // name) — the bare account glyph is the only
                                // account indicator in this row.
                                homeGreeting('', DateTime.now()),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.caption.copyWith(
                                  fontSize: DesignTokens.homeGreetingSize,
                                  color: colors.textSecondary,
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
          const SizedBox(width: Spacing.sm),
          const UpdateAction(height: Spacing.tapCompact, besideTitle: false),
          _accountSwitchButton(
            store,
            key: const Key('home-account-switch'),
            keyed: true,
            height: Spacing.tapCompact,
          ),
          _moreMenu(
            buttonKey: const Key('home-more'),
            height: Spacing.tapCompact,
          ),
        ],
      ),
    );
  }

  Widget _accountSwitchButton(
    ExpenseStore store, {
    Key? key,
    bool keyed = false,
    double height = TopBarTokens.actionTap,
  }) => AccountPickerButton(
    store: store,
    semanticKey: key,
    keyed: keyed,
    height: height,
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

  Widget _balanceHero(
    ExpenseStore store,
    AppColors colors,
    double balance,
    SpendComparison? comparison,
  ) {
    final hidden = store.hideBalance;
    // Direction is carried by colour alone: a shortfall is shown as a
    // magnitude in the expense (red) role, a surplus in the income (green)
    // role. No minus sign, and no colour hint while the amount is hidden.
    final balanceColor = balance < 0
        ? colors.expense
        : balance > 0
        ? colors.income
        : colors.textPrimary;
    final captionStyle = AppType.caption.copyWith(color: colors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Balance', style: captionStyle),
        const SizedBox(height: AppSpacing.labelToValue),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                // The amount travels with the month title: same direction,
                // same timing, so a swipe reads as one surface moving.
                child: _monthSwitcher(
                  key: ValueKey('balance-${_month.year}-${_month.month}'),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: symbolOverhang(
                          displaySymbol(),
                          AppType.heroAmount.fontSize!,
                        ),
                      ),
                      child: hidden
                          ? MoneyLabel(
                              hiddenMoney(),
                              maxLines: 1,
                              style: AppType.heroAmount.copyWith(
                                color: colors.textPrimary,
                              ),
                            )
                          : RollingAmount(
                              value: balance.abs(),
                              digitsStyle: AppType.heroAmount.copyWith(
                                color: balanceColor,
                              ),
                              // Colour alone carries the sign on screen; say
                              // it.
                              semanticsLabel:
                                  'Balance ${balance < 0 ? 'minus ' : ''}'
                                  '${money(balance.abs())}',
                            ),
                    ),
                  ),
                ),
              ),
            ),
            _balanceEye(colors, store: store, hidden: hidden),
          ],
        ),
        if (comparison != null) ...[
          const SizedBox(height: AppSpacing.insightGap),
          SpendComparisonLine(
            key: const Key('home-spend-comparison'),
            comparison: comparison,
            hidden: hidden,
          ),
        ],
      ],
    );
  }

  /// Plain icon-only toggle in the right gutter; no tinted tile.
  Widget _balanceEye(
    AppColors colors, {
    required ExpenseStore store,
    required bool hidden,
  }) {
    final tooltip = hidden ? 'Show balance' : 'Hide balance';
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('home-balance-eye'),
            onTap: () {
              Haptics.selection();
              store.setHideBalance(!hidden);
            },
            child: SizedBox(
              width: DesignTokens.homeSectionsEyeTap,
              height: DesignTokens.homeSectionsEyeTap,
              child: Icon(
                hidden ? AppIcons.visible : AppIcons.hidden,
                size: DesignTokens.homeSectionsEyeIcon,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One card, three equal columns: Spent, Income, Lent out.
  Widget _stats(
    AppColors colors, {
    required double spend,
    required double income,
    required double lent,
    required bool masked,
    required DateTime start,
    required DateTime end,
  }) {
    final month = widget.onOpenMonth;
    VoidCallback? open(String type) =>
        month == null ? null : () => month(type, start, end);
    return StatStrip(
      masked: masked,
      items: [
        StatItem(
          'Spent',
          spend,
          colors.expense,
          onTap: open('expense'),
          hint: 'opens History',
        ),
        StatItem(
          'Income',
          income,
          colors.income,
          onTap: open('income'),
          hint: 'opens History',
        ),
        StatItem(
          'Lent out',
          lent,
          colors.textPrimary,
          onTap: widget.onOpenOwed,
          hint: 'opens Ledger',
        ),
      ],
    );
  }

  Widget _categoriesCard(
    BuildContext context,
    AppColors colors, {
    required List<_Slice> slices,
    required _Slice? spotlight,
    required double spend,
    required bool ring,
    required String period,
  }) {
    if (slices.isEmpty) {
      return AppCard(
        child: EmptyState(
          icon: AppIcons.pieChart,
          title: 'No spending yet',
          message: 'Your spending by category shows here.',
          padding: const EdgeInsets.symmetric(vertical: Spacing.lg),
        ),
      );
    }

    final selectedId = spotlight?.id;
    return AppCard(
      radius: Radii.cardLargeRadius,
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.lg,
        Spacing.md,
      ),
      child: Column(
        children: [
          if (ring)
            _categoryRing(
              colors,
              slices: slices,
              spend: spend,
              selected: spotlight,
              period: period,
            )
          else
            _categoryBar(
              colors,
              slices: slices,
              spend: spend,
              selectedId: selectedId,
            ),
          const SizedBox(height: Spacing.sm),
          for (final slice in slices)
            _categoryRow(
              context,
              colors,
              slice,
              spend: spend,
              selected: slice.id == selectedId,
            ),
        ],
      ),
    );
  }

  Widget _sliceTile(_Slice slice, {double size = Sizes.iconTile}) {
    final glyph = glyphColorOnTile(
      slice.color,
      AppIconTile.fillOf(
        context,
        style: AppIconTiles.small,
        tint: slice.color,
        alwaysFilled: true,
      ),
      Theme.of(context).brightness,
    );
    return AppIconTile(
      style: AppIconTiles.small,
      tint: slice.color,
      alwaysFilled: true,
      child: slice.category == null
          ? AppIcon(slice.icon, size: size - 16, color: glyph)
          : CategoryIcon(
              category: slice.category!,
              size: size - 16,
              color: glyph,
            ),
    );
  }

  /// The Insights half ring over the same slices as the rows.
  Widget _categoryRing(
    AppColors colors, {
    required List<_Slice> slices,
    required double spend,
    required _Slice? selected,
    required String period,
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
        caption: selected == null
            ? period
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
    // Every row carries the same height whether selected or not, so the
    // badge, name, percentage and amount share one exact vertical track.
    final rowRadius = BorderRadius.circular(
      DesignTokens.homeSectionsCategoryRowRadius,
    );
    return InkWell(
      key: Key('home-cat-${slice.id}'),
      onTap: () => _setSpotlight(slice.id),
      onLongPress: () => _setSpotlight(slice.id),
      borderRadius: rowRadius,
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        curve: Motion.ease,
        height: DesignTokens.homeSectionsCategoryRowHeight,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
        decoration: BoxDecoration(
          color: selected ? colors.selectedFill : Colors.transparent,
          borderRadius: rowRadius,
        ),
        child: Row(
          children: [
            _sliceTile(slice, size: DesignTokens.homeSectionsCategoryTile),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Text(
                slice.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body.copyWith(
                  fontSize: DesignTokens.homeSectionsCategoryNameSize,
                  fontWeight: FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
            ),
            // Percentage and amount stop growing at 1.2x text; the name takes
            // the rest and ellipsizes, so the row never overflows.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.1,
              child: Row(
                children: [
                  Text(
                    _percent(slice.value, spend),
                    style: AppType.caption.copyWith(
                      fontSize: DesignTokens.homeSectionsCategoryPercentSize,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: Spacing.md),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: DesignTokens.homeSectionsCategoryAmountMinWidth,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: MoneyLabel(
                        moneyOrHidden(slice.value, _hideAmounts),
                        maxLines: 1,
                        style: AppType.amount.copyWith(
                          fontSize: DesignTokens.homeSectionsCategoryNameSize,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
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
    return SwipeToDelete(
      key: ValueKey('home-recent-${txn.id}'),
      // The delete itself fires REJECT.
      onDelete: () => deleteWithUndo(context, store, txn),
      child: AppListRow(
        category: c,
        title: txn.note.isEmpty ? c.name : txn.note,
        subtitle:
            '${dayStr(txn.dateTime)} · ${c.name} · '
            '${store.accountName(txn.effectiveAccountId)}',
        amount:
            '${txn.type == 'income' ? '+' : '\u2212'}'
            '${moneyOrHidden(txn.amount, store.hideBalance)}',
        amountColor: txn.type == 'income' ? colors.income : colors.expense,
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

  /// Tapping the month pops a calendar to jump timelines directly.
  Future<void> _pickMonth() async {
    final picked = await showAppDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: _month,
      helpText: 'Jump to month',
    );
    if (picked != null && mounted) {
      final next = DateTime(picked.year, picked.month);
      setState(() {
        _monthDirection = next.isBefore(_month) ? -1 : 1;
        _month = next;
      });
    }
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
/// screen (header row, month title, balance, stat strip, By category, Recent).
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
          const LoadingBlock(width: 220, height: 32, radius: Radii.icon),
          const SizedBox(height: AppSpacing.titleToFirstSection + 16),
          const LoadingBlock(width: 64, height: 12, radius: Radii.icon),
          const SizedBox(height: Spacing.sm),
          const LoadingBlock(width: 160, height: 44, radius: Radii.icon),
          const SizedBox(height: Spacing.lg),
          const LoadingBlock(height: 76),
          const SizedBox(height: AppSpacing.sectionGap),
          const LoadingBlock(width: 140, height: 20, radius: Radii.icon),
          const SizedBox(height: AppSpacing.headingToCard),
          const LoadingBlock(height: 120, radius: Radii.cardLarge),
          const SizedBox(height: AppSpacing.sectionGap),
          const LoadingBlock(width: 100, height: 20, radius: Radii.icon),
          const SizedBox(height: AppSpacing.headingToCard),
          const LoadingBlock(height: 56),
          const SizedBox(height: Spacing.sm),
          const LoadingBlock(height: 56),
        ],
      ),
    );
  }
}
