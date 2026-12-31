import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'category_tile.dart';
import 'money_label.dart';
import 'selection_fill.dart';

/// Shared category row: a 40dp category tile, title/subtitle column and a
/// right-aligned amount capped at 120dp. Sizes come from design tokens.
class AppListRow extends StatefulWidget {
  final Category category;
  final String title;
  final String? subtitle;

  /// Defaults to text-secondary; an overdue bill passes the expense role.
  final Color? subtitleColor;
  final String amount;

  /// Pass the expense/income role from the caller; defaults to primary text.
  final Color? amountColor;

  /// Optional small marker after the amount, e.g. a receipt indicator.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Long press opens the entry. With it set the row plays the icon hop: the
  /// category tile eases down while held, then hops as the press fires and the
  /// page opens [DesignTokens.motionHopOpenDelay] ms later (at once under
  /// reduced motion).
  final VoidCallback? onLongPress;

  /// Takes the category tile's place (a bill's own tile), hop included.
  final Widget? leading;

  /// Off for a row of text alone.
  final bool showTile;

  final int subtitleMaxLines;

  /// The amount takes its own line under the subtitle, for large text on a
  /// narrow sheet. An empty [amount] draws nothing either way.
  final bool amountBelow;

  /// A quiet line under the amount (a date). It moves with the amount.
  final String? amountCaption;

  /// Left and right of the content: the card's own edge.
  final double inset;

  /// Before [trailing]. 0 for one that may be nothing and brings its own gap,
  /// so that amounts still end on one line.
  final double trailingGap;

  /// Room under the last row of a card, part of the row so that its fill and
  /// its tap area reach the card's edge.
  final double bottom;

  const AppListRow({
    super.key,
    required this.category,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    required this.amount,
    this.amountColor,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.leading,
    this.showTile = true,
    this.subtitleMaxLines = 1,
    this.amountBelow = false,
    this.amountCaption,
    this.inset = DesignTokens.listPaddingH,
    this.trailingGap = Spacing.xs,
    this.bottom = 0,
    this.onSelect,
    this.selecting = false,
    this.selected = false,
    this.onIconTap,
    this.iconTapKey,
  });

  /// A tap on the tile alone, in a 48dp target around it. It is left out of
  /// TalkBack: the caller offers the same as a custom action.
  final VoidCallback? onIconTap;
  final Key? iconTapKey;

  /// Makes the row selectable: a long press calls this at once (the hop plays
  /// on) instead of [onLongPress].
  final VoidCallback? onSelect;

  /// Whether the list is selecting, for [selected] to mean anything.
  final bool selecting;

  /// Fills the whole row with the accent.
  final bool selected;

  @override
  State<AppListRow> createState() => _AppListRowState();
}

/// What the row looks like at one instant of the press: the tile's scale and
/// tilt, and the accent tint's alpha factor (0..1 of [DesignTokens.motionPressTint]).
class _Pose {
  const _Pose(this.scale, this.angle, this.tint);
  final double scale;
  final double angle;
  final double tint;
  static const rest = _Pose(1, 0, 0);
}

enum _Phase { hold, hop }

/// `motion.ease` from design/tokens.json.
const Curve _ease = Cubic(0.2, 0.8, 0.2, 1);

class _AppListRowState extends State<AppListRow>
    with SingleTickerProviderStateMixin {
  /// Created on the first press, so a list at rest has no controller.
  AnimationController? _c;
  final ValueNotifier<_Pose> _pose = ValueNotifier(_Pose.rest);
  _Phase _phase = _Phase.hold;
  Timer? _openTimer;
  int _press = 0;
  bool _hopping = false;

  bool get _reduceMotion =>
      Motion.of(context, Motion.base) == Duration.zero;

  AnimationController _controller() => _c ??= AnimationController(vsync: this)
    ..addListener(_update);

  @override
  void dispose() {
    _openTimer?.cancel();
    _c?.dispose();
    _pose.dispose();
    super.dispose();
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  void _update() {
    final t = _c!.value;
    if (_phase == _Phase.hold) {
      // The tap recognizer reports the touch-down after its own 100ms
      // deadline (the quiet start), so the timeline begins here: ease down
      // over pressDuration, reaching the full 0.88 at 480ms.
      final p = t;
      final e = _ease.transform(p);
      _pose.value = _Pose(_lerp(1, DesignTokens.motionPressScale, e), 0, e);
      return;
    }
    // Hop: 0.88 -> 1.12 / -7deg, -> 0.98 / +3deg, -> 1.0 / 0deg.
    const peak = DesignTokens.motionHopPeakAt;
    const mid = DesignTokens.motionHopMidAt;
    double scale;
    double tilt;
    if (t < peak) {
      final e = _ease.transform(t / peak);
      scale = _lerp(DesignTokens.motionPressScale, DesignTokens.motionHopPeakScale, e);
      tilt = _lerp(0, DesignTokens.motionHopPeakTilt, e);
    } else if (t < mid) {
      final e = _ease.transform((t - peak) / (mid - peak));
      scale = _lerp(DesignTokens.motionHopPeakScale, DesignTokens.motionHopMidScale, e);
      tilt = _lerp(DesignTokens.motionHopPeakTilt, DesignTokens.motionHopMidTilt, e);
    } else {
      final e = _ease.transform((t - mid) / (1 - mid));
      scale = _lerp(DesignTokens.motionHopMidScale, 1, e);
      tilt = _lerp(DesignTokens.motionHopMidTilt, 0, e);
    }
    // The tint holds until the page opens, then fades while it covers the row.
    final open = DesignTokens.motionHopOpenDelay / DesignTokens.motionHopDuration;
    final tint = 1 - ((t - open) / (1 - open)).clamp(0.0, 1.0);
    _pose.value = _Pose(scale, tilt * math.pi / 180, tint);
  }

  bool get _holds => widget.onLongPress != null || widget.onSelect != null;

  void _down(TapDownDetails _) {
    if (!_holds || _hopping || _reduceMotion) return;
    _phase = _Phase.hold;
    assert(DesignTokens.motionPressDelay == kPressTimeout.inMilliseconds);
    _controller()
      ..duration = Duration(
        milliseconds: DesignTokens.motionPressDuration.round(),
      )
      ..forward(from: 0);
  }

  /// Let go early, scroll, or start a swipe: ease back, open nothing. A long
  /// press that is about to fire also cancels the tap, so it is checked a
  /// microtask later.
  void _cancel() {
    scheduleMicrotask(() {
      if (!mounted || _hopping) return;
      _easeBack();
    });
  }

  void _easeBack() {
    final c = _c;
    // A quick tap reports touch-down and tap together, before the press has
    // moved: it is still at 0 but must be stopped.
    if (c == null || (c.value == 0 && !c.isAnimating)) return;
    c.animateBack(
      0,
      duration: Duration(milliseconds: DesignTokens.motionPressRelease.round()),
    );
  }

  void _tap() {
    // A tap opens at once, as it always did. Any pending hop open is dropped
    // so one gesture never pushes two pages.
    _openTimer?.cancel();
    _press++;
    if (!_hopping) _easeBack();
    widget.onTap?.call();
  }

  void _longPress() {
    final select = widget.onSelect;
    final open = select ?? widget.onLongPress;
    if (open == null) return;
    Haptics.tap();
    // Selecting happens under the finger; only opening waits for the hop.
    select?.call();
    if (_reduceMotion) {
      if (select == null) open();
      return;
    }
    final id = ++_press;
    _hopping = true;
    _phase = _Phase.hop;
    _controller()
      ..duration = Duration(milliseconds: DesignTokens.motionHopDuration.round())
      ..forward(from: 0).whenComplete(() => _hopping = false);
    _openTimer?.cancel();
    if (select != null) return;
    _openTimer = Timer(
      Duration(milliseconds: DesignTokens.motionHopOpenDelay.round()),
      () {
        if (!mounted || id != _press) return;
        widget.onLongPress?.call();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onSelect == null) return _buildRow(context, 0);
    return MergeSemantics(
      child: Semantics(
        selected: widget.selecting ? widget.selected : null,
        onLongPressHint: widget.selected ? 'Unselect' : 'Select',
        child: SelectionFill(selected: widget.selected, builder: _buildRow),
      ),
    );
  }

  /// [t] is how far the selected fill is in; the ink follows it.
  Widget _buildRow(BuildContext context, double t) {
    final colors = AppColors.of(context);
    Color ink(Color rest) => Color.lerp(rest, colors.onAccent, t)!;
    final amount = MoneyLabel(
      widget.amount,
      maxLines: 1,
      style: AppType.value.copyWith(
        fontFeatures: AppType.tabular,
        color: ink(widget.amountColor ?? colors.textPrimary),
      ),
    );
    final caption = widget.amountCaption == null
        ? null
        : Text(
            widget.amountCaption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.label.copyWith(
              color: ink(colors.textSecondary),
            ),
          );
    final fitted = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: amount,
    );
    final content = Row(
      children: [
        if (widget.showTile) ...[
        ValueListenableBuilder<_Pose>(
          valueListenable: _pose,
          child:
              widget.leading ??
              CategoryTile(
                category: widget.category,
                size: AppIconTileSize.medium,
                backing: t,
              ),
          builder: (context, pose, tile) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..rotateZ(pose.angle)
              ..scaleByDouble(pose.scale, pose.scale, 1, 1),
            child: tile,
          ),
        ),
        SizedBox(width: DesignTokens.listGap),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.value.copyWith(
                  color: ink(colors.textPrimary),
                ),
              ),
              if (widget.subtitle != null)
                Text(
                  widget.subtitle!,
                  maxLines: widget.subtitleMaxLines,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.label.copyWith(
                    color: ink(widget.subtitleColor ?? colors.textSecondary),
                  ),
                ),
              if (widget.amountBelow && widget.amount.isNotEmpty) amount,
              if (widget.amountBelow) ?caption,
            ],
          ),
        ),
        if (!widget.amountBelow && widget.amount.isNotEmpty) ...[
          SizedBox(width: DesignTokens.listGap),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: listAmountMax(context)),
            child: caption == null
                ? fitted
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [fitted, caption],
                  ),
          ),
        ],
        if (widget.trailing != null) ...[
          SizedBox(width: widget.trailingGap),
          if (widget.onSelect == null)
            widget.trailing!
          else
            IconTheme.merge(
              data: IconThemeData(color: ink(colors.textSecondary)),
              child: widget.trailing!,
            ),
        ],
      ],
    );

    final padded = Padding(
      padding: EdgeInsets.fromLTRB(
        widget.inset,
        DesignTokens.listPaddingV,
        widget.inset,
        DesignTokens.listPaddingV + widget.bottom,
      ),
      child: content,
    );
    Widget body = padded;
    if (widget.onIconTap != null && widget.showTile) {
      // Over the tile, without moving anything.
      body = Stack(
        children: [
          padded,
          Positioned(
            left: widget.inset - (Sizes.minTap - AppIconTileSize.medium) / 2,
            top: 0,
            bottom: 0,
            width: Sizes.minTap,
            child: Center(
              child: SizedBox.square(
                dimension: Sizes.minTap,
                child: InkResponse(
                  key: widget.iconTapKey,
                  radius: Sizes.minTap / 2,
                  excludeFromSemantics: true,
                  onTap: widget.onIconTap,
                ),
              ),
            ),
          ),
        ],
      );
    }
    // The tap area is the whole row, padding included, and a press paints
    // no box of its own: the only fill is the full-width accent tint of the
    // hop (below). Hover and keyboard focus keep the theme's tint, which now
    // spans the row edge to edge.
    final row = Material(
      type: MaterialType.transparency,
      child: widget.onTap == null
          ? body
          : InkWell(
              onTap: _tap,
              highlightColor: Colors.transparent,
              // Only for the hold: the tile eases down and the row tints.
              onTapDown: _holds ? _down : null,
              onTapCancel: _holds ? _cancel : null,
              child: body,
            ),
    );
    if (!_holds) return row;
    return GestureDetector(
      onLongPress: _longPress,
      child: ValueListenableBuilder<_Pose>(
        valueListenable: _pose,
        child: row,
        // The accent tint fades in under the row (full width, edge to edge).
        builder: (context, pose, child) => ColoredBox(
          color: colors.accent.withValues(
            alpha: DesignTokens.motionPressTint * pose.tint,
          ),
          child: child,
        ),
      ),
    );
  }
}
