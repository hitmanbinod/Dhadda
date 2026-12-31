import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/icon_tokens.dart';
import '../theme/shape.dart';
import '../theme/palette.dart';
import 'app_icon.dart';
import 'category_icon.dart';

/// A category's 36x36 tinted icon tile. The tint is the category's own
/// colour at 14%, so stored colours always survive theme changes. The glyph
/// only lifts toward the theme's text colour when the saved colour would sit
/// below 3:1 on that tint; the saved value itself is never changed.
class CategoryTile extends StatelessWidget {
  final Category category;
  final double size;
  final double iconSize;

  /// Draws something else on the category's tile (a bill's own icon), with
  /// the same tint and glyph contrast. Default: the category's glyph.
  final Widget Function(double size, Color color)? glyph;

  /// How strongly the card colour is painted under the tint (0 to 1), so the
  /// tile keeps its look and contrast on a selected row's accent fill.
  final double backing;

  const CategoryTile({
    super.key,
    required this.category,
    this.size = AppIconTileSize.medium,
    this.iconSize = AppIconSize.tile,
    this.glyph,
    this.backing = 0,
  });

  @override
  Widget build(BuildContext context) {
    final color = category.colorValue;
    final style = size <= AppIconTileSize.small
        ? AppIconTiles.small
        : AppIconTiles.medium;
    final ink = glyphColorOnTile(
      color,
      AppIconTile.fillOf(context, style: style, tint: color, alwaysFilled: true),
      Theme.of(context).brightness,
    );
    final tile = AppIconTile(
      style: style,
      tint: color,
      alwaysFilled: true,
      child:
          glyph?.call(iconSize, ink) ??
          CategoryIcon(category: category, size: iconSize, color: ink),
    );
    if (backing <= 0) return tile;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.of(context).card.withValues(alpha: backing),
        borderRadius: BorderRadius.circular(
          AppShape.of(context).tileAt(style.radius, style.size),
        ),
      ),
      child: tile,
    );
  }
}
