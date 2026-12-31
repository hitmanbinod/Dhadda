import 'package:flutter/material.dart';

/// Icon sizes. Phase 1 introduces these names without moving any existing
/// pixel: the canonical set is the target language, the observed set keeps
/// every current call site exactly where it is until Phase 3 is approved.
abstract final class AppIconSize {
  /// Smallest inline glyphs (badges, swipe markers).
  static const double micro = 14;

  /// Filter-chip leading glyphs.
  static const double chip = 16;

  /// Menu, form and event-row glyphs.
  static const double row = 20;

  /// Navigation and app-bar glyphs.
  static const double nav = 22;

  /// The glyph of a 40dp tile. In a 32dp tile it is [row].
  static const double tile = nav;

  /// Account header / hero glyphs.
  static const double hero = 26;

  /// The Account family's name for [hero].
  static const double account = hero;
}

/// The two sizes the canonical set deliberately does not cover.
abstract final class AppIconObservedSize {
  /// Add FAB glyph — named exception, 28dp.
  static const double fabGlyph = 28;

  /// Live form preview glyph — named exception, 26 * 1.6 = 41.6dp.
  static const double formPreviewGlyph = 41.6;
}

/// Canonical tile sizes and the styling that belongs to each one, taken from
/// docs/icon-design-spec.md. Small and medium share the 14% direct tint;
/// large uses the FormPreviewTile rule (16% alpha blend).
abstract final class AppIconTileSize {
  static const double small = 32;
  static const double medium = 40;
  static const double large = 64;
}

/// Tile sizes kept as named exceptions after Phase 3c.
abstract final class AppIconObservedTile {
  /// Form-sheet icon-picker cell.
  static const double formGrid = 48;

  /// Emoji cell and account-editor icon cell.
  static const double picker = 56;

  /// Add-screen payment-method selector tile.
  static const double paymentSelector = 72;
}

/// How a tinted fill is constructed. The two mechanics coexist today and
/// produce different colours, so both are named instead of being merged.
enum AppIconTileFill {
  /// `Color.alphaBlend(tint@alpha, surfaceContainerHighest)` — form components.
  alphaBlend,

  /// `tint.withValues(alpha: alpha)` — category tiles, badges, account sheets.
  direct,
}

/// Tile geometry + tint rule. Borders are applied only when [borderWidth] > 0
/// and the tile is active (selected).
@immutable
class AppIconTileStyle {
  const AppIconTileStyle({
    required this.size,
    required this.radius,
    this.fillAlpha = 0,
    this.fill = AppIconTileFill.direct,
    this.borderWidth = 0,
  });

  final double size;
  final double radius;
  final double fillAlpha;
  final AppIconTileFill fill;
  final double borderWidth;
}

/// Canonical tile styles (small / medium / large).
abstract final class AppIconTiles {
  static const AppIconTileStyle small = AppIconTileStyle(
    size: AppIconTileSize.small,
    radius: 10,
    fillAlpha: 0.14,
  );

  static const AppIconTileStyle medium = AppIconTileStyle(
    size: AppIconTileSize.medium,
    radius: 12,
    fillAlpha: 0.14,
  );

  /// The tile of a part-of-a-total row (Insights "Where it went" and "How you
  /// pay"): medium, with an 18% tint.
  static const AppIconTileStyle share = AppIconTileStyle(
    size: AppIconTileSize.medium,
    radius: 12,
    fillAlpha: 0.18,
  );

  /// A line of a history or a figure inside a card: small and round.
  static const AppIconTileStyle smallRound = AppIconTileStyle(
    size: AppIconTileSize.small,
    radius: AppIconTileSize.small / 2,
    fillAlpha: 0.16,
  );

  static const AppIconTileStyle large = AppIconTileStyle(
    size: AppIconTileSize.large,
    radius: 16,
    fillAlpha: 0.16,
    fill: AppIconTileFill.alphaBlend,
  );

  /// Empty-state tile, over a title or a line of its own.
  static const AppIconTileStyle emptyState = AppIconTileStyle(
    size: 72,
    radius: 21,
    fillAlpha: 0.12,
  );

}

/// Named literals that remain at their existing values. Circle controls keep
/// their shape; only visual diameters are normalised to 32 or 40 where stated.
abstract final class AppIconLiterals {
  /// Emoji cell font size.
  static const double emojiFont = 26;

  /// Add-screen category delete badge close glyph.
  static const double addBadgeClose = 12;

  /// Circle controls: visible circle diameters, each inside a >=48dp hit box.
  static const double eventMenuVisual = 32;
  static const double eventMenuTap = 48;
  static const double popupMenuVisual = 40;
  static const double popupMenuTap = 48;
  static const double photoMenuVisual = 40;
  static const double photoMenuTap = 48;

  /// Avatar character cell (64dp character + 2x3dp ring gaps + 2x2dp border).
  static const double characterCell = 74;
  static const double avatarPreviewFrame = 92;
  static const double avatarPreviewSize = 80;
  static const double avatarPhotoFrame = 188;

  /// Insights share button: 32dp visual circle in a >=48dp tap area.
  static const double shareTriggerVisual = 32;
  static const double shareTriggerTap = 48;

  /// Lock hero glyph and widget-picker avatar radius.
  static const double lockHeroIcon = 32;
  static const double widgetPickerAvatarRadius = 20;
}

/// Named-exception tile styles after Phase 3c.
abstract final class AppIconObservedTiles {
  /// 48dp / radius 14 / selected tint@22% blended over surface.
  static const AppIconTileStyle formGrid = AppIconTileStyle(
    size: AppIconObservedTile.formGrid,
    radius: 14,
    fillAlpha: 0.22,
    fill: AppIconTileFill.alphaBlend,
  );

  /// 56dp / radius 10 / 1.75dp accent selection border, no fill.
  static const AppIconTileStyle picker = AppIconTileStyle(
    size: AppIconObservedTile.picker,
    radius: 10,
    borderWidth: 1.75,
  );

  /// 72dp / radius 16 / 14% tint + 1.5dp selection border.
  static const AppIconTileStyle paymentSelector = AppIconTileStyle(
    size: AppIconObservedTile.paymentSelector,
    radius: 16,
    fillAlpha: 0.14,
    borderWidth: 1.5,
  );
}
