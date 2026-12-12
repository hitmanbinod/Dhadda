import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'money_text.dart';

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
  late final AnimationController _roll = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: DesignTokens.motionRollDuration.round(),
    ),
  );
  late final CurvedAnimation _eased = CurvedAnimation(
    parent: _roll,
    curve: Curves.easeOutCubic,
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
      _roll.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _eased.dispose();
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
    return AnimatedBuilder(
      animation: _roll,
      child: money,
      builder: (context, rest) {
        if (!_roll.isAnimating) return rest!;
        return Semantics(
          label:
              widget.semanticsLabel ??
              '${displaySymbol(widget.symbol)} ${moneyNumber(widget.value)}',
          child: ExcludeSemantics(child: _rolling(context)),
        );
      },
    );
  }

  Widget _rolling(BuildContext context) {
    final colors = AppColors.of(context);
    final style = widget.digitsStyle;
    final symbolStyle = style.copyWith(
      fontSize: (style.fontSize ?? 16) * 0.62,
      fontWeight: FontWeight.w500,
      color: colors.textSecondary,
      fontFeatures: const <FontFeature>[],
    );
    final numberStyle = style.copyWith(fontFeatures: AppType.tabular);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (widget.negative) _glyph('\u2212', style),
        _glyph('${widget.symbol ?? displaySymbol()} ', symbolStyle),
        ..._slots(numberStyle),
      ],
    );
  }

  /// Same text path as [MoneyText]: a one-line [RichText], never scaled.
  static Widget _glyph(String text, TextStyle style) => RichText(
    maxLines: 1,
    text: TextSpan(text: text, style: style),
  );

  /// One entry per character of the new text, right-aligned against the old
  /// text so a changed units digit rolls and the tens beside it stay put.
  List<Widget> _slots(TextStyle style) {
    final to = _to.split('');
    final from = _from.split('');
    return [
      for (var i = 0; i < to.length; i++)
        _slot(
          style,
          to[i],
          (to.length - 1 - i) < from.length
              ? from[from.length - 1 - (to.length - 1 - i)]
              : null,
        ),
    ];
  }

  Widget _slot(TextStyle style, String now, String? before) {
    if (before == now) return _glyph(now, style);
    final t = _eased.value;
    // Growing: the old glyph leaves upward and the new one climbs in from
    // below. Shrinking: the mirror image.
    final dir = _up ? 1.0 : -1.0;
    return ClipRect(
      child: Stack(
        children: [
          // The new glyph sizes the slot.
          FractionalTranslation(
            translation: Offset(0, dir * (1 - t)),
            child: _glyph(now, style),
          ),
          if (before != null)
            Positioned(
              left: 0,
              top: 0,
              child: FractionalTranslation(
                translation: Offset(0, -dir * t),
                child: _glyph(before, style),
              ),
            ),
        ],
      ),
    );
  }
}
