import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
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
import '../widgets/empty_state.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/account_icon.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_screen.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/category_icon.dart';
import '../widgets/entry_actions.dart';
import '../widgets/filter_clear_chip.dart';
import '../widgets/hide_amounts_action.dart';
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
import '../widgets/section_header.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/spending_calendar.dart';
import '../widgets/top_bar_action.dart';
import '../widgets/money_label.dart';

/// One vertical rhythm for the whole page: 20 gutters, 12 title→card,
/// 32 card→next title, 12/16 inside cards, 24 under the pinned pill row.
/// The pinned-header sliver already reserves 8dp below the pills, so the
/// explicit spacer is 16dp to give a true 24dp visual gap.
abstract final class _Metrics {
  static const double side = 20;
  static const double cardPad = 20;
  static const double inside = 12;
  static const double insideWide = 16;
  static const double headingToCard = 12;
  static const double columnGap = 32;
  /// The pinned header keeps [TopBarTokens.pinnedStripGap] below the pills;
  /// this spacer makes up the rest of the 24dp gap to the first card.
  static const double pillToContent =
      Spacing.block - TopBarTokens.pinnedStripGap;

  /// How far the list scrolls, once the bar has collapsed, before the pills
  /// pin: the title gap plus the period tabs' slot under the bar.
  static const double tuck =
      TopBarTokens.titleToFirstSection + TopBarTokens.collapsedHeight;
  static const double bottomExtra = 24;
  static const double pillRowHeight = AppFilterChip.height;
  static const double periodToPills = Spacing.block;
  static const double display = 38;
  static const double body = 15;
  static const double bodySmall = 14;
  static const double caption = 13;
  static const double captionSmall = 12;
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
    ScrollActivityScope.maybeOf(
      context,
    )?.hold(_Metrics.dataMotion + const Duration(milliseconds: 100));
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
    final base = key.substring(0, key.indexOf('|', key.indexOf('|', key.indexOf('|') + 1) + 1));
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
    final resetKey =
        '${_filters.key}|${appCalendar.id}|${month.month.index}';
    if (resetKey != _calendarPickKey) {
      _calendarPickKey = resetKey;
      _calendarPick = null;
    }
    final openDay = widget.onOpenDay;
    return _section(
      InsightCard.calendar,
      colors,
      _insightCard(
        padding: const EdgeInsets.fromLTRB(
          _Metrics.insideWide,
          _Metrics.insideWide,
          _Metrics.insideWide,
          Spacing.xs,
        ),
        child: SpendingCalendar(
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
      ),
      trailing: Text(
        appMonthName(month.month.start),
        style: AppType.caption.copyWith(
          fontSize: _Metrics.captionSmall,
          color: colors.textSecondary,
        ),
      ),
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

  /// The "See all" row of a section is 48dp tall; the extra over a plain
  /// title row is taken from the gaps around it (as Home's Recent does).
  double _actionExtra(InsightCard card) =>
      card == InsightCard.largest && widget.onOpenLargest != null
      ? SectionHeader.extraEach(Sizes.minTap)
      : 0;

  Widget _buildLoaded(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    final now = (widget.now ?? DateTime.now)();
    final data = _data(store, now);
    final hidden = store.hideBalance;
    final layout = store.insightLayout;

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
          // The summary is the one card without a title of its own.
          final gap = !anyBefore
              ? 0.0
              : setting.card == InsightCard.summary
              ? Spacing.block
              : Spacing.section - _actionExtra(setting.card);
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
              // The gap under the title scrolls away with the page, so the
              // pinned pills keep only the shared strip gap under the bar.
              const SliverToBoxAdapter(
                child: SizedBox(height: TopBarTokens.titleToFirstSection),
              ),
              SliverPersistentHeader(
                pinned: true,
                floating: true,
                delegate: _PinnedPillsDelegate(
                  height:
                      DesignTokens.segmentedHeight +
                      _Metrics.periodToPills +
                      _Metrics.pillRowHeight +
                      TopBarTokens.pinnedStripGap,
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
                        SizedBox(
                          key: const Key('insights-pills'),
                          height: _Metrics.pillRowHeight,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: _Metrics.side,
                            ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _pillRow(colors, store),
                            ),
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
                    const SizedBox(height: Spacing.section),
                    _CardEntrance(
                      index: cardIndex,
                      child: _customizeRow(colors),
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
      _filters = InsightFilters(
        account: _defaultAccount(store),
      );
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
            return _insightCard(
              child: EmptyState(
                icon: AppIcons.pieChart,
                title: 'No insights yet',
                message: 'Add an entry to see where your money goes.',
                actionLabel: widget.onAdd == null ? null : 'Add transaction',
                onAction: widget.onAdd,
                padding: const EdgeInsets.symmetric(vertical: Spacing.md),
              ),
            );
          }
          return _insightCard(
            child: EmptyState(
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
        return _section(
          card,
          colors,
          _insightCard(
            child: _ChartEntrance(
              child: _Bars(
                buckets: data.buckets,
                colors: colors,
                hidden: hidden,
                height: 160,
              ),
            ),
          ),
        );
      case InsightCard.calendar:
        return _calendarCard(context, store, colors, hidden);
      case InsightCard.whereItWent:
        if (data.byCategory.isEmpty) return null;
        return _section(
          card,
          colors,
          _categoryCard(store, data, colors, hidden),
        );
      case InsightCard.trend:
        if (data.spendDays < 5) return null;
        final forecast = _filters.date == 'month' && data.projected != null;
        return _section(
          card,
          colors,
          _insightCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _ChartEntrance(
                  child: _TrendChart(
                    data: data,
                    colors: colors,
                    hidden: hidden,
                    forecast: forecast,
                    compare:
                        _filters.compare != InsightCompare.off &&
                        data.previousTrend.isNotEmpty &&
                        data.previousSpend > 0,
                  ),
                ),
                const SizedBox(height: _Metrics.inside),
                Text(
                  'Cumulative spend, ${data.periodLabel}',
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.captionSmall,
                    color: colors.textSecondary,
                  ),
                ),
                if (forecast) ...[
                  const SizedBox(height: _Metrics.inside),
                  _crossfade(
                    MoneyLabel(
                      'On pace for ${_amount(data.projected!, hidden)} by month end',
                      style: AppType.caption.copyWith(
                        fontSize: _Metrics.captionSmall,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      case InsightCard.movers:
        if (_filters.compare == InsightCompare.off ||
            data.previousSpend <= 0 ||
            data.movers.isEmpty) {
          return null;
        }
        return _section(
          card,
          colors,
          AppCard.group(
            children: [
              for (final m in data.movers.take(3))
                _row48(
                  Row(
                    children: [
                      CategoryIcon(
                        category: store.categoryOf(m.id),
                        size: 20,
                        // The row has no tint of its own: the floor runs against
                        // the card it is painted on.
                        color: glyphColorOnTile(
                          Color(m.color),
                          colors.card,
                          Theme.of(context).brightness,
                        ),
                      ),
                      const SizedBox(width: _Metrics.inside),
                      Expanded(
                        child: Text(
                          m.name,
                          style: AppType.body.copyWith(
                            fontSize: _Metrics.bodySmall,
                          ),
                        ),
                      ),
                      Text(
                        '${m.change! < 0 ? '↓' : '↑'} '
                        '${(m.change!.abs() * 100).round()}%',
                        style: AppType.amount.copyWith(
                          color: m.change! < 0 ? colors.income : colors.expense,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case InsightCard.howYouPay:
        if (data.byPayment.isEmpty) return null;
        return _section(card, colors, _payCard(store, data, colors, hidden));
      case InsightCard.rhythm:
        // For six months or longer, Cash flow already draws the same
        // monthly bars; the six-month view only adds context to short ones.
        if (data.rhythmBuckets.isEmpty ||
            const {'last6', 'year', 'fy', 'all'}.contains(_filters.date)) {
          return null;
        }
        return _section(
          card,
          colors,
          _rhythmCard(data, colors, hidden),
          trailing: Text(
            '6 months',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
              color: colors.textSecondary,
            ),
          ),
        );
      case InsightCard.loans:
        if (store.loans.isEmpty) return null;
        return _loanCard(card, colors, store, hidden);
      case InsightCard.largest:
        if (data.topExpenses.isEmpty) return null;
        return _section(
          card,
          colors,
          AppCard.group(
            children: [
              for (final t in data.topExpenses.take(5))
                _expenseRow(context, colors, store, t, hidden),
            ],
          ),
          trailing: widget.onOpenLargest == null
              ? null
              : SectionHeaderAction(
                  'See all',
                  onPressed: () {
                    Haptics.selection();
                    widget.onOpenLargest!(data);
                  },
                ),
        );
      default:
        return _optionalCard(card, data, store, colors, hidden);
    }
  }

  Widget _section(
    InsightCard card,
    AppColors colors,
    Widget child, {
    Widget? trailing,
  }) {
    final extra = trailing is SectionHeaderAction
        ? SectionHeader.extraEach(Sizes.minTap)
        : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          card.title,
          trailing: trailing,
          minHeight: trailing is SectionHeaderAction ? Sizes.minTap : 0,
        ),
        SizedBox(height: _Metrics.headingToCard - extra),
        child,
      ],
    );
  }

  Widget _summaryCard(AppColors colors, InsightData data, bool hidden) {
    final displayStyle = AppType.heroAmount.copyWith(
      fontSize: _Metrics.display,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.2,
      color: colors.textPrimary,
    );
    final delta = _comparison(colors, data);
    final highlight = data.heroHighlight;
    return _insightCard(
      key: const Key('insights-summary-card'),
      // The Compare chip's row is a 48dp target: 6dp come off the top
      // padding and the gap below, so the card measures as before.
      padding: const EdgeInsets.fromLTRB(
        _Metrics.cardPad,
        _Metrics.cardPad - _compareExtra,
        _Metrics.cardPad,
        _Metrics.cardPad,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Spent in ${data.periodLabel}',
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.caption,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              _comparePill(colors),
            ],
          ),
          const SizedBox(height: _Metrics.inside - _compareExtra),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: hidden
                ? MoneyLabel(hiddenMoney(), style: displayStyle)
                : RollingAmount(value: data.spend, digitsStyle: displayStyle),
          ),
          // Always present: the comparison line exists for some periods
          // only, and its slot fades while the card glides to the new height.
          _crossfade(
            delta == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: _Metrics.inside),
                    child: delta,
                  ),
          ),
          _crossfade(
            highlight == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: _Metrics.inside),
                    child: Text(
                      highlight,
                      style: AppType.caption.copyWith(
                        fontSize: _Metrics.captionSmall,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: _Metrics.insideWide),
          Divider(height: 1, thickness: 1, color: colors.hairline),
          const SizedBox(height: _Metrics.insideWide),
          Row(
            children: [
              _miniStat(
                colors,
                'Income',
                data.income <= 0 ? null : data.income,
                colors.income,
                hidden,
              ),
              _miniStat(
                colors,
                'Net',
                data.net.abs(),
                data.net < 0 ? colors.expense : colors.income,
                hidden,
                negative: data.net < 0,
              ),
              _miniStat(
                colors,
                'Per day',
                data.perDay,
                colors.textPrimary,
                hidden,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// What a 48dp row adds over the 36dp chip, above and below it.
  static const double _compareExtra = (Sizes.minTap - AppFilterChip.height) / 2;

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

  /// The chip keeps its 36dp look; the tap area and the screen-reader node
  /// around it are 48dp.
  Widget _comparePill(AppColors colors) {
    final active = _filters.compare != InsightCompare.off;
    return Semantics(
      button: true,
      label: 'Compare',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _openCompare,
        child: SizedBox(
          height: Sizes.minTap,
          child: Center(
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: AppFilterChip(
                  key: _compareKey,
                  label: 'Compare',
                  active: active,
                  leadingIcon: AppIcons.compare,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget? _comparison(AppColors colors, InsightData data) {
    final change = data.spendChange;
    if (change == null || data.previousSpend <= 0) return null;
    final pct = (change * 100).round();
    final color = pct == 0
        ? colors.textSecondary
        : (pct < 0 ? colors.income : colors.expense);
    final copy = pct == 0
        ? 'No change vs ${data.compareLabel}'
        : '${pct.abs()}% ${pct < 0 ? 'less' : 'more'} than ${data.compareLabel}';
    return Text(
      copy,
      maxLines: 2,
      style: AppType.caption.copyWith(fontSize: _Metrics.caption, color: color),
    );
  }

  Widget _miniStat(
    AppColors colors,
    String label,
    double? value,
    Color color,
    bool hidden, {
    bool negative = false,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: _Metrics.inside),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: value == null
                ? Text(
                    '—',
                    style: AppType.statValue.copyWith(
                      fontSize: _Metrics.body,
                      color: colors.textSecondary,
                    ),
                  )
                : hidden
                ? MoneyLabel(
                    hiddenMoney(),
                    style: AppType.statValue.copyWith(
                      fontSize: _Metrics.body,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  )
                : RollingAmount(
                    value: value,
                    negative: negative,
                    digitsStyle: AppType.statValue.copyWith(
                      fontSize: _Metrics.body,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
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

  Widget _categoryCard(
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final entries = data.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final slices = <_Slice>[
      for (final e in entries)
        _Slice(
          label: store.categoryOf(e.key).name,
          value: e.value,
          color: _calmColor(store.categoryOf(e.key).colorValue, colors),
          id: e.key,
        ),
    ];
    final top = slices.first;
    return _insightCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ring = _ChartEntrance(
            child: _Ring(
              slices: slices,
              colors: colors,
              topName: top.label,
              topPercent: _percent(top.value, data.spend),
            ),
          );
          final legend = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < math.min(5, slices.length); i++) ...[
                if (i > 0) _legendDivider(colors),
                _legendRow(
                  slices[i],
                  data.spend,
                  colors,
                  hidden,
                  canOpen:
                      slices[i].id.isNotEmpty && widget.onOpenCategory != null,
                  semanticsLabel: 'Show ${slices[i].label} in History',
                  onTap: () {
                    Haptics.selection();
                    widget.onOpenCategory!(slices[i].id);
                  },
                ),
              ],
            ],
          );
          if (constraints.maxWidth < 520) {
            return Column(
              children: [
                ring,
                const SizedBox(height: _Metrics.insideWide),
                legend,
              ],
            );
          }
          return Row(
            children: [
              ring,
              const SizedBox(width: _Metrics.columnGap),
              Expanded(child: legend),
            ],
          );
        },
      ),
    );
  }

  /// Hairline between legend rows, indented to the text (past the 8dp dot
  /// and its 10dp gap), as Home's category rows.
  Widget _legendDivider(AppColors colors) =>
      Divider(height: 1, thickness: 1, indent: 18, color: colors.hairline);

  /// One legend row: a 48dp target with the dot, name, share, amount and, when
  /// it opens something, a chevron.
  Widget _legendRow(
    _Slice slice,
    double total,
    AppColors colors,
    bool hidden, {
    bool canOpen = false,
    VoidCallback? onTap,
    String? label,
    String? semanticsLabel,
  }) {
    return Semantics(
      button: canOpen,
      label: canOpen ? semanticsLabel : null,
      child: InkWell(
        onTap: canOpen ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.minTap),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: slice.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label ?? slice.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(fontSize: 14),
                ),
              ),
              Text(
                _percent(slice.value, total),
                style: AppType.caption.copyWith(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: Spacing.md),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: hidden
                      ? MoneyLabel(
                          _amount(slice.value, hidden),
                          style: AppType.amount.copyWith(fontSize: 14),
                        )
                      : RollingAmount(
                          value: slice.value,
                          digitsStyle: AppType.amount.copyWith(fontSize: 14),
                        ),
                ),
              ),
              if (canOpen) ...[
                const SizedBox(width: _Metrics.inside),
                Icon(
                  AppIcons.chevronRight,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------- how you pay

  static const _payColors = [
    DesignTokens.chartPayment1,
    DesignTokens.chartPayment2,
    DesignTokens.chartPayment3,
    DesignTokens.chartPayment4,
    DesignTokens.chartPayment5,
  ];

  Widget _payCard(
    ExpenseStore store,
    InsightData data,
    AppColors colors,
    bool hidden,
  ) {
    final entries = data.byPayment.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    Color tone(int i) => _calmColor(_payColors[i % _payColors.length], colors);
    return _insightCard(
      key: const Key('insights-how-you-pay'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              // stretch: a childless ColoredBox takes the smallest height its
              // Row allows, which is 0 when the Row only loosens it, so the
              // bar never showed.
              child: _Tweened<List<double>>(
                value: [for (final e in entries) e.value / data.spend],
                lerp: _lerpShares,
                builder: (context, shares) => Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < shares.length; i++) ...[
                      // The gap grows with the segment, so a segment arriving
                      // from nothing does not jump the others.
                      if (i > 0)
                        SizedBox(width: 3 * math.min(1.0, shares[i] * 50)),
                      Expanded(
                        flex: math.max(1, (shares[i] * 10000).round()),
                        child: ColoredBox(color: tone(i)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) _legendDivider(colors),
            _legendRow(
              _Slice(
                label: _modeLabel(entries[i].key),
                id: entries[i].key,
                value: entries[i].value,
                color: tone(i),
              ),
              data.spend,
              colors,
              hidden,
              canOpen:
                  widget.onOpenPayment != null &&
                  _modes.any((m) => m.$1 == entries[i].key),
              semanticsLabel: 'Show ${_modeLabel(entries[i].key)} in History',
              onTap: () {
                Haptics.selection();
                widget.onOpenPayment!(entries[i].key);
              },
            ),
          ],
        ],
      ),
    );
  }

  String _modeLabel(String mode) {
    for (final m in _modes) {
      if (m.$1 == mode) return m.$2;
    }
    return 'Other';
  }

  // --------------------------------------------------------------- rhythm

  Widget _rhythmCard(InsightData data, AppColors colors, bool hidden) {
    var highest = data.rhythmBuckets.first;
    for (final b in data.rhythmBuckets) {
      if (b.spend > highest.spend) highest = b;
    }
    final average = data.averageSavedPerMonth;
    final numberStyle = AppType.statValue.copyWith(
      fontSize: 24,
      fontWeight: FontWeight.w600,
      color: average < 0 ? colors.expense : colors.income,
    );
    return _insightCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Average net',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.caption,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: _Metrics.inside),
          _crossfade(
            RichText(
              text: TextSpan(
                children: [
                  hidden
                      ? maskedSpan(
                          hiddenMoney(),
                          numberStyle.fontSize ?? 14,
                          style: numberStyle,
                        )
                      : TextSpan(
                          text: '${displaySymbol()} ${moneyNumber(average)}',
                          style: numberStyle,
                        ),
                  TextSpan(
                    text: ' / month',
                    style: AppType.caption.copyWith(
                      fontSize: _Metrics.caption,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: _Metrics.insideWide),
          _ChartEntrance(
            child: _Bars(
              buckets: data.rhythmBuckets,
              colors: colors,
              hidden: hidden,
              height: 136,
            ),
          ),
          const SizedBox(height: _Metrics.inside),
          _CaptionIfItFits(
            text:
                'Highest spend: ${_amount(highest.spend, hidden)} · '
                '${appTrendMonthShort(highest.start)}',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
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
    final content = _insightCard(
      onTap: widget.onOpenLent,
      child: settled
          ? const EmptyState.done(
              title: 'All settled',
              message: 'Nothing to receive or pay back.',
              padding: EdgeInsets.symmetric(vertical: Spacing.md),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _loanRow('To receive', receive, hidden, colors.income),
                const SizedBox(height: _Metrics.inside),
                _loanRow('To pay back', return_, hidden, colors.expense),
              ],
            ),
    );
    return _section(card, colors, content);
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

  Widget _loanRow(String label, double value, bool hidden, Color color) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: AppType.body.copyWith(
            fontSize: DesignTokens.insightsLoanLabelSize,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      if (hidden)
        MoneyLabel(
          _amount(value, hidden),
          style: AppType.statValue.copyWith(
            fontSize: DesignTokens.insightsLoanValueSize,
            color: color,
          ),
        )
      else
        RollingAmount(
          value: value,
          digitsStyle: AppType.statValue.copyWith(
            fontSize: DesignTokens.insightsLoanValueSize,
            color: color,
          ),
        ),
    ],
  );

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
        amountColor: colors.expense,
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
        final notes = data.byNote.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (notes.isEmpty) return null;
        return _section(
          card,
          colors,
          _rows(
            colors,
            notes.take(5).map((e) => (e.key, _amount(e.value, hidden))),
          ),
        );
      case InsightCard.topMerchants:
        final merchants = data.byMerchant.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (merchants.isEmpty) return null;
        return _section(
          card,
          colors,
          _rows(
            colors,
            merchants.take(5).map((e) => (e.key, _amount(e.value, hidden))),
          ),
        );
      case InsightCard.incomeSources:
        final sources = data.byIncomeSource.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (sources.isEmpty) return null;
        return _section(
          card,
          colors,
          _rows(
            colors,
            sources.take(5).map((e) => (e.key, _amount(e.value, hidden))),
          ),
        );
      case InsightCard.personalBusiness:
        if (_filters.account != 'all' || data.byLedger.isEmpty) return null;
        final names = <String, String>{
          for (final l in store.ledgers()) l.id: l.name,
        };
        return _section(
          card,
          colors,
          _rows(
            colors,
            data.byLedger.entries.map(
              (e) => (names[e.key] ?? e.key, _amount(e.value, hidden)),
            ),
          ),
        );
      case InsightCard.weekday:
        if (data.expenseCount == 0) return null;
        final labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
        final max = data.byWeekday.fold<double>(1, (m, v) => math.max(m, v));
        return _section(
          card,
          colors,
          _insightCard(
            // No fixed height: the labels grow with the text size.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            width: double.infinity,
                            height: math.max(2, data.byWeekday[i] / max * 80),
                            decoration: BoxDecoration(
                              color: colors.accent,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(3),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            labels[i],
                            maxLines: 1,
                            style: AppType.caption.copyWith(
                              fontSize: 12,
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
        );
      case InsightCard.noSpend:
        return _section(
          card,
          colors,
          AppCard.group(
            children: [
              _valueRow(
                colors,
                'No-spend days',
                '${data.totalDays - data.spendDays}',
              ),
              _valueRow(
                colors,
                'Longest streak',
                data.longestNoSpendStreak == 1
                    ? '1 day'
                    : '${data.longestNoSpendStreak} days',
              ),
            ],
          ),
        );
      case InsightCard.recurring:
        if (data.recurring.isEmpty) return null;
        return _section(
          card,
          colors,
          AppCard.group(
            children: [
              for (final r in data.recurring)
                _valueRow(
                  colors,
                  r.name,
                  '${_amount(r.perMonth, hidden)} / mo',
                  caption: '${r.months} of ${r.window} months',
                ),
            ],
          ),
          trailing: Text(
            '6 months',
            style: AppType.caption.copyWith(
              fontSize: _Metrics.captionSmall,
              color: colors.textSecondary,
            ),
          ),
        );
      case InsightCard.biggestDay:
        final big = data.biggestDay;
        if (big == null) return null;
        return _section(
          card,
          colors,
          AppCard.group(
            children: [
              _valueRow(
                colors,
                appDayHead(
                  big.day,
                  sameYear: big.day.year == DateTime.now().year,
                ),
                _amount(big.amount, hidden),
              ),
            ],
          ),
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
          colors,
          AppCard.group(
            children: [
              _valueRow(
                colors,
                loan.person,
                days == 1 ? '1 day' : '$days days',
                caption:
                    '${loan.isBorrowed ? 'Borrowed' : 'Lent'} ${appDayShort(lent)}',
              ),
            ],
          ),
        );
      case InsightCard.events:
        if (data.byEvent.isEmpty) return null;
        final names = <String, String>{
          for (final p in store.projects) p.id: p.name,
        };
        return _section(
          card,
          colors,
          _rows(
            colors,
            data.byEvent.entries.map(
              (e) => (names[e.key] ?? e.key, _amount(e.value, hidden)),
            ),
          ),
        );
      default:
        return null;
    }
  }

  /// A 48dp row inside a grouped card, text on the card's own 20dp edge.
  Widget _row48(Widget child) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: Sizes.minTap),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _Metrics.cardPad,
        vertical: Spacing.sm,
      ),
      child: Align(alignment: Alignment.centerLeft, child: child),
    ),
  );

  /// Label (and an optional caption under it) on the left, a value on the
  /// right.
  Widget _valueRow(
    AppColors colors,
    String label,
    String value, {
    String? caption,
  }) => _row48(
    Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body.copyWith(fontSize: 15),
              ),
              if (caption != null)
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontSize: _Metrics.captionSmall,
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: _Metrics.inside),
        // Align fills the flexible half so the figure ends on the card's
        // right inset, like every other amount column.
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: MoneyLabel(
                value,
                style: AppType.amount.copyWith(fontSize: 14),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _rows(AppColors colors, Iterable<(String, String)> rows) =>
      AppCard.group(
        children: [for (final row in rows) _valueRow(colors, row.$1, row.$2)],
      );

  // -------------------------------------------------------------- customize

  Widget _customizeRow(AppColors colors) {
    return _insightCard(
      onTap: () {
        Haptics.selection();
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const EditInsightsScreen()),
        );
      },
      child: Row(
        children: [
          Icon(AppIcons.filter, size: 20, color: colors.textSecondary),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              'Edit insights',
              style: AppType.body.copyWith(fontSize: 15),
            ),
          ),
          Icon(AppIcons.chevronRight, size: 18, color: colors.textSecondary),
        ],
      ),
    );
  }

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
                borderRadius: Radii.cardRadius,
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

class _Slice {
  const _Slice({
    required this.label,
    required this.id,
    required this.value,
    required this.color,
  });

  final String label;
  final String id;
  final double value;
  final Color color;
}

class _Ring extends StatelessWidget {
  const _Ring({
    required this.slices,
    required this.colors,
    required this.topName,
    required this.topPercent,
  });

  final List<_Slice> slices;
  final AppColors colors;
  final String topName;
  final String topPercent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 168,
      height: 168,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: _Tweened<_RingShape>(
              value: _RingShape.of(slices),
              lerp: _RingShape.lerp,
              builder: (context, shape) => CustomPaint(
                painter: _RingPainter(shape: shape, track: colors.track),
              ),
            ),
          ),
          SizedBox(
            width: 108,
            child: AnimatedSwitcher(
              duration: Motion.of(context, _Metrics.numberMotion),
              layoutBuilder: _topLayout,
              child: Column(
                key: ValueKey('$topName|$topPercent'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    topName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      fontSize: _Metrics.captionSmall,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    topPercent,
                    style: AppType.statValue.copyWith(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.shape, required this.track});

  final _RingShape shape;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // ~10% of the diameter: thin enough to stay quiet, thick enough to read.
    const stroke = 17.0;
    final radius = math.min(size.width, size.height) / 2 - stroke / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final total = shape.shares.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;
    // One 2dp gap at each segment boundary.
    final gap = 2 / radius;
    var start = -math.pi / 2;
    for (var i = 0; i < shape.shares.length; i++) {
      final sweep = shape.shares[i] / total * math.pi * 2;
      if (sweep > gap * 2) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          sweep - gap,
          false,
          Paint()
            ..color = shape.colors[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.track != track || old.shape != shape;
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.buckets,
    required this.colors,
    required this.hidden,
    required this.height,
  });

  final List<InsightBucket> buckets;
  final AppColors colors;
  final bool hidden;
  final double height;

  @override
  Widget build(BuildContext context) {
    final max = buckets.fold<double>(
      1,
      (m, b) => math.max(m, math.max(b.spend, b.income)),
    );
    final muted = colors.textSecondary.withValues(alpha: 0.34);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height - 44,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _GuidePainter(color: colors.hairline),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final b in buckets)
                    Expanded(
                      child: Tooltip(
                        triggerMode: TooltipTriggerMode.tap,
                        message: hidden
                            ? 'Amounts hidden'
                            : 'Spent ${money(b.spend)} · Earned ${money(b.income)}',
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final usable = constraints.maxHeight;
                              return Align(
                                alignment: Alignment.bottomCenter,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (b.spend > 0)
                                      _bar(
                                        context,
                                        b.spend / max * usable,
                                        muted,
                                      ),
                                    if (b.income > 0) ...[
                                      const SizedBox(width: 3),
                                      _bar(
                                        context,
                                        b.income / max * usable,
                                        colors.income,
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: _Metrics.inside),
        AnimatedSwitcher(
          duration: Motion.of(context, _Metrics.numberMotion),
          layoutBuilder: _topLayout,
          child: Row(
            key: ValueKey(buckets.map(_label).join('|')),
            children: [
              for (final b in buckets)
                Expanded(
                  child: Text(
                    _label(b),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      fontSize: _Metrics.captionSmall,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: _Metrics.inside),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _LegendDot(
              color: muted,
              label: 'Spent',
              text: colors.textSecondary,
            ),
            const SizedBox(width: _Metrics.insideWide),
            _LegendDot(
              color: colors.income,
              label: 'Earned',
              text: colors.textSecondary,
            ),
          ],
        ),
      ],
    );
  }

  /// A bar grows from nothing when it first appears and glides to a new
  /// height when the period changes (300 ms, ease out, no bounce).
  Widget _bar(BuildContext context, double h, Color color) =>
      TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: h),
        duration: Motion.of(context, _Metrics.dataMotion),
        curve: Motion.ease,
        builder: (context, v, _) => Container(
          width: 14,
          height: v,
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
          ),
        ),
      );

  String _label(InsightBucket b) {
    final d = b.start;
    final day = appDayOfMonth(d);
    if (day == 1) return appTrendMonthShort(d);
    return '$day';
  }
}

class _GuidePainter extends CustomPainter {
  const _GuidePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = size.height - i * (size.height / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) => old.color != color;
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    required this.text,
  });

  final Color color;
  final String label;
  final Color text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: AppType.caption.copyWith(
          fontSize: _Metrics.captionSmall,
          color: text,
        ),
      ),
    ],
  );
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({
    required this.data,
    required this.colors,
    required this.hidden,
    required this.forecast,
    required this.compare,
  });

  final InsightData data;
  final AppColors colors;
  final bool hidden;
  final bool forecast;
  final bool compare;

  @override
  Widget build(BuildContext context) {
    final endValue = hidden ? hiddenMoney() : money(data.spend);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 148,
          child: _Tweened<_LineShape>(
            value: _LineShape(
              data.trend,
              compare ? data.previousTrend : const <double>[],
              forecast ? data.projected : null,
            ),
            lerp: _LineShape.lerp,
            builder: (context, shape) => CustomPaint(
              painter: _LinePainter(
                current: shape.current,
                previous: shape.previous,
                projected: shape.projected,
                line: colors.textSecondary.withValues(alpha: 0.72),
                accent: colors.accent,
                guide: colors.hairline,
                label: endValue,
                labelColor: colors.textPrimary,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter({
    required this.current,
    required this.previous,
    required this.projected,
    required this.line,
    required this.accent,
    required this.guide,
    required this.label,
    required this.labelColor,
  });

  final List<double> current;
  final List<double> previous;
  final double? projected;
  final Color line;
  final Color accent;
  final Color guide;
  final String label;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (current.isEmpty) return;
    final all = [...current, if (projected != null) projected!];
    final max = math.max(1.0, all.fold<double>(0, (m, v) => math.max(m, v)));
    final top = 16.0;
    final bottom = size.height - 20;
    final actualWidth = projected == null ? size.width : size.width * 0.76;
    Offset point(int i, double value, double width) => Offset(
      width * (current.length == 1 ? 1 : i / (current.length - 1)),
      bottom - value / max * (bottom - top),
    );

    // Faint baseline and three horizontal guides.
    final guidePaint = Paint()
      ..color = guide.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = bottom - i * (bottom - top) / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guidePaint);
    }

    if (previous.isNotEmpty) {
      final count = math.min(previous.length, current.length);
      final pts = [
        for (var i = 0; i < count; i++) point(i, previous[i], actualWidth),
      ];
      canvas.drawPath(
        _dashed(Path()..addPolygon(pts, false), 6, 5),
        Paint()
          ..color = guide.withValues(alpha: 0.7)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    final pts = [
      for (var i = 0; i < current.length; i++)
        point(i, current[i], actualWidth),
    ];
    canvas.drawPath(
      Path()..addPolygon(pts, false),
      Paint()
        ..color = line
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke,
    );

    final end = pts.last;
    if (projected != null) {
      final to = Offset(size.width, bottom - projected! / max * (bottom - top));
      canvas.drawPath(
        _dashed(Path()..addPolygon([end, to], false), 3, 4),
        Paint()
          ..color = line.withValues(alpha: 0.55)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }

    canvas.drawCircle(end, 4, Paint()..color = accent);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: AppType.caption.copyWith(
          fontSize: _Metrics.captionSmall,
          color: labelColor,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final x = (end.dx - tp.width / 2).clamp(0.0, size.width - tp.width);
    final y = (end.dy - tp.height - 8).clamp(0.0, size.height - tp.height);
    tp.paint(canvas, Offset(x, y));
  }

  Path _dashed(Path path, double dash, double space) {
    final result = Path();
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final end = d + dash;
        result.addPath(
          metric.extractPath(d, math.min(end, metric.length)),
          Offset.zero,
        );
        d = end + space;
      }
    }
    return result;
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) =>
      old.current != current ||
      old.previous != previous ||
      old.projected != projected ||
      old.label != label;
}

String _percent(double value, double total) {
  if (total <= 0) return '0%';
  final pct = value / total * 100;
  if (pct > 0 && pct < 1) return '<1%';
  return '${pct.round()}%';
}

/// Categorical colours are muted toward the surface so charts stay quiet.
Color _calmColor(Color color, AppColors colors) =>
    Color.lerp(color, colors.card, 0.32) ?? color;

/// Every Insights card is the shared [AppCard] (1dp border, radius 20, press
/// scale when tappable) with the page's 20dp inner padding.
Widget _insightCard({
  Key? key,
  required Widget child,
  VoidCallback? onTap,
  EdgeInsets padding = const EdgeInsets.all(_Metrics.cardPad),
}) => AppCard(
  key: key,
  onTap: onTap,
  padding: padding,
  child: _Glide(child: child),
);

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
        child: SizeTransition(
          sizeFactor: animation,
          axisAlignment: -1,
          child: child,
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

/// Tweens [value] to each new value over 300 ms with no overshoot and hands
/// the in-between value to [builder]; only the builder's subtree rebuilds on
/// a tick. A new target mid-flight starts from where the old tween is.
/// Reduced motion: the value jumps.
class _Tweened<T> extends StatefulWidget {
  const _Tweened({
    super.key,
    required this.value,
    required this.lerp,
    required this.builder,
  });

  final T value;
  final T Function(T from, T to, double t) lerp;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<_Tweened<T>> createState() => _TweenedState<T>();
}

class _TweenedState<T> extends State<_Tweened<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: _Metrics.dataMotion,
  );
  late T _from = widget.value;
  late T _to = widget.value;

  T get _shown => _c.isAnimating
      ? widget.lerp(_from, _to, Curves.easeOutCubic.transform(_c.value))
      : _to;

  @override
  void didUpdateWidget(_Tweened<T> old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final now = _shown;
    _to = widget.value;
    if (reduce) {
      _c.stop();
      _from = _to;
    } else {
      _from = now;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => widget.builder(context, _shown),
  );
}

/// [v] stretched or squeezed to [n] points (linear), for tweening series of
/// different lengths.
List<double> _resample(List<double> v, int n) {
  if (v.length == n) return v;
  if (v.isEmpty) return List<double>.filled(n, 0);
  if (v.length == 1) return List<double>.filled(n, v.first);
  return [
    for (var i = 0; i < n; i++)
      () {
        final x = n == 1 ? 0.0 : i * (v.length - 1) / (n - 1);
        final lo = x.floor();
        final hi = math.min(lo + 1, v.length - 1);
        return v[lo] + (v[hi] - v[lo]) * (x - lo);
      }(),
  ];
}

List<double> _lerpShares(List<double> a, List<double> b, double t) {
  final n = math.max(a.length, b.length);
  double at(List<double> l, int i) => i < l.length ? l[i] : 0;
  return [for (var i = 0; i < n; i++) at(a, i) + (at(b, i) - at(a, i)) * t];
}

List<double> _lerpSeries(List<double> a, List<double> b, double t) {
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  final n = math.max(a.length, b.length);
  final x = _resample(a, n);
  final y = _resample(b, n);
  return [for (var i = 0; i < n; i++) x[i] + (y[i] - x[i]) * t];
}

/// Ring shares (fractions of the whole) and their colours.
@immutable
class _RingShape {
  const _RingShape(this.shares, this.colors);

  final List<double> shares;
  final List<Color> colors;

  @override
  bool operator ==(Object other) =>
      other is _RingShape &&
      listEquals(other.shares, shares) &&
      listEquals(other.colors, colors);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(shares), Object.hashAll(colors));

  static _RingShape of(List<_Slice> slices) {
    final total = slices.fold<double>(0, (s, e) => s + e.value);
    return _RingShape(
      [for (final s in slices) total <= 0 ? 0 : s.value / total],
      [for (final s in slices) s.color],
    );
  }

  static _RingShape lerp(_RingShape a, _RingShape b, double t) {
    final n = math.max(a.shares.length, b.shares.length);
    double at(List<double> l, int i) => i < l.length ? l[i] : 0;
    return _RingShape(
      [
        for (var i = 0; i < n; i++)
          at(a.shares, i) + (at(b.shares, i) - at(a.shares, i)) * t,
      ],
      [
        for (var i = 0; i < n; i++)
          Color.lerp(
            i < a.colors.length ? a.colors[i] : b.colors[i],
            i < b.colors.length ? b.colors[i] : a.colors[i],
            t,
          )!,
      ],
    );
  }
}

/// The trend line's series, the compare line and the forecast.
@immutable
class _LineShape {
  const _LineShape(this.current, this.previous, this.projected);

  final List<double> current;
  final List<double> previous;
  final double? projected;

  @override
  bool operator ==(Object other) =>
      other is _LineShape &&
      listEquals(other.current, current) &&
      listEquals(other.previous, previous) &&
      other.projected == projected;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(current), Object.hashAll(previous), projected);

  static _LineShape lerp(_LineShape a, _LineShape b, double t) {
    final pa = a.projected;
    final pb = b.projected;
    return _LineShape(
      _lerpSeries(a.current, b.current, t),
      _lerpSeries(a.previous, b.previous, t),
      pa != null && pb != null ? pa + (pb - pa) * t : pb,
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
          text: TextSpan(text: text, style: style),
          maxLines: 1,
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
        LoadingBlock(height: 260, radius: Radii.card),
        SizedBox(height: Spacing.section),
        LoadingBlock(height: 200, radius: Radii.card),
      ],
    );
  }
}
