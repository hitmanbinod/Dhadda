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

  /// Adds a white, softly shadowed pill behind the selection in light mode.
  /// Dark mode keeps the original flat track. Off for every other control.
  final bool lightPill;

  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
    this.dense = false,
    this.selectedColor,
    this.lightPill = false,
  }) : assert(labels.length > 1);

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
        height: DesignTokens.segmentedHeight,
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
                      if (lightPill &&
                          i == selectedIndex &&
                          Theme.of(context).brightness == Brightness.light)
                        Positioned.fill(
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: pillRadius,
                              boxShadow: [
                                BoxShadow(
                                  color: colors.shadow,
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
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
                        child: Padding(
                          padding: const EdgeInsets.only(left: labelInset),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ExcludeSemantics(
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.caption.copyWith(
                                  fontSize: labelSize,
                                  // One weight and no colour animation: the
                                  // selected label never changes width.
                                  fontWeight: FontWeight.w600,
                                  color: i == selectedIndex
                                      ? selectedColor ?? colors.accent
                                      : colors.textPrimary,
                                ),
                              ),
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
}
