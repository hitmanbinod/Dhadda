import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'balance_card.dart';
import 'rolling_amount.dart';
import 'money_label.dart';
import 'press_scale.dart';
import 'tab_carry.dart';

/// One column of a [StatStrip].
class StatItem {
  const StatItem(
    this.label,
    this.value,
    this.color, {
    this.negative = false,
    this.empty = false,
    this.onTap,
    this.hint,
  });

  /// There is no figure to show: the cell reads "—".
  final bool empty;

  /// Makes the whole cell a button.
  final VoidCallback? onTap;

  /// Where [onTap] leads, read after the figure ("opens History").
  final String? hint;

  final String label;

  /// Magnitude; [negative] draws the minus sign in front of the symbol.
  final double value;
  final Color color;
  final bool negative;
}

/// The date cell a [StatStrip] can slide in from the left: [label] (short
/// weekday) over [value] (day and month). [dir] is the way the date flips
/// when it changes: 1 when the list scrolls down (new text rises from below),
/// -1 when it scrolls up.
class StatLeading {
  const StatLeading({
    required this.label,
    required this.value,
    this.dir = 1,
  });

  final String label;
  final String value;
  final int dir;
}

/// One bar of equal money columns with hairline dividers. Home (Spent,
/// Income, Lent out), History (Spent, Income, Net) and a group's page all use
/// it, so the bars always share one size. Its items take the `bar` colours
/// ([AppColors.barInk], `barSpent`, `barIncome`); set into Home's balance card
/// ([StatStrip.onHero]) the `hero` ones.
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
///
/// A cell with [StatItem.onTap] is a button, and a tap on it opens rather than
/// replays its glide.
///
/// Set into another card (the Insights summary) it is [StatStrip.onBar]: the
/// same cells and dividers on the panel it is given, without a bar of its own.
///
/// A strip given a [leading] cell and a [morph] animation can slide that cell
/// in from the left: at 0 the [items] fill the slots, at 1 every cell has
/// moved one slot to the right, the date [leading] has taken the first slot
/// and the last item has slid out past the edge, fading. The dividers never
/// move and the strip keeps one height. History uses it for its pinned totals
/// card (see [MorphingStatStrip]).
class StatStrip extends StatelessWidget {
  const StatStrip({
    super.key,
    required this.items,
    this.masked = false,
    this.leading,
    this.morph,
    this.fitItems,
  }) : _place = _Place.own;

  /// The money bar set into the balance card: on its dark panel, a little
  /// lower and with less room at the sides of a cell.
  const StatStrip.onHero({super.key, required this.items, this.masked = false})
    : leading = null,
      morph = null,
      fitItems = null,
      _place = _Place.hero;

  /// The figures of a [HeroCard.bar], on its panel.
  const StatStrip.onBar({super.key, required this.items, this.masked = false})
    : leading = null,
      morph = null,
      fitItems = null,
      _place = _Place.panel;

  final List<StatItem> items;

  final _Place _place;

  /// The extra first cell (a date) that slides in as [morph] runs to 1.
  final StatLeading? leading;

  /// 0 = items in their slots, 1 = shifted one slot right. Needs [leading].
  final Animation<double>? morph;

  /// The amounts that decide the shared font size, when they differ from the
  /// shown [items] (so a day's smaller figures never change the size).
  final List<StatItem>? fitItems;

  /// Hides every amount (Home's hide-balance eye).
  final bool masked;

  @override
  Widget build(BuildContext context) {
    final on = _On(AppColors.of(context), _place);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final strip = LayoutBuilder(
        builder: (context, constraints) {
          final stripWidth = constraints.maxWidth;
          final cell = (stripWidth - (items.length - 1)) / items.length;
          final avail = cell - 2 * _padH;
          final value = _valueStyle.inFont(context);
          final fit = _fitScale(avail, fitItems ?? items, value);
          // The floor applies only where a glide can take over.
          final glide = !reduce && !masked;
          final scale = glide
              ? (fit < DesignTokens.motionGlideMinScale
                    ? DesignTokens.motionGlideMinScale
                    : fit)
              : fit;
          final metrics = _Metrics.of(value);
          final lead = leading;
          final morph = this.morph;
          if (lead != null && morph != null) {
            return _morphed(
              on,
              cell,
              scale,
              avail > 0 ? avail : 0,
              glide,
              metrics,
              lead,
              morph,
              value,
            );
          }
          return Row(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    height: DesignTokens.homeSectionsStatsDividerHeight,
                    color: on.line,
                  ),
                Expanded(
                  child: _StatCell(
                    item: items[i],
                    scale: scale,
                    viewWidth: avail > 0 ? avail : 0,
                    textWidth: masked || items[i].empty
                        ? 0
                        : _textWidth(items[i], value, scale),
                    glide: glide,
                    masked: masked,
                    metrics: metrics,
                    on: on,
                  ),
                ),
              ],
            ],
          );
        },
    );
    if (_place != _Place.own) return strip;
    return HeroCard.bar(
      child: ClipRRect(
        borderRadius: AppShape.of(context).panelRadius,
        // A bar whose figures change as a list scrolls redraws only them,
        // not the gradient behind them.
        child: morph == null ? strip : RepaintBoundary(child: strip),
      ),
    );
  }

  /// The morphing layout: one Stack so every cell is a translation of its own
  /// slot (no relayout per frame), dividers fixed between the slots.
  Widget _morphed(
    _On on,
    double cell,
    double scale,
    double viewWidth,
    bool glide,
    _Metrics metrics,
    StatLeading lead,
    Animation<double> morph,
    TextStyle value,
  ) {
    final pitch = cell + 1;
    Widget slotted({
      required int base,
      required Widget child,
      required double Function(double p) opacity,
      required bool Function(double p) excluded,
    }) {
      return Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: cell,
          child: AnimatedBuilder(
            animation: morph,
            child: child,
            builder: (context, child) {
              final p = morph.value;
              final o = opacity(p);
              return Transform.translate(
                offset: Offset((base + p) * pitch, 0),
                child: ExcludeSemantics(
                  excluding: excluded(p),
                  child: o >= 1 ? child : Opacity(opacity: o, child: child),
                ),
              );
            },
          ),
        ),
      );
    }

    Widget divider(int k) => Positioned(
      left: cell + k * pitch,
      top: 0,
      bottom: 0,
      width: 1,
      child: Center(
        child: Container(
          width: 1,
          height: DesignTokens.homeSectionsStatsDividerHeight,
          color: on.line,
        ),
      ),
    );

    Widget statCell(StatItem item) => _StatCell(
      item: item,
      scale: scale,
      viewWidth: viewWidth,
      textWidth: masked ? 0 : _textWidth(item, value, scale),
      glide: glide,
      masked: masked,
      metrics: metrics,
      on: on,
      // Pinned, the figures change with every day scrolled past: a glide
      // replayed each time would keep the card moving for seconds.
      holdGlide: morph,
    );

    final last = items.length - 1;
    return ClipRect(
      child: SizedBox(
        width: cell * items.length + (items.length - 1),
        child: Stack(
          children: [
            slotted(
              base: -1,
              child: _DateCell(
                leading: lead,
                scale: scale,
                metrics: metrics,
                on: on,
              ),
              opacity: (p) => p,
              excluded: (p) => p < 0.5,
            ),
            for (var i = 0; i < items.length; i++)
              slotted(
                base: i,
                child: statCell(items[i]),
                // The last cell fades out as it slides past the edge.
                opacity: i == last ? (p) => 1 - p : (p) => 1,
                excluded: i == last ? (p) => p >= 0.5 : (p) => false,
              ),
            divider(0),
            divider(1),
          ],
        ),
      ),
    );
  }

  static String _prefix(StatItem item) =>
      '${item.negative ? '−' : ''}${displaySymbol()} ';

  /// The text of one amount exactly as the cell draws it (minus, symbol, a
  /// space, tabular number), or the masked dots.
  String _text(StatItem item) => item.empty
      ? '—'
      : masked
      ? hiddenMoney()
      : '${_prefix(item)}${moneyNumber(item.value)}';

  /// Width of the amount at [scale], measured with the same one-line,
  /// unscaled text path as [RollingAmount] and [MoneyText].
  static double _textWidth(StatItem item, TextStyle base, double scale) {
    final style = base.copyWith(fontSize: (base.fontSize ?? 17) * scale);
    return _widthOf(
      TextSpan(
        text: _prefix(item),
        style: style,
        children: [
          TextSpan(
            text: moneyNumber(item.value),
            style: style.copyWith(fontFeatures: AppType.tabular),
          ),
        ],
      ),
    );
  }

  /// Widths already measured. History's pinned bar asks for the same few again
  /// with every day that scrolls past. Emptied when fonts load.
  static final Map<TextSpan, double> _widths = {};
  static bool _watchesFonts = false;

  static double _widthOf(TextSpan text) {
    if (!_watchesFonts) {
      _watchesFonts = true;
      PaintingBinding.instance.systemFonts.addListener(_forgetWidths);
    }
    final known = _widths[text];
    if (known != null) return known;
    final painter = TextPainter(
      text: text,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    if (_widths.length >= 200) _widths.clear();
    return _widths[text] = width;
  }

  static void _forgetWidths() {
    _widths.clear();
    _Metrics._last = null;
  }

  /// One font-size factor (at most 1) for every cell: the widest amount must
  /// fit its cell. The size comes from the target values, so a rolling amount
  /// never makes it jitter.
  double _fitScale(double avail, List<StatItem> sized, TextStyle value) {
    if (sized.isEmpty || avail <= 0) return 1;
    var widest = 0.0;
    for (final item in sized) {
      final width = _widthOf(TextSpan(text: _text(item), style: value));
      if (width > widest) widest = width;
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

  static (TextStyle, _Metrics)? _last;

  factory _Metrics.of(TextStyle value) {
    final last = _last;
    if (last != null && last.$1 == value) return last.$2;
    final painter = TextPainter(
      text: TextSpan(text: '0', style: value),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final m = _Metrics(
      painter.height,
      painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
    );
    painter.dispose();
    _last = (value, m);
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
    required this.on,
    this.holdGlide,
  });

  final _On on;

  /// While this animation is above 0 (the pinned, morphed strip) a value
  /// change does not start a glide.
  final Animation<double>? holdGlide;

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

  /// The strip is pinned (or pinning): figures stay still.
  bool get _held => (widget.holdGlide?.value ?? 0) > 0;

  void _onHold() {
    if (_held && _c.isAnimating) _reset();
  }

  @override
  void initState() {
    super.initState();
    widget.holdGlide?.addListener(_onHold);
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
    if (old.holdGlide != widget.holdGlide) {
      old.holdGlide?.removeListener(_onHold);
      widget.holdGlide?.addListener(_onHold);
    }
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
    widget.holdGlide?.removeListener(_onHold);
    _c.dispose();
    super.dispose();
  }

  void _reset() {
    _c.stop();
    _c.value = 0;
  }

  /// Plays the glide once: hold, move to the end, hold, return.
  void _play({double delayMs = 0}) {
    if (!mounted || !_overflows || !_tickers || _held) return;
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
    if (item.empty) {
      return Text(
        '—',
        textScaler: TextScaler.noScaling,
        style: style.copyWith(color: widget.on.label),
      );
    }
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
    final base = _valueStyle.inFont(context);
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
        onTap: widget.item.onTap == null ? () => _play() : null,
        child: CustomPaint(
          foregroundPainter: _FadePainter(
            progress: _c,
            position: _position,
            hidden: hidden,
            color: widget.on.fade,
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
    final cell = _cellFrame(
      widget.on,
      CarryLabel(
        child: Text(
          widget.item.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _labelStyle(widget.on),
        ),
      ),
      widget.metrics,
      row,
    );
    final open = widget.item.onTap;
    if (open == null) return cell;
    void onTap() => TabCarry.from(context, open);
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: _spoken,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        hoverColor: colors.accent.withValues(alpha: 0.05),
        focusColor: colors.accent.withValues(alpha: 0.10),
        child: PressScale(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.minTap),
            child: cell,
          ),
        ),
      ),
    );
  }

  /// What TalkBack reads for a cell that is a button.
  String get _spoken {
    final item = widget.item;
    final value = item.empty
        ? 'nothing'
        : widget.masked
        ? 'amount hidden'
        : '${item.negative ? '−' : ''}${money(item.value)}';
    return [item.label, value, ?item.hint].join(', ');
  }
}

/// The one cell frame: 14sp label over the value row, same padding and gap in
/// every cell of every strip, so a date cell lines up with the money cells.
Widget _cellFrame(_On on, Widget label, _Metrics metrics, Widget value) {
  return Padding(
    padding: EdgeInsets.symmetric(horizontal: _padH, vertical: on.padV),
    child: Column(
      children: [
        label,
        const SizedBox(height: DesignTokens.homeSectionsStatsLabelGap),
        SizedBox(
          height: metrics.height,
          child: Baseline(
            baseline: metrics.baseline,
            baselineType: TextBaseline.alphabetic,
            child: value,
          ),
        ),
      ],
    ),
  );
}

/// Where a strip stands, and so its colours and height.
enum _Place { own, hero, panel }

class _On {
  _On(AppColors colors, _Place place)
    : padV = place == _Place.own ? DesignTokens.homeSectionsStatsPadV : 11,
      label = place == _Place.hero ? colors.heroMute : colors.barMute,
      ink = place == _Place.hero ? colors.heroInk : colors.barInk,
      line = place == _Place.hero ? colors.heroLine : colors.barLine,
      fade = switch (place) {
        // Near enough to the middle of the bar's gradient, where figures are.
        _Place.own => Color.lerp(colors.barTop, colors.bar, 0.7)!,
        _Place.panel => Color.alphaBlend(colors.barPanel, colors.bar),
        _Place.hero => Color.alphaBlend(colors.heroPanel, colors.hero),
      };

  final double padV;
  final Color label;
  final Color ink;
  final Color line;

  /// What a figure too long for its cell fades into.
  final Color fade;
}

const double _padH = 8;

/// The amounts, in every strip.
final TextStyle _valueStyle = AppType.value.copyWith(
  fontFeatures: AppType.tabular,
);

TextStyle _labelStyle(_On on) => AppType.label.copyWith(
  fontSize: DesignTokens.homeSectionsStatsLabelSize,
  color: on.label,
);

/// The date cell: short weekday over day and month, in the same label and
/// value styles (and the same shared scale) as the money cells. A change
/// flips vertically (see [FlipText]).
class _DateCell extends StatelessWidget {
  const _DateCell({
    required this.leading,
    required this.scale,
    required this.metrics,
    required this.on,
  });

  final StatLeading leading;
  final double scale;
  final _Metrics metrics;
  final _On on;

  @override
  Widget build(BuildContext context) {
    final base = _valueStyle.inFont(context);
    final style = base.copyWith(
      color: on.ink,
      fontSize: (base.fontSize ?? 17) * scale,
    );
    return _cellFrame(
      on,
      FlipText(
        leading.label,
        dir: leading.dir,
        style: _labelStyle(on),
        key: const Key('stat-date-label'),
      ),
      metrics,
      OverflowBox(
        alignment: Alignment.center,
        minWidth: 0,
        maxWidth: double.infinity,
        child: FlipText(
          leading.value,
          dir: leading.dir,
          style: style,
          key: const Key('stat-date-value'),
        ),
      ),
    );
  }
}

/// One line of text that flips vertically when it changes: the old text
/// leaves and the new text arrives over [DesignTokens.motionFlipDuration],
/// from below when [dir] is 1 and from above when it is -1, on the app's
/// standard curve. Reduced motion shows the new text at once. The box takes
/// the new text's size, so nothing around it moves.
class FlipText extends StatefulWidget {
  const FlipText(this.text, {super.key, required this.style, this.dir = 1});

  final String text;
  final TextStyle style;
  final int dir;

  @override
  State<FlipText> createState() => _FlipTextState();
}

class _FlipTextState extends State<FlipText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: DesignTokens.motionFlipDuration.round()),
  );
  late final CurvedAnimation _eased = CurvedAnimation(
    parent: _c,
    curve: const Cubic(
      DesignTokens.motionPillCurveX1,
      DesignTokens.motionPillCurveY1,
      DesignTokens.motionPillCurveX2,
      DesignTokens.motionPillCurveY2,
    ),
  );
  String _from = '';
  int _dir = 1;

  @override
  void didUpdateWidget(FlipText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    _from = old.text;
    _dir = widget.dir >= 0 ? 1 : -1;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _c.stop();
      _c.value = 0;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _eased.dispose();
    _c.dispose();
    super.dispose();
  }

  Widget _line(String text) => RichText(
    maxLines: 1,
    textScaler: TextScaler.noScaling,
    text: TextSpan(text: text, style: widget.style.inFont(context)),
  );

  @override
  Widget build(BuildContext context) {
    final rest = Semantics(
      label: widget.text,
      child: ExcludeSemantics(child: _line(widget.text)),
    );
    return AnimatedBuilder(
      animation: _c,
      child: rest,
      builder: (context, rest) {
        if (!_c.isAnimating) return rest!;
        final t = _eased.value;
        return ExcludeSemantics(
          child: ClipRect(
            child: Stack(
              children: [
                FractionalTranslation(
                  translation: Offset(0, _dir * (1 - t)),
                  child: Opacity(opacity: t, child: _line(widget.text)),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  child: FractionalTranslation(
                    translation: Offset(0, -_dir * t),
                    child: Opacity(
                      opacity: 1 - t,
                      child: _line(_from),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A [StatStrip] with a date cell that morphs in and out: [morphed] runs the
/// slide to the right (and back) over [DesignTokens.motionMorphDuration] on
/// `Cubic(0.77, 0, 0.175, 1)`; reduced motion jumps. The controller is the
/// only thing that ticks, inside this widget.
class MorphingStatStrip extends StatefulWidget {
  const MorphingStatStrip({
    super.key,
    required this.items,
    required this.leading,
    required this.morphed,
    this.fitItems,
    this.masked = false,
  });

  final List<StatItem> items;
  final StatLeading leading;
  final bool morphed;
  final List<StatItem>? fitItems;
  final bool masked;

  @override
  State<MorphingStatStrip> createState() => _MorphingStatStripState();
}

class _MorphingStatStripState extends State<MorphingStatStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: DesignTokens.motionMorphDuration.round(),
    ),
    value: widget.morphed ? 1 : 0,
  );
  late final CurvedAnimation _eased = CurvedAnimation(
    parent: _c,
    curve: const Cubic(
      DesignTokens.motionPillCurveX1,
      DesignTokens.motionPillCurveY1,
      DesignTokens.motionPillCurveX2,
      DesignTokens.motionPillCurveY2,
    ),
  );

  @override
  void didUpdateWidget(MorphingStatStrip old) {
    super.didUpdateWidget(old);
    if (old.morphed == widget.morphed) return;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _c.value = widget.morphed ? 1 : 0;
    } else if (widget.morphed) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _eased.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StatStrip(
      items: widget.items,
      fitItems: widget.fitItems,
      masked: widget.masked,
      leading: widget.leading,
      morph: _eased,
    );
  }
}

/// Soft edge fade over the text that is hidden: a gradient of the bar's colour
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
