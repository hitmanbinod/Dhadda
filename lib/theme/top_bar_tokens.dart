import 'package:flutter/material.dart';

import 'app_spacing.dart';
import 'tokens.dart';
import 'tokens.g.dart';

/// Single source of truth for the shared collapsing top bar.
///
/// Every number used by the bar lives here: screens never repeat a height,
/// scale, padding or timing. Units are dp/sp; the design preview's px equal dp.
abstract final class TopBarTokens {
  // --- geometry -----------------------------------------------------------
  /// Home only: 4 top + 48 header + 8 gap + 48 title + 4 bottom = 112. A tab
  /// without a greeting keeps its title on the actions' line, so its bar is
  /// [collapsedHeight] tall at rest too.
  static const double expandedHeight =
      AppSpacing.headerTop +
      AppSpacing.header +
      AppSpacing.headerToTitle +
      AppSpacing.titleRow +
      titleBottomPadding;
  static const double collapsedHeight = 56;
  static const double collapseRange = expandedHeight - collapsedHeight; // 56

  /// The scroll over which a title on the actions' line goes from 28 to 20sp.
  static const double inlineTitleRange = 48;

  /// Symmetrical gutter: title on the left, trailing widgets on the right.
  /// Matches the page's 20dp margin so every tab shares one left edge.
  static const double horizontalPadding = Spacing.screen;

  /// Fixed header slot. Its height never depends on the name or greeting.
  static const double headerHeight = AppSpacing.header;

  /// Fixed gap between the header slot and the title block.
  static const double headerToTitle = AppSpacing.headerToTitle;

  /// The gap a pushed page keeps under its bar. A tab's first control or card
  /// starts right under the open bar.
  static const double titleToFirstSection = AppSpacing.titleToFirstSection;

  /// A pinned control strip (History's and Insights' filter pills) sits this
  /// far under the collapsed bar, and keeps the same clean band below it
  /// before scrolling content.
  static const double pinnedStripGap = 8;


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

  // --- snap ----------------------------------------------------------------
  /// About half of the range.
  static const double snapThreshold = 25;
  static const Duration snapDuration = Duration(milliseconds: 200);
  static const Curve snapCurve = Curves.easeOutCubic;

  /// Header actions (see `TopBarAction`): a 48dp target around a 40dp visual
  /// circle with a 24dp glyph.
  static const double actionTap = 48;
  static const double actionVisual = 40;
  static const double actionIcon = 24;

  /// Target minus visual, per side: a page's last action is pulled out by
  /// this much, so its circle ends on the same edge as the cards. Home's 3 dots, the
  /// avatar of the other tabs and a pushed page's menu all end there.
  static const double actionInset = (actionTap - actionVisual) / 2;

  /// The avatar ([DesignTokens.homeAvatar]) is smaller than an action's
  /// circle. Its button sits this much further right, so the avatar itself
  /// ends on the card edge.
  static const double avatarShift =
      (actionVisual - DesignTokens.homeAvatar) / 2;

  /// Extra room between an action and the avatar: 24dp from the glyph to the
  /// ring, the same 24dp that separates two glyphs.
  static const double avatarGap = 4;
}
