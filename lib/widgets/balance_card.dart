import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';

/// The one deep card of a screen: a gradient in the theme's own colour behind
/// what matters most. Everything on it uses the `hero` colours.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final radius = AppShape.of(context).panelRadius;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        // The theme's top colour runs out three quarters down, a little to
        // the right.
        gradient: LinearGradient(
          begin: const Alignment(-0.2, -1.2),
          end: const Alignment(0.2, 1.2),
          stops: const [0, 0.72],
          colors: [colors.heroTop, colors.hero],
        ),
        boxShadow: [
          if (colors.cardShadow.a > 0)
            BoxShadow(
              color: colors.cardShadow,
              offset: const Offset(0, 8),
              blurRadius: 24,
            ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: colors.heroEdge.a == 0
              ? null
              : Border.all(color: colors.heroEdge, width: 1.5),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      ),
    );
  }
}

/// A panel set into a [HeroCard]: the money bar.
class HeroPanel extends StatelessWidget {
  const HeroPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: AppShape.of(context).innerRadius,
    child: Material(color: AppColors.of(context).heroPanel, child: child),
  );
}
