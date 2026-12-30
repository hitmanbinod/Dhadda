import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/typography.dart';
import 'money_label.dart';

/// A money amount with tabular figures and income in green; spending is plain.
/// Uses the app's currency helper, so the symbol always follows the
/// user's selected currency.
class AmountText extends StatelessWidget {
  final double value;
  final String type;
  final bool signed;
  final bool colored;
  final TextStyle? style;
  final String? symbol;
  final TextAlign? textAlign;

  /// Draws the masked placeholder while the hide-amounts eye is on. The sign
  /// and colour stay.
  final bool hidden;

  const AmountText(
    this.value, {
    super.key,
    this.type = 'expense',
    this.signed = true,
    this.colored = true,
    this.style,
    this.symbol,
    this.textAlign,
    this.hidden = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final income = type == 'income';
    final sign = signed ? (income ? '+' : '\u2212') : '';
    final base = style ?? AppType.amount;
    final color = colored
        ? (income ? colors.moneyIn : colors.textPrimary)
        : (base.color ?? colors.textPrimary);

    return MoneyLabel(
      '$sign${moneyOrHidden(value, hidden, symbol)}',
      textAlign: textAlign,
      maxLines: 1,
      softWrap: false,
      style: base.copyWith(color: color, fontFeatures: AppType.tabular),
    );
  }
}
