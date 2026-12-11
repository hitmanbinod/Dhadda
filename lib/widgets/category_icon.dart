import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/app_icons.dart';
import '../theme/category_emoji.dart';
import 'app_icon.dart';

/// What a category without an emoji draws: a Material glyph, or, for the
/// Salary seed, the display currency (as [symbol] text where Material has no
/// glyph for it). A Salary icon the user picked themselves is left alone.
({IconData icon, String? symbol}) categoryGlyph(Category category) {
  if (category.id != 'income_salary' ||
      category.icon != Icons.currency_rupee.codePoint) {
    return (icon: category.iconData, symbol: null);
  }
  return switch (displaySymbol()) {
    '₹' => (icon: Icons.currency_rupee, symbol: null),
    r'$' || r'A$' || r'C$' => (icon: Icons.attach_money, symbol: null),
    '€' => (icon: Icons.euro, symbol: null),
    '£' => (icon: Icons.currency_pound, symbol: null),
    '¥' => (icon: Icons.currency_yen, symbol: null),
    final other => (icon: Icons.currency_rupee, symbol: other),
  };
}

/// A currency symbol drawn where an icon would sit.
class SymbolGlyph extends StatelessWidget {
  const SymbolGlyph(this.symbol, {super.key, required this.size, this.color});

  final String symbol;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          symbol,
          maxLines: 1,
          // Like an icon, it does not grow with the system text size.
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: size * 0.95,
            height: 1,
            fontWeight: FontWeight.w700,
            color: color ?? IconTheme.of(context).color,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// An emoji drawn where an icon would sit.
class EmojiGlyph extends StatelessWidget {
  const EmojiGlyph(this.emoji, {super.key, required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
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
}

/// Category glyph used by the tiles: the chosen emoji when one was picked in
/// Edit category, otherwise [categoryGlyph].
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
      return EmojiGlyph(emoji, size: size);
    }
    final glyph = categoryGlyph(category);
    final symbol = glyph.symbol;
    if (symbol != null) {
      return SymbolGlyph(symbol, size: size, color: color);
    }
    return AppIcon(renderIcon(glyph.icon), size: size, color: color);
  }
}
