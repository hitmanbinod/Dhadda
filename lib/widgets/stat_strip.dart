import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'rolling_amount.dart';

/// One column of a [StatStrip].
class StatItem {
  const StatItem(this.label, this.value, this.color, {this.negative = false});

  final String label;

  /// Magnitude; [negative] draws the minus sign in front of the symbol.
  final double value;
  final Color color;
  final bool negative;
}

/// One card of equal money columns with hairline dividers. Home (Spent,
/// Income, Lent out) and History (Spent, Income, Net) both use it, so the two
/// bars always share one size.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.items, this.masked = false});

  final List<StatItem> items;

  /// Hides every amount (Home's hide-balance eye).
  final bool masked;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: DesignTokens.homeSectionsStatsDividerHeight,
                color: colors.hairline,
              ),
            _cell(colors, items[i]),
          ],
        ],
      ),
    );
  }

  Widget _cell(AppColors colors, StatItem item) {
    final style = AppType.statValue.copyWith(color: item.color);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: DesignTokens.homeSectionsStatsPadV,
        ),
        child: Column(
          children: [
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontSize: DesignTokens.homeSectionsStatsLabelSize,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: DesignTokens.homeSectionsStatsLabelGap),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: masked
                  ? Text(hiddenMoney(), maxLines: 1, style: style)
                  : RollingAmount(
                      value: item.value,
                      digitsStyle: style,
                      negative: item.negative,
                      semanticsLabel:
                          '${item.negative ? '−' : ''}${money(item.value)}',
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
