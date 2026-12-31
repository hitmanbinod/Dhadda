import 'package:flutter/material.dart';

import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import 'pill_track.dart';

/// Segmented control: a full-width quiet track with one selected pill.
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

  /// Optional key for each segment's tap area.
  final List<Key>? segmentKeys;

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
    this.segmentKeys,
    this.selectedWeight = FontWeight.w600,
    this.unselectedWeight = FontWeight.w600,
    this.centerLabels = true,
    this.height = DesignTokens.segmentedHeight,
  }) : assert(labels.length > 1),
       assert(icons == null || icons.length == labels.length),
       assert(segmentKeys == null || segmentKeys.length == labels.length);

  /// Tint of the selected pill (and of other accent-tinted selections).
  static const double selectedTintAlpha = 0.14;

  /// The same for a [selectedColor] of its own (spent, income).
  static const double toneTintAlpha = 0.10;

  /// The track, drawn on a page or on a card without an outline.
  static const double trackAlpha = 0.60;

  /// Hairline around the selected pill so it holds its edge on white.
  static const double selectedBorderAlpha = 0.40;
  static const double iconSize = 16;
  static const double iconGap = 6;

  /// [label] on [background], nudged toward [anchor] only as far as needed to
  /// reach 4.5:1. A colour that already reads is returned unchanged, so a
  /// semantic tone (expense) keeps its hue wherever it is legible.
  static Color legibleOn(Color label, Color background, Color anchor) {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    var out = label;
    for (var t = 0.1; ratio(out, background) < 4.5 && t <= 1.0; t += 0.1) {
      out = Color.lerp(label, anchor, t)!;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final labelSize = dense || labels.length == 5
        ? DesignTokens.segmentedLabelSizeDense
        : DesignTokens.segmentedLabelSize;
    final pillRadius = BorderRadius.circular(height / 2);
    final tone = selectedColor ?? colors.accent;
    // The track already insets 4dp; 12dp here puts every label at 16dp.
    const labelInset = 12.0;
    // One pill travels between segments on the shared glide.

    Widget pill() => DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          tone.withValues(alpha: _tint),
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
        decoration: BoxDecoration(
          color: colors.track.withValues(alpha: colors.track.a * trackAlpha),
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Stack(
          children: [
            // The pill sits inside the track's inset; the segments themselves
            // span the whole track, so each is a full-height (48dp) target.
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.segmentedPadding),
                child: PillTrack(
                  index: selectedIndex,
                  count: labels.length,
                  pill: pill(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.segmentedPadding,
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
                            InkWell(
                              key: segmentKeys?[i],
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
            ),
          ],
        ),
      ),
    );
  }

  double get _tint => selectedColor == null ? selectedTintAlpha : toneTintAlpha;

  Widget _label(int i, double labelSize, AppColors colors) {
    final selected = i == selectedIndex;
    final tone = selectedColor ?? colors.accent;
    final color = selected
        ? legibleOn(
            tone,
            Color.alphaBlend(
              tone.withValues(alpha: _tint),
              colors.card,
            ),
            colors.textPrimary,
          )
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
