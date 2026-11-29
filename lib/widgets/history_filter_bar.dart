import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'popup_menu.dart';

/// One row of [HistoryMenuCard]. Icons are optional; when present they sit
/// before the label (category, event, account and payment glyphs). Selection
/// is shown by the accent label only; no tick glyph is drawn.
class HistoryMenuItem {
  final String value;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final bool dividerBefore;

  const HistoryMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.iconColor,
    this.dividerBefore = false,
  });
}

/// A filter pill in History's horizontally scrolling row. [active] tints it
/// with the theme accent; [open] is the short state while its menu is shown.
class HistoryFilterPill extends StatelessWidget {
  final String label;
  final bool active;
  final bool open;
  final bool leadingCalendar;
  final VoidCallback? onTap;

  /// When supplied, the trailing chevron becomes a close glyph with its own
  /// tap target (History's applied Custom Range pill). The label keeps its
  /// own tap, so both affordances share this one pill implementation.
  final VoidCallback? onClose;
  final String? closeTooltip;

  /// Widths/height come from the pill tokens so every pill shares geometry.
  static const double height = DesignTokens.pillHeight;
  static const double radius = DesignTokens.pillRadius;
  static const double padX = 13;
  static const double gap = 6;
  static const double calendarIcon = 16;
  static const double chevronIcon = DesignTokens.chipChevronSize;

  /// Active label/border/tint metrics. Local to the chip so no shared token
  /// (and no other screen) changes. The tint is a flat fill painted once,
  /// behind the label; it never becomes a blur or a second glyph.
  static const double activeTintAlpha = 0.10;
  static const double inactiveBorderAlpha = 0.09;
  /// w400 is deliberate: this device's font has no real 600 weight, so
  /// Flutter fakes w600 by stroking the glyphs, which reads as a glow/halo
  /// on light surfaces. Selection is shown by colour, border and tint.
  static const FontWeight activeWeight = FontWeight.w400;
  static const FontWeight inactiveWeight = FontWeight.w400;
  static const List<Shadow> noShadows = <Shadow>[];

  const HistoryFilterPill({
    super.key,
    required this.label,
    this.active = false,
    this.open = false,
    this.leadingCalendar = false,
    this.onTap,
    this.onClose,
    this.closeTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // Selection is one label at full opacity: accent + w600 on an accent
    // hairline over a flat accent tint. Nothing is painted twice, no shadow
    // or opacity is applied to the glyphs, and the colour never animates.
    final border = active
        ? colors.accent
        : colors.textPrimary.withValues(alpha: inactiveBorderAlpha);
    final text = active ? colors.accent : colors.textPrimary;
    final fill = active
        ? colors.accent.withValues(alpha: activeTintAlpha)
        : null;

    Widget labelContent({required bool withChevron}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leadingCalendar) ...[
              Icon(
                Icons.calendar_month_outlined,
                size: calendarIcon,
                color: text,
              ),
              const SizedBox(width: gap),
            ],
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.caption.copyWith(
                fontSize: DesignTokens.chipLabelSize,
                fontWeight: active ? activeWeight : inactiveWeight,
                color: text,
                shadows: noShadows,
              ),
            ),
            if (withChevron) ...[
              const SizedBox(width: gap),
              Icon(
                open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                size: chevronIcon,
                color: text,
              ),
            ],
          ],
        );

    final child = onClose == null
        ? InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: padX),
              child: labelContent(withChevron: true),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.only(left: padX),
                  child: labelContent(withChevron: false),
                ),
              ),
              const SizedBox(width: gap),
              SizedBox(
                width: 24,
                height: height,
                child: InkWell(
                  borderRadius: BorderRadius.circular(radius),
                  onTap: onClose,
                  child: Center(
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: text,
                      semanticLabel: closeTooltip,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: padX),
            ],
          );

    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: border),
        ),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// The one menu card reused by every pill and by the sort button. Popup
/// surface, 9% hairline, hugging its widest row; at most six 48 dp rows are
/// visible before the list scrolls. Rows use the shared [PopupMenuRow] so
/// every menu has the same geometry and tick-free selection.
class HistoryMenuCard extends StatelessWidget {
  static const double minWidth = 160;
  static const double itemHeight = 48;
  static const double maxVisibleItems = 6;
  static const double gap = 8;

  /// Same clamp as AppPopupPanel, expressed with local constants only.
  static double maxWidthOf(BuildContext context) =>
      MediaQuery.sizeOf(context).width - 2 * AppSpacing.popupEdge;

  final List<HistoryMenuItem> items;
  final String selected;
  final ValueChanged<String> onSelected;

  const HistoryMenuCard({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  double get _maxHeight => itemHeight * maxVisibleItems + DesignTokens.menuPadding * 2;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxWidth = maxWidthOf(context);
    // Icon-free menus (sort, compare, period) start labels at the 16dp
    // padding. Menus with any icon keep the slot on every row so all labels
    // share one left edge.
    final hasIcons = items.any((item) => item.icon != null);
    return ClipRRect(
      borderRadius: BorderRadius.circular(DesignTokens.menuRadius),
      // Same bounds as AppPopupPanel: hug the widest row, clamped to screen.
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
        child: IntrinsicWidth(
          child: Container(
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(DesignTokens.menuRadius),
              border: Border.all(
                color: colors.textPrimary.withValues(alpha: 0.09),
              ),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: _maxHeight),
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(DesignTokens.menuPadding),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in items) ...[
                        if (item.dividerBefore) ...[
                          const SizedBox(height: Spacing.xs),
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: colors.textPrimary.withValues(alpha: 0.07),
                          ),
                          const SizedBox(height: Spacing.xs),
                        ],
                        // One shared row widget for every menu: no tick and
                        // no selected-row pill, only the accent label.
                        PopupMenuRow(
                          icon: item.icon,
                          iconColor: item.iconColor,
                          label: item.label,
                          selected: item.value == selected,
                          reserveIconSlot: hasIcons,
                          onTap: () => onSelected(item.value),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens the shared menu under [anchorRect] with a 60% scrim. The anchor
/// widget is painted again above the scrim so the opened pill stays bright.
/// Returns the chosen value, or null when dismissed.
Future<String?> showHistoryMenu({
  required BuildContext context,
  required Rect anchorRect,
  required Widget anchorOverlay,
  required List<HistoryMenuItem> items,
  required String selected,
  bool alignRight = false,
}) {
  final screen = MediaQuery.sizeOf(context);
  const edge = AppSpacing.popupEdge;
  var left = anchorRect.left;
  // Same 16dp gutter, 160dp minimum and screen-32 maximum as AppPopupPanel.
  // The card itself hugs its widest row; when aligned right its edge stays
  // 16dp in.
  final alignToRight =
      alignRight || left + HistoryMenuCard.minWidth > screen.width - edge;
  if (alignToRight) left = anchorRect.right - HistoryMenuCard.minWidth;
  final maxLeft = (screen.width - edge - HistoryMenuCard.minWidth)
      .clamp(0.0, screen.width)
      .toDouble();
  left = left.clamp(edge, maxLeft).toDouble();
  const topGap = HistoryMenuCard.gap;
  var top = anchorRect.bottom + topGap;
  final maxHeight = HistoryMenuCard.itemHeight * HistoryMenuCard.maxVisibleItems +
      DesignTokens.menuPadding * 2;
  if (top + maxHeight > screen.height - Spacing.xs) {
    top = (anchorRect.top - topGap - maxHeight).clamp(
      Spacing.xs.toDouble(),
      screen.height.toDouble(),
    );
  }

  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss menu',
    barrierColor: Colors.black.withValues(alpha: 0.6),
    transitionDuration: Duration.zero,
    pageBuilder: (ctx, _, _) => Stack(
      children: [
        Positioned(
          left: anchorRect.left,
          top: anchorRect.top,
          width: anchorRect.width,
          height: anchorRect.height,
          child: IgnorePointer(child: anchorOverlay),
        ),
        if (alignToRight)
          Positioned(
            right: edge,
            top: top,
            child: HistoryMenuCard(
              items: items,
              selected: selected,
              onSelected: (value) => Navigator.of(ctx).pop(value),
            ),
          )
        else
          Positioned(
            left: left,
            top: top,
            child: HistoryMenuCard(
              items: items,
              selected: selected,
              onSelected: (value) => Navigator.of(ctx).pop(value),
            ),
          ),
      ],
    ),
  );
}
