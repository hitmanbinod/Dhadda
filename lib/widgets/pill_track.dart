import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/tokens.g.dart';

/// One selection pill that glides between [count] equal cells: 300 ms on a
/// strong ease-in-out with no overshoot, the same motion as the release
/// build's bottom nav. Shared by the floating nav and every segmented
/// control so they all move alike.
///
/// A new target starts from wherever the pill is, so a tap in mid-flight
/// redirects it instead of making it jump. Under reduced motion the pill
/// snaps. One cell is centred and never animates.
class PillTrack extends StatelessWidget {
  const PillTrack({
    super.key,
    required this.index,
    required this.count,
    required this.pill,
  });

  final int index;
  final int count;

  /// Painted at one cell's width, full height.
  final Widget pill;

  static Duration get slide =>
      Duration(milliseconds: DesignTokens.motionPillSlide.round());

  static Curve get curve => const Cubic(
    DesignTokens.motionPillCurveX1,
    DesignTokens.motionPillCurveY1,
    DesignTokens.motionPillCurveX2,
    DesignTokens.motionPillCurveY2,
  );

  @override
  Widget build(BuildContext context) {
    if (count < 1) return const SizedBox.shrink();
    final cell = FractionallySizedBox(
      widthFactor: 1 / count,
      heightFactor: 1,
      child: pill,
    );
    if (count == 1) return Align(child: cell);
    return AnimatedAlign(
      duration: Motion.of(context, slide),
      curve: curve,
      alignment: Alignment(-1 + 2 * index / (count - 1), 0),
      child: cell,
    );
  }
}
