import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Compact selectable chip. The selected chip is outlined in the accent with
/// an accent label at w600; no chip ever gets a filled background.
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
    // Selection is an accent label at w600, never a filled chip. One weight
    // for every chip also keeps the row width stable when selection moves.
    final textColor = selected ? colors.accent : colors.textPrimary;

    return SizedBox(
      height: DesignTokens.chipHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(
            color: selected ? colors.accent.withValues(alpha: 0.35) : colors.cardBorder,
          ),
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
                      fontWeight: FontWeight.w600,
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
