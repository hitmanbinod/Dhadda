import 'package:flutter/material.dart';

import '../models.dart';
import '../theme/app_spacing.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'category_icon.dart';
import 'menu_icons.dart';
import 'popup_menu.dart';

/// One row of [HistoryMenuCard]. Icons are optional; when present they sit
/// before the label (category, event, account and payment glyphs). Selection
/// is shown by the accent label only; no tick glyph is drawn.
class HistoryMenuItem {
  final String value;
  final String label;
  final IconData? icon;

  /// Full widget form for rows that need an emoji-aware or account glyph.
  final Widget? iconWidget;
  final Color? iconColor;
  final bool dividerBefore;

  /// A small-caps section label: not selectable, never the selected value.
  final bool isHeader;

  const HistoryMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.iconWidget,
    this.iconColor,
    this.dividerBefore = false,
    this.isHeader = false,
  });

  const HistoryMenuItem.header(this.label, {this.dividerBefore = false})
    : value = '',
      icon = null,
      iconWidget = null,
      iconColor = null,
      isHeader = true;
}

/// The Category menu for both History and Insights, following the Type pill.
/// Type Expense lists only expense categories, Income only income; All lists
/// both under "Expense" and "Income" section headers. "All categories" is
/// always first.
List<HistoryMenuItem> categoryMenuItems(
  Iterable<Category> categories,
  String type,
) {
  Iterable<Category> of(String kind) => categories.where((c) => c.type == kind);
  HistoryMenuItem row(Category c) => HistoryMenuItem(
    value: c.id,
    label: c.name,
    iconWidget: CategoryIcon(
      category: c,
      size: DesignTokens.menuIcon,
      color: c.colorValue,
    ),
  );
  final items = <HistoryMenuItem>[
    const HistoryMenuItem(
      value: 'all',
      label: 'All categories',
      icon: menuAllIcon,
    ),
  ];
  if (type == 'all') {
    var first = true;
    for (final kind in const ['expense', 'income']) {
      final group = of(kind).toList();
      if (group.isEmpty) continue;
      items.add(
        HistoryMenuItem.header(
          kind == 'expense' ? 'Expense' : 'Income',
          dividerBefore: !first,
        ),
      );
      items.addAll(group.map(row));
      first = false;
    }
  } else {
    items.addAll(of(type).map(row));
  }
  return items;
}

/// True when [categoryId] (not 'all') is a known category of the other kind
/// than [type], so changing Type to [type] must reset the category.
bool categoryMismatchesType(
  Iterable<Category> categories,
  String categoryId,
  String type,
) {
  if (categoryId == 'all' || type == 'all') return false;
  for (final c in categories) {
    if (c.id == categoryId) return c.type != type;
  }
  return false;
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

  double get _maxHeight =>
      itemHeight * maxVisibleItems + DesignTokens.menuPadding * 2;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxWidth = maxWidthOf(context);
    // Icon-free menus (sort, compare, period) start labels at the 16dp
    // padding. Menus with any icon keep the slot on every row so all labels
    // share one left edge.
    final hasIcons = items.any(
      (item) =>
          !item.isHeader && (item.icon != null || item.iconWidget != null),
    );
    return ClipRRect(
      borderRadius: AppShape.of(context).cornerRadius(DesignTokens.menuRadius),
      // Same bounds as AppPopupPanel: hug the widest row, clamped to screen.
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
        child: IntrinsicWidth(
          child: Container(
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: AppShape.of(context).cornerRadius(DesignTokens.menuRadius),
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
                        if (item.isHeader)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                            child: Text(
                              item.label.toUpperCase(),
                              style: AppType.captionStrong.copyWith(
                                fontSize: 11,
                                letterSpacing: 0.6,
                                color: colors.textSecondary,
                              ),
                            ),
                          )
                        else
                          // One shared row widget for every menu: no tick and
                          // no selected-row pill, only the accent label.
                          PopupMenuRow(
                            icon: item.icon,
                            iconWidget: item.iconWidget,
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

/// Opens the shared menu under [anchorRect]. The chip underneath stays
/// painted exactly once and is not dimmed, so its label cannot ghost or
/// fade while the menu is open. Returns the chosen value, or null when
/// dismissed.
Future<String?> showHistoryMenu({
  required BuildContext context,
  required Rect anchorRect,
  required List<HistoryMenuItem> items,
  required String selected,
  bool alignRight = false,
}) {
  final screen = MediaQuery.sizeOf(context);
  // The card hugs its widest row (160dp minimum, screen-32 maximum), so it is
  // placed once its real size is known: the anchor's left edge when it fits,
  // otherwise shifted left to stay popupEdge inside the right edge; with
  // [alignRight] its right edge sits at that gutter. It opens 8dp below the
  // anchor, or above it when there is no room below.
  final placement = PopupMenuPlacement(
    anchor: anchorRect,
    gap: HistoryMenuCard.gap,
    topLimit: Spacing.xs.toDouble(),
    bottomLimit: screen.height - Spacing.xs,
    edgeMargin: AppSpacing.popupEdge,
    alignLeft: !alignRight,
  );

  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss menu',
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (ctx, _, _) => Stack(
      children: [
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: placement,
            child: HistoryMenuCard(
              items: items,
              selected: selected,
              onSelected: (value) => Navigator.of(ctx).pop(value),
            ),
          ),
        ),
      ],
    ),
  );
}
