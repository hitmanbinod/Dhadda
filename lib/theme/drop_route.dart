import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'page_transition.dart';

/// A page that opens out of one point, such as the drop it was picked from.
/// It closes as every other page does.
class DropRoute<T> extends MaterialPageRoute<T> {
  DropRoute({required this.origin, this.onShown, required super.builder});

  /// Where it opens, on the screen.
  final Offset origin;

  /// The page covers the screen now, or was closed before it did.
  final VoidCallback? onShown;

  bool _shown = false;

  @override
  Duration get transitionDuration => super.transitionDuration == Duration.zero
      ? Duration.zero
      : const Duration(milliseconds: 380);

  @override
  TickerFuture didPush() => super.didPush()
    ..whenCompleteOrCancel(() {
      _shown = true;
      onShown?.call();
    });

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final opening =
        !_shown &&
        !animation.isCompleted &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    // One tree in both states, so the page keeps its state.
    return super.buildTransitions(
      context,
      opening ? kAlwaysCompleteAnimation : animation,
      secondaryAnimation,
      ClipPath(
        clipBehavior: opening ? Clip.antiAlias : Clip.none,
        clipper: opening ? _Out(origin, animation) : null,
        child: child,
      ),
    );
  }
}

class _Out extends CustomClipper<Path> {
  _Out(this.origin, this.animation) : super(reclip: animation);

  final Offset origin;
  final Animation<double> animation;

  @override
  Path getClip(Size size) {
    final far = Offset(
      math.max(origin.dx, size.width - origin.dx),
      math.max(origin.dy, size.height - origin.dy),
    ).distance;
    const curve = CriticallyDampedCurve(6);
    return Path()..addOval(
      Rect.fromCircle(
        center: origin,
        radius: far * curve.transform(animation.value.clamp(0.0, 1.0)),
      ),
    );
  }

  @override
  bool shouldReclip(_Out old) => old.origin != origin;
}
