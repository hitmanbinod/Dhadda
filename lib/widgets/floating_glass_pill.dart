import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.g.dart';
import 'glass_surface.dart';

/// The frosted capsule of the floating bottom bar, shared so every floating
/// bottom control (the tab bar, Link to PC's Stop) is the same material:
/// the theme's bar corners, the nav blur, the nav fill, and the control line. Sizing is the caller's: give [child] a height and padding.
class FloatingGlassPill extends StatelessWidget {
  const FloatingGlassPill({super.key, required this.child, this.hold});

  final Widget child;

  /// As [GlassSurface.hold].
  final ValueListenable<bool>? hold;

  /// Full-width fade behind a floating bottom control. Transparent to taps.
  static Widget scrim(AppColors colors) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: DesignTokens.scrimHeight,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: scrimOf(colors)),
        ),
      ),
    );
  }

  static LinearGradient scrimOf(AppColors colors) => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0, DesignTokens.scrimStop],
    colors: [colors.background.withValues(alpha: 0), colors.background],
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final radius = BorderRadius.circular(AppShape.of(context).bar);
    // A translucent material: content scrolls under it and stays faintly
    // visible through the blur. Blurred at rest, flat while a list scrolls:
    // see GlassSurface.
    return GlassSurface(
      radius: radius,
      hold: hold,
      blur: DesignTokens.navBlur,
      tint: colors.card,
      glassAlpha: DesignTokens.navCapsuleFillAlpha,
      plainAlpha: DesignTokens.glassPlainAlpha,
      fill: (color) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: radius,
          border: Border.all(color: colors.cardBorder),
        ),
      ),
      child: child,
    );
  }
}
