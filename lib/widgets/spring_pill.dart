import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme/tokens.g.dart';

/// One selection pill that travels between [count] equal cells on a spring
/// (about 12% overshoot, settled in roughly 330 ms). Shared by the floating
/// nav and the segmented control so both feel alike.
///
/// A new target starts from the pill's current position and velocity, so a
/// tap in mid-flight redirects the pill instead of making it jump. Under
/// reduced motion the pill simply snaps to [index]. One cell is centred and
/// never animates.
class SpringPillTrack extends StatefulWidget {
  const SpringPillTrack({
    super.key,
    required this.index,
    required this.count,
    required this.pill,
  });

  final int index;
  final int count;

  /// Painted at one cell's width, full height.
  final Widget pill;

  /// mass 1, stiffness and damping ratio from the motion tokens (450 and
  /// 0.55): overshoot exp(-pi*z/sqrt(1-z^2)) = 12.6%.
  static SpringDescription get spring => SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: DesignTokens.motionSpringStiffness,
    ratio: DesignTokens.motionSpringRatio,
  );

  /// The overshoot beyond the first or last cell is shown only as far as the
  /// track's own padding (a fraction of one cell), so the pill never leaves
  /// the capsule. It is compressed softly (see [softLimit]), not clamped.
  static const double wall = 0.04;

  /// [p] (in cells) with any travel beyond `[0, last]` compressed by a tanh
  /// curve that approaches [wall] smoothly. Inside the track it is the
  /// identity, so middle tabs are unchanged; at the ends the pill's speed
  /// eases to zero instead of meeting a hard stop.
  static double softLimit(double p, double last) {
    if (p >= 0 && p <= last) return p;
    final over = p > last ? p - last : -p;
    final x = math.min(over / wall, 20.0);
    final e = math.exp(2 * x);
    final soft = wall * (e - 1) / (e + 1);
    return p > last ? last + soft : -soft;
  }

  @override
  State<SpringPillTrack> createState() => _SpringPillTrackState();
}

class _SpringPillTrackState extends State<SpringPillTrack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position = AnimationController.unbounded(
    vsync: this,
    value: widget.index.toDouble(),
  );

  /// Where the pill is heading, exact. While the spring runs the pill is at
  /// [_position]; once it stops it is drawn here, which snaps away the last
  /// sub-pixel of travel.
  late double _target = widget.index.toDouble();

  /// Velocity tolerance as a multiple of (distance tolerance x natural
  /// frequency): about 100 px/s on an 80 px cell, under 2 px a frame.
  static const double _velocityFactor = 10;

  /// One cell's width in logical px, from the last layout.
  double _cellPx = 80;

  @override
  void didUpdateWidget(SpringPillTrack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    final from = _position.isAnimating ? _position.value : _target;
    final velocity = _position.isAnimating ? _position.velocity : 0.0;
    _target = widget.index.toDouble();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _position.stop();
      _position.value = _target;
      return;
    }
    // Rest within half a logical pixel of travel (and a speed of the same
    // order): the default tolerance keeps scheduling invisible frames for
    // another ~350 ms.
    final distance = DesignTokens.motionSpringSettlePx / _cellPx;
    final omega = math.sqrt(DesignTokens.motionSpringStiffness);
    _position.animateWith(
      SpringSimulation(
        SpringPillTrack.spring,
        from,
        _target,
        velocity,
        tolerance: Tolerance(
          distance: distance,
          velocity: distance * omega * _velocityFactor,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count < 1) return const SizedBox.shrink();
    final cell = FractionallySizedBox(
      widthFactor: 1 / widget.count,
      heightFactor: 1,
      child: widget.pill,
    );
    if (widget.count == 1) return Align(child: cell);
    final last = (widget.count - 1).toDouble();
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite) {
          _cellPx = constraints.maxWidth / widget.count;
        }
        return AnimatedBuilder(
          animation: _position,
          child: cell,
          builder: (context, child) {
            final raw = _position.isAnimating ? _position.value : _target;
            final p = SpringPillTrack.softLimit(raw, last);
            return Align(
              alignment: Alignment(-1 + 2 * p / last, 0),
              child: child,
            );
          },
        );
      },
    );
  }
}
