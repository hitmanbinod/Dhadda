import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'rolling_amount.dart';
import 'money_label.dart';

/// One column of a [StatStrip].
class StatItem {
  const StatItem(this.label, this.value, this.color, {this.negative = false});

  final String label;

  /// Magnitude; [negative] draws the minus sign in front of the symbol.
  final double value;
  final Color color;
  final bool negative;
}

/// One card of equal money columns with hairline dividers. Home (Spent,
/// Income, Lent out), History (Spent, Income, Net) and a group's page all use
/// it, so the bars always share one size.
///
/// The cells of one strip scale TOGETHER: the widest amount decides one shared
/// font size, never below [DesignTokens.motionGlideMinScale] of the normal
/// size, and nothing is scaled while every amount fits. A cell whose amount
/// still does not fit at that floor glides: it starts at the beginning of the
/// number, holds, moves to the end, holds and returns, once, when the strip
/// becomes visible, when its amount changes (after the number roll) and when
/// tapped. Cells that fit stay centred and still. Reduced motion shrinks the
/// text until everything fits and never glides; the hidden-balance form never
/// glides. The value row has one height and one baseline at every scale.
class StatStrip extends StatelessWidget {
  const StatStrip({super.key, required this.items, this.masked = false});

  final List<StatItem> items;

  /// Hides every amount (Home's hide-balance eye).
  final bool masked;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AppCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stripWidth = constraints.maxWidth;
          final cell = (stripWidth - (items.length - 1)) / items.length;
          final avail = cell - 2 * Spacing.lg;
          final fit = _fitScale(avail);
          // The floor applies only where a glide can take over.
          final glide = !reduce && !masked;
          final scale = glide
              ? (fit < DesignTokens.motionGlideMinScale
                    ? DesignTokens.motionGlideMinScale
                    : fit)
              : fit;
          final metrics = _Metrics.of();
          return Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    height: DesignTokens.homeSectionsStatsDividerHeight,
                    color: colors.hairline,
                  ),
                Expanded(
                  child: _StatCell(
                    item: items[i],
                    scale: scale,
                    viewWidth: avail > 0 ? avail : 0,
                    textWidth: masked
                        ? 0
                        : _textWidth(items[i], AppType.statValue, scale),
                    glide: glide,
                    masked: masked,
                    metrics: metrics,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static String _prefix(StatItem item) =>
      '${item.negative ? '−' : ''}${displaySymbol()} ';

  /// The text of one amount exactly as the cell draws it (minus, symbol, a
  /// space, tabular number), or the masked dots.
  String _text(StatItem item) =>
      masked ? hiddenMoney() : '${_prefix(item)}${moneyNumber(item.value)}';

  /// Width of the amount at [scale], measured with the same one-line,
  /// unscaled text path as [RollingAmount] and [MoneyText].
  static double _textWidth(StatItem item, TextStyle base, double scale) {
    final style = base.copyWith(fontSize: (base.fontSize ?? 17) * scale);
    final painter = TextPainter(
      text: TextSpan(
        text: _prefix(item),
        style: style,
        children: [
          TextSpan(
            text: moneyNumber(item.value),
            style: style.copyWith(fontFeatures: AppType.tabular),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final w = painter.width;
    painter.dispose();
    return w;
  }

  /// One font-size factor (at most 1) for every cell: the widest amount must
  /// fit its cell. The size comes from the target values, so a rolling amount
  /// never makes it jitter.
  double _fitScale(double avail) {
    if (items.isEmpty || avail <= 0) return 1;
    var widest = 0.0;
    for (final item in items) {
      final painter = TextPainter(
        text: TextSpan(text: _text(item), style: AppType.statValue),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest <= avail ? 1 : avail / widest;
  }
}

/// Height and baseline of the value row at the normal size: every scale keeps
/// them, so the rows below never move.
class _Metrics {
  const _Metrics(this.height, this.baseline);

  final double height;
  final double baseline;

  factory _Metrics.of() {
    final painter = TextPainter(
      text: const TextSpan(text: '0', style: AppType.statValue),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final m = _Metrics(
      painter.height,
      painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    );
    painter.dispose();
    return m;
  }
}

class _StatCell extends StatefulWidget {
  const _StatCell({
    required this.item,
    required this.scale,
    required this.viewWidth,
    required this.textWidth,
    required this.glide,
    required this.masked,
    required this.metrics,
  });

  final StatItem item;
  final double scale;
  final double viewWidth;
  final double textWidth;
  final bool glide;
  final bool masked;
  final _Metrics metrics;

  @override
  State<_StatCell> createState() => _StatCellState();
}

class _StatCellState extends State<_StatCell>
    with SingleTickerProviderStateMixin {
  static const _curve = Cubic(
    DesignTokens.motionGlideCurveX1,
    DesignTokens.motionGlideCurveY1,
    DesignTokens.motionGlideCurveX2,
    DesignTokens.motionGlideCurveY2,
  );

  late final AnimationController _c = AnimationController(vsync: this);
  double _delayMs = 0;
  bool _tickers = true;
  double _moveMs = 0;

  double get _hidden => widget.textWidth - widget.viewWidth;
  bool get _overflows => widget.glide && !widget.masked && _hidden > 0.5;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = TickerMode.valuesOf(context).enabled;
    if (on == _tickers) return;
    _tickers = on;
    if (on) {
      _play();
    } else {
      _reset();
    }
  }

  @override
  void didUpdateWidget(_StatCell old) {
    super.didUpdateWidget(old);
    final oldOverflow =
        old.glide && !old.masked && old.textWidth - old.viewWidth > 0.5;
    if (old.item.value != widget.item.value || oldOverflow != _overflows) {
      _reset();
      // After the number has rolled to its new value (the wait is part of the
      // same animation: no timer to leave pending).
      if (_overflows) {
        _play(delayMs: DesignTokens.motionRollDuration + 60);
      }
    } else if (!_overflows) {
      _reset();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _reset() {
    _c.stop();
    _c.value = 0;
  }

  /// Plays the glide once: hold, move to the end, hold, return.
  void _play({double delayMs = 0}) {
    if (!mounted || !_overflows || !_tickers) return;
    _delayMs = delayMs;
    _moveMs = (_hidden * DesignTokens.motionGlideMsPerDp).clamp(
      DesignTokens.motionGlideMinMove,
      double.infinity,
    );
    final total =
        _delayMs +
        DesignTokens.motionGlideHoldStart +
        _moveMs +
        DesignTokens.motionGlideHoldEnd +
        _moveMs * DesignTokens.motionGlideBackFactor;
    _c.duration = Duration(milliseconds: total.round());
    _c.forward(from: 0);
  }

  /// 0 at the beginning of the number, 1 at its end.
  double _position() {
    if (_moveMs <= 0) return 0;
    final back = _moveMs * DesignTokens.motionGlideBackFactor;
    final total =
        _delayMs +
        DesignTokens.motionGlideHoldStart +
        _moveMs +
        DesignTokens.motionGlideHoldEnd +
        back;
    final t = _c.value * total - _delayMs;
    final out = DesignTokens.motionGlideHoldStart;
    if (t < out) return 0;
    if (t < out + _moveMs) return _curve.transform((t - out) / _moveMs);
    final away = out + _moveMs + DesignTokens.motionGlideHoldEnd;
    if (t < away) return 1;
    return 1 - _curve.transform(((t - away) / back).clamp(0.0, 1.0));
  }

  Widget _value(TextStyle style) {
    final item = widget.item;
    if (widget.masked) {
      return MoneyLabel(
        hiddenMoney(),
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: style,
      );
    }
    return RollingAmount(
      value: item.value,
      digitsStyle: style,
      negative: item.negative,
      semanticsLabel: '${item.negative ? '−' : ''}${money(item.value)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final base = AppType.statValue;
    final style = base.copyWith(
      color: widget.item.color,
      fontSize: (base.fontSize ?? 17) * widget.scale,
    );
    final Widget row;
    if (_overflows) {
      final hidden = _hidden;
      row = GestureDetector(
        key: const Key('stat-glide'),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _play(),
        child: CustomPaint(
          foregroundPainter: _FadePainter(
            progress: _c,
            position: _position,
            hidden: hidden,
            color: colors.card,
          ),
          child: ClipRect(
            child: AnimatedBuilder(
              animation: _c,
              child: _value(style),
              builder: (context, child) => OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: 0,
                maxWidth: double.infinity,
                child: Transform.translate(
                  offset: Offset(-hidden * _position(), 0),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      // Never clips or complains about a hair of float error.
      row = OverflowBox(
        alignment: Alignment.center,
        minWidth: 0,
        maxWidth: double.infinity,
        child: _value(style),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: DesignTokens.homeSectionsStatsPadV,
      ),
      child: Column(
        children: [
          Text(
            widget.item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: DesignTokens.homeSectionsStatsLabelSize,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: DesignTokens.homeSectionsStatsLabelGap),
          SizedBox(
            height: widget.metrics.height,
            child: Baseline(
              baseline: widget.metrics.baseline,
              baselineType: TextBaseline.alphabetic,
              child: row,
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft edge fade over the text that is hidden: a gradient of the card colour
/// (no shader mask, no layer), only where text is cut off.
class _FadePainter extends CustomPainter {
  _FadePainter({
    required this.progress,
    required this.position,
    required this.hidden,
    required this.color,
  }) : super(repaint: progress);

  final Listenable progress;
  final double Function() position;
  final double hidden;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const fade = DesignTokens.motionGlideFade;
    final offset = hidden * position();
    final left = (offset / fade).clamp(0.0, 1.0);
    final right = ((hidden - offset) / fade).clamp(0.0, 1.0);
    if (left > 0) {
      final rect = Rect.fromLTWH(0, 0, fade, size.height);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              color.withValues(alpha: left),
              color.withValues(alpha: 0),
            ],
          ).createShader(rect),
      );
    }
    if (right > 0) {
      final rect = Rect.fromLTWH(size.width - fade, 0, fade, size.height);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              color.withValues(alpha: 0),
              color.withValues(alpha: right),
            ],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(_FadePainter old) =>
      old.hidden != hidden || old.color != color;
}
