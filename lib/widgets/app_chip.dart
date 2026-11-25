import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Compact selectable chip. Selected chips use the selected-fill role with
/// primary text; unselected chips are outlined with secondary text.
/// Use [AppChip.gap] between chips in a row.
class AppChip extends StatelessWidget {
  /// Spacing between neighbouring chips.
  static const double gap = DesignTokens.chipGap;

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Optional trailing glyph, e.g. Icons.keyboard_arrow_down or Icons.close.
  final IconData? trailingIcon;

  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final radius = BorderRadius.circular(DesignTokens.chipRadius);
    final textColor =
        selected ? colors.textPrimary : colors.textSecondary;

    return SizedBox(
      height: DesignTokens.chipHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? colors.selectedFill : null,
          borderRadius: radius,
          border: selected ? null : Border.all(color: colors.cardBorder),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: DesignTokens.chipPaddingX,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      fontSize: DesignTokens.chipLabelSize,
                      fontWeight: FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: Spacing.xs),
                    Icon(
                      trailingIcon,
                      size: DesignTokens.chipChevronSize,
                      color: textColor,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
