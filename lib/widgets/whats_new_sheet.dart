import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../whats_new.dart';
import 'app_icon.dart';
import 'form/sheet_style.dart';
import 'whats_new_hero.dart';

/// "What's new" as a centred card over the same dimmed screen as every sheet.
/// No blur: re-blurring the whole screen on every frame is what made it lag.
/// Resolves when dismissed any way: Got it, tapping outside or back.
/// [onSeeAll], when given, adds a "See all changes" button that closes the
/// card and then calls it.
Future<void> showWhatsNewSheet(
  BuildContext context, {
  required String version,
  required List<WhatsNewItem> items,
  VoidCallback? onSeeAll,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: SheetStyle.scrimOf(context),
    transitionDuration: Motion.of(context),
    pageBuilder: (_, _, _) =>
        WhatsNewSheet(version: version, items: items, onSeeAll: onSeeAll),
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

/// "1.10.0" -> "1.10".
String whatsNewTitleVersion(String version) =>
    version.split('+').first.split('.').take(2).join('.');

class WhatsNewSheet extends StatefulWidget {
  const WhatsNewSheet({
    super.key,
    required this.version,
    required this.items,
    this.onSeeAll,
  });

  final String version;
  final List<WhatsNewItem> items;
  final VoidCallback? onSeeAll;

  @override
  State<WhatsNewSheet> createState() => _WhatsNewSheetState();
}

class _WhatsNewSheetState extends State<WhatsNewSheet>
    with SingleTickerProviderStateMixin {
  static const int _totalMs = 500;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _totalMs),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.of(context) == Duration.zero) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _at(int startMs, int lengthMs) => _c.drive(
    CurveTween(
      curve: Interval(
        startMs / _totalMs,
        (startMs + lengthMs) / _totalMs,
        curve: Easing.emphasizedDecelerate,
      ),
    ),
  );

  /// Moves only: the card is already fading, and a fade inside a fade makes
  /// the GPU draw every phone twice.
  Widget _rise(Animation<double> a, double dy, Widget child) => AnimatedBuilder(
    animation: a,
    builder: (_, c) =>
        Transform.translate(offset: Offset(0, dy * (1 - a.value)), child: c),
    child: RepaintBoundary(child: child),
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final heroBuilder = kWhatsNewHeroes[widget.version];
    final title = "What's new in ${whatsNewTitleVersion(widget.version)}";
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.page,
            vertical: Spacing.md,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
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
                    DesignTokens.accountSheetRadius,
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _header(colors, title),
                            if (heroBuilder != null) _hero(colors, heroBuilder),
                            _rows(colors),
                          ],
                        ),
                      ),
                    ),
                    _buttons(colors),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(AppColors colors, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
      child: Column(
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppType.title.copyWith(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Dhadda is up to date.',
            textAlign: TextAlign.center,
            style: AppType.body.copyWith(
              fontSize: 14.5,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero(AppColors colors, WhatsNewHero builder) {
    final phones = builder(context);
    final left = _at(60, 380);
    final centre = _at(0, 380);
    final right = _at(120, 380);
    final first = Color.alphaBlend(
      colors.accent.withValues(alpha: 0.16),
      colors.card,
    );
    final second = Color.alphaBlend(
      colors.expense.withValues(alpha: 0.10),
      colors.card,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: ExcludeSemantics(
        child: MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [first, second],
                ),
              ),
              child: SizedBox(
                height: 178,
                child: Stack(
                  children: [
                    Positioned(
                      left: 22,
                      top: 34,
                      child: Transform.rotate(
                        angle: -8 * 3.1415926535 / 180,
                        child: _rise(left, 24, phones[0]),
                      ),
                    ),
                    Positioned(
                      right: 22,
                      top: 34,
                      child: Transform.rotate(
                        angle: 8 * 3.1415926535 / 180,
                        child: _rise(right, 24, phones[2]),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 14,
                      child: Center(child: _rise(centre, 30, phones[1])),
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

  Widget _rows(AppColors colors) {
    final items = widget.items;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 6),
      child: Column(
        children: [
          for (final item in items) _row(colors, item),
        ],
      ),
    );
  }

  Widget _row(AppColors colors, WhatsNewItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.block),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: AppIconTile(
              style: AppIconTiles.small,
              tint: colors.accent,
              alwaysFilled: true,
              child: AppIcon(
                item.icon,
                size: AppIconSize.chip,
                color: colors.accent,
              ),
            ),
          ),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: AppType.body.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                Text(
                  item.caption,
                  style: AppType.caption.copyWith(
                    fontSize: 13.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buttons(AppColors colors) {
    Widget button(Key key, String label, bool bold, VoidCallback onTap) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: DesignTokens.formDividerWidth,
            color: colors.hairline,
          ),
          TextButton(
            key: key,
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: colors.accent,
              minimumSize: const Size.fromHeight(54),
              shape: const RoundedRectangleBorder(),
              textStyle: AppType.body.copyWith(
                fontSize: 16,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            child: Text(label),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        button(
          const Key('whats-new-done'),
          'Got it',
          true,
          () => Navigator.of(context).pop(),
        ),
        if (widget.onSeeAll != null)
          button(const Key('whats-new-all'), 'See all changes', false, () {
            final go = widget.onSeeAll!;
            Navigator.of(context).pop();
            go();
          }),
      ],
    );
  }
}
