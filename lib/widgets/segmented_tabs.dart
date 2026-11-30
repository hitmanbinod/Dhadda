import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Segmented control: a full-width card track with one selected pill.
/// Labels stay equal-width; five segments use the smaller label size.
class SegmentedTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  /// Force the 12.5 sp dense label size (e.g. Insights' period tabs).
  final bool dense;

  /// Optional semantic colour for the selected label (expense/income).
  final Color? selectedColor;

  /// Optional colour for unselected labels. Defaults to the full-opacity
  /// theme text colour, so existing callers are unchanged.
  final Color? unselectedColor;

  /// Optional 16dp stroke glyphs before each label. When supplied there must
  /// be exactly one per label; controls without icons look exactly as before.
  final List<IconData>? icons;

  /// Paints a soft accent tint behind the selected pill. Opt-in so the
  /// shared control keeps its original look on every other screen.
  final bool tintSelected;

  /// Adds a white, softly shadowed pill behind the selection in light mode.
  /// Dark mode keeps the original flat track. Off for every other control.
  final bool lightPill;

  /// Adds a solid lighter pill behind the selection in dark mode. Off for
  /// every other control.
  final bool darkPill;

  /// Label weights. Defaults keep the shared one-weight control unchanged.
  final FontWeight selectedWeight;
  final FontWeight unselectedWeight;

  /// Centre the labels inside their segments instead of the shared left inset.
  final bool centerLabels;

  /// Track height. Forms use the shared 56dp sheet switch; every other
  /// control keeps the original 44dp track.
  final double height;

  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
    this.dense = false,
    this.selectedColor,
    this.unselectedColor,
    this.icons,
    this.tintSelected = false,
    this.lightPill = false,
    this.darkPill = false,
    this.selectedWeight = FontWeight.w600,
    this.unselectedWeight = FontWeight.w600,
    this.centerLabels = false,
    this.height = DesignTokens.segmentedHeight,
  }) : assert(labels.length > 1),
       assert(icons == null || icons.length == labels.length);

  /// Tint used by the opt-in selected pill. Local, so no shared token moves.
  static const double selectedTintAlpha = 0.12;
  static const double iconSize = 16;
  static const double iconGap = 6;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final labelSize = dense || labels.length == 5
        ? DesignTokens.segmentedLabelSizeDense
        : DesignTokens.segmentedLabelSize;
    final pillRadius = BorderRadius.circular(DesignTokens.segmentedPillRadius);
    // The track already insets 3dp; 13dp here puts every label at 16dp.
    const labelInset = 13.0;

    return Padding(
      padding: padding,
      child: Container(
        height: height,
        padding: const EdgeInsets.all(DesignTokens.segmentedPadding),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(DesignTokens.segmentedRadius),
          border: Border.all(color: colors.cardBorder),
        ),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selectedIndex,
                  label: labels[i],
                  child: Stack(
                    children: [
                      if (tintSelected && i == selectedIndex)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: colors.accent.withValues(
                                alpha: selectedTintAlpha,
                              ),
                              borderRadius: pillRadius,
                            ),
                          ),
                        ),
                      if (lightPill &&
                          i == selectedIndex &&
                          Theme.of(context).brightness == Brightness.light)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadow.withValues(alpha: 0.16),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                              borderRadius: pillRadius,
                            ),
                          ),
                        ),
                      if (darkPill &&
                          i == selectedIndex &&
                          Theme.of(context).brightness == Brightness.dark)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                colors.accent.withValues(alpha: 0.16),
                                colors.card,
                              ),
                              borderRadius: pillRadius,
                            ),
                          ),
                        ),
                      InkWell(
                        borderRadius: pillRadius,
                        onTap: () {
                          if (i == selectedIndex) return;
                          Haptics.selection();
                          onChanged(i);
                        },
                        child: centerLabels
                            ? Center(
                                child: ExcludeSemantics(
                                  child: _label(i, labelSize, colors),
                                ),
                              )
                            : Padding(
                                padding: const EdgeInsets.only(left: labelInset),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: ExcludeSemantics(
                                    child: _label(i, labelSize, colors),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _label(int i, double labelSize, AppColors colors) {
    final selected = i == selectedIndex;
    final color = selected
        ? selectedColor ?? colors.accent
        : unselectedColor ?? colors.textPrimary;
    final text = Text(
      labels[i],
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.caption.copyWith(
        fontSize: labelSize,
        // One weight and no colour animation: the selected label never
        // changes width.
        fontWeight: selected ? selectedWeight : unselectedWeight,
        color: color,
      ),
    );
    final glyph = icons?[i];
    if (glyph == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(glyph, size: iconSize, color: color),
        const SizedBox(width: iconGap),
        Flexible(child: text),
      ],
    );
  }
}
