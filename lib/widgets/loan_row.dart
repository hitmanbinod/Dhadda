import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../theme/icon_tokens.dart';
import 'app_icon.dart';
import 'group_widgets.dart';
import 'money_label.dart';
import 'profile_avatar.dart';

/// One person's loan: avatar, name, caption, an optional progress bar, and
/// the amount over a small "of X" caption. Shared by Ledger's loan list and
/// Entry details' Split with, so both read the same. The avatar never draws a
/// ring here, like every group row.
class LoanRow extends StatelessWidget {
  const LoanRow({
    super.key,
    this.avatar,
    required this.name,
    this.caption,
    this.progress,
    this.progressColor,
    required this.amount,
    required this.amountColor,
    this.amountCaption,
    this.onTap,
    this.expanded,
  });

  /// Where a divider starts so it lines up with the names.
  static const double dividerIndent = GroupRow.dividerIndent;

  /// Replaces the initial avatar (Split with shows your own avatar).
  final Widget? avatar;
  final String name;
  final String? caption;

  /// 0..1 share already returned; null hides the bar.
  final double? progress;

  /// The bar's colour; income when null.
  final Color? progressColor;

  /// May be a masked amount; drawn by [MoneyLabel].
  final String amount;
  final Color amountColor;
  final String? amountCaption;
  final VoidCallback? onTap;

  /// Non-null when the row opens and closes a panel.
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final bar = progress;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        expanded: expanded,
        value: bar == null ? null : '${(bar * 100).round()}% returned',
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: GroupRow.minHeight),
            child: Padding(
              padding: GroupRow.padding,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      avatar ??
                          ProfileAvatar(
                            name: name,
                            size: DesignTokens.lentAvatar,
                            style: 'initial',
                            showRing: false,
                          ),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.value.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                            if (caption != null)
                              MoneyLabel(
                                caption!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.label.copyWith(
                                  color: colors.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Spacing.md),
                      GroupRowAmount(
                        amount: amount,
                        tone: amountColor,
                        caption: amountCaption,
                      ),
                    ],
                  ),
                  if (bar != null)
                    Padding(
                      // Under the text, to the row's end.
                      padding: const EdgeInsets.only(
                        left: DesignTokens.lentAvatar + Spacing.md,
                        top: Spacing.sm,
                      ),
                      child: ClipRRect(
                        borderRadius: Radii.pillRadius,
                        child: LinearProgressIndicator(
                          value: bar.clamp(0.0, 1.0),
                          minHeight: DesignTokens.lentProgressHeight,
                          backgroundColor: colors.track,
                          color: progressColor ?? colors.income,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One line of a loan's history inside its open panel: a 32dp tile, what
/// happened ("Lent", "Repayment", "Top-up"), "Nov 20 · note" and the amount
/// on the right. Repayments read as income.
class LoanLogRow extends StatelessWidget {
  const LoanLogRow({
    super.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.detail,
    this.amount,
    this.amountColor,
    this.trailing,
  });

  final IconData icon;

  /// Tints the tile and its glyph.
  final Color tone;
  final String title;
  final String detail;

  /// May be a masked amount; drawn by [MoneyLabel].
  final String? amount;
  final Color? amountColor;

  /// Instead of an amount: the reminder's "Change".
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            AppIconTile(
              style: AppIconTiles.smallRound,
              tint: tone,
              alwaysFilled: true,
              child: AppIcon(icon, size: 18, color: tone),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.label.copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.md),
            trailing ??
                GroupRowAmount(
                  amount: amount ?? '',
                  tone: amountColor ?? colors.textPrimary,
                ),
          ],
        ),
      ),
    );
  }
}
