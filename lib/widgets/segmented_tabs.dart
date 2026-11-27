import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';

/// Segmented control: a full-width surface track with one rounded selected
/// pill. Segments share the width evenly and their labels are centred; five
/// segments use the smaller label size.
class SegmentedTabs extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final EdgeInsetsGeometry padding;

  /// Force the 12.5 sp dense label size (e.g. Insights' period tabs).
  final bool dense;

  /// Optional semantic colour for the selected label (expense/income).
  final Color? selectedColor;

  const SegmentedTabs({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.padding = EdgeInsets.zero,
    this.dense = false,
    this.selectedColor,
  }) : assert(labels.length > 1);

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final labelSize = dense || labels.length == 5
        ? DesignTokens.segmentedLabelSizeDense
        : DesignTokens.segmentedLabelSize;
    final pillRadius = BorderRadius.circular(DesignTokens.segmentedPillRadius);
    // Only the pill's background fades/slides; the label never animates.
    final duration = Motion.of(context, const Duration(milliseconds: 180));

    return Padding(
      padding: padding,
      child: Container(
        // 44dp is the tap target; the track adds its 3dp inset on both sides.
        height: DesignTokens.segmentedHeight +
            2 * DesignTokens.segmentedPadding,
        padding: const EdgeInsets.all(DesignTokens.segmentedPadding),
        decoration: BoxDecoration(
          color: colors.surface2,
          borderRadius: BorderRadius.circular(DesignTokens.segmentedRadius),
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
                      Positioned.fill(
                        child: AnimatedContainer(
                          duration: duration,
                          curve: Motion.ease,
                          decoration: BoxDecoration(
                            color: i == selectedIndex
                                ? colors.selectedFill
                                : Colors.transparent,
                            borderRadius: pillRadius,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: InkWell(
                          borderRadius: pillRadius,
                          onTap: () {
                            if (i == selectedIndex) return;
                            Haptics.selection();
                            onChanged(i);
                          },
                          child: Center(
                            child: ExcludeSemantics(
                              child: Text(
                                labels[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.caption.copyWith(
                                  fontSize: labelSize,
                                  // Weight and colour switch instantly; never
                                  // animate them, so labels never jitter.
                                  fontWeight: i == selectedIndex
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: i == selectedIndex
                                      ? selectedColor ?? colors.accent
                                      : colors.textSecondary,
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
