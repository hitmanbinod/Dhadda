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

  /// The text ends exactly on the row's end (a form sheet's 20dp edge).
  final bool flushEnd;

  const SectionHeaderAction(
    this.label, {
    super.key,
    this.onPressed,
    this.flushEnd = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colors.accent,
        padding: EdgeInsets.only(
          left: Spacing.xs,
          right: flushEnd ? 0 : Spacing.xs,
        ),
        alignment: flushEnd ? Alignment.centerRight : null,
        minimumSize: const Size(Sizes.minTap, Sizes.minTap),
        textStyle: AppType.body.inFont(context).copyWith(
          fontSize: DesignTokens.homeSectionsSeeAllSize,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Text(label),
    );
  }
}

/// A day or month label above a card of rows, in History's day-label style:
/// small upper-case caps in text-secondary, 4dp in from the card edge.
class DayLabel extends StatelessWidget {
  final String text;

  /// Skip the space above when the label is the first thing under a control.
  final bool first;

  const DayLabel(this.text, {super.key, this.first = false});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      header: true,
      label: text,
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            Spacing.xs,
            first ? 0 : DesignTokens.historyDayHeaderTop,
            Spacing.xs,
            Spacing.sm,
          ),
          child: Text(
            text.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.captionStrong.copyWith(
              fontSize: DesignTokens.historyDayLabelSize,
              letterSpacing: DesignTokens.historyDayLabelSpacing,
              color: colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
