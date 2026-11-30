import 'package:flutter/material.dart';
import '../../theme/app_icons.dart';

import '../../theme/app_spacing.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import 'sheet_style.dart';

/// One row of a selection sheet. The tile is the existing 40dp account tile;
/// the label carries the accent when selected and a check marks the pick.
class PickerItem<T> {
  final T value;
  final String label;
  final IconData icon;

  const PickerItem({
    required this.value,
    required this.label,
    required this.icon,
  });
}

/// Selection counterpart of [FormSheet]. Account and Event fields open this
/// instead of a dropdown; its last row creates a new entry through FormSheet.
Future<T?> showPickerSheet<T>(
  BuildContext context, {
  required String title,
  required List<PickerItem<T>> items,
  required T selected,
  required String newLabel,
  required Future<T?> Function() onCreateNew,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (context) => PickerSheet<T>(
      title: title,
      items: items,
      selected: selected,
      newLabel: newLabel,
      onCreateNew: onCreateNew,
    ),
  );
}

class PickerSheet<T> extends StatelessWidget {
  const PickerSheet({
    super.key,
    required this.title,
    required this.items,
    required this.selected,
    required this.newLabel,
    required this.onCreateNew,
  });

  final String title;
  final List<PickerItem<T>> items;
  final T selected;
  final String newLabel;
  final Future<T?> Function() onCreateNew;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          DesignTokens.accountSheetTopPadding,
          AppSpacing.page,
          MediaQuery.viewInsetsOf(context).bottom +
              DesignTokens.accountSheetBottomPadding,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetStyle.handle(colors),
            const SizedBox(height: Spacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
              child: Text(
                title,
                style: AppType.title.copyWith(
                  fontSize: DesignTokens.accountSheetTitleSize,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: Spacing.sm),
            Container(
              decoration: BoxDecoration(
                color: colors.card,
                borderRadius: Radii.cardLargeRadius,
                border: Border.all(color: colors.cardBorder),
              ),
              child: ClipRRect(
                borderRadius: Radii.cardLargeRadius,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      _row(context, colors, items[i]),
                      Divider(
                        height: DesignTokens.formDividerWidth,
                        thickness: DesignTokens.formDividerWidth,
                        indent: DesignTokens.accountSheetHairlineIndent,
                        color: colors.hairline,
                      ),
                    ],
                    _newRow(context, colors),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, AppColors colors, PickerItem<T> item) {
    final isSelected = item.value == selected;
    return InkWell(
      key: ValueKey('picker-${item.label}'),
      onTap: () => Navigator.of(context).pop<T>(item.value),
      child: SizedBox(
        height: DesignTokens.accountSheetRowHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
          child: Row(
            children: [
              Container(
                width: DesignTokens.accountSheetTile,
                height: DesignTokens.accountSheetTile,
                decoration: BoxDecoration(
                  color: colors.accent.withValues(
                    alpha: DesignTokens.accountSheetTileFillAlpha,
                  ),
                  borderRadius: BorderRadius.circular(
                    DesignTokens.accountSheetTileRadius,
                  ),
                ),
                child: Center(
                  child: Icon(
                    item.icon,
                    size: DesignTokens.accountSheetIcon,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.accountSheetNameSize,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected ? colors.accent : colors.textPrimary,
                  ),
                ),
              ),
              if (isSelected)
                Icon(
                  AppIcons.check,
                  size: DesignTokens.accountSheetCheck,
                  color: colors.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _newRow(BuildContext context, AppColors colors) => InkWell(
        key: const Key('picker-new'),
        onTap: () async {
          final created = await onCreateNew();
          if (created != null && context.mounted) {
            Navigator.of(context).pop<T>(created);
          }
        },
        child: SizedBox(
          height: DesignTokens.accountSheetRowHeight,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
            child: Row(
              children: [
                Container(
                  width: DesignTokens.accountSheetTile,
                  height: DesignTokens.accountSheetTile,
                  decoration: BoxDecoration(
                    color: colors.accent.withValues(
                      alpha: DesignTokens.accountSheetTileFillAlpha,
                    ),
                    borderRadius: BorderRadius.circular(
                      DesignTokens.accountSheetTileRadius,
                    ),
                  ),
                  child: Icon(
                    AppIcons.add,
                    size: DesignTokens.accountSheetIcon,
                    color: colors.accent,
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Text(
                  newLabel,
                  style: AppType.body.copyWith(
                    fontSize: DesignTokens.accountSheetNameSize,
                    fontWeight: FontWeight.w500,
                    color: colors.accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
