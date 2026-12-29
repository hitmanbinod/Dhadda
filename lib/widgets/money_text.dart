import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/typography.dart';
import 'money_label.dart';

/// How far the symbol's ink starts left of its own origin, as a space to add
/// before it. The headline of Devanagari रू hangs out to the left (2.2dp on the
/// Home balance, measured on a phone), so a large amount would miss the page
/// edge or the centre line by that much. Other symbols have no overhang.
double symbolOverhang(String symbol, double fontSize) =>
    symbol.startsWith('रू') ? fontSize * 0.045 : 0;

/// A money value: the currency symbol is drawn in the digits' own size,
/// weight and colour on the same baseline, one space before the (tabular)
/// number. [digitsStyle] owns size/weight/colour for the whole amount.
class MoneyText extends StatelessWidget {
  final double value;
  final TextStyle digitsStyle;
  final String? symbol;
  final String? semanticsLabel;

  /// Draws a minus sign ahead of the symbol; [value] stays a magnitude.
  final bool negative;

  /// Draws the masked placeholder in the same style while the hide-amounts
  /// eye is on; screen readers hear "Amount hidden".
  final bool hidden;

  const MoneyText({
    super.key,
    required this.value,
    required this.digitsStyle,
    this.symbol,
    this.semanticsLabel,
    this.negative = false,
    this.hidden = false,
  });

  @override
  Widget build(BuildContext context) {
    final digitsStyle = this.digitsStyle.inFont(context);
    return Semantics(
      label: hidden
          ? 'Amount hidden'
          : semanticsLabel ?? '${displaySymbol(symbol)} ${moneyNumber(value)}',
      child: ExcludeSemantics(
        child: RichText(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            children: [
              if (negative) TextSpan(text: '\u2212', style: digitsStyle),
              TextSpan(
                text: '${symbol ?? displaySymbol()} ',
                style: digitsStyle,
              ),
              if (hidden)
                maskedSpan(
                  '\u2022\u2022\u2022\u2022',
                  digitsStyle.fontSize ?? 14,
                  style: digitsStyle,
                )
              else
                TextSpan(
                  text: moneyNumber(value),
                  style: digitsStyle.copyWith(fontFeatures: AppType.tabular),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
