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

  /// Account header / hero glyphs.
  static const double hero = 26;

  /// The Account family's name for [hero].
  static const double account = hero;
}

/// Values already in the app that the canonical set does not cover. Keep them
/// until a Phase 3 mapping is approved; nothing here changes a rendered size.
abstract final class AppIconObservedSize {
  /// Home by-category row glyph.
  static const double categoryRow = 17;

  /// Share-trigger and receipt-option glyph.
  static const double shareTrigger = 18;

  /// Settings badge and generic list glyph.
  static const double listGlyph = 19;

  /// Expense-details app bar glyph.
  static const double detailsAppBar = 24;

  /// Add FAB glyph.
  static const double fabGlyph = 28;

  /// Live form preview glyph: 26 * 1.6.
  static const double formPreviewGlyph = 41.6;
}

/// Canonical tile sizes and the styling that belongs to each one, taken from
/// docs/icon-design-spec.md. Small keeps the category tile's 14% tint, medium
/// the account/picker row's 12%, large the account editor preview's 12%.
abstract final class AppIconTileSize {
  static const double small = 32;
  static const double medium = 40;
  static const double large = 64;
}

/// Tile values already in the app, named by where they are used.
abstract final class AppIconObservedTile {
  /// Generic list / event header / settings badge tile.
  static const double list = 36;

  /// Empty-state circle.
  static const double emptyState = 44;

  /// Form-sheet icon-picker cell.
  static const double formGrid = 48;

  /// Emoji cell and account-editor icon cell.
  static const double picker = 56;

  /// Form-sheet live preview tile.
  static const double formPreview = 60;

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
    fillAlpha: 0.12,
  );

  static const AppIconTileStyle large = AppIconTileStyle(
    size: AppIconTileSize.large,
    radius: 12,
    fillAlpha: 0.12,
  );

  /// Category, event and payment content tiles share one 14% tint rule while
  /// keeping the radius each context already uses.
  static AppIconTileStyle content(double size, {double radius = 10}) =>
      AppIconTileStyle(size: size, radius: radius, fillAlpha: 0.14);
}

/// Observed tile styles: exact copies of today's containers, kept so that
/// routing components through AppIconTile changes no pixel in Phases 1-2.
abstract final class AppIconObservedTiles {
  /// 36dp / radius 10 / tint@14%, used by list rows and settings badges.
  static const AppIconTileStyle list = AppIconTileStyle(
    size: AppIconObservedTile.list,
    radius: 10,
    fillAlpha: 0.14,
  );

  /// 44dp circle / accent@8%.
  static const AppIconTileStyle emptyState = AppIconTileStyle(
    size: AppIconObservedTile.emptyState,
    radius: AppIconObservedTile.emptyState / 2,
    fillAlpha: 0.08,
  );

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

  /// 60dp / radius 16 / tint@16% blended over surface.
  static const AppIconTileStyle formPreview = AppIconTileStyle(
    size: AppIconObservedTile.formPreview,
    radius: 16,
    fillAlpha: 0.16,
    fill: AppIconTileFill.alphaBlend,
  );

  /// 72dp / radius 16 / 14% tint + 1.5dp selection border.
  static const AppIconTileStyle paymentSelector = AppIconTileStyle(
    size: AppIconObservedTile.paymentSelector,
    radius: 16,
    fillAlpha: 0.14,
    borderWidth: 1.5,
  );
}
