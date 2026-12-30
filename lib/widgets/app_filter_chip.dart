import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/haptics.dart';

import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'segmented_tabs.dart';

/// The one filter chip used by History, Insights and Lent.
///
/// The label is a single [Text], built once, with a fully opaque colour and
/// no shadow, blur or opacity. There is no hidden bold copy and no style
/// animation: changing [active] restyles the chip immediately.
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    super.key,
    required this.label,
    this.active = false,
    this.leadingCalendar = false,
    this.leadingIcon,
    this.trailingIcon,
    this.onTap,
    this.onClose,
    this.closeTooltip,
    this.stretch = false,
    this.largeTarget = false,
    this.onCard = false,
  });

  /// For a standalone chip (Ledger's filters, the person and suggestion
  /// chips): the chip keeps its 36dp look but its tap area grows to 48dp, so
  /// the control is 6dp taller above and below. Rows of chips that already
  /// sit in a 48dp bar leave it off.
  final bool largeTarget;

  /// The chip sits on a card or a sheet, not on the page: its fill is the
  /// field colour, or it would not show.
  final bool onCard;

  /// Set when the chip is given a fixed share of a row (Ledger's filters):
  /// the label then shortens with an ellipsis instead of overflowing. Leave
  /// false inside horizontally scrolling rows, which have no width to share.
  final bool stretch;

  /// Spacing between neighbouring chips.
  static const double gap = DesignTokens.chipGap;

  /// Chip geometry. Local so no shared token moves.
  static const double height = 36;
  static const double targetHeight = 48;
  static const double radius = 18;
  static const double paddingX = 14;

  /// At the end of a chip with a trailing glyph.
  static const double paddingEnd = 10;
  static const double labelSize = 14;
  static const double iconSize = 18;
  static const double leadingIconSize = 18;
  static const double iconGap = 6;
  static const double closeSlot = 24;

  /// The accent is blended onto the surface with a solid result; no
  /// [Opacity] widget or alpha-reduced label colour is involved.
  static const double tintAlpha = 0.14;
  static const FontWeight activeWeight = FontWeight.w500;
  static const FontWeight inactiveWeight = FontWeight.w500;

  final String label;
  final bool active;
  final bool leadingCalendar;

  /// Optional glyph before the label, e.g. Compare's arrows.
  final IconData? leadingIcon;

  /// Optional trailing chevron (or any other glyph). Its colour is the
  /// label colour, with no opacity.
  final IconData? trailingIcon;

  final VoidCallback? onTap;

  /// When set, the trailing glyph becomes a close button with its own tap
  /// target (History's applied Custom Range pill).
  final VoidCallback? onClose;
  final String? closeTooltip;

  /// A solid colour: a 14% accent tint alpha-blended onto the surface.
  static Color solidAccentFill(Color accent, Color surface) {
    final tint = Color.fromARGB(
      (tintAlpha * 255).round(),
      (accent.r * 255).round().clamp(0, 255),
      (accent.g * 255).round().clamp(0, 255),
      (accent.b * 255).round().clamp(0, 255),
    );
    return Color.alphaBlend(tint, surface);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final base = onCard
        ? Color.alphaBlend(colors.surface2, colors.card)
        : colors.card;
    final fill = active ? solidAccentFill(colors.accent, base) : base;
    final labelColor = active
        ? SegmentedTabs.legibleOn(colors.accent, fill, colors.textPrimary)
        : colors.textPrimary;
    final shape = BorderRadius.circular(radius);

    final leading = leadingIcon ?? (leadingCalendar ? AppIcons.calendar : null);
    final labelRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading != null) ...[
          Icon(leading, size: leadingIconSize, color: labelColor),
          const SizedBox(width: iconGap),
        ],
        Flexible(
          fit: FlexFit.loose,
          flex: stretch ? 1 : 0,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.caption.copyWith(
              fontSize: labelSize,
              fontWeight: active ? activeWeight : inactiveWeight,
              color: labelColor,
            ),
          ),
        ),
      ],
    );

    // A chip change ticks. Handlers that already tick are absorbed by
    // Haptics.selection's 80 ms guard, never doubled.
    final VoidCallback? tapped = onTap != null
        ? () {
            Haptics.selection();
            onTap!();
          }
        : onTap;

    final Widget child = onClose == null
        ? InkWell(
            borderRadius: shape,
            onTap: tapped,
            child: Padding(
              padding: EdgeInsets.only(
                left: paddingX,
                right: trailingIcon == null ? paddingX : paddingEnd,
              ),
              // Centred: a chip stretched to an equal share of a row keeps its
              // label in the middle; content-sized chips are unaffected.
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(flex: stretch ? 1 : 0, child: labelRow),
                  if (trailingIcon != null) ...[
                    const SizedBox(width: iconGap),
                    Icon(trailingIcon, size: iconSize, color: labelColor),
                  ],
                ],
              ),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: shape,
                onTap: tapped,
                child: Padding(
                  padding: const EdgeInsets.only(left: paddingX),
                  child: labelRow,
                ),
              ),
              const SizedBox(width: iconGap - (closeSlot - iconSize) / 2),
              SizedBox(
                width: closeSlot,
                height: height,
                child: InkWell(
                  borderRadius: shape,
                  onTap: onClose,
                  child: Center(
                    child: Icon(
                      AppIcons.close,
                      size: iconSize,
                      color: labelColor,
                      semanticLabel: closeTooltip,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: paddingEnd - (closeSlot - iconSize) / 2),
            ],
          );

    final chip = SizedBox(
      height: height,
      child: DecoratedBox(
        // A small card: the theme's outline and lit top line, no shadow.
        decoration: CardDecoration(
          fill: fill,
          edge: active
              ? colors.accent.withValues(
                  alpha: SegmentedTabs.selectedBorderAlpha,
                )
              : colors.cardEdge,
          gleam: active ? colors.gleam.withValues(alpha: 0) : colors.gleam,
          shadow: colors.cardShadow.withValues(alpha: 0),
          radius: shape,
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
    if (!largeTarget) return chip;
    // The strip above and below the chip takes the tap too.
    final target = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tapped,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: (targetHeight - height) / 2,
        ),
        child: chip,
      ),
    );
    // One 48dp screen-reader node for the chip, not a 36dp one inside it.
    if (onClose != null) return target;
    return Semantics(
      button: true,
      selected: active,
      label: label,
      onTap: tapped,
      excludeSemantics: true,
      child: target,
    );
  }
}
