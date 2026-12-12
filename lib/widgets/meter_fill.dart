import 'package:flutter/material.dart';

import '../theme/tokens.g.dart';

/// Animates a 0..1 meter. The first time a meter (by [meterKey]) shows data
/// in this app session it fills from empty; afterwards it eases to each new
/// value. A rebuild, a scroll or a return to the tab never replays the fill,
/// because the key is remembered in memory.
///
/// The caller picks status colour from the target [value]; [builder] only
/// receives the value to draw right now. Under reduced motion it draws
/// [value] directly, so the meter shows its final fill.
class MeterFill extends StatefulWidget {
  const MeterFill({
    super.key,
    required this.meterKey,
    required this.value,
    required this.builder,
  });

  final String meterKey;
  final double value;
  final Widget Function(BuildContext context, double shown) builder;

  static Duration get firstFill =>
      Duration(milliseconds: DesignTokens.motionMeterFirstFill.round());
  static Duration get ease =>
      Duration(milliseconds: DesignTokens.motionMeterEase.round());

  static final Set<String> _filled = <String>{};

  /// Tests: forget which meters have already played their first fill.
  @visibleForTesting
  static void resetForTest() => _filled.clear();

  @override
  State<MeterFill> createState() => _MeterFillState();
}

class _MeterFillState extends State<MeterFill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
  );
  double _from = 0;
  late double _to = widget.value;
  bool _started = false;

  double get _shown {
    if (!_c.isAnimating) return _to;
    final t = Curves.easeOutCubic.transform(_c.value.clamp(0.0, 1.0));
    return _from + (_to - _from) * t;
  }

  void _run(double from, double to, Duration duration) {
    _from = from;
    _to = to;
    _c
      ..duration = duration
      ..value = 0;
    _c.animateTo(1, duration: duration, curve: Curves.linear);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final first = !MeterFill._filled.contains(widget.meterKey);
    MeterFill._filled.add(widget.meterKey);
    if (first && !reduce && widget.value > 0) {
      _run(0, widget.value, MeterFill.firstFill);
    }
  }

  @override
  void didUpdateWidget(MeterFill old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final from = _shown;
    if (reduce) {
      _c.stop();
      _to = widget.value;
      return;
    }
    MeterFill._filled.add(widget.meterKey);
    _run(from, widget.value, MeterFill.ease);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => widget.builder(context, _shown),
    );
  }
}
