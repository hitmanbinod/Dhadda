import 'dart:math' as math;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'tokens.g.dart';

/// A curve shaped like a critically damped spring settling from rest:
/// `1 - (1 + wt) e^(-wt)`, rescaled so it ends exactly at 1. It rises
/// smoothly, never overshoots and has no hard tail, which is the glide the
/// roadmap asks of big things (page push and pop).
class CriticallyDampedCurve extends Curve {
  const CriticallyDampedCurve([this.omega = 8]);

  /// Natural frequency in 1/(unit of t). Higher settles sooner and starts
  /// harder; 8 leaves 0.3% unfinished at t = 1 before rescaling.
  final double omega;

  double _x(double t) => 1 - (1 + omega * t) * math.exp(-omega * t);

  @override
  double transformInternal(double t) => _x(t) / _x(1);
}

/// Page open and back for every `MaterialPageRoute`.
///
/// The entering page rises from a quarter of the screen height while it
/// fades in; the page underneath only dims and never moves. Pop is the same
/// motion in reverse. Big things glide: smooth, no overshoot. Distances,
/// durations and the dim come from the motion tokens.
///
/// Reduced motion ("Remove animations"): no transition at all.
///
/// Predictive back: not used. Production does not enable
/// `android:enableOnBackInvokedCallback`, and Flutter's predictive builder
/// owns the whole transition and cannot wrap another one. The Android back
/// gesture still pops, with the plain reverse.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  static const Curve _curve = CriticallyDampedCurve();
  static double get _rise => DesignTokens.motionPageRise;
  static double get _underOpacity => DesignTokens.motionPageUnderOpacity;

  static bool get _reduced =>
      PlatformDispatcher.instance.accessibilityFeatures.disableAnimations;

  @override
  Duration get transitionDuration => _reduced
      ? Duration.zero
      : Duration(milliseconds: DesignTokens.motionPageEnter.round());

  @override
  Duration get reverseTransitionDuration => _reduced
      ? Duration.zero
      : Duration(milliseconds: DesignTokens.motionPageExit.round());

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _under;

  /// What the page underneath does while another page opens over it.
  static Widget? _under(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    bool allowSnapshotting,
    Widget? child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return ColoredBox(
      // A dimmed page must not show the navigator's backdrop through it.
      color: secondaryAnimation.isAnimating
          ? Theme.of(context).scaffoldBackgroundColor
          : Colors.transparent,
      child: FadeTransition(
        opacity: Tween<double>(
          begin: 1,
          end: _underOpacity,
        ).animate(_Shaped(secondaryAnimation, _curve)),
        child: child,
      ),
    );
  }

  @override
  Widget buildTransitions<T>(
    PageRoute<T>? route,
    BuildContext? context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (context != null &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      return child;
    }
    final shaped = _Shaped(animation, _curve);
    return FadeTransition(
      opacity: shaped,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset(0, _rise),
          end: Offset.zero,
        ).animate(shaped),
        child: child,
      ),
    );
  }
}

/// [parent] shaped by [curve] going forward and by its mirror going back,
/// so a pop eases out in time just like a push. Not a [CurvedAnimation]: it
/// holds no listener of its own, so a route's transition leaks nothing.
class _Shaped extends Animation<double> with AnimationWithParentMixin<double> {
  _Shaped(this.parent, this.curve);

  @override
  final Animation<double> parent;
  final Curve curve;

  @override
  double get value {
    final t = parent.value;
    if (t <= 0 || t >= 1) return t.clamp(0.0, 1.0);
    return parent.status == AnimationStatus.reverse
        ? curve.flipped.transform(t)
        : curve.transform(t);
  }
}
