import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'floating_glass_pill.dart';
import 'press_scale.dart';
import 'pill_track.dart';

/// Phone-only floating bar: four tab items in a capsule plus a round Add
/// button. Sizes, radii and colours come from tokens and theme roles.
class FloatingBottomBar extends StatelessWidget {
  static const _assets = [
    'assets/icons/nav_home.svg',
    'assets/icons/nav_history.svg',
    'assets/icons/nav_insights.svg',
    'assets/icons/nav_ledger.svg',
  ];
  static const _labels = ['Home', 'History', 'Insights', 'Ledger'];

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onAdd;

  /// A segment with no add flow yet (Groups in Part 2) hides the button.
  final bool showAdd;

  const FloatingBottomBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.onAdd,
    this.showAdd = true,
  });

  /// Full-width fade behind the bar. Transparent to taps.
  static Widget scrim(AppColors colors) => FloatingGlassPill.scrim(colors);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final duration = Motion.of(context, Motion.base);

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: DesignTokens.navHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: FloatingGlassPill(
                  child: Container(
                      height: DesignTokens.navHeight,
                      padding: const EdgeInsets.all(DesignTokens.navPadding),
                      child: Stack(
                        children: [
                          // One indicator that travels between tabs with the shared glide,
                          // so the selection moves rather than blinking.
                          PillTrack(
                            index: selectedIndex,
                            count: _labels.length,
                            pill: _pill(colors),
                          ),
                          Row(
                            children: [
                              for (var i = 0; i < _labels.length; i++)
                                Expanded(
                                  child: _item(context, i, colors, duration),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ),
              if (showAdd) ...[
                const SizedBox(width: DesignTokens.navGap),
                PressScale(pressedScale: 0.92, child: _addButton(colors)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(AppColors colors) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.selectedFill,
      borderRadius: BorderRadius.circular(DesignTokens.navItemRadius),
    ),
  );

  Widget _item(
    BuildContext context,
    int index,
    AppColors colors,
    Duration duration,
  ) {
    final selected = index == selectedIndex;
    final color = selected ? colors.accent : colors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: _labels[index],
      child: PressScale(
        pressedScale: 0.94,
        child: InkWell(
        key: Key('nav-${_labels[index].toLowerCase()}'),
        borderRadius: BorderRadius.circular(DesignTokens.navItemRadius),
        // The scale is the press feedback; a highlight would sit on top of
        // the sliding indicator.
        highlightColor: Colors.transparent,
        onTap: () {
          if (index == selectedIndex) return;
          Haptics.selection();
          onDestinationSelected(index);
        },
        child: SizedBox.expand(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder<Color?>(
                duration: duration,
                curve: Motion.ease,
                tween: ColorTween(begin: colors.textSecondary, end: color),
                builder: (context, iconColor, _) => SvgPicture.asset(
                  _assets[index],
                  width: DesignTokens.navIcon,
                  height: DesignTokens.navIcon,
                  colorFilter: ColorFilter.mode(
                    iconColor ?? color,
                    BlendMode.srcIn,
                  ),
                ),
              ),
              const SizedBox(height: DesignTokens.navIconLabelGap),
              AnimatedDefaultTextStyle(
                duration: duration,
                curve: Motion.ease,
                style: AppType.caption.copyWith(
                  fontSize: DesignTokens.navLabel,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
                child: Text(
                  _labels[index],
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

  Widget _addButton(AppColors colors) {
    return Semantics(
      button: true,
      label: 'Add entry',
      child: Container(
        width: DesignTokens.addSize,
        height: DesignTokens.addSize,
        decoration: BoxDecoration(
          color: colors.accent,
          shape: BoxShape.circle,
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
            customBorder: const CircleBorder(),
            onTap: () {
              Haptics.tap();
              onAdd();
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
