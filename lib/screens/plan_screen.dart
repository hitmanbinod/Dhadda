import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_dates.dart';
import '../calendar/bs_calendar.dart' as bs;
import '../format.dart';
import '../insight_data.dart';
import '../plan_math.dart';
import '../store.dart';
import '../sync/bill_pay.dart';
import '../sync/reminders.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/account_picker_menu.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_list_row.dart';
import '../widgets/bill_labels.dart';
import '../widgets/bill_pay_sheets.dart';
import '../widgets/bill_sheet.dart';
import '../widgets/budget_row.dart';
import '../widgets/budget_sheet.dart';
import '../widgets/category_picker_sheet.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/goal_card.dart';
import '../widgets/goal_sheet.dart';
import '../widgets/hide_amounts_action.dart';
import '../widgets/meter_fill.dart';
import '../widgets/money_label.dart';
import '../widgets/money_text.dart' show symbolOverhang;
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/page_top_bar.dart';
import '../widgets/popup_menu.dart';
import '../widgets/rolling_amount.dart';
import '../widgets/safe_to_spend_card.dart';
import '../widgets/section_header.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/tonal_pill_button.dart';
import '../widgets/top_bar_action.dart';
import 'add_screen.dart';
import 'bill_screen.dart';
import 'goal_screen.dart';

enum PlanSegment { budgets, bills, goals }

/// The account Plan showed last, on this phone only.
const kPlanAccountKey = 'plan_account';

/// "Add budget": pick a category without one in [ledgerId] (default: the
/// selected account), then its budget sheet.
Future<void> addBudget(
  BuildContext context,
  ExpenseStore store, {
  String? ledgerId,
  DateTime? today,
}) async {
  final book = ledgerId ?? store.currentLedgerId;
  final budgeted = store.budgetsIn(book).keys.toSet();
  final id = await showCategoryPicker(
    context,
    store,
    disabled: budgeted,
    caption: budgeted.isEmpty ? null : 'Faded ones already have a budget.',
  );
  if (id == null || !context.mounted) return;
  await showBudgetSheet(
    context,
    store,
    store.categoryOf(id),
    ledgerId: book,
    today: today ?? DateTime.now(),
  );
}

/// Budgets, bills and goals, on one pushed page.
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
  bool _finishedOpen = false;
  bool _exactAllowed = true;

  /// The account this page shows. It never changes Home's selection.
  String? _account;

  /// [kPlanAccountKey] as stored ('' = none), or null while it loads.
  String? _lastAccount;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _live = this;
    _highlight = widget.billId;
    _scrollPending = widget.billId != null;
    WidgetsBinding.instance.addObserver(this);
    // A row waiting on "Did you pay?" says so.
    BillPay.instance.addListener(_billPayChanged);
    BillPay.instance.load();
    _checkAlarms();
    _readLastAccount();
  }

  void _billPayChanged() {
    if (mounted) setState(() {});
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
    BillPay.instance.removeListener(_billPayChanged);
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

  Future<void> _readLastAccount() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _lastAccount = prefs.getString(kPlanAccountKey) ?? '');
  }

  /// The account to show, or null until it is known: a tapped reminder's bill,
  /// else Home's account, else (All accounts) the last one used here.
  String? _accountFor(ExpenseStore store) {
    if (!store.loaded) return null;
    final ids = {for (final l in store.ledgers()) l.id};
    var id = _account;
    if (id != null && ids.contains(id)) return id;
    id = _billAccount(store, _highlight);
    id ??= store.allAccounts ? _lastAccount : store.currentLedgerId;
    if (id == null) return null;
    if (!ids.contains(id)) id = kPersonalLedgerId;
    _useAccount(id);
    return id;
  }

  static String? _billAccount(ExpenseStore store, String? billId) {
    for (final b in store.bills) {
      if (b.id == billId) return b.ledgerId;
    }
    return null;
  }

  void _useAccount(String id) {
    _account = id;
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setString(kPlanAccountKey, id),
    );
  }

  void _show(String billId) => setState(() {
    final account = _billAccount(context.read<ExpenseStore>(), billId);
    if (account != null) _useAccount(account);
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
    final account = _accountFor(store);
    final (addTooltip, add) = switch (_segment) {
      PlanSegment.budgets => (
        'Add budget',
        () => addBudget(context, store, ledgerId: account, today: now),
      ),
      PlanSegment.bills => ('Add bill', () => _addBill(store, account!, now)),
      PlanSegment.goals => ('Add goal', () => _addGoal(store, account!, now)),
    };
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
              AccountPickerButton(
                key: const Key('plan-account'),
                store: store,
                ledgerId: account ?? kPersonalLedgerId,
                onSelected: (id) => setState(() => _useAccount(id)),
              ),
              TopBarAction(
                key: const Key('plan-add'),
                icon: AppIcons.add,
                tooltip: addTooltip,
                onPressed: account == null ? null : add,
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
                    labels: const ['Budgets', 'Bills', 'Goals'],
                    selectedIndex: _segment.index,
                    centerLabels: true,
                    onChanged: (i) =>
                        setState(() => _segment = PlanSegment.values[i]),
                  ),
                  const SizedBox(height: Spacing.block),
                  if (account != null)
                    ...switch (_segment) {
                      PlanSegment.budgets => _budgets(
                        store,
                        colors,
                        now,
                        account,
                      ),
                      PlanSegment.bills => _bills(store, colors, now, account),
                      PlanSegment.goals => _goals(store, colors, now, account),
                    },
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

  List<Widget> _budgets(
    ExpenseStore store,
    AppColors colors,
    DateTime now,
    String account,
  ) {
    final budgets = store.budgetsIn(account);
    final rows = [
      for (final c in store.categories)
        if (budgets.containsKey(c.id)) c,
    ];
    final period = planPeriod(now);
    final used = <String, int>{};
    var other = 0;
    for (final t in store.transactions) {
      if (t.ledgerId != account || !t.isExpense) continue;
      if (!period.contains(t.dateTime)) continue;
      final cents = moneyCents(t.amount);
      if (budgets.containsKey(t.categoryId)) {
        used[t.categoryId] = (used[t.categoryId] ?? 0) + cents;
      } else {
        other += cents;
      }
    }
    final hidden = store.hideBalance;
    return [
      _limitCard(store, colors, now, account),
      const SizedBox(height: Spacing.section),
      const SectionHeader('Categories'),
      const SizedBox(height: AppSpacing.headingToCard),
      AppCard.group(
        children: [
          for (final c in rows)
            SwipeToDelete(
              key: ValueKey('plan-budget-$account-${c.id}'),
              onDelete: () => removeBudgetWithUndo(
                ScaffoldMessenger.of(context),
                store,
                c,
                ledgerId: account,
              ),
              child: BudgetRow(
                category: c,
                budget: budgets[c.id]!,
                used: (used[c.id] ?? 0) / 100,
                masked: hidden,
                onTap: () => showBudgetSheet(
                  context,
                  store,
                  c,
                  ledgerId: account,
                  today: now,
                ),
              ),
            ),
          _PlanRow(
            key: const Key('plan-add-budget-row'),
            icon: AppIcons.add,
            title: 'Add budget',
            titleColor: colors.accent,
            // Under budget rows: their tile and inset.
            compact: true,
            onTap: () =>
                addBudget(context, store, ledgerId: account, today: now),
          ),
        ],
      ),
      if (rows.isNotEmpty && other > 0) ...[
        const SizedBox(height: Spacing.md),
        _caption(
          colors,
          'Other spending, not budgeted: '
          '${moneyOrHidden(other / 100, hidden)}',
        ),
      ],
    ];
  }

  /// The month at a glance: what is left of the limit, or without one the
  /// budgeted total and the offer to set a limit.
  Widget _limitCard(
    ExpenseStore store,
    AppColors colors,
    DateTime now,
    String account,
  ) {
    final limit = store.monthlyLimitOf(account);
    final data = safeToSpendFor(store, now, ledgerId: account);
    final month = _monthName(planPeriod(now).start);
    final hidden = store.hideBalance;
    final days = '${data.daysLeft} ${data.daysLeft == 1 ? 'day' : 'days'}';
    void edit() =>
        showMonthlyLimitSheet(context, store, ledgerId: account, today: now);

    if (limit <= 0 && !data.hasPlan) {
      return AppCard(
        child: EmptyState(
          icon: AppIcons.monthlyPlan,
          title: 'No budgets yet',
          message: 'Set a limit for the month, or budget single categories.',
          actionLabel: 'Set a monthly limit',
          onAction: edit,
          padding: EdgeInsets.zero,
        ),
      );
    }

    final captionStyle = AppType.caption.copyWith(color: colors.textSecondary);
    // Without a limit the card totals the budgets. With one, "left" is the same
    // figure as Home's: what is not spent and not owed to a bill.
    final hasLimit = limit > 0;
    final leftCents = moneyCents(data.left);
    final over = hasLimit && leftCents < 0;
    final value = hasLimit ? leftCents.abs() / 100 : data.plan;
    final unit = !hasLimit
        ? 'budgeted'
        : over
        ? 'over'
        : 'left';

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                hasLimit ? '$month limit' : '$month budgets',
                style: captionStyle,
              ),
            ),
            if (hasLimit)
              Icon(AppIcons.edit, size: 18, color: colors.textSecondary),
          ],
        ),
        const SizedBox(height: Spacing.xs),
        _figure(colors, value, hidden, unit: unit, over: over),
        if (hasLimit) ...[
          const SizedBox(height: Spacing.sm),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Spacing.xs),
              child: MeterFill(
                meterKey: 'plan-limit-$account',
                value: 1,
                builder: (context, shown) {
                  final spent = (data.spent / limit).clamp(0.0, 1.0);
                  final reserved = (data.reserved / limit).clamp(
                    0.0,
                    1.0 - spent,
                  );
                  return SizedBox(
                    height: Spacing.sm,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: PlanBarPainter(
                        spent: spent * shown,
                        reserved: reserved * shown,
                        spentColor: over ? colors.expense : colors.accent,
                        reservedColor: colors.warn,
                        track: colors.track,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
        const SizedBox(height: Spacing.sm),
        MoneyLabel(
          hasLimit
              ? '${moneyOrHidden(data.spent, hidden)} spent of '
                    '${moneyOrHidden(limit, hidden)}'
                    '${data.reserved > 0 ? ' · ${moneyOrHidden(data.reserved, hidden)} in bills' : ''}'
                    ' · $days'
              : '${moneyOrHidden(data.spent, hidden)} spent · $days',
          style: captionStyle,
        ),
        if (!hasLimit)
          Align(
            alignment: Alignment.centerLeft,
            child: SectionHeaderAction('Set a monthly limit', onPressed: edit),
          ),
      ],
    );
    final card = AppCard(
      key: const Key('plan-limit'),
      padding: const EdgeInsets.all(Spacing.screen),
      onTap: hasLimit ? edit : null,
      child: body,
    );
    if (!hasLimit) return card;
    return Semantics(button: true, hint: 'Edit the monthly limit', child: card);
  }

  // ---------- bills ----------

  /// The large figure of a card: the amount, then what it is.
  Widget _figure(
    AppColors colors,
    double value,
    bool hidden, {
    String? unit,
    bool over = false,
  }) {
    final hero = AppType.largeTitle.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: AppType.tabular,
      color: over ? colors.expense : colors.textPrimary,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Padding(
            padding: EdgeInsets.only(
              left: symbolOverhang(displaySymbol(), hero.fontSize!),
            ),
            child: hidden
                ? MoneyLabel(hiddenMoney(), maxLines: 1, style: hero)
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: RollingAmount(value: value, digitsStyle: hero),
                  ),
          ),
        ),
        if (unit != null) ...[
          const SizedBox(width: Spacing.xs),
          Text(
            unit,
            style: AppType.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: over ? colors.expense : colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  String _monthName(DateTime start) => appIsBs && bs.isSupported(start)
      ? bs.bsMonthName(bs.adToBs(start).month)
      : DateFormat.MMMM().format(start);

  /// The new or edit bill sheet, on this page's account. The page's own card
  /// says when reminders may arrive late, so no popup does.
  Future<void> _addBill(
    ExpenseStore store,
    String account,
    DateTime today, {
    Bill? bill,
    BillPrefill? prefill,
  }) => showBillSheet(
    context,
    store,
    bill: bill,
    prefill: prefill,
    today: today,
    ledgerId: account,
    promptAlarms: false,
  );

  void _openBill(Bill bill) =>
      Navigator.of(context).push(BillScreen.route(bill.id, now: widget.now));

  /// What is left to pay this month, and how much of it is done.
  Widget _billSummary(
    ExpenseStore store,
    AppColors colors,
    String month, {
    required int leftCents,
    required int paidCents,
    required int count,
  }) {
    final hidden = store.hideBalance;
    final total = leftCents + paidCents;
    final paid = moneyOrHidden(paidCents / 100, hidden);
    final caption = total == 0
        ? 'Nothing due this month'
        : count == 0
        ? '$paid paid · nothing left'
        : '$paid paid of ${moneyOrHidden(total / 100, hidden)} · '
              '$count ${count == 1 ? 'bill' : 'bills'} left';
    final style = AppType.caption.copyWith(color: colors.textSecondary);
    return AppCard(
      key: const Key('plan-bill-summary'),
      padding: const EdgeInsets.all(Spacing.screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Left to pay in $month', style: style),
          const SizedBox(height: Spacing.xs),
          _figure(colors, leftCents / 100, hidden),
          const SizedBox(height: Spacing.sm),
          ExcludeSemantics(
            child: MeterFill(
              meterKey: 'plan-bills-paid',
              value: 1,
              builder: (context, shown) => SizedBox(
                height: Spacing.sm,
                width: double.infinity,
                child: CustomPaint(
                  painter: PlanBarPainter(
                    spent: total == 0 ? 0 : paidCents / total * shown,
                    reserved: 0,
                    spentColor: colors.income,
                    reservedColor: colors.warn,
                    track: colors.track,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: Spacing.sm),
          MoneyLabel(caption, style: style),
        ],
      ),
    );
  }

  /// Overdue, this month, upcoming, then what is paid and what is over with.
  /// Every bill of the account is in one of them.
  List<Widget> _bills(
    ExpenseStore store,
    AppColors colors,
    DateTime now,
    String account,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final period = planPeriod(today);
    final bills = [
      for (final b in store.bills)
        if (b.ledgerId == account) b,
    ];
    if (bills.isEmpty) return _emptyBills(store, colors, now, account);

    final open = openBillDues(
      bills,
      store.transactions,
      today: today,
      through: DateTime(period.end.year, period.end.month, period.end.day - 1),
    );
    final overdue = <BillDue>[];
    final month = <BillDue>[];
    for (final d in open) {
      (d.due.isBefore(today) ? overdue : month).add(d);
    }
    final listed = {for (final d in open) d.bill.id};
    final upcoming = <BillDue>[];
    final finished = <Bill>[];
    for (final b in bills) {
      if (listed.contains(b.id)) continue;
      final next = nextOpenDue(b, store.transactions, today: today);
      if (next == null) {
        finished.add(b);
      } else {
        upcoming.add(BillDue(b, next));
      }
    }
    upcoming.sort((a, b) => a.due.compareTo(b.due));

    final ids = {for (final b in bills) b.id: b};
    final paid = [
      for (final t in store.transactions)
        if (t.isExpense &&
            ids.containsKey(t.billId) &&
            period.contains(t.dateTime))
          t,
    ];
    var leftCents = 0;
    for (final d in open) {
      leftCents += moneyCents(billEstimate(d.bill, store.transactions));
    }
    var paidCents = 0;
    for (final t in paid) {
      paidCents += moneyCents(t.amount);
    }
    final name = _monthName(period.start);
    var highlightPlaced = false;

    Widget row(BillDue d, {required bool isUpcoming}) {
      final bill = d.bill;
      final asks = BillPay.instance.isWaitingOn(store, bill.id, d.due);
      final late = d.due.isBefore(today);
      final subtitle = asks
          ? 'Did you pay?'
          : isUpcoming
          ? '${billDay(today, d.due)} · ${repeatLabel(bill.repeat, bill.every)}'
          : '${billDueIn(today, d.due)} · ${billDay(today, d.due)}';
      Widget child = _BillRow(
        key: ValueKey('bill-${bill.id}|${isoDay(d.due)}'),
        category: store.categoryOf(bill.categoryId),
        title: bill.name,
        subtitle: subtitle,
        subtitleColor: asks
            ? colors.accent
            : late
            ? colors.expense
            : null,
        amount: moneyOrHidden(
          billEstimate(bill, store.transactions),
          store.hideBalance,
        ),
        // Upcoming bills have no Pay, so none is paid early by accident.
        action: asks
            ? 'Answer'
            : isUpcoming
            ? null
            : 'Pay',
        onAction: () => asks
            ? showDidYouPay(context, store, bill.id, now: _now)
            : _pay(store, d),
        onOpen: () => _openBill(bill),
        menu: _billMenu(store, colors, account, today, bill, d),
      );
      if (bill.id == _highlight && !highlightPlaced) {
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
      bool isUpcoming = false,
    }) => dues.isEmpty
        ? const []
        : [
            const SizedBox(height: Spacing.section),
            SectionHeader(title),
            const SizedBox(height: AppSpacing.headingToCard),
            AppCard.group(
              children: [for (final d in dues) row(d, isUpcoming: isUpcoming)],
            ),
          ];

    final remind = bills.any((b) => b.active && b.remindDays >= 0);
    final sections = <Widget>[
      if (!_exactAllowed && remind) ...[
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
        const SizedBox(height: Spacing.block),
      ],
      _billSummary(
        store,
        colors,
        name,
        leftCents: leftCents,
        paidCents: paidCents,
        count: open.length,
      ),
      ...section('Overdue', overdue),
      ...section('Due this month', month),
      ...section('Upcoming', upcoming, isUpcoming: true),
      if (paid.isNotEmpty)
        ..._folded(
          colors,
          key: const Key('plan-paid'),
          title: 'Paid in $name · ${paid.length}',
          open: _paidOpen,
          onToggle: () => setState(() => _paidOpen = !_paidOpen),
          rows: () => [
            for (final t in paid)
              AppListRow(
                key: ValueKey('paid-${t.id}'),
                category: store.categoryOf(ids[t.billId]!.categoryId),
                title: ids[t.billId]!.name,
                subtitle:
                    'Paid ${appDayShort(t.dateTime)} · '
                    '${store.accountName(t.effectiveAccountId)}',
                amount: moneyOrHidden(t.amount, store.hideBalance),
                onTap: () => _openBill(ids[t.billId]!),
              ),
          ],
        ),
      if (finished.isNotEmpty)
        ..._folded(
          colors,
          key: const Key('plan-finished'),
          title: 'Finished · ${finished.length}',
          open: _finishedOpen,
          onToggle: () => setState(() => _finishedOpen = !_finishedOpen),
          rows: () => [
            for (final b in finished)
              AppListRow(
                key: ValueKey('finished-${b.id}'),
                category: store.categoryOf(b.categoryId),
                title: b.name,
                subtitle: repeatLabel(b.repeat, b.every),
                amount: moneyOrHidden(
                  billEstimate(b, store.transactions),
                  store.hideBalance,
                ),
                onTap: () => _openBill(b),
              ),
          ],
        ),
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
    return sections;
  }

  /// A section that starts closed: its whole title row opens it.
  List<Widget> _folded(
    AppColors colors, {
    required Key key,
    required String title,
    required bool open,
    required VoidCallback onToggle,
    required List<Widget> Function() rows,
  }) => [
    // The taller title row takes its extra from the gaps around it.
    SizedBox(height: Spacing.section - SectionHeader.extraEach(Sizes.minTap)),
    Semantics(
      button: true,
      expanded: open,
      child: InkWell(
        key: key,
        onTap: onToggle,
        borderRadius: BorderRadius.circular(Radii.field),
        child: SectionHeader(
          title,
          minHeight: Sizes.minTap,
          trailing: Icon(
            open ? AppIcons.chevronUp : AppIcons.chevronDown,
            color: colors.textSecondary,
          ),
        ),
      ),
    ),
    if (open) AppCard.group(children: rows()),
  ];

  List<PopupItem> _billMenu(
    ExpenseStore store,
    AppColors colors,
    String account,
    DateTime today,
    Bill bill,
    BillDue d,
  ) => [
    PopupItem(
      icon: AppIcons.edit,
      label: 'Edit bill',
      onTap: () => _addBill(store, account, today, bill: bill),
    ),
    PopupItem(
      icon: AppIcons.pay,
      label: 'Pay a different amount',
      onTap: () => _payOther(d),
    ),
    PopupItem(
      icon: AppIcons.skip,
      label: 'Skip this time',
      onTap: () =>
          skipBillWithUndo(ScaffoldMessenger.of(context), store, bill, d.due),
    ),
    PopupItem(
      icon: AppIcons.delete,
      label: 'Delete',
      color: colors.expense,
      dividerBefore: true,
      onTap: () =>
          deleteBillWithUndo(ScaffoldMessenger.of(context), store, bill),
    ),
  ];

  List<Widget> _emptyBills(
    ExpenseStore store,
    AppColors colors,
    DateTime now,
    String account,
  ) {
    final entries = [
      for (final t in store.transactions)
        if (t.ledgerId == account) t,
    ];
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
          onAction: () => _addBill(store, account, now),
          padding: EdgeInsets.zero,
        ),
      ),
      if (suggestions.isNotEmpty) ...[
        const SizedBox(height: Spacing.section),
        const SectionHeader('From your entries'),
        const SizedBox(height: AppSpacing.headingToCard),
        AppCard.group(
          children: [
            for (final s in suggestions)
              _suggestion(store, s, entries, account, hidden, now),
          ],
        ),
      ],
    ];
  }

  Widget _suggestion(
    ExpenseStore store,
    RecurringSpend spend,
    List<Txn> entries,
    String account,
    bool hidden,
    DateTime now,
  ) {
    final wanted = spend.name.toLowerCase();
    Txn? latest;
    for (final t in entries) {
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
    void add() => _addBill(
      store,
      account,
      now,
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

  // ---------- goals ----------

  Future<void> _addGoal(ExpenseStore store, String account, DateTime today) =>
      showGoalSheet(context, store, ledgerId: account, today: today);

  /// The total set aside, then one card per goal of the account.
  List<Widget> _goals(
    ExpenseStore store,
    AppColors colors,
    DateTime now,
    String account,
  ) {
    final goals = store.goalsFor(account);
    if (goals.isEmpty) {
      return [
        AppCard(
          child: EmptyState(
            icon: AppIcons.goal,
            title: 'No goals yet',
            message: 'Put money aside for something you want.',
            actionLabel: 'New goal',
            onAction: () => _addGoal(store, account, now),
            padding: EdgeInsets.zero,
          ),
        ),
      ];
    }
    final hidden = store.hideBalance;
    final saved = <String, double>{};
    var savedCents = 0;
    var targetCents = 0;
    for (final g in goals) {
      final value = store.goalSavedOf(g.id);
      saved[g.id] = value;
      savedCents += moneyCents(value);
      targetCents += moneyCents(g.target);
    }
    final style = AppType.caption.copyWith(color: colors.textSecondary);
    return [
      AppCard(
        key: const Key('plan-goals-total'),
        padding: const EdgeInsets.all(Spacing.screen),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Saved across ${goals.length} '
              '${goals.length == 1 ? 'goal' : 'goals'}',
              style: style,
            ),
            const SizedBox(height: Spacing.xs),
            _figure(colors, savedCents / 100, hidden),
            const SizedBox(height: Spacing.xs),
            MoneyLabel(
              'of ${moneyOrHidden(targetCents / 100, hidden)}',
              style: style,
            ),
          ],
        ),
      ),
      const SizedBox(height: Spacing.block),
      for (var i = 0; i < goals.length; i++) ...[
        if (i > 0) const SizedBox(height: Spacing.md),
        GoalCard(
          key: ValueKey('goal-${goals[i].id}'),
          goal: goals[i],
          saved: saved[goals[i].id]!,
          monthly: store.goalMonthlyNeededOf(goals[i].id, today: now),
          today: now,
          hidden: hidden,
          onTap: () => Navigator.of(
            context,
          ).push(GoalScreen.route(goals[i].id, now: widget.now)),
        ),
      ],
    ];
  }

  // ---------- actions ----------

  /// A bill with a payment app opens it; else the Pay sheet.
  Future<void> _pay(ExpenseStore store, BillDue d) async {
    if (d.bill.payApp.isEmpty) {
      await showPaySheet(context, store, bill: d.bill, due: d.due, today: _now);
      return;
    }
    final opened = await payWithApp(
      context,
      store,
      bill: d.bill,
      due: d.due,
      now: _now,
    );
    // The app is gone: the bill's page says so and offers another.
    if (!opened && mounted) _openBill(d.bill);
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

/// An unpaid bill: tap opens its page, long press the menu. [action] names
/// the pill ("Pay" or "Answer"); null draws none.
class _BillRow extends StatefulWidget {
  const _BillRow({
    super.key,
    required this.category,
    required this.title,
    required this.subtitle,
    required this.subtitleColor,
    required this.amount,
    required this.action,
    required this.onAction,
    required this.onOpen,
    required this.menu,
  });

  final Category category;
  final String title;
  final String subtitle;
  final Color? subtitleColor;
  final String amount;
  final String? action;
  final VoidCallback onAction;
  final VoidCallback onOpen;
  final List<PopupItem> menu;

  @override
  State<_BillRow> createState() => _BillRowState();
}

class _BillRowState extends State<_BillRow> {
  final _menu = AppPopupMenuController();
  Offset? _pressed;

  @override
  Widget build(BuildContext context) {
    final action = widget.action;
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
            onTap: widget.onOpen,
            onLongPress: () => _menu.open(globalPosition: _pressed),
            trailing: action == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(left: Spacing.xs),
                    child: Semantics(
                      button: true,
                      label: '$action ${widget.title}',
                      onTap: widget.onAction,
                      excludeSemantics: true,
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: TonalPillButton(
                          key: const Key('bill-row-pay'),
                          label: action,
                          compact: true,
                          onPressed: widget.onAction,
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

/// A Plan row that is not an entry (add budget, the reminder note), on the
/// list row's metrics.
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
