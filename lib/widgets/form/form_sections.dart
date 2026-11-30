import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models.dart';
import '../../theme/palette.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import '../account_icon.dart';
import '../picker_pager.dart';
import '../segmented_tabs.dart';

/// Presentation-only pieces shared by every `FormSheet`: one field, one
/// preview tile, one icon grid, one colour grid and one segmented control.
/// All sizes are local so no shared token or `AppSpacing` value moves.

const double formFieldHeight = 60;
const double formFieldRadius = 14;
const double formPreviewSize = 60;
const double formPreviewRadius = 16;
const double formIconCell = 48;
const double formIconTileRadius = 14;
const double formSwatchSize = 36;
const double formSwatchTarget = 48;
const int formIconsPerPage = 12;

/// One filled, borderless field: a 12sp label above a 16sp value inside a
/// 60dp surface-variant container with a 14dp radius.
class FormSheetField extends StatelessWidget {
  const FormSheetField({
    super.key,
    required this.label,
    required this.controller,
    this.hint = '',
    this.fieldKey,
    this.keyboardType,
    this.inputFormatters = const [],
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.done,
    this.onChanged,
    this.onSubmitted,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final Key? fieldKey;
  final TextInputType? keyboardType;
  final List<TextInputFormatter> inputFormatters;
  final TextCapitalization textCapitalization;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: formFieldHeight,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(formFieldRadius),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppType.caption.copyWith(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: 20,
            child: TextField(
              key: fieldKey,
              controller: controller,
              keyboardType: keyboardType,
              inputFormatters: inputFormatters,
              textCapitalization: textCapitalization,
              textInputAction: textInputAction,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              cursorColor: colors.accent,
              style: AppType.body.copyWith(
                fontSize: 16,
                color: colors.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: AppType.body.copyWith(
                  fontSize: 16,
                  color: colors.textSecondary,
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A single tappable icon choice. [key] doubles as the stable widget key
/// suffix, so existing `account-icon-*` / `form-icon-*` tests keep working.
class FormIconChoice {
  const FormIconChoice({required this.key, required this.icon});

  final String key;
  final IconData icon;
}

/// 6-column, 48dp icon cells, 12 per page, with the shared page dots. The
/// selected tile is a 14dp solid blend of the chosen colour over the surface.
class FormIconGrid extends StatelessWidget {
  const FormIconGrid({
    super.key,
    required this.choices,
    required this.selectedKey,
    required this.tint,
    required this.onSelected,
    this.semanticLabel = 'Icon pages',
    this.keyPrefix = 'form-grid',
    this.keyForWidget,
  });

  final List<FormIconChoice> choices;
  final String selectedKey;
  final Color tint;
  final ValueChanged<String> onSelected;
  final String semanticLabel;
  final String keyPrefix;
  final String Function(String key)? keyForWidget;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[];
    for (var i = 0; i < choices.length; i += formIconsPerPage) {
      final page = choices.skip(i).take(formIconsPerPage).toList();
      pages.add(
        GridView.count(
          crossAxisCount: 6,
          crossAxisSpacing: Spacing.md,
          mainAxisSpacing: Spacing.md,
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final choice in page) _tile(context, choice)],
        ),
      );
    }
    return PickerPager(
      pages: pages,
      semanticLabel: semanticLabel,
      cellSize: formIconCell,
    );
  }

  Widget _tile(BuildContext context, FormIconChoice choice) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final selected = choice.key == selectedKey;
    final fill = selected
        ? Color.alphaBlend(
            tint.withValues(alpha: 0.22),
            scheme.surfaceContainerHighest,
          )
        : Colors.transparent;
    final iconColor = selected ? tint : colors.textSecondary;
    return InkWell(
      key: Key('$keyPrefix-${keyForWidget?.call(choice.key) ?? choice.key}'),
      onTap: () => onSelected(choice.key),
      child: Center(
        child: Container(
          width: formIconCell,
          height: formIconCell,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(formIconTileRadius),
          ),
          child: IconTheme(
            data: IconThemeData(
              weight: choice.key == kAccountIconAll ? 700 : 400,
            ),
            child: Icon(choice.icon, size: Sizes.accountIcon, color: iconColor),
          ),
        ),
      ),
    );
  }
}

/// The app's existing 12 colours in a 6x2 grid: 36dp circles in 48dp
/// targets, selected with a 2dp ring in the theme's text colour.
class FormColourSwatches extends StatelessWidget {
  const FormColourSwatches({
    super.key,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'form-color',
    this.useDefaultLabel,
    this.onUseDefault,
    this.useDefaultKey,
  });

  /// `0` means "use the app default" and leaves every swatch unselected.
  final int selected;
  final ValueChanged<int> onSelected;
  final String keyPrefix;
  final String? useDefaultLabel;
  final VoidCallback? onUseDefault;
  final Key? useDefaultKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          crossAxisCount: 6,
          crossAxisSpacing: Spacing.sm,
          mainAxisSpacing: Spacing.sm,
          shrinkWrap: true,
          primary: false,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final value in kColorChoices) _swatch(context, colors, value),
          ],
        ),
        if (onUseDefault != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: useDefaultKey ?? const Key('form-color-use-default'),
              onPressed: onUseDefault,
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(useDefaultLabel ?? 'Use default'),
            ),
          ),
      ],
    );
  }

  Widget _swatch(BuildContext context, AppColors colors, int value) {
    final isSelected = selected != 0 && selected == value;
    return InkWell(
      key: Key('$keyPrefix-$value'),
      onTap: () => onSelected(value),
      child: SizedBox(
        width: formSwatchTarget,
        height: formSwatchTarget,
        child: Center(
          child: Container(
            width: formSwatchSize,
            height: formSwatchSize,
            decoration: BoxDecoration(
              color: Color(value),
              shape: BoxShape.circle,
              border: isSelected
                  ? Border.all(width: 2, color: colors.textPrimary)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// The live tile to the left of the Name field. It follows the current icon
/// and colour immediately; [tint] is the chosen colour (or the app accent).
class FormPreviewTile extends StatelessWidget {
  const FormPreviewTile({
    super.key,
    required this.icon,
    required this.tint,
    this.accountKeyValue,
    this.iconType = kAccountIconTypeIcon,
  });

  final IconData icon;
  final Color tint;
  final String? accountKeyValue;
  final String iconType;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('form-preview-tile'),
      width: formPreviewSize,
      height: formPreviewSize,
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          tint.withValues(alpha: 0.16),
          scheme.surfaceContainerHighest,
        ),
        borderRadius: BorderRadius.circular(formPreviewRadius),
      ),
      child: Center(
        child: accountKeyValue == null
            ? Icon(
                key: const Key('form-preview-icon'),
                icon,
                size: Sizes.accountIcon * 1.6,
                color: tint,
              )
            : AccountIcon(
                key: const Key('account-icon-preview'),
                iconType: iconType,
                iconValue: accountKeyValue!,
                size: Sizes.accountIcon * 1.6,
                color: tint,
              ),
      ),
    );
  }
}

/// The Icons/Emoji switch used by every icon-bearing sheet. The track is the
/// shared rounded container; light mode paints a softly shadowed white pill,
/// dark mode a solid lighter fill. Selection keeps the original behaviour.
class FormSegmented extends StatelessWidget {
  const FormSegmented({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    required this.selectedColor,
    this.height = DesignTokens.formSheetSwitchHeight,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final Color selectedColor;
  final double height;

  @override
  Widget build(BuildContext context) => SegmentedTabs(
    labels: labels,
    selectedIndex: selectedIndex,
    onChanged: onChanged,
    selectedColor: selectedColor,
    height: height,
    lightPill: true,
    darkPill: true,
    selectedWeight: FontWeight.w600,
    unselectedWeight: FontWeight.w400,
    centerLabels: true,
  );
}
