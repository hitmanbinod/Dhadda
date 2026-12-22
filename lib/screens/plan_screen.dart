import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../calendar/period.dart';
import '../format.dart';
import '../insight_data.dart';
import '../plan_math.dart';
import '../store.dart';
import '../sync/reminders.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/bill_sheet.dart';
import '../widgets/budget_row.dart';
import '../widgets/category_grid.dart';
import '../widgets/category_icon.dart';
import '../widgets/check_circle.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/money_label.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/page_top_bar.dart';
import '../widgets/popup_menu.dart';
import '../widgets/safe_to_spend_card.dart';
import '../widgets/section_header.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/top_bar_action.dart';
import 'add_screen.dart';

enum PlanSegment { budgets, bills }

/// "Add budget": pick a category without one, then the category sheet on its
/// Budget field.
Future<void> addBudget(BuildContext context, ExpenseStore store) async {
  final open = [
    for (final c in store.categoriesOf('expense'))
      if (store.budgetFor(c.id) <= 0) c,
  ];
  if (open.isEmpty) {
    AppSnackBar.show(context, 'Every category has a budget');
    return;
  }
  final picked = await showPopupChoice<Category>(
    context: context,
    items: [
      for (final c in open)
        PopupItem(
          iconWidget: CategoryIcon(
            category: c,
            size: PopupMenuRow.iconSize,
            color: c.colorValue,
          ),
          label: c.name,
          onTap: () => Navigator.of(context).pop(c),
        ),
    ],
  );
  if (picked == null || !context.mounted) return;
  await editCategorySheet(context, store, picked, focusBudget: true);
}

/// Budgets and bills, on one pushed page.
class PlanScreen extends StatefulWidget {
  const PlanScreen({
    super.key,
    this.segment = PlanSegment.budgets,
    this.billId,
    this.now,
  });

  final PlanSegment segment;

  /// A bill to scroll to and pulse once (a tapped reminder).
  final String? billId;

  /// Tests pin the day.
  final DateTime Function()? now;

  static Route<void> route({
    PlanSegment segment = PlanSegment.budgets,
    String? billId,
  }) => MaterialPageRoute<void>(
    settings: const RouteSettings(name: 'plan'),
    builder: (_) => PlanScreen(segment: segment, billId: billId),
  );

  /// Shows [billId] on the Plan page that is already open. False when there is
  /// none, so the caller pushes one.
  static bool showBill(String billId) {
    final page = _PlanScreenState._live;
    final route = page?._route;
    if (page == null || !page.mounted || route == null) return false;
    if (!route.isCurrent) route.navigator?.popUntil((r) => r == route);
    page._show(billId);
    return true;
  }

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> with WidgetsBindingObserver {
  static _PlanScreenState? _live;

  late PlanSegment _segment = widget.segment;
  final _scroll = ScrollController();
  ModalRoute<dynamic>? _route;

  String? _highlight;
  int _pulse = 0;
  bool _scrollPending = false;
  final _highlightKey = GlobalKey();

  bool _paidOpen = false;
  bool _exactAllowed = true;

  /// Occurrences being paid: their check is filled and ignores taps.
  final Set<String> _paying = {};

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _live = this;
    _highlight = widget.billId;
    _scrollPending = widget.billId != null;
    WidgetsBinding.instance.addObserver(this);
    _checkAlarms();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    if (_live == this) _live = null;
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAlarms();
  }

  Future<void> _checkAlarms() async {
    final allowed = await Reminders.canUseExactAlarms();
    if (mounted && allowed != _exactAllowed) {
      setState(() => _exactAllowed = allowed);
    }
  }

  void _show(String billId) => setState(() {
    _segment = PlanSegment.bills;
    _highlight = billId;
    _scrollPending = true;
    _pulse++;
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final now = _now;
    final budgets = _segment == PlanSegment.budgets;
    final addTooltip = budgets ? 'Add budget' : 'Add bill';
    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(Spacing.screen, (width - kPageMaxWidth) / 2);

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTopBar(
            title: 'Plan',
            scrollController: _scroll,
            actions: [
              const HideAmountsAction(),
              if (!budgets || !store.allAccounts)
                TopBarAction(
                  key: const Key('plan-add'),
                  icon: AppIcons.add,
                  tooltip: addTooltip,
                  onPressed: () => budgets
                      ? addBudget(context, store)
                      : showBillSheet(context, store, today: now),
                ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(
                hPad,
                TopBarTokens.titleToFirstSection,
                hPad,
                // Room for the Undo prompt under the last row.
                MediaQuery.paddingOf(context).bottom + Spacing.section * 3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedTabs(
                    labels: const ['Budgets', 'Bills'],
                    selectedIndex: _segment.index,
                    centerLabels: true,
                    onChanged: (i) =>
                        setState(() => _segment = PlanSegment.values[i]),
                  ),
                  const SizedBox(height: Spacing.block),
                  if (store.loaded)
                    ...(budgets
                        ? _budgets(store, colors, now)
                        : _bills(store, colors, now)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _caption(AppColors colors, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(Spacing.xs, 0, Spacing.xs, Spacing.md),
    child: MoneyLabel(
      text,
      style: AppType.caption.copyWith(color: colors.textSecondary),
    ),
  );

  // ---------- budgets ----------

  List<Widget> _budgets(ExpenseStore store, AppColors colors, DateTime now) {
    final all = store.allAccounts;
    final rows = [
      for (final c in store.categories)
        if (store.budgetFor(c.id) > 0) c,
    ];
    if (rows.isEmpty) {
      return [
        if (all) _caption(colors, 'Pick an account to edit budgets'),
        AppCard(
          child: EmptyState(
            icon: AppIcons.monthlyPlan,
            title: 'No budgets yet',
            message: 'Give a category a monthly limit.',
            actionLabel: all ? null : 'Add budget',
            onAction: all ? null : () => addBudget(context, store),
            padding: EdgeInsets.zero,
          ),
        ),
      ];
    }
    final safe = safeToSpendFor(store, now);
    final period = planPeriod(now);
    final used = <String, double>{};
    for (final t in store.ledgerTransactions) {
      if (!t.isExpense || !period.contains(t.dateTime)) continue;
      used[t.categoryId] = (used[t.categoryId] ?? 0) + t.amount;
    }
    final hidden = store.hideBalance;
    final total =
        '${moneyOrHidden(safe.spent, hidden)} of '
        '${moneyOrHidden(safe.plan, hidden)} · '
        '${safe.daysLeft} ${safe.daysLeft == 1 ? 'day' : 'days'} left';
    return [
      _caption(colors, all ? '$total\nPick an account to edit budgets' : total),
      AppCard.group(
        children: [
          for (final c in rows)
            BudgetRow(
              category: c,
              budget: store.budgetFor(c.id),
              used: used[c.id] ?? 0,
              masked: hidden,
              onTap: all
                  ? null
                  : () =>
                        editCategorySheet(context, store, c, focusBudget: true),
            ),
          if (!all)
            _PlanRow(
              key: const Key('plan-add-budget-row'),
              icon: AppIcons.add,
              title: 'Add budget',
              titleColor: colors.accent,
              // Under budget rows: their tile and inset.
              compact: true,
              onTap: () => addBudget(context, store),
            ),
        ],
      ),
    ];
  }

  // ---------- bills ----------

  String _monthName(DateTime start) => appIsBs && bs.isSupported(start)
      ? bs.bsMonthName(bs.adToBs(start).month)
      : DateFormat.MMMM().format(start);

  List<Widget> _bills(ExpenseStore store, AppColors colors, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final period = planPeriod(today);
    var bills = store.ledgerBills.toList();
    // A tapped reminder may be for another account's bill.
    for (final b in store.bills) {
      if (b.id == _highlight && !bills.any((x) => x.id == b.id)) bills.add(b);
    }
    if (bills.isEmpty) return _emptyBills(store, colors, now);

    final horizon = DateTime(today.year, today.month, today.day + 60);
    final lastDay = DateTime(
      period.end.year,
      period.end.month,
      period.end.day - 1,
    );
    final open = openBillDues(
      bills,
      store.transactions,
      today: today,
      through: lastDay.isAfter(horizon) ? lastDay : horizon,
    );
    final overdue = <BillDue>[];
    final month = <BillDue>[];
    for (final d in open) {
      if (d.due.isBefore(today)) {
        overdue.add(d);
      } else if (d.due.isBefore(period.end)) {
        month.add(d);
      }
    }
    final ids = {for (final b in bills) b.id: b};
    final paid = [
      for (final t in store.transactions)
        if (t.isExpense &&
            ids.containsKey(t.billId) &&
            period.contains(t.dateTime))
          t,
    ];
    // One line per bill that has nothing open this period: its next due day.
    final listed = {
      for (final d in [...overdue, ...month]) d.bill.id,
    };
    final paidIds = {for (final t in paid) t.billId};
    final later = <BillDue>[];
    for (final b in bills) {
      if (listed.contains(b.id)) continue;
      final next = nextOpenDue(b, store.transactions, today: today);
      if (next == null || next.isBefore(period.end)) continue;
      // Past the 60 days it still shows when it has no other row, or it could
      // not be edited.
      if (next.isAfter(horizon) && paidIds.contains(b.id)) continue;
      later.add(BillDue(b, next));
    }
    later.sort((a, b) => a.due.compareTo(b.due));

    var reserved = 0;
    for (final d in [...overdue, ...month]) {
      // Not another account's bill, shown here only because it was tapped.
      if (!store.allAccounts && d.bill.ledgerId != store.currentLedgerId) {
        continue;
      }
      reserved += moneyCents(d.bill.amount);
    }
    final hidden = store.hideBalance;
    final name = _monthName(period.start);
    var highlightPlaced = false;

    Widget row(BillDue d, {required bool isLater}) {
      final key = '${d.bill.id}|${isoDay(d.due)}';
      Widget child = _BillRow(
        key: ValueKey('bill-$key'),
        category: store.categoryOf(d.bill.categoryId),
        title: d.bill.name,
        subtitle: _dueText(store, d, today, isLater: isLater),
        subtitleColor: d.due.isBefore(today) ? colors.expense : null,
        amount: moneyOrHidden(d.bill.amount, hidden),
        checked: _paying.contains(key),
        onPay: () => _pay(store, d, key),
        onEdit: () => showBillSheet(context, store, bill: d.bill, today: today),
        menu: [
          PopupItem(
            icon: AppIcons.edit,
            label: 'Edit bill',
            onTap: () =>
                showBillSheet(context, store, bill: d.bill, today: today),
          ),
          PopupItem(
            icon: AppIcons.pay,
            label: 'Pay a different amount',
            onTap: () => _payOther(d),
          ),
          PopupItem(
            icon: AppIcons.skip,
            label: 'Skip this time',
            onTap: () => _skip(store, d),
          ),
          PopupItem(
            icon: AppIcons.delete,
            label: 'Delete',
            color: colors.expense,
            dividerBefore: true,
            onTap: () => deleteBillWithUndo(
              ScaffoldMessenger.of(context),
              store,
              d.bill,
            ),
          ),
        ],
      );
      if (d.bill.id == _highlight && !highlightPlaced) {
        highlightPlaced = true;
        child = KeyedSubtree(
          key: _highlightKey,
          child: _Pulse(key: ValueKey(_pulse), child: child),
        );
      }
      return child;
    }

    List<Widget> section(
      String title,
      List<BillDue> dues, {
      bool isLater = false,
    }) => dues.isEmpty
        ? const []
        : [
            SectionHeader(title),
            const SizedBox(height: AppSpacing.headingToCard),
            AppCard.group(
              children: [for (final d in dues) row(d, isLater: isLater)],
            ),
          ];

    final remind = bills.any((b) => b.active && b.remindDays >= 0);
    final allPaid = overdue.isEmpty && month.isEmpty && paid.isNotEmpty;
    final blocks = <List<Widget>>[
      if (!_exactAllowed && remind)
        [
          AppCard.group(
            children: [
              _PlanRow(
                key: const Key('plan-late-reminders'),
                icon: AppIcons.lateReminder,
                title: 'Reminders may arrive late',
                subtitle: 'Allow exact alarms in Android settings',
                trailing: Text(
                  'Allow',
                  style: AppType.body.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.accent,
                  ),
                ),
                onTap: () => Reminders.requestExactAlarmAccess(),
              ),
            ],
          ),
        ],
      if (allPaid)
        [
          AppCard.group(
            children: [
              _PlanRow(
                icon: AppIcons.allPaid,
                title: 'All paid for $name',
                subtitle: later.isEmpty
                    ? null
                    : 'Next: ${later.first.bill.name}, '
                          '${appDayShort(later.first.due)}',
              ),
            ],
          ),
        ],
      if (overdue.isNotEmpty) section('Overdue', overdue),
      if (month.isNotEmpty) section(name, month),
      if (later.isNotEmpty) section('Later', later, isLater: true),
      if (paid.isNotEmpty) _paidBlock(store, colors, paid, ids, name),
    ];

    if (_scrollPending) {
      _scrollPending = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _highlightKey.currentContext;
        if (target == null) return;
        Scrollable.ensureVisible(
          target,
          alignment: 0.3,
          duration: Motion.of(target, Motion.slow),
        );
      });
    }

    return [
      if (reserved > 0)
        _caption(
          colors,
          '${moneyOrHidden(reserved / 100, hidden)} still due this month',
        ),
      for (var i = 0; i < blocks.length; i++) ...[
        if (i > 0) const SizedBox(height: Spacing.section),
        ...blocks[i],
      ],
    ];
  }

  String _dueText(
    ExpenseStore store,
    BillDue d,
    DateTime today, {
    required bool isLater,
  }) {
    final days = daysBetween(today, d.due);
    if (days < 0) return '${-days} ${days == -1 ? 'day' : 'days'} late';
    if (days == 0) return 'Due today';
    if (days == 1) return 'Due tomorrow';
    final tail = isLater && d.bill.repeat == 'year'
        ? 'yearly'
        : store.accountName(d.bill.effectiveAccountId);
    return 'Due ${appDayShort(d.due)} · $tail';
  }

  List<Widget> _paidBlock(
    ExpenseStore store,
    AppColors colors,
    List<Txn> paid,
    Map<String, Bill> bills,
    String month,
  ) {
    void toggle() => setState(() => _paidOpen = !_paidOpen);
    if (!_paidOpen) {
      return [
        AppCard.group(
          children: [
            _PlanRow(
              key: const Key('plan-paid'),
              icon: AppIcons.allPaid,
              title: 'Paid · ${paid.length}',
              subtitle: '$month bills already paid',
              trailing: Icon(AppIcons.chevronDown, color: colors.textSecondary),
              onTap: toggle,
            ),
          ],
        ),
      ];
    }
    return [
      SectionHeader(
        'Paid',
        minHeight: Sizes.minTap,
        trailing: IconButton(
          key: const Key('plan-paid-hide'),
          tooltip: 'Hide paid bills',
          onPressed: toggle,
          icon: Icon(AppIcons.chevronUp, color: colors.textSecondary),
        ),
      ),
      AppCard.group(
        children: [
          for (final t in paid)
            AppListRow(
              key: ValueKey('paid-${t.id}'),
              category: store.categoryOf(bills[t.billId]!.categoryId),
              title: bills[t.billId]!.name,
              subtitle:
                  'Paid ${appDayShort(t.dateTime)} · '
                  '${store.accountName(t.effectiveAccountId)}',
              amount: moneyOrHidden(t.amount, store.hideBalance),
              trailing: const SizedBox(
                width: Sizes.minTap,
                height: Sizes.minTap,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: CheckCircle(checked: true),
                ),
              ),
            ),
        ],
      ),
    ];
  }

  List<Widget> _emptyBills(ExpenseStore store, AppColors colors, DateTime now) {
    final entries = store.ledgerTransactions;
    final suggestions = computeRecurringSpends(
      txns: entries,
      now: now,
      ledgerOf: (t) => t.ledgerId,
      limit: 3,
    );
    final hidden = store.hideBalance;
    return [
      AppCard(
        child: EmptyState(
          icon: AppIcons.bill,
          title: 'No bills yet',
          message: 'Add the payments you make every month.',
          actionLabel: 'Add bill',
          onAction: () => showBillSheet(context, store, today: now),
          padding: EdgeInsets.zero,
        ),
      ),
      if (suggestions.isNotEmpty) ...[
        const SizedBox(height: Spacing.section),
        const SectionHeader('From your entries'),
        const SizedBox(height: AppSpacing.headingToCard),
        AppCard.group(
          children: [
            for (final s in suggestions) _suggestion(store, s, hidden, now),
          ],
        ),
      ],
    ];
  }

  Widget _suggestion(
    ExpenseStore store,
    RecurringSpend spend,
    bool hidden,
    DateTime now,
  ) {
    final wanted = spend.name.toLowerCase();
    Txn? latest;
    for (final t in store.ledgerTransactions) {
      final merchant = (t.merchant ?? '').trim();
      final label = merchant.isNotEmpty ? merchant : t.note.trim();
      if (!t.isExpense || label.toLowerCase() != wanted) continue;
      if (latest == null || t.date > latest.date) latest = t;
    }
    final amount = roundMoney(spend.perMonth);
    // Due a month after it was last paid, never the month already paid.
    DateTime? due;
    if (latest != null) {
      final paid = latest.dateTime;
      final rule = billAnchorOf(paid);
      final next = DateTime(paid.year, paid.month, paid.day + 1);
      due = nextOpenDue(
        Bill(
          id: '',
          name: spend.name,
          amount: amount,
          categoryId: latest.categoryId,
          cal: rule.cal,
          anchor: rule.anchor,
        ),
        const [],
        today: now,
        from: next.isAfter(now) ? next : now,
      );
    }
    void add() => showBillSheet(
      context,
      store,
      today: now,
      prefill: (
        name: spend.name,
        amount: amount,
        categoryId: latest?.categoryId,
        mode: latest?.mode,
        accountId: latest?.effectiveAccountId,
        due: due,
      ),
    );
    final category = store.categoryOf(latest?.categoryId ?? 'other');
    return AppListRow(
      category: category,
      title: spend.name,
      subtitle:
          '${moneyOrHidden(amount, hidden)} · '
          '${spend.months} of ${spend.window} months',
      amount: '',
      trailing: TextButton(
        key: Key('plan-suggest-${spend.name}'),
        onPressed: add,
        style: TextButton.styleFrom(
          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
        ),
        child: Text('Add as bill', semanticsLabel: 'Add ${spend.name} as bill'),
      ),
    );
  }

  // ---------- actions ----------

  Future<void> _pay(ExpenseStore store, BillDue d, String key) async {
    if (!_paying.add(key)) return;
    final messenger = ScaffoldMessenger.of(context);
    final date = _now;
    final hold = Motion.of(context, Motion.slow);
    Haptics.confirm();
    setState(() {});
    // The filled check is seen before the row leaves.
    await Future<void>.delayed(hold);
    final txnId = await store.payBill(d.bill.id, d.due, date: date);
    _paying.remove(key);
    if (mounted) setState(() {});
    if (txnId == null) return;
    AppSnackBar.undo(
      messenger,
      '${d.bill.name} paid',
      icon: AppIcons.check,
      onUndo: () => store.deleteTransaction(txnId),
    );
  }

  Future<void> _skip(ExpenseStore store, BillDue d) async {
    final messenger = ScaffoldMessenger.of(context);
    await store.skipBill(d.bill.id, d.due);
    AppSnackBar.undo(
      messenger,
      '${d.bill.name} skipped',
      icon: AppIcons.skip,
      onUndo: () => store.unskipBill(d.bill.id, d.due),
    );
  }

  void _payOther(BillDue d) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (route) => AddScreen(
          billPayment: (bill: d.bill, due: d.due),
          onSaved: () => Navigator.of(route).pop(),
        ),
      ),
    );
  }
}

/// An unpaid bill: tap edits, long press opens the menu, the round check marks
/// it paid.
class _BillRow extends StatefulWidget {
  const _BillRow({
    super.key,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.amount,
    required this.checked,
    required this.onPay,
    required this.onEdit,
    required this.menu,
  });

  final Category category;
  final String title;
  final String subtitle;
  final Color? subtitleColor;
  final String amount;
  final bool checked;
  final VoidCallback onPay;
  final VoidCallback onEdit;
  final List<PopupItem> menu;

  @override
  State<_BillRow> createState() => _BillRowState();
}

class _BillRowState extends State<_BillRow> {
  final _menu = AppPopupMenuController();
  Offset? _pressed;

  @override
  Widget build(BuildContext context) {
    final label = 'Mark ${widget.title} paid';
    return Semantics(
      onLongPressHint: 'Bill options',
      child: AppPopupMenu(
        controller: _menu,
        items: widget.menu,
        buttonBuilder: (context, open, toggle) => Listener(
          onPointerDown: (e) => _pressed = e.position,
          child: AppListRow(
            category: widget.category,
            title: widget.title,
            subtitle: widget.subtitle,
            subtitleColor: widget.subtitleColor,
            amount: widget.amount,
            onTap: widget.onEdit,
            onLongPress: () => _menu.open(globalPosition: _pressed),
            trailing: Semantics(
              button: true,
              label: label,
              onTap: widget.onPay,
              child: Tooltip(
                message: 'Mark paid',
                excludeFromSemantics: true,
                child: InkResponse(
                  key: const Key('bill-check'),
                  excludeFromSemantics: true,
                  onTap: widget.onPay,
                  radius: Sizes.minTap / 2,
                  child: SizedBox(
                    width: Sizes.minTap,
                    height: Sizes.minTap,
                    child: Align(
                      // The ring ends on the row's edge, as the tile starts.
                      alignment: Alignment.centerRight,
                      child: CheckCircle(checked: widget.checked),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One accent wash over a row, once. Reduced motion draws none.
class _Pulse extends StatelessWidget {
  const _Pulse({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.of(context).accent;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Motion.slow * 4),
      child: child,
      builder: (context, t, child) => ColoredBox(
        color: accent.withValues(
          alpha: t >= 1
              ? 0
              : DesignTokens.motionPressTint * math.sin(math.pi * t),
        ),
        child: child,
      ),
    );
  }
}

/// A Plan row that is not an entry (add budget, paid, all paid, the reminder
/// note), on the list row's metrics.
class _PlanRow extends StatelessWidget {
  const _PlanRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.titleColor,
    this.trailing,
    this.onTap,
    this.compact = false,
  });

  final bool compact;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? titleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final row = Padding(
      padding: compact
          ? const EdgeInsets.symmetric(
              horizontal: Spacing.lg,
              vertical: Spacing.md,
            )
          : const EdgeInsets.symmetric(
              horizontal: DesignTokens.listPaddingH,
              vertical: DesignTokens.listPaddingV,
            ),
      child: Row(
        children: [
          AppIconTile(
            style: compact ? AppIconTiles.small : AppIconTiles.medium,
            tint: colors.accent,
            alwaysFilled: true,
            child: AppIcon(
              icon,
              size: compact ? AppIconSize.chip : AppIconSize.row,
              color: colors.accent,
            ),
          ),
          const SizedBox(width: DesignTokens.listGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.listTitleSize,
                    fontWeight: FontWeight.w600,
                    color: titleColor ?? colors.textPrimary,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      fontSize: DesignTokens.listSubtitleSize,
                      color: colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: DesignTokens.listGap),
            trailing!,
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}
