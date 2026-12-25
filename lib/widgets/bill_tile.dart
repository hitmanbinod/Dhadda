// A bill's own picture, the one way every place that shows a bill draws it.
import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_icons.dart';
import 'account_icon.dart' show singleAccountEmoji;
import 'app_icon.dart';
import 'category_icon.dart';
import 'category_tile.dart';

/// The bill's emoji or icon, else its category's (also for a key this version
/// does not know).
class BillGlyph extends StatelessWidget {
  const BillGlyph({
    super.key,
    required this.iconType,
    required this.iconValue,
    required this.category,
    required this.size,
    this.color,
  });

  final String iconType;
  final String iconValue;
  final Category category;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (iconType == kAccountIconTypeEmoji) {
      final emoji = singleAccountEmoji(iconValue);
      if (emoji.isNotEmpty) return EmojiGlyph(emoji, size: size);
    } else if (accountIconDataForKey(iconValue) case final icon?) {
      return AppIcon(renderIcon(icon), size: size, color: color);
    }
    return CategoryIcon(category: category, size: size, color: color);
  }
}

/// [BillGlyph] on the category's tile: the same size and tint as the
/// [CategoryTile] it stands in for.
class BillTile extends StatelessWidget {
  const BillTile({super.key, required this.bill, required this.category});

  final Bill bill;
  final Category category;

  @override
  Widget build(BuildContext context) => CategoryTile(
    category: category,
    glyph: (size, color) => BillGlyph(
      iconType: bill.iconType,
      iconValue: bill.iconValue,
      category: category,
      size: size,
      color: color,
    ),
  );
}
