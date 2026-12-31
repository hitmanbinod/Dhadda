import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/top_bar_tokens.dart';

/// The one header action used by every tab: a bare 24dp glyph centred in a
/// 48dp target. A 40dp circle appears only while it
/// is pressed or its menu is open. Actions sit edge to edge, so their centres
/// are always 48dp apart, and they never scale with the collapsing bar.
class TopBarAction extends StatelessWidget {
  const TopBarAction({
    super.key,
    this.icon,
    this.iconWidget,
    this.tooltip,
    required this.onPressed,
    this.color,
    this.open = false,
    this.raised = false,
    this.height = TopBarTokens.actionTap,
  }) : assert(icon != null || iconWidget != null);

  final IconData? icon;

  /// A custom glyph (the account icon) instead of [icon].
  final Widget? iconWidget;
  final String? tooltip;

  /// Null draws the glyph dimmed.
  final VoidCallback? onPressed;

  /// Overrides the glyph colour (the accent search icon while filtering).
  final Color? color;

  /// Keeps the circle painted while this action's popup is showing.
  final bool open;

  /// The circle always shows, as a small card: the buttons of a page whose
  /// title stands under its bar (`PageTopBar.round`).
  final bool raised;

  /// Home's 44dp header row is shorter than the standard target.
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final glyphColor = onPressed == null
        ? colors.textSecondary.withValues(alpha: 0.35)
        : color ?? colors.textPrimary;
    return SizedBox(
      width: TopBarTokens.actionTap,
      height: height,
      // Centred, or the target's own size would stretch the circle to 48dp.
      child: Center(
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          iconSize: TopBarTokens.actionIcon,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(TopBarTokens.actionVisual),
            fixedSize: const Size.square(TopBarTokens.actionVisual),
            backgroundColor: open
                ? colors.selectedFill
                : raised
                ? colors.card
                : null,
            side: raised ? BorderSide(color: colors.hairline) : null,
          ),
          icon:
              iconWidget ??
              Icon(icon, size: TopBarTokens.actionIcon, color: glyphColor),
        ),
      ),
    );
  }
}
