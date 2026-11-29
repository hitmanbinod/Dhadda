import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Compact selectable chip. The active chip is an accent label at w600 on a
/// flat accent tint with an accent hairline; the inactive label is the full
/// opacity theme text colour at w400. The label is painted once, with no
/// shadow or opacity, so it cannot glow or double.
/// Use [AppChip.gap] between chips in a row.
class AppChip extends StatelessWidget {
  /// Spacing between neighbouring chips.
  static const double gap = DesignTokens.chipGap;

  /// Active metrics are local to the chip so no shared token changes.
  static const double activeTintAlpha = 0.10;
  /// w400 avoids the fake-bold stroke the platform uses for w600, which
  /// halos the glyph on light surfaces; selection is colour + tint + border.
  static const FontWeight activeWeight = FontWeight.w400;
  static const FontWeight inactiveWeight = FontWeight.w400;
  static const List<Shadow> noShadows = <Shadow>[];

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
    // One label, one colour, one weight per state. No hidden bold copy, no
    // shadow, no opacity: the active chip cannot read as glowing/doubled.
    final textColor = selected ? colors.accent : colors.textPrimary;

    return SizedBox(
      height: DesignTokens.chipHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colors.accent.withValues(alpha: activeTintAlpha)
              : null,
          borderRadius: radius,
          border: Border.all(
            color: selected ? colors.accent : colors.cardBorder,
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
                      fontWeight: selected ? activeWeight : inactiveWeight,
                      color: textColor,
                      shadows: noShadows,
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
