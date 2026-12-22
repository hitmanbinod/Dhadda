import 'package:flutter/material.dart';

import '../calendar/period.dart';
import '../format.dart';
import '../store.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'delete.dart';
import 'form/calculator_keys.dart';
import 'form/form.dart';
import 'money_label.dart';
import 'safe_to_spend_card.dart' show planPeriod;

/// Sets or removes one account's budget for a category. Money is written only
/// on Save or the trash.
Future<void> showBudgetSheet(
  BuildContext context,
  ExpenseStore store,
  Category category, {
  required String ledgerId,
  required DateTime today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await _show(
    context,
    store,
    ledgerId: ledgerId,
    today: today,
    categoryId: category.id,
    title: '${category.name} budget',
    current: store.budgetFor(category.id, ledgerId: ledgerId),
  );
  if (result == null) return;
  if (result.remove) {
    await removeBudgetWithUndo(
      messenger,
      store,
      category,
      ledgerId: ledgerId,
    );
  } else {
    await store.setBudget(category.id, result.amount, ledgerId: ledgerId);
  }
}

/// The same sheet for an account's monthly limit.
Future<void> showMonthlyLimitSheet(
  BuildContext context,
  ExpenseStore store, {
  required String ledgerId,
  required DateTime today,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await _show(
    context,
    store,
    ledgerId: ledgerId,
    today: today,
    title: 'Monthly limit',
    current: store.monthlyLimitOf(ledgerId),
  );
  if (result == null) return;
  if (result.remove) {
    await removeMonthlyLimitWithUndo(messenger, store, ledgerId: ledgerId);
  } else {
    await store.setMonthlyLimit(result.amount, ledgerId: ledgerId);
  }
}

typedef _Result = ({double amount, bool remove});

Future<_Result?> _show(
  BuildContext context,
  ExpenseStore store, {
  required String ledgerId,
  required DateTime today,
  required String title,
  required double current,
  String? categoryId,
}) {
  // What this account spent (on the category) in one period.
  double spentIn(Period period) {
    var cents = 0;
    for (final t in store.transactions) {
      if (!t.isExpense || t.ledgerId != ledgerId) continue;
      if (categoryId != null && t.categoryId != categoryId) continue;
      if (period.contains(t.dateTime)) cents += moneyCents(t.amount);
    }
    return cents / 100;
  }

  final now = planPeriod(today);
  final start = now.start;
  final before = planPeriod(DateTime(start.year, start.month, start.day - 1));
  final hidden = store.hideBalance;
  return showModalBottomSheet<_Result>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => _BudgetSheet(
      title: title,
      current: current,
      symbol: store.currencySymbol,
      caption:
          'Spent ${moneyOrHidden(spentIn(now), hidden)} this month · '
          'last month ${moneyOrHidden(spentIn(before), hidden)}',
    ),
  );
}

class _BudgetSheet extends StatefulWidget {
  const _BudgetSheet({
    required this.title,
    required this.current,
    required this.symbol,
    required this.caption,
  });

  final String title;

  /// 0 when there is none yet: the box starts empty and there is no trash.
  final double current;
  final String symbol;
  final String caption;

  @override
  State<_BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends State<_BudgetSheet> {
  final _calculator = CalculatorHost();
  late final _amount = TextEditingController(
    text: widget.current > 0 ? amountInputText(widget.current) : '',
  );

  @override
  void dispose() {
    _amount.dispose();
    _calculator.dispose();
    super.dispose();
  }

  /// Left as it opened, the stored value is kept exactly.
  double? get _value =>
      widget.current > 0 && _amount.text == amountInputText(widget.current)
      ? widget.current
      : readAmount(_amount.text);

  void _save() {
    final value = _value;
    if (value == null) return;
    Navigator.of(context).pop((amount: value, remove: false));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return CalculatorScope(
      host: _calculator,
      child: FormSheetShell(
        title: widget.title,
        onDelete: widget.current > 0
            ? () => Navigator.of(context).pop((amount: 0.0, remove: true))
            : null,
        footer: CalculatorFooter(
          host: _calculator,
          child: FormSheetFooter(
            cta: 'Save',
            enabled: _value != null,
            onSave: _save,
            saveKey: const Key('budget-save'),
          ),
        ),
        children: [
          AmountField(
            controller: _amount,
            symbol: widget.symbol,
            autofocus: widget.current <= 0,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Spacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            child: MoneyLabel(
              widget.caption,
              style: AppType.caption.copyWith(color: colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
