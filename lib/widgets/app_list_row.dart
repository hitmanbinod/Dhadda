import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'category_tile.dart';

/// Shared category row: a 36dp category tile, title/subtitle column and a
/// right-aligned amount capped at 120dp. Sizes come from design tokens.
class AppListRow extends StatelessWidget {
  final Category category;
  final String title;
  final String? subtitle;
  final String amount;

  /// Pass the expense/income role from the caller; defaults to primary text.
  final Color? amountColor;

  /// Optional small marker after the amount, e.g. a receipt indicator.
  final Widget? trailing;
  final VoidCallback? onTap;

  const AppListRow({
    super.key,
    required this.category,
    required this.title,
    this.subtitle,
    required this.amount,
    this.amountColor,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final content = Row(
      children: [
        CategoryTile(
          category: category,
          size: AppIconTileSize.medium,
        ),
        SizedBox(width: DesignTokens.listGap),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.body.copyWith(
                  fontSize: DesignTokens.listTitleSize,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.caption.copyWith(
                    fontSize: DesignTokens.listSubtitleSize,
                    color: colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(width: DesignTokens.listGap),
        ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: DesignTokens.listAmountMax,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              amount,
              maxLines: 1,
              style: AppType.amount.copyWith(
                color: amountColor ?? colors.textPrimary,
              ),
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: Spacing.xs),
          trailing!,
        ],
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: DesignTokens.listPaddingV,
        horizontal: DesignTokens.listPaddingH,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: onTap == null
            ? content
            : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
