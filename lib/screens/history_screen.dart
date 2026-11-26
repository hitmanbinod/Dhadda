import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../receipts.dart';
import '../format.dart';
import '../store.dart';
import '../sync/file_sync.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/app_list_row.dart';
import '../widgets/category_tile.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/entry_actions.dart';
import '../widgets/event_branch_group.dart';
import '../widgets/event_share.dart';
import '../widgets/history_filter_bar.dart';
import '../widgets/payment_icon.dart';
import '../widgets/page.dart' show kPageMaxWidth, tabScrollBottomPadding;
import '../widgets/profile_avatar.dart';
import '../widgets/range_picker_dialog.dart';
import '../widgets/section_header.dart';
import 'category_entries_screen.dart';

/// "Today"/"Yesterday" for recent days, otherwise a short weekday + date.
String _dayLabel(DateTime d) {
  final now = DateTime.now();
  if (DateUtils.isSameDay(d, now)) return 'Today';
  if (DateUtils.isSameDay(d, DateTime(now.year, now.month, now.day - 1))) {
    return 'Yesterday';
  }
  return appDayHead(d, sameYear: d.year == now.year);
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

  void open(DateTime day) {
    _day = DateTime(day.year, day.month, day.day);
    _accountId = null;
    notifyListeners();
  }

  void openAccount(String accountId) {
    _day = null;
    _accountId = accountId;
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
  /// Opens the Sync screen. Provided by the shell; standalone uses omit it.
  final VoidCallback? onOpenSync;

  /// Opens Settings from the small avatar in the title row.
  final VoidCallback? onOpenSettings;

  /// Fired when Home's rhythm strip asks for one day.
  final HistoryDayRequest? dayRequest;

  /// Top-bar search typed on desktop; mirrored into this screen's filter.
  final HistorySearchRequest? searchRequest;

  const HistoryScreen({
    super.key,
    this.onOpenSync,
    this.onOpenSettings,
    this.dayRequest,
    this.searchRequest,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _view = 'entries'; // entries | cats | projects (views kept, not shown)
  String _query = '';
  String _type = 'all'; // all | expense | income
  String _cat = 'all';
  String _payment = 'all'; // all | cash | bank | card | ewallet
  String _event = 'all'; // all | project id
  String _account = 'all'; // all | ledger id
  String _sort = 'newest'; // newest | oldest | high | low
  String _dateKey = 'month'; // month | lastMonth | fy | all | custom
  DateTime? _customFrom;
  DateTime? _customTo;
  String? _customLabel;
  Timer? _debounce;
  bool _hasSearchText = false;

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

  @override
  void initState() {
    super.initState();
    _applyRequestValues(widget.dayRequest);
    _query = widget.searchRequest?.query ?? '';
    _searchCtrl.text = _query;
    _hasSearchText = _query.isNotEmpty;
    widget.dayRequest?.addListener(_applyDayRequest);
    widget.searchRequest?.addListener(_applySearchRequest);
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
  }

  /// Maps an incoming day/account request onto the new filter state. A day
  /// becomes a one-day custom range; an account sets only the Account pill.
  void _applyRequestValues(HistoryDayRequest? request) {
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
    _account = (account == null || account.isEmpty) ? 'all' : account;
  }

  /// A rhythm-bar tap or an Insights account tap lands here: clear
  /// search/filters first so the requested slice is never hidden behind an
  /// old query, then show exactly that day or account.
  void _applyDayRequest() {
    final request = widget.dayRequest;
    if (request == null || !mounted) return;
    final day = request.day;
    final account = request.accountId;
    if (day == null && (account == null || account.isEmpty)) return;
    _debounce?.cancel();
    setState(() {
      _view = 'entries';
      _query = '';
      _searchCtrl.clear();
      _hasSearchText = false;
      _type = 'all';
      _cat = 'all';
      _payment = 'all';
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
    _listCtrl.dispose();
    _pillCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// 0 (fully shown) to 1 (fully hidden) across the first ~220 px of
  /// list scroll. Linear on purpose: the top area melts away steadily
  /// with the finger, not in a snap.
  double _collapseT() {
    if (_view != 'entries') return 0;
    final off = _listCtrl.hasClients ? _listCtrl.offset : 0.0;
    return (off / 220).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final filtered = _view == 'entries' ? _filtered(store) : const <Txn>[];

    return CollapsingTopBarHost(
      controller: _listCtrl,
      child: NestedScrollView(
        controller: _listCtrl,
        headerSliverBuilder: (context, _) => [
          CollapsingTopBar(
            title: const TopBarTitle('History'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _headerAction(
                  colors,
                  Icons.file_download_outlined,
                  'Export CSV',
                  filtered.isEmpty
                      ? null
                      : () => _exportCsv(context, store, filtered),
                ),
                SettingsAvatarButton.fromStore(
                  store,
                  onTap: widget.onOpenSettings,
                  tapSize: TopBarTokens.trailingLayoutTapTarget,
                ),
              ],
            ),
            controller: _listCtrl,
          ),
        ],
        body: LayoutBuilder(
          builder: (context, constraints) {
            // Local 20dp phone margin, centred and capped at 880dp, measured
            // from the body width so the shell's NavigationRail does not shift
            // the column on desktop.
            final hPad = math.max(
              Spacing.screen,
              (constraints.maxWidth - kPageMaxWidth) / 2,
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _collapsible(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(
                          top: Spacing.md,
                          left: hPad,
                          right: hPad,
                        ),
                        child: _searchField(colors),
                      ),
                      const SizedBox(height: Spacing.md),
                      // Full bleed: 20 dp at both screen edges, while the
                      // search field and list keep the page margin.
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.screen,
                        ),
                        child: _pillRow(colors, store),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(
                          top: DesignTokens.historySummaryTop,
                          left: Spacing.screen,
                          right: Spacing.screen,
                        ),
                        child: _summaryBar(colors, filtered),
                      ),
                      const SizedBox(height: Spacing.md),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: hPad),
                    child: _viewTransition(
                      _view == 'entries'
                          ? _entriesBody(colors, store, filtered)
                          : _view == 'cats'
                              ? _categoriesBody(colors, store)
                              : _projectsBody(colors, store),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ---------- header ----------

  Widget _headerAction(
    AppColors colors,
    IconData icon,
    String tooltip,
    VoidCallback? onPressed,
  ) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      iconSize: 20,
      style: IconButton.styleFrom(
        minimumSize: const Size(
          TopBarTokens.trailingLayoutTapTarget,
          TopBarTokens.trailingLayoutTapTarget,
        ),
      ),
      icon: Icon(
        icon,
        color: onPressed == null
            ? colors.textSecondary.withValues(alpha: 0.35)
            : colors.textSecondary,
      ),
    );
  }

  /// Fades and shrinks a header block away as the list scrolls.
  Widget _collapsible(Widget child) {
    return AnimatedBuilder(
      animation: _listCtrl,
      child: child,
      builder: (context, child) {
        final t = _collapseT();
        if (t <= 0) return child!;
        return IgnorePointer(
          ignoring: t > 0.5,
          child: Opacity(
            opacity: 1 - t,
            // ClipRect matters: Align's heightFactor shrinks the box but
            // the child keeps painting past it, which would ghost the
            // header behind the list rows.
            child: ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: 1 - t,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------- search + filters ----------

  Widget _searchField(AppColors colors) {
    final fieldRadius = BorderRadius.circular(DesignTokens.searchRadius);
    final fieldSide = BorderSide(color: colors.cardBorder, width: 1);
    return SizedBox(
      height: DesignTokens.searchHeight,
      child: TextField(
        key: const Key('history-search'),
        controller: _searchCtrl,
        focusNode: _searchFocus,
        style: AppType.body.copyWith(
          fontSize: DesignTokens.historySearchHintSize,
          color: colors.textPrimary,
        ),
        textInputAction: TextInputAction.search,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'Search notes, categories, modes',
          hintStyle: AppType.body.copyWith(
            fontSize: DesignTokens.historySearchHintSize,
            color: colors.textSecondary,
          ),
          // The decorator ignores contentPadding.left when a prefix exists,
          // so inset the glyph itself. 12dp puts its centre exactly on the
          // calendar icon centre of the "This month" pill below (page 20 +
          // pill padding 13 + half of its 16dp icon = 41dp).
          prefixIcon: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Icon(
              Icons.search,
              size: DesignTokens.historySearchLeadingIcon,
              color: colors.textSecondary,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(
            minHeight: DesignTokens.searchHeight,
          ),
          // Both trailing controls keep a full 44dp tap box. With the old
          // unconstrained IconButtons the glyphs sat against the field edge
          // and looked clipped, especially at narrow desktop widths.
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: _sortKey,
                tooltip: 'Sort entries',
                onPressed: () => _openMenu(
                  _sortKey,
                  items: _sortItems,
                  selected: _sort,
                  onSelected: (value) {
                    Haptics.selection();
                    setState(() => _sort = value);
                  },
                  anchorOverlay: const SizedBox.shrink(),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: Spacing.tapCompact,
                  minHeight: Spacing.tapCompact,
                ),
                icon: Icon(
                  Icons.swap_vert,
                  size: DesignTokens.historySearchTrailingIcon,
                  color: colors.textSecondary,
                ),
              ),
              if (_hasSearchText)
                IconButton(
                  tooltip: 'Clear search',
                  onPressed: _clearQuery,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: Spacing.tapCompact,
                    minHeight: Spacing.tapCompact,
                  ),
                  icon: Icon(
                    Icons.close,
                    size: DesignTokens.historySearchLeadingIcon,
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
          suffixIconConstraints: const BoxConstraints(
            minHeight: DesignTokens.searchHeight,
          ),
          filled: true,
          fillColor: colors.card,
          isDense: true,
          contentPadding: const EdgeInsets.only(
            left: DesignTokens.historySearchPadding,
            right: Spacing.sm,
          ),
          border: OutlineInputBorder(
            borderRadius: fieldRadius,
            borderSide: fieldSide,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: fieldRadius,
            borderSide: fieldSide,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: fieldRadius,
            borderSide: BorderSide(color: colors.accent, width: 1),
          ),
        ),
      ),
    );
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

  List<HistoryMenuItem> _dateItems(AppColors colors) => [
        const HistoryMenuItem(value: 'month', label: 'This month'),
        const HistoryMenuItem(value: 'lastMonth', label: 'Last month'),
        const HistoryMenuItem(value: 'fy', label: 'Current FY'),
        const HistoryMenuItem(value: 'all', label: 'All time'),
        HistoryMenuItem(
          value: 'custom',
          label: 'Custom Range',
          icon: Icons.calendar_month_outlined,
          iconColor: colors.accent,
          dividerBefore: true,
        ),
      ];

  List<HistoryMenuItem> _categoryItems(ExpenseStore store) => [
        const HistoryMenuItem(value: 'all', label: 'All categories'),
        for (final c in store.categories)
          HistoryMenuItem(
            value: c.id,
            label: c.name,
            icon: c.iconData,
            iconColor: c.colorValue,
          ),
      ];

  List<HistoryMenuItem> _paymentItems() => [
        const HistoryMenuItem(value: 'all', label: 'All methods'),
        for (final m in _modes)
          HistoryMenuItem(
            value: m.value,
            label: m.label,
            icon: paymentIconForType(m.value),
          ),
      ];

  List<HistoryMenuItem> _eventItems(ExpenseStore store) => [
        const HistoryMenuItem(value: 'all', label: 'All events'),
        for (final p in store.projects)
          HistoryMenuItem(
            value: p.id,
            label: p.name,
            icon: p.iconData,
            iconColor: p.colorValue,
          ),
      ];

  List<HistoryMenuItem> _accountItems(ExpenseStore store) => [
        const HistoryMenuItem(value: 'all', label: 'All Accounts'),
        for (final l in store.ledgers())
          HistoryMenuItem(value: l.id, label: l.name, icon: l.iconData),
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
          _datePill(colors),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _allPillKey,
            colors: colors,
            label: _type == 'all' ? 'All' : _type == 'expense' ? 'Expense' : 'Income',
            active: _type != 'all',
            items: const [
              HistoryMenuItem(value: 'all', label: 'All'),
              HistoryMenuItem(value: 'expense', label: 'Expense'),
              HistoryMenuItem(value: 'income', label: 'Income'),
            ],
            selected: _type,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _type = value);
            },
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _catPillKey,
            colors: colors,
            label: _cat == 'all' ? 'Category' : store.categoryOf(_cat).name,
            active: _cat != 'all',
            items: _categoryItems(store),
            selected: _cat,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _cat = value);
            },
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _paymentPillKey,
            colors: colors,
            label: () {
              if (_payment == 'all') return 'Payment';
              for (final m in _modes) {
                if (m.value == _payment) return m.label;
              }
              return 'Payment';
            }(),
            active: _payment != 'all',
            items: _paymentItems(),
            selected: _payment,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _payment = value);
            },
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _eventPillKey,
            colors: colors,
            label: _event == 'all' ? 'Event' : store.projectOf(_event).name,
            active: _event != 'all',
            items: _eventItems(store),
            selected: _event,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _event = value);
            },
          ),
          const SizedBox(width: AppChip.gap),
          _pill(
            anchorKey: _accountPillKey,
            colors: colors,
            label: () {
              if (_account == 'all') return 'Account';
              for (final l in store.ledgers()) {
                if (l.id == _account) return l.name;
              }
              // A legacy Insights request may carry a payment-account id.
              return store.accountName(_account);
            }(),
            active: _account != 'all',
            alignRight: true,
            items: _accountItems(store),
            selected: _account,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _account = value);
            },
          ),
        ],
      ),
    );
  }

  /// Spent / Income / Net over exactly the entries the list shows. [filtered]
  /// is already after every pill, search and account filter, so a rebuild after
  /// any of those changes recomputes all three numbers together.
  Widget _summaryBar(AppColors colors, List<Txn> filtered) {
    var spent = 0.0;
    var income = 0.0;
    for (final t in filtered) {
      if (t.isExpense) {
        spent += t.amount;
      } else {
        income += t.amount;
      }
    }
    final net = income - spent;

    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: Radii.cardLargeRadius,
        border: Border.all(
          color: colors.textPrimary.withValues(
            alpha: DesignTokens.historySummaryBorderAlpha,
          ),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          _summaryCell(colors, 'Spent', spent, colors.expense),
          _summaryDivider(colors),
          _summaryCell(colors, 'Income', income, colors.income),
          _summaryDivider(colors),
          _summaryCell(
            colors,
            'Net',
            net.abs(),
            net < 0 ? colors.expense : colors.income,
            negative: net < 0,
          ),
        ],
      ),
    );
  }

  Widget _summaryCell(
    AppColors colors,
    String label,
    double value,
    Color color, {
    bool negative = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: DesignTokens.historySummaryPadV,
        ),
        child: Column(
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontSize: DesignTokens.historySummaryLabelSize,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: DesignTokens.historySummaryLabelGap),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: _summaryAmount(value, color, negative: negative),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryDivider(AppColors colors) {
    return Container(
      width: 1,
      height: DesignTokens.historySummaryDividerHeight,
      color: colors.textPrimary.withValues(
        alpha: DesignTokens.historySummaryDividerAlpha,
      ),
    );
  }

  /// Same grouped number as the rest of the app, with the symbol at 12/600 and
  /// 85% opacity and a real minus sign in front of a negative Net.
  Widget _summaryAmount(
    double value,
    Color color, {
    required bool negative,
  }) {
    final digitsStyle = AppType.statValue.copyWith(
      fontSize: DesignTokens.historySummaryValueSize,
      fontWeight: FontWeight.w700,
      letterSpacing: DesignTokens.historySummaryValueSpacing,
      color: color,
    );
    final symbolStyle = digitsStyle.copyWith(
      fontSize: DesignTokens.historySummarySymbolSize,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      color: color.withValues(alpha: DesignTokens.historySummarySymbolAlpha),
      fontFeatures: const <FontFeature>[],
    );
    final sign = negative ? '\u2212' : '';
    return Semantics(
      label: '$sign${money(value)}',
      child: ExcludeSemantics(
        child: RichText(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            children: [
              TextSpan(text: '${displaySymbol()} ', style: symbolStyle),
              TextSpan(text: '$sign${moneyNumber(value)}', style: digitsStyle),
            ],
          ),
        ),
      ),
    );
  }

  /// The Date pill is the shared menu pill until a custom range is applied;
  /// then it shows the range with a close glyph instead of the chevron.
  Widget _datePill(AppColors colors, {bool overlay = false}) {
    if (_dateKey == 'custom' && _customFrom != null && _customTo != null) {
      return _customRangePill(colors, overlay: overlay);
    }
    return _pill(
      anchorKey: _datePillKey,
      colors: colors,
      label: _dateLabel,
      active: true,
      leadingCalendar: true,
      items: _dateItems(colors),
      selected: _dateKey,
      overlay: overlay,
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

  Widget _customRangePill(AppColors colors, {required bool overlay}) {
    final fill = colors.accent.withValues(alpha: 0.14);
    final border = overlay
        ? colors.textPrimary.withValues(alpha: 0.30)
        : colors.accent.withValues(alpha: 0.35);
    final text = overlay ? colors.textPrimary : colors.accent;
    final radius = BorderRadius.circular(DesignTokens.pillRadius);
    return SizedBox(
      key: overlay ? null : _datePillKey,
      height: DesignTokens.pillHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: radius,
          border: Border.all(color: border),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: HistoryFilterPill.padX),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  borderRadius: radius,
                  onTap: overlay
                      ? null
                      : () => _openMenu(
                            _datePillKey,
                            items: _dateItems(colors),
                            // No row is highlighted while this pill is shown.
                            selected: '',
                            onSelected: _onDateSelected,
                            anchorOverlay: _customRangePill(
                              colors,
                              overlay: true,
                            ),
                          ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        size: HistoryFilterPill.calendarIcon,
                        color: text,
                      ),
                      const SizedBox(width: HistoryFilterPill.gap),
                      Text(
                        _dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          fontSize: DesignTokens.chipLabelSize,
                          fontWeight: FontWeight.w500,
                          color: text,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: HistoryFilterPill.gap),
                SizedBox(
                  width: 24,
                  height: DesignTokens.pillHeight,
                  child: InkWell(
                    borderRadius: radius,
                    onTap: overlay ? null : _resetDateToMonth,
                    child: Center(
                      child: Icon(
                        Icons.close,
                        size: 14,
                        color: text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
    bool overlay = false,
  }) {
    return HistoryFilterPill(
      key: overlay ? null : anchorKey,
      label: label,
      active: active,
      open: !overlay && _openMenuKey == anchorKey,
      leadingCalendar: leadingCalendar,
      onTap: overlay
          ? null
          : () => _openMenu(
                anchorKey,
                items: items,
                selected: selected,
                onSelected: onSelected,
                alignRight: alignRight,
                // A bright copy of this pill is drawn above the scrim.
                anchorOverlay: _pill(
                  anchorKey: anchorKey,
                  colors: colors,
                  label: label,
                  active: active,
                  leadingCalendar: leadingCalendar,
                  items: items,
                  selected: selected,
                  onSelected: onSelected,
                  overlay: true,
                ),
              ),
    );
  }

  /// Scrolls a pill fully into view, measures it, then opens the shared menu.
  Future<void> _openMenu(
    GlobalKey key, {
    required List<HistoryMenuItem> items,
    required String selected,
    required ValueChanged<String> onSelected,
    required Widget anchorOverlay,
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
      anchorOverlay: anchorOverlay,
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
      _event = 'all';
      _account = 'all';
      _sort = 'newest';
      _dateKey = 'month';
      _customFrom = null;
      _customTo = null;
      _customLabel = null;
    });
    widget.searchRequest?.setQuery('');
  }

  // ---------- entries ----------

  /// Legacy entries without an account id are grouped by their mode's
  /// default account, matching "How you pay" and the Add/Edit pickers.
  String _accountIdOf(ExpenseStore store, Txn t) => t.accountId.isEmpty
      ? store.accountIdForModeOrDefault(t.mode)
      : t.accountId;

  /// True when [d] lies in the selected date window. The FY option reuses
  /// the app calendar's fiscal-year helper, so AD and BS modes stay in step.
  bool _inDateWindow(DateTime d) {
    final now = DateTime.now();
    switch (_dateKey) {
      case 'month':
        return appCalendar.periodOf(now).contains(d);
      case 'lastMonth':
        return appCalendar.previous(appCalendar.periodOf(now)).contains(d);
      case 'fy':
        return appCalendar.fiscalYearOf(now).contains(d);
      case 'custom':
        final from = _customFrom;
        final to = _customTo;
        if (from == null || to == null) return true;
        // Inclusive whole days: 00:00 on the start through 23:59:59 on the end.
        final start = DateTime(from.year, from.month, from.day);
        final end = DateTime(to.year, to.month, to.day, 23, 59, 59);
        return !d.isBefore(start) && !d.isAfter(end);
      case 'all':
        return true;
      default:
        return true;
    }
  }

  List<Txn> _filtered(ExpenseStore store) {
    final q = _query.toLowerCase();
    final list = store.ledgerTransactions.where((t) {
      if (_type != 'all' && t.type != _type) return false;
      if (_cat != 'all' && t.categoryId != _cat) return false;
      if (_payment != 'all' && t.mode != _payment) return false;
      if (_event != 'all' && t.projectId != _event) return false;
      if (_account != 'all') {
        final ledgerId = t.ledgerId.isEmpty ? store.currentLedger.id : t.ledgerId;
        // Insights still sends a legacy payment-account id through
        // HistoryDayRequest; keep that path working alongside ledger ids.
        if (ledgerId != _account && _accountIdOf(store, t) != _account) {
          return false;
        }
      }
      if (!_inDateWindow(t.dateTime)) return false;
      if (q.isNotEmpty) {
        final c = store.categoryOf(t.categoryId).name.toLowerCase();
        final account = store.accountName(t.effectiveAccountId);
        if (!t.note.toLowerCase().contains(q) &&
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

  Widget _entriesBody(
    AppColors colors,
    ExpenseStore store,
    List<Txn> filtered,
  ) {
    if (filtered.isEmpty) return _entriesEmpty(store);

    final days = _dayGroups(store, filtered);
    return ListView.builder(
      key: const PageStorageKey('history-entries'),
      padding: EdgeInsets.only(
        top: Spacing.xs,
        bottom:
            tabScrollBottomPadding(context) + TopBarTokens.scrollSlack(context),
      ),
      itemCount: days.length,
      itemBuilder: (context, i) => _daySection(colors, store, days[i]),
    );
  }

  Widget _entriesEmpty(ExpenseStore store) {
    final filtering =
        _query.isNotEmpty ||
        _type != 'all' ||
        _cat != 'all' ||
        _payment != 'all' ||
        _event != 'all' ||
        _account != 'all' ||
        _dateKey != 'month';
    if (store.ledgerTransactions.isEmpty && !filtering) {
      return const EmptyState(
        icon: Icons.receipt_long_outlined,
        message: 'No entries yet. Add one from Home.',
        padding: EdgeInsets.symmetric(vertical: Spacing.xxl),
      );
    }
    return EmptyState(
      icon: Icons.search_off,
      message: 'Nothing found.',
      actionLabel: 'Clear filters',
      onAction: _clearAll,
      padding: const EdgeInsets.symmetric(vertical: Spacing.xxl),
    );
  }

  Widget _daySection(
    AppColors colors,
    ExpenseStore store,
    _DayGroup day,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xs,
            DesignTokens.historyDayHeaderTop,
            Spacing.xs,
            Spacing.sm,
          ),
          child: Row(
            children: [
              Text(
                _dayLabel(day.date).toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.captionStrong.copyWith(
                  fontSize: DesignTokens.historyDayLabelSize,
                  letterSpacing: DesignTokens.historyDayLabelSpacing,
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                () {
                  final net = day.items.fold<double>(0, (sum, item) {
                    if (item is! Txn) return sum;
                    return sum +
                        (item.isExpense ? -item.amount : item.amount);
                  });
                  final sign = net >= 0 ? '+' : '\u2212';
                  return '$sign${money(net.abs())}';
                }(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.caption.copyWith(
                  fontSize: DesignTokens.historyDayNetSize,
                  color: colors.textSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        AppCard.group(
          children: [
            for (final item in day.items)
              if (item is Txn)
                _entryRow(colors, store, item)
              else
                _eventGroup(store, item as (Project, List<Txn>)),
          ],
        ),
      ],
    );
  }

  Widget _eventGroup(ExpenseStore store, (Project, List<Txn>) group) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.xs,
        vertical: Spacing.xs,
      ),
      child: EventBranchGroup(
        key: ValueKey('evt-${group.$1.id}'),
        store: store,
        project: group.$1,
        txns: group.$2,
      ),
    );
  }

  Widget _entryRow(AppColors colors, ExpenseStore store, Txn txn) {
    final c = store.categoryOf(txn.categoryId);
    final title = txn.note.isEmpty ? c.name : txn.note;
    final account = store.accountName(txn.effectiveAccountId);
    final subtitle = txn.note.isEmpty ? account : '${c.name} · $account';
    final receiptMark = FutureBuilder<bool>(
      future: ReceiptStore.create().then((s) => s.hasFor(txn.id)),
      builder: (context, snap) => snap.data == true
          ? Padding(
              padding: const EdgeInsets.only(left: Spacing.xs),
              child: Icon(
                Icons.attach_file,
                size: 14,
                color: colors.textSecondary,
              ),
            )
          : const SizedBox.shrink(),
    );

    return Slidable(
      key: ValueKey(txn.id),
      endActionPane: ActionPane(
        motion: const BehindMotion(),
        extentRatio: 0.32,
        children: [
          SlidableAction(
            onPressed: (_) {
              Haptics.tap();
              deleteWithUndo(context, store, txn);
            },
            backgroundColor: colors.expense,
            foregroundColor: colors.onAccent,
            icon: Icons.delete_outline,
            label: 'Delete',
          ),
        ],
      ),
      child: GestureDetector(
        // AppListRow owns the tap; long press still opens the same sheet.
        onLongPress: () => showEntryActions(context, store, txn),
        child: AppListRow(
          category: c,
          title: title,
          subtitle: subtitle,
          amount: '${txn.type == 'income' ? '+' : '\u2212'}'
              '${money(txn.amount)}',
          amountColor: txn.type == 'income'
              ? colors.income
              : colors.expense,
          trailing: receiptMark,
          onTap: () => showEntryActions(context, store, txn),
        ),
      ),
    );
  }

  // ---------- categories ----------

  Widget _categoriesBody(AppColors colors, ExpenseStore store) {
    final month = store.monthly(DateTime.now()).byCategory;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Spacing.xs),
          child: SectionHeader(
            'Categories & budgets',
            trailing: TextButton.icon(
              onPressed: () => _addCategoryDialog(context, store),
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                textStyle: AppType.body.copyWith(
                  fontSize: DesignTokens.eventGroupHeaderNameSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New'),
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Expanded(
          child: store.categories.isEmpty
              ? EmptyState(
                  icon: Icons.category_outlined,
                  message: 'No categories yet.',
                  actionLabel: 'Add category',
                  onAction: () => _addCategoryDialog(context, store),
                )
              : ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  padding: EdgeInsets.only(
                    bottom:
                        tabScrollBottomPadding(context) +
                        TopBarTokens.scrollSlack(context),
                  ),
                  itemCount: store.categories.length,
                  onReorderItem: (oldI, newI) async {
                    await store.moveCategoryTo(store.categories[oldI].id, newI);
                  },
                  proxyDecorator: (child, index, animation) {
                    return AnimatedBuilder(
                      animation: animation,
                      builder: (context, _) {
                        final lift = Curves.easeOut.transform(animation.value);
                        return Transform.scale(
                          scale: 1 + 0.015 * lift,
                          child: Material(
                            color: Colors.transparent,
                            child: child,
                          ),
                        );
                      },
                      child: child,
                    );
                  },
                  itemBuilder: (context, i) {
                    final c = store.categories[i];
                    return _categoryCard(
                      colors,
                      store,
                      c,
                      spent: month[c.id] ?? 0,
                      index: i,
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _categoryCard(
    AppColors colors,
    ExpenseStore store,
    Category category, {
    required double spent,
    required int index,
  }) {
    final amount = store.budgetFor(category.id);
    final over = amount > 0 && spent > amount;
    final budget = amount > 0 ? 'Budget ${money(amount)}' : 'No budget';
    return Padding(
      key: ValueKey(category.id),
      padding: const EdgeInsets.only(bottom: Spacing.sm),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CategoryEntriesScreen(category: category),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.md,
              Spacing.sm,
              Spacing.xs,
              Spacing.sm,
            ),
            child: Row(
              children: [
                CategoryTile(
                  category: category,
                  size: DesignTokens.eventGroupRowTile,
                  iconSize: 18,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                        fontSize: DesignTokens.eventGroupHeaderNameSize,
                        fontWeight: FontWeight.w600,
                      ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${money(spent)} spent · $budget',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          fontSize: 12,
                          color: over ? colors.expense : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Customize',
                  onPressed: () => _customizeCategory(context, store, category),
                  icon: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.all(Spacing.md),
                    child: Icon(
                      Icons.drag_handle,
                      size: 20,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- events ----------

  Widget _projectsBody(AppColors colors, ExpenseStore store) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Spacing.xs),
          child: SectionHeader(
            'Events',
            trailing: TextButton.icon(
              onPressed: () => _addProjectDialog(context, store),
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                textStyle: AppType.body.copyWith(
                  fontSize: DesignTokens.eventGroupHeaderNameSize,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New'),
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        Expanded(
          child: store.projects.isEmpty
              ? EmptyState(
                  icon: Icons.event_outlined,
                  message: 'No events yet.',
                  actionLabel: 'New event',
                  onAction: () => _addProjectDialog(context, store),
                )
              : ListView.builder(
                  padding: EdgeInsets.only(
                    bottom:
                        tabScrollBottomPadding(context) +
                        TopBarTokens.scrollSlack(context),
                  ),
                  itemCount: store.projects.length,
                  itemBuilder: (context, i) {
                    final p = store.projects[i];
                    final txns = store.projectTxns(p.id).toList()
                      ..sort((a, b) => b.date.compareTo(a.date));
                    return _eventCard(colors, store, p, txns);
                  },
                ),
        ),
      ],
    );
  }

  Widget _eventCard(
    AppColors colors,
    ExpenseStore store,
    Project project,
    List<Txn> txns,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.md),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            EventBranchGroup(
              key: ValueKey('events-${project.id}'),
              store: store,
              project: project,
              txns: txns,
              initiallyExpanded: false,
            ),
            Divider(height: 1, thickness: 1, color: colors.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.sm,
                vertical: Spacing.xs,
              ),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: Spacing.xs,
                overflowSpacing: 0,
                children: [
                  TextButton.icon(
                    onPressed: () => shareEventReport(context, store, project),
                    icon: const Icon(Icons.ios_share, size: 17),
                    label: const Text('Share'),
                  ),
                  TextButton.icon(
                    onPressed: () => _customizeProject(context, store, project),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Edit'),
                  ),
                  TextButton.icon(
                    onPressed: () => _confirmDeleteProject(
                      context,
                      store,
                      project.id,
                      project.name,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.expense,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('Delete event'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- shared motion ----------

  /// A fresh view fades and rises into place when the tabs change. Keyed by
  /// view, so it never keeps the outgoing list (and its ScrollController)
  /// alive behind the new one.
  Widget _viewTransition(Widget child) {
    final duration = Motion.of(context, Motion.base);
    if (duration == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(_view),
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

  // The calendar action leaves the bar in prompt 3 and moves into the search
  // field in prompt 6; keep the picker ready for that hookup.
  // ignore: unused_element
  Future<void> _pickDay(BuildContext context) async {
    final picked = await showAppDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: _customFrom ?? DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() {
        _dateKey = 'custom';
        _customFrom = picked;
        _customTo = picked;
        _customLabel = dayStr(picked);
      });
    }
  }

  Future<void> _addProjectDialog(
    BuildContext context,
    ExpenseStore store,
  ) async {
    final name = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New event'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(
                labelText: 'Name (Trekking, Outing...)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      await store.addProject(name.text.trim(), note.text.trim());
    }
  }

  Future<void> _customizeProject(
    BuildContext context,
    ExpenseStore store,
    Project p,
  ) async {
    final name = TextEditingController(text: p.name);
    final note = TextEditingController(text: p.note);
    var icon = p.icon;
    var color = p.color;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Edit ${p.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Icon'),
                const SizedBox(height: 4),
                GridView.count(
                  crossAxisCount: 6,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final i in kIconChoices)
                      GestureDetector(
                        onTap: () => setD(() => icon = i.codePoint),
                        child: CircleAvatar(
                          backgroundColor: i.codePoint == icon
                              ? Theme.of(ctx).colorScheme.primaryContainer
                              : Colors.transparent,
                          child: Icon(
                            i,
                            color: i.codePoint == icon
                                ? Theme.of(ctx).colorScheme.onPrimaryContainer
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('Colour'),
                const SizedBox(height: 4),
                GridView.count(
                  crossAxisCount: 6,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [
                    for (final v in kColorChoices)
                      GestureDetector(
                        onTap: () => setD(() => color = v),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Color(v),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: color == v
                                  ? Theme.of(ctx).colorScheme.onSurface
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      await store.updateProject(
        p.id,
        name: name.text,
        note: note.text,
        icon: icon,
        color: color,
      );
    }
  }

  Future<void> _confirmDeleteProject(
    BuildContext context,
    ExpenseStore store,
    String id,
    String name,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete "$name"?'),
        content: const Text('Its entries stay in History, just untagged.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await store.deleteProject(id);
  }

  /// Rename, budget, icon and color for a category - plus delete
  /// (its entries move to Other; Other itself cannot go).
  Future<void> _customizeCategory(
    BuildContext context,
    ExpenseStore store,
    Category c,
  ) async {
    final name = TextEditingController(text: c.name);
    final currentBudget = store.budgetFor(c.id);
    final budget = TextEditingController(
      text: currentBudget > 0 ? currentBudget.toStringAsFixed(0) : '',
    );
    var icon = c.icon;
    var color = c.color;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Edit ${c.name}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: budget,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Monthly budget (0 = none)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Icon'),
                const SizedBox(height: 4),
                GridView.count(
                  crossAxisCount: 6,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final i in kIconChoices)
                      GestureDetector(
                        onTap: () => setD(() => icon = i.codePoint),
                        child: CircleAvatar(
                          backgroundColor: i.codePoint == icon
                              ? Theme.of(ctx).colorScheme.primaryContainer
                              : Colors.transparent,
                          child: Icon(
                            i,
                            color: i.codePoint == icon
                                ? Theme.of(ctx).colorScheme.onPrimaryContainer
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text('Colour'),
                const SizedBox(height: 4),
                GridView.count(
                  crossAxisCount: 6,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  children: [
                    for (final v in kColorChoices)
                      GestureDetector(
                        onTap: () => setD(() => color = v),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Color(v),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: color == v
                                  ? Theme.of(ctx).colorScheme.onSurface
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            if (c.id != 'other')
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('delete'),
                child: Text(
                  'Delete',
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'delete') {
      final used =
          store.ledgerTransactions.where((t) => t.categoryId == c.id).length;
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Delete "${c.name}"?'),
          content: Text(
            used == 0
                ? 'It is not used anywhere.'
                : '$used entr${used == 1 ? 'y moves' : 'ies move'} to Other.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (yes == true && context.mounted) {
        await store.deleteCategory(c.id);
      }
      return;
    }
    final b = double.tryParse(budget.text.trim().replaceAll(',', '')) ?? 0;
    await store.updateCategory(
      c.id,
      name: name.text,
      icon: icon,
      color: color,
      budget: b < 0 ? 0 : b,
    );
  }

  Future<void> _addCategoryDialog(
    BuildContext context,
    ExpenseStore store,
  ) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New category'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await store.addCategory(ctrl.text.trim());
    }
  }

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
    final now = DateTime.now();
    await FileSync.exportJson(
      context,
      csv,
      'expense-${now.year}-${now.month}.csv',
    );
  }
}

/// One day's rows in the entries list.
class _DayGroup {
  final DateTime date;
  final List<Object> items = [];

  _DayGroup(this.date);
}
