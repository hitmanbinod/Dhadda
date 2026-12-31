import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../format.dart';
import 'add_loan_screen.dart';
import 'group_detail_screen.dart';
import 'new_group_screen.dart';
import 'split_bill_screen.dart';
import '../store.dart';
import '../sync/reminders.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_screen.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/loan_row.dart';
import '../widgets/loading_placeholder.dart';
import '../widgets/section_header.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/exact_alarm_prompt.dart';
import '../widgets/event_actions.dart';
import '../widgets/event_share.dart';
import '../widgets/event_thread_card.dart';
import '../widgets/form/form.dart';
import '../widgets/group_widgets.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/page.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/pair_bar.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/top_bar_action.dart';
import '../widgets/delete.dart';

/// One-shot request from the Lent launcher shortcut / shared Add button and
/// the current Ledger segment (which decides what the + button does).
class LoanAddRequest extends ChangeNotifier {
  int _tick = 0;
  int get tick => _tick;

  int _addTick = 0;
  int get addTick => _addTick;

  String _section = 'loans';
  String get section => _section;

  /// Launcher shortcut: open the add-loan form preset to "lent".
  void open() {
    _tick++;
    notifyListeners();
  }

  /// Shared + button: the Ledger screen picks the flow from [section].
  void requestAdd() {
    _addTick++;
    notifyListeners();
  }

  void setSection(String value) {
    if (_section == value) return;
    _section = value;
    notifyListeners();
  }

  /// The request owned by the running app shell, so a pushed page (Entry
  /// details) can ask Ledger to show a loan. Null when no shell is running.
  static LoanAddRequest? current;

  bool _openOwed = false;

  /// Home's "Lent out": Loans, pending, only money still owed to the owner.
  /// Taken once with [takeOpenOwed].
  bool get pendingOwed => _openOwed;

  void openOwed() {
    _openOwed = true;
    notifyListeners();
  }

  bool takeOpenOwed() {
    final open = _openOwed;
    _openOwed = false;
    return open;
  }

  String? _openLoanId;

  /// A loan Ledger should open (its own account, All filter, expanded) as
  /// soon as it can; taken once with [takeOpenLoan].
  String? get pendingLoanId => _openLoanId;

  void openLoan(String loanId) {
    _openLoanId = loanId;
    notifyListeners();
  }

  String? takeOpenLoan() {
    final id = _openLoanId;
    _openLoanId = null;
    return id;
  }
}

/// Ledger: loans, groups and events, switched in the tab header.
class LentScreen extends StatefulWidget {
  /// Opens Settings from the small avatar in the title row.
  final VoidCallback? onOpenSettings;

  /// Shortcut request to open the add-loan form preset to "lent".
  final LoanAddRequest? addRequest;

  /// Opens the QR cards screen from the header's QR action.
  final VoidCallback? onOpenQrCards;

  const LentScreen({
    super.key,
    this.onOpenSettings,
    this.addRequest,
    this.onOpenQrCards,
  });

  @override
  State<LentScreen> createState() => _LentScreenState();
}

class _LentScreenState extends State<LentScreen> {
  /// One gap between the tabs, the totals, the filters and the list.
  static const double _groupGap = Spacing.block;

  /// Event cards the user has opened on this tab.
  final Set<String> _openEvents = <String>{};

  String _section = 'loans'; // loans | groups | events
  String _filter = 'pending'; // pending | settled | all
  String _groupFilter = 'active'; // active | settled | all
  String? _typeFilter; // null | lent | borrowed (from the summary rows)
  final Set<String> _expanded = {};

  /// Single source of truth for the shared collapsing top bar.
  final ScrollController _scrollCtrl = ScrollController();

  int _lastAddTick = 0;
  int _lastSectionAddTick = 0;
  bool _addDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _lastAddTick = widget.addRequest?.tick ?? 0;
    _lastSectionAddTick = widget.addRequest?.addTick ?? 0;
    widget.addRequest?.addListener(_onAddRequest);
    if (widget.addRequest?.pendingLoanId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyOpenLoan());
    }
    if (widget.addRequest?.pendingOwed ?? false) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _applyOpenOwed());
    }
  }

  @override
  void didUpdateWidget(covariant LentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.addRequest != widget.addRequest) {
      oldWidget.addRequest?.removeListener(_onAddRequest);
      _lastAddTick = widget.addRequest?.tick ?? 0;
      _lastSectionAddTick = widget.addRequest?.addTick ?? 0;
      widget.addRequest?.addListener(_onAddRequest);
    }
  }

  void _onAddRequest() {
    _applyAddRequest();
    _applySectionAdd();
    _applyOpenLoan();
    _applyOpenOwed();
  }

  void _applyOpenOwed() {
    final request = widget.addRequest;
    if (request == null || !mounted || !request.takeOpenOwed()) return;
    setState(() {
      _section = 'loans';
      _filter = 'pending';
      _typeFilter = 'lent';
      _expanded.clear();
    });
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    request.setSection('loans');
  }

  /// A loan opened from elsewhere (Entry details' "Split with"): switch to
  /// its account, show every loan and expand it.
  Future<void> _applyOpenLoan() async {
    final request = widget.addRequest;
    if (request == null || !mounted || request.pendingLoanId == null) return;
    final id = request.takeOpenLoan();
    final store = context.read<ExpenseStore>();
    final loan = store.loans.where((l) => l.id == id).firstOrNull;
    if (loan == null) return;
    if (!store.ledgerLoans.any((l) => l.id == loan.id)) {
      await store.setCurrentLedger(loan.ledgerId);
      if (!mounted) return;
    }
    setState(() {
      _section = 'loans';
      _filter = 'all';
      _typeFilter = null;
      _expanded.add(loan.id);
    });
    request.setSection('loans');
  }

  /// The Lent launcher shortcut lands here: switch to Loans and open the
  /// full-screen add-loan form. Nothing is saved automatically.
  Future<void> _applyAddRequest() async {
    final request = widget.addRequest;
    if (request == null || !mounted || request.tick == _lastAddTick) return;
    _lastAddTick = request.tick;
    if (_addDialogOpen) return;
    _addDialogOpen = true;
    setState(() {
      _section = 'loans';
      _typeFilter = null;
    });
    request.setSection('loans');
    try {
      await _openLoanForm(
        context,
        context.read<ExpenseStore>(),
        borrowed: false,
      );
    } finally {
      _addDialogOpen = false;
    }
  }

  /// The shared + button: its action follows the selected segment.
  Future<void> _applySectionAdd() async {
    final request = widget.addRequest;
    if (request == null || !mounted || request.addTick == _lastSectionAddTick) {
      return;
    }
    _lastSectionAddTick = request.addTick;
    if (_addDialogOpen) return;
    _addDialogOpen = true;
    final store = context.read<ExpenseStore>();
    try {
      switch (request.section) {
        case 'loans':
          await _openLoanForm(context, store, borrowed: false);
        case 'events':
          await showNewEventSheet(context, store);
        case 'groups':
          await Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => NewGroupScreen(store: store)),
          );
          break;
      }
    } finally {
      _addDialogOpen = false;
    }
  }

  @override
  void dispose() {
    widget.addRequest?.removeListener(_onAddRequest);
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    return LoadingGate(
      loading: !store.loaded,
      placeholder: (_) => const _LedgerSkeleton(),
      builder: (context) => _buildLoaded(context, store),
    );
  }

  Widget _buildLoaded(BuildContext context, ExpenseStore store) {
    final colors = AppColors.of(context);
    final hPad = math.max(
      Spacing.screen,
      (MediaQuery.sizeOf(context).width - kPageMaxWidth) / 2,
    );
    final loans = store.loans.where((l) {
      if (_typeFilter != null &&
          (l.isBorrowed ? 'borrowed' : 'lent') != _typeFilter) {
        return false;
      }
      if (_filter == 'pending') return !l.settled;
      if (_filter == 'settled') return l.settled;
      return true;
    }).toList()..sort((a, b) => b.dateLent.compareTo(a.dateLent));
    final projects = [...store.projects]
      ..sort((a, b) => b.created.compareTo(a.created));
    final groups = [...store.groups]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final visibleGroups = groups.where((g) {
      if (_groupFilter == 'settled') return groupIsSettled(g);
      if (_groupFilter == 'active') return !groupIsSettled(g);
      return true;
    }).toList();
    final hasList = switch (_section) {
      'loans' => loans.isNotEmpty,
      'events' => projects.isNotEmpty,
      'groups' => groups.isNotEmpty,
      _ => false,
    };

    final control = _sectionControl(colors, hPad);
    final chips = switch (_section) {
      // Nothing to filter yet: the empty state stands alone.
      'loans' when store.loans.isNotEmpty => _filterChips(hPad),
      'groups' when groups.isNotEmpty => _groupChips(hPad),
      _ => null,
    };

    return AppScreen(
      controller: _scrollCtrl,
      title: const TopBarTitle('Ledger'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HideAmountsAction(),
          if (widget.onOpenQrCards != null) _qrAction(),
          AccountAvatarButton(store: store, onTap: widget.onOpenSettings),
        ],
      ),
      slivers: [
        // The section tabs, its totals, then its filters.
        SliverToBoxAdapter(child: control),
        if (_section == 'loans')
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, Spacing.block, hPad, 0),
              child: _summaryCard(store, colors),
            ),
          ),
        if (_section == 'groups') ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, Spacing.block, hPad, 0),
              child: _groupSummary(store, colors),
            ),
          ),
          // Splitting needs a group; until one exists the empty state below
          // offers Create group instead of a form that cannot be saved.
          if (groups.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, Spacing.block, hPad, 0),
                child: _splitBillCard(store, colors),
              ),
            ),
        ],
        if (chips != null) SliverToBoxAdapter(child: chips),
        if (_section == 'loans')
          if (loans.isEmpty)
            _emptyLoans(store, colors, hPad)
          else
            _loanList(store, loans, hPad)
        else if (_section == 'events')
          if (projects.isEmpty)
            _emptySliver(
              hPad,
              icon: AppIcons.event,
              title: 'No events yet',
              message: 'Events you create show here.',
              actionLabel: 'New event',
              actionIcon: AppIcons.add,
              onAction: () => showNewEventSheet(context, store),
            )
          else
            _eventList(store, projects, hPad)
        else if (_section == 'groups')
          if (groups.isEmpty)
            _emptySliver(
              hPad,
              icon: AppIcons.group,
              title: 'No groups yet',
              message: 'Groups you split costs in show here.',
              actionLabel: 'Create group',
              actionIcon: AppIcons.add,
              onAction: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => NewGroupScreen(store: store)),
              ),
            )
          else if (visibleGroups.isEmpty)
            _emptySliver(
              hPad,
              icon: AppIcons.searchOff,
              title: 'No matches',
              message: 'Try another filter.',
              actionLabel: 'Clear filters',
              onAction: () => setState(() => _groupFilter = 'all'),
            )
          else
            _groupList(store, visibleGroups, hPad),
      ],
      // SliverFillRemaining already ends at the viewport bottom.
      bottomPadding: hasList,
    );
  }

  /// QR cards is the tab's one extra action, so it sits in the header as a
  /// plain icon like Home's, not behind a one-row menu.
  Widget _qrAction() => TopBarAction(
    key: const Key('ledger-qr-cards'),
    icon: AppIcons.qr,
    tooltip: 'QR cards',
    onPressed: widget.onOpenQrCards,
  );

  Widget _sectionControl(AppColors colors, double hPad) {
    final index = switch (_section) {
      'loans' => 0,
      'groups' => 1,
      _ => 2,
    };
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: hPad),
      // Same control as Insights' period tabs: centred labels, one neutral
      // selected pill, muted unselected labels.
      child: SegmentedTabs(
        labels: const ['Loans', 'Groups', 'Events'],
        selectedIndex: index,
        centerLabels: true,
        onChanged: (i) {
          final section = const ['loans', 'groups', 'events'][i];
          setState(() {
            _section = section;
            _typeFilter = null;
          });
          widget.addRequest?.setSection(section);
        },
      ),
    );
  }

  Widget _filterChips(double hPad) => _evenChips(
    hPad,
    labels: const ['Pending', 'Settled', 'All'],
    selected: _filter,
    onSelect: (v) => setState(() => _filter = v),
  );

  Widget _groupChips(double hPad) => _evenChips(
    hPad,
    labels: const ['Active', 'Settled', 'All'],
    selected: _groupFilter,
    keyPrefix: 'group-filter-',
    onSelect: (v) => setState(() => _groupFilter = v),
  );

  /// Three filter chips sharing the row in equal widths, edge to edge, so
  /// they line up with the cards above.
  Widget _evenChips(
    double hPad, {
    required List<String> labels,
    required String selected,
    required ValueChanged<String> onSelect,
    String? keyPrefix,
  }) {
    return Padding(
      // The chips carry 6dp of tap area above and below (48dp in all), so
      // the gap above is 6dp shorter to keep the block gap's look.
      padding: EdgeInsets.fromLTRB(hPad, Spacing.block - 6, hPad, 0),
      child: Row(
        children: [
          for (final label in labels) ...[
            if (label != labels.first) const SizedBox(width: AppFilterChip.gap),
            Expanded(
              child: AppFilterChip(
                key: keyPrefix == null
                    ? null
                    : Key('$keyPrefix${label.toLowerCase()}'),
                label: label,
                stretch: true,
                largeTarget: true,
                active: selected == label.toLowerCase(),
                onTap: () {
                  Haptics.selection();
                  onSelect(label.toLowerCase());
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _groupSummary(ExpenseStore store, AppColors colors) {
    final hidden = store.hideBalance;
    return PairBar(
      PairItem(
        label: 'To receive',
        amount: moneyOrHidden(groupsOwedToYou(store.groups), hidden),
        tone: colors.barIncome,
      ),
      PairItem(
        label: 'To pay back',
        amount: moneyOrHidden(groupsYouOwe(store.groups), hidden),
        tone: colors.barSpent,
      ),
    );
  }

  Widget _splitBillCard(ExpenseStore store, AppColors colors) {
    return AppCard(
      key: const Key('groups-split-bill'),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => SplitBillScreen(store: store)),
        );
      },
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.cardInset,
        vertical: 16,
      ),
      child: Row(
        children: [
          AppIconTile(
            style: AppIconTiles.medium,
            tint: colors.accent,
            alwaysFilled: true,
            child: AppIcon(
              AppIcons.split,
              size: AppIconSize.nav,
              color: colors.accent,
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Split a bill',
                  style: AppType.value.copyWith(color: colors.textPrimary),
                ),
                Text(
                  'Divide an expense among members',
                  style: AppType.label.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          Icon(
            AppIcons.chevronRight,
            size: AppIconSize.nav,
            color: colors.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _groupList(ExpenseStore store, List<Group> groups, double hPad) {
    return SliverPadding(
      // The page's block gap between the controls above and the list (the
      // filter chips already carry 6dp below them).
      padding: EdgeInsets.fromLTRB(
        hPad,
        _groupGap - 6,
        hPad,
        0,
      ),
      sliver: SliverToBoxAdapter(
        child: AppCard.rows(
          children: [for (final g in groups) _groupRow(store, g)],
        ),
      ),
    );
  }

  Widget _groupRow(ExpenseStore store, Group group) {
    final colors = AppColors.of(context);
    final net = groupNetForYou(group);
    final settled = net.abs() <= kGroupEpsilon;
    final text = groupIsNew(group)
        ? 'No expenses'
        : settled
        ? 'Settled'
        : '${net > 0 ? '+' : '\u2212'}'
              '${moneyOrHidden(net.abs(), store.hideBalance)}';
    // Only the two totals above carry red and green; a row's label says it.
    final tone = settled ? colors.textSecondary : colors.textPrimary;
    return GroupRow(
      key: Key('group-${group.id}'),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => GroupDetailScreen(store: store, groupId: group.id),
          ),
        );
      },
      leading: GroupKindTile(kind: store.groupKindOf(group.kind)),
      title: group.name,
      subtitle: groupMemberSummary(group),
      trailing: GroupRowAmount(
        amount: text,
        tone: tone,
        quiet: settled,
        caption: settled ? null : (net > 0 ? 'To receive' : 'To pay back'),
      ),
    );
  }

  /// No loans at all: the first-use state. Loans exist but the filters hide
  /// them: everything settled, or "No matches" with a way back.
  Widget _emptyLoans(ExpenseStore store, AppColors colors, double hPad) {
    if (store.loans.isEmpty) {
      return _emptySliver(
        hPad,
        icon: AppIcons.loan,
        title: 'No loans yet',
        message: 'Money you lend or borrow shows here.',
        actionLabel: 'Add loan',
              actionIcon: AppIcons.add,
        onAction: () => _openLoanForm(context, store, borrowed: false),
      );
    }
    if (_filter == 'pending' && _typeFilter == null) {
      return _emptySliver(
        hPad,
        icon: AppIcons.check,
        title: 'All settled',
        message: 'Nothing to receive or pay back.',
        actionLabel: 'Show all',
        onAction: () => setState(() => _filter = 'all'),
      );
    }
    return _emptySliver(
      hPad,
      icon: AppIcons.searchOff,
      title: 'No matches',
      message: 'Try another filter.',
      actionLabel: 'Clear filters',
      onAction: () => setState(() {
        _filter = 'pending';
        _typeFilter = null;
      }),
    );
  }

  Widget _emptySliver(
    double hPad, {
    required IconData icon,
    required String message,
    String? actionLabel,
    IconData? actionIcon,
    VoidCallback? onAction,
    String? title,
  }) {
    // Whole-list empty: no card, centred in the rest of the viewport.
    return SliverEmptyStateFill(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      actionIcon: actionIcon,
      onAction: onAction,
      hPad: hPad,
      bottomInset: AppScreen.bottomInset(context),
    );
  }

  Widget _summaryCard(ExpenseStore store, AppColors colors) {
    final hidden = store.hideBalance;
    // Tapping a total filters the list to that direction; tapping it again
    // clears the filter.
    PairItem total(String type, String label, double value, Color tone) {
      final active = _typeFilter == type;
      return PairItem(
        key: Key('ledger-summary-$type'),
        label: label,
        amount: moneyOrHidden(value, hidden),
        tone: tone,
        active: active,
        onTap: () {
          Haptics.selection();
          setState(() => _typeFilter = active ? null : type);
        },
      );
    }

    return PairBar(
      // The two totals carry the page's only green and red.
      total(
        'lent',
        'To receive',
        store.pendingLoansTotal,
        colors.barIncome,
      ),
      total(
        'borrowed',
        'To pay back',
        store.pendingBorrowedTotal,
        colors.barSpent,
      ),
    );
  }

  /// One card for every loan, newest first.
  Widget _loanList(ExpenseStore store, List<Loan> loans, double hPad) {
    return SliverPadding(
      // The page's block gap between the controls above and the list (the
      // filter chips already carry 6dp below them).
      padding: EdgeInsets.fromLTRB(
        hPad,
        _groupGap - 6,
        hPad,
        0,
      ),
      sliver: SliverToBoxAdapter(
        child: AppCard.rows(
          children: [for (final l in loans) _loanTile(context, store, l)],
        ),
      ),
    );
  }

  /// Events use History's event card: tap to expand the entries, three dots
  /// (or long-press) for Edit, Share and Delete. Cards start collapsed and sit
  /// a block gap apart, the same rhythm as the rest of the page.
  Widget _eventList(ExpenseStore store, List<Project> projects, double hPad) {
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(hPad, _groupGap, hPad, 0),
      sliver: SliverList.separated(
        itemCount: projects.length,
        separatorBuilder: (_, _) => const SizedBox(height: Spacing.block),
        itemBuilder: (context, i) {
          final p = projects[i];
          final txns = store.projectTxns(p.id).toList()
            ..sort((a, b) => b.date.compareTo(a.date));
          return EventThreadCard(
            key: ValueKey('ledger-event-${p.id}'),
            store: store,
            project: p,
            txns: txns,
            expanded: _openEvents.contains(p.id),
            onToggle: () => setState(() {
              if (!_openEvents.remove(p.id)) _openEvents.add(p.id);
            }),
            showMenu: true,
            showDots: true,
            onEdit: () => showEditEventDialog(context, store, p),
            onShare: () => shareEventReport(context, store, p),
            onDelete: () => confirmDeleteEvent(context, store, p.id, p.name),
          );
        },
      ),
    );
  }

  Widget _loanTile(BuildContext context, ExpenseStore store, Loan l) {
    final colors = AppColors.of(context);
    final open = _expanded.contains(l.id);
    final hidden = store.hideBalance;
    // Only the two totals above carry red and green; a row's caption says it.
    final statusColor = l.settled ? colors.textSecondary : colors.textPrimary;
    final panel = open
        ? _loanPanel(context, store, l, colors)
        : const SizedBox.shrink();
    return Column(
      key: ValueKey('loan-${l.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LoanRow(
          key: Key('loan-header-${l.id}'),
          name: l.person,
          caption: _loanSubtitle(l),
          progress: l.settled
              ? null
              : l.totalLent > 0
              ? (l.totalLent - l.pending) / l.totalLent
              : 0.0,
          amount: l.settled ? 'Settled' : moneyOrHidden(l.pending, hidden),
          amountColor: statusColor,
          // "of X" once part of it has come back.
          amountCaption: l.settled || l.pending >= l.totalLent
              ? null
              : 'of ${moneyOrHidden(l.totalLent, hidden)}',
          expanded: open,
          onTap: () => setState(() {
            if (open) {
              _expanded.remove(l.id);
            } else {
              _expanded.add(l.id);
            }
          }),
        ),
        // Nothing to animate under reduced motion: a zero-length size
        // animation would end inside its own layout.
        if (Motion.of(context) == Duration.zero)
          panel
        else
          AnimatedSize(
            duration: Motion.base,
            curve: Motion.ease,
            alignment: Alignment.topCenter,
            child: panel,
          ),
      ],
    );
  }

  /// The open loan: its history as rows, the reminder, then the actions.
  Widget _loanPanel(
    BuildContext context,
    ExpenseStore store,
    Loan l,
    AppColors colors,
  ) {
    final hidden = store.hideBalance;
    String detail(int ms, String note) => [
      dayStr(DateTime.fromMillisecondsSinceEpoch(ms)),
      if (note.isNotEmpty) note,
    ].join(' · ');
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (l.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
            child: Text(
              'Note: ${l.note}',
              style: AppType.label.copyWith(color: colors.textSecondary),
            ),
          ),
        // Principal first: the trail reads top-down.
        LoanLogRow(
          icon: l.isBorrowed ? AppIcons.arrowDown : AppIcons.arrowUp,
          tone: colors.accent,
          title: l.isBorrowed ? 'Borrowed' : 'Lent',
          detail: dayStr(DateTime.fromMillisecondsSinceEpoch(l.dateLent)),
          amount: moneyOrHidden(l.lent, hidden),
          amountColor: colors.textPrimary,
        ),
        for (final r in l.repayments)
          LoanLogRow(
            icon: AppIcons.repayment,
            tone: colors.accent,
            title: 'Repayment',
            detail: detail(r.date, r.note),
            amount: moneyOrHidden(r.amount, hidden),
            amountColor: colors.textPrimary,
          ),
        for (final t in l.topups)
          LoanLogRow(
            icon: AppIcons.topUp,
            tone: colors.accent,
            title: 'Top-up',
            detail: detail(t.date, t.note),
            amount: moneyOrHidden(t.amount, hidden),
            amountColor: colors.textPrimary,
          ),
        LoanLogRow(
          icon: AppIcons.edit,
          tone: colors.textSecondary,
          title: 'Details',
          detail: 'Person, amount, date, note',
          trailing: SectionHeaderAction(
            'Edit',
            key: Key('loan-edit-${l.id}'),
            flushEnd: true,
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => AddLoanScreen(store: store, loan: l),
              ),
            ),
          ),
        ),
        LoanLogRow(
          icon: AppIcons.reminder,
          tone: colors.textSecondary,
          title: 'Reminder',
          detail: l.remindAt <= 0 ? 'Off' : 'Once · ${_remindLabel(l.remindAt)}',
          trailing: SectionHeaderAction(
            'Change',
            flushEnd: true,
            onPressed: () => _remindDialog(context, store, l),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: Spacing.sm - TonalRoundButton.overhang,
          ),
          child: Row(
            children: [
              Expanded(
                child: TonalPillButton(
                  key: Key('loan-topup-${l.id}'),
                  icon: AppIcons.add,
                  padX: Spacing.sm,
                  label: l.isBorrowed ? 'Borrow more' : 'Lend more',
                  onPressed: () => _topupDialog(context, store, l),
                ),
              ),
              if (!l.settled) ...[
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: TonalPillButton(
                    key: Key('loan-repayment-${l.id}'),
                    icon: AppIcons.repayment,
                    padX: Spacing.sm,
                    label: 'Repayment',
                    onPressed: () => _repaymentDialog(context, store, l),
                  ),
                ),
              ],
              const SizedBox(width: Spacing.sm - TonalRoundButton.overhang),
              TonalRoundButton(
                key: Key('loan-delete-${l.id}'),
                icon: AppIcons.delete,
                color: colors.expense,
                tooltip: 'Delete loan',
                onPressed: () => deleteLoanWithUndo(context, store, l),
              ),
            ],
          ),
        ),
      ],
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(
        Spacing.sm - 1,
        Spacing.xs,
        Spacing.sm - 1,
        6,
      ),
      padding: const EdgeInsets.fromLTRB(
        Spacing.md,
        Spacing.sm,
        // The trash circle, not its wider target, ends on the panel's inset.
        Spacing.md - TonalRoundButton.overhang,
        Spacing.md - TonalRoundButton.overhang,
      ),
      decoration: BoxDecoration(
        color: colors.track.withValues(alpha: colors.track.a * 0.38),
        borderRadius: AppShape.of(context).innerRadius,
      ),
      child: panel,
    );
  }

  /// Opens the full-screen add-loan form, preset to the requested direction.
  Future<void> _openLoanForm(
    BuildContext context,
    ExpenseStore store, {
    required bool borrowed,
  }) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddLoanScreen(store: store, initialBorrowed: borrowed),
      ),
    );
  }

  Future<void> _topupDialog(
    BuildContext context,
    ExpenseStore store,
    Loan l,
  ) async {
    final now = DateTime.now();
    final choice = await showFormSheet(
      context,
      title: l.isBorrowed ? 'Borrow more' : 'Lend more',
      subtitle: l.person,
      namePlaceholder: '',
      iconSet: FormIconSet.none,
      cta: 'Save',
      showNameField: false,
      showAmountField: true,
      showNoteField: true,
      showDateTimeRow: true,
      initialDateTime: now,
      dateFirstDate: DateTime(2020),
      dateLastDate: now.add(const Duration(days: 365)),
    );
    if (choice == null || !context.mounted) return;
    final v = choice.amount;
    if (v <= 0) return;
    await store.lendMore(l.id, v, choice.dateTime ?? now, choice.note.trim());
    if (!context.mounted) return;
    AppSnackBar.show(
      context,
      '${l.isBorrowed ? 'Borrowed' : 'Lent'} '
      '${moneyOrHidden(v, store.hideBalance)} more '
      '${l.isBorrowed ? 'from' : 'to'} ${l.person}.',
    );
  }

  /// One-time nudge: switch it on, then pick a day and time.
  /// Ask for lent money, return borrowed money.
  Future<void> _remindDialog(
    BuildContext context,
    ExpenseStore store,
    Loan l,
  ) async {
    final now = DateTime.now();
    final saved = l.remindAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(l.remindAt)
        : null;
    final initial = saved != null && saved.isAfter(now)
        ? saved
        : DateTime(now.year, now.month, now.day + 1, 9);
    final choice = await showFormSheet(
      context,
      title: 'Remind me',
      subtitle: l.person,
      namePlaceholder: '',
      iconSet: FormIconSet.none,
      cta: 'Save',
      showNameField: false,
      showSwitchField: true,
      switchLabel: 'Remind once',
      initialSwitchValue: saved != null,
      showDateTimeRow: true,
      initialDateTime: initial,
      dateFirstDate: now,
      dateLastDate: now.add(const Duration(days: 365)),
    );
    if (choice == null || !context.mounted) return;
    final enabled = choice.switchValue;
    final picked = enabled ? choice.dateTime : null;
    await store.setReminderAt(l.id, picked);
    // Not awaited: Android's question must not hold up the message below.
    if (picked != null) Reminders.refresh(store, askPermission: true);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    AppSnackBar.showOn(
      messenger,
      picked == null
          ? 'Reminder off.'
          : 'Will remind once · ${_remindLabel(picked.millisecondsSinceEpoch)}.',
    );
    if (picked != null) await promptExactAlarms(messenger);
  }

  /// "Lent Nov 20 · reminder Dec 28": direction, date and any reminder.
  String _loanSubtitle(Loan l) {
    final lent = appDayShort(DateTime.fromMillisecondsSinceEpoch(l.dateLent));
    final base = '${l.isBorrowed ? 'Borrowed' : 'Lent'} $lent';
    if (l.settled) return base;
    // Kept whole when the line wraps.
    final open =
        '$base · ${l.isBorrowed ? 'to\u00A0pay\u00A0back' : 'to\u00A0receive'}';
    if (l.remindAt <= 0) return open;
    final remind = appDayShort(DateTime.fromMillisecondsSinceEpoch(l.remindAt));
    return '$open · reminder $remind';
  }

  String _remindLabel(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dayStr(d)} · ${TimeOfDay.fromDateTime(d).format(context)}';
  }

  Future<void> _repaymentDialog(
    BuildContext context,
    ExpenseStore store,
    Loan l,
  ) async {
    final choice = await showFormSheet(
      context,
      title: 'Repayment',
      subtitle:
          '${l.person} · ${moneyOrHidden(l.pending, store.hideBalance)} pending',
      namePlaceholder: '',
      iconSet: FormIconSet.none,
      cta: 'Save',
      showNameField: false,
      showAmountField: true,
      initialAmount: l.pending,
      showNoteField: true,
    );
    if (choice == null || !context.mounted) return;
    final v = choice.amount;
    if (v <= 0) return;
    await store.addRepayment(l.id, v, DateTime.now(), choice.note.trim());
    if (context.mounted && moneyCents(v) >= moneyCents(l.pending)) {
      AppSnackBar.show(context, '${l.person} settled up.');
    }
  }
}

/// Ledger's loading placeholder: the two totals, the tabs and a list card, on
/// the same 20dp edges as the real screen.
class _LedgerSkeleton extends StatelessWidget {
  const _LedgerSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LoadingScreenFrame(
      children: [
        LoadingBlock(height: 48, radius: Radii.card),
        SizedBox(height: Spacing.block),
        LoadingBlock(height: PairBar.height, radius: Radii.card),
        SizedBox(height: Spacing.block),
        LoadingBlock(height: 200, radius: Radii.card),
      ],
    );
  }
}
