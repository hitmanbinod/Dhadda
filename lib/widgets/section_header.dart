import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// A quiet section title with an optional trailing control ("See all").
class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  /// Row height when the trailing control needs a 48dp target. The title then
  /// sits centred in the taller row, so callers take the extra from the gaps
  /// above and below it ([extraEach]) to keep the page rhythm.
  final double minHeight;

  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.padding = EdgeInsets.zero,
    this.minHeight = 0,
  });

  /// Space a [minHeight] row adds above and below a plain one-line title.
  static double extraEach(double minHeight) =>
      minHeight <= 24 ? 0 : (minHeight - 24) / 2;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.sectionTitle.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// The quiet text action at the end of a [SectionHeader] ("See all", "Edit"):
/// accent, 14sp w500, a 48dp target. Pass the same [SectionHeader.minHeight]
/// (`Sizes.minTap`) so the title sits centred in the taller row.
class SectionHeaderAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const SectionHeaderAction(this.label, {super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colors.accent,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
        minimumSize: const Size(Sizes.minTap, Sizes.minTap),
        textStyle: AppType.body.copyWith(
          fontSize: DesignTokens.homeSectionsSeeAllSize,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Text(label),
    );
  }
}
