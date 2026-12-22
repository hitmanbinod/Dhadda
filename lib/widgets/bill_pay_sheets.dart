// Paying a bill: the Pay sheet, opening its payment app, "Did you pay?" and the
// one place a payment is written. Money is only written by a tap on Pay or
// Mark paid.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_dates.dart';
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../sync/bill_pay.dart';
import '../sync/pay_apps.dart';
import '../sync/sms.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'app_icon.dart';
import 'app_snack_bar.dart';
import 'bill_labels.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'form/sheet_pick_row.dart';
import 'payment_tiles.dart';
import 'popup_menu.dart';

/// What a payment sheet asks to be recorded.
typedef _Payment = ({double amount, DateTime date, String accountId});

Future<T?> _sheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (_) => child,
    );

/// Records the payment of the cycle due [due] and offers Undo. False when
/// nothing was written; the message says why and a waiting question stays.
///
/// [text] is the payment text the amount came from; it is then never imported
/// again.
Future<bool> recordBillPayment(
  ScaffoldMessengerState messenger,
  ExpenseStore store, {
  required Bill bill,
  required DateTime due,
  required double amount,
  required DateTime date,
  required String accountId,
  SmsCandidate? text,
}) async {
  final pay = BillPay.instance;
  await pay.load();
  final pending = pay.markerOf(bill.id);
  final waiting = pending == null ? null : parseIsoDay(pending.due);
  final sameCycle =
      waiting != null && billCycleKey(bill, waiting) == billCycleKey(bill, due);
  var smsId = text?.id;
  if (smsId == null && sameCycle) {
    // Paid from the Pay sheet while the question waited: a text of this very
    // amount is this payment, and must not be imported as a second one.
    final found = await pay.findText(store, bill, pending!);
    if (found != null && sameMoney(found.amount, amount)) smsId = found.id;
  }
  final txnId = await store.payBill(
    bill.id,
    due,
    amount: amount,
    date: date,
    accountId: accountId,
  );
  if (txnId == null) {
    final stored = billById(store, bill.id);
    if (stored == null) {
      AppSnackBar.showOn(
        messenger,
        '${bill.name} is no longer in your bills. Nothing was recorded.',
      );
    } else if (isBillPaid(stored, due, store.transactions)) {
      if (sameCycle) await pay.clear(bill.id);
      AppSnackBar.showOn(messenger, '${bill.name} is already marked paid.');
    } else {
      AppSnackBar.showOn(messenger, "Couldn't save the payment. Try again.");
    }
    return false;
  }
  if (smsId != null) await SmsReader.markImported([smsId]);
  if (sameCycle) await pay.clear(bill.id);
  Haptics.confirm();
  AppSnackBar.undo(
    messenger,
    '${bill.name} paid',
    icon: AppIcons.check,
    onUndo: () async {
      await store.deleteTransaction(txnId);
      if (smsId != null) await SmsReader.unmarkImported([smsId]);
      // The question comes back with the bill's due.
      if (sameCycle) await pay.put(pending!.copyWith(asked: true));
    },
  );
  return true;
}

/// Nothing is owed for the cycle due [due] after all.
Future<void> skipBillWithUndo(
  ScaffoldMessengerState messenger,
  ExpenseStore store,
  Bill bill,
  DateTime due,
) async {
  await store.skipBill(bill.id, due);
  AppSnackBar.undo(
    messenger,
    '${bill.name} skipped',
    icon: AppIcons.skip,
    onUndo: () => store.unskipBill(bill.id, due),
  );
}

/// [picked] day with the time of [now], so a backdated entry keeps its order.
DateTime _onDay(DateTime picked, DateTime now) =>
    DateTime(picked.year, picked.month, picked.day, now.hour, now.minute);

Future<DateTime?> _pickPaidOn(
  BuildContext context,
  DateTime current,
  DateTime today,
) {
  var first = DateTime(2020);
  if (current.isBefore(first)) first = current;
  return showAppDatePicker(
    context: context,
    initialDate: current,
    firstDate: first,
    lastDate: current.isAfter(today) ? current : today,
    helpText: 'Paid on',
  );
}

String _usableAccount(ExpenseStore store, String wanted) {
  final accounts = store.activeAccounts;
  if (accounts.isEmpty || accounts.any((a) => a.id == wanted)) return wanted;
  return accounts.first.id;
}

/// Amount, date and payment method for the cycle of [bill] due [due].
Future<void> showPaySheet(
  BuildContext context,
  ExpenseStore store, {
  required Bill bill,
  required DateTime due,
  required DateTime today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await _sheet<_Payment>(
    context,
    _PaySheet(store: store, bill: bill, due: due, today: today),
  );
  if (result == null) return;
  await recordBillPayment(
    messenger,
    store,
    bill: bill,
    due: due,
    amount: result.amount,
    date: result.date,
    accountId: result.accountId,
  );
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({
    required this.store,
    required this.bill,
    required this.due,
    required this.today,
  });

  final ExpenseStore store;
  final Bill bill;
  final DateTime due;
  final DateTime today;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  final _calculator = CalculatorHost();

  // A varying bill starts empty: last month's figure is never saved unread.
  late final _amount = TextEditingController(
    text: widget.bill.varies ? '' : amountInputText(widget.bill.amount),
  );
  late DateTime _date = widget.today;
  late String _accountId = _usableAccount(
    widget.store,
    widget.bill.effectiveAccountId,
  );

  @override
  void dispose() {
    _amount.dispose();
    _calculator.dispose();
    super.dispose();
  }

  double? get _value {
    final amount = widget.bill.amount;
    if (!widget.bill.varies && _amount.text == amountInputText(amount)) {
      return amount;
    }
    return readAmount(_amount.text);
  }

  void _pay() {
    final value = _value;
    if (value == null) return;
    Navigator.of(context)
        .pop((amount: value, date: _date, accountId: _accountId));
  }

  Future<void> _pickDate() async {
    final picked = await _pickPaidOn(context, _date, widget.today);
    if (picked != null && mounted) {
      setState(() => _date = _onDay(picked, widget.today));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final today = DateTime(
      widget.today.year,
      widget.today.month,
      widget.today.day,
    );
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: 'Pay ${widget.bill.name}',
        footer: CalculatorFooter(
          host: _calculator,
          child: FormSheetFooter(
            cta: 'Pay',
            enabled: _value != null,
            onSave: _pay,
            saveKey: const Key('pay-save'),
          ),
        ),
        children: [
          AmountField(
            controller: _amount,
            symbol: widget.store.currencySymbol,
            autofocus: widget.bill.varies,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Spacing.md),
          SheetPickRow(
            key: const Key('pay-date'),
            label: 'Paid on',
            value: appDayShort(_date),
            icon: AppIcons.calendar,
            onTap: _pickDate,
          ),
          const SizedBox(height: Spacing.md),
          PaymentTiles(
            accounts: widget.store.activeAccounts,
            selectedId: _accountId,
            keyPrefix: 'pay-account-',
            onSelected: (a) => setState(() => _accountId = a.id),
          ),
          if (widget.due.isAfter(today)) ...[
            const SizedBox(height: Spacing.md),
            Text(
              'This pays the ${billDay(today, widget.due)} bill early.',
              key: const Key('pay-early'),
              style: AppType.caption.copyWith(color: colors.warn),
            ),
          ],
        ],
      ),
    );
  }
}

/// The bills being opened right now, so a double tap opens one app once.
final Set<String> _opening = {};

/// Copies the bill's number, keeps its details in a quiet notification and
/// opens its payment app. False when that app is not on the phone (the caller
/// says so); nothing else then happens.
Future<bool> payWithApp(
  BuildContext context,
  ExpenseStore store, {
  required Bill bill,
  required DateTime due,
  required DateTime now,
}) async {
  if (!_opening.add(bill.id)) return true;
  try {
    final messenger = ScaffoldMessenger.of(context);
    final name = await PayApps.label(bill.payApp);
    if (name == null) return false;
    final copy = primaryDetail(bill.details);
    if (copy != null) {
      try {
        await Clipboard.setData(ClipboardData(text: copy.value));
      } catch (_) {}
    }
    final pay = BillPay.instance;
    await pay.load();
    final before = pay.markerOf(bill.id);
    // Remembered before the app opens: Android may kill Dhadda meanwhile.
    await pay.mark(bill.id, due, now, bill.payApp);
    if (bill.details.isNotEmpty) {
      await PayApps.showDetails(
        billId: bill.id,
        billName: bill.name,
        details: bill.details,
      );
    }
    if (await PayApps.open(bill.payApp)) return true;
    await pay.clear(bill.id);
    if (before != null) await pay.put(before);
    AppSnackBar.showOn(messenger, "Couldn't open $name.");
    return true;
  } finally {
    _opening.remove(bill.id);
  }
}

const _kOtherApp = 'other';

/// eSewa and Khalti when installed, then any app. Returns the package, ''
/// for none, or null when dismissed.
Future<String?> choosePayApp(BuildContext context, Bill bill) async {
  final wallets = [
    for (final package in const [PayApps.esewa, PayApps.khalti])
      if (await PayApps.label(package) != null) package,
  ];
  if (!context.mounted) return null;
  PopupItem item(
    BuildContext context,
    String value,
    String label,
    IconData? icon,
  ) => PopupItem(
    icon: icon,
    label: label,
    selected: value == bill.payApp,
    itemKey: ValueKey('pay-app-$value'),
    onTap: () => Navigator.of(context).pop(value),
  );
  final picked = await showPopupChoice<String>(
    context: context,
    title: 'Pay with',
    caption:
        'Saved for this bill. Another app lists every app on your phone, '
        'for bank apps.',
    items: [
      for (final w in wallets)
        item(context, w, PayApps.knownName(w), AppIcons.walletApp),
      item(context, _kOtherApp, 'Another app…', AppIcons.otherApps),
      if (bill.payApp.isNotEmpty)
        item(context, '', "Don't use an app", AppIcons.close),
    ],
  );
  if (picked != _kOtherApp || !context.mounted) return picked;
  final apps = await PayApps.installed();
  if (!context.mounted) return null;
  if (apps.isEmpty) {
    AppSnackBar.show(context, "Couldn't list your apps.");
    return null;
  }
  return showPopupChoice<String>(
    context: context,
    title: 'Choose an app',
    items: [for (final a in apps) item(context, a.package, a.label, null)],
  );
}

/// Where the question is on screen, so a resume never stacks a second one.
BuildContext? _asking;

/// Asks whether [billId] was paid: first with the payment text when there is
/// one, else with an empty amount. Dismissing keeps the question.
Future<void> showDidYouPay(
  BuildContext context,
  ExpenseStore store,
  String billId, {
  required DateTime now,
}) async {
  if (_asking?.mounted ?? false) return;
  _asking = context;
  try {
    final messenger = ScaffoldMessenger.of(context);
    final pay = BillPay.instance;
    await pay.load();
    var pending = pay.pendingFor(store, billId);
    final bill = billById(store, billId);
    if (pending == null || bill == null) return;
    await pay.put(pending.copyWith(asked: true));
    final due = parseIsoDay(pending.due)!;
    final text = await pay.findText(store, bill, pending);
    if (!context.mounted) return;
    if (text != null) {
      final answer = await _sheet<({bool mine, String accountId})>(
        context,
        _FoundSheet(store: store, bill: bill, text: text, now: now),
      );
      if (answer == null) return;
      if (answer.mine) {
        await recordBillPayment(
          messenger,
          store,
          bill: bill,
          due: due,
          amount: text.amount,
          date: text.date,
          accountId: answer.accountId,
          text: text,
        );
        return;
      }
      pending = pay.pendingFor(store, billId);
      if (pending == null) return;
      await pay.put(pending.copyWith(rejected: {...pending.rejected, text.id}));
      if (!context.mounted) return;
    }
    final paid = await _sheet<_Payment>(
      context,
      _AskSheet(store: store, bill: bill, pending: pending, now: now),
    );
    // "Not yet", or swiped away: the question stays on the bill.
    if (paid == null) return;
    await recordBillPayment(
      messenger,
      store,
      bill: bill,
      due: due,
      amount: paid.amount,
      date: paid.date,
      accountId: paid.accountId,
    );
  } finally {
    _asking = null;
  }
}

Future<String?> _choosePayment(
  BuildContext context,
  ExpenseStore store,
  String current,
) => showPopupChoice<String>(
  context: context,
  title: 'Paid from',
  items: [
    for (final a in store.activeAccounts)
      PopupItem(
        icon: renderPaymentIcon(a.type),
        label: a.name,
        selected: a.id == current,
        onTap: () => Navigator.of(context).pop(a.id),
      ),
  ],
);

Widget _paidFrom(
  BuildContext context,
  ExpenseStore store,
  String accountId,
  ValueChanged<String> onPicked,
) => SheetPickRow(
  key: const Key('ask-payment'),
  label: 'Paid from',
  value: store.accountName(accountId),
  icon: AppIcons.chevronDown,
  onTap: () => _choosePayment(context, store, accountId).then((picked) {
    if (picked != null) onPicked(picked);
  }),
);

/// "`<Bill>` paid?": the amount and time of the payment text.
class _FoundSheet extends StatefulWidget {
  const _FoundSheet({
    required this.store,
    required this.bill,
    required this.text,
    required this.now,
  });

  final ExpenseStore store;
  final Bill bill;
  final SmsCandidate text;
  final DateTime now;

  @override
  State<_FoundSheet> createState() => _FoundSheetState();
}

class _FoundSheetState extends State<_FoundSheet> {
  late String _accountId = widget.store.accountIdForModeOrDefault(
    widget.text.mode,
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final at = widget.text.date;
    final time = TimeOfDay.fromDateTime(at).format(context);
    final when = DateUtils.isSameDay(at, widget.now)
        ? time
        : '${appDayShort(at)}, $time';
    return FormSheetShell(
      title: '${widget.bill.name} paid?',
      footer: FormSheetFooter(
        cta: 'Mark paid',
        enabled: true,
        onSave: () =>
            Navigator.of(context).pop((mine: true, accountId: _accountId)),
        saveKey: const Key('ask-save'),
        leftAction: (
          key: const Key('ask-not-this'),
          label: 'Not this one',
          onPressed: () =>
              Navigator.of(context).pop((mine: false, accountId: _accountId)),
        ),
      ),
      children: [
        AppCard(
          child: Row(
            children: [
              AppIconTile(
                style: AppIconTiles.medium,
                tint: colors.income,
                alwaysFilled: true,
                child: AppIcon(
                  AppIcons.sms,
                  size: AppIconSize.row,
                  color: colors.income,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      // Shown even with amounts hidden: it is what is being
                      // confirmed.
                      money(widget.text.amount),
                      key: const Key('ask-found-amount'),
                      style: AppType.title.copyWith(
                        color: colors.textPrimary,
                        fontFeatures: AppType.tabular,
                      ),
                    ),
                    Text(
                      'From a payment text · $when',
                      style: AppType.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        _paidFrom(context, widget.store, _accountId, (id) {
          if (mounted) setState(() => _accountId = id);
        }),
      ],
    );
  }
}

/// "Did you pay `<Bill>`?"
class _AskSheet extends StatefulWidget {
  const _AskSheet({
    required this.store,
    required this.bill,
    required this.pending,
    required this.now,
  });

  final ExpenseStore store;
  final Bill bill;
  final BillPending pending;
  final DateTime now;

  @override
  State<_AskSheet> createState() => _AskSheetState();
}

class _AskSheetState extends State<_AskSheet> {
  final _calculator = CalculatorHost();
  late final _amount = TextEditingController(
    text: widget.bill.varies ? '' : amountInputText(widget.bill.amount),
  );

  /// The day the app was opened: the answer may come the next morning.
  late DateTime _date = widget.pending.lastTap;
  late String _accountId = widget.store.accountIdForModeOrDefault(
    PayApps.isWallet(widget.pending.payApp) ? 'ewallet' : 'bank',
  );

  @override
  void dispose() {
    _amount.dispose();
    _calculator.dispose();
    super.dispose();
  }

  double? get _value {
    final amount = widget.bill.amount;
    if (!widget.bill.varies && _amount.text == amountInputText(amount)) {
      return amount;
    }
    return readAmount(_amount.text);
  }

  void _save() {
    final value = _value;
    if (value == null) return;
    Navigator.of(context)
        .pop((amount: value, date: _date, accountId: _accountId));
  }

  Future<void> _pickDate() async {
    final picked = await _pickPaidOn(context, _date, widget.now);
    if (picked != null && mounted) {
      setState(() => _date = _onDay(picked, _date));
    }
  }

  @override
  Widget build(BuildContext context) => CalculatorScope(
    host: _calculator,
    child: FormSheetShell(
      title: 'Did you pay ${widget.bill.name}?',
      footer: CalculatorFooter(
        host: _calculator,
        child: FormSheetFooter(
          cta: 'Mark paid',
          enabled: _value != null,
          onSave: _save,
          saveKey: const Key('ask-save'),
          leftAction: (
            key: const Key('ask-not-yet'),
            label: 'Not yet',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ),
      children: [
        AmountField(
          controller: _amount,
          symbol: widget.store.currencySymbol,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Spacing.md),
        SheetPickRow(
          key: const Key('ask-date'),
          label: 'Paid on',
          value: appDayShort(_date),
          icon: AppIcons.calendar,
          onTap: _pickDate,
        ),
        const SizedBox(height: Spacing.md),
        _paidFrom(context, widget.store, _accountId, (id) {
          if (mounted) setState(() => _accountId = id);
        }),
      ],
    ),
  );
}
