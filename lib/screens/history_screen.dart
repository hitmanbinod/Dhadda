import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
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
import '../widgets/page.dart'
    show kPageMaxWidth, oneHandedBottomPadding, tabScrollBottomPadding;
import '../widgets/profile_avatar.dart';
import '../widgets/section_header.dart';
import '../widgets/segmented_tabs.dart';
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
  static const _views = ['entries', 'cats', 'projects'];

  String _view = 'entries'; // entries | cats | projects
  String _query = '';
  String _type = 'all'; // all | expense | income
  String _cat = 'all';
  DateTime? _dayFilter;
  String? _accountFilter;
  Timer? _debounce;
  bool _hasSearchText = false;

  /// Single source of truth for the shared collapsing top bar. Also drives
  /// this tab's existing search/filter collapse.
  final ScrollController _listCtrl = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _dayFilter = widget.dayRequest?.day;
    _accountFilter = widget.dayRequest?.accountId;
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
      _dayFilter = day == null ? null : DateTime(day.year, day.month, day.day);
      _accountFilter = account;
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
                SettingsAvatarButton(
                  name: store.userName,
                  style: store.avatarStyle,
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

            return Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!store.oneHanded)
                    _segmented(top: DesignTokens.historyTabsTop),
                  if (_view == 'entries') ...[
                    _collapsible(_searchAndFilters(colors, store)),
                    Expanded(
                      child: _viewTransition(
                        _entriesBody(colors, store, filtered),
                      ),
                    ),
                  ] else
                    Expanded(
                      child: _viewTransition(
                        _view == 'cats'
                            ? _categoriesBody(colors, store)
                            : _projectsBody(colors, store),
                      ),
                    ),
                  if (store.oneHanded)
                    Padding(
                      padding: EdgeInsets.only(
                        top: Spacing.sm,
                        bottom: oneHandedBottomPadding(context),
                      ),
                      child: _segmented(top: Spacing.sm),
                    ),
                ],
              ),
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

  Widget _segmented({required double top}) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: SegmentedTabs(
        labels: const ['Entries', 'Categories', 'Events'],
        selectedIndex: _views.indexOf(_view),
        onChanged: (i) => _setView(_views[i]),
      ),
    );
  }

  void _setView(String view) {
    if (_view == view) return;
    FocusScope.of(context).unfocus();
    if (_listCtrl.hasClients) _listCtrl.jumpTo(0);
    setState(() => _view = view);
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

  Widget _searchAndFilters(AppColors colors, ExpenseStore store) {
    final fieldRadius = BorderRadius.circular(DesignTokens.searchRadius);
    final fieldSide = BorderSide(color: colors.cardBorder, width: 1);
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.md, bottom: Spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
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
                prefixIcon: Icon(
                  Icons.search,
                  size: DesignTokens.historySearchLeadingIcon,
                  color: colors.textSecondary,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: DesignTokens.historySearchLeadingTap,
                  minHeight: DesignTokens.historySearchLeadingTap,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Jump to date',
                      onPressed: () => _pickDay(context),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: DesignTokens.historySearchTap,
                        minHeight: DesignTokens.historySearchTap,
                      ),
                      icon: Icon(
                        Icons.calendar_today_outlined,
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
                          minWidth: DesignTokens.historySearchTap,
                          minHeight: DesignTokens.historySearchTap,
                        ),
                        icon: Icon(
                          Icons.close,
                          size: DesignTokens.historySearchLeadingIcon,
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
                suffixIconConstraints: const BoxConstraints(),
                filled: true,
                fillColor: colors.card,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: DesignTokens.historySearchPadding,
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
          ),
          const SizedBox(height: Spacing.md),
          _filterRow(colors, store),
        ],
      ),
    );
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
      _dayFilter = null;
      _accountFilter = null;
    });
    widget.searchRequest?.setQuery('');
  }

  Widget _filterRow(AppColors colors, ExpenseStore store) {
    final hasFilters =
        _type != 'all' ||
        _cat != 'all' ||
        _dayFilter != null ||
        _accountFilter != null;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          AppChip(
            label: 'All',
            selected: _type == 'all' && _cat == 'all',
            onTap: () {
              Haptics.selection();
              setState(() {
                _type = 'all';
                _cat = 'all';
              });
            },
          ),
          const SizedBox(width: AppChip.gap),
          AppChip(
            label: 'Expense',
            selected: _type == 'expense',
            onTap: () {
              Haptics.selection();
              setState(() => _type = 'expense');
            },
          ),
          const SizedBox(width: AppChip.gap),
          AppChip(
            label: 'Income',
            selected: _type == 'income',
            onTap: () {
              Haptics.selection();
              setState(() => _type = 'income');
            },
          ),
          const SizedBox(width: AppChip.gap),
          PopupMenuButton<String>(
            tooltip: 'Filter by category',
            padding: EdgeInsets.zero,
            initialValue: _cat,
            onSelected: (value) {
              Haptics.selection();
              setState(() => _cat = value);
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('All categories')),
              for (final c in store.categories)
                PopupMenuItem(value: c.id, child: Text(c.name)),
            ],
            child: AppChip(
              label: _cat == 'all' ? 'Category' : store.categoryOf(_cat).name,
              trailingIcon: Icons.keyboard_arrow_down,
              selected: _cat != 'all',
            ),
          ),
          if (_dayFilter != null) ...[
            const SizedBox(width: AppChip.gap),
            Semantics(
              button: true,
              selected: true,
              label: 'Clear date filter',
              child: AppChip(
                label: dayStr(_dayFilter!),
                trailingIcon: Icons.close,
                selected: true,
                onTap: () {
                  Haptics.selection();
                  setState(() => _dayFilter = null);
                },
              ),
            ),
          ],
          if (_accountFilter != null) ...[
            const SizedBox(width: AppChip.gap),
            Semantics(
              button: true,
              selected: true,
              label: 'Clear payment filter',
              child: AppChip(
                label: store.accountName(_accountFilter!),
                trailingIcon: Icons.close,
                selected: true,
                onTap: () {
                  Haptics.selection();
                  setState(() => _accountFilter = null);
                },
              ),
            ),
          ],
          if (hasFilters || _query.isNotEmpty) ...[
            const SizedBox(width: AppChip.gap),
            TextButton(
              onPressed: _clearAll,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: AppType.caption.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Clear'),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- entries ----------

  /// Legacy entries without an account id are grouped by their mode's
  /// default account, matching "How you pay" and the Add/Edit pickers.
  String _accountIdOf(ExpenseStore store, Txn t) => t.accountId.isEmpty
      ? store.accountIdForModeOrDefault(t.mode)
      : t.accountId;

  List<Txn> _filtered(ExpenseStore store) {
    final q = _query.toLowerCase();
    return store.ledgerTransactions
        .where((t) {
          if (_type != 'all' && t.type != _type) return false;
          if (_cat != 'all' && t.categoryId != _cat) return false;
          if (_accountFilter != null &&
              _accountIdOf(store, t) != _accountFilter) {
            return false;
          }
          if (_dayFilter != null) {
            final d = t.dateTime;
            final f = _dayFilter!;
            if (d.year != f.year || d.month != f.month || d.day != f.day) {
              return false;
            }
          }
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
        })
        .toList(growable: false);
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
        _dayFilter != null ||
        _accountFilter != null;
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
              Expanded(
                child: Text(
                  _dayLabel(day.date).toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.captionStrong.copyWith(
                    fontSize: DesignTokens.historyDayLabelSize,
                    letterSpacing: DesignTokens.historyDayLabelSpacing,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Flexible(
                child: Text(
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
                  textAlign: TextAlign.end,
                  style: AppType.caption.copyWith(
                    fontSize: DesignTokens.historyDayNetSize,
                    color: colors.textSecondary,
                    fontFeatures: AppType.tabular,
                  ),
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
      initialDate: _dayFilter ?? DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() => _dayFilter = picked);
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
