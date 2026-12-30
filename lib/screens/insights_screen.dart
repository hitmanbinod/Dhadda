import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../format.dart';
import '../insight_data.dart';
import '../insight_layout.dart';
import '../plan_math.dart';
import '../screens/bill_screen.dart';
import '../screens/edit_insights_screen.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../widgets/card_head.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/titled_card.dart';
import '../widgets/group_widgets.dart';
import '../widgets/category_tile.dart';
import '../widgets/balance_card.dart';
import '../widgets/empty_state.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_icon.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_screen.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/cash_flow_chart.dart';
import '../widgets/chart_key.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/entry_actions.dart';
import '../widgets/filter_clear_chip.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/half_ring.dart';
import '../widgets/history_filter_bar.dart';
import '../widgets/insight_export.dart';
import '../widgets/form/form.dart';
import '../widgets/insight_report.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/pill_track.dart';
import '../widgets/pinned_strip.dart';
import '../widgets/menu_icons.dart';
import '../widgets/popup_menu.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/range_picker_dialog.dart';
import '../widgets/rolling_amount.dart';
import '../widgets/scroll_activity.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/review_sections.dart';
import '../widgets/share_row.dart';
import '../widgets/spending_calendar.dart';
import '../widgets/stat_strip.dart';
import '../widgets/top_bar_action.dart';
import '../widgets/trend_chart.dart';
import '../widgets/money_label.dart';

/// One vertical rhythm for the whole page: 20 gutters, 12 title→card,
/// 32 card→next title, 12/16 inside cards, 24 under the pinned pill row.
abstract final class _Metrics {
  static const double side = 20;

  /// The tabs' slot leaves the pinned pills this much too close to the bar.
  /// They drop by it as the tabs tuck, so that they pin
  /// [TopBarTokens.pinnedStripGap] under the bar, as History's do.
  static const double pillDrop =
      TopBarTokens.pinnedStripGap -
      (DesignTokens.segmentedHeight +
          periodToPills -
          TopBarTokens.collapsedHeight);

  /// Below the pills: room for the drop and, once pinned, the same clean band
  /// as above them.
  static const double pillsBottom = TopBarTokens.pinnedStripGap + pillDrop;

  /// The rest of the block gap to the first card.
  static const double pillToContent = Spacing.block - pillsBottom;

  /// How far the list scrolls, once the bar has collapsed, before the pills
  /// pin: the period tabs' slot under the bar.
  static const double tuck = TopBarTokens.collapsedHeight;
  static const double bottomExtra = 24;

  static const double pillRowHeight = AppFilterChip.height;
  static const double periodToPills = Spacing.block;
  static const Duration cardMotion = Duration(milliseconds: 200);
  static const Duration chartMotion = Duration(milliseconds: 400);
  static const Duration numberMotion = Duration(milliseconds: 150);
  static const Duration stagger = Duration(milliseconds: 30);

  /// Bars, ring sweeps, lines and meters move to a new period's values in
  /// one beat, the same 300 ms as the period pill.
  static const Duration dataMotion = Duration(milliseconds: 300);
}

/// Insights: a calm, pill-driven read on the filtered entries. Every number
/// comes from one memoised pass ([computeInsightData]); this screen only
/// formats and arranges it.
class InsightsScreen extends StatefulWidget {
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenLent;

  /// Opens History filtered to a tapped account (How you pay / Personal vs
  /// Business) or to a tapped category (Where it went).
  final ValueChanged<String>? onOpenAccount;
  final ValueChanged<String>? onOpenCategory;

  /// Opens History filtered to a tapped payment mode (How you pay).
  final ValueChanged<String>? onOpenPayment;

  /// "See all" on Largest expenses: History with the active filters, sorted
  /// by amount. The shell owns navigation.
  final ValueChanged<InsightData>? onOpenLargest;

  /// A day of the calendar card: History on that day, with these pills.
  final void Function(InsightFilters filters, DateTime day)? onOpenDay;

  /// Opens the add flow (the shell's own add), for the empty summary card.
  final VoidCallback? onAdd;

  /// Opens the review of the month starting on [monthStart], from the
  /// summary card while the period is last month.
  final void Function(String account, DateTime monthStart)? onOpenReview;

  /// Tests pin the day.
  final DateTime Function()? now;

  const InsightsScreen({
    super.key,
    this.now,
    this.onOpenDay,
    this.onAdd,
    this.onOpenSettings,
    this.onOpenLent,
    this.onOpenAccount,
    this.onOpenCategory,
    this.onOpenPayment,
    this.onOpenLargest,
    this.onOpenReview,
  });

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late InsightFilters _filters;

  final ScrollController _scrollCtrl = ScrollController();
  final ScrollController _pillCtrl = ScrollController();

  final GlobalKey _dateKey = GlobalKey();
  final GlobalKey _accountKey = GlobalKey();
  final GlobalKey _typeKey = GlobalKey();
  final GlobalKey _categoryKey = GlobalKey();
  final GlobalKey _paymentKey = GlobalKey();
  final GlobalKey _compareKey = GlobalKey();
  GlobalKey? _openMenuKey;

  DateTime? _customFrom;
  DateTime? _customTo;

  final Map<String, InsightData> _memo = {};
  String _memoBase = '';

  /// The calendar card's month, built once per data change.
  (String, CalendarMonth?)? _calendar;

  /// The day picked on it, kept here because the lazy list drops the card's
  /// state off screen; it holds only while [_calendarPickKey] does.
  DateTime? _calendarPick;
  String _calendarPickKey = '';

  /// What is picked or opened on the cards: a slice of "Where it went", the
  /// folded categories, the lists showing all. Kept here because the lazy list
  /// drops a card's state off screen; it lasts while [_openKey] does.
  String? _slice;
  bool _moreCategories = false;
  final Set<InsightCard> _shownAll = {};
  String _openKey = '';

  Timer? _warmTimer;

  OverlayEntry? _busyEntry;

  /// False until the first layout is on screen: only then do cards stagger
  /// in; a card that appears on a period change just fades and glides.
  bool _entered = false;

  /// The filters the last build showed, to spot a switch.
  Object? _shownKey;

  /// A period or filter switch animates cards under the nav capsule for
  /// [_Metrics.dataMotion]; its glass goes flat meanwhile, as during a
  /// scroll, because re-blurring moving content costs most of each frame's
  /// raster time on slower phones.
  void _holdGlassOnSwitch(BuildContext context) {
    final key = _filters.key;
    final changed = _shownKey != null && _shownKey != key;
    _shownKey = key;
    if (!changed) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    ScrollActivityScope.maybeOf(context)
        ?.hold(_Metrics.dataMotion + const Duration(milliseconds: 100));
  }

  @override
  void initState() {
    super.initState();
    final store = context.read<ExpenseStore>();
    _filters = InsightFilters(
      account: store.allAccounts ? 'all' : store.currentLedgerId,
    );
  }

  @override
  void dispose() {
    _warmTimer?.cancel();
    _busyEntry?.remove();
    _scrollCtrl.dispose();
    _pillCtrl.dispose();
    super.dispose();
  }

  InsightData _data(ExpenseStore store, DateTime now) {
    final data = _dataFor(store, now, _filters);
    _prewarmPeriods(store, now);
    return data;
  }

  String _keyFor(ExpenseStore store, DateTime now, InsightFilters f) =>
      '${store.updatedAt}|${store.calendarSystem}|'
      '${now.year}-${now.month}-${now.day}|${f.key}|${f.compare.index}';

  /// Memoised per filter set; entries of older data or another day drop as
  /// soon as the base part of the key changes.
  InsightData _dataFor(ExpenseStore store, DateTime now, InsightFilters f) {
    final key = _keyFor(store, now, f);
    final base = key.substring(
      0,
      key.indexOf('|', key.indexOf('|', key.indexOf('|') + 1) + 1),
    );
    if (base != _memoBase) {
      _memo.clear();
      _memoBase = base;
    }
    final hit = _memo[key];
    if (hit != null) return hit;
    final data = computeInsightData(
      txns: store.transactions,
      filters: f,
      now: now,
      categories: store.categories,
      ledgers: store.ledgers(),
      ledgerOf: (t) => t.ledgerId.isEmpty ? store.currentLedgerId : t.ledgerId,
      bills: store.bills,
    );
    _memo[key] = data;
    return data;
  }

  /// Once Insights has been still for a moment, the other quick periods
  /// (same filters otherwise) are computed one at a time, so a tap on the
  /// period bar only rebuilds widgets: computing a period inside the tap's
  /// frame froze the pill's glide for 20-45 ms on the test phone. Waits while
  /// anything animates; the timer is cancelled on every build and on dispose.
  void _prewarmPeriods(ExpenseStore store, DateTime now) {
    _warmTimer?.cancel();
    _warmTimer = Timer(
      const Duration(milliseconds: 400),
      () => _warmNext(store, now),
    );
  }

  void _warmNext(ExpenseStore store, DateTime now) {
    if (!mounted) return;
    if (SchedulerBinding.instance.transientCallbackCount > 0) {
      _prewarmPeriods(store, now);
      return;
    }
    for (final p in _periods) {
      if (p.$1 == _filters.date) continue;
      final f = _filters.copyWith(clearCustom: true, date: p.$1);
      if (_memo.containsKey(_keyFor(store, now, f))) continue;
      _dataFor(store, now, f);
      // One period per turn of the event loop keeps each slice short.
      _warmTimer = Timer(
        const Duration(milliseconds: 50),
        () => _warmNext(store, now),
      );
      return;
    }
  }

  /// The calendar card's month, or null when the period is longer than a
  /// month, the pills leave out expenses, or there is nothing to show.
  CalendarMonth? _calendarMonth(ExpenseStore store, DateTime now) {
    final key =
        '${identityHashCode(store)}|${store.revision}|${_filters.key}|'
        '${appCalendar.id}|${now.year}-${now.month}-${now.day}';
    final hit = _calendar;
    if (hit != null && hit.$1 == key) return hit.$2;
    CalendarMonth? month;
    final range = _filters.type == 'income'
        ? null
        : insightCalendarRange(_filters, appCalendar, now);
    if (range != null) {
      String ledgerOf(Txn t) =>
          t.ledgerId.isEmpty ? store.currentLedgerId : t.ledgerId;
      final cells = calendarMonthCells(
        range.month,
        start: range.start,
        end: range.end,
        today: now,
        txns: store.transactions.where(
          (t) => insightPillsMatch(t, _filters, ledgerOf),
        ),
        bills: store.bills.where((b) => insightPillsMatchBill(b, _filters)),
        payments: store.transactions,
      );
      if (!cells.isEmpty) month = cells;
    }
    _calendar = (key, month);
    return month;
  }

  Widget? _calendarCard(
    BuildContext context,
    ExpenseStore store,
    AppColors colors,
    bool hidden,
  ) {
    final now = (widget.now ?? DateTime.now)();
    final month = _calendarMonth(store, now);
    if (month == null) return null;
    final resetKey = '${_filters.key}|${appCalendar.id}|${month.month.index}';
    if (resetKey != _calendarPickKey) {
      _calendarPickKey = resetKey;
      _calendarPick = null;
    }
    final openDay = widget.onOpenDay;
    return _section(
      InsightCard.calendar,
      note: appMonthName(month.month.start),
      children: [
        SpendingCalendar(
          month: month,
          today: now,
          hidden: hidden,
          resetKey: resetKey,
          picked: _calendarPick,
          onPicked: (day) => _calendarPick = day,
          onOpenDay: openDay == null
              ? null
              : (day) {
                  Haptics.selection();
                  openDay(_filters, day);
                },
          onOpenBill: (id) {
            Haptics.selection();
            Navigator.of(context).push(BillScreen.route(id, now: widget.now));
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    _holdGlassOnSwitch(context);
    return LoadingGate(
      loading: !store.loaded,
      placeholder: (_) => const _InsightsSkeleton(),
      builder: (context) => _buildLoaded(context, store),
    );
  }

  /// Rows a list card shows before "Show all".
  static const int _listRows = 3;

  /// The link at the end of a list card's title, or null.
  (String, VoidCallback)? _headerAction(InsightCard card, InsightData data) {
    if (card == InsightCard.largest) {
      final open = widget.onOpenLargest;
      if (open == null) return null;
      return (
        'See all',
        () {
          Haptics.selection();
          open(data);
        },
      );
    }
    final rows = switch (card) {
      InsightCard.topNotes => data.byNote.length,
      InsightCard.topMerchants => data.byMerchant.length,
      InsightCard.incomeSources => data.byIncomeSource.length,
      _ => 0,
    };
    if (rows <= _listRows) return null;
    final all = _shownAll.contains(card);
    return (
      all ? 'Show less' : 'Show all',
      () {
        Haptics.selection();
        setState(() => all ? _shownAll.remove(card) : _shownAll.add(card));
      },
    );
  }

  Widget _buildLoaded(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    final now = (widget.now ?? DateTime.now)();
    final data = _data(store, now);
    final hidden = store.hideBalance;
    final layout = store.insightLayout;
    // Another period or pill starts the cards closed again.
    final openKey = '${_filters.key}|${appCalendar.id}';
    if (openKey != _openKey) {
      _openKey = openKey;
      _slice = null;
      _moreCategories = false;
      _shownAll.clear();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = math.max(
          Spacing.screen,
          (constraints.maxWidth - kPageMaxWidth) / 2,
        );
        // One keyed slot per card the layout shows. A card a period does not
        // use (forecast, Monthly rhythm...) leaves its slot empty: the slot
        // fades the card and glides its height, so nothing pops.
        final cards = <Widget>[];
        var cardIndex = 0;
        var anyBefore = false;
        for (final setting in layout) {
          if (!setting.visible) continue;
          final widget = _cardFor(
            context,
            setting.card,
            store,
            data,
            colors,
            hidden,
          );
          final gap = anyBefore ? Spacing.block : 0.0;
          if (widget != null) anyBefore = true;
          cards.add(
            _CardSlot(
              key: ValueKey(setting.card),
              child: widget == null
                  ? null
                  : Padding(
                      padding: EdgeInsets.only(top: gap),
                      child: _CardEntrance(
                        index: _entered ? 0 : cardIndex++,
                        child: widget,
                      ),
                    ),
            ),
          );
        }
        if (!_entered) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _entered = true);
        }

        return NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            _tabsSnap.settle();
            return false;
          },
          child: AppScreen(
            controller: _scrollCtrl,
            title: const TopBarTitle('Insights'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const HideAmountsAction(),
                _shareButton(context, store, data),
                AccountAvatarButton(store: store, onTap: widget.onOpenSettings),
              ],
            ),
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                floating: true,
                delegate: _PinnedPillsDelegate(
                  height:
                      DesignTokens.segmentedHeight +
                      _Metrics.periodToPills +
                      _Metrics.pillRowHeight +
                      _Metrics.pillsBottom,
                  child: PinnedStrip(
                    fillKey: const Key('insights-pill-row'),
                    controller: _scrollCtrl,
                    // The floating header keeps sliding until its top is at the
                    // viewport top: its first collapsedHeight dp (the period
                    // tabs) end up behind the bar. Measured in
                    // pinned_glass_strip_test.
                    pinnedOffset: TopBarTokens.collapseRange + _Metrics.tuck,
                    tuckedExtent: TopBarTokens.collapsedHeight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TuckFade(
                          controller: _scrollCtrl,
                          start: TopBarTokens.collapseRange,
                          extent: _Metrics.tuck,
                          child: _periodTabs(colors),
                        ),
                        const SizedBox(height: _Metrics.periodToPills),
                        AnimatedBuilder(
                          animation: _scrollCtrl,
                          builder: (context, child) => Transform.translate(
                            offset: Offset(0, _pillsDropped),
                            child: child,
                          ),
                          child: SizedBox(
                            key: const Key('insights-pills'),
                            height: _Metrics.pillRowHeight,
                            child: _pillRow(colors, store),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 0),
                // A lazy list with a repaint boundary per card: while a
                // period change tweens a chart, only cards on screen lay out
                // and only the ticking card repaints.
                sliver: SliverList.list(
                  children: [
                    const SizedBox(height: _Metrics.pillToContent),
                    for (final card in cards) RepaintBoundary(child: card),
                    const SizedBox(height: Spacing.screen - 2),
                    _CardEntrance(
                      index: cardIndex,
                      child: _customizeButton(),
                    ),
                    const SizedBox(height: _Metrics.bottomExtra),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  double get _pillsDropped {
    if (!_scrollCtrl.hasClients) return 0;
    final past = _scrollCtrl.offset - TopBarTokens.collapseRange;
    return (past / _Metrics.tuck).clamp(0.0, 1.0) * _Metrics.pillDrop;
  }

  /// The period tabs tuck under the bar over `collapsedHeight`; a drag that
  /// ends halfway settles to the nearer end, as History's search row does.
  late final TuckSnap _tabsSnap = TuckSnap(
    state: this,
    controller: _scrollCtrl,
    start: TopBarTokens.collapseRange,
    extent: _Metrics.tuck,
  );

  // ---------------------------------------------------------------- pills

  /// The four everyday periods, one tap each. Rarer ranges live in the
  /// Range pill; while one of those is active no segment is selected.
  static const List<(String, String)> _periods = [
    ('month', 'Month'),
    ('last3', '3 months'),
    ('last6', '6 months'),
    ('year', 'Year'),
  ];

  Widget _periodTabs(AppColors colors) {
    return SegmentedTabs(
      key: const Key('insights-period'),
      padding: const EdgeInsets.symmetric(horizontal: _Metrics.side),
      labels: [for (final p in _periods) p.$2],
      selectedIndex: _periods.indexWhere((p) => p.$1 == _filters.date),
      // SegmentedTabs plays the selection haptic itself.
      onChanged: (i) => setState(
        () => _filters = _filters.copyWith(
          clearCustom: true,
          date: _periods[i].$1,
        ),
      ),
      centerLabels: true,
    );
  }

  bool get _isEverydayPeriod => _periods.any((p) => p.$1 == _filters.date);

  Widget _pillRow(AppColors colors, ExpenseStore store) {
    return Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: SingleChildScrollView(
        controller: _pillCtrl,
        scrollDirection: Axis.horizontal,
        // The chips run to the screen's edges, as on History.
        padding: const EdgeInsets.symmetric(horizontal: _Metrics.side),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilterClearChip(
              count: _activeFilterCount(store),
              onClear: () => _clearFilters(store),
            ),
            _pill(
              anchorKey: _dateKey,
              colors: colors,
              label: _filters.rangeName,
              active: !_isEverydayPeriod,
              leadingCalendar: true,
              items: [
                const HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
                const HistoryMenuItem(value: 'fy', label: 'Fiscal year'),
                const HistoryMenuItem(value: 'all', label: 'All time'),
                const HistoryMenuItem(
                  value: 'custom',
                  label: 'Custom range',
                  dividerBefore: true,
                ),
              ],
              selected: _filters.date,
              onSelected: _onDate,
            ),
            const SizedBox(width: AppFilterChip.gap),
            _pill(
              anchorKey: _typeKey,
              colors: colors,
              label: switch (_filters.type) {
                'expense' => 'Expense',
                'income' => 'Income',
                _ => 'Type',
              },
              active: _filters.type != 'all',
              items: const [
                HistoryMenuItem(
                  value: 'all',
                  label: 'All types',
                  icon: menuReceiptIcon,
                ),
                HistoryMenuItem(
                  value: 'expense',
                  label: 'Expense',
                  icon: menuExpenseIcon,
                ),
                HistoryMenuItem(
                  value: 'income',
                  label: 'Income',
                  icon: menuIncomeIcon,
                ),
              ],
              selected: _filters.type,
              onSelected: (v) => _update(
                (f) => f.copyWith(
                  type: v,
                  category:
                      categoryMismatchesType(store.categories, f.category, v)
                      ? 'all'
                      : null,
                ),
              ),
            ),
            const SizedBox(width: AppFilterChip.gap),
            _pill(
              anchorKey: _categoryKey,
              colors: colors,
              label: _filters.category == 'all'
                  ? 'Category'
                  : store.categoryOf(_filters.category).name,
              active: _filters.category != 'all',
              items: categoryMenuItems(store.categories, _filters.type),
              selected: _filters.category,
              onSelected: (v) => _update((f) => f.copyWith(category: v)),
            ),
            const SizedBox(width: AppFilterChip.gap),
            _pill(
              anchorKey: _paymentKey,
              colors: colors,
              label: _paymentLabel,
              active: _filters.payment != 'all',
              items: [
                const HistoryMenuItem(
                  value: 'all',
                  label: 'All methods',
                  icon: menuAllIcon,
                ),
                for (final m in _modes)
                  HistoryMenuItem(
                    value: m.$1,
                    label: m.$2,
                    icon: renderPaymentIcon(m.$1),
                  ),
              ],
              selected: _filters.payment,
              onSelected: (v) => _update((f) => f.copyWith(payment: v)),
            ),
            const SizedBox(width: AppFilterChip.gap),
            _pill(
              anchorKey: _accountKey,
              colors: colors,
              label: _accountPillLabel(store),
              active: _filters.account != 'all',
              alignRight: true,
              items: [
                const HistoryMenuItem(
                  value: 'all',
                  label: 'All accounts',
                  icon: menuBankAllIcon,
                ),
                for (final l in store.ledgers())
                  HistoryMenuItem(
                    value: l.id,
                    label: l.name,
                    iconWidget: AccountIcon.forLedger(
                      l,
                      size: DesignTokens.menuIcon,
                    ),
                  ),
              ],
              selected: _filters.account,
              onSelected: (v) => _update((f) => f.copyWith(account: v)),
            ),
          ],
        ),
      ),
    );
  }

  static const List<(String, String)> _modes = [
    ('cash', 'Cash'),
    ('bank', 'Bank'),
    ('card', 'Card'),
    ('ewallet', 'E-wallet'),
  ];

  String get _paymentLabel {
    if (_filters.payment == 'all') return 'Payment';
    for (final m in _modes) {
      if (m.$1 == _filters.payment) return m.$2;
    }
    return 'Payment';
  }

  /// The Account pill: the ledger's name, or "Account" for all of them.
  String _accountPillLabel(ExpenseStore store) {
    if (_filters.account == 'all') return 'Account';
    for (final l in store.ledgers()) {
      if (l.id == _filters.account) return l.name;
    }
    return 'Account';
  }

  /// The account named in the shared report header.
  String _accountLabel(ExpenseStore store) {
    if (_filters.account == 'all') return 'All accounts';
    for (final l in store.ledgers()) {
      if (l.id == _filters.account) return l.name;
    }
    return 'All accounts';
  }

  String _defaultAccount(ExpenseStore store) =>
      store.allAccounts ? 'all' : store.currentLedgerId;

  /// Pills that differ from what Insights opens with: Month, every other
  /// pill on All (Account on the current ledger).
  int _activeFilterCount(ExpenseStore store) =>
      (_filters.date != 'month' ? 1 : 0) +
      (_filters.type != 'all' ? 1 : 0) +
      (_filters.category != 'all' ? 1 : 0) +
      (_filters.payment != 'all' ? 1 : 0) +
      (_filters.account != _defaultAccount(store) ? 1 : 0);

  /// Back to the pills Insights opens with.
  void _clearFilters(ExpenseStore store) {
    Haptics.selection();
    setState(() {
      _customFrom = null;
      _customTo = null;
      _filters = InsightFilters(account: _defaultAccount(store));
    });
  }

  void _update(InsightFilters Function(InsightFilters) change) {
    Haptics.selection();
    setState(() => _filters = change(_filters));
  }

  void _onDate(String value) {
    Haptics.selection();
    if (value == 'custom') {
      _openRangePicker();
      return;
    }
    _update((f) => f.copyWith(clearCustom: true, date: value));
  }

  Future<void> _openRangePicker() async {
    final now = DateTime.now();
    final first =
        _customFrom ??
        (appCalendar.supports(now)
            ? appCalendar.periodOf(now).start
            : DateTime(now.year, now.month, 1));
    final last = _customTo ?? now;
    final result = await showRangePickerDialog(
      context: context,
      initialStart: first,
      initialEnd: last.isBefore(first) ? first : last,
    );
    if (!mounted || result == null) return;
    Haptics.selection();
    setState(() {
      _customFrom = result.start;
      _customTo = result.end;
      _filters = _filters.copyWith(
        date: 'custom',
        customStart: result.start,
        customEnd: result.end,
      );
    });
  }

  Widget _pill({
    required GlobalKey anchorKey,
    required AppColors colors,
    required String label,
    required bool active,
    bool leadingCalendar = false,
    bool alignRight = false,
    required List<HistoryMenuItem> items,
    required String selected,
    required ValueChanged<String> onSelected,
  }) {
    return AppFilterChip(
      key: anchorKey,
      label: label,
      active: active,
      leadingCalendar: leadingCalendar,
      trailingIcon: _openMenuKey == anchorKey
          ? AppIcons.chevronUp
          : AppIcons.chevronDown,
      onTap: () => _openMenu(
        anchorKey,
        items: items,
        selected: selected,
        alignRight: alignRight,
        onSelected: onSelected,
      ),
    );
  }

  Future<void> _openMenu(
    GlobalKey key, {
    required List<HistoryMenuItem> items,
    required String selected,
    required ValueChanged<String> onSelected,
    bool alignRight = false,
  }) async {
    final ctx = key.currentContext;
    if (ctx == null) return;
    if (Scrollable.maybeOf(ctx) != null) {
      final box = ctx.findRenderObject() as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      final screen = MediaQuery.sizeOf(context);
      if (rect.left < Spacing.screen ||
          rect.right > screen.width - Spacing.screen) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.5,
          duration: Motion.of(context, Motion.fast),
          curve: Motion.ease,
        );
      }
    }
    if (!mounted) return;
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _openMenuKey = key);
    final value = await showHistoryMenu(
      context: context,
      anchorRect: rect,
      items: items,
      selected: selected,
      alignRight: alignRight,
    );
    if (!mounted) return;
    setState(() => _openMenuKey = null);
    if (value != null) onSelected(value);
  }

  // ---------------------------------------------------------------- cards

  Widget? _cardFor(
    BuildContext context,
    InsightCard card,
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    switch (card) {
      case InsightCard.summary:
        if (data.txnCount == 0) {
          // No entries in these books at all: first use. Entries exist but
          // the pills match none: say so and offer a way back.
          if (store.ledgerTransactions.isEmpty) {
            return _blank(
              EmptyState(
                icon: AppIcons.pieChart,
                title: 'No insights yet',
                message: 'Add an entry to see where your money goes.',
                actionLabel: widget.onAdd == null ? null : 'Add transaction',
                actionIcon: AppIcons.add,
                onAction: widget.onAdd,
                padding: const EdgeInsets.symmetric(vertical: Spacing.md),
              ),
            );
          }
          return _blank(
            EmptyState(
              icon: AppIcons.searchOff,
              title: 'No matches',
              message: 'Try another period or filter.',
              actionLabel: 'Clear filters',
              onAction: () => _clearFilters(store),
              padding: const EdgeInsets.symmetric(vertical: Spacing.md),
            ),
          );
        }
        return _summaryCard(colors, data, hidden);
      case InsightCard.cashFlow:
        if (data.buckets.isEmpty) return null;
        return _cashFlowCard(card, data, hidden);
      case InsightCard.calendar:
        return _calendarCard(context, store, colors, hidden);
      case InsightCard.whereItWent:
        if (data.byCategory.isEmpty) return null;
        return _categoryCard(card, store, data, colors, hidden);
      case InsightCard.trend:
        if (data.spendDays < 5) return null;
        return _trendCard(card, data, colors, hidden);
      case InsightCard.movers:
        if (_filters.compare == InsightCompare.off ||
            data.previousSpend <= 0 ||
            data.movers.isEmpty) {
          return null;
        }
        return _section(
          card,
          note: 'vs ${data.compareLabel}',
          bottom: Spacing.cardRows,
          children: [
            _toRows,
            for (final m in data.movers.take(3))
              GroupRow(
                leading: CategoryTile(category: store.categoryOf(m.id)),
                title: m.name,
                // More spending is no alarm here, less is good news.
                trailing: GroupRowAmount(
                  amount:
                      '${m.change! < 0 ? '\u2212' : '+'}'
                      '${(m.change!.abs() * 100).round()}%',
                  tone: m.change! < 0 ? colors.income : colors.textPrimary,
                ),
              ),
          ],
        );
      case InsightCard.howYouPay:
        if (data.byPayment.isEmpty) return null;
        return _payCard(card, data, colors, hidden);
      case InsightCard.rhythm:
        // For six months or longer, Cash flow already draws the same
        // monthly bars; the six-month view only adds context to short ones.
        if (data.rhythmBuckets.isEmpty ||
            const {'last6', 'year', 'fy', 'all'}.contains(_filters.date)) {
          return null;
        }
        return _rhythmCard(card, data, colors, hidden);
      case InsightCard.loans:
        if (store.loans.isEmpty) return null;
        return _loanCard(card, colors, store, hidden);
      case InsightCard.largest:
        if (data.topExpenses.isEmpty) return null;
        return _section(
          card,
          action: _headerAction(card, data),
          bottom: Spacing.cardRows,
          children: [
            _toRows,
            for (final t in data.topExpenses)
              _expenseRow(context, colors, store, t, hidden),
          ],
        );
      default:
        return _optionalCard(card, data, store, colors, hidden);
    }
  }

  /// A card with its title inside. Its [children] run to the card's edges and
  /// bring their own sides ([_sides]); a new period's rows glide it to its new
  /// height.
  Widget _section(
    InsightCard card, {
    Key? key,
    String? note,
    (String, VoidCallback)? action,
    VoidCallback? onTap,
    double bottom = 0,
    required List<Widget> children,
  }) => TitledCard(
    key: key,
    title: card.title,
    note: note,
    link: action?.$1 ?? '',
    onSeeAll: action?.$2,
    onTap: onTap,
    bottom: bottom,
    children: [
      _Glide(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
  );

  static const _toRows = SizedBox(height: CardHead.toRows);

  /// A chart or a figure on the card's own edges, under the title.
  static Widget _inset(
    Widget child, {
    double top = Spacing.md,
    double bottom = Spacing.cardInset,
  }) => Padding(
    padding: EdgeInsets.fromLTRB(
      Spacing.cardInset,
      top,
      Spacing.cardInset,
      bottom,
    ),
    child: child,
  );

  /// A card that is only an empty state.
  static Widget _blank(EmptyState state) =>
      AppCard(padding: const EdgeInsets.all(Spacing.cardInset), child: state);

  /// What the period spent, on the same pale bar as the other tabs' totals.
  Widget _summaryCard(AppColors colors, InsightData data, bool hidden) {
    final review =
        _filters.date == 'lastMonth' && widget.onOpenReview != null;
    return HeroCard.bar(
      key: const Key('insights-summary-card'),
      padding: const EdgeInsets.fromLTRB(
        Spacing.sm,
        14 - _compareExtra,
        Spacing.sm,
        Spacing.sm,
      ),
      child: _Glide(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _summaryHead(colors, data, hidden),
            // 16dp, of which the head has already moved up 8.
            const SizedBox(height: Spacing.lg - _compareExtra),
            HeroPanel(
              bar: true,
              child: StatStrip.onBar(
                masked: hidden,
                items: [
                  StatItem(
                    'Income',
                    data.income,
                    colors.barIncome,
                    empty: data.income <= 0,
                  ),
                  StatItem(
                    'Net',
                    data.net.abs(),
                    colors.barInk,
                    negative: data.net < 0,
                  ),
                  StatItem('Per day', data.perDay, colors.barInk),
                ],
              ),
            ),
            if (review) _reviewRow(colors),
          ],
        ),
      ),
    );
  }

  /// "<Month> in review", the last line of last month's summary.
  Widget _reviewRow(AppColors colors) {
    final month = finishedMonth(_today);
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.xs),
      child: InkWell(
        key: const Key('insights-review'),
        borderRadius: AppShape.of(context).innerRadius,
        onTap: () => widget.onOpenReview?.call(_filters.account, month.start),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.minTap),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${appMonthName(month.start)} in review',
                    style: AppType.label.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.barInk,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Icon(
                  AppIcons.chevronRight,
                  size: AppIconSize.nav,
                  color: colors.barMute,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The summary above its figures: caption, amount, comparison, highlight.
  Widget _summaryHead(AppColors colors, InsightData data, bool hidden) {
    final quiet = AppType.label.copyWith(color: colors.barMute);
    final display = AppType.balance.copyWith(color: colors.barInk);
    final delta = _comparison(colors, data);
    final highlight = data.heroHighlight;
    return Padding(
      padding: const EdgeInsets.only(left: Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(data.spentCaption, style: quiet),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                // Large text leaves the caption its share of the line.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.6,
                  ),
                  child: _comparePill(colors),
                ),
              ],
            ),
          ),
          Transform.translate(
            // The button's 48dp target is 16dp higher than the button: the
            // amount moves up into it.
            offset: const Offset(0, -_compareExtra),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: Spacing.md),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: hidden
                        ? MoneyLabel(hiddenMoney(), style: display)
                        : RollingAmount(
                            value: data.spend,
                            digitsStyle: display,
                          ),
                  ),
                ),
                // Always present: the comparison exists for some periods
                // only, and its slot fades while the card glides.
                _crossfade(delta ?? const SizedBox(width: double.infinity)),
                _crossfade(
                  highlight == null
                      ? const SizedBox(width: double.infinity)
                      : Text(highlight, style: quiet),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What a 48dp target adds over the 32dp button, above and below it.
  static const double _compareExtra = (Sizes.minTap - 32) / 2;

  Future<void> _openCompare() async {
    final box = _compareKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    Haptics.selection();
    final value = await showHistoryMenu(
      context: context,
      anchorRect: rect,
      alignRight: true,
      selected: _filters.compare.label,
      items: [
        for (final mode in InsightCompare.values)
          HistoryMenuItem(value: mode.label, label: mode.label),
      ],
    );
    if (value != null && mounted) {
      _update((f) => f.copyWith(compare: InsightCompare.fromLabel(value)));
    }
  }

  /// 32dp to look at, on the panel's own fill; 48dp to touch.
  Widget _comparePill(AppColors colors) {
    return Semantics(
      button: true,
      label: 'Compare',
      child: InkResponse(
        onTap: _openCompare,
        highlightShape: BoxShape.rectangle,
        containedInkWell: true,
        borderRadius: Radii.pillRadius,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.minTap),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: ExcludeSemantics(
              child: Container(
                key: _compareKey,
                constraints: const BoxConstraints(minHeight: 32),
                padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                decoration: BoxDecoration(
                  color: colors.barPanel,
                  borderRadius: Radii.pillRadius,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(AppIcons.compare, size: 18, color: colors.barInk),
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Compare',
                          style: AppType.label.copyWith(
                            fontWeight: FontWeight.w500,
                            color: colors.barInk,
                          ),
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

  /// "↓ 7% less than last month": the change in its meaning colour.
  Widget? _comparison(AppColors colors, InsightData data) {
    final change = data.spendChange;
    if (change == null || data.previousSpend <= 0) return null;
    final pct = (change * 100).round();
    final quiet = AppType.label.copyWith(color: colors.barMute);
    if (pct == 0) {
      return Text('No change vs ${data.compareLabel}', style: quiet);
    }
    final tone = pct < 0 ? colors.barIncome : colors.barSpent;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 24),
      child: Row(
        children: [
          Icon(
            pct < 0 ? AppIcons.arrowDown : AppIcons.arrowUp,
            size: 16,
            color: tone,
          ),
          const SizedBox(width: Spacing.xs),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${pct.abs()}% ${pct < 0 ? 'less' : 'more'}',
                    style: TextStyle(fontWeight: FontWeight.w500, color: tone),
                  ),
                  TextSpan(text: ' than ${data.compareLabel}'),
                ],
              ),
              maxLines: 2,
              style: quiet,
            ),
          ),
        ],
      ),
    );
  }

  /// Filter changes cross-fade only the numbers; cards and charts stay put.
  Widget _crossfade(Widget child) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : _Metrics.numberMotion,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: _topLayout,
      child: KeyedSubtree(key: ValueKey(_filters.key), child: child),
    );
  }

  String _amount(double value, bool hidden) => moneyOrHidden(value, hidden);

  // ------------------------------------------------------------ categories

  /// Up to this many categories all show; with more, the first [_foldTo] do
  /// and the rest fold into one row and one grey slice.
  static const int _foldAbove = 6;
  static const int _foldTo = 5;
  static const String _restSlice = 'rest of the categories';

  Widget _categoryCard(
    InsightCard card,
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final entries = data.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final folds = entries.length > _foldAbove;
    final shown = folds ? entries.sublist(0, _foldTo) : entries;
    final rest = folds
        ? entries.sublist(_foldTo)
        : const <MapEntry<String, double>>[];
    final restTotal = rest.fold<double>(0, (s, e) => s + e.value);
    final slices = [
      for (final e in shown)
        HalfRingSlice(
          id: e.key,
          value: e.value,
          color: store.categoryOf(e.key).colorValue,
        ),
      if (folds)
        HalfRingSlice(
          id: _restSlice,
          value: restTotal,
          color: colors.textSecondary,
        ),
    ];
    final selected = slices.any((s) => s.id == _slice) ? _slice : null;

    // The largest part until one is picked; a picked one adds its amount.
    final centre = slices.firstWhere(
      (s) => s.id == selected,
      orElse: () => slices.first,
    );
    final ring = Padding(
      padding: const EdgeInsets.fromLTRB(
        Spacing.cardInset,
        Spacing.xs,
        Spacing.cardInset,
        Spacing.sm,
      ),
      child: _ChartEntrance(
        child: HalfRing(
          slices: slices,
          selected: selected,
          onSelect: (id) => setState(() => _slice = id),
          card: colors.card,
          center: HalfRingCentre(
            selected: selected,
            title: centre.id == _restSlice
                ? '${rest.length} more'
                : store.categoryOf(centre.id).name,
            value: centre.value,
            share: _percent(centre.value, data.spend),
            caption: selected == null ? '' : _amount(centre.value, hidden),
            hidden: hidden,
          ),
        ),
      ),
    );

    Widget row(MapEntry<String, double> e) {
      final category = store.categoryOf(e.key);
      final canOpen = e.key.isNotEmpty && widget.onOpenCategory != null;
      return ShareRow(
        key: Key('insights-category-${e.key}'),
        tint: category.colorValue,
        title: category.name,
        subtitle: _changeLine(data, e.key),
        value: e.value,
        hidden: hidden,
        share: _percent(e.value, data.spend),
        fraction: data.spend <= 0 ? 0 : e.value / data.spend,
        semanticsLabel: 'Show ${category.name} in History',
        onTap: canOpen
            ? () {
                Haptics.selection();
                widget.onOpenCategory!(e.key);
              }
            : null,
      );
    }

    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in shown) row(e),
        if (folds && !_moreCategories)
          MoreSharesRow(
            key: const Key('insights-more-categories'),
            title: '${rest.length} more categories',
            onTap: () {
              Haptics.selection();
              setState(() => _moreCategories = true);
            },
          )
        else
          for (final e in rest) row(e),
      ],
    );

    final more = folds && !_moreCategories;
    return _section(
      card,
      key: const Key('insights-where-it-went'),
      bottom: more ? Spacing.xs : Spacing.cardInset - ShareRow.padBottom,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < _sideBySide) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [ring, rows],
              );
            }
            return Row(
              children: [
                SizedBox(width: constraints.maxWidth / 2, child: ring),
                Expanded(child: rows),
              ],
            );
          },
        ),
      ],
    );
  }

  /// A card this wide puts the ring beside its rows.
  static const double _sideBySide = 640;

  /// A category against the comparison period, or null when there is none to
  /// compare with.
  String? _changeLine(InsightData data, String id) {
    if (_filters.compare == InsightCompare.off ||
        data.compareStart == null ||
        data.previousSpend <= 0) {
      return null;
    }
    return changeLine(
      now: data.byCategory[id] ?? 0,
      was: data.previousByCategory[id] ?? 0,
      than: data.compareLabel,
      newLabel: data.filters.date == 'month' ? 'New this month' : 'New',
    );
  }

  // ---------------------------------------------------------- period dates

  DateTime get _today => DateUtils.dateOnly((widget.now ?? DateTime.now)());

  static DateTime _dayBefore(DateTime d) =>
      DateTime(d.year, d.month, d.day - 1);

  bool _holdsToday(InsightData data) =>
      !_today.isBefore(DateUtils.dateOnly(data.start)) &&
      _today.isBefore(DateUtils.dateOnly(data.end));

  /// The last day the period's figures reach: its own last day, or in an
  /// open period today (a later day only when an entry is dated there).
  DateTime _lastDay(InsightData data) {
    if (!_holdsToday(data)) return _dayBefore(data.end);
    var last = _today;
    for (final key in data.byDay.keys) {
      final day = DateTime.fromMillisecondsSinceEpoch(key);
      if (day.isAfter(last)) last = day;
    }
    return last;
  }

  // ------------------------------------------------------------- cash flow

  Widget _cashFlowCard(InsightCard card, InsightData data, bool hidden) {
    final buckets = data.buckets;
    final weekly = data.weeklyBuckets;
    final last = _lastDay(data);
    String days(InsightBucket b) {
      // A week is cut to the period it is shown in.
      final from = b.start.isBefore(data.start) ? data.start : b.start;
      var to = _dayBefore(b.end);
      if (to.isAfter(last)) to = last;
      final a = appDayOfMonth(from);
      final z = appDayOfMonth(to.isBefore(from) ? from : to);
      return a == z ? '$a' : '$a–$z';
    }

    return _section(
      card,
      key: const Key('insights-cash-flow'),
      children: [
        _inset(
          _ChartEntrance(
            child: CashFlowChart(
              buckets: buckets,
              labels: [
                for (final b in buckets)
                  weekly ? days(b) : appTrendMonthShort(b.start),
              ],
              hidden: hidden,
              shrinkLabels: weekly,
            ),
          ),
        ),
      ],
    );
  }

  /// The figure a chart is about, with what it is after it.
  Widget _lead(
    AppColors colors,
    double value,
    String what,
    bool hidden,
  ) {
    final figure = AppType.figure.copyWith(color: colors.textPrimary);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Spacing.sm,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: hidden
              ? MoneyLabel(hiddenMoney(), style: figure)
              : RollingAmount(
                  value: value.abs(),
                  negative: value < 0,
                  digitsStyle: figure,
                ),
        ),
        Text(
          what,
          style: AppType.label.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- trend

  /// What the period is called in the chart's key.
  String get _periodKey => switch (_filters.date) {
    'lastMonth' => 'Last month',
    'last3' => 'Last 3 months',
    'last6' => 'Last 6 months',
    'year' => 'This year',
    'fy' => 'Fiscal year',
    'all' => 'All time',
    'custom' => 'Custom range',
    _ => 'This month',
  };

  /// [InsightData.compareLabel] as a key entry: "Previous period".
  static String _compareKeyLabel(String label) {
    final bare = label.startsWith('the ') ? label.substring(4) : label;
    return bare.isEmpty ? bare : bare[0].toUpperCase() + bare.substring(1);
  }

  Widget _trendCard(
    InsightCard card,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final projected = _filters.date == 'month' ? data.projected : null;
    final compare =
        _filters.compare != InsightCompare.off &&
        data.previousTrend.isNotEmpty &&
        data.previousSpend > 0;
    final upTo = data.elapsedDays <= 0
        ? data.trend.length
        : math.min(data.elapsedDays, data.trend.length);
    final current = data.trend.sublist(0, upTo);
    final first = DateUtils.dateOnly(data.start);
    final end = _dayBefore(data.end);
    final long = end.difference(first).inDays > 366;
    String date(DateTime d) => long ? appDayStr(d) : appDayShort(d);
    return _section(
      card,
      key: const Key('insights-trend'),
      children: [
        _inset(
          top: Spacing.sm,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _lead(
                colors,
                projected ?? data.spend,
                projected == null ? 'spent' : 'on pace for ${date(end)}',
                hidden,
              ),
              const SizedBox(height: Spacing.md),
              _ChartEntrance(
                child: TrendChart(
                  current: current,
                  days: data.trend.length,
                  previous: compare ? data.previousTrend : const <double>[],
                  projected: projected,
                  startLabel: date(first),
                  endLabel: date(end),
                ),
              ),
              const SizedBox(height: Spacing.md),
              ChartKey(
                series: [
                  (colors.accent, _periodKey, ChartMark.line),
                  if (compare)
                    (
                      colors.textSecondary,
                      _compareKeyLabel(data.compareLabel),
                      ChartMark.dashed,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------- how you pay

  Widget _payCard(
    InsightCard card,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final entries = data.byPayment.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    Widget row(int i) {
      final mode = entries[i].key;
      final label = _modeLabel(mode);
      final count = data.paymentCounts[mode] ?? 0;
      final canOpen =
          widget.onOpenPayment != null && _modes.any((m) => m.$1 == mode);
      return ShareRow(
        key: Key('insights-payment-$mode'),
        tint: colors.accent,
        title: label,
        subtitle: count == 1 ? '1 entry' : '$count entries',
        value: entries[i].value,
        hidden: hidden,
        share: _percent(entries[i].value, data.spend),
        fraction: data.spend <= 0 ? 0 : entries[i].value / data.spend,
        semanticsLabel: 'Show $label in History',
        onTap: canOpen
            ? () {
                Haptics.selection();
                widget.onOpenPayment!(mode);
              }
            : null,
      );
    }

    return _section(
      card,
      key: const Key('insights-how-you-pay'),
      bottom: Spacing.cardInset - ShareRow.padBottom,
      children: [
        _toRows,
        for (var i = 0; i < entries.length; i++) row(i),
      ],
    );
  }

  String _modeLabel(String mode) {
    for (final m in _modes) {
      if (m.$1 == mode) return m.$2;
    }
    return 'Other';
  }

  // --------------------------------------------------------------- rhythm

  Widget _rhythmCard(
    InsightCard card,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    var highest = data.rhythmBuckets.first;
    for (final b in data.rhythmBuckets) {
      if (b.spend > highest.spend) highest = b;
    }
    return _section(
      card,
      note: '6 months',
      children: [
        _inset(
          top: Spacing.sm,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _crossfade(
                _lead(colors, data.averageSavedPerMonth, 'average net', hidden),
              ),
              const SizedBox(height: Spacing.md),
              _ChartEntrance(
                child: CashFlowChart(
                  buckets: data.rhythmBuckets,
                  labels: [
                    for (final b in data.rhythmBuckets)
                      appTrendMonthShort(b.start),
                  ],
                  hidden: hidden,
                  shrinkLabels: false,
                ),
              ),
              const SizedBox(height: Spacing.sm),
              _CaptionIfItFits(
                text:
                    'Highest spend: ${_amount(highest.spend, hidden)} · '
                    '${appTrendMonthShort(highest.start)}',
                style: AppType.label.copyWith(color: colors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- loan

  Widget _loanCard(
    InsightCard card,
    AppColors colors,
    ExpenseStore store,
    bool hidden,
  ) {
    final receive = _loanTotal(
      store,
      borrowed: false,
      account: _filters.account,
    );
    final return_ = _loanTotal(
      store,
      borrowed: true,
      account: _filters.account,
    );
    final settled = receive == 0 && return_ == 0;
    return _section(
      card,
      onTap: widget.onOpenLent,
      children: [
        _inset(
          settled
              ? const EmptyState.done(
                  title: 'All settled',
                  message: 'Nothing to receive or pay back.',
                  padding: EdgeInsets.zero,
                )
              : _FigurePair(
                  _FigureTile(
                    icon: AppIcons.arrowIn,
                    tone: colors.income,
                    label: 'To receive',
                    child: _loanFigure(receive, hidden, colors.income),
                  ),
                  _FigureTile(
                    icon: AppIcons.arrowOut,
                    tone: colors.expense,
                    label: 'To pay back',
                    child: _loanFigure(return_, hidden, colors.expense),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _loanFigure(double value, bool hidden, Color color) {
    final style = AppType.value.copyWith(color: color);
    return hidden
        ? MoneyLabel(hiddenMoney(), style: style)
        : RollingAmount(value: value, digitsStyle: style);
  }

  double _loanTotal(
    ExpenseStore store, {
    required bool borrowed,
    required String account,
  }) {
    var sum = 0.0;
    for (final loan in store.ledgerLoans) {
      if (account != 'all' && loan.ledgerId != account) continue;
      if (loan.settled || loan.isBorrowed != borrowed) continue;
      sum += loan.pending;
    }
    return sum;
  }

  Widget _expenseRow(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
    Txn txn,
    bool hidden,
  ) {
    final category = store.categoryOf(txn.categoryId);
    return KeyedSubtree(
      key: Key('insights-expense-${txn.id}'),
      child: AppListRow(
        category: category,
        title: txn.note.trim().isEmpty ? category.name : txn.note,
        subtitle: '${appDayShort(txn.dateTime)} · ${category.name}',
        amount: '\u2212${moneyOrHidden(txn.amount, hidden)}',
        onTap: () => showEntryActions(context, store, txn),
      ),
    );
  }

  // -------------------------------------------------------------- optional

  Widget? _optionalCard(
    InsightCard card,
    InsightData data,
    ExpenseStore store,
    AppColors colors,
    bool hidden,
  ) {
    switch (card) {
      case InsightCard.topNotes:
        return _topList(card, data, data.byNote, colors, hidden);
      case InsightCard.topMerchants:
        return _topList(
          card,
          data,
          data.byMerchant,
          colors,
          hidden,
          of: data.spend,
          tint: colors.accent,
          // Merchants are a few of many: the bars compare them.
          toLargest: true,
        );
      case InsightCard.incomeSources:
        return _topList(
          card,
          data,
          data.byIncomeSource,
          colors,
          hidden,
          of: data.income,
          tint: colors.income,
        );
      case InsightCard.personalBusiness:
        if (_filters.account != 'all' || data.byLedger.isEmpty) return null;
        final names = <String, String>{
          for (final l in store.ledgers()) l.id: l.name,
        };
        final total = data.byLedger.values.fold<double>(0, (s, v) => s + v);
        return _section(
          card,
          bottom: Spacing.cardInset - ShareRow.padBottom,
          children: [
            _toRows,
            for (final e in data.byLedger.entries)
              _shareRow(
                names[e.key] ?? e.key,
                e.value,
                total,
                colors.accent,
                hidden,
              ),
          ],
        );
      case InsightCard.weekday:
        if (data.expenseCount == 0) return null;
        const labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
        var busiest = 0;
        for (var i = 1; i < 7; i++) {
          if (data.byWeekday[i] > data.byWeekday[busiest]) busiest = i;
        }
        return _section(
          card,
          children: [
            _inset(
              _ChartEntrance(
                child: CashFlowChart(
                  // Seven sums, not dates: the chart only reads the figures.
                  buckets: [
                    for (var i = 0; i < 7; i++)
                      InsightBucket(
                        start: data.start,
                        end: data.end,
                        spend: data.byWeekday[i],
                        income: 0,
                      ),
                  ],
                  labels: labels,
                  current: busiest,
                  hidden: hidden,
                  shrinkLabels: true,
                  axis: false,
                ),
              ),
            ),
          ],
        );
      case InsightCard.noSpend:
        String days(int n) => n == 1 ? '1 day' : '$n days';
        Widget figure(String label, int n) => _FigureTile(
          tone: colors.accent,
          label: label,
          child: Text(
            days(n),
            style: AppType.value.copyWith(color: colors.textPrimary),
          ),
        );
        return _section(
          card,
          note: _filters.date == 'month' || _filters.date == 'lastMonth'
              ? appMonthName(data.start)
              : null,
          children: [
            _inset(
              _FigurePair(
                figure(
                  _holdsToday(data) ? 'So far' : 'In all',
                  data.totalDays - data.spendDays,
                ),
                figure('Longest streak', data.longestNoSpendStreak),
              ),
            ),
          ],
        );
      case InsightCard.recurring:
        if (data.recurring.isEmpty) return null;
        return _section(
          card,
          note: '6 months',
          bottom: Spacing.cardRows,
          children: [
            _toRows,
              for (final r in data.recurring)
                _valueRow(
                  colors,
                  r.name,
                  '${_amount(r.perMonth, hidden)} / mo',
                  caption: '${r.months} of ${r.window} months',
                ),
          ],
        );
      case InsightCard.biggestDay:
        final big = data.biggestDay;
        if (big == null) return null;
        return _section(
          card,
          bottom: Spacing.cardRows,
          children: [
            _toRows,
              _valueRow(
                colors,
                appDayHead(
                  big.day,
                  sameYear: big.day.year == DateTime.now().year,
                ),
                _amount(big.amount, hidden),
              ),
          ],
        );
      case InsightCard.loanAgeing:
        final loan = _oldestOpenLoan(store);
        if (loan == null) return null;
        final lent = DateTime.fromMillisecondsSinceEpoch(loan.dateLent);
        final days = DateUtils.dateOnly(DateTime.now())
            .difference(DateUtils.dateOnly(lent))
            .inDays;
        return _section(
          card,
          bottom: Spacing.cardRows,
          children: [
            _toRows,
              _valueRow(
                colors,
                loan.person,
                days == 1 ? '1 day' : '$days days',
                caption:
                    '${loan.isBorrowed ? 'Borrowed' : 'Lent'} ${appDayShort(lent)}',
              ),
          ],
        );
      case InsightCard.events:
        if (data.byEvent.isEmpty) return null;
        final names = <String, String>{
          for (final p in store.projects) p.id: p.name,
        };
        return _section(
          card,
          bottom: Spacing.cardRows,
          children: [
            _toRows,
            for (final e in data.byEvent.entries)
              _valueRow(
                colors,
                names[e.key] ?? e.key,
                _amount(e.value, hidden),
              ),
          ],
        );
      default:
        return null;
    }
  }

  /// The biggest [_listRows] of [totals]; "Show all" opens the rest in place.
  /// With a whole to be parts [of], each has its share and a bar.
  Widget? _topList(
    InsightCard card,
    InsightData data,
    Map<String, double> totals,
    AppColors colors,
    bool hidden, {
    double of = 0,
    Color? tint,
    bool toLargest = false,
  }) {
    final rows = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (rows.isEmpty) return null;
    final shown = _shownAll.contains(card) ? rows : rows.take(_listRows);
    return _section(
      card,
      action: _headerAction(card, data),
      bottom: tint == null
          ? Spacing.cardRows
          : Spacing.cardInset - ShareRow.padBottom,
      children: [
        _toRows,
        for (final e in shown)
          tint == null
              ? _valueRow(colors, e.key, _amount(e.value, hidden))
              : _shareRow(
                  e.key,
                  e.value,
                  of,
                  tint,
                  hidden,
                  full: toLargest ? rows.first.value : of,
                ),
      ],
    );
  }

  /// A part that opens nothing. Its bar is measured against [full].
  Widget _shareRow(
    String name,
    double value,
    double of,
    Color tint,
    bool hidden, {
    double? full,
  }) {
    final whole = full ?? of;
    return ShareRow(
      tint: tint,
      title: name,
      value: value,
      hidden: hidden,
      share: _percent(value, of),
      fraction: whole <= 0 ? 0 : value / whole,
    );
  }

  /// Label (and an optional caption under it) on the left, a value on the
  /// right: 44dp, or 52dp with a caption.
  Widget _valueRow(
    AppColors colors,
    String label,
    String value, {
    String? caption,
  }) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: Spacing.tapCompact),
    child: Padding(
      padding: EdgeInsets.symmetric(
        horizontal: Spacing.cardInset,
        vertical: caption == null ? Spacing.sm : 5,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.value.copyWith(color: colors.textPrimary),
                ),
                if (caption != null)
                  Text(
                    caption,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(color: colors.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(width: Spacing.md),
          // Align fills the flexible half so the figure ends on the card's
          // right inset, like every other amount column.
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: MoneyLabel(
                  value,
                  style: AppType.value.copyWith(color: colors.textPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  // -------------------------------------------------------------- customize

  Widget _customizeButton() => Center(
    child: TonalPillButton(
      icon: AppIcons.tune,
      label: 'Edit insights',
      onPressed: () {
        Haptics.selection();
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const EditInsightsScreen()),
        );
      },
    ),
  );

  // ---------------------------------------------------------------- export

  Widget _shareButton(
    BuildContext context,
    ExpenseStore store,
    InsightData data,
  ) {
    return AppPopupMenu(
      tooltip: 'Share report',
      icon: AppIcons.share,
      buttonBuilder: (context, open, toggle) => TopBarAction(
        key: const Key('insights-share-button'),
        icon: Icons.ios_share,
        tooltip: 'Share report',
        onPressed: toggle,
        open: open,
      ),
      items: [
        PopupItem(
          icon: Icons.image_outlined,
          label: 'Share as image',
          onTap: () => _export(context, store, data, pdf: false),
        ),
        PopupItem(
          icon: Icons.picture_as_pdf_outlined,
          label: 'Save as PDF',
          onTap: () => _export(context, store, data, pdf: true),
        ),
        PopupItem(
          icon: Icons.checklist_outlined,
          label: 'Choose sections',
          dividerBefore: true,
          onTap: () => _chooseSections(context, store),
        ),
      ],
    );
  }

  List<InsightCard> _reportSections(ExpenseStore store, InsightData data) {
    final wanted = store.insightReportSections.toSet();
    return InsightCard.values.where((c) {
      if (c == InsightCard.summary || !wanted.contains(c.id)) return false;
      return switch (c) {
        // Not part of the shared report.
        InsightCard.summary || InsightCard.calendar => false,
        InsightCard.cashFlow => data.buckets.isNotEmpty,
        InsightCard.whereItWent => data.byCategory.isNotEmpty,
        InsightCard.trend => data.spendDays >= 5,
        InsightCard.movers =>
          _filters.compare != InsightCompare.off &&
              data.previousSpend > 0 &&
              data.movers.isNotEmpty,
        InsightCard.rhythm => data.rhythmBuckets.isNotEmpty,
        InsightCard.loans => store.loans.isNotEmpty,
        InsightCard.largest => data.topExpenses.isNotEmpty,
        InsightCard.howYouPay => data.byPayment.isNotEmpty,
        InsightCard.topNotes => data.byNote.isNotEmpty,
        InsightCard.topMerchants => data.byMerchant.isNotEmpty,
        InsightCard.weekday => data.expenseCount > 0,
        InsightCard.incomeSources => data.byIncomeSource.isNotEmpty,
        InsightCard.personalBusiness =>
          _filters.account == 'all' && data.byLedger.isNotEmpty,
        InsightCard.noSpend => data.totalDays > data.spendDays,
        InsightCard.recurring => data.recurring.isNotEmpty,
        InsightCard.biggestDay => data.biggestDay != null,
        InsightCard.loanAgeing => _oldestOpenLoanLine(store) != null,
        InsightCard.events => data.byEvent.isNotEmpty,
      };
    }).toList();
  }

  InsightReportInfo _reportInfo(ExpenseStore store, InsightData data) {
    return InsightReportInfo(
      data: data,
      hidden: store.hideBalance,
      accountLabel: _accountLabel(store),
      toReceive: _loanTotal(store, borrowed: false, account: _filters.account),
      toReturn: _loanTotal(store, borrowed: true, account: _filters.account),
      accent:
          Theme.of(context).extension<AppColors>()?.accent ??
          DesignTokens.lightAccent,
      generatedAt: DateTime.now(),
      loanAgeingLine: _oldestOpenLoanLine(store),
    );
  }

  /// The oldest loan still open in the shown books; null when there is none.
  Loan? _oldestOpenLoan(ExpenseStore store) {
    final loans = store.ledgerLoans.where((l) => !l.settled).toList()
      ..sort((a, b) => a.dateLent.compareTo(b.dateLent));
    return loans.isEmpty ? null : loans.first;
  }

  /// One line for the exported report; no loan, no card.
  String? _oldestOpenLoanLine(ExpenseStore store) {
    final oldest = _oldestOpenLoan(store);
    if (oldest == null) return null;
    return '${oldest.person} · '
        '${dayStr(DateTime.fromMillisecondsSinceEpoch(oldest.dateLent))}';
  }

  Future<void> _export(
    BuildContext context,
    ExpenseStore store,
    InsightData data, {
    required bool pdf,
  }) async {
    final info = _reportInfo(store, data);
    final sections = _reportSections(store, data);
    _busy(true);
    try {
      if (pdf) {
        await InsightExporter.sharePdf(context, info: info, sections: sections);
      } else {
        await InsightExporter.shareImage(
          context,
          info: info,
          sections: sections,
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.show(context, 'Could not create the report.');
      }
    } finally {
      _busy(false);
    }
  }

  void _busy(bool active) {
    if (!mounted) return;
    if (active) {
      if (_busyEntry != null) return;
      final entry = OverlayEntry(
        builder: (_) => Positioned(
          top: MediaQuery.sizeOf(context).height * 0.12,
          right: Spacing.screen,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.all(Spacing.sm),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface2,
                borderRadius: AppShape.of(context).cornerRadius(Radii.card),
              ),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.of(context).accent,
                ),
              ),
            ),
          ),
        ),
      );
      Overlay.of(context).insert(entry);
      _busyEntry = entry;
    } else {
      _busyEntry?.remove();
      _busyEntry = null;
    }
  }

  Future<void> _chooseSections(BuildContext context, ExpenseStore store) async {
    Haptics.selection();
    final selected = store.insightReportSections.toSet();
    // Done keeps the choice; swiping the sheet away keeps the old one.
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => FormSheetShell(
          title: 'Choose sections',
          subtitle: 'Cards in the shared report',
          footer: FormSheetFooter(
            cta: 'Done',
            enabled: true,
            showCancel: false,
            saveKey: const Key('report-sections-done'),
            onSave: () => Navigator.of(ctx).pop(true),
          ),
          children: [
            for (final card in InsightCard.values)
              if (card != InsightCard.summary && card != InsightCard.calendar)
                _sectionSwitchRow(
                  ctx,
                  card,
                  selected.contains(card.id),
                  () => setSheetState(() {
                    if (selected.contains(card.id)) {
                      selected.remove(card.id);
                    } else {
                      selected.add(card.id);
                    }
                  }),
                ),
          ],
        ),
      ),
    );
    if (done == true) store.setInsightReportSections(selected.toList());
  }

  Widget _sectionSwitchRow(
    BuildContext context,
    InsightCard card,
    bool on,
    VoidCallback onTap,
  ) {
    final colors = AppColors.of(context);
    return Semantics(
      toggled: on,
      label: card.title,
      child: ExcludeSemantics(
        child: InkWell(
          key: Key('report-section-${card.id}'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.minTap),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    card.title,
                    style: AppType.body.copyWith(
                      fontSize: 15,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Switch(value: on, onChanged: (_) {}),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- widgets

String _percent(double value, double total) {
  if (total <= 0) return '0%';
  final pct = value / total * 100;
  if (pct > 0 && pct < 1) return '<1%';
  return '${pct.round()}%';
}

/// Two figures side by side, as high as the taller one.
class _FigurePair extends StatelessWidget {
  const _FigurePair(this.left, this.right);

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: left),
        const SizedBox(width: Spacing.sm),
        Expanded(child: right),
      ],
    ),
  );
}

/// A label over a figure on a tint of its [tone], with or without an [icon].
class _FigureTile extends StatelessWidget {
  const _FigureTile({
    required this.tone,
    required this.label,
    required this.child,
    this.icon,
  });

  final Color tone;
  final String label;
  final Widget child;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final glyph = icon;
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: EdgeInsets.symmetric(
        horizontal: glyph == null ? Spacing.lg : Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.11),
        borderRadius: AppShape.of(context).innerRadius,
      ),
      child: Row(
        children: [
          if (glyph != null) ...[
            AppIconTile(
              style: AppIconTiles.smallRound,
              tint: tone,
              alwaysFilled: true,
              child: AppIcon(glyph, size: 18, color: tone),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: AppType.label.copyWith(
                      color: AppColors.of(context).textSecondary,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: child,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Switcher layout where the new child alone sets the size and the leaving
/// one fades on top of it, so a parent [AnimatedSize] glides at once.
Widget _topLayout(Widget? current, List<Widget> previous) => Stack(
  alignment: Alignment.topLeft,
  fit: StackFit.passthrough,
  clipBehavior: Clip.none,
  children: [
    for (final w in previous) Positioned(top: 0, left: 0, right: 0, child: w),
    ?current,
  ],
);

/// One card's place in the list. When its content comes or goes (a period
/// that has no forecast or rhythm) the card fades while the slot glides its
/// height open or shut: 300 ms on the pill's release curve, top aligned, no
/// bounce. A card that stays keeps its state; its own height changes glide
/// inside the card ([_Glide]). Reduced motion: it just appears.
class _CardSlot extends StatelessWidget {
  const _CardSlot({super.key, this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: Motion.of(context, _Metrics.dataMotion),
      switchInCurve: PillTrack.curve,
      switchOutCurve: PillTrack.curve.flipped,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          child: child,
          // A size transition that cuts only while it moves: at rest the
          // card's shadow is whole.
          builder: (context, child) => ClipRect(
            clipBehavior: animation.isCompleted ? Clip.none : Clip.hardEdge,
            child: Align(
              alignment: Alignment.topLeft,
              heightFactor: animation.value,
              child: child,
            ),
          ),
        ),
      ),
      layoutBuilder: _topLayout,
      child: child == null
          ? const SizedBox(width: double.infinity)
          : KeyedSubtree(key: const ValueKey('card'), child: child!),
    );
  }
}

/// Glides its child's height to a new one: 300 ms, release curve, top
/// aligned. Reduced motion: no animation (a zero-length AnimatedSize would
/// re-dirty its own layout).
class _Glide extends StatelessWidget {
  const _Glide({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return AnimatedSize(
      alignment: Alignment.topCenter,
      duration: _Metrics.dataMotion,
      curve: PillTrack.curve,
      child: child,
    );
  }
}

/// Cards fade in and slide up 8dp once, 30ms apart in page order.
class _CardEntrance extends StatefulWidget {
  const _CardEntrance({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_CardEntrance> createState() => _CardEntranceState();
}

class _CardEntranceState extends State<_CardEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _Metrics.cardMotion,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else {
      Future<void>.delayed(_Metrics.stagger * widget.index, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = Curves.easeOut.transform(_controller.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 8),
          child: child,
        ),
      );
    },
  );
}

/// Charts animate once with a soft fade/scale; number changes do not replay it.
class _ChartEntrance extends StatefulWidget {
  const _ChartEntrance({required this.child});

  final Widget child;

  @override
  State<_ChartEntrance> createState() => _ChartEntranceState();
}

class _ChartEntranceState extends State<_ChartEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _Metrics.chartMotion,
  );

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      final t = Curves.easeOut.transform(_controller.value);
      return Opacity(
        opacity: t,
        child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
      );
    },
  );
}

/// Keeps the filter row directly under the collapsing title while scrolled.
class _PinnedPillsDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedPillsDelegate({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  bool shouldRebuild(covariant _PinnedPillsDelegate old) =>
      old.height != height || old.child != child;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => child;
}

/// A muted caption that is left out entirely when it cannot fit on one line.
class _CaptionIfItFits extends StatelessWidget {
  const _CaptionIfItFits({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style.inFont(context)),
          maxLines: 1,
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        if (painter.didExceedMaxLines) return const SizedBox.shrink();
        return MoneyLabel(text, maxLines: 1, style: style);
      },
    );
  }
}

/// Insights' loading placeholder: the summary card, then a card, on the same
/// 20dp edges as the real page.
class _InsightsSkeleton extends StatelessWidget {
  const _InsightsSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LoadingScreenFrame(
      children: [
        LoadingBlock(height: 236, radius: Radii.card),
        SizedBox(height: Spacing.block),
        LoadingBlock(height: 200, radius: Radii.card),
      ],
    );
  }
}
