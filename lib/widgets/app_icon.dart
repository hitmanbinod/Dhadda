import 'package:flutter/material.dart';

import '../theme/icon_tokens.dart';
import '../theme/palette.dart';

/// One glyph renderer for the whole app. The Account family's look comes from
/// Material's variable-font weight (400 normally, 700 only for "All Accounts"),
/// never from a new `_rounded` variant. Passing [heavy] reproduces the
/// family's one deliberate exception.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size = AppIconSize.row,
    this.color,
    this.heavy = false,
    this.semanticLabel,
    this.iconKey,
  });

  final IconData icon;
  final double size;
  final Color? color;
  final bool heavy;
  final String? semanticLabel;

  /// Key forwarded to the inner [Icon] so existing widget tests keep finding
  /// the glyph they asserted on before AppIcon existed.
  final Key? iconKey;

  @override
  Widget build(BuildContext context) {
    final glyph = Icon(icon, key: iconKey, size: size, color: color);
    final themed = IconTheme(
      data: IconThemeData(weight: heavy ? 700 : 400),
      child: glyph,
    );
    if (semanticLabel == null) return themed;
    return Semantics(label: semanticLabel, child: themed);
  }
}

/// One tile renderer for icon-bearing containers. [style] carries the exact
/// size, radius, tint opacity and blend mechanic; [active] marks a selection
/// (fill and/or border) and [alwaysFilled] marks a permanently tinted preview.
class AppIconTile extends StatelessWidget {
  const AppIconTile({
    super.key,
    required this.style,
    required this.child,
    this.tint,
    this.active = false,
    this.alwaysFilled = false,
    this.borderColor,
    this.surface,
  });

  final AppIconTileStyle style;
  final Widget child;
  final Color? tint;
  final bool active;
  final bool alwaysFilled;
  final Color? borderColor;
  final Color? surface;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Color? fill;
    if (style.fillAlpha > 0 && (active || alwaysFilled)) {
      final chosen = tint ?? colors.accent;
      fill = switch (style.fill) {
        AppIconTileFill.alphaBlend => Color.alphaBlend(
            chosen.withValues(alpha: style.fillAlpha),
            surface ?? Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
        AppIconTileFill.direct => chosen.withValues(alpha: style.fillAlpha),
      };
    }
    final border = active && style.borderWidth > 0
        ? Border.all(color: borderColor ?? colors.accent, width: style.borderWidth)
        : null;
    return Container(
      width: style.size,
      height: style.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        border: border,
        borderRadius: BorderRadius.circular(style.radius),
      ),
      child: child,
    );
  }
}
