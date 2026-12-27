import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../whats_new.dart';
import 'form/sheet_style.dart';
import 'whats_new_hero.dart';

/// Opens a [NoticeCard] over the same dimmed screen as every sheet. No blur:
/// re-blurring the whole screen on every frame is what made it lag. Resolves
/// when dismissed any way: a button, tapping outside or back.
Future<T?> showNoticeCard<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: SheetStyle.scrimOf(context),
    transitionDuration: Motion.of(context),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (_, anim, _, child) =>
        _CardTransition(animation: anim, child: child),
  );
}

/// Fades and scales the card. Holds one curve for the route's whole life:
/// the route calls its transition builder again on every frame.
class _CardTransition extends StatefulWidget {
  const _CardTransition({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  State<_CardTransition> createState() => _CardTransitionState();
}

class _CardTransitionState extends State<_CardTransition> {
  late final CurvedAnimation _curved = CurvedAnimation(
    parent: widget.animation,
    curve: Easing.emphasizedDecelerate,
    reverseCurve: Curves.easeIn,
  );
  late final Animation<double> _scale = _curved.drive(
    Tween<double>(begin: 0.94, end: 1),
  );

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curved,
    child: ScaleTransition(scale: _scale, child: widget.child),
  );
}

/// One button of a [NoticeCard]; the first is the bold one.
typedef NoticeAction = ({Key key, String label, VoidCallback onTap});

/// The small centred card of What's new and Software update: title, one line,
/// what is inside, then full-width text buttons. Long text scrolls; the title
/// and the buttons' height never change.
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
              child: Material(
                color: colors.card,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignTokens.noticeRadius,
                  ),
                  side: BorderSide(
                    color: colors.cardBorder,
                    width: DesignTokens.formDividerWidth,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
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
                      _button(colors, action, i == 0),
                  ],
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
                  color: colors.track,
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

  Widget _button(AppColors colors, NoticeAction action, bool first) {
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
            textStyle: AppType.body.copyWith(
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
