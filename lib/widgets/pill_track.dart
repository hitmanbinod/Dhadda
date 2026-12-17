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
///
/// [index] may be -1 (no selection): the pill then fades out in place over
/// 150 ms, and fades back in on the next pick without gliding from where it
/// was.
class PillTrack extends StatefulWidget {
  const PillTrack({
    super.key,
    required this.index,
    required this.count,
    required this.pill,
  });

  /// Selected cell, or -1 for none.
  final int index;
  final int count;

  /// Painted at one cell's width, full height.
  final Widget pill;

  static Duration get slide =>
      Duration(milliseconds: DesignTokens.motionPillSlide.round());

  /// Fade of the pill when the selection is cleared or restored.
  static const Duration fade = Duration(milliseconds: 150);

  static Curve get curve => const Cubic(
    DesignTokens.motionPillCurveX1,
    DesignTokens.motionPillCurveY1,
    DesignTokens.motionPillCurveX2,
    DesignTokens.motionPillCurveY2,
  );

  @override
  State<PillTrack> createState() => _PillTrackState();
}

class _PillTrackState extends State<PillTrack> {
  /// Cell the pill sits on while hidden (the last real selection).
  late int _rest = widget.index < 0 ? 0 : widget.index;

  /// True for the rebuild that restores a hidden pill: it appears in place.
  bool _snap = false;

  @override
  void didUpdateWidget(PillTrack old) {
    super.didUpdateWidget(old);
    _snap = old.index < 0 && widget.index >= 0;
    if (widget.index >= 0) _rest = widget.index;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count < 1) return const SizedBox.shrink();
    final cell = FractionallySizedBox(
      widthFactor: 1 / widget.count,
      heightFactor: 1,
      child: widget.pill,
    );
    final visible = widget.index >= 0;
    if (widget.count == 1) {
      return Align(
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: Motion.of(context, PillTrack.fade),
          child: cell,
        ),
      );
    }
    return AnimatedAlign(
      duration: _snap ? Duration.zero : Motion.of(context, PillTrack.slide),
      curve: PillTrack.curve,
      alignment: Alignment(-1 + 2 * _rest / (widget.count - 1), 0),
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: Motion.of(context, PillTrack.fade),
        child: cell,
      ),
    );
  }
}
