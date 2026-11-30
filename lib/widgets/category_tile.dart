import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/icon_tokens.dart';
import '../theme/tokens.dart';
import 'app_icon.dart';
import 'category_icon.dart';

/// A category's 36x36 tinted icon tile. The tint is the category's own
/// colour at 14%, so stored colours always survive theme changes.
class CategoryTile extends StatelessWidget {
  final Category category;
  final double size;
  final double iconSize;

  const CategoryTile({
    super.key,
    required this.category,
    this.size = Sizes.iconTile,
    this.iconSize = Sizes.iconGlyph,
  });

  @override
  Widget build(BuildContext context) {
    final color = category.colorValue;
    return AppIconTile(
      style: AppIconTiles.content(size),
      tint: color,
      alwaysFilled: true,
      child: CategoryIcon(category: category, size: iconSize, color: color),
    );
  }
}
