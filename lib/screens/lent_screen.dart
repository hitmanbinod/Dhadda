import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_chip.dart';
import '../widgets/app_screen.dart';
import '../widgets/collapsing_top_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/event_actions.dart';
import '../widgets/page.dart';
import '../widgets/popup_menu.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/profile_avatar.dart';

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

    final control = _sectionControl(colors, hPad);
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
          _moreMenu(colors),
          const SizedBox(width: Spacing.xs),
          SettingsAvatarButton.fromStore(
            store,
            onTap: widget.onOpenSettings,
            tapSize: TopBarTokens.trailingLayoutTapTarget,
          ),
        ],
      ),
      slivers: [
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
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(hPad, Spacing.md, hPad, 0),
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
              icon: Icons.handshake_outlined,
              iconWidget: _handshakeIcon(colors),
              message: 'No loans here yet.',
            )
          else
            _loanList(store, loans, hPad)
        else if (_section == 'events')
          if (projects.isEmpty)
            _emptySliver(
              hPad,
              icon: Icons.event_outlined,
              message: 'No events yet.',
            )
          else
            _eventList(store, projects, hPad)
        else if (_section == 'groups')
          if (groups.isEmpty)
            _emptySliver(
              hPad,
              icon: Icons.people_outline,
              message: 'No groups yet.',
            )
          else if (visibleGroups.isEmpty)
            _emptySliver(
              hPad,
              icon: Icons.people_outline,
              message: 'No groups here yet.',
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

  /// The app's standard anchored popup, hugging its two optional items.
  Widget _moreMenu(AppColors colors) {
    final tap = TopBarTokens.trailingLayoutTapTarget;
    final items = <PopupItem>[
      // Budget is left out: the app has no Budget screen (only inline
      // category budgets). QR cards is wired in Part 3.
      if (widget.onOpenQrCards != null)
        PopupItem(
          itemKey: const Key('ledger-qr-cards'),
          icon: Icons.qr_code_outlined,
          label: 'QR cards',
          onTap: widget.onOpenQrCards!,
        ),
    ];
    return AppPopupMenu(
      buttonKey: const Key('ledger-more'),
      tooltip: 'More',
      items: items,
      tapSize: tap,
      buttonBuilder: (context, open, toggle) => Container(
        width: tap,
        height: tap,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: open ? colors.selectedFill : null,
          border: Border.all(color: colors.cardBorder),
        ),
        child: IconButton(
          key: const Key('ledger-more'),
          tooltip: 'More',
          onPressed: toggle,
          padding: EdgeInsets.zero,
          constraints: BoxConstraints(minWidth: tap, minHeight: tap),
          icon: Icon(
            Icons.more_vert,
            size: DesignTokens.menuDots,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _sectionControl(AppColors colors, double hPad) {
    final index = switch (_section) {
      'loans' => 0,
      'groups' => 1,
      _ => 2,
    };
    return Padding(
      padding: EdgeInsets.fromLTRB(
        hPad,
        DesignTokens.lentTabsTop,
        hPad,
        0,
      ),
      child: SegmentedTabs(
        labels: const ['Loans', 'Groups', 'Events'],
        icons: const [
          Icons.handshake_outlined,
          Icons.people_outline,
          Icons.event_outlined,
        ],
        selectedIndex: index,
        unselectedColor: colors.textSecondary,
        tintSelected: true,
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

  Widget _filterChips(double hPad) {
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, Spacing.md, hPad, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final label in const ['Pending', 'Settled', 'All']) ...[
              if (label != 'Pending') const SizedBox(width: AppChip.gap),
              AppChip(
                label: label,
                selected: _filter == label.toLowerCase(),
                onTap: () {
                  Haptics.selection();
                  setState(() => _filter = label.toLowerCase());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _groupChips(double hPad) {
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, Spacing.md, hPad, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final label in const ['Active', 'Settled', 'All']) ...[
              if (label != 'Active') const SizedBox(width: AppChip.gap),
              AppChip(
                key: Key('group-filter-${label.toLowerCase()}'),
                label: label,
                selected: _groupFilter == label.toLowerCase(),
                onTap: () {
                  Haptics.selection();
                  setState(() => _groupFilter = label.toLowerCase());
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _groupSummary(ExpenseStore store, AppColors colors) {
    final hidden = store.hideBalance;
    return AppCard.group(
      children: [
        _groupSummaryRow(
          colors,
          icon: Icons.arrow_upward,
          tone: colors.income,
          label: 'Owed to you',
          text: hidden ? hiddenMoney() : money(groupsOwedToYou(store.groups)),
        ),
        _groupSummaryRow(
          colors,
          icon: Icons.arrow_downward,
          tone: colors.expense,
          label: 'You owe',
          text: hidden ? hiddenMoney() : money(groupsYouOwe(store.groups)),
        ),
      ],
    );
  }

  Widget _groupSummaryRow(
    AppColors colors, {
    required IconData icon,
    required Color tone,
    required String label,
    required String text,
  }) {
    return Padding(
      padding: const EdgeInsets.all(DesignTokens.lentSummaryPadding),
      child: Row(
        children: [
          Container(
            width: DesignTokens.lentSummaryTile,
            height: DesignTokens.lentSummaryTile,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: DesignTokens.lentTileFillAlpha),
              borderRadius: BorderRadius.circular(
                DesignTokens.lentSummaryTileRadius,
              ),
            ),
            child: Icon(icon, size: DesignTokens.lentSummaryIcon, color: tone),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppType.caption.copyWith(
                    fontSize: DesignTokens.lentSummaryCaptionSize,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    text,
                    maxLines: 1,
                    style: AppType.statValue.copyWith(
                      fontSize: DesignTokens.lentSummaryAmountSize,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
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
          Container(
            width: DesignTokens.lentSummaryTile,
            height: DesignTokens.lentSummaryTile,
            decoration: BoxDecoration(
              color: colors.accent.withValues(
                alpha: DesignTokens.lentTileFillAlpha,
              ),
              borderRadius: BorderRadius.circular(
                DesignTokens.lentSummaryTileRadius,
              ),
            ),
            child: Icon(
              Icons.receipt_long_outlined,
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
            Icons.chevron_right,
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
      padding: EdgeInsets.symmetric(horizontal: hPad),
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
    final text = settled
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
            Container(
              width: DesignTokens.lentSummaryTile,
              height: DesignTokens.lentSummaryTile,
              decoration: BoxDecoration(
                color: colors.accent.withValues(
                  alpha: DesignTokens.lentTileFillAlpha,
                ),
                borderRadius: BorderRadius.circular(
                  DesignTokens.lentSummaryTileRadius,
                ),
              ),
              child: Icon(
                Icons.people_outline,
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
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${group.members.length} members · ${hidden ? hiddenMoney() : money(group.totalExpenses)} total',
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
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                text,
                maxLines: 1,
                style: AppType.amount.copyWith(color: tone),
              ),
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
  }) {
    // Fill the rest of the viewport instead of a tall fixed-height box.
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad)
              .copyWith(bottom: AppScreen.bottomInset(context)),
          child: AppCard(
            child: EmptyState(
              icon: icon,
              iconWidget: iconWidget,
              message: message,
            ),
          ),
        ),
      ),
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
    return AppCard.group(
      children: [
        _summaryRow(
          colors,
          icon: Icons.arrow_upward,
          tone: colors.income,
          label: 'To receive',
          text: hidden ? hiddenMoney() : money(store.pendingLoansTotal),
          type: 'lent',
        ),
        _summaryRow(
          colors,
          icon: Icons.arrow_downward,
          tone: colors.expense,
          label: 'To return',
          text: hidden ? hiddenMoney() : money(store.pendingBorrowedTotal),
          type: 'borrowed',
        ),
      ],
    );
  }

  /// Tapping a row filters the list to that direction; tapping it again
  /// clears the filter. The active row tints its icon background with accent.
  Widget _summaryRow(
    AppColors colors, {
    required IconData icon,
    required Color tone,
    required String label,
    required String text,
    required String type,
  }) {
    final active = _typeFilter == type;
    return InkWell(
      key: Key('ledger-summary-$type'),
      onTap: () {
        Haptics.selection();
        setState(() => _typeFilter = active ? null : type);
      },
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.lentSummaryPadding),
        child: Row(
          children: [
            Container(
              width: DesignTokens.lentSummaryTile,
              height: DesignTokens.lentSummaryTile,
              decoration: BoxDecoration(
                color: active
                    ? colors.accent.withValues(alpha: SegmentedTabs.selectedTintAlpha)
                    : tone.withValues(alpha: DesignTokens.lentTileFillAlpha),
                borderRadius: BorderRadius.circular(
                  DesignTokens.lentSummaryTileRadius,
                ),
              ),
              child: Center(
                child: Icon(
                  icon,
                  size: DesignTokens.lentSummaryIcon,
                  color: tone,
                ),
              ),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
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
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      text,
                      maxLines: 1,
                      style: AppType.statValue.copyWith(
                        fontSize: DesignTokens.lentSummaryAmountSize,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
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

  /// One card for every loan, newest first.
  Widget _loanList(ExpenseStore store, List<Loan> loans, double hPad) {
    final colors = AppColors.of(context);
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPad),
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

  /// Events are a plain list in one card; all event CRUD uses the shared
  /// helpers, so History's behaviour is unchanged.
  Widget _eventList(ExpenseStore store, List<Project> projects, double hPad) {
    final colors = AppColors.of(context);
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: hPad),
      sliver: SliverToBoxAdapter(
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < projects.length; i++) ...[
                if (i > 0) Divider(height: 1, color: colors.hairline),
                _eventRow(store, projects[i]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _eventRow(ExpenseStore store, Project p) {
    final colors = AppColors.of(context);
    final txns = store.projectTxns(p.id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final spent = txns.fold<double>(
      0.0,
      (sum, t) => t.isExpense ? sum + t.amount : sum,
    );
    final hidden = store.hideBalance;
    final range = txns.isEmpty
        ? appDayShort(DateTime.fromMillisecondsSinceEpoch(p.created))
        : '${appDayShort(DateTime.fromMillisecondsSinceEpoch(txns.last.date))}'
            ' – ${appDayShort(DateTime.fromMillisecondsSinceEpoch(txns.first.date))}';
    return InkWell(
      key: Key('ledger-event-${p.id}'),
      onTap: () => showEditEventDialog(context, store, p),
      onLongPress: () => _eventMenu(store, p),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.md,
          Spacing.lg,
          Spacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: DesignTokens.lentSummaryTile,
              height: DesignTokens.lentSummaryTile,
              decoration: BoxDecoration(
                color: colors.accent.withValues(
                  alpha: DesignTokens.lentTileFillAlpha,
                ),
                borderRadius: BorderRadius.circular(
                  DesignTokens.lentSummaryTileRadius,
                ),
              ),
              child: Icon(
                Icons.calendar_today_outlined,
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
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.title.copyWith(color: colors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$range · ${txns.length} entries',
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
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 104),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  hidden ? hiddenMoney() : money(spent),
                  maxLines: 1,
                  style: AppType.amount.copyWith(color: colors.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _eventMenu(ExpenseStore store, Project p) async {
    final colors = AppColors.of(context);
    final choice = await showPopupChoice<String>(
      context: context,
      items: [
        PopupItem(
          itemKey: const Key('ledger-event-edit'),
          icon: Icons.edit_outlined,
          label: 'Edit',
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        PopupItem(
          itemKey: const Key('ledger-event-delete'),
          icon: Icons.delete_outline,
          label: 'Delete',
          color: colors.expense,
          onTap: () => Navigator.of(context).pop('delete'),
        ),
      ],
    );
    if (!mounted || choice == null) return;
    if (choice == 'edit') {
      await showEditEventDialog(context, store, p);
    } else {
      await confirmDeleteEvent(context, store, p.id, p.name);
    }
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ProfileAvatar(
                      name: l.person,
                      size: DesignTokens.lentAvatar,
                      style: 'initial',
                    ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                        '${l.isBorrowed ? 'Borrowed' : 'Lent'} · '
                        '${appDayShort(DateTime.fromMillisecondsSinceEpoch(l.dateLent))}',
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
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 104),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      l.settled
                          ? 'Settled'
                          : hidden
                          ? hiddenMoney()
                          : money(l.pending),
                      maxLines: 1,
                      style: AppType.amount.copyWith(color: statusColor),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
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
                color: l.settled ? colors.income : colors.accent,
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
                            ? Icons.arrow_downward
                            : Icons.arrow_upward,
                        label:
                            '${l.isBorrowed ? 'Borrowed' : 'Lent'} '
                            '${money(l.lent)}',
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
                              '${money(r.amount)}',
                          detail:
                              '${dayStr(DateTime.fromMillisecondsSinceEpoch(r.date))}${r.note.isEmpty ? '' : ' - ${r.note}'}',
                        ),
                      for (final t in l.topups)
                        _loanLine(
                          colors,
                          icon: Icons.add_circle_outline,
                          label:
                              '${l.isBorrowed ? 'Borrowed more' : 'Lent more'} '
                              '${money(t.amount)}',
                          detail:
                              '${dayStr(DateTime.fromMillisecondsSinceEpoch(t.date))}${t.note.isEmpty ? '' : ' - ${t.note}'}',
                        ),
                      ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.notifications_outlined,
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
                            icon: const Icon(Icons.add),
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
                            onPressed: () => store.deleteLoan(l.id),
                            icon: Icon(
                              Icons.delete_outline,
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
      title: Text(label, style: AppType.body.copyWith(fontSize: 14)),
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
    final amount = TextEditingController();
    final note = TextEditingController();
    DateTime date = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(
            l.isBorrowed
                ? 'Borrowed more from ${l.person}'
                : 'Lent more to ${l.person}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Still pending: ${money(l.pending)}'),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Amount (${store.currencySymbol})',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => Navigator.of(ctx).pop(true),
                decoration: const InputDecoration(
                  labelText: 'Note (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final p = await showAppDatePicker(
                    context: ctx,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    initialDate: date,
                  );
                  if (p != null) setD(() => date = p);
                },
                icon: const Icon(Icons.calendar_today),
                label: Text(dayStr(date)),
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final v = parseAmount(amount.text);
    if (ok == true && v != null) {
      await store.lendMore(l.id, v, date, note.text.trim());
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lent ${money(v)} more to ${l.person}')),
        );
      }
    } else if (ok == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter an amount > 0')));
    }
  }

  /// One-time nudge: pick a day (and time) to be reminded once.
  /// Ask for lent money, return borrowed money.
  Future<void> _remindDialog(
    BuildContext context,
    ExpenseStore store,
    Loan l,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final asking = !l.isBorrowed;
    DateTime? picked = l.remindAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(l.remindAt)
        : null;
    var enabled = picked != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(
            asking
                ? 'Remind me to ask ${l.person}'
                : 'Remind me to return to ${l.person}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Remind once'),
                value: enabled,
                onChanged: (v) async {
                  if (!v) {
                    setD(() => enabled = false);
                    return;
                  }
                  final now = DateTime.now();
                  final d = await showAppDatePicker(
                    context: ctx,
                    firstDate: now,
                    lastDate: now.add(const Duration(days: 365)),
                    initialDate: picked ?? now.add(const Duration(days: 1)),
                  );
                  if (d == null) return;
                  if (!ctx.mounted) return;
                  final t = await showTimePicker(
                    context: ctx,
                    initialTime: picked == null
                        ? const TimeOfDay(hour: 9, minute: 0)
                        : TimeOfDay.fromDateTime(picked!),
                  );
                  if (t == null) return;
                  setD(() {
                    enabled = true;
                    picked = DateTime(d.year, d.month, d.day, t.hour, t.minute);
                  });
                },
              ),
              if (enabled && picked != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Once · ${_remindLabel(picked!.millisecondsSinceEpoch)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              Text(
                asking
                    ? 'Nudges you once to ask ${l.person} for ${money(l.pending)}.'
                    : 'Nudges you once to return ${money(l.pending)} to ${l.person}.',
                style: Theme.of(ctx).textTheme.bodySmall,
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await store.setReminderAt(l.id, enabled ? picked : null);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            !enabled || picked == null
                ? 'Reminder off.'
                : 'Will remind once · ${_remindLabel(picked!.millisecondsSinceEpoch)}',
          ),
        ),
      );
      if (enabled && picked != null) {
        await _maybePromptExactAlarms(messenger);
      }
    }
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

  String _remindLabel(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dayStr(d)} · ${TimeOfDay.fromDateTime(d).format(context)}';
  }

  Future<void> _repaymentDialog(
    BuildContext context,
    ExpenseStore store,
    Loan l,
  ) async {
    final amount = TextEditingController(text: l.pending.toStringAsFixed(0));
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l.isBorrowed
              ? 'You returned to ${l.person}...'
              : '${l.person} returned...',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => FocusScope.of(ctx).nextFocus(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText:
                    "Amount (${store.currencySymbol}, pending ${money(l.pending)})",
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => Navigator.of(ctx).pop(true),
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final v = parseAmount(amount.text);
    if (ok == true && v != null) {
      await store.addRepayment(l.id, v, DateTime.now(), note.text.trim());
      if (context.mounted && v >= l.pending - 0.005) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('${l.person} settled up!')));
      }
    }
  }
}
