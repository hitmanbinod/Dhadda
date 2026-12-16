import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_filter_chip.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_screen.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/event_actions.dart';
import '../widgets/event_share.dart';
import '../widgets/event_thread_card.dart';
import '../widgets/form/form.dart';
import '../widgets/group_widgets.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/page.dart';
import '../widgets/popup_menu.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/top_bar_action.dart';
import '../widgets/delete.dart';
import '../widgets/money_label.dart';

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

  /// Wired in Part 3 to open the QR cards screen from the three-dots menu.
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
  /// Ledger rhythm: 12dp between related items (Spacing.md), 20dp between
  /// groups: totals, then tabs, then filters, then the list.
  static const double _groupGap = DesignTokens.lentTabsTop;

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
            MaterialPageRoute(
              builder: (_) => NewGroupScreen(store: store),
            ),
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
    }).toList()
      ..sort((a, b) => b.dateLent.compareTo(a.dateLent));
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

    final control = _sectionControl(colors, hPad, first: !store.oneHanded);
    final chips = switch (_section) {
      'loans' => _filterChips(hPad),
      'groups' => _groupChips(hPad),
      _ => null,
    };

    return AppScreen(
      controller: _scrollCtrl,
      title: const TopBarTitle('Ledger'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const HideAmountsAction(),
          _moreMenu(),
          AccountAvatarButton(
            store: store,
            onTap: widget.onOpenSettings,
          ),
        ],
      ),
      slivers: [
        // The section's totals first, then the section tabs, then its filters.
        if (_section == 'loans')
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, Spacing.sm, hPad, 0),
              child: _summaryCard(store, colors),
            ),
          ),
        if (_section == 'groups') ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, Spacing.sm, hPad, 0),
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
        if (!store.oneHanded) SliverToBoxAdapter(child: control),
        if (!store.oneHanded && chips != null)
          SliverToBoxAdapter(child: chips),
        if (_section == 'loans')
          if (loans.isEmpty)
            _emptySliver(
              hPad,
              icon: AppIcons.loan,
              iconWidget: _handshakeIcon(colors),
              title: 'No loans yet',
              message: 'Money you lend or borrow shows here.',
              actionLabel: 'Add loan',
              onAction: () => _openLoanForm(context, store, borrowed: false),
            )
          else
            _loanList(store, loans, hPad)
        else if (_section == 'events')
          if (projects.isEmpty)
            _emptySliver(
              hPad,
              icon: AppIcons.event,
              title: 'No events yet',
              message: 'Events you create show here.',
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
              onAction: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => NewGroupScreen(store: store),
                ),
              ),
            )
          else if (visibleGroups.isEmpty)
            _emptySliver(
              hPad,
              icon: AppIcons.group,
              title: 'No groups here',
              message: 'Groups with this status show here.',
            )
          else
            _groupList(store, visibleGroups, hPad),
      ],
      // SliverFillRemaining already ends at the viewport bottom.
      bottomPadding: hasList,
      overlay: store.oneHanded
          ? Positioned(
              left: hPad,
              right: hPad,
              bottom: oneHandedBottomPadding(context),
              child: Padding(
                padding: const EdgeInsets.only(top: Spacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [control, ?chips],
                ),
              ),
            )
          : null,
    );
  }

  /// The app's standard anchored popup, hugging its one optional item.
  /// Its button is the shared plain three-dots control used by Home's menu,
  /// so it has no bordered circle; only the menu items are Ledger-specific.
  Widget _moreMenu() {
    final items = <PopupItem>[
      // Budget is left out: the app has no Budget screen (only inline
      // category budgets). QR cards is wired in Part 3.
      if (widget.onOpenQrCards != null)
        PopupItem(
          itemKey: const Key('ledger-qr-cards'),
          icon: AppIcons.qr,
          label: 'QR cards',
          onTap: widget.onOpenQrCards!,
        ),
    ];
    return AppPopupMenu(
      items: items,
      buttonBuilder: (context, open, toggle) => TopBarAction(
        key: const Key('ledger-more'),
        icon: AppIcons.moreVertical,
        tooltip: 'More',
        onPressed: toggle,
        open: open,
      ),
    );
  }

  Widget _sectionControl(
    AppColors colors,
    double hPad, {
    required bool first,
  }) {
    final index = switch (_section) {
      'loans' => 0,
      'groups' => 1,
      _ => 2,
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hPad,
        // Events has no summary above, so the tabs are the first thing.
        _section == 'events' && first
            ? TopBarTokens.titleToFirstSection
            : DesignTokens.lentTabsTop,
        hPad,
        0,
      ),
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
      padding: EdgeInsets.fromLTRB(hPad, Spacing.block, hPad, 0),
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
    return Row(
      children: [
        Expanded(
          child: _totalCard(
            colors,
            label: 'Owed to you',
            text: hidden ? hiddenMoney() : money(groupsOwedToYou(store.groups)),
            tone: colors.income,
          ),
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: _totalCard(
            colors,
            label: 'You owe',
            text: hidden ? hiddenMoney() : money(groupsYouOwe(store.groups)),
            tone: colors.expense,
          ),
        ),
      ],
    );
  }

  /// One of the two side-by-side totals: a muted label over a large amount in
  /// its meaning colour. With [onTap] it filters the list; [active] tints it.
  Widget _totalCard(
    AppColors colors, {
    Key? key,
    required String label,
    required String text,
    required Color tone,
    bool active = false,
    VoidCallback? onTap,
  }) {
    return AppCard(
      key: key,
      onTap: onTap,
      color: active
          ? Color.alphaBlend(
              colors.accent.withValues(alpha: SegmentedTabs.selectedTintAlpha),
              colors.card,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: DesignTokens.lentSummaryCaptionSize,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: Spacing.xs + 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: MoneyLabel(
              text,
              maxLines: 1,
              style: AppType.statValue.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: tone,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _splitBillCard(ExpenseStore store, AppColors colors) {
    return AppCard(
      key: const Key('groups-split-bill'),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => SplitBillScreen(store: store),
          ),
        );
      },
      child: Row(
        children: [
          AppIconTile(
            style: AppIconTiles.medium,
            tint: colors.accent,
            alwaysFilled: true,
            child: AppIcon(
              AppIcons.receipt,
              size: DesignTokens.lentSummaryIcon,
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
                  style: AppType.title.copyWith(color: colors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  'Divide an expense among members',
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          Icon(
            AppIcons.chevronRight,
            size: DesignTokens.lentSummaryIcon,
            color: colors.textSecondary,
          ),
        ],
      ),
    );
  }

  Widget _groupList(ExpenseStore store, List<Group> groups, double hPad) {
    final colors = AppColors.of(context);
    return SliverPadding(
      // The page's block gap between the controls above and the list.
      padding: EdgeInsets.fromLTRB(hPad, _groupGap, hPad, 0),
      sliver: SliverToBoxAdapter(
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < groups.length; i++) ...[
                if (i > 0) Divider(height: 1, color: colors.hairline),
                _groupRow(store, groups[i]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _groupRow(ExpenseStore store, Group group) {
    final colors = AppColors.of(context);
    final net = groupNetForYou(group);
    final hidden = store.hideBalance;
    final settled = net.abs() <= kGroupEpsilon;
    final text = groupIsNew(group)
        ? 'No expenses'
        : settled
        ? 'Settled'
        : hidden
        ? hiddenMoney()
        : '${net > 0 ? '+' : '\u2212'}${money(net.abs())}';
    final tone = settled
        ? colors.textSecondary
        : net > 0
        ? colors.income
        : colors.expense;
    return InkWell(
      key: Key('group-${group.id}'),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => GroupDetailScreen(store: store, groupId: group.id),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.all(Spacing.lg),
        child: Row(
          children: [
            GroupKindTile(kind: store.groupKindOf(group.kind)),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    groupMemberSummary(group),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: MoneyLabel(
                    text,
                    maxLines: 1,
                    style: AppType.amount.copyWith(color: tone),
                  ),
                ),
                if (!settled) ...[
                  const SizedBox(height: 2),
                  Text(
                    net > 0 ? 'you are owed' : 'you owe',
                    maxLines: 1,
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptySliver(
    double hPad, {
    required IconData icon,
    Widget? iconWidget,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
    String? title,
  }) {
    // Whole-list empty: no card, centred in the rest of the viewport.
    return SliverEmptyStateFill(
      icon: icon,
      iconWidget: iconWidget,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      hPad: hPad,
      bottomInset: AppScreen.bottomInset(context),
    );
  }

  /// The nav bar's lent glyph, tinted with the accent role.
  Widget _handshakeIcon(AppColors colors) {
    return SvgPicture.asset(
      'assets/icons/nav_lent.svg',
      width: DesignTokens.lentSummaryIcon,
      height: DesignTokens.lentSummaryIcon,
      colorFilter: ColorFilter.mode(colors.accent, BlendMode.srcIn),
    );
  }

  Widget _summaryCard(ExpenseStore store, AppColors colors) {
    final hidden = store.hideBalance;
    // Tapping a total filters the list to that direction; tapping it again
    // clears the filter.
    Widget total(String type, String label, double value, Color tone) {
      final active = _typeFilter == type;
      return _totalCard(
        colors,
        key: Key('ledger-summary-$type'),
        label: label,
        text: hidden ? hiddenMoney() : money(value),
        tone: tone,
        active: active,
        onTap: () {
          Haptics.selection();
          setState(() => _typeFilter = active ? null : type);
        },
      );
    }

    return Row(
      children: [
        Expanded(
          // Money coming in reads as income, money going out as expense.
          child: total(
            'lent',
            'To receive',
            store.pendingLoansTotal,
            colors.income,
          ),
        ),
        const SizedBox(width: Spacing.md),
        Expanded(
          child: total(
            'borrowed',
            'To pay back',
            store.pendingBorrowedTotal,
            colors.expense,
          ),
        ),
      ],
    );
  }

  /// One card for every loan, newest first.
  Widget _loanList(ExpenseStore store, List<Loan> loans, double hPad) {
    final colors = AppColors.of(context);
    return SliverPadding(
      // The page's block gap between the controls above and the list.
      padding: EdgeInsets.fromLTRB(hPad, _groupGap, hPad, 0),
      sliver: SliverToBoxAdapter(
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < loans.length; i++) ...[
                if (i > 0) Divider(height: 1, color: colors.hairline),
                _loanTile(context, store, loans[i]),
              ],
            ],
          ),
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
    final statusColor = l.settled
        ? colors.textSecondary
        : l.isBorrowed
        ? colors.expense
        : colors.income;
    return Column(
      key: ValueKey('loan-${l.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: Key('loan-header-${l.id}'),
          onTap: () => setState(() {
            if (open) {
              _expanded.remove(l.id);
            } else {
              _expanded.add(l.id);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.lg,
              Spacing.md,
              Spacing.lg,
              Spacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProfileAvatar(
                  name: l.person,
                  size: DesignTokens.lentAvatar,
                  style: 'initial',
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l.person,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.title.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _loanSubtitle(l),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      if (!l.settled) ...[
                        const SizedBox(height: Spacing.sm),
                        // How much has come back so far.
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            DesignTokens.lentProgressRadius,
                          ),
                          child: LinearProgressIndicator(
                            value: l.totalLent > 0
                                ? ((l.totalLent - l.pending) / l.totalLent)
                                    .clamp(0.0, 1.0)
                                : 0.0,
                            minHeight: DesignTokens.lentProgressHeight,
                            backgroundColor: colors.track,
                            color: colors.income,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.md),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 104),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: MoneyLabel(
                          l.settled
                              ? 'Settled'
                              : hidden
                              ? hiddenMoney()
                              : money(l.pending),
                          maxLines: 1,
                          style: AppType.amount.copyWith(color: statusColor),
                        ),
                      ),
                      if (!l.settled) ...[
                        const SizedBox(height: 2),
                        MoneyLabel(
                          l.isBorrowed
                              ? 'to pay back'
                              : 'of ${hidden ? hiddenMoney() : money(l.totalLent)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.caption.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
      ),
    ),
    AnimatedSize(
            duration: Motion.of(context, Motion.base),
            curve: Motion.ease,
            alignment: Alignment.topCenter,
            child: open
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Divider(height: 1, color: colors.hairline),
                      if (l.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Spacing.lg,
                            Spacing.md,
                            Spacing.lg,
                            0,
                          ),
                          child: Text(
                            'Note: ${l.note}',
                            style: AppType.body.copyWith(
                              fontSize: 14,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                      // Principal first: the trail reads top-down.
                      _loanLine(
                        colors,
                        icon: l.isBorrowed
                            ? AppIcons.arrowDown
                            : AppIcons.arrowUp,
                        label:
                            '${l.isBorrowed ? 'Borrowed' : 'Lent'} '
                            '${moneyOrHidden(l.lent, hidden)}',
                        detail: dayStr(
                          DateTime.fromMillisecondsSinceEpoch(l.dateLent),
                        ),
                      ),
                      for (final r in l.repayments)
                        _loanLine(
                          colors,
                          icon: Icons.replay,
                          label:
                              '${l.isBorrowed ? 'Paid back' : 'Returned'} '
                              '${moneyOrHidden(r.amount, hidden)}',
                          detail:
                              '${dayStr(DateTime.fromMillisecondsSinceEpoch(r.date))}${r.note.isEmpty ? '' : ' - ${r.note}'}',
                        ),
                      for (final t in l.topups)
                        _loanLine(
                          colors,
                          icon: Icons.add_circle_outline,
                          label:
                              '${l.isBorrowed ? 'Borrowed more' : 'Lent more'} '
                              '${moneyOrHidden(t.amount, hidden)}',
                          detail:
                              '${dayStr(DateTime.fromMillisecondsSinceEpoch(t.date))}${t.note.isEmpty ? '' : ' - ${t.note}'}',
                        ),
                      ListTile(
                        dense: true,
                        leading: Icon(
                          AppIcons.reminder,
                          size: 18,
                          color: colors.textSecondary,
                        ),
                        title: Text(
                          l.remindAt <= 0
                              ? 'No reminder'
                              : 'Once · ${_remindLabel(l.remindAt)}',
                          style: AppType.body.copyWith(fontSize: 14),
                        ),
                        trailing: TextButton(
                          onPressed: () => _remindDialog(context, store, l),
                          child: const Text('Change'),
                        ),
                      ),
                      OverflowBar(
                        children: [
                          TextButton.icon(
                            onPressed: () => _topupDialog(context, store, l),
                            icon: const Icon(AppIcons.add),
                            label: Text(
                              l.isBorrowed ? 'Borrow more' : 'Lend more',
                            ),
                          ),
                          if (!l.settled)
                            TextButton.icon(
                              onPressed: () =>
                                  _repaymentDialog(context, store, l),
                              icon: const Icon(Icons.replay),
                              label: Text(
                                l.isBorrowed ? 'Paid back' : 'Repayment',
                              ),
                            ),
                          TextButton.icon(
                            onPressed: () =>
                                deleteLoanWithUndo(context, store, l),
                            icon: Icon(
                              AppIcons.delete,
                              color: colors.expense,
                            ),
                            label: Text(
                              'Delete',
                              style: TextStyle(color: colors.expense),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Spacing.sm),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      );
  }

  Widget _loanLine(
    AppColors colors, {
    required IconData icon,
    required String label,
    required String detail,
  }) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 18, color: colors.textSecondary),
      title: MoneyLabel(label, style: AppType.body.copyWith(fontSize: 14)),
      subtitle: Text(
        detail,
        style: AppType.caption.copyWith(
          fontSize: 12,
          color: colors.textSecondary,
        ),
      ),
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
      title: l.isBorrowed ? 'Borrowed more' : 'Lent more',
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Lent ${money(v)} more to ${l.person}')),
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
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          picked == null
              ? 'Reminder off.'
              : 'Will remind once · ${_remindLabel(picked.millisecondsSinceEpoch)}',
        ),
      ),
    );
    if (picked != null) await _maybePromptExactAlarms(messenger);
  }

  /// In-context exact-alarm explanation, shown once when a reminder is
  /// saved without the system "Alarms & reminders" access (not
  /// pre-granted on Android 14+). The reminder is still scheduled via
  /// the inexact fallback, so nothing is lost if the user declines.
  Future<void> _maybePromptExactAlarms(ScaffoldMessengerState messenger) async {
    if (await Reminders.canUseExactAlarms()) return;
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: const Text(
          'For on-time reminders, allow “Alarms & reminders” for Dhadda in system settings. Without it, reminders may arrive late.',
        ),
        action: SnackBarAction(
          label: 'Open settings',
          onPressed: () => Reminders.requestExactAlarmAccess(),
        ),
        duration: const Duration(seconds: 8),
      ),
    );
  }

  /// "Lent Nov 20 · reminder Dec 28": direction, date and any reminder.
  String _loanSubtitle(Loan l) {
    final lent = appDayShort(DateTime.fromMillisecondsSinceEpoch(l.dateLent));
    final base = '${l.isBorrowed ? 'Borrowed' : 'Lent'} $lent';
    if (l.settled || l.remindAt <= 0) return base;
    final remind = appDayShort(DateTime.fromMillisecondsSinceEpoch(l.remindAt));
    return '$base · reminder $remind';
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
      subtitle: l.person,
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${l.person} settled up!')));
    }
  }
}
