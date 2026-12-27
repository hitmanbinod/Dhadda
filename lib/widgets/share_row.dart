import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../format.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/slice_shade.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'money_label.dart';
import 'rolling_amount.dart';
import 'tab_carry.dart';

/// Horizontal inset of these rows: the card's own 20dp edge. The card gives
/// them no side padding, so a press fills the card from edge to edge.
const double kShareRowInset = 20;

/// "↑ 8% vs November": a part's change from [was]; [newLabel] when there was
/// none before.
String changeLine({
  required double now,
  required double was,
  required String than,
  String newLabel = 'New',
}) {
  if (was <= 0) return newLabel;
  final pct = ((now - was) / was * 100).round();
  if (pct == 0) return 'Same as $than';
  return '${pct > 0 ? '↑' : '↓'} ${pct.abs()}% vs $than';
}

/// One part of a total: a tinted glyph tile, a name with a line under it, the
/// amount with its share, and a 4dp share line. "Where it went" and "How you
/// pay" are both made of it.
class ShareRow extends StatelessWidget {
  const ShareRow({
    super.key,
    required this.tint,
    required this.glyph,
    required this.title,
    required this.value,
    required this.hidden,
    required this.share,
    required this.fraction,
    this.subtitle,
    this.onTap,
    this.semanticsLabel,
  });

  /// The part's own colour: the tile tint, the glyph and the share line.
  final Color tint;

  /// Draws the glyph in [ink], the colour that reads on the tile.
  final Widget Function(Color ink) glyph;

  final String title;
  final String? subtitle;
  final double value;
  final bool hidden;

  /// "23%".
  final String share;

  /// 0..1 of the total, the length of the share line.
  final double fraction;

  final VoidCallback? onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = glyphColorOnTile(
      tint,
      AppIconTile.fillOf(
        context,
        style: AppIconTiles.share,
        tint: tint,
        alwaysFilled: true,
      ),
      Theme.of(context).brightness,
    );
    final small = AppType.caption.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.textSecondary,
    );
    return Semantics(
      button: onTap != null,
      label: onTap != null ? semanticsLabel : null,
      child: InkWell(
        onTap: onTap == null ? null : () => TabCarry.from(context, onTap!),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: kShareRowInset,
            vertical: 6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    AppIconTile(
                      style: AppIconTiles.share,
                      tint: tint,
                      alwaysFilled: true,
                      child: glyph(ink),
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CarryLabel(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.body.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: small,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    _ShareFigures(
                      maxWidth: constraints.maxWidth * 0.42,
                      value: value,
                      hidden: hidden,
                      share: share,
                      shareStyle: small,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _ShareLine(
                fraction: fraction,
                color: SliceShade.calm(tint, colors.card),
                track: colors.track,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The amount over its share, ending on the row's right edge.
class _ShareFigures extends StatelessWidget {
  const _ShareFigures({
    required this.maxWidth,
    required this.value,
    required this.hidden,
    required this.share,
    required this.shareStyle,
  });

  final double maxWidth;
  final double value;
  final bool hidden;
  final String share;
  final TextStyle shareStyle;

  @override
  Widget build(BuildContext context) {
    final style = AppType.amount.copyWith(
      color: AppColors.of(context).textPrimary,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: math.max(0, maxWidth)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: hidden
                ? MoneyLabel(hiddenMoney(), style: style)
                : RollingAmount(value: value, digitsStyle: style),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(share, maxLines: 1, style: shareStyle),
          ),
        ],
      ),
    );
  }
}

class _ShareLine extends StatelessWidget {
  const _ShareLine({
    required this.fraction,
    required this.color,
    required this.track,
  });

  final double fraction;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: SizedBox(
      key: const Key('share-line'),
      height: 4,
      child: ColoredBox(
        color: track,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: fraction.clamp(0.0, 1.0)),
          duration: Motion.of(context, const Duration(milliseconds: 300)),
          curve: Motion.ease,
          builder: (context, shown, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: shown,
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The dashed row that stands for the parts left out: up to three of their
/// glyphs overlapping, their sum and share. A tap opens them in place.
class MoreSharesRow extends StatelessWidget {
  const MoreSharesRow({
    super.key,
    required this.title,
    required this.glyphs,
    required this.value,
    required this.hidden,
    required this.share,
    required this.onTap,
  });

  final String title;

  /// Draw their glyphs in the given ink; only the first three are shown.
  final List<Widget Function(Color ink)> glyphs;

  final double value;
  final bool hidden;
  final String share;
  final VoidCallback onTap;

  static const double _tile = 32;
  static const double _step = 22;
  static const double _radius = 14;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final shown = glyphs.take(3).toList();
    final small = AppType.caption.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(kShareRowInset, 8, kShareRowInset, 6),
      child: Semantics(
        button: true,
        child: CustomPaint(
          foregroundPainter: _DashedBorderPainter(
            color: colors.textSecondary.withValues(alpha: 0.4),
            radius: _radius,
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(_radius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    if (shown.isNotEmpty)
                      ExcludeSemantics(
                        child: SizedBox(
                          width: _tile + _step * (shown.length - 1),
                          height: _tile,
                          child: Stack(
                            children: [
                              for (var i = 0; i < shown.length; i++)
                                Positioned(
                                  left: _step * i,
                                  top: 0,
                                  width: _tile,
                                  height: _tile,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: colors.surface2,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: colors.card),
                                    ),
                                    child: Center(
                                      child: shown[i](colors.textSecondary),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    _ShareFigures(
                      maxWidth: constraints.maxWidth * 0.42,
                      value: value,
                      hidden: hidden,
                      share: share,
                      shareStyle: small,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in outline.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 7) {
        canvas.drawPath(
          metric.extractPath(at, math.min(at + 4, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}
