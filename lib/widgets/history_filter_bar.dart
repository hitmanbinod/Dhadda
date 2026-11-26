import 'package:flutter/material.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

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

  /// Widths/height come from the pill tokens so every pill shares geometry.
  static const double height = DesignTokens.pillHeight;
  static const double radius = DesignTokens.pillRadius;
  static const double padX = 13;
  static const double gap = 6;
  static const double calendarIcon = 16;
  static const double chevronIcon = DesignTokens.chipChevronSize;

  const HistoryFilterPill({
    super.key,
    required this.label,
    this.active = false,
    this.open = false,
    this.leadingCalendar = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final fill = active ? colors.accent.withValues(alpha: 0.14) : null;
    final border = open
        ? colors.textPrimary.withValues(alpha: 0.30)
        : active
            ? colors.accent.withValues(alpha: 0.35)
            : colors.textPrimary.withValues(alpha: 0.09);
    final text = open ? colors.textPrimary : active ? colors.accent : colors.textSecondary;

    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: border),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: padX),
              child: Row(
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
                      fontWeight: FontWeight.w500,
                      color: text,
                    ),
                  ),
                  const SizedBox(width: gap),
                  Icon(
                    open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    size: chevronIcon,
                    color: text,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The one menu card reused by every pill and by the sort button. Popup
/// surface, 9% hairline, hugging its widest row; at most six 44 dp rows are
/// visible before the list scrolls.
class HistoryMenuCard extends StatelessWidget {
  static const double minWidth = DesignTokens.menuMinWidth;
  static const double itemHeight = 44;
  static const double maxVisibleItems = 6;
  static const double gap = 8;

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
    final maxWidth = MediaQuery.sizeOf(context).width - 2 * Spacing.screen;
    return ClipRRect(
      borderRadius: BorderRadius.circular(DesignTokens.menuRadius),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: minWidth,
          maxWidth: maxWidth,
        ),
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
                    crossAxisAlignment: CrossAxisAlignment.center,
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
                        _Item(
                          item: item,
                          isSelected: item.value == selected,
                          maxWidth: maxWidth,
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

class _Item extends StatelessWidget {
  final HistoryMenuItem item;
  final bool isSelected;
  final double maxWidth;
  final VoidCallback onTap;

  const _Item({
    required this.item,
    required this.isSelected,
    required this.maxWidth,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final text = isSelected ? colors.accent : colors.textPrimary;
    return SizedBox(
      height: HistoryMenuCard.itemHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isSelected ? colors.accent.withValues(alpha: 0.14) : null,
          borderRadius: BorderRadius.circular(DesignTokens.menuItemRadius),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(DesignTokens.menuItemRadius),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.menuItemPaddingX,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (item.icon != null) ...[
                    Icon(
                      item.icon,
                      size: 18,
                      color: item.iconColor ?? colors.textSecondary,
                    ),
                    const SizedBox(width: Spacing.sm),
                  ],
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxWidth -
                          2 * DesignTokens.menuItemPaddingX -
                          (item.icon == null ? 0 : 18 + Spacing.sm),
                    ),
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.body.copyWith(
                        fontSize: DesignTokens.menuLabelSize,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: text,
                      ),
                    ),
                  ),
                ],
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
  var left = anchorRect.left;
  if (alignRight ||
      left + HistoryMenuCard.minWidth > screen.width - Spacing.screen) {
    left = anchorRect.right - HistoryMenuCard.minWidth;
  }
  final maxLeft = (screen.width - HistoryMenuCard.minWidth - Spacing.xs)
      .clamp(0.0, screen.width)
      .toDouble();
  left = left.clamp(Spacing.xs.toDouble(), maxLeft).toDouble();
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
