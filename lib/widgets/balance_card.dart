import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';

/// Home's balance: the one deep card of the app, a gradient in the theme's own
/// colour. Everything on it uses the `hero` colours.
///
/// [HeroCard.bar] is its quieter sibling, the money bar of a list and the
/// Insights summary: the same card in dark mode, a pale one without a shadow
/// in light mode. Everything on that one uses the `bar` colours.
class HeroCard extends StatelessWidget {
  const HeroCard({super.key, required this.child, this.padding}) : bar = false;

  const HeroCard.bar({super.key, required this.child, this.padding})
    : bar = true;

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool bar;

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
          begin: bar ? Alignment.topCenter : const Alignment(-0.2, -1.2),
          end: bar ? Alignment.bottomCenter : const Alignment(0.2, 1.2),
          stops: const [0, 0.72],
          transform: bar ? const _Lean() : null,
          colors: bar
              ? [colors.barTop, colors.bar]
              : [colors.heroTop, colors.hero],
        ),
        boxShadow: [
          if (!bar && colors.cardShadow.a > 0)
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

/// The same lean on a bar, which is wide and low: 15 degrees off straight
/// down, from corner to corner.
class _Lean extends GradientTransform {
  const _Lean();

  static const double _angle = 15 * math.pi / 180;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final length =
        bounds.width * math.sin(_angle) + bounds.height * math.cos(_angle);
    return Matrix4.identity()
      ..translateByDouble(bounds.center.dx, bounds.center.dy, 0, 1)
      ..rotateZ(-_angle)
      ..scaleByDouble(1, length / bounds.height, 1, 1)
      ..translateByDouble(-bounds.center.dx, -bounds.center.dy, 0, 1);
  }
}

/// A panel set into a [HeroCard]: its figures. [bar] as on the card.
class HeroPanel extends StatelessWidget {
  const HeroPanel({super.key, required this.child, this.bar = false});

  final bool bar;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ClipRRect(
      borderRadius: AppShape.of(context).innerRadius,
      child: Material(
        color: bar ? colors.barPanel : colors.heroPanel,
        child: child,
      ),
    );
  }
}
