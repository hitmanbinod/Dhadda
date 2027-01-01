// Paying a bill: the Pay sheet and skipping a cycle. Money is only written by a
// tap on Pay.
import 'package:flutter/material.dart';

import '../app_dates.dart';
import '../format.dart';
import '../plan_math.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_snack_bar.dart';
import 'bill_labels.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'form/sheet_pick_row.dart';
import 'payment_bar.dart';

/// What the Pay sheet asks to be recorded.
typedef _Payment = ({double amount, DateTime date, String accountId});

/// Records the payment of the cycle due [due] and offers Undo, which also puts
/// the bill's amount back. When nothing was written the message says why.
Future<void> _recordBillPayment(
  ScaffoldMessengerState messenger,
  ExpenseStore store, {
  required Bill bill,
  required DateTime due,
  required _Payment payment,
}) async {
  // Read before paying, which may change it.
  final previous = store.billById(bill.id)?.amount;
  final txnId = await store.payBill(
    bill.id,
    due,
    amount: payment.amount,
    date: payment.date,
    accountId: payment.accountId,
  );
  if (txnId == null) {
    final stored = store.billById(bill.id);
    AppSnackBar.showOn(
      messenger,
      stored == null
          ? '${bill.name} is no longer in your bills. Nothing was recorded.'
          : isBillPaid(stored, due, store.transactions)
          ? '${bill.name} is already marked paid.'
          : "Couldn't save the payment. Try again.",
    );
    return;
  }
  Haptics.confirm();
  AppSnackBar.undo(
    messenger,
    '${bill.name} paid',
    icon: AppIcons.check,
    onUndo: () async {
      if (!await store.deleteTransaction(txnId)) return;
      final stored = store.billById(bill.id);
      // An amount edited since the payment stays as edited.
      if (previous == null ||
          stored == null ||
          sameMoney(previous, payment.amount) ||
          !sameMoney(stored.amount, payment.amount)) {
        return;
      }
      await store.updateBill(stored.copyWith(amount: previous));
    },
  );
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
  final result = await showModalBottomSheet<_Payment>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => _PaySheet(store: store, bill: bill, due: due, today: today),
  );
  if (result == null) return;
  await _recordBillPayment(
    messenger,
    store,
    bill: bill,
    due: due,
    payment: result,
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

  late final _amount = TextEditingController(
    text: amountInputText(widget.bill.amount),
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
    if (_amount.text == amountInputText(amount)) {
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
          PaymentBar(
            accounts: widget.store.activeAccounts,
            selectedId: _accountId,
            keyPrefix: 'pay-account-',
            onSheet: true,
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
