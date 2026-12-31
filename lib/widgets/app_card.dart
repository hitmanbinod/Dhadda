import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import 'card_shadow.dart';
import 'press_scale.dart';

/// Grouped surface used for every block of content. Its corners, outline, lit
/// top line and shadow are the theme's ([AppShape], [AppColors.cardEdge]).
/// [AppCard.group] stacks rows and draws a hairline separator between them,
/// never after the last one.
class AppCard extends StatelessWidget {
  final Widget? child;

  /// Rows for [AppCard.group]. Ignored by the plain constructor.
  final List<Widget>? children;

  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final BorderRadiusGeometry? radius;

  /// Left inset for [AppCard.group] separators.
  final double dividerIndent;

  /// Off for rows that carry an icon tile of their own: the tiles already
  /// tell them apart.
  final bool divided;

  /// Forms let suggestions and badges sit on the card edge without clipping.
  final Clip clipBehavior;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Spacing.lg),
    this.onTap,
    this.color,
    this.radius,
    this.dividerIndent = 0,
    this.clipBehavior = Clip.antiAlias,
  }) : children = null,
       divided = false,
       assert(child != null);

  const AppCard.group({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.color,
    this.radius,
    this.dividerIndent = 0,
    this.divided = true,
    this.clipBehavior = Clip.antiAlias,
  }) : child = null,
       assert(children != null);

  /// Rows that each carry a tile or a face: no lines between them, and the
  /// same room above the first as under the last.
  const AppCard.rows({super.key, required this.children})
    : child = null,
      padding = const EdgeInsets.symmetric(vertical: Spacing.cardRows),
      onTap = null,
      color = null,
      radius = null,
      dividerIndent = 0,
      divided = false,
      clipBehavior = Clip.antiAlias,
      assert(children != null);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final rows = children;
    final content = Padding(
      padding: padding,
      child: rows == null
          ? child
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  rows[i],
                  if (divided && i != rows.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: dividerIndent,
                      color: colors.hairline,
                    ),
                ],
              ],
            ),
    );

    final body = Material(
      type: MaterialType.transparency,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              hoverColor: colors.accent.withValues(alpha: 0.05),
              focusColor: colors.accent.withValues(alpha: 0.10),
              child: content,
            ),
    );
    final cardRadius = (radius ?? AppShape.of(context).panelRadius).resolve(
      Directionality.of(context),
    );
    // Content is cut at the INNER edge of the border: the outline deflated by
    // the border width, corners included. Clipping with the outer outline would
    // let a swiped row or its action pane (which fill the area inside the
    // border) meet the corner arc at a kink and paint over the border.
    final card = Container(
      decoration: CardDecoration.of(colors, cardRadius, color: color),
      child: clipBehavior == Clip.none
          ? body
          : ClipPath(
              clipper: _InnerCardClipper(cardRadius),
              clipBehavior: clipBehavior,
              child: body,
            ),
    );
    return onTap == null ? card : PressScale(child: card);
  }
}


/// One row of an [AppCard.group] that is laid out as its own list item, so a
/// long list builds one row per frame instead of one whole card. Stacked
/// segments (first: true ... last: true) paint exactly what the single card
/// paints: the same rounded outline, border, fill and clip, and the hairline
/// between rows when they are [divided]. A lone segment (first and last) is
/// the card.
class AppCardSegment extends StatelessWidget {
  final Widget child;
  final bool first;
  final bool last;
  final double dividerIndent;
  final bool divided;

  const AppCardSegment({
    super.key,
    required this.child,
    required this.first,
    required this.last,
    this.dividerIndent = 0,
    this.divided = true,
  });

  @override
  Widget build(BuildContext context) {
    if (first && last) {
      return AppCard(padding: EdgeInsets.zero, child: child);
    }
    final colors = AppColors.of(context);
    final radius = AppShape.of(context).panelRadius;
    final inner = Padding(
      // The 1dp outline: sides always, top on the first row, bottom on the last.
      padding: EdgeInsets.fromLTRB(1, first ? 1 : 0, 1, last ? 1 : 0),
      child: Material(
        type: MaterialType.transparency,
        child: !divided || last
            ? child
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  child,
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: dividerIndent,
                    color: colors.hairline,
                  ),
                ],
              ),
      ),
    );
    return CustomPaint(
      painter: _SegmentPainter(
        first: first,
        last: last,
        card: CardDecoration.of(colors, radius),
      ),
      child: ClipPath(
        clipper: _SegmentClipper(first: first, last: last, radius: radius),
        child: inner,
      ),
    );
  }
}

/// How a card is painted: the theme's shadow under it, its fill, the lit line
/// along its top edge and its outline. What a theme does not use is
/// transparent and costs nothing.
@immutable
class CardDecoration extends Decoration {
  const CardDecoration({
    required this.fill,
    required this.edge,
    required this.gleam,
    required this.shadow,
    required this.radius,
  });

  factory CardDecoration.of(
    AppColors colors,
    BorderRadius radius, {
    Color? color,
  }) => CardDecoration(
    fill: color ?? colors.card,
    edge: colors.cardEdge,
    gleam: colors.gleam,
    shadow: colors.cardShadow,
    radius: radius,
  );

  final Color fill;
  final Color edge;
  final Color gleam;
  final Color shadow;
  final BorderRadius radius;

  static const double shadowBlur = 20;
  static const double shadowY = 6;

  /// The content sits inside the 1dp outline, whether it is seen or not.
  @override
  EdgeInsetsGeometry get padding => const EdgeInsets.all(_cardBorderWidth);

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      Path()..addRRect(radius.toRRect(rect));

  @override
  bool hitTest(Size size, Offset position, {TextDirection? textDirection}) =>
      radius.toRRect(Offset.zero & size).contains(position);

  /// The shadow under a card, or under one row of it: an open end is where the
  /// card goes on in the next row.
  void paintShadow(
    Canvas canvas,
    Rect rect, {
    bool openTop = false,
    bool openBottom = false,
  }) {
    if (shadow.a == 0) return;
    final corner = radius.topLeft;
    if (fill.a == 1 &&
        corner.x == corner.y &&
        radius == BorderRadius.all(corner)) {
      CardShadow.paint(
        canvas,
        rect,
        radius: corner.x,
        color: shadow,
        sigma: shadowBlur / 2,
        drop: shadowY,
        openTop: openTop,
        openBottom: openBottom,
      );
      return;
    }
    // Seen through its card, or with corners of its own: the real blur.
    if (openTop || openBottom) {
      const out = shadowBlur + shadowY;
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(
            rect.left - out,
            openTop ? rect.top : rect.top - out,
            rect.right + out,
            openBottom ? rect.bottom : rect.bottom + out,
          ),
          doAntiAlias: false,
        );
      _blurredShadow(
        canvas,
        Rect.fromLTRB(
          rect.left,
          openTop ? rect.top - _segmentReach : rect.top,
          rect.right,
          openBottom ? rect.bottom + _segmentReach : rect.bottom,
        ),
      );
      canvas.restore();
    } else {
      _blurredShadow(canvas, rect);
    }
  }

  void _blurredShadow(Canvas canvas, Rect rect) {
    canvas.drawRRect(
      radius.toRRect(rect).shift(const Offset(0, shadowY)),
      Paint()
        ..color = shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, shadowBlur / 2),
    );
  }

  void paintSurface(Canvas canvas, Rect rect) {
    final shape = radius.toRRect(rect);
    canvas.drawRRect(shape, Paint()..color = fill);
    if (gleam.a > 0) {
      canvas.drawDRRect(
        shape,
        radius.toRRect(
          Rect.fromLTRB(rect.left, rect.top + 1, rect.right, rect.bottom),
        ),
        Paint()..color = gleam,
      );
    }
    if (edge.a > 0) {
      canvas.drawDRRect(
        shape,
        shape.deflate(_cardBorderWidth),
        Paint()..color = edge,
      );
    }
  }

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _CardBoxPainter(this);

  @override
  bool operator ==(Object other) =>
      other is CardDecoration &&
      other.fill == fill &&
      other.edge == edge &&
      other.gleam == gleam &&
      other.shadow == shadow &&
      other.radius == radius;

  @override
  int get hashCode => Object.hash(fill, edge, gleam, shadow, radius);
}

class _CardBoxPainter extends BoxPainter {
  const _CardBoxPainter(this.card);

  final CardDecoration card;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) =>
      card
        ..paintShadow(canvas, offset & configuration.size!)
        ..paintSurface(canvas, offset & configuration.size!);
}

/// How far the virtual full card extends past a segment, so the clipped-off
/// part never shows the opposite corner or the shadow's far end.
const double _segmentReach = 64;

/// Paints this segment's slice of the full card with the card's own paint
/// code: a taller virtual card, cut to this row. Fills and side borders run
/// 1dp past the bottom of every non-last segment (under the next one, same
/// colour) so a fractional pixel boundary between two items can never show a
/// seam.
class _SegmentPainter extends CustomPainter {
  final bool first;
  final bool last;
  final CardDecoration card;

  const _SegmentPainter({
    required this.first,
    required this.last,
    required this.card,
  });

  /// A row between the first and the last has straight sides only, and a long
  /// list is made of them: plain rectangles.
  void _paintMiddle(Canvas canvas, Size size) {
    final bottom = size.height + 1;
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, bottom),
      Paint()..color = card.fill,
    );
    if (card.edge.a > 0) {
      final edge = Paint()..color = card.edge;
      canvas
        ..drawRect(Rect.fromLTRB(0, 0, _cardBorderWidth, bottom), edge)
        ..drawRect(
          Rect.fromLTRB(size.width - _cardBorderWidth, 0, size.width, bottom),
          edge,
        );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    // The shadow is see-through, so it stops exactly at the next row: an
    // overlap would draw a darker line there.
    card.paintShadow(
      canvas,
      Offset.zero & size,
      openTop: !first,
      openBottom: !last,
    );
    if (!first && !last && card.fill.a == 1) {
      _paintMiddle(canvas, size);
      return;
    }
    final whole = Rect.fromLTRB(
      0,
      first ? 0 : -_segmentReach,
      size.width,
      last ? size.height : size.height + _segmentReach,
    );
    // 2dp of room so that an anti-aliased clip does not thin the outline.
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        -2,
        first ? -2 : 0,
        size.width + 2,
        last ? size.height + 2 : size.height + 1,
      ),
    );
    card.paintSurface(canvas, whole);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SegmentPainter old) =>
      old.first != first || old.last != last || old.card != card;
}

/// Width of the card outline; content is clipped inside it.
const double _cardBorderWidth = 1;

/// Clip of a bordered card's content: the content box is already inside the
/// border, so the clip is its rounded rectangle with each corner radius
/// reduced by the border width (outer radius minus 1), which is the border's
/// own inner curve. Content meets the border in one smooth arc.
class _InnerCardClipper extends CustomClipper<Path> {
  final BorderRadius radius;
  const _InnerCardClipper(this.radius);

  @override
  Path getClip(Size size) {
    final outer = radius.toRRect(
      Rect.fromLTWH(
        -_cardBorderWidth,
        -_cardBorderWidth,
        size.width + 2 * _cardBorderWidth,
        size.height + 2 * _cardBorderWidth,
      ),
    );
    return Path()..addRRect(outer.deflate(_cardBorderWidth));
  }

  @override
  bool shouldReclip(_InnerCardClipper old) => old.radius != radius;
}

/// A segment's clip: the grouped card's INNER rounded rectangle (outline
/// deflated by the border, corner radius minus the border), cut to this
/// segment's slice. Middle rows get the straight inner rectangle, so a swiped row is
/// cut at the inside of the side borders there too. The segment's box already
/// includes the 1dp outline padding, so the virtual card is laid out around it.
class _SegmentClipper extends CustomClipper<Path> {
  final bool first;
  final bool last;
  final BorderRadius radius;
  const _SegmentClipper({
    required this.first,
    required this.last,
    required this.radius,
  });

  @override
  Path getClip(Size size) {
    if (!first && !last) {
      return Path()
        ..addRect(
          Rect.fromLTRB(
            _cardBorderWidth,
            -_segmentReach,
            size.width - _cardBorderWidth,
            size.height + _segmentReach,
          ),
        );
    }
    final top = first ? 0.0 : -_segmentReach;
    final bottom = last ? size.height : size.height + _segmentReach;
    final outer = radius.toRRect(
      Rect.fromLTRB(0, top, size.width, bottom),
    );
    // The virtual card reaches past this segment, so only its own corners and
    // the straight inner sides remain; nothing is cut at the segment's own
    // top or bottom (no fractional-pixel seam, no thinned divider).
    return Path()..addRRect(outer.deflate(_cardBorderWidth));
  }

  @override
  bool shouldReclip(_SegmentClipper old) =>
      old.first != first || old.last != last || old.radius != radius;
}
