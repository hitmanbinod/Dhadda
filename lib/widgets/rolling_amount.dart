import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'money_text.dart';
import 'tab_carry.dart';

/// A money value that rolls when it changes. At rest it IS a [MoneyText]
/// (same size, same baseline, same glyphs). Only while a change animates
/// does it swap to a per-character row in which the slots that differ roll
/// vertically: up when the amount grew, down when it shrank, in one beat
/// with no overshoot. The row is built from the same [RichText] pieces
/// (same style, no text scaling, one line) so nothing jumps at either end.
///
/// First build, reduced motion and any change that keeps the text the same
/// show at once. One [Semantics] label carries the final text.
class RollingAmount extends StatefulWidget {
  const RollingAmount({
    super.key,
    required this.value,
    required this.digitsStyle,
    this.symbol,
    this.semanticsLabel,
    this.negative = false,
  });

  final double value;
  final TextStyle digitsStyle;
  final String? symbol;
  final String? semanticsLabel;
  final bool negative;

  @override
  State<RollingAmount> createState() => _RollingAmountState();
}

class _RollingAmountState extends State<RollingAmount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _roll =
      AnimationController(
        vsync: this,
        duration: Duration(
          milliseconds: DesignTokens.motionRollDuration.round(),
        ),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) setState(() {});
      });

  /// The share of [_roll] spent waiting for the page to come into view.
  double _wait = 0;
  double get _eased => Curves.easeOutCubic.transform(
    ((_roll.value - _wait) / (1 - _wait)).clamp(0.0, 1.0),
  );

  late String _to;
  String _from = '';
  bool _up = true;

  @override
  void initState() {
    super.initState();
    // Eager: a lazy initialiser would read the NEW value on first update.
    _to = moneyNumber(widget.value);
  }

  @override
  void didUpdateWidget(RollingAmount old) {
    super.didUpdateWidget(old);
    final next = moneyNumber(widget.value);
    if (next == _to) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _up = widget.value >= old.value;
    _from = _to;
    _to = next;
    if (reduce) {
      _roll.stop();
      _roll.value = 0;
    } else {
      // Carried in, it rolls with the flying name and lands with it.
      final (wait, roll) =
          TabCarry.arrival(context) ?? (0.0, DesignTokens.motionRollDuration);
      _wait = wait / (wait + roll);
      _roll
        ..duration = Duration(milliseconds: (wait + roll).round())
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final money = MoneyText(
      value: widget.value,
      digitsStyle: widget.digitsStyle,
      symbol: widget.symbol,
      semanticsLabel: widget.semanticsLabel,
      negative: widget.negative,
    );
    if (!_roll.isAnimating) return money;
    // Built once for the whole roll; from frame to frame only the changing
    // digits move, in their own layer.
    return Semantics(
      label:
          widget.semanticsLabel ??
          '${displaySymbol(widget.symbol)} ${moneyNumber(widget.value)}',
      child: ExcludeSemantics(child: RepaintBoundary(child: _rolling(context))),
    );
  }

  Widget _rolling(BuildContext context) {
    final style = widget.digitsStyle.inFont(context);
    final numberStyle = style.copyWith(fontFeatures: AppType.tabular);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (widget.negative) _glyph('\u2212', style),
        _glyph('${widget.symbol ?? displaySymbol()} ', style),
        ..._slots(numberStyle),
      ],
    );
  }

  /// Same text path as [MoneyText]: a one-line [RichText], never scaled.
  static Widget _glyph(String text, TextStyle style) => RichText(
    maxLines: 1,
    text: TextSpan(text: text, style: style),
  );

  /// One entry per character of the new text. The whole part is aligned on
  /// its right edge against the old text (a changed units digit rolls and the
  /// tens beside it stay put); the decimals are aligned on the point. A change
  /// between whole and decimal therefore rolls only the digits that differ.
  List<Widget> _slots(TextStyle style) {
    final to = _to.split('');
    final from = _from.split('');
    final toDot = to.indexOf('.');
    final fromDot = from.indexOf('.');
    final toInt = toDot < 0 ? to.length : toDot;
    final fromInt = fromDot < 0 ? from.length : fromDot;
    String? before(int i) {
      if (i < toInt) {
        final j = fromInt - (toInt - i);
        return j >= 0 ? from[j] : null;
      }
      // The point and the decimals: same distance from the point.
      final j = fromInt + (i - toInt);
      return j < from.length ? from[j] : null;
    }

    return [for (var i = 0; i < to.length; i++) _slot(style, to[i], before(i))];
  }

  Widget _climb(double Function(double t) at, Widget glyph) => AnimatedBuilder(
    animation: _roll,
    child: glyph,
    builder: (context, glyph) =>
        FractionalTranslation(translation: Offset(0, at(_eased)), child: glyph),
  );

  Widget _slot(TextStyle style, String now, String? before) {
    if (before == now) return _glyph(now, style);
    // Growing: the old glyph leaves upward and the new one climbs in from
    // below. Shrinking: the mirror image.
    final dir = _up ? 1.0 : -1.0;
    return ClipRect(
      child: Stack(
        children: [
          // The new glyph sizes the slot.
          _climb((t) => dir * (1 - t), _glyph(now, style)),
          if (before != null)
            Positioned(
              left: 0,
              top: 0,
              child: _climb((t) => -dir * t, _glyph(before, style)),
            ),
        ],
      ),
    );
  }
}
