import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/looks.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';

/// A theme drawn small: its page, balance card, a card and the tab bar, in its
/// own colours and corners.
class ThemePreview extends StatelessWidget {
  const ThemePreview({
    super.key,
    required this.look,
    required this.pureBlack,
    this.seed,
  });

  final AppLook look;
  final bool pureBlack;

  /// The accent in use, or null for the one that comes with the theme.
  final Color? seed;

  static const double height = 132;
  static const double radius = 14;

  static final Color _tile = Color(
    defaultCategories().firstWhere((c) => c.id == 'food').color,
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.resolve(
      seed: seed,
      brightness: Theme.of(context).brightness,
      look: look,
      pureBlack: pureBlack,
    );
    final shape = look.shape;
    // The real corners at the picture's scale.
    BorderRadius corner(double real, double size, [double scale = 0.36]) =>
        BorderRadius.circular((real * scale).clamp(0, size / 2));
    Widget line(Color color, {double? width, double height = 4}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: Radii.pillRadius),
    );

    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(8, 11, 8, 8),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: colors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: line(colors.textPrimary, width: 26, height: 5),
          ),
          const SizedBox(height: 6),
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [colors.heroTop, colors.hero],
              ),
              borderRadius: corner(shape.panel, 38),
              border: Border.all(color: colors.heroEdge),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                line(colors.heroInk, width: 30, height: 6),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Flexible(child: line(colors.heroSpent, width: 12)),
                    const SizedBox(width: 4),
                    Flexible(child: line(colors.heroIncome, width: 12)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: corner(shape.panel, 34),
              border: Border.all(color: colors.cardEdge),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _tile,
                        borderRadius: BorderRadius.circular(
                          (shape.tile * 0.25).clamp(0, 5),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(child: line(colors.textSecondary, width: 20)),
                  ],
                ),
                const SizedBox(height: 5),
                Stack(
                  children: [
                    line(colors.track),
                    FractionallySizedBox(
                      widthFactor: 0.7,
                      child: line(colors.accent),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 14,
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: corner(shape.bar, 14, 0.25),
                    border: Border.all(color: colors.cardBorder),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: colors.accent,
                  borderRadius: corner(shape.bar, 14, 0.25),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
