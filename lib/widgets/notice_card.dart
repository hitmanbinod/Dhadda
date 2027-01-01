import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PaintingContextCallback;

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../whats_new.dart';
import 'form/sheet_style.dart';
import 'glass_surface.dart';
import 'whats_new_hero.dart';

/// Opens a [NoticeCard] over the dimmed screen, lighter than a sheet's so that
/// the card's glass has something to show. Only the card blurs, and only at
/// rest: re-blurring the whole screen on every frame is what made it lag.
/// Resolves when dismissed any way: a button, tapping outside or back.
Future<T?> showNoticeCard<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: SheetStyle.scrimOf(
      context,
    ).withValues(alpha: DesignTokens.noticeScrimAlpha),
    transitionDuration: Motion.of(context),
    pageBuilder: (context, _, _) => builder(context),
    // The card moves itself ([_CardMotion]).
    transitionBuilder: (_, _, _, child) => child,
  );
}

/// Fades and scales the card with its route. The card is drawn once, on the
/// first frame, and only that picture moves: scaling live text draws every
/// letter again at a new size on each frame, and fading it needs a second
/// full pass. At rest it is the live card again.
class _CardMotion extends StatefulWidget {
  const _CardMotion({required this.builder});

  /// Builds the card, once. The listenable is true while it moves, when it must
  /// be solid: a picture cannot hold the blur of what is behind it.
  final Widget Function(ValueListenable<bool> moving) builder;

  @override
  State<_CardMotion> createState() => _CardMotionState();
}

class _CardMotionState extends State<_CardMotion> {
  final SnapshotController _picture = SnapshotController();
  _CardMotionPainter? _painter;
  final ValueNotifier<bool> _moving = ValueNotifier(false);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    if (_painter?.route == route) return;
    _release();
    _painter = _CardMotionPainter(route);
    route.addStatusListener(_onStatus);
    _onStatus(route.status);
  }

  void _onStatus(AnimationStatus status) =>
      _picture.allowSnapshotting = _moving.value = status.isAnimating;

  void _release() {
    _painter?.route.removeStatusListener(_onStatus);
    _painter?.dispose();
  }

  @override
  void dispose() {
    _release();
    _picture.dispose();
    _moving.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _picture,
    painter: _painter!,
    mode: SnapshotMode.permissive,
    autoresize: true,
    child: widget.builder(_moving),
  );
}

class _CardMotionPainter extends SnapshotPainter {
  _CardMotionPainter(this.route) {
    route.addListener(notifyListeners);
  }

  final Animation<double> route;

  /// Where the route was on the first frame after the card was built. That
  /// frame is the slow one: starting from here, the card never skips ahead.
  double? _from;

  double get _shown {
    final v = route.value;
    if (route.status == AnimationStatus.reverse) {
      return Curves.easeIn.transform(v);
    }
    if (v > 0) _from ??= v;
    final from = _from ?? 0;
    return from >= 1
        ? 1
        : Easing.emphasizedDecelerate.transform(
            ((v - from) / (1 - from)).clamp(0.0, 1.0),
          );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) => painter(context, offset);

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final shown = _shown;
    if (shown <= 0) return;
    final area = offset & size;
    final scale = 0.94 + 0.06 * shown;
    context.canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(
        center: area.center,
        width: size.width * scale,
        height: size.height * scale,
      ),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = const Color(0xFF000000).withValues(alpha: shown),
    );
  }

  @override
  bool shouldRepaint(_CardMotionPainter old) => old.route != route;

  @override
  void dispose() {
    route.removeListener(notifyListeners);
    super.dispose();
  }
}

/// One button of a [NoticeCard]; the first is the bold one.
typedef NoticeAction = ({Key key, String label, VoidCallback onTap});

/// The small centred card of What's new and Software update: title, one line,
/// what is inside, then full-width text buttons. Long text scrolls; the title
/// and the buttons' height never change. It is the bottom bar's glass.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.title,
    required this.subtitle,
    this.warn = false,
    this.progress,
    this.label,
    this.hero,
    this.items = const [],
    required this.actions,
  });

  final String title;
  final String subtitle;

  /// Draws [subtitle] as a problem.
  final bool warn;

  /// 0 to 1 draws a thin bar under the subtitle; null draws none.
  final double? progress;

  /// A small heading over the picture and [items], under a hairline.
  final String? label;
  final List<WhatsNewPhone>? hero;
  final List<WhatsNewItem> items;
  final List<NoticeAction> actions;

  /// The bottom bar's glass. Light mode is firmer: grey text has to read over
  /// the dark balance card, and red text needs it nearly solid.
  double _glassAlpha(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? DesignTokens.navCapsuleFillAlpha
      : warn
      ? DesignTokens.glassPlainAlpha
      : DesignTokens.noticeLightFillAlpha;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // Large text gets a wider card before it gets more lines.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final width = math.min(
      DesignTokens.noticeWidth * textScale.clamp(1.0, 1.4),
      MediaQuery.sizeOf(context).width - 2 * AppSpacing.page,
    );
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Spacing.md),
          child: SizedBox(
            width: width,
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: title,
              child: _CardMotion(
                builder: (moving) => Material(
                  color: colors.card.withValues(alpha: 0),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppShape.of(context).cornerRadius(DesignTokens.noticeRadius),
                    side: BorderSide(
                      color: colors.cardBorder,
                      width: DesignTokens.formDividerWidth,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: GlassSurface(
                    hold: moving,
                    blur: DesignTokens.navBlur,
                    tint: colors.card,
                    glassAlpha: _glassAlpha(context),
                    plainAlpha: 1,
                    fill: (color) => ColoredBox(color: color),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(
                              DesignTokens.noticePadding,
                              18,
                              DesignTokens.noticePadding,
                              14,
                            ),
                            child: _content(colors),
                          ),
                        ),
                        for (final (i, action) in actions.indexed)
                          _button(context, colors, action, i == 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(AppColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: AppType.title.copyWith(
              fontSize: DesignTokens.noticeTitleSize,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: AppType.caption.copyWith(
            fontSize: DesignTokens.noticeSubtitleSize,
            color: warn ? colors.expense : colors.textSecondary,
          ),
        ),
        if (progress != null) ...[
          const SizedBox(height: Spacing.md),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DesignTokens.noticeBarHeight),
              child: SizedBox(
                height: DesignTokens.noticeBarHeight,
                child: ColoredBox(
                  // See-through ink: the solid track colour is lost on glass.
                  color: colors.textPrimary.withValues(
                    alpha: DesignTokens.noticeTrackAlpha,
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress!.clamp(0.0, 1.0),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius: BorderRadius.circular(
                          DesignTokens.noticeBarHeight,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (label != null) ...[
          const SizedBox(height: Spacing.md),
          Container(
            height: DesignTokens.formDividerWidth,
            color: colors.hairline,
          ),
          const SizedBox(height: 10),
          Text(
            label!,
            style: AppType.caption.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
        ] else
          const SizedBox(height: 14),
        if (hero != null) ...[
          WhatsNewHero(phones: hero!),
          const SizedBox(height: Spacing.md),
        ],
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const SizedBox(height: Spacing.sm),
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.noticeItemSize,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                Text(
                  item.caption,
                  style: AppType.caption.copyWith(
                    fontSize: DesignTokens.noticeCaptionSize,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _button(
    BuildContext context,
    AppColors colors,
    NoticeAction action,
    bool first,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: DesignTokens.formDividerWidth,
          color: colors.hairline,
        ),
        TextButton(
          key: action.key,
          onPressed: action.onTap,
          style: TextButton.styleFrom(
            foregroundColor: colors.accent,
            minimumSize: const Size.fromHeight(DesignTokens.noticeActionHeight),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const RoundedRectangleBorder(),
            textStyle: AppType.body.inFont(context).copyWith(
              fontSize: DesignTokens.noticeActionSize,
              fontWeight: first ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          child: Text(action.label),
        ),
      ],
    );
  }
}
