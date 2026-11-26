import 'package:flutter/material.dart';

import 'app_spacing.dart';
import 'tokens.dart';

/// Single source of truth for the shared collapsing top bar.
///
/// Every number used by the bar lives here: screens never repeat a height,
/// scale, padding or timing. Units are dp/sp; the design preview's px equal dp.
abstract final class TopBarTokens {
  // --- geometry -----------------------------------------------------------
  /// 32 top + 44 header + 24 gap + 48 title + 8 bottom.
  static const double expandedHeight =
      AppSpacing.headerTop +
      AppSpacing.header +
      AppSpacing.headerToTitle +
      AppSpacing.titleRow +
      AppSpacing.insightGap;
  static const double collapsedHeight = 56;
  static const double collapseRange = expandedHeight - collapsedHeight; // 100

  /// Symmetrical gutter: title on the left, trailing widgets on the right.
  /// Matches the page's 20dp margin so every tab shares one left edge.
  static const double horizontalPadding = Spacing.screen;

  /// Fixed header slot. Its height never depends on the name or greeting.
  static const double headerHeight = AppSpacing.header;

  /// Fixed gap between the header slot and the title block.
  static const double headerToTitle = AppSpacing.headerToTitle;

  /// The Balance label sits 16dp below the title row: 8dp kept at the bar's
  /// lower edge plus this 8dp gap.
  static const double titleToFirstSection = AppSpacing.titleToFirstSection;

  /// 1dp hairline, alpha driven by the collapse factor t.
  static const double hairlineWidth = 1;

  // --- title --------------------------------------------------------------
  static const double titleFontSize = 38;
  static const FontWeight titleWeight = FontWeight.w700;
  static const double titleLetterSpacing = -0.8;

  /// Rendered line box; the scale transform shrinks the visual text while the
  /// box keeps its 40dp layout height (that is what centres it at t = 1).
  static const double titleLineHeight = AppSpacing.titleRow;

  /// Text line height stays at 1.0 so capped accessibility scaling cannot
  /// make the 48dp row overflow; the row, not the glyph box, owns the height.
  static const double titleLineHeightFactor = 1.0;

  /// Scale is 1 - 0.45 * t: 38sp -> ~21sp, never by animating font size.
  static const double titleScaleAtCollapsed = 0.55;

  /// Expanded bar: header top 32 + 44 header + 24 gap + 48 title + 8 = 156.
  /// Collapsed bar centres the same 48dp row in 56dp (4 + 48 + 4).
  static const double titleBottomPaddingExpanded = AppSpacing.insightGap;
  static const double titleBottomPaddingCollapsed = AppSpacing.labelToValue;

  /// Large accessibility fonts must never clip or overflow the bar.
  static const double maxTitleFontScale = 1.15;

  // --- trailing widgets ---------------------------------------------------
  /// Scale is 1 - 0.12 * t, from the right-centre origin.
  static const double trailingScaleAtCollapsed = 0.88;

  /// Minimum *visual* tap target at t = 1 after the 0.88 scale is applied.
  static const double minTapTarget = 48;

  /// Unscaled tap target: 48 / 0.88, rounded up so the scaled target stays >= 48.
  static const double trailingLayoutTapTarget = 56;

  // --- snap ----------------------------------------------------------------
  /// 45% of the 100dp collapse range.
  static const double snapThreshold = 45;
  static const Duration snapDuration = Duration(milliseconds: 200);
  static const Curve snapCurve = Curves.easeOutCubic;

  /// Extra invisible scroll room so even an empty tab can reach t = 1.
  /// One viewport of slack guarantees extent >= viewportHeight + 76dp.
  static double scrollSlack(BuildContext context) =>
      MediaQuery.sizeOf(context).height;

  // --- colours ------------------------------------------------------------
  // Preview reference (dark): bg #0B0F0E, divider #1E2623, title #F2F5F3.
  // Background and title come from AppColors so the bar cannot seam against
  // the screen or break the light theme; the divider is the one role the app
  // did not already expose at full opacity.
  static Color dividerOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF1E2623)
      : const Color(0xFFDCE5E1);
}
