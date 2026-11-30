import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import '../theme/category_emoji.dart';
import 'app_icon.dart';

/// Category glyph used by the tiles: the chosen emoji when one was picked in
/// Edit category, otherwise the normal Material icon.
class CategoryIcon extends StatelessWidget {
  const CategoryIcon({
    super.key,
    required this.category,
    required this.size,
    this.color,
  });

  final Category category;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final emoji = CategoryEmoji.of(category.id);
    if (emoji != null && emoji.isNotEmpty) {
      return SizedBox(
        width: size,
        height: size,
        child: Center(
          child: Text(
            emoji,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: size,
              height: 1,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      );
    }
    return AppIcon(
      renderIcon(category.iconData),
      size: size,
      color: color,
    );
  }
}
