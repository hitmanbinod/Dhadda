import 'package:flutter/material.dart';

import '../../theme/haptics.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';

/// Selectable form choice. The 1.5 dp border is present in both states, so
/// selecting never changes the tile's size; the 150 ms cross-fade keeps the
/// selection quiet.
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
    final duration = Motion.of(context, Motion.fast);
    final corners = BorderRadius.circular(radius);
    final foreground = selected ? colors.onAccent : colors.textPrimary;

    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: duration,
        curve: Motion.ease,
        decoration: BoxDecoration(
          color: selected ? colors.accent : colors.card,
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
                      TweenAnimationBuilder<Color?>(
                        duration: duration,
                        curve: Motion.ease,
                        tween: ColorTween(end: foreground),
                        builder: (context, color, child) => Icon(
                          icon,
                          size: DesignTokens.formRowIcon,
                          color: color ?? foreground,
                        ),
                      ),
                      const SizedBox(width: Spacing.md),
                      Expanded(
                        child: AnimatedDefaultTextStyle(
                          duration: duration,
                          curve: Motion.ease,
                          style: AppType.body.copyWith(
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                            color: foreground,
                          ),
                          child: Text(label, maxLines: 1),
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
