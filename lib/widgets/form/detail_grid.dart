import 'package:flutter/material.dart';

import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import '../app_card.dart';

/// One quiet choice of a [DetailGrid]: a glyph and what is chosen. [label]
/// names it for screen readers only.
class DetailCell {
  const DetailCell({
    this.key,
    this.icon,
    this.iconWidget,
    this.iconColor,
    required this.label,
    required this.value,
    this.muted = false,
    required this.onTap,
  }) : assert(icon != null || iconWidget != null);

  final Key? key;
  final IconData? icon;
  final Widget? iconWidget;
  final Color? iconColor;
  final String label;
  final String value;

  /// Nothing is chosen, so the value steps back.
  final bool muted;
  final VoidCallback onTap;
}

/// The details of an entry that seldom change (date, time, account, event),
/// two by two in one card with a hairline cross. With large text each takes a
/// line of its own.
class DetailGrid extends StatelessWidget {
  const DetailGrid({super.key, required this.cells});

  final List<DetailCell> cells;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return AppCard.group(
        children: [for (final cell in cells) _cell(cell, colors)],
      );
    }
    return AppCard.group(
      children: [
        for (var i = 0; i < cells.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _cell(cells[i], colors)),
                Container(
                  width: DesignTokens.formDividerWidth,
                  color: colors.hairline,
                ),
                Expanded(
                  child: i + 1 < cells.length
                      ? _cell(cells[i + 1], colors)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(DetailCell cell, AppColors colors) => Semantics(
    button: true,
    label: '${cell.label}, ${cell.value}',
    onTap: cell.onTap,
    excludeSemantics: true,
    child: InkWell(
      key: cell.key,
      onTap: cell.onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: DesignTokens.formDetailRowHeight,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          child: Row(
            children: [
              cell.iconWidget ??
                  Icon(
                    cell.icon,
                    size: DesignTokens.formRowIcon,
                    color: cell.iconColor ?? colors.textSecondary,
                  ),
              const SizedBox(width: DesignTokens.formRowGap),
              Expanded(
                child: Text(
                  cell.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.formDetailLabelSize,
                    color: cell.muted
                        ? colors.textSecondary
                        : colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
