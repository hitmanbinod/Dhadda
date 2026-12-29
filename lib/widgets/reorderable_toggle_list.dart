import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import 'app_card.dart';
import 'settings_row.dart';

/// One line of a [ReorderableToggleList].
class ToggleListItem {
  final String id;
  final String title;
  final String description;
  final bool visible;

  /// A locked row is always on and stays where it is: it shows "Always on"
  /// instead of a switch and has no drag handle.
  final bool locked;

  /// An extra control for this row, under its text and in line with it.
  final Widget? below;

  /// The row opens something: a chevron in place of the switch.
  final VoidCallback? onOpen;

  /// It cannot be moved, though it is not [locked].
  final bool fixed;

  const ToggleListItem({
    required this.id,
    required this.title,
    required this.description,
    required this.visible,
    this.locked = false,
    this.below,
    this.onOpen,
    this.fixed = false,
  });
}

/// Drag proxy that keeps the shape of a card segment, so a lifted middle row
/// stays square and a lifted first or last row keeps its rounded corners.
ReorderItemProxyDecorator segmentProxyDecorator(
  AppColors colors,
  AppShape shape,
  int count,
) {
  final radius = Radius.circular(shape.panel);
  return (child, index, animation) {
    final lift = Curves.easeOut.transform(animation.value);
    return Material(
      type: MaterialType.transparency,
      elevation: 4 * lift,
      shadowColor: colors.shadow.withValues(alpha: 0.3),
      borderRadius: BorderRadius.vertical(
        top: index == 0 ? radius : Radius.zero,
        bottom: index == count - 1 ? radius : Radius.zero,
      ),
      child: child,
    );
  };
}

/// The one reorderable list of switchable rows: Edit home and Edit insights.
/// Rows are [AppCardSegment]s (a drag handle, a title and one description, a
/// switch). The caption under the card says how to reorder; reorder is also
/// offered to screen readers as Move up / Move down.
class ReorderableToggleList extends StatelessWidget {
  final List<ToggleListItem> items;

  /// Row key is `<rowKeyPrefix><id>`, switch key `<switchKeyPrefix><id>`.
  final String rowKeyPrefix;
  final String switchKeyPrefix;
  final void Function(int oldIndex, int newIndex) onReorder;
  final void Function(int index, bool visible) onToggle;
  final ScrollController? controller;

  const ReorderableToggleList({
    super.key,
    required this.items,
    required this.rowKeyPrefix,
    required this.switchKeyPrefix,
    required this.onReorder,
    required this.onToggle,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ReorderableListView.builder(
      scrollController: controller,
      padding: const EdgeInsets.fromLTRB(
        Spacing.screen,
        Spacing.sm,
        Spacing.screen,
        Spacing.block,
      ),
      buildDefaultDragHandles: false,
      itemCount: items.length,
      proxyDecorator: segmentProxyDecorator(
        colors,
        AppShape.of(context),
        items.length,
      ),
      onReorderItem: onReorder,
      footer: Padding(
        padding: const EdgeInsets.only(top: Spacing.sm),
        child: Text(
          'Drag to reorder',
          style: AppType.caption.copyWith(color: colors.textSecondary),
        ),
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        return AppCardSegment(
          key: ValueKey('$rowKeyPrefix${item.id}'),
          first: index == 0,
          last: index == items.length - 1,
          dividerIndent: Spacing.xs + Sizes.minTap + Spacing.xs,
          child: item.below == null
              ? _row(context, colors, item, index)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _row(context, colors, item, index),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Spacing.xs + Sizes.minTap + Spacing.xs,
                        0,
                        Spacing.lg,
                        Spacing.md,
                      ),
                      child: item.below,
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _row(
    BuildContext context,
    AppColors colors,
    ToggleListItem item,
    int index,
  ) {
    final lead = item.locked
        ? Semantics(
            label: '${item.title} is always shown first',
            child: SizedBox.square(
              dimension: Sizes.minTap,
              child: Icon(AppIcons.lock, size: 20, color: colors.textSecondary),
            ),
          )
        : item.fixed
        ? SizedBox.square(
            dimension: Sizes.minTap,
            child: Icon(
              AppIcons.stacked,
              size: 22,
              color: colors.textSecondary,
            ),
          )
        : Semantics(
            label: 'Reorder ${item.title}',
            button: true,
            child: ReorderableDragStartListener(
              index: index,
              child: SizedBox.square(
                dimension: Sizes.minTap,
                child: Icon(
                  AppIcons.dragHandle,
                  size: 22,
                  color: colors.textSecondary,
                ),
              ),
            ),
          );
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.xs,
          Spacing.xs,
          Spacing.lg,
          Spacing.xs,
        ),
        child: Row(
          children: [
            lead,
            const SizedBox(width: Spacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Spacing.sm),
            if (item.locked)
              Text(
                'Always on',
                style: AppType.caption.copyWith(color: colors.textSecondary),
              )
            else if (item.onOpen != null)
              const SettingsChevron()
            else
              Semantics(
                toggled: item.visible,
                label: item.title,
                child: Switch(
                  key: Key('$switchKeyPrefix${item.id}'),
                  value: item.visible,
                  onChanged: (value) => onToggle(index, value),
                ),
              ),
          ],
        ),
      ),
    );
    if (item.onOpen == null) return row;
    return MergeSemantics(
      child: InkWell(onTap: item.onOpen, child: row),
    );
  }
}
