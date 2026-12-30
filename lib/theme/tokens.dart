import 'package:flutter/material.dart';

import 'app_spacing.dart';
import 'icon_tokens.dart';
import 'tokens.g.dart' show DesignTokens;

/// Shared spacing scale. The numbers live in [AppSpacing]; this class keeps
/// the established short names used across the rest of the app.
abstract final class Spacing {
  static const double xs = AppSpacing.labelToValue;
  static const double sm = AppSpacing.insightGap;
  static const double md = AppSpacing.headingToCard;
  static const double lg = AppSpacing.popupEdge;
  static const double xl = AppSpacing.sectionGap;
  static const double xxl = AppSpacing.sectionGap + AppSpacing.popupEdge;

  /// The page rhythm, the same on every tab: [block] between controls, cards
  /// and day groups; [section] above a section that has its own title.
  static const double block = md;
  static const double section = xl;

  /// Horizontal page margin on phones.
  static const double screen = AppSpacing.page;

  /// Padding inside a card: with its 1dp outline, content starts 20dp in.
  static const double cardInset = screen - 1;

  /// Above and under the rows of a card that has no title, outline included.
  static const double cardRows = 10 - 1;

  /// Compact controls use a 44dp tap area; the general minimum stays 48dp.
  static const double tapCompact = AppSpacing.tapTarget;

  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: screen);
}

/// Corner radii. Small surfaces (icon tiles, segmented controls) use
/// tighter corners than cards; buttons and chips are pills.
abstract final class Radii {
  /// Quiet Ledger tokens: tile 10, chip 999, card 18, sheet 24, input 12.
  static const double icon = 10;
  static const double chip = 999;
  static const double card = 18;

  /// Larger Home surfaces (category / event / recent cards).
  static const double cardLarge = 20;
  static const double sheet = 24;
  static const double input = 12;
  static const double segmented = 10;
  static const double segmentInset = 3;
  static const double segment = segmented - segmentInset;
  static const double field = input;
  static const double pill = chip;

  static const BorderRadius iconRadius = BorderRadius.all(
    Radius.circular(icon),
  );
  static const BorderRadius chipRadius = BorderRadius.all(
    Radius.circular(chip),
  );
  static const BorderRadius cardRadius = BorderRadius.all(
    Radius.circular(card),
  );
  static const BorderRadius cardLargeRadius = BorderRadius.all(
    Radius.circular(cardLarge),
  );
  static const BorderRadius segmentedRadius = BorderRadius.all(
    Radius.circular(segmented),
  );
  static const BorderRadius fieldRadius = BorderRadius.all(
    Radius.circular(field),
  );
  static const BorderRadius sheetRadius = BorderRadius.all(
    Radius.circular(sheet),
  );
  static const BorderRadius pillRadius = BorderRadius.all(
    Radius.circular(pill),
  );
}

/// Fixed component sizes that keep touch targets and icon tiles
/// consistent across screens.
abstract final class Sizes {
  static const double minTap = 48;
  static const double iconTile = 36;
  static const double iconGlyph = 19;
  static const double navIcon = 22;
  static const double segmentedHeight = 48;
  static const double searchHeight = 40;
  static const double amountColumn = 80;

  /// Account glyph in the Home header (bare, no tile or border).
  static const double accountIcon = 26;

  /// Rounded tile used by account rows and the add-account dashed tile.
  static const double accountTile = AppIconTileSize.medium;

  /// Picker tile in the Add/Edit account sheet (5 columns).
  static const double accountPickerTile = 56;

  /// Unified outline weight for the account glyph family.
  static const double accountIconStroke = 1.75;
}

/// Motion constants. Durations stay inside the 150-300 ms band and every
/// animation eases out; reduced-motion users get instant changes.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 350);
  static const Curve ease = Curves.easeOutCubic;

  /// Spring-in for sheets and newly added rows.
  static const Curve spring = Curves.easeOutBack;

  /// [duration], or zero when the platform asks for reduced motion.
  static Duration of(BuildContext context, [Duration duration = base]) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return reduce ? Duration.zero : duration;
  }
}

/// The widest a row's amount gets before it shrinks to fit: enough for
/// billions, and less on a narrow phone or with large text, where the name
/// beside it needs the room.
double listAmountMax(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final roomy = width / MediaQuery.textScalerOf(context).scale(1) >= 360;
  return roomy ? DesignTokens.listAmountMax : DesignTokens.listAmountMaxTight;
}
