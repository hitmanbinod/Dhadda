import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_dates.dart';
import '../calendar/period.dart' show daysBetween;
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../sync/bill_pay.dart';
import '../sync/pay_apps.dart';
import '../theme/app_icons.dart';
import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/bill_labels.dart';
import '../widgets/bill_pay_sheets.dart';
import '../widgets/bill_sheet.dart';
import '../widgets/category_tile.dart';
import '../widgets/delete.dart';
import '../widgets/money_label.dart';
import '../widgets/page.dart' show kPageMaxWidth;
import '../widgets/page_top_bar.dart';
import '../widgets/safe_to_spend_card.dart' show planPeriod;
import '../widgets/section_header.dart';
import '../widgets/swipe_to_delete.dart';
import '../widgets/top_bar_action.dart';

/// The big action of the bill's head card.
const double _kPrimaryHeight = 52;

/// One bill: what is due, how to pay it, its numbers and its history.
class BillScreen extends StatefulWidget {
  const BillScreen({super.key, required this.billId, this.now});

  final String billId;

  /// Tests pin the day.
  final DateTime Function()? now;

  static Route<void> route(String billId, {DateTime Function()? now}) =>
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'bill'),
        builder: (_) => BillScreen(billId: billId, now: now),
      );

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();

  /// The package [_appName] was looked up for.
  String? _checkedFor;
  String? _appName;
  bool _appChecked = false;
  bool _leaving = false;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BillPay.instance.addListener(_changed);
    BillPay.instance.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    BillPay.instance.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The app may have been installed or removed meanwhile.
    final package = _checkedFor;
    if (state == AppLifecycleState.resumed && package != null) {
      _checkApp(package);
    }
  }

  Future<void> _checkApp(String package) async {
    _checkedFor = package;
    final name = await PayApps.label(package);
    if (!mounted || _checkedFor != package) return;
    setState(() {
      _appName = name;
      _appChecked = true;
    });
  }

  /// The bill is gone (deleted here or by a sync): so is its page.
  void _leave() {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route == null) return;
      if (route.isCurrent) {
        route.navigator?.pop();
      } else {
        route.navigator?.removeRoute(route);
      }
    });
  }

  Future<void> _payWithApp(Bill bill, DateTime due) async {
    final opened = await payWithApp(
      context,
      context.read<ExpenseStore>(),
      bill: bill,
      due: due,
      now: _now,
    );
    if (!opened && mounted) await _checkApp(bill.payApp);
  }

  /// Saves the chosen app on the bill; [due] opens it straight away.
  Future<void> _chooseApp(Bill bill, {DateTime? due}) async {
    final store = context.read<ExpenseStore>();
    final messenger = ScaffoldMessenger.of(context);
    final package = await choosePayApp(context, bill);
    if (package == null || !mounted) return;
    final stored = billById(store, bill.id);
    if (stored == null) return;
    final next = stored.copyWith(payApp: package);
    if (!await store.updateBill(next)) {
      AppSnackBar.showOn(messenger, "Couldn't save the app. Try again.");
      return;
    }
    if (due == null || package.isEmpty || !mounted) return;
    await _payWithApp(next, due);
  }

  Future<void> _copy(BillDetail d) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: d.value));
    AppSnackBar.showOn(
      messenger,
      'Copied ${detailName(d)}',
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _removeSkip(Bill bill, DateTime due) async {
    final store = context.read<ExpenseStore>();
    final messenger = ScaffoldMessenger.of(context);
    await store.unskipBill(bill.id, due);
    AppSnackBar.undo(
      messenger,
      'Skip removed',
      onUndo: () => store.skipBill(bill.id, due),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<ExpenseStore>();
    final colors = AppColors.of(context);
    final bill = billById(store, widget.billId);
    if (bill == null) {
      _leave();
      return Scaffold(backgroundColor: colors.background);
    }
    if (bill.payApp != _checkedFor) {
      _appChecked = false;
      _appName = null;
      _checkApp(bill.payApp);
    }
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final due = nextOpenDue(bill, store.transactions, today: today);
    final pending = BillPay.instance.pendingFor(store, bill.id);
    final history = store.billHistoryOf(bill.id);
    final missing = bill.payApp.isNotEmpty && _appChecked && _appName == null;
    final width = MediaQuery.sizeOf(context).width;
    final hPad = math.max(Spacing.screen, (width - kPageMaxWidth) / 2);

    Widget heading(String title) => Padding(
      padding: const EdgeInsets.only(
        top: Spacing.section,
        bottom: AppSpacing.headingToCard,
      ),
      child: SectionHeader(title),
    );

    return Scaffold(
      backgroundColor: colors.background,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageTopBar(
            title: bill.name,
            scrollController: _scroll,
            actions: [
              TopBarAction(
                key: const Key('bill-edit'),
                icon: AppIcons.edit,
                tooltip: 'Edit bill',
                onPressed: () =>
                    showBillSheet(context, store, bill: bill, today: now),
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
                MediaQuery.paddingOf(context).bottom + Spacing.section * 3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (pending != null) ...[
                    _question(store, colors, bill, pending),
                    const SizedBox(height: Spacing.block),
                  ],
                  if (missing) ...[
                    _missingNotice(colors, bill),
                    const SizedBox(height: Spacing.block),
                  ],
                  _head(store, colors, bill, due, today, missing),
                  if (bill.details.isNotEmpty) ...[
                    heading('Customer details'),
                    AppCard.group(
                      children: [
                        for (var i = 0; i < bill.details.length; i++)
                          _detailRow(colors, bill.details[i], i),
                      ],
                    ),
                  ],
                  const SizedBox(height: Spacing.block),
                  _facts(store, colors, bill, due),
                  if (history.isNotEmpty) ...[
                    heading('History'),
                    AppCard.group(
                      children: [
                        for (final e in history)
                          _historyRow(store, colors, bill, e),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "Did you pay?", until it is answered.
  Widget _question(
    ExpenseStore store,
    AppColors colors,
    Bill bill,
    BillPending pending,
  ) {
    final app = PayApps.knownName(pending.payApp);
    final at = pending.lastTap;
    final opened =
        'Opened ${app.isEmpty ? 'the payment app' : app} · '
        '${appDayShort(at)}, ${TimeOfDay.fromDateTime(at).format(context)}';
    return AppCard(
      key: const Key('bill-question'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Did you pay ${bill.name}?',
            style: AppType.body.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          Text(
            opened,
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: Spacing.sm,
            children: [
              _textAction(
                const Key('bill-didnt-pay'),
                "Didn't pay",
                () => BillPay.instance.clear(bill.id),
              ),
              _textAction(
                const Key('bill-answer'),
                'Answer',
                () => showDidYouPay(context, store, bill.id, now: _now),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _missingNotice(AppColors colors, Bill bill) {
    final name = PayApps.knownName(bill.payApp);
    return AppCard(
      key: const Key('bill-missing-app'),
      child: Row(
        children: [
          Icon(AppIcons.warning, color: colors.warn),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Text(
              '${name.isEmpty ? 'The payment app' : name} is not on this '
              'phone any more.',
              style: AppType.body.copyWith(
                fontSize: 14,
                color: colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textAction(Key key, String label, VoidCallback onPressed) =>
      TextButton(
        key: key,
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: AppColors.of(context).accent,
          minimumSize: const Size(Sizes.minTap, Sizes.minTap),
          textStyle: AppType.body.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text(label),
      );

  Widget _head(
    ExpenseStore store,
    AppColors colors,
    Bill bill,
    DateTime? due,
    DateTime today,
    bool missing,
  ) {
    final hidden = store.hideBalance;
    final estimate = billEstimate(bill, store.transactions);
    final amount = moneyOrHidden(estimate, hidden);
    final overdue = due != null && due.isBefore(today);
    final String when;
    if (due == null) {
      when = 'Finished · nothing left to pay';
    } else {
      final days = daysBetween(today, due);
      var line = days < 2
          ? '${billDueIn(today, due)} · ${billDay(today, due)}'
          : '${bill.varies ? 'Due' : 'Next due'} ${billDay(today, due)} · '
                'in $days days';
      if (bill.varies) {
        for (final e in store.billHistoryOf(bill.id)) {
          final paid = e.payment;
          if (paid == null) continue;
          line += ' · last paid ${moneyOrHidden(paid.amount, hidden)}';
          break;
        }
      }
      when = line;
    }

    final tile = switch (bill.kind) {
      'electricity' => _kindTile(AppIcons.electricity, colors.warn),
      'water' => _kindTile(AppIcons.water, colors.accent),
      _ => CategoryTile(category: store.categoryOf(bill.categoryId)),
    };

    final actions = <Widget>[];
    if (due != null) {
      final hasApp = bill.payApp.isNotEmpty;
      final name = _appName ?? PayApps.knownName(bill.payApp);
      final String primary;
      final VoidCallback onPrimary;
      if (missing) {
        primary = 'Choose a payment app';
        onPrimary = () => _chooseApp(bill);
      } else if (hasApp) {
        primary = 'Pay with ${name.isEmpty ? 'app' : name}';
        onPrimary = () => _payWithApp(bill, due);
      } else {
        primary = due.isBefore(planPeriod(today).end) ? 'Pay' : 'Pay early';
        onPrimary = () =>
            showPaySheet(context, store, bill: bill, due: due, today: _now);
      }
      final secondary = <Widget>[
        if (hasApp && !missing)
          _textAction(
            const Key('bill-change-app'),
            'Change app',
            () => _chooseApp(bill),
          ),
        if (hasApp)
          _textAction(
            const Key('bill-mark-paid'),
            'Mark paid',
            () =>
                showPaySheet(context, store, bill: bill, due: due, today: _now),
          ),
        if (!hasApp && (bill.details.isNotEmpty || bill.kind.isNotEmpty))
          _textAction(
            const Key('bill-pay-with-app'),
            'Pay with app',
            () => _chooseApp(bill, due: due),
          ),
        _textAction(
          const Key('bill-skip'),
          'Skip this time',
          () =>
              skipBillWithUndo(ScaffoldMessenger.of(context), store, bill, due),
        ),
      ];
      actions.addAll([
        const SizedBox(height: Spacing.lg),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            key: const Key('bill-pay'),
            onPressed: onPrimary,
            style: FilledButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: colors.onAccent,
              minimumSize: const Size(Sizes.minTap, _kPrimaryHeight),
              shape: const StadiumBorder(),
            ),
            child: Text(primary, textAlign: TextAlign.center),
          ),
        ),
        const SizedBox(height: Spacing.xs),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: Spacing.lg,
          children: secondary,
        ),
      ]);
    }

    return AppCard(
      padding: const EdgeInsets.all(Spacing.screen),
      child: Column(
        children: [
          tile,
          const SizedBox(height: Spacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: MoneyLabel(
              bill.varies && !hidden ? 'about $amount' : amount,
              maxLines: 1,
              style: AppType.largeTitle.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: AppType.tabular,
                color: colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: Spacing.xs),
          MoneyLabel(
            when,
            textAlign: TextAlign.center,
            style: AppType.caption.copyWith(
              color: overdue ? colors.expense : colors.textSecondary,
            ),
          ),
          ...actions,
        ],
      ),
    );
  }

  Widget _kindTile(IconData icon, Color tint) => AppIconTile(
    style: AppIconTiles.medium,
    tint: tint,
    alwaysFilled: true,
    child: AppIcon(icon, size: AppIconSize.row, color: tint),
  );

  Widget _detailRow(AppColors colors, BillDetail d, int index) {
    final label = d.label.isEmpty ? 'Detail' : d.label;
    return Semantics(
      button: true,
      label: 'Copy $label, ${d.value}',
      excludeSemantics: true,
      onTap: () => _copy(d),
      child: InkWell(
        key: Key('bill-copy-$index'),
        onTap: () => _copy(d),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.minTap),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.lg,
              vertical: Spacing.sm,
            ),
            child: Row(
              children: [
                // The label takes what it needs, up to 40%; the value the rest.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                  ),
                  child: Text(
                    label,
                    style: AppType.body.copyWith(
                      fontSize: 15,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    d.value,
                    textAlign: TextAlign.right,
                    style: AppType.body.copyWith(
                      fontSize: 15,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Icon(AppIcons.copy, size: 20, color: colors.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _facts(
    ExpenseStore store,
    AppColors colors,
    Bill bill,
    DateTime? due,
  ) {
    final time = TimeOfDay(
      hour: bill.remindMinute ~/ 60,
      minute: bill.remindMinute % 60,
    ).format(context);
    final remind = bill.remindDays < 0
        ? 'Off'
        : '${kBillRemindLabels[bill.remindDays] ?? '${bill.remindDays} days before'}'
              ', $time';
    final rows = [
      ('Repeats', billRepeatFact(bill, due)),
      ('Reminder', remind),
      (
        'Paid from',
        '${store.accountName(bill.effectiveAccountId)} · '
            '${store.ledgerOf(bill.ledgerId).name}',
      ),
      ('Category', store.categoryOf(bill.categoryId).name),
      ('Ends', billEndsLabel(bill.endDate, bill.endCount)),
      if (bill.note.isNotEmpty) ('Note', bill.note),
    ];
    return AppCard.group(
      key: const Key('bill-facts'),
      children: [
        for (final (label, value) in rows)
          MergeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: Sizes.minTap),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.lg,
                  vertical: Spacing.md,
                ),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: AppType.body.copyWith(
                        fontSize: 15,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.right,
                        style: AppType.body.copyWith(
                          fontSize: 15,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// A paid or skipped cycle. Swiping it away reopens the cycle, with Undo.
  Widget _historyRow(
    ExpenseStore store,
    AppColors colors,
    Bill bill,
    BillHistoryEntry entry,
  ) {
    final paid = entry.payment;
    final tint = paid == null ? colors.textSecondary : colors.income;
    return SwipeToDelete(
      key: ValueKey('history-${paid?.id ?? isoDay(entry.due)}'),
      onDelete: () => paid == null
          ? _removeSkip(bill, entry.due)
          : deleteWithUndo(context, store, paid),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        child: MergeSemantics(
          child: Row(
            children: [
              AppIconTile(
                style: AppIconTiles.medium,
                tint: tint,
                alwaysFilled: true,
                child: AppIcon(
                  paid == null ? AppIcons.skip : AppIcons.check,
                  size: AppIconSize.row,
                  color: tint,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      billCycleLabel(bill, entry.due),
                      style: AppType.body.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    Text(
                      paid == null
                          ? 'Skipped'
                          : 'Paid ${appDayShort(paid.dateTime)} · '
                                '${store.accountName(paid.effectiveAccountId)}',
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Spacing.md),
              // Capped as the list row's amount; large figures shrink.
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: DesignTokens.listAmountMax,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: MoneyLabel(
                    paid == null
                        ? '—'
                        : moneyOrHidden(paid.amount, store.hideBalance),
                    maxLines: 1,
                    style: AppType.amount.copyWith(color: colors.textPrimary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
