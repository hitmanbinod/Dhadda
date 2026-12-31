import 'package:flutter/material.dart';

import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'app_icon.dart';
import 'category_grid.dart';
import 'choice_grid.dart';
import 'form/form.dart';

/// The one "Choose category" sheet: every category, in the columns of
/// [ChoiceGrid], then "New". Returns the picked or newly made id, or null when dismissed.
/// [disabled] ids are faded and cannot be tapped; [caption] says why.
Future<String?> showCategoryPicker(
  BuildContext context,
  ExpenseStore store, {
  String type = 'expense',
  String? selectedId,
  Set<String> disabled = const {},
  String? caption,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.of(context).surface2,
  barrierColor: SheetStyle.scrimOf(context),
  shape: SheetStyle.shape(context),
  builder: (_) => _CategoryPicker(
    store: store,
    type: type,
    selectedId: selectedId,
    disabled: disabled,
    caption: caption,
  ),
);

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.store,
    required this.type,
    required this.selectedId,
    required this.disabled,
    required this.caption,
  });

  final ExpenseStore store;
  final String type;
  final String? selectedId;
  final Set<String> disabled;
  final String? caption;

  Future<void> _new(BuildContext context) async {
    final id = await createCategory(context, store, type: type);
    if (id != null && context.mounted) Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget tile({
      required Key key,
      required String label,
      required IconData icon,
      required bool selected,
      required VoidCallback? onTap,
      required Widget face,
    }) => ChoiceTile(
      key: key,
      label: label,
      icon: icon,
      selected: selected,
      radius: DesignTokens.formPaymentTileRadius,
      padding: ChoiceGrid.tilePadding,
      onTap: onTap,
      content: face,
    );

    return FormSheetShell(
      title: 'Choose category',
      footer: null,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final columns = ChoiceGrid.columnsFor(context, box.maxWidth);
            final width = (box.maxWidth - Spacing.sm * (columns - 1)) / columns;
            Widget slot(Widget child) => SizedBox(
              width: width,
              height: DesignTokens.formChoiceTileHeight,
              child: child,
            );
            return Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.sm,
              children: [
                for (final c in store.categoriesOf(type))
                  slot(() {
                    final off = disabled.contains(c.id);
                    final item = categoryChoiceItem(c);
                    final selected = c.id == selectedId;
                    final child = tile(
                      key: ValueKey('category-${c.id}'),
                      label: c.name,
                      icon: item.icon,
                      selected: selected,
                      onTap: off ? null : () => Navigator.of(context).pop(c.id),
                      face: ChoiceFace(item: item, selected: selected),
                    );
                    return off
                        ? Semantics(
                            enabled: false,
                            child: Opacity(opacity: 0.4, child: child),
                          )
                        : child;
                  }()),
                slot(
                  tile(
                    key: const Key('add-new-category'),
                    label: 'New',
                    icon: AppIcons.add,
                    selected: false,
                    onTap: () => _new(context),
                    face: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AppIcon(
                          AppIcons.add,
                          size: AppIconSize.row,
                          color: colors.accent,
                        ),
                        const SizedBox(height: Spacing.xs),
                        Text(
                          'New',
                          style: AppType.caption.copyWith(
                            fontSize: DesignTokens.formChoiceLabelSize,
                            fontWeight: FontWeight.w600,
                            color: colors.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        if (caption != null) ...[
          const SizedBox(height: Spacing.md),
          Text(
            caption!,
            style: AppType.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      ],
    );
  }
}
