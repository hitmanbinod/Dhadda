import 'package:flutter/material.dart';

import '../theme/icon_tokens.dart';
import '../theme/shape.dart';
import '../theme/palette.dart';

/// One glyph renderer for the whole app. Material's variable-font weight is
/// 400 for every glyph, including "All Accounts"; no `_rounded` variants and
/// no heavy exceptions.
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.icon, {
    super.key,
    this.size = AppIconSize.row,
    this.color,
    this.semanticLabel,
    this.iconKey,
  });

  final IconData icon;
  final double size;
  final Color? color;
  final String? semanticLabel;

  /// Key forwarded to the inner [Icon] so existing widget tests keep finding
  /// the glyph they asserted on before AppIcon existed.
  final Key? iconKey;

  @override
  Widget build(BuildContext context) {
    final glyph = IconTheme(
      data: const IconThemeData(weight: 400),
      child: Icon(icon, key: iconKey, size: size, color: color),
    );
    if (semanticLabel == null) return glyph;
    return Semantics(label: semanticLabel, child: glyph);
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

  /// The opaque colour actually painted behind [child] with the same inputs
  /// as [build], for glyph contrast checks (`glyphColorOnTile`).
  /// Direct fills are translucent, so they are composited over the card;
  /// alpha-blend fills composite over [surface] or the scheme's
  /// `surfaceContainerHighest`. An unfilled tile returns the card colour.
  static Color fillOf(
    BuildContext context, {
    required AppIconTileStyle style,
    Color? tint,
    bool active = false,
    bool alwaysFilled = false,
    Color? surface,
  }) {
    final colors = AppColors.of(context);
    if (style.fillAlpha == 0 || !(active || alwaysFilled)) return colors.card;
    final chosen = tint ?? colors.accent;
    return switch (style.fill) {
      AppIconTileFill.alphaBlend => Color.alphaBlend(
          chosen.withValues(alpha: style.fillAlpha),
          surface ?? Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
      AppIconTileFill.direct => Color.alphaBlend(
          chosen.withValues(alpha: style.fillAlpha),
          colors.card,
        ),
    };
  }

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
        borderRadius: BorderRadius.circular(
          AppShape.of(context).tileAt(style.radius, style.size),
        ),
      ),
      child: child,
    );
  }
}
