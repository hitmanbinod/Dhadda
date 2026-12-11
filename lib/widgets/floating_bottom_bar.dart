import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'press_scale.dart';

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
  static const _slide = Duration(milliseconds: 300);
  static const _slideCurve = Cubic(0.77, 0, 0.175, 1);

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
  static Widget scrim(AppColors colors, {double bottom = 0}) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom,
      height: DesignTokens.scrimHeight,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, DesignTokens.scrimStop],
              colors: [
                colors.background.withValues(alpha: 0),
                colors.background,
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final duration = Motion.of(context, Motion.base);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final border = dark
        ? colors.hairline.withValues(alpha: DesignTokens.navBorderAlpha)
        : colors.cardBorder;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15);

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: DesignTokens.navHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                // A translucent material: content scrolls under the capsule
                // and stays faintly visible through the blur.
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(DesignTokens.navRadius),
                  // Grouped with the top bar's blur (RootShell's
                  // BackdropGroup): one screen read for both materials.
                  child: BackdropFilter.grouped(
                    filter: ImageFilter.blur(
                      sigmaX: DesignTokens.navBlur,
                      sigmaY: DesignTokens.navBlur,
                    ),
                    child: Container(
                      height: DesignTokens.navHeight,
                      padding: const EdgeInsets.all(DesignTokens.navPadding),
                      decoration: BoxDecoration(
                        color: colors.surface2.withValues(
                          alpha: DesignTokens.navCapsuleFillAlpha,
                        ),
                        borderRadius: BorderRadius.circular(
                          DesignTokens.navRadius,
                        ),
                        border: Border.all(color: border),
                      ),
                      child: Stack(
                        children: [
                          // One indicator that slides between tabs, so the
                          // selection moves rather than blinking in place.
                          AnimatedAlign(
                            // On-screen movement: strong ease-in-out, 300ms.
                            duration: Motion.of(context, _slide),
                            curve: _slideCurve,
                            alignment: Alignment(
                              -1 + 2 * selectedIndex / (_labels.length - 1),
                              0,
                            ),
                            child: FractionallySizedBox(
                              widthFactor: 1 / _labels.length,
                              heightFactor: 1,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.selectedFill,
                                  borderRadius: BorderRadius.circular(
                                    DesignTokens.navItemRadius,
                                  ),
                                ),
                              ),
                            ),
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
