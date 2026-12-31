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
  /// 30 top + 48 header + 2 gap + 48 title + 8 bottom = 136, on every tab.
  static const double expandedHeight =
      AppSpacing.headerTop +
      AppSpacing.header +
      AppSpacing.headerToTitle +
      AppSpacing.titleRow +
      titleBottomPadding;
  static const double collapsedHeight = 56;
  static const double collapseRange = expandedHeight - collapsedHeight; // 80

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
  static const double titleFontSize = 38;
  static const FontWeight titleWeight = FontWeight.w700;
  static const double titleLetterSpacing = -0.8;

  /// The large title's letters sit this much above the middle of its line, so
  /// it is drawn that much lower, level with the icons beside it.
  static const double titleDrop = 1;

  /// The room a large title's first letter keeps before its stem. It is drawn
  /// that much further left, so the letter starts on the 20dp card edge.
  static const double titleOutdent = 2.5;

  /// Home's month, and the large title of a page opened from a tab.
  static const double smallTitleFontSize = 28;
  static const double smallTitleLetterSpacing = -0.4;

  /// Rendered line box; the scale transform shrinks the visual text while the
  /// box keeps its layout height (that is what centres it at t = 1).
  static const double titleLineHeight = AppSpacing.titleRow;

  /// Text line height stays at 1.0 so capped accessibility scaling cannot
  /// make the 48dp row overflow; the row, not the glyph box, owns the height.
  static const double titleLineHeightFactor = 1.0;

  /// Every title is 20sp in the scrolled bar: it is scaled down to that,
  /// never by animating the font size.
  static const double titleFontSizeCollapsed = 20;

  /// The 48dp title row ends 8dp above the open bar's edge. The scrolled bar
  /// centres it (4 + 48 + 4).
  static const double titleBottomPadding = 8;
  static const double titleBottomPaddingCollapsed = 4;

  /// Where Home's row of avatar, greeting and actions starts. It rises to the
  /// scrolled bar's centre while the title follows. On the other tabs the
  /// actions stand on the title's own row instead.
  static const double headerTop = AppSpacing.headerTop;
  static const double headerTopCollapsed = 4;

  /// Large accessibility fonts must never clip or overflow the bar.
  static const double maxTitleFontScale = 1.15;

  // --- trailing widgets ---------------------------------------------------

  // --- snap ----------------------------------------------------------------
  /// About half of the range.
  static const double snapThreshold = 36;
  static const Duration snapDuration = Duration(milliseconds: 200);
  static const Curve snapCurve = Curves.easeOutCubic;

  /// Header actions (see `TopBarAction`): a 48dp target around a 40dp visual
  /// circle with a 24dp glyph.
  static const double actionTap = 48;
  static const double actionVisual = 40;
  static const double actionIcon = 24;

  /// Target minus visual, per side: a page's last action is pulled out by
  /// this much, so its circle ends on the same edge as the cards. Home's 3
  /// dots, every tab's avatar and a pushed page's menu all end there.
  static const double actionInset = (actionTap - actionVisual) / 2;

  /// A bare icon at either end of a bar: its row starts this far from the
  /// screen, so the 24dp icon itself ends on the 20dp card edge. Back on the
  /// left and the last icon on the right mirror each other.
  static const double iconEdge =
      horizontalPadding - (actionTap - actionIcon) / 2;

  /// Home's 3 dots stand this much further right than an action whose circle
  /// ends on the edge, so they end where the avatar on the left begins.
  static const double restEndShift =
      horizontalPadding - actionInset - iconEdge;

  /// The avatar ([DesignTokens.homeAvatar]) is smaller than an action's
  /// circle. Its button sits this much further right, so the avatar itself
  /// ends on the card edge.
  static const double avatarShift =
      (actionVisual - DesignTokens.homeAvatar) / 2;

  /// Extra room between an action and the avatar: 24dp from the glyph to the
  /// ring, the same 24dp that separates two glyphs.
  static const double avatarGap = 4;

  /// Home's actions, measured from the 20dp edge: the account switch, the
  /// 3 dots or avatar, and the update ring while there is one.
  static double homeActionsWidth({required bool withUpdate}) =>
      avatarGap + (withUpdate ? 3 : 2) * actionTap - actionInset;
}
