import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/icon_tokens.dart';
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

  const CategoryTile({
    super.key,
    required this.category,
    this.size = AppIconTileSize.medium,
    this.iconSize = AppIconSize.row,
  });

  @override
  Widget build(BuildContext context) {
    final color = category.colorValue;
    final style = size <= AppIconTileSize.small
        ? AppIconTiles.small
        : AppIconTiles.medium;
    final glyph = glyphColorOnTile(
      color,
      AppIconTile.fillOf(context, style: style, tint: color, alwaysFilled: true),
      Theme.of(context).brightness,
    );
    return AppIconTile(
      style: style,
      tint: color,
      alwaysFilled: true,
      child: CategoryIcon(category: category, size: iconSize, color: glyph),
    );
  }
}
