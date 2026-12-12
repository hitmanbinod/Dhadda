import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'spring_pill.dart';

/// Segmented control: a full-width card track with one selected pill.
/// Labels stay equal-width; five segments use the smaller label size.
///
/// Selection is always obvious, in light and dark: the selected segment gets
/// a filled pill tinted with [selectedColor] (the accent by default) and a
/// bold label in that colour; the others are muted. One look app-wide, the
/// same language as an active filter chip.
class SegmentedTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  /// Force the 12.5 sp dense label size (e.g. Insights' period tabs).
  final bool dense;

  /// Optional semantic colour for the selected label (expense/income).
  final Color? selectedColor;

  /// Optional colour for unselected labels. Defaults to the muted text role.
  final Color? unselectedColor;

  /// Optional 16dp stroke glyphs before each label. When supplied there must
  /// be exactly one per label; controls without icons look exactly as before.
  final List<IconData>? icons;

  /// Label weights. Defaults keep the shared one-weight control unchanged.
  final FontWeight selectedWeight;
  final FontWeight unselectedWeight;

  /// Centre the labels inside their segments (default; the selected pill
  /// reads best with its label in the middle).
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
    this.selectedWeight = FontWeight.w600,
    this.unselectedWeight = FontWeight.w600,
    this.centerLabels = true,
    this.height = DesignTokens.segmentedHeight,
  }) : assert(labels.length > 1),
       assert(icons == null || icons.length == labels.length);

  /// Tint of the selected pill (and of other accent-tinted selections).
  static const double selectedTintAlpha = 0.16;

  /// Hairline around the selected pill so it holds its edge on white.
  static const double selectedBorderAlpha = 0.40;
  static const double iconSize = 16;
  static const double iconGap = 6;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final labelSize = dense || labels.length == 5
        ? DesignTokens.segmentedLabelSizeDense
        : DesignTokens.segmentedLabelSize;
    final pillRadius = BorderRadius.circular(DesignTokens.segmentedPillRadius);
    final tone = selectedColor ?? colors.accent;
    // The track already insets 3dp; 13dp here puts every label at 16dp.
    const labelInset = 13.0;
    // One pill travels between segments on the shared spring.

    Widget pill() => DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          tone.withValues(alpha: selectedTintAlpha),
          colors.card,
        ),
        borderRadius: pillRadius,
        border: Border.all(color: tone.withValues(alpha: selectedBorderAlpha)),
      ),
    );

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
        child: Stack(
          children: [
            Positioned.fill(
              child: SpringPillTrack(
                index: selectedIndex,
                count: labels.length,
                pill: pill(),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: i == selectedIndex,
                      label: labels[i],
                      child: Stack(
                        children: [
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
                                    padding: const EdgeInsets.only(
                                      left: labelInset,
                                    ),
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
          ],
        ),
      ),
    );
  }

  Widget _label(int i, double labelSize, AppColors colors) {
    final selected = i == selectedIndex;
    final color = selected
        ? selectedColor ?? colors.accent
        : unselectedColor ?? colors.textSecondary;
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
