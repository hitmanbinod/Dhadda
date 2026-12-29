import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../calendar/period.dart' show Period;
import '../history_selection.dart';
import '../insight_data.dart';
import '../receipts.dart';
import '../format.dart';
import '../store.dart';
import '../sync/file_sync.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/account_icon.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_screen.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/delete.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/entry_actions.dart';
import '../widgets/event_actions.dart';
import '../widgets/event_share.dart';
import '../widgets/event_thread_card.dart';
import '../widgets/filter_clear_chip.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/history_filter_bar.dart';
import '../widgets/keyboard_builder.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/menu_icons.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/pinned_strip.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/range_picker_dialog.dart';
import '../widgets/stat_strip.dart';
import '../widgets/tab_carry.dart';
import '../widgets/top_bar_action.dart';
import '../widgets/money_label.dart';

/// "Today"/"Yesterday" for recent days, otherwise a short weekday + date.
String _dayLabel(DateTime d) {
  final now = DateTime.now();
  if (DateUtils.isSameDay(d, now)) return 'Today';
  if (DateUtils.isSameDay(d, DateTime(now.year, now.month, now.day - 1))) {
    return 'Yesterday';
  }
  return appDayHead(d, sameYear: d.year == now.year);
}

/// The CSV file name for the period History shows: `dhadda-2026-12` for a
/// month (AD year and month, or BS in BS mode), the same for last month,
/// `dhadda-fy-2083-84`, `dhadda-all`, and `dhadda-<from>-to-<to>` (yyyy-mm-dd)
/// for a custom range.
@visibleForTesting
String historyExportName({
  required String dateKey,
  required DateTime now,
  DateTime? customFrom,
  DateTime? customTo,
}) {
  String two(int v) => v.toString().padLeft(2, '0');
  String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
  String month(Period p) => '${p.index ~/ 12}-${two(p.index % 12 + 1)}';
  final stem = switch (dateKey) {
    'lastMonth' => month(appCalendar.previous(appCalendar.periodOf(now))),
    'fy' =>
      appCalendar
          .fiscalYearOf(now)
          .label
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-'),
    'all' => 'all',
    'custom' =>
      customFrom == null || customTo == null
          ? 'all'
          : '${ymd(customFrom)}-to-${ymd(customTo)}',
    _ => month(appCalendar.periodOf(now)),
  };
  return 'dhadda-$stem.csv';
}

/// Short form used in the custom-range pill. AD follows the spec's day-first
/// "10 Nov" style; BS follows the active app calendar's short formatter.
String _rangeDateLabel(DateTime d) =>
    appIsBs ? appDayShort(d) : DateFormat('d MMM').format(d);

/// "10 Nov – 25 Nov", or just one day when start and end are the same.
String _rangePillLabel(DateTime from, DateTime to) =>
    DateUtils.isSameDay(from, to)
    ? _rangeDateLabel(from)
    : '${_rangeDateLabel(from)} – ${_rangeDateLabel(to)}';

/// Searchable history with type/category filters + CSV export.
/// A request to open History filtered to one day (the Home rhythm strip) or
/// to one account (the Insights "How you pay" legend). A notifier rather than
/// an initial value because the shell keeps History mounted in an IndexedStack
/// across tab switches.
class HistoryDayRequest extends ChangeNotifier {
  DateTime? _day;
  DateTime? get day => _day;
  String? _accountId;
  String? get accountId => _accountId;
  String? _categoryId;
  String? get categoryId => _categoryId;
  String? _paymentMode;
  String? get paymentMode => _paymentMode;

  /// "See all" on Insights carries the active filters and the exact window,
  /// so History can show the same slice sorted by amount.
  InsightFilters? insightFilters;
  DateTime? insightStart;
  DateTime? insightEnd;

  /// The order those come in: biggest first for "See all", newest first for
  /// a calendar day.
  String insightSort = 'newest';

  /// Home's Spent or Income: the type, and the month on show from
  /// [monthStart] up to but not including [monthEnd].
  String? _monthType;
  String? get monthType => _monthType;
  DateTime? monthStart;
  DateTime? monthEnd;

  /// The current account's entries of [type] in one month, newest first, with
  /// every other filter and the search cleared.
  void openMonth(String type, DateTime start, DateTime end) {
    _day = null;
    _accountId = null;
    _categoryId = null;
    _paymentMode = null;
    insightFilters = null;
    _monthType = type;
    monthStart = start;
    monthEnd = end;
    notifyListeners();
  }

  void open(DateTime day) {
    _day = DateTime(day.year, day.month, day.day);
    _accountId = null;
    _categoryId = null;
    _paymentMode = null;
    insightFilters = null;
    _monthType = null;
    notifyListeners();
  }

  void openAccount(String accountId) {
    _day = null;
    _accountId = accountId;
    _categoryId = null;
    _paymentMode = null;
    insightFilters = null;
    _monthType = null;
    notifyListeners();
  }

  /// Opens History with the Category pill set (Insights "Where it went").
  void openCategory(String categoryId) {
    _day = null;
    _accountId = null;
    _categoryId = categoryId;
    _paymentMode = null;
    insightFilters = null;
    _monthType = null;
    notifyListeners();
  }

  /// Opens History with the Payment pill set to a mode: cash, bank, card or
  /// ewallet (Insights "How you pay").
  void openPayment(String mode) {
    _day = null;
    _accountId = null;
    _categoryId = null;
    _paymentMode = mode;
    insightFilters = null;
    _monthType = null;
    notifyListeners();
  }

  /// Opens History with the same filters and range as Insights, highest first.
  void openLargest(InsightData data) {
    _day = null;
    _accountId = null;
    _categoryId = null;
    _paymentMode = null;
    insightFilters = data.filters;
    insightStart = data.start;
    insightEnd = data.end;
    insightSort = 'high';
    _monthType = null;
    notifyListeners();
  }

  /// One day of the Insights calendar with the same pills. Expenses only, so
  /// History lists and totals exactly what the day's cell adds up.
  void openSpendingDay(InsightFilters filters, DateTime day) {
    _day = null;
    _accountId = null;
    _categoryId = null;
    _paymentMode = null;
    insightFilters = filters.copyWith(type: 'expense');
    insightStart = DateTime(day.year, day.month, day.day);
    insightEnd = DateTime(day.year, day.month, day.day + 1);
    insightSort = 'newest';
    _monthType = null;
    notifyListeners();
  }
}

/// A search typed in the desktop top bar reaches the mounted History tab
/// through this notifier, so the field is a real filter rather than a jump.
class HistorySearchRequest extends ChangeNotifier {
  String _query = '';
  String get query => _query;
  int _focusTick = 0;
  int get focusTick => _focusTick;

  void setQuery(String value) {
    if (_query == value) return;
    _query = value;
    notifyListeners();
  }

  void focus() {
    _focusTick++;
    notifyListeners();
  }
}

class HistoryScreen extends StatefulWidget {
  /// Opens Settings from the small avatar in the title row.
  final VoidCallback? onOpenSettings;

  /// Fired when Home's rhythm strip asks for one day.
  final HistoryDayRequest? dayRequest;

  /// Top-bar search typed on desktop; mirrored into this screen's filter.
  final HistorySearchRequest? searchRequest;

  /// Opens the add flow (the shell's own add), for the first-use empty state.
  final VoidCallback? onAdd;

  /// The selected entries, shared with the shell's floating bar. The screen
  /// keeps its own when none is given.
  final HistorySelection? selection;

  const HistoryScreen({
    super.key,
    this.onAdd,
    this.onOpenSettings,
    this.dayRequest,
    this.searchRequest,
    this.selection,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _query = '';
  String _type = 'all'; // all | expense | income
  String _cat = 'all';
  String _payment = 'all'; // all | cash | bank | card | ewallet
  String _event = 'all'; // all | project id
  String _account = 'all'; // all | ledger id

  /// Set when Insights asked for "All accounts" while Home is on one book:
  /// that book's id, so switching books ends it.
  String? _allBooksFrom;

  /// A payment-method id from an Insights request ("How you pay"); shown on
  /// the Payment pill. Never mixed with [_account], which is the ledger.
  String _paymentMethod = 'all';
  String _sort = 'newest'; // newest | oldest | high | low
  String _dateKey = 'month'; // month | lastMonth | fy | all | custom
  DateTime? _customFrom;
  DateTime? _customTo;
  String? _customLabel;
  Timer? _debounce;
  bool _hasSearchText = false;

  /// Expansion is owned by the screen: day groups start expanded.
  final Set<String> _collapsedDayEvents = <String>{};

  void _toggleDayEvent(String id) => setState(
    () => _collapsedDayEvents.contains(id)
        ? _collapsedDayEvents.remove(id)
        : _collapsedDayEvents.add(id),
  );

  /// Anchors for the shared pill menu. Keys stay stable across rebuilds so an
  /// open menu can measure (and highlight) exactly the pill that spawned it.
  final GlobalKey _datePillKey = GlobalKey();
  final GlobalKey _allPillKey = GlobalKey();
  final GlobalKey _catPillKey = GlobalKey();
  final GlobalKey _paymentPillKey = GlobalKey();
  final GlobalKey _eventPillKey = GlobalKey();
  final GlobalKey _accountPillKey = GlobalKey();
  final GlobalKey _sortKey = GlobalKey();
  GlobalKey? _openMenuKey;
  final ScrollController _pillCtrl = ScrollController();

  /// Single source of truth for the shared collapsing top bar. Also drives
  /// this tab's existing search/filter collapse.
  final ScrollController _listCtrl = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  // ---------- pinned totals card (the day in view) ----------

  /// True once the totals card has pinned under the pills.
  final ValueNotifier<bool> _pinned = ValueNotifier(false);

  /// Index (in the day list) of the day whose header has passed the pinned
  /// card's bottom edge. Only the card and the day headers listen to it.
  final ValueNotifier<int> _focusDay = ValueNotifier(0);
  late Listenable _focusChanged;

  // ---------- selecting ----------

  HistorySelection? _ownSelection;
  HistorySelection get _selection =>
      widget.selection ?? (_ownSelection ??= HistorySelection());

  /// The list the selection was last trimmed to, and its ids.
  List<Txn>? _trimmedTo;
  Set<String> _visibleIds = const {};

  /// The list on screen, for Select all.
  List<Txn> _shown = const [];

  void _listenSelection() {
    _focusChanged = Listenable.merge([_pinned, _focusDay, _selection]);
  }

  /// Unselects what filters, search or the store took off the list. Runs in a
  /// build, so anyone else listening is told after the frame.
  void _trimSelection(List<Txn> filtered) {
    _shown = filtered;
    if (!_selection.active) return;
    if (!identical(_trimmedTo, filtered)) {
      _trimmedTo = filtered;
      _visibleIds = {for (final t in filtered) t.id};
    }
    final selection = _selection;
    if (selection.prune(_visibleIds)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) selection.announce();
      });
    }
  }

  void _toggle(Txn txn) {
    // The keyboard would cover the bar the first selection brings. Only a
    // text field lets go: the shell's own focus keeps Escape working.
    if (!_selection.active && _searchFocus.hasFocus) _searchFocus.unfocus();
    _selection.toggle(txn.id);
  }

  bool get _allSelected =>
      _shown.isNotEmpty && _selection.count >= _shown.length;

  void _selectAll() {
    Haptics.selection();
    if (_allSelected) {
      _selection.clear();
    } else {
      _selection.selectAll(_shown.map((t) => t.id));
    }
  }

  /// 1 when the day changed while scrolling down, -1 while scrolling up: the
  /// way the card's date flips.
  int _flipDir = 1;

  /// The built day headers' contexts by day index (they register themselves).
  final Map<int, BuildContext> _headerContexts = {};
  final GlobalKey _spacerKey = GlobalKey();
  final GlobalKey _cardKey = GlobalKey();
  bool _probeQueued = false;
  int _dayCount = 0;

  void _queueProbe() {
    if (_probeQueued) return;
    _probeQueued = true;
    // After this frame's layout, so every box is where the screen shows it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _probeQueued = false;
      if (mounted) _probe();
    });
  }

  /// Works out, once per scroll frame, whether the card is pinned and which
  /// day header has scrolled up to its bottom edge. The unpinned case is two
  /// box reads; pinned it reads the handful of built headers (about a screen
  /// and a half of them), no rebuild of the screen.
  void _probe() {
    final card = _cardKey.currentContext?.findRenderObject();
    final spacer = _spacerKey.currentContext?.findRenderObject();
    if (card is! RenderBox ||
        spacer is! RenderBox ||
        !card.attached ||
        !spacer.attached ||
        !card.hasSize ||
        !spacer.hasSize) {
      return;
    }
    final cardTop = card.localToGlobal(Offset.zero).dy;
    // The spacer scrolls on under the pills; the card stops where it is.
    final spacerEnd = spacer.localToGlobal(Offset(0, spacer.size.height)).dy;
    final pinned = _dayCount > 0 && cardTop - spacerEnd > 0.5;
    if (!pinned) {
      if (_pinned.value) _pinned.value = false;
      return;
    }
    final bottom = cardTop + card.size.height;
    var passed = -1;
    var first = _dayCount;
    _headerContexts.forEach((index, context) {
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      if (index < first) first = index;
      if (box.localToGlobal(Offset.zero).dy <= bottom + 0.5 && index > passed) {
        passed = index;
      }
    });
    // Nothing has passed: the headers above have been scrolled out of the
    // list, so the day before the first built one is in view (or the first
    // day, while its own header is still below the card).
    final day = (passed >= 0 ? passed : (first > 0 ? first - 1 : 0))
        .clamp(0, math.max(0, _dayCount - 1))
        .toInt();
    if (day != _focusDay.value) {
      _flipDir = day > _focusDay.value ? 1 : -1;
      _focusDay.value = day;
    }
    if (!_pinned.value) _pinned.value = true;
  }

  /// Tapping the pinned card goes back to the top of the list.
  void _scrollToTop() {
    if (!_listCtrl.hasClients) return;
    final offset = _listCtrl.offset;
    final duration = Motion.of(
      context,
      Duration(milliseconds: (300 + offset / 6).clamp(300.0, 700.0).round()),
    );
    if (duration == Duration.zero) {
      _listCtrl.jumpTo(0);
    } else {
      _listCtrl.animateTo(0, duration: duration, curve: Motion.ease);
    }
  }

  @override
  void initState() {
    super.initState();
    _applyRequestValues(widget.dayRequest);
    _query = widget.searchRequest?.query ?? '';
    _searchCtrl.text = _query;
    _hasSearchText = _query.isNotEmpty;
    widget.dayRequest?.addListener(_applyDayRequest);
    widget.searchRequest?.addListener(_applySearchRequest);
    _listCtrl.addListener(_queueProbe);
    _listenSelection();
    ReceiptStore.ensureIndex();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dayRequest != widget.dayRequest) {
      oldWidget.dayRequest?.removeListener(_applyDayRequest);
      widget.dayRequest?.addListener(_applyDayRequest);
    }
    if (oldWidget.searchRequest != widget.searchRequest) {
      oldWidget.searchRequest?.removeListener(_applySearchRequest);
      widget.searchRequest?.addListener(_applySearchRequest);
    }
    if (oldWidget.selection != widget.selection) _listenSelection();
  }

  /// Maps an incoming day/account request onto the new filter state. A day
  /// becomes a one-day custom range; an account sets only the Account pill.
  void _applyRequestValues(HistoryDayRequest? request) {
    final insight = request?.insightFilters;
    _allBooksFrom = insight?.account == 'all'
        ? context.read<ExpenseStore>().currentLedgerId
        : null;
    if (insight != null) {
      final end = request!.insightEnd;
      _dateKey = 'custom';
      _customFrom = request.insightStart;
      _customTo = end == null ? null : end.subtract(const Duration(days: 1));
      final from = _customFrom, to = _customTo;
      // Without a label the chip falls back to "This month".
      _customLabel = from == null || to == null
          ? null
          : _rangePillLabel(from, to);
      _account = insight.account == 'all' ? 'all' : insight.account;
      _paymentMethod = 'all';
      _type = insight.type == 'all' ? 'all' : insight.type;
      _cat = insight.category == 'all' ? 'all' : insight.category;
      _payment = insight.payment == 'all' ? 'all' : insight.payment;
      _event = 'all';
      _sort = request.insightSort;
      return;
    }
    final monthType = request?.monthType;
    if (monthType != null) {
      _applyMonth(monthType, request!.monthStart!, request.monthEnd!);
      return;
    }
    final day = request?.day;
    final account = request?.accountId;
    if (day == null) {
      _dateKey = 'month';
      _customFrom = null;
      _customTo = null;
      _customLabel = null;
    } else {
      _dateKey = 'custom';
      _customFrom = DateTime(day.year, day.month, day.day);
      _customTo = _customFrom;
      _customLabel = dayStr(day);
    }
    // A request may name a ledger (Account) or a payment method (Payment);
    // each goes to its own filter.
    final isLedger =
        account != null &&
        context.read<ExpenseStore>().ledgers().any((l) => l.id == account);
    _account = (account == null || account.isEmpty || !isLedger)
        ? 'all'
        : account;
    _paymentMethod = (account == null || account.isEmpty || isLedger)
        ? 'all'
        : account;
    final category = request?.categoryId;
    _cat = (category == null || category.isEmpty) ? 'all' : category;
    final mode = request?.paymentMode;
    _payment = (mode == null || mode.isEmpty) ? 'all' : mode;
  }

  /// This month and last month keep their own keys, so the pill reads as
  /// usual; any other month is a custom range named after it.
  void _applyMonth(String type, DateTime start, DateTime end) {
    final current = appCalendar.periodOf(DateTime.now());
    final previous = appCalendar.previous(current);
    bool shows(Period p) => p.start == start && p.end == end;
    _account = 'all';
    _paymentMethod = 'all';
    _type = type;
    _dateKey = shows(current)
        ? 'month'
        : shows(previous)
        ? 'lastMonth'
        : 'custom';
    final custom = _dateKey == 'custom';
    _customFrom = custom ? start : null;
    _customTo = custom ? DateTime(end.year, end.month, end.day - 1) : null;
    _customLabel = custom ? monthStr(start) : null;
  }

  /// A rhythm-bar tap or an Insights account tap lands here: clear
  /// search/filters first so the requested slice is never hidden behind an
  /// old query, then show exactly that day or account.
  void _applyDayRequest() {
    final request = widget.dayRequest;
    if (request == null || !mounted) return;
    final day = request.day;
    final account = request.accountId;
    final category = request.categoryId;
    final mode = request.paymentMode;
    if (request.insightFilters == null &&
        request.monthType == null &&
        day == null &&
        (mode == null || mode.isEmpty) &&
        (account == null || account.isEmpty) &&
        (category == null || category.isEmpty)) {
      return;
    }
    _selection.clear();
    _debounce?.cancel();
    setState(() {
      _query = '';
      _searchCtrl.clear();
      _hasSearchText = false;
      _type = 'all';
      _cat = 'all';
      _payment = 'all';
      _paymentMethod = 'all';
      _event = 'all';
      _sort = 'newest';
      _applyRequestValues(request);
    });
    widget.searchRequest?.setQuery('');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _listCtrl.hasClients) _listCtrl.jumpTo(0);
    });
  }

  void _applySearchRequest() {
    final request = widget.searchRequest;
    if (request == null || !mounted) return;
    if (_query != request.query) {
      _debounce?.cancel();
      setState(() {
        _query = request.query;
        _searchCtrl.text = request.query;
        _hasSearchText = request.query.isNotEmpty;
      });
    }
    if (request.focusTick > 0) _searchFocus.requestFocus();
  }

  @override
  void dispose() {
    widget.dayRequest?.removeListener(_applyDayRequest);
    widget.searchRequest?.removeListener(_applySearchRequest);
    _debounce?.cancel();
    _listCtrl.removeListener(_queueProbe);
    _pinned.dispose();
    _focusDay.dispose();
    _listCtrl.dispose();
    _pillCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _ownSelection?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    return LoadingGate(
      loading: !store.loaded,
      placeholder: (_) => const _HistorySkeleton(),
      builder: (context) => _buildLoaded(context, store),
    );
  }

  Widget _buildLoaded(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    final filtered = _view(store).filtered;
    _trimSelection(filtered);
    final selection = _selection;
    final wide = MediaQuery.widthOf(context) > 900;

    // Same scroll as every other tab: one CustomScrollView under the shared
    // collapsing bar. Search and pills stay pinned under the bar, exactly
    // like Insights pins its tabs and pills; the summary and the day groups
    // scroll beneath them.
    return LayoutBuilder(
      builder: (context, constraints) {
        // Local 20dp phone margin, centred and capped at 880dp, measured
        // from the body width so the shell's NavigationRail does not shift
        // the column on desktop.
        final hPad = math.max(
          Spacing.screen,
          (constraints.maxWidth - kPageMaxWidth) / 2,
        );
        final days = filtered.isEmpty ? null : _view(store).days;
        _dayCount = days?.length ?? 0;
        _queueProbe();

        final screen = NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            _searchSnap.settle();
            return false;
          },
          child: AppScreen(
            controller: _listCtrl,
            title: const TopBarTitle('History'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const HideAmountsAction(),
                _searchOrExport(
                  colors,
                  filtered.isEmpty
                      ? null
                      : () => _exportCsv(context, store, filtered),
                ),
                AccountAvatarButton(store: store, onTap: widget.onOpenSettings),
              ],
            ),
            selection: TopBarSelection(
              changes: selection,
              count: () => selection.count,
              allSelected: () => _allSelected,
              onClose: selection.clear,
              onSelectAll: _selectAll,
            ),
            // The empty state fills the rest of the viewport itself.
            bottomPadding: days != null,
            slivers: [
              // The search row scrolls up under the bar once the large title
              // has collapsed, then hands over to the bar's search icon. The
              // pills pin under the bar like Insights pins its pills.
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(
                    top: TopBarTokens.titleToFirstSection - _searchInset,
                    left: hPad,
                    right: hPad,
                    // The part of the search-to-pills gap that scrolls away,
                    // so the pinned pills keep only the shared strip gap.
                    bottom: _searchToPillsScrolled,
                  ),
                  child: ListenableBuilder(
                    listenable: _listCtrl,
                    builder: (context, child) {
                      // Always the same wrappers: swapping them in and out
                      // would remount the field and drop its keyboard.
                      final t = _searchCollapse;
                      return Opacity(
                        opacity: tuckFadeOpacity(t),
                        child: Transform.scale(
                          scale: tuckFadeScale(t),
                          alignment: Alignment.centerRight,
                          child: child,
                        ),
                      );
                    },
                    child: _searchField(colors),
                  ),
                ),
              ),
              PinnedHeaderSliver(
                child: PinnedStrip(
                  fillKey: const Key('history-filter-bar'),
                  controller: _listCtrl,
                  pinnedOffset: TopBarTokens.collapseRange + _searchExtent,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: TopBarTokens.pinnedStripGap),
                      // Full bleed: 20 dp at both screen edges, while the
                      // search field and list keep the page margin.
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.screen,
                        ),
                        child: _pillRow(colors, store),
                      ),
                      // Part of the summary's top gap, kept inside the pinned
                      // block so rows never touch the pills while pinned.
                      const SizedBox(height: _pinnedBottomGap),
                    ],
                  ),
                ),
              ),
              // The rest of the summary's top gap; it scrolls away and the
              // card below it pins right under the pills (8dp).
              SliverToBoxAdapter(
                child: SizedBox(
                  key: _spacerKey,
                  height: DesignTokens.historySummaryTop - _pinnedBottomGap,
                ),
              ),
              PinnedHeaderSliver(
                child: Stack(
                  fit: StackFit.passthrough,
                  clipBehavior: Clip.none,
                  children: [
                    // Rows scroll under the card on the page colour; the fill
                    // reaches 8dp below it (painted only: the first day
                    // header's own top is the whole gap in layout).
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      bottom: -_pinnedBottomGap,
                      child: ColoredBox(color: colors.background),
                    ),
                    Padding(
                      key: _cardKey,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.screen,
                      ),
                      child: _pinnedTotals(
                        colors,
                        filtered,
                        days,
                        store.hideBalance,
                      ),
                    ),
                  ],
                ),
              ),
              if (days == null)
                _entriesEmpty(store, hPad)
              else
                _sliverTransition(
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    sliver: _entriesList(colors, store, _view(store).items),
                  ),
                ),
              // Wide layouts have no bar clearance of their own: while
              // selecting, the last rows scroll clear of the floating bar.
              if (wide && days != null)
                SliverToBoxAdapter(
                  child: ListenableBuilder(
                    listenable: selection,
                    builder: (context, _) => SizedBox(
                      height: selection.active
                          ? DesignTokens.navHeight +
                                DesignTokens.navBottomMargin
                          : 0,
                    ),
                  ),
                ),
            ],
          ),
        );
        // Back leaves selecting before it leaves History.
        return ListenableBuilder(
          listenable: selection,
          child: screen,
          builder: (context, child) => PopScope(
            canPop: !selection.active,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) selection.clear();
            },
            child: child!,
          ),
        );
      },
    );
  }

  /// Gap between the pinned pills and the first scrolling content.
  static const double _pinnedBottomGap = TopBarTokens.pinnedStripGap;

  // ---------- header ----------

  /// Scroll distance the search row takes to slide under the collapsed bar.
  static const double _searchExtent =
      TopBarTokens.titleToFirstSection -
      _searchInset +
      DesignTokens.searchHeight +
      2 * _searchInset +
      _searchToPillsScrolled;

  /// At rest the pills sit [Spacing.block] under the search field (its 2dp
  /// inset plus this plus the pinned strip's own gap); pinned, only
  /// [TopBarTokens.pinnedStripGap] stays under the bar.
  static const double _searchToPillsScrolled =
      Spacing.block - _searchInset - TopBarTokens.pinnedStripGap;

  /// The search row is a 48dp target around the 44dp field: 2dp above and
  /// below, taken from the gaps either side so nothing else moves.
  static const double _searchInset =
      (Sizes.minTap - DesignTokens.searchHeight) / 2;

  /// 0 while the search row is fully visible, 1 once it is under the bar.
  /// It starts only after the shared bar has finished collapsing.
  double get _searchCollapse {
    if (!_listCtrl.hasClients) return 0;
    final past = _listCtrl.offset - TopBarTokens.collapseRange;
    return (past / _searchExtent).clamp(0.0, 1.0);
  }

  /// Like the shared bar's snap: a half-hidden search row settles fully
  /// open or fully under the bar once the drag or fling has ended.
  late final TuckSnap _searchSnap = TuckSnap(
    state: this,
    controller: _listCtrl,
    start: TopBarTokens.collapseRange,
    extent: _searchExtent,
  );

  /// Tapping the bar's search icon brings the full search row back and
  /// focuses it.
  Future<void> _revealSearch() async {
    Haptics.tap();
    if (_listCtrl.hasClients && _listCtrl.offset > 0) {
      final duration = Motion.of(context, Motion.slow);
      if (duration == Duration.zero) {
        _listCtrl.jumpTo(0);
      } else {
        await _listCtrl.animateTo(0, duration: duration, curve: Motion.ease);
      }
    }
    if (!mounted) return;
    // The field may still hold focus with the keyboard dismissed, where
    // requestFocus alone does nothing; requestKeyboard covers both.
    final editable = _searchFocus.context
        ?.findAncestorStateOfType<EditableTextState>();
    if (editable == null) {
      _searchFocus.requestFocus();
    } else {
      editable.requestKeyboard();
    }
  }

  /// The export button while the search row is visible; it hands its slot
  /// to a search icon as the row slides under the bar. Both follow the
  /// scroll offset frame by frame, so the swap tracks the finger.
  Widget _searchOrExport(AppColors colors, VoidCallback? onExport) {
    return ListenableBuilder(
      listenable: _listCtrl,
      builder: (context, _) {
        final t = _searchCollapse;
        final out = (t / 0.45).clamp(0.0, 1.0);
        final inRaw = ((t - 0.35) / 0.65).clamp(0.0, 1.0);
        final inT = Curves.easeOutCubic.transform(inRaw);
        return SizedBox.square(
          dimension: TopBarTokens.actionTap,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (out < 1)
                Opacity(
                  opacity: 1 - out,
                  child: Transform.translate(
                    offset: Offset(0, -6 * out),
                    child: Transform.scale(
                      scale: 1 - 0.35 * out,
                      child: IgnorePointer(
                        ignoring: out > 0.5,
                        child: TopBarAction(
                          icon: Icons.file_download_outlined,
                          tooltip: 'Export CSV',
                          onPressed: onExport,
                        ),
                      ),
                    ),
                  ),
                ),
              if (inT > 0)
                Opacity(
                  opacity: inT,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - inT)),
                    child: Transform.scale(
                      scale: 0.6 + 0.4 * inT,
                      child: IgnorePointer(
                        ignoring: inRaw < 0.5,
                        // Accent while a search is active, so a hidden
                        // query is never forgotten.
                        child: TopBarAction(
                          key: const Key('history-search-icon'),
                          icon: AppIcons.search,
                          tooltip: 'Search',
                          onPressed: _revealSearch,
                          color: _hasSearchText ? colors.accent : null,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  // ---------- search + filters ----------

  /// (41 - 20) - 22 / 2: see the prefix icon in [_searchField].
  static const double _searchGlyphInset = 10;

  Widget _searchField(AppColors colors) {
    final fieldRadius = AppShape.of(context).cornerRadius(DesignTokens.searchRadius);
    // A 48dp row: the visible 44dp field is painted behind a transparent
    // 48dp text field, so the field, sort and clear buttons are all 48dp
    // targets while the field keeps its look.
    return SizedBox(
      height: Sizes.minTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ListenableBuilder(
            listenable: _searchFocus,
            builder: (context, _) => Container(
              key: const Key('history-search-field'),
              height: DesignTokens.searchHeight,
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: fieldRadius,
                border: Border.all(
                  color: _searchFocus.hasFocus
                      ? colors.accent
                      : colors.cardBorder,
                ),
              ),
            ),
          ),
          TextField(
            key: const Key('history-search'),
            controller: _searchCtrl,
            focusNode: _searchFocus,
            style: AppType.body.copyWith(
              fontSize: DesignTokens.historySearchHintSize,
              color: colors.textPrimary,
            ),
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            // With no outline border the decorator puts the text at the top
            // of the 48dp row; centre it on the icons.
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              hintText: 'Search',
              hintStyle: AppType.body.copyWith(
                fontSize: DesignTokens.historySearchHintSize,
                color: colors.textSecondary,
              ),
              // The decorator ignores contentPadding.left when a prefix
              // exists, so inset the glyph itself. Search, sort and clear
              // share one 22dp size. The inset puts the search glyph's centre
              // exactly on the calendar icon centre of the Range pill below
              // (page 20 + pill padding 13 + half of its 16dp icon = 41), and
              // keeps the text where it was (10 + 22 + 10 = 42).
              prefixIcon: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: _searchGlyphInset,
                ),
                child: Icon(
                  AppIcons.search,
                  size: DesignTokens.historySearchLeadingIcon,
                  color: colors.textSecondary,
                ),
              ),
              prefixIconConstraints: const BoxConstraints(
                minHeight: Sizes.minTap,
              ),
              // Sort and clear are 48dp wide and tall.
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: _sortKey,
                    tooltip: 'Sort: ${_sortLabel(_sort)}',
                    onPressed: () => _openMenu(
                      _sortKey,
                      items: _sortItems,
                      selected: _sort,
                      onSelected: (value) {
                        Haptics.selection();
                        setState(() => _sort = value);
                      },
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: Sizes.minTap,
                      height: Sizes.minTap,
                    ),
                    // Accent while the order is not newest first, like the
                    // bar's search icon while a query is active.
                    icon: CarryTarget(
                      id: CarryTo.sort,
                      child: Icon(
                        AppIcons.sort,
                        size: DesignTokens.historySearchTrailingIcon,
                        color: _sort == 'newest'
                            ? colors.textSecondary
                            : colors.accent,
                      ),
                    ),
                  ),
                  if (_hasSearchText)
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: _clearQuery,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: Sizes.minTap,
                        height: Sizes.minTap,
                      ),
                      icon: Icon(
                        AppIcons.close,
                        size: DesignTokens.historySearchTrailingIcon,
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
              suffixIconConstraints: const BoxConstraints(
                minHeight: Sizes.minTap,
              ),
              isDense: true,
              contentPadding: const EdgeInsets.only(
                left: DesignTokens.historySearchPadding,
                right: Spacing.sm,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ],
      ),
    );
  }

  static String _sortLabel(String value) {
    for (final item in _sortItems) {
      if (item.value == value) return item.label;
    }
    return 'Newest first';
  }

  static const List<HistoryMenuItem> _sortItems = [
    HistoryMenuItem(value: 'newest', label: 'Newest first'),
    HistoryMenuItem(value: 'oldest', label: 'Oldest first'),
    HistoryMenuItem(value: 'high', label: 'Highest amount'),
    HistoryMenuItem(value: 'low', label: 'Lowest amount'),
  ];

  static const List<({String value, String label})> _modes = [
    (value: 'cash', label: 'Cash'),
    (value: 'bank', label: 'Bank'),
    (value: 'card', label: 'Card'),
    (value: 'ewallet', label: 'E-wallet'),
  ];

  /// Period is an icon-free menu: every label starts at the 16dp padding.
  List<HistoryMenuItem> _dateItems() => [
    const HistoryMenuItem(value: 'month', label: 'This month'),
    const HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
    const HistoryMenuItem(value: 'fy', label: 'Current FY'),
    const HistoryMenuItem(value: 'all', label: 'All time'),
    const HistoryMenuItem(
      value: 'custom',
      label: 'Custom range',
      dividerBefore: true,
    ),
  ];

  List<HistoryMenuItem> _paymentItems() => [
    const HistoryMenuItem(
      value: 'all',
      label: 'All methods',
      icon: menuAllIcon,
    ),
    for (final m in _modes)
      HistoryMenuItem(
        value: m.value,
        label: m.label,
        icon: renderPaymentIcon(m.value),
      ),
  ];

  List<HistoryMenuItem> _eventItems(ExpenseStore store) => [
    const HistoryMenuItem(value: 'all', label: 'All events', icon: menuAllIcon),
    for (final p in store.projects)
      HistoryMenuItem(
        value: p.id,
        label: p.name,
        icon: renderIcon(p.iconData),
        iconColor: p.colorValue,
      ),
  ];

  List<HistoryMenuItem> _accountItems(ExpenseStore store) => [
    const HistoryMenuItem(
      value: 'all',
      label: 'All accounts',
      icon: menuBankAllIcon,
    ),
    for (final l in store.ledgers())
      HistoryMenuItem(
        value: l.id,
        label: l.name,
        iconWidget: AccountIcon.forLedger(l, size: DesignTokens.menuIcon),
      ),
  ];

  String get _dateLabel {
    if (_dateKey == 'custom' && _customLabel != null) return _customLabel!;
    return switch (_dateKey) {
      'lastMonth' => 'Last month',
      'fy' => 'Current FY',
      'all' => 'All time',
      _ => 'This month',
    };
  }

  Widget _pillRow(AppColors colors, ExpenseStore store) {
    return SingleChildScrollView(
      controller: _pillCtrl,
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FilterClearChip(
            count: _activeFilterCount,
            onClear: _clearFilters,
          ),
          CarryTarget(id: CarryTo.date, child: _datePill(colors)),
          const SizedBox(width: AppFilterChip.gap),
          _pill(
            anchorKey: _allPillKey,
            carry: CarryTo.type,
            colors: colors,
            label: _type == 'all'
                ? 'Type'
                : _type == 'expense'
                ? 'Expense'
                : 'Income',
            active: _type != 'all',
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
            selected: _type,
            onSelected: (value) {
              Haptics.selection();
              setState(() {
                _type = value;
                if (categoryMismatchesType(store.categories, _cat, value)) {
                  _cat = 'all';
                }
              });
            },
          ),
          const SizedBox(width: AppFilterChip.gap),
          _pill(
            anchorKey: _catPillKey,
            carry: CarryTo.category,
            colors: colors,
            label: _cat == 'all' ? 'Category' : store.categoryOf(_cat).name,
            active: _cat != 'all',
            items: categoryMenuItems(store.categories, _type),
            selected: _cat,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _cat = value);
            },
          ),
          const SizedBox(width: AppFilterChip.gap),
          _pill(
            anchorKey: _paymentPillKey,
            carry: CarryTo.payment,
            colors: colors,
            label: () {
              if (_paymentMethod != 'all') {
                return store.accountName(_paymentMethod);
              }
              if (_payment == 'all') return 'Payment';
              for (final m in _modes) {
                if (m.value == _payment) return m.label;
              }
              return 'Payment';
            }(),
            active: _payment != 'all' || _paymentMethod != 'all',
            items: _paymentItems(),
            selected: _payment,
            onSelected: (value) {
              Haptics.selection();
              setState(() {
                _payment = value;
                _paymentMethod = 'all';
              });
            },
          ),
          const SizedBox(width: AppFilterChip.gap),
          _pill(
            anchorKey: _accountPillKey,
            carry: CarryTo.account,
            colors: colors,
            label: () {
              if (_account == 'all') {
                return _showsAllBooks ? 'All accounts' : 'Account';
              }
              for (final l in store.ledgers()) {
                if (l.id == _account) return l.name;
              }
              return 'Account';
            }(),
            active: _account != 'all' || _showsAllBooks,
            items: _accountItems(store),
            selected: _account,
            onSelected: (value) {
              Haptics.selection();
              setState(() {
                _account = value;
                _allBooksFrom = null;
              });
            },
          ),
          const SizedBox(width: AppFilterChip.gap),
          _pill(
            anchorKey: _eventPillKey,
            colors: colors,
            label: _event == 'all' ? 'Event' : store.projectOf(_event).name,
            active: _event != 'all',
            alignRight: true,
            items: _eventItems(store),
            selected: _event,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _event = value);
            },
          ),
        ],
      ),
    );
  }

  /// Spent and income of [txns].
  static (double, double) _totalsOf(Iterable<Txn> txns) {
    var spent = 0.0;
    var income = 0.0;
    for (final t in txns) {
      if (t.isExpense) {
        spent += t.amount;
      } else {
        income += t.amount;
      }
    }
    return (spent, income);
  }

  /// One day's totals, events included, over the entries already filtered.
  static (double, double) _dayTotals(_DayGroup day) => _totalsOf([
    for (final item in day.items)
      if (item is Txn) item else ...(item as (Project, List<Txn>)).$2,
  ]);

  /// Spent / Income / Net over exactly the entries the list shows. [filtered]
  /// is already after every pill, search and account filter, so a rebuild after
  /// any of those changes recomputes all three numbers together.
  ///
  /// Pinned under the pills it morphs into [date | Spent | Income] for the
  /// day whose header has scrolled up to its bottom edge (the day's totals,
  /// same filters); only this subtree rebuilds when that changes.
  Widget _pinnedTotals(
    AppColors colors,
    List<Txn> filtered,
    List<_DayGroup>? days,
    bool hidden,
  ) {
    List<StatItem> totals((double, double) sums) {
      final (spent, income) = sums;
      final net = income - spent;
      return [
        StatItem('Spent', spent, colors.expense),
        StatItem('Income', income, colors.income),
        StatItem(
          'Net',
          net.abs(),
          net < 0 ? colors.expense : colors.income,
          negative: net < 0,
        ),
      ];
    }

    final sums = _totalsOf(filtered);
    final range = totals(sums);
    // A selection's net can carry a minus the whole range's does not; size
    // for it from the start so the figures never shrink between taps.
    final widest = [
      ...range,
      StatItem('Net', math.max(sums.$1, sums.$2), colors.expense,
          negative: true),
    ];

    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: _focusChanged,
        builder: (context, _) {
          final selecting = _selection.active;
          // While selecting, the pinned card shows the selection too.
          final morphed = !selecting && days != null && _pinned.value;
          final day = days == null
              ? DateTime.now()
              : days[_focusDay.value.clamp(0, days.length - 1)].date;
          var items = selecting
              ? totals(
                  _totalsOf(filtered.where((t) => _selection.contains(t.id))),
                )
              : range;
          String? label;
          if (morphed) {
            final (s, i) = _dayTotals(
              days[_focusDay.value.clamp(0, days.length - 1)],
            );
            items = [
              StatItem('Spent', s, colors.expense),
              StatItem('Income', i, colors.income),
              range[2],
            ];
            final date = appIsBs
                ? appDayStr(day)
                : DateFormat('EEEE d MMMM').format(day);
            label =
                '$date: spent ${moneyOrHidden(s, hidden)}, '
                'income ${moneyOrHidden(i, hidden)}. '
                'Double tap to go to the top.';
          }
          return Semantics(
            container: morphed,
            button: morphed,
            excludeSemantics: morphed,
            label: label,
            onTap: morphed ? _scrollToTop : null,
            child: GestureDetector(
              key: const Key('history-totals-card'),
              behavior: HitTestBehavior.opaque,
              onTap: morphed ? _scrollToTop : null,
              child: MorphingStatStrip(
                masked: hidden,
                morphed: morphed,
                items: items,
                fitItems: selecting ? widest : range,
                leading: StatLeading(
                  label: appWeekdayShort(day),
                  value: appDayMonth(day),
                  dir: _flipDir,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The Date pill is the shared menu pill until a custom range is applied;
  /// then it shows the range with a close glyph instead of the chevron.
  Widget _datePill(AppColors colors) {
    if (_dateKey == 'custom' && _customFrom != null && _customTo != null) {
      return _customRangePill(colors);
    }
    return _pill(
      anchorKey: _datePillKey,
      colors: colors,
      label: _dateLabel,
      active: true,
      leadingCalendar: true,
      items: _dateItems(),
      selected: _dateKey,
      onSelected: _onDateSelected,
    );
  }

  void _onDateSelected(String value) {
    Haptics.selection();
    if (value == 'custom') {
      _openRangePicker();
      return;
    }
    // Keep the last custom range so the picker can start from it again.
    setState(() {
      _dateKey = value;
      _customLabel = null;
    });
  }

  Widget _customRangePill(AppColors colors) {
    return AppFilterChip(
      key: _datePillKey,
      label: _dateLabel,
      active: true,
      leadingCalendar: true,
      onTap: () => _openMenu(
        _datePillKey,
        items: _dateItems(),
        // No row is highlighted while this pill is shown.
        selected: '',
        onSelected: _onDateSelected,
      ),
      onClose: _resetDateToMonth,
      closeTooltip: 'Reset to this month',
    );
  }

  Widget _pill({
    required GlobalKey anchorKey,
    required AppColors colors,
    required String label,
    required bool active,
    bool leadingCalendar = false,
    required List<HistoryMenuItem> items,
    required String selected,
    required ValueChanged<String> onSelected,
    bool alignRight = false,
    CarryTo? carry,
  }) {
    final chip = AppFilterChip(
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
        onSelected: onSelected,
        alignRight: alignRight,
      ),
    );
    return carry == null ? chip : CarryTarget(id: carry, child: chip);
  }

  /// Scrolls a pill fully into view, measures it, then opens the shared menu.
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

  /// Opens the compact range dialog after the date menu closes. Cancel keeps
  /// the current filter; OK applies the inclusive range. The dialog starts on
  /// the previous custom range, else the 1st of this month through today.
  Future<void> _openRangePicker() async {
    final now = DateTime.now();
    final initialStart = _customFrom ?? DateTime(now.year, now.month, 1);
    final initialEnd = _customTo ?? DateTime(now.year, now.month, now.day);
    if (!mounted) return;
    final result = await showRangePickerDialog(
      context: context,
      initialStart: initialStart,
      initialEnd: initialEnd.isBefore(initialStart) ? initialStart : initialEnd,
    );
    if (!mounted || result == null) return;
    Haptics.selection();
    setState(() {
      _dateKey = 'custom';
      _customFrom = result.start;
      _customTo = result.end;
      _customLabel = _rangePillLabel(result.start, result.end);
    });
  }

  /// The close glyph on an applied custom range returns to "This month" and
  /// forgets the range, so the next picker starts fresh.
  void _resetDateToMonth() {
    Haptics.selection();
    setState(() {
      _dateKey = 'month';
      _customFrom = null;
      _customTo = null;
      _customLabel = null;
    });
  }

  void _onSearchChanged(String value) {
    final hasText = value.isNotEmpty;
    if (hasText != _hasSearchText) {
      setState(() => _hasSearchText = hasText);
    }
    // Debounced: keeps long histories smooth while typing.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _query = value);
      widget.searchRequest?.setQuery(value);
    });
  }

  void _clearQuery() {
    _debounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _hasSearchText = false;
    });
  }

  /// Every book is listed because Insights asked, while Home is on one.
  bool get _showsAllBooks {
    final store = context.read<ExpenseStore>();
    return !store.allAccounts && _allBooksFrom == store.currentLedgerId;
  }

  /// Pills that differ from what History opens with: This month, every
  /// other pill on All. Search and sort are not counted.
  int get _activeFilterCount =>
      (_dateKey != 'month' ? 1 : 0) +
      (_type != 'all' ? 1 : 0) +
      (_cat != 'all' ? 1 : 0) +
      (_payment != 'all' || _paymentMethod != 'all' ? 1 : 0) +
      (_account != 'all' || _showsAllBooks ? 1 : 0) +
      (_event != 'all' ? 1 : 0);

  /// The Clear chip: back to the opening pills, leaving search and sort.
  void _clearFilters() {
    setState(() {
      _type = 'all';
      _cat = 'all';
      _payment = 'all';
      _paymentMethod = 'all';
      _event = 'all';
      _account = 'all';
      _allBooksFrom = null;
      _dateKey = 'month';
      _customFrom = null;
      _customTo = null;
      _customLabel = null;
    });
  }

  void _clearAll() {
    _debounce?.cancel();
    _searchCtrl.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _query = '';
      _hasSearchText = false;
      _type = 'all';
      _cat = 'all';
      _payment = 'all';
      _paymentMethod = 'all';
      _event = 'all';
      _account = 'all';
      _allBooksFrom = null;
      _sort = 'newest';
      _dateKey = 'month';
      _customFrom = null;
      _customTo = null;
      _customLabel = null;
    });
    widget.searchRequest?.setQuery('');
  }

  // ---------- entries ----------

  /// Test for the selected date window. The FY option reuses the app
  /// calendar's fiscal-year helper, so AD and BS modes stay in step. Built
  /// once per filter pass: the period lookup is too costly to repeat per
  /// entry.
  bool Function(DateTime) _dateWindow() {
    final now = DateTime.now();
    switch (_dateKey) {
      case 'month':
        return appCalendar.periodOf(now).contains;
      case 'lastMonth':
        return appCalendar.previous(appCalendar.periodOf(now)).contains;
      case 'fy':
        return appCalendar.fiscalYearOf(now).contains;
      case 'custom':
        final from = _customFrom;
        final to = _customTo;
        if (from == null || to == null) return (_) => true;
        // Inclusive whole days: up to the midnight after the end day.
        final start = DateTime(from.year, from.month, from.day);
        final end = DateTime(to.year, to.month, to.day + 1);
        return (d) => !d.isBefore(start) && d.isBefore(end);
      default:
        return (_) => true;
    }
  }

  /// Legacy entries without an account id are grouped by their mode's
  /// default payment method, matching "How you pay" and the Add/Edit pickers.
  String _accountIdOf(ExpenseStore store, Txn t) => t.accountId.isEmpty
      ? store.accountIdForModeOrDefault(t.mode)
      : t.accountId;

  /// The filtered list and its day groups, cached on everything they depend
  /// on: the store's revision, every filter input and today's date (the
  /// period windows are relative to it). Scrolling, collapsing the title and
  /// other rebuilds reuse the same lists.
  ({List<Txn> filtered, List<_DayGroup> days, List<_ListItem> items}) _view(
    ExpenseStore store,
  ) {
    final now = DateTime.now();
    final key = <Object?>[
      store,
      store.revision,
      _query,
      _type,
      _cat,
      _payment,
      _paymentMethod,
      _event,
      _account,
      _allBooksFrom,
      _sort,
      _dateKey,
      _customFrom,
      _customTo,
      appCalendar.id,
      now.year,
      now.month,
      now.day,
    ];
    final cached = _viewCache;
    if (cached != null && listEquals(cached.key, key)) {
      return (
        filtered: cached.filtered,
        days: cached.days,
        items: cached.items,
      );
    }
    historyFilterPasses++;
    final filtered = _filtered(store);
    final days = filtered.isEmpty
        ? const <_DayGroup>[]
        : _dayGroups(store, filtered);
    final items = _listItems(days);
    _viewCache = (key: key, filtered: filtered, days: days, items: items);
    return (filtered: filtered, days: days, items: items);
  }

  ({
    List<Object?> key,
    List<Txn> filtered,
    List<_DayGroup> days,
    List<_ListItem> items,
  })?
  _viewCache;

  List<Txn> _filtered(ExpenseStore store) {
    final q = _query.toLowerCase();
    final inDateWindow = _dateWindow();
    // A named account is looked up in every book, whichever one Home is on.
    final source =
        _account != 'all' || _allBooksFrom == store.currentLedgerId
        ? store.transactions
        : store.ledgerTransactions;
    final list = source.where((t) {
      if (_type != 'all' && t.type != _type) return false;
      if (_cat != 'all' && t.categoryId != _cat) return false;
      if (_payment != 'all' && t.mode != _payment) return false;
      if (_paymentMethod != 'all' && _accountIdOf(store, t) != _paymentMethod) {
        return false;
      }
      if (_event != 'all' && t.projectId != _event) return false;
      // Account = whose ledger the entry belongs to. Payment methods are a
      // separate filter and are never matched here.
      if (_account != 'all') {
        final ledgerId = t.ledgerId.isEmpty
            ? store.currentLedger.id
            : t.ledgerId;
        if (ledgerId != _account) return false;
      }
      if (!inDateWindow(t.dateTime)) return false;
      if (q.isNotEmpty) {
        final c = store.categoryOf(t.categoryId).name.toLowerCase();
        final account = store.accountName(t.effectiveAccountId);
        if (!t.note.toLowerCase().contains(q) &&
            !(t.merchant?.toLowerCase().contains(q) ?? false) &&
            !c.contains(q) &&
            !t.mode.contains(q) &&
            !account.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    // The store is newest-first already, so the default sort is a no-op.
    switch (_sort) {
      case 'oldest':
        list.sort((a, b) => a.date.compareTo(b.date));
      case 'high':
        list.sort((a, b) => b.amount.compareTo(a.amount));
      case 'low':
        list.sort((a, b) => a.amount.compareTo(b.amount));
    }
    return list;
  }

  /// Event-tagged entries collect under one collapsible branch per event,
  /// placed at that event's newest entry position; untagged entries stay
  /// chronological.
  List<Object> _displayItems(ExpenseStore store, List<Txn> filtered) {
    final byProject = <String, List<Txn>>{};
    for (final t in filtered) {
      if (t.projectId.isEmpty) continue;
      (byProject[t.projectId] ??= []).add(t);
    }

    final display = <Object>[];
    final seen = <String>{};
    for (final t in filtered) {
      if (t.projectId.isEmpty) {
        display.add(t);
        continue;
      }
      final p = store.projectOf(t.projectId);
      if (p.id.isEmpty) {
        display.add(t);
        continue;
      }
      if (seen.add(t.projectId)) {
        display.add((p, byProject[t.projectId]!));
      }
    }
    return display;
  }

  /// Buckets display items by the day of their newest entry. Map insertion
  /// order follows the store's newest-first transaction order, so days stay
  /// newest first without a second sort.
  List<_DayGroup> _dayGroups(ExpenseStore store, List<Txn> filtered) {
    final byDay = <String, _DayGroup>{};
    for (final item in _displayItems(store, filtered)) {
      final d = item is Txn
          ? item.dateTime
          : (item as (Project, List<Txn>)).$2.first.dateTime;
      final key = '${d.year}-${d.month}-${d.day}';
      final group = byDay.putIfAbsent(
        key,
        () => _DayGroup(DateTime(d.year, d.month, d.day)),
      );
      group.items.add(item);
    }
    return byDay.values.toList(growable: false);
  }

  /// The whole-list empty state, through the shared fill placement.
  Widget _entriesEmpty(ExpenseStore store, double hPad) {
    final filtering =
        _query.isNotEmpty ||
        _type != 'all' ||
        _cat != 'all' ||
        _payment != 'all' ||
        _paymentMethod != 'all' ||
        _event != 'all' ||
        _account != 'all' ||
        _dateKey != 'month';
    if (store.ledgerTransactions.isEmpty && !filtering) {
      return SliverEmptyStateFill(
        icon: Icons.receipt_long_outlined,
        title: 'No entries yet',
        message: 'Every entry you add is listed here.',
        actionLabel: widget.onAdd == null ? null : 'Add transaction',
        onAction: widget.onAdd,
        hPad: hPad,
        bottomInset: AppScreen.bottomInset(context),
        wrap: _emptyWrap,
      );
    }
    return SliverEmptyStateFill(
      icon: AppIcons.searchOff,
      title: 'No matches',
      message: 'Try another period or filter.',
      actionLabel: 'Clear filters',
      onAction: _clearAll,
      hPad: hPad,
      bottomInset: AppScreen.bottomInset(context),
      wrap: _emptyWrap,
    );
  }

  /// Fade-in, and stays centred in what the keyboard leaves visible.
  Widget _emptyWrap(BuildContext context, Widget child) {
    return KeyboardBuilder<double>(
      select: (height) => height,
      builder: (context, keyboard, child) => Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: child,
      ),
      child: _viewTransition(child),
    );
  }

  /// Flattens the day groups into one list item per day header, per plain
  /// entry and per event card, so the list builds a row at a time. Plain
  /// entries of one run share a grouped card (first/last carry its corners);
  /// every event is its own card; cards of a day are 8dp apart.
  List<_ListItem> _listItems(List<_DayGroup> days) {
    final out = <_ListItem>[];
    for (final day in days) {
      out.add(_ListItem.header(day));
      final items = day.items;
      var cards = 0;
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (item is Txn) {
          final first = i == 0 || items[i - 1] is! Txn;
          final last = i == items.length - 1 || items[i + 1] is! Txn;
          out.add(
            _ListItem.row(
              item,
              first: first,
              last: last,
              gap: first && cards > 0,
            ),
          );
          if (first) cards++;
        } else {
          out.add(
            _ListItem.event(item as (Project, List<Txn>), gap: cards > 0),
          );
          cards++;
        }
      }
    }
    return out;
  }

  Widget _entriesList(
    AppColors colors,
    ExpenseStore store,
    List<_ListItem> items,
  ) {
    final indexOfKey = <Key, int>{
      for (var i = 0; i < items.length; i++) items[i].key: i,
    };
    final dayIndex = <DateTime, int>{};
    for (final item in items) {
      if (item.kind == _ListItemKind.header) {
        dayIndex[item.day!.date] = dayIndex.length;
      }
    }
    return SliverList.builder(
      itemCount: items.length,
      findChildIndexCallback: (key) => indexOfKey[key],
      itemBuilder: (context, i) {
        final item = items[i];
        final Widget child;
        switch (item.kind) {
          case _ListItemKind.header:
            return KeyedSubtree(
              key: item.key,
              child: _HeaderAnchor(
                index: dayIndex[item.day!.date] ?? 0,
                registry: _headerContexts,
                child: _dayHeader(
                  colors,
                  item.day!,
                  store.hideBalance,
                  dayIndex[item.day!.date] ?? 0,
                ),
              ),
            );
          case _ListItemKind.row:
            child = AppCardSegment(
              first: item.first,
              last: item.last,
              child: _entryRow(colors, store, item.txn!),
            );
          case _ListItemKind.event:
            child = _eventGroup(store, item.group!);
        }
        return KeyedSubtree(
          key: item.key,
          child: item.gap
              ? Padding(
                  padding: const EdgeInsets.only(top: Spacing.sm),
                  child: child,
                )
              : child,
        );
      },
    );
  }

  Widget _dayHeader(
    AppColors colors,
    _DayGroup day,
    bool hidden,
    int index,
  ) {
    // A day with one plain entry shows no total (it would only repeat the
    // row); a day of only events has none to total either.
    final plain = day.items.whereType<Txn>().toList();
    final net = plain.fold<double>(
      0,
      (sum, t) => sum + (t.isExpense ? -t.amount : t.amount),
    );
    final total = plain.length >= 2
        ? '${net >= 0 ? '+' : '\u2212'}${moneyOrHidden(net.abs(), hidden)}'
        : null;
    final label = _dayLabel(day.date);
    return Semantics(
      header: true,
      label: total == null
          ? label
          : '$label, ${net >= 0 ? 'plus' : 'minus'} '
                '${moneyOrHidden(net.abs(), hidden)}',
      child: ExcludeSemantics(
        child: Padding(
          // The total's right edge lines up with the entry amounts in the
          // card below (the list row's own side padding).
          padding: const EdgeInsets.fromLTRB(
            Spacing.xs,
            DesignTokens.historyDayHeaderTop,
            DesignTokens.listPaddingH,
            Spacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.captionStrong.copyWith(
                    fontSize: DesignTokens.historyDayLabelSize,
                    letterSpacing: DesignTokens.historyDayLabelSpacing,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              if (total != null) ...[
                const SizedBox(width: Spacing.md),
                // Hidden while the pinned card shows this very day.
                ListenableBuilder(
                  listenable: _focusChanged,
                  builder: (context, child) => AnimatedOpacity(
                    key: ValueKey('history-day-total-fade-${day.date}'),
                    opacity:
                        !_selection.active &&
                            _pinned.value &&
                            _focusDay.value == index
                        ? 0
                        : 1,
                    duration: Motion.of(
                      context,
                      Duration(
                        milliseconds: DesignTokens.motionDayTotalFade.round(),
                      ),
                    ),
                    child: child,
                  ),
                  child: MoneyLabel(
                    total,
                    key: ValueKey('history-day-total-${day.date}'),
                    maxLines: 1,
                    textAlign: TextAlign.right,
                    style: AppType.caption.copyWith(
                      fontSize: DesignTokens.historyDayNetSize,
                      color: colors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _eventGroup(ExpenseStore store, (Project, List<Txn>) group) {
    final project = group.$1;
    return EventThreadCard(
      key: ValueKey('evt-${project.id}'),
      store: store,
      project: project,
      txns: group.$2,
      expanded: !_collapsedDayEvents.contains(project.id),
      onToggle: () => _toggleDayEvent(project.id),
      showMenu: true,
      onEdit: () => _customizeProject(context, store, project),
      onShare: () => shareEventReport(context, store, project),
      onDelete: () =>
          _confirmDeleteProject(context, store, project.id, project.name),
      selection: _selection,
    );
  }

  Widget _entryRow(AppColors colors, ExpenseStore store, Txn txn) {
    final selection = _selection;
    return SelectionBuilder<(bool, bool)>(
      key: ValueKey(txn.id),
      listenable: selection,
      select: () => (selection.active, selection.contains(txn.id)),
      builder: (context, state) =>
          _row(context, colors, store, txn, state.$1, state.$2),
    );
  }

  Widget _row(
    BuildContext context,
    AppColors colors,
    ExpenseStore store,
    Txn txn,
    bool selecting,
    bool selected,
  ) {
    final c = store.categoryOf(txn.categoryId);
    final title = txn.note.isEmpty ? c.name : txn.note;
    final account = store.accountName(txn.effectiveAccountId);
    final subtitle = txn.note.isEmpty ? account : '${c.name} · $account';
    // The shared receipt index: no disk access while the list scrolls.
    final receiptMark = ValueListenableBuilder<Set<String>>(
      valueListenable: ReceiptStore.entriesWithReceipts,
      builder: (context, withReceipts, _) => withReceipts.contains(txn.id)
          // The row's IconTheme colours it, selected or not.
          ? const Padding(
              padding: EdgeInsets.only(left: Spacing.sm),
              child: Icon(AppIcons.attachment, size: 14),
            )
          : const SizedBox.shrink(),
    );

    return SwipeToDelete(
      enabled: !selecting,
      // The delete itself fires REJECT.
      onDelete: () => deleteWithUndo(context, store, txn),
      child: AppListRow(
        category: c,
        title: title,
        subtitle: subtitle,
        amount:
            '${txn.type == 'income' ? '+' : '\u2212'}'
            '${moneyOrHidden(txn.amount, store.hideBalance)}',
        amountColor: txn.type == 'income' ? colors.income : colors.expense,
        trailing: receiptMark,
        trailingGap: 0,
        selecting: selecting,
        selected: selected,
        onSelect: () => _toggle(txn),
        onTap: () {
          if (!_selection.active) {
            showEntryActions(context, store, txn);
            return;
          }
          Haptics.selection();
          _toggle(txn);
        },
      ),
    );
  }

  // ---------- shared motion ----------

  /// The entries view fades and rises into place when it mounts.
  /// [_viewTransition] for the entry list sliver: the same fade and 6dp rise
  /// on first appearance.
  Widget _sliverTransition(Widget sliver) {
    final duration = Motion.of(context, Motion.base);
    if (duration == Duration.zero) return sliver;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Motion.ease,
      builder: (context, t, child) => SliverOpacity(
        opacity: t,
        sliver: SliverPadding(
          padding: EdgeInsets.only(top: (1 - t) * 6),
          sliver: child,
        ),
      ),
      child: sliver,
    );
  }

  Widget _viewTransition(Widget child) {
    final duration = Motion.of(context, Motion.base);
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Motion.ease,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * 6),
          child: child,
        ),
      ),
      child: child,
    );
  }

  // ---------- actions ----------

  Future<void> _customizeProject(
    BuildContext context,
    ExpenseStore store,
    Project p,
  ) => showEditEventDialog(context, store, p);

  Future<void> _confirmDeleteProject(
    BuildContext context,
    ExpenseStore store,
    String id,
    String name,
  ) => confirmDeleteEvent(context, store, id, name);

  Future<void> _exportCsv(
    BuildContext context,
    ExpenseStore store,
    List<Txn> txns,
  ) async {
    final csv = FileSync.buildCsv(
      (id) => store.categoryOf(id).name,
      txns,
      accountName: (t) => store.accountName(t.effectiveAccountId),
    );
    await FileSync.exportJson(
      context,
      csv,
      historyExportName(
        dateKey: _dateKey,
        now: DateTime.now(),
        customFrom: _customFrom,
        customTo: _customTo,
      ),
    );
  }
}

/// Counts full filter passes; tests use it to prove the cache is hit.
@visibleForTesting
int historyFilterPasses = 0;

/// Registers a day header's context by day index while it is built, so the
/// screen can read where the headers are without walking the tree.
class _HeaderAnchor extends StatefulWidget {
  const _HeaderAnchor({
    required this.index,
    required this.registry,
    required this.child,
  });

  final int index;
  final Map<int, BuildContext> registry;
  final Widget child;

  @override
  State<_HeaderAnchor> createState() => _HeaderAnchorState();
}

class _HeaderAnchorState extends State<_HeaderAnchor> {
  @override
  void initState() {
    super.initState();
    widget.registry[widget.index] = context;
  }

  @override
  void didUpdateWidget(_HeaderAnchor old) {
    super.didUpdateWidget(old);
    if (identical(old.registry[old.index], context)) {
      old.registry.remove(old.index);
    }
    widget.registry[widget.index] = context;
  }

  @override
  void dispose() {
    if (identical(widget.registry[widget.index], context)) {
      widget.registry.remove(widget.index);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

enum _ListItemKind { header, row, event }

/// One sliver item of the entries list.
class _ListItem {
  final _ListItemKind kind;
  final _DayGroup? day;
  final Txn? txn;
  final (Project, List<Txn>)? group;
  final bool first;
  final bool last;

  /// An 8dp gap above, between two cards of one day.
  final bool gap;
  final Key key;

  _ListItem.header(_DayGroup this.day)
    : kind = _ListItemKind.header,
      txn = null,
      group = null,
      first = false,
      last = false,
      gap = false,
      key = ValueKey('hd-${day.date}');

  _ListItem.row(
    Txn this.txn, {
    required this.first,
    required this.last,
    required this.gap,
  }) : kind = _ListItemKind.row,
       day = null,
       group = null,
       key = ValueKey('rw-${txn.id}');

  _ListItem.event((Project, List<Txn>) this.group, {required this.gap})
    : kind = _ListItemKind.event,
      day = null,
      txn = null,
      first = false,
      last = false,
      key = ValueKey('ev-${group.$1.id}');
}

/// One day's rows in the entries list.
class _DayGroup {
  final DateTime date;
  final List<Object> items = [];

  _DayGroup(this.date);
}

/// History's loading placeholder: the strip, then three day groups, on the
/// same 20dp edges as the real list.
class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    return LoadingScreenFrame(
      children: [
        const LoadingBlock(height: 72, radius: Radii.card),
        for (var i = 0; i < 3; i++) ...const [
          SizedBox(height: Spacing.block),
          Align(
            alignment: Alignment.centerLeft,
            child: LoadingBlock(width: 90, height: 14, radius: Radii.icon),
          ),
          SizedBox(height: Spacing.sm),
          LoadingBlock(height: 64, radius: Radii.card),
        ],
      ],
    );
  }
}
