import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/shape.dart';
import '../theme/palette.dart';

/// Marks what is drawn on a tinted tile: an [AppIcon] below it is solid.
class _OnTile extends InheritedWidget {
  const _OnTile({required super.child});

  @override
  bool updateShouldNotify(_OnTile oldWidget) => false;
}

/// One glyph renderer for the whole app, in Dhadda's own icon drawings
/// ([drawnIcon]). An action is a thin line, and solid on an [AppIconTile].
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
    final onTile =
        context.dependOnInheritedWidgetOfExactType<_OnTile>() != null;
    final glyph = Icon(
      drawnIcon(icon, solid: onTile),
      key: iconKey,
      size: size,
      color: color,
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
      child: _OnTile(child: child),
    );
  }
}
