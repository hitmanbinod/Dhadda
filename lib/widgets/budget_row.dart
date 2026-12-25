import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'category_tile.dart';
import 'meter_fill.dart';
import 'money_label.dart';

/// One budget: category tile, "रू 4,200 of रू 6,000", percent and bar. Home's
/// Budgets section and Plan draw the same row.
class BudgetRow extends StatelessWidget {
  const BudgetRow({
    super.key,
    required this.category,
    required this.budget,
    required this.used,
    required this.masked,
    this.onTap,
    this.meterPrefix = 'home-budget',
  });

  /// Names the bar's fill; a page showing other figures than today's passes its
  /// own, so it does not spend Home's first fill.
  final String meterPrefix;

  final Category category;
  final double budget;
  final double used;
  final bool masked;

  /// Plan's rows edit the budget; Home's are not tappable.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final over = moneyCents(used) > moneyCents(budget);
    final ratio = budget <= 0 ? 0.0 : (used / budget).clamp(0.0, 1.0);
    final pct = budget <= 0 ? 0 : (used / budget * 100).round();
    final barColor = over ? colors.expense : category.colorValue;

    final row = Padding(
      key: Key('home-budget-${category.id}'),
      padding: const EdgeInsets.fromLTRB(
        Spacing.lg,
        Spacing.md,
        Spacing.lg,
        Spacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            // At least the row height; large text grows it.
            constraints: const BoxConstraints(
              minHeight: DesignTokens.homeSectionsCategoryRowHeight,
            ),
            child: Row(
              children: [
                CategoryTile(
                  category: category,
                  size: DesignTokens.homeSectionsCategoryTile,
                  iconSize: AppIconSize.chip,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          fontSize: DesignTokens.homeSectionsCategoryNameSize,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      MoneyLabel(
                        over
                            ? 'Over by ${masked ? hiddenMoney() : money(used - budget)}'
                            : '${masked ? hiddenMoney() : money(used)} of '
                                  '${masked ? hiddenMoney() : money(budget)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.caption.copyWith(
                          color: over ? colors.expense : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: DesignTokens.homeSectionsCategoryAmountMinWidth,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$pct%',
                      style: AppType.caption.copyWith(
                        fontSize: DesignTokens.homeSectionsCategoryPercentSize,
                        color: over ? colors.expense : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(
              DesignTokens.homeSectionsBudgetBarRadius,
            ),
            child: MeterFill(
              meterKey: '$meterPrefix-${category.id}',
              value: ratio,
              builder: (context, shown) => LinearProgressIndicator(
                value: shown,
                minHeight: DesignTokens.homeSectionsBudgetBarHeight,
                backgroundColor: colors.track,
                color: barColor,
              ),
            ),
          ),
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
