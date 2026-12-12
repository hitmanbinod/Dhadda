import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import 'press_scale.dart';

/// Grouped surface used for every block of content: radius 20, a 1dp
/// card-border and zero elevation. [AppCard.group] stacks rows and draws a
/// hairline separator between them, never after the last one.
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
       assert(child != null);

  const AppCard.group({
    super.key,
    required this.children,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.color,
    this.radius,
    this.dividerIndent = 0,
    this.clipBehavior = Clip.antiAlias,
  }) : child = null,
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
                  if (i != rows.length - 1)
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

    final card = Container(
      decoration: BoxDecoration(
        color: color ?? colors.card,
        borderRadius: radius ?? Radii.cardLargeRadius,
        border: Border.all(color: colors.cardBorder),
      ),
      clipBehavior: clipBehavior,
      child: Material(
        type: MaterialType.transparency,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                hoverColor: colors.accent.withValues(alpha: 0.05),
                focusColor: colors.accent.withValues(alpha: 0.10),
                child: content,
              ),
      ),
    );
    return onTap == null ? card : PressScale(child: card);
  }
}


/// One row of an [AppCard.group] that is laid out as its own list item, so a
/// long list builds one row per frame instead of one whole card. Stacked
/// segments (first: true ... last: true) paint exactly what the single
/// grouped card paints: the same rounded outline, border, fill, clip and
/// hairline between rows. A lone segment (first and last) is the grouped card.
class AppCardSegment extends StatelessWidget {
  final Widget child;
  final bool first;
  final bool last;
  final double dividerIndent;

  const AppCardSegment({
    super.key,
    required this.child,
    required this.first,
    required this.last,
    this.dividerIndent = 0,
  });

  @override
  Widget build(BuildContext context) {
    if (first && last) {
      return AppCard.group(dividerIndent: dividerIndent, children: [child]);
    }
    final colors = AppColors.of(context);
    final inner = Padding(
      // The 1dp outline: sides always, top on the first row, bottom on the last.
      padding: EdgeInsets.fromLTRB(1, first ? 1 : 0, 1, last ? 1 : 0),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            child,
            if (!last)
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
        fill: colors.card,
        border: colors.cardBorder,
      ),
      child: first || last
          ? ClipPath(clipper: _SegmentClipper(first: first), child: inner)
          : inner,
    );
  }
}

/// Height below the corner arc that the virtual full card extends past the
/// segment, so the clipped-off part never shows the opposite corner.
const double _segmentReach = 48;

/// Paints this segment's slice of the full card with the card's own
/// decoration code: the first and last segments draw a taller virtual card and
/// keep only their part. Fills and side borders run 1dp past the bottom of
/// every non-last segment (under the next one, same colour) so a fractional
/// pixel boundary between two items can never show a seam.
class _SegmentPainter extends CustomPainter {
  final bool first;
  final bool last;
  final Color fill;
  final Color border;

  const _SegmentPainter({
    required this.first,
    required this.last,
    required this.fill,
    required this.border,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final side = BorderSide(color: border);
    final BoxDecoration decoration;
    if (first || last) {
      decoration = BoxDecoration(
        color: fill,
        borderRadius: Radii.cardLargeRadius,
        border: Border.fromBorderSide(side),
      );
    } else {
      decoration = BoxDecoration(
        color: fill,
        border: Border(left: side, right: side),
      );
    }
    final reach = first || last ? _segmentReach : 0.0;
    final top = last ? -reach : 0.0;
    final virtual = Size(size.width, size.height + reach);
    final bottom = last ? size.height : size.height + 1;
    final painter = decoration.createBoxPainter();
    canvas.save();
    // The outer edges are left unclipped (2dp slack): an anti-aliased clip
    // there would thin the outline the single card draws in full.
    canvas.clipRect(
      Rect.fromLTRB(-2, first ? -2 : 0, size.width + 2, bottom + (last ? 2 : 0)),
    );
    painter.paint(
      canvas,
      Offset(0, top),
      ImageConfiguration(size: first || last ? virtual : Size(size.width, size.height + 1)),
    );
    canvas.restore();
    painter.dispose();
  }

  @override
  bool shouldRepaint(_SegmentPainter old) =>
      old.first != first ||
      old.last != last ||
      old.fill != fill ||
      old.border != border;
}

/// The grouped card's clip: its outer rounded rectangle, cut to this segment.
class _SegmentClipper extends CustomClipper<Path> {
  final bool first;
  const _SegmentClipper({required this.first});

  @override
  Path getClip(Size size) {
    final rect = first
        ? Rect.fromLTWH(0, 0, size.width, size.height + _segmentReach)
        : Rect.fromLTWH(0, -_segmentReach, size.width, size.height + _segmentReach);
    return Path()..addRRect(Radii.cardLargeRadius.toRRect(rect));
  }

  @override
  bool shouldReclip(_SegmentClipper old) => old.first != first;
}
