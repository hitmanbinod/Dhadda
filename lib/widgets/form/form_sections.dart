import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models.dart';
import '../../theme/icon_tokens.dart';
import '../../theme/palette.dart';
import '../../theme/shape.dart';
import '../../theme/tokens.dart';
import '../../theme/tokens.g.dart';
import '../../theme/typography.dart';
import '../account_icon.dart';
import '../app_icon.dart';
import '../category_icon.dart';
import '../picker_pager.dart';
import '../segmented_tabs.dart';

/// Presentation-only pieces shared by every `FormSheet`: one field, one
/// preview tile, one icon grid, one colour grid and one segmented control.
/// All sizes are local so no shared token or `AppSpacing` value moves.

const double formFieldHeight = 60;
const double formFieldRadius = 14;
const double formIconCell = 48;
const double formSwatchSize = 36;
const double formSwatchTarget = 48;

const int formIconsPerPage = 12;

/// Form sheets use the shared large preview token and the grid-cell exception.
AppIconTileStyle _formGridStyle(BuildContext context) =>
    AppIconObservedTiles.formGrid;


/// One filled, borderless field: a 12sp label above a 16sp value inside a
/// 60dp surface-variant container with a 14dp radius. An optional trailing
/// icon (chevron, calendar, clock) sits inside the same container.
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
    this.prefixText,
    this.trailingIcon,
    this.trailingIconColor,
    this.onChanged,
    this.onSubmitted,
    this.obscureText = false,
    this.autofocus = false,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final Key? fieldKey;
  final TextInputType? keyboardType;
  final List<TextInputFormatter> inputFormatters;
  final TextCapitalization textCapitalization;
  final TextInputAction textInputAction;

  /// Currency symbol for amount fields. Presentational only; the controller
  /// keeps raw digits so the caller's parser is unchanged.
  final String? prefixText;

  /// Optional affordance for a picker row; the tap itself stays on the row's
  /// key so existing popup-menu interactions keep working.
  final IconData? trailingIcon;
  final Color? trailingIconColor;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Password fields: dots instead of text, no suggestions or autocorrect.
  final bool obscureText;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      // Large text grows the field instead of clipping inside it.
      height: MediaQuery.textScalerOf(context).scale(1) > 1.3
          ? null
          : formFieldHeight,
      constraints: const BoxConstraints(minHeight: formFieldHeight),
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.lg,
        vertical: Spacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: AppShape.of(context).cornerRadius(formFieldRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
            height: MediaQuery.textScalerOf(context).scale(20),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: fieldKey,
                    controller: controller,
                    obscureText: obscureText,
                    autofocus: autofocus,
                    autocorrect: !obscureText,
                    enableSuggestions: !obscureText,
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
                      prefixText: prefixText,
                      // The symbol is drawn like the number: same colour.
                      prefixStyle: AppType.body.copyWith(
                        fontSize: 16,
                        color: colors.textPrimary,
                      ),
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
                if (trailingIcon != null) ...[
                  const SizedBox(width: Spacing.sm),
                  ExcludeSemantics(
                    child: Icon(
                      trailingIcon,
                      size: 18,
                      color: trailingIconColor ?? colors.textSecondary,
                    ),
                  ),
                ],
              ],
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
  const FormIconChoice({
    required this.key,
    required this.icon,
    this.symbol,
    this.glyphBuilder,
  });

  final String key;
  final IconData icon;

  /// Draws the glyph itself, in place of [icon] and [symbol].
  final Widget Function(double size, Color color)? glyphBuilder;

  /// Drawn as text in place of [icon].
  final String? symbol;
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
    this.selectedIcon,
    this.paged = true,
  });

  final List<FormIconChoice> choices;
  final String selectedKey;
  final Color tint;
  final ValueChanged<String> onSelected;
  final String semanticLabel;
  final String keyPrefix;
  final String Function(String key)? keyForWidget;

  /// When given, selection is compared by glyph code point instead of by the
  /// raw stored key, so legacy filled icons highlight their outlined tile.
  final IconData? selectedIcon;

  /// False shows every choice at once, for a short set.
  final bool paged;

  @override
  Widget build(BuildContext context) {
    Widget grid(List<FormIconChoice> page) => GridView.count(
      crossAxisCount: 6,
      crossAxisSpacing: Spacing.md,
      mainAxisSpacing: Spacing.md,
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [for (final choice in page) _tile(context, choice)],
    );
    if (!paged) return grid(choices);
    final pages = <Widget>[];
    for (var i = 0; i < choices.length; i += formIconsPerPage) {
      pages.add(grid(choices.skip(i).take(formIconsPerPage).toList()));
    }
    return PickerPager(
      pages: pages,
      semanticLabel: semanticLabel,
      cellSize: formIconCell,
    );
  }

  Widget _tile(BuildContext context, FormIconChoice choice) {
    final colors = AppColors.of(context);
    final selected = selectedIcon != null
        ? choice.icon.codePoint == selectedIcon!.codePoint
        : choice.key == selectedKey;
    final iconColor = selected
        ? glyphColorOnTile(
            tint,
            AppIconTile.fillOf(
              context,
              style: _formGridStyle(context),
              tint: tint,
              active: true,
            ),
            Theme.of(context).brightness,
          )
        : colors.textSecondary;
    return InkWell(
      key: Key('$keyPrefix-${keyForWidget?.call(choice.key) ?? choice.key}'),
      onTap: () => onSelected(choice.key),
      child: Center(
        child: AppIconTile(
          style: _formGridStyle(context),
          tint: tint,
          active: selected,
          child: choice.glyphBuilder != null
              ? choice.glyphBuilder!(AppIconSize.account, iconColor)
              : choice.key == kAccountIconAll
              ? AccountAllGlyph(size: AppIconSize.account, color: iconColor)
              : choice.symbol != null
              ? SymbolGlyph(
                  choice.symbol!,
                  size: AppIconSize.account,
                  color: iconColor,
                )
              : AppIcon(
                  choice.icon,
                  size: AppIconSize.account,
                  color: iconColor,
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
    this.choices = kColorChoices,
    this.labelFor,
  });

  /// The swatches to offer; the app's 12 colours unless a sheet (Accent
  /// colour) has its own list.
  final List<int> choices;

  /// Screen-reader name of a swatch (the colour's name), if it has one.
  final String Function(int value)? labelFor;

  /// `0` means "use the app default" and leaves every swatch unselected.
  final int selected;
  final ValueChanged<int> onSelected;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return GridView.count(
      crossAxisCount: 6,
      crossAxisSpacing: Spacing.sm,
      mainAxisSpacing: Spacing.sm,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      children: [for (final value in choices) _swatch(context, colors, value)],
    );
  }

  Widget _swatch(BuildContext context, AppColors colors, int value) {
    final isSelected = selected != 0 && selected == value;
    return Semantics(
      button: true,
      selected: isSelected,
      label: labelFor?.call(value),
      child: InkWell(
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
    this.symbol,
    this.glyphBuilder,
  });

  final IconData icon;

  /// Draws the glyph itself, in place of everything else.
  final Widget Function(double size, Color color)? glyphBuilder;

  /// Drawn as text in place of [icon].
  final String? symbol;
  final Color tint;
  final String? accountKeyValue;
  final String iconType;

  @override
  Widget build(BuildContext context) {
    final glyph = glyphColorOnTile(
      tint,
      AppIconTile.fillOf(
        context,
        style: AppIconTiles.large,
        tint: tint,
        alwaysFilled: true,
      ),
      Theme.of(context).brightness,
    );
    return AppIconTile(
      key: const Key('form-preview-tile'),
      style: AppIconTiles.large,
      tint: tint,
      alwaysFilled: true,
      child: glyphBuilder != null
          ? glyphBuilder!(AppIconObservedSize.formPreviewGlyph, glyph)
          : symbol != null
          ? SymbolGlyph(
              symbol!,
              size: AppIconObservedSize.formPreviewGlyph,
              color: glyph,
            )
          : accountKeyValue == null
          ? AppIcon(
                icon,
                iconKey: const Key('form-preview-icon'),
                size: AppIconObservedSize.formPreviewGlyph,
                color: glyph,
              )
          : AccountIcon(
                key: const Key('account-icon-preview'),
                iconType: iconType,
                iconValue: accountKeyValue!,
                size: AppIconObservedSize.formPreviewGlyph,
                color: glyph,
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
    selectedWeight: FontWeight.w600,
    unselectedWeight: FontWeight.w400,
    centerLabels: true,
  );
}
