import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/typography.dart';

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

  const MoneyText({
    super.key,
    required this.value,
    required this.digitsStyle,
    this.symbol,
    this.semanticsLabel,
    this.negative = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel ?? '${displaySymbol(symbol)} ${moneyNumber(value)}',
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
