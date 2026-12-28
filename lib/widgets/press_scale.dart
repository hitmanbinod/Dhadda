import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Shrinks [child] the instant a pointer lands and springs it back on release.
///
/// Springs start from the live scale and carry its velocity, so a quick
/// tap-release-tap is interrupted smoothly instead of restarting. Moving the
/// pointer past the touch slop (a scroll) releases it. It only listens, so
/// the child's own tap handling is untouched. Off under reduced motion.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.97,
    this.enabled = true,
  });

  final Widget child;
  final double pressedScale;

  /// Off for content whose own parts are pressed, not the whole.
  final bool enabled;

  /// Apple-style spring from a response (seconds) and damping ratio.
  static SpringDescription spring(double response, [double dampingRatio = 1]) {
    final stiffness = math.pow(2 * math.pi / response, 2).toDouble();
    return SpringDescription(
      mass: 1,
      stiffness: stiffness,
      damping: 4 * math.pi * dampingRatio / response,
    );
  }

  static final SpringDescription _down = spring(0.15);
  static final SpringDescription _up = spring(0.35);

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  Offset? _downAt;

  void _to(double target, SpringDescription spring) {
    _scale.animateWith(
      SpringSimulation(spring, _scale.value, target, _scale.velocity),
    );
  }

  void _press(PointerDownEvent e) {
    if (!widget.enabled) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
    _downAt = e.position;
    _to(widget.pressedScale, PressScale._down);
  }

  void _release() {
    if (_downAt == null) return;
    _downAt = null;
    _to(1, PressScale._up);
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _press,
      onPointerMove: (e) {
        final start = _downAt;
        if (start != null && (e.position - start).distance > kTouchSlop) {
          _release();
        }
      },
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: AnimatedBuilder(
        animation: _scale,
        builder: (context, child) =>
            Transform.scale(scale: _scale.value, child: child),
        child: widget.child,
      ),
    );
  }
}
