import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../gestures.dart';
import 'floating_glass_pill.dart';
import 'hold_to_add.dart';
import 'press_scale.dart';
import 'pill_track.dart';
import 'tab_carry.dart' show PagePicture;

/// Phone-only floating bar: four tab items in a capsule plus a round Add
/// button. Sizes, radii and colours come from tokens and theme roles.
class FloatingBottomBar extends StatefulWidget {
  static const _labels = ['Home', 'History', 'Insights', 'Ledger'];

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onAdd;

  /// A segment with no add flow yet (Groups in Part 2) hides the button.
  final bool showAdd;

  /// What holding the button lets out; none for a plain button.
  final List<QuickAdd> drops;
  final ValueChanged<DropPick>? onDrop;

  /// A small picture of the page behind, for the glass of the drops.
  final PagePicture? Function()? page;

  const FloatingBottomBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onAdd,
    this.showAdd = true,
    this.drops = const [],
    this.onDrop,
    this.page,
  });

  /// Full-width fade behind the bar. Transparent to taps.
  static Widget scrim(AppColors colors) => FloatingGlassPill.scrim(colors);

  @override
  State<FloatingBottomBar> createState() => _FloatingBottomBarState();
}

class _FloatingBottomBarState extends State<FloatingBottomBar> {
  static const _labels = FloatingBottomBar._labels;

  /// The bar's own glass rests while the drops are out. Never disposed: a lock
  /// can take the bar away with the drops out, and they still report back.
  final ValueNotifier<bool> _dropsOut = ValueNotifier(false);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final duration = Motion.of(context, Motion.base);

    return FloatingBarFrame(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: FloatingBarCapsule(
              hold: _dropsOut,
              child: Stack(
                children: [
                  // One indicator that travels between tabs with the shared glide,
                  // so the selection moves rather than blinking.
                  PillTrack(
                    index: widget.selectedIndex,
                    count: _labels.length,
                    pill: _pill(context, colors),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < _labels.length; i++)
                        Expanded(child: _item(i, colors, duration)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (widget.showAdd) ...[
            const SizedBox(width: DesignTokens.navGap),
            HoldToAdd(
              drops: widget.onDrop == null ? const [] : widget.drops,
              onPick: (pick) => widget.onDrop?.call(pick),
              page: widget.page,
              open: _dropsOut,
              child: Builder(
                builder: (context) => PressScale(
                  pressedScale: 0.92,
                  child: _addButton(context, colors),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, AppColors colors) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.accentTint,
      borderRadius: BorderRadius.circular(AppShape.of(context).barItem),
    ),
  );

  Widget _item(int index, AppColors colors, Duration duration) {
    final selected = index == widget.selectedIndex;
    final tab = AppIcons.tabs[index];
    return FloatingBarItem(
      inkKey: Key('nav-${_labels[index].toLowerCase()}'),
      label: _labels[index],
      selected: selected,
      color: selected ? colors.accent : colors.textSecondary,
      restColor: colors.textSecondary,
      duration: duration,
      icon: (color) => Icon(
        selected ? tab.open : tab.rest,
        size: DesignTokens.navIcon,
        color: color,
      ),
      onTap: () {
        if (index == widget.selectedIndex) return;
        Haptics.selection();
        widget.onDestinationSelected(index);
      },
    );
  }

  Widget _addButton(BuildContext context, AppColors colors) {
    final corners = BorderRadius.circular(AppShape.of(context).bar);
    return Semantics(
      button: true,
      label: 'Add entry',
      child: Container(
        width: DesignTokens.addSize,
        height: DesignTokens.addSize,
        decoration: BoxDecoration(
          color: colors.accent,
          borderRadius: corners,
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: DesignTokens.navShadowBlur,
              offset: Offset(0, DesignTokens.navShadowY),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('home-add'),
            borderRadius: corners,
            onTap: () {
              // Let go after a hold: that was no tap.
              if (HoldToAdd.maybeOf(context)?.held ?? false) return;
              Haptics.tap();
              widget.onAdd();
            },
            child: SizedBox(
              width: DesignTokens.addSize,
              height: DesignTokens.addSize,
              child: Icon(
                AppIcons.add,
                size: AppIconObservedSize.fabGlyph,
                color: colors.onAccent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The floating bar's box: its height and capped text size. Shared with the
/// bar History shows while selecting.
class FloatingBarFrame extends StatelessWidget {
  const FloatingBarFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.15,
    child: Material(
      type: MaterialType.transparency,
      child: SizedBox(height: DesignTokens.navHeight, child: child),
    ),
  );
}

/// The frosted capsule the items sit in.
class FloatingBarCapsule extends StatelessWidget {
  const FloatingBarCapsule({super.key, required this.child, this.hold});

  final Widget child;

  /// Keeps the glass flat while true, see [FloatingGlassPill.hold].
  final ValueListenable<bool>? hold;

  @override
  Widget build(BuildContext context) => FloatingGlassPill(
    hold: hold,
    child: Container(
      height: DesignTokens.navHeight,
      padding: const EdgeInsets.all(DesignTokens.navPadding),
      child: child,
    ),
  );
}

/// One icon-over-label item of the floating bar.
class FloatingBarItem extends StatelessWidget {
  const FloatingBarItem({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.restColor,
    this.duration = Duration.zero,
    this.selected,
    this.enabled,
    this.hint,
    this.inkKey,
  });

  final String label;

  /// The glyph at the navigation icon size, in the given colour.
  final Widget Function(Color color) icon;
  final Color color;

  /// Where the icon's colour change starts from (a tab becoming selected).
  final Color? restColor;
  final Duration duration;
  final bool? selected;

  /// False reads as unavailable to TalkBack; the item still takes taps, to
  /// say why.
  final bool? enabled;
  final String? hint;
  final Key? inkKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      hint: hint,
      label: label,
      child: PressScale(
        pressedScale: 0.94,
        child: InkWell(
          key: inkKey,
          borderRadius: BorderRadius.circular(AppShape.of(context).barItem),
          // The scale is the press feedback; a highlight would sit on top of
          // the sliding indicator.
          highlightColor: Colors.transparent,
          onTap: onTap,
          child: SizedBox.expand(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<Color?>(
                  duration: duration,
                  curve: Motion.ease,
                  tween: ColorTween(begin: restColor ?? color, end: color),
                  builder: (context, iconColor, _) => icon(iconColor ?? color),
                ),
                const SizedBox(height: DesignTokens.navIconLabelGap),
                AnimatedDefaultTextStyle(
                  duration: duration,
                  curve: Motion.ease,
                  style: AppType.caption
                      .inFont(context)
                      .copyWith(
                        fontSize: DesignTokens.navLabel,
                        fontWeight: FontWeight.w500,
                        color: color,
                      ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
