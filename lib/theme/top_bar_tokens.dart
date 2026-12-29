import 'package:flutter/material.dart';

import 'app_spacing.dart';
import 'tokens.dart';

/// Single source of truth for the shared collapsing top bar.
///
/// Every number used by the bar lives here: screens never repeat a height,
/// scale, padding or timing. Units are dp/sp; the design preview's px equal dp.
abstract final class TopBarTokens {
  // --- geometry -----------------------------------------------------------
  /// 4 top + 48 header + 8 gap + 48 title + 4 bottom = 112. The 40dp avatar
  /// is drawn at 8..48 and the title's 40dp line at 64..104.
  static const double expandedHeight =
      AppSpacing.headerTop +
      AppSpacing.header +
      AppSpacing.headerToTitle +
      AppSpacing.titleRow +
      titleBottomPadding;
  static const double collapsedHeight = 56;
  static const double collapseRange = expandedHeight - collapsedHeight; // 56

  /// Symmetrical gutter: title on the left, trailing widgets on the right.
  /// Matches the page's 20dp margin so every tab shares one left edge.
  static const double horizontalPadding = Spacing.screen;

  /// Fixed header slot. Its height never depends on the name or greeting.
  static const double headerHeight = AppSpacing.header;

  /// Fixed gap between the header slot and the title block.
  static const double headerToTitle = AppSpacing.headerToTitle;

  /// The gap a tab other than Home, or a pushed page, keeps under its bar.
  /// Home's first card starts right under the open bar.
  static const double titleToFirstSection = AppSpacing.titleToFirstSection;

  /// A pinned control strip (History's and Insights' filter pills) sits this
  /// far under the collapsed bar, and keeps the same clean band below it
  /// before scrolling content: Home's bar-to-first-section rhythm.
  static const double pinnedStripGap = AppSpacing.titleToFirstSection;


  // --- title --------------------------------------------------------------
  static const double titleFontSize = 28;
  static const FontWeight titleWeight = FontWeight.w700;
  static const double titleLetterSpacing = -0.4;

  /// Rendered line box; the scale transform shrinks the visual text while the
  /// box keeps its layout height (that is what centres it at t = 1).
  static const double titleLineHeight = AppSpacing.titleRow;

  /// Text line height stays at 1.0 so capped accessibility scaling cannot
  /// make the 48dp row overflow; the row, not the glyph box, owns the height.
  static const double titleLineHeightFactor = 1.0;

  /// 28sp -> 20sp, never by animating the font size.
  static const double titleScaleAtCollapsed = 20 / 28;

  /// The 48dp title row ends 4dp above the bar's edge, open or scrolled, so
  /// the title only travels up; the scrolled bar centres it (4 + 48 + 4).
  static const double titleBottomPadding = 4;

  /// The actions' row never moves: 4dp from the top, centred in the
  /// scrolled bar, and the same row as Home's avatar and greeting.
  static const double actionsTop = AppSpacing.headerTop;

  /// Home's avatar and greeting rise this far while they fade out.
  static const double headerRise = 16;

  /// Large accessibility fonts must never clip or overflow the bar.
  static const double maxTitleFontScale = 1.15;

  // --- trailing widgets ---------------------------------------------------

  /// Minimum *visual* tap target at t = 1 after the 0.88 scale is applied.
  static const double minTapTarget = 48;

  // --- snap ----------------------------------------------------------------
  /// 45% of the 56dp collapse range.
  static const double snapThreshold = 25;
  static const Duration snapDuration = Duration(milliseconds: 200);
  static const Curve snapCurve = Curves.easeOutCubic;

  /// Header actions (see `TopBarAction`): a 48dp target around a 40dp visual
  /// circle with a 24dp glyph. 40dp is also the header avatar's diameter.
  static const double actionTap = 48;
  static const double actionVisual = 40;
  static const double actionIcon = 24;

  /// Target minus visual, per side. The bar pulls its trailing slot out by
  /// this much so the avatar ends on the same edge as the cards.
  static const double actionInset = (actionTap - actionVisual) / 2;

  /// Extra room between an action and the avatar: 24dp from the glyph to the
  /// ring, the same 24dp that separates two glyphs.
  static const double avatarGap = 8;

  /// At rest Home ends on its 3 dots, whose glyph lines up with the card
  /// edge: the actions before them sit this much further right than beside
  /// the avatar, and glide left as it arrives.
  static const double restShift = 24;
}
