import 'package:flutter/material.dart';

import '../../theme/haptics.dart';
import '../../theme/palette.dart';
import '../../theme/shape.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Selectable form choice. The 1.5 dp border is present in both states and
/// the label weight is constant, so selecting never changes the tile's size.
/// Selection is an accent label, never a filled tile or an animated colour.
class ChoiceTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Corner radius and inner padding, overridable by grids and tiles.
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Optional replacement for the default icon + label row.
  final Widget? content;

  const ChoiceTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    this.onTap,
    this.onLongPress,
    this.radius = Radii.field,
    this.padding = const EdgeInsets.all(Spacing.md),
    this.content,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final corners = AppShape.of(context).cornerRadius(radius);
    final foreground = selected ? colors.accent : colors.textPrimary;

    return Semantics(
      button: true,
      selected: selected,
      child: Container(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: corners,
          border: Border.all(
            width: DesignTokens.formChoiceBorder,
            color: selected ? colors.accent : colors.cardBorder,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: corners,
            onTap: onTap == null
                ? null
                : () {
                    Haptics.selection();
                    onTap!();
                  },
            onLongPress: onLongPress,
            child: Padding(
              padding: padding,
              child: content ??
                  Row(
                    children: [
                      Icon(
                        icon,
                        size: DesignTokens.formRowIcon,
                        color: foreground,
                      ),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          style: AppType.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: foreground,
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
