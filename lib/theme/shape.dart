import 'package:flutter/material.dart';

/// A theme's corners. Every rounded card, control and tile reads them through
/// [AppShape.of], so a theme changes all screens together. Values come from
/// design/tokens.json (`themes`); fully round things (chips, buttons, circles)
/// stay round in every theme.
@immutable
class AppShape extends ThemeExtension<AppShape> {
  const AppShape({
    required this.panel,
    required this.inner,
    required this.tile,
    required this.bar,
    required this.barItem,
  });

  /// Cards and sheets.
  final double panel;

  /// A panel inside a card: the balance card's figures, a picked row.
  final double inner;

  /// The 40dp icon tile; other sizes follow it ([tileAt]).
  final double tile;

  /// The floating tab bar and Add, and the picked tab inside it.
  final double bar;
  final double barItem;

  /// Ledger's corners, the ones the sizes in the shared widgets are drawn for.
  static const double _ledgerPanel = 24;
  static const double _ledgerTile = 12;

  static const AppShape ledger = AppShape(
    panel: _ledgerPanel,
    inner: 16,
    tile: _ledgerTile,
    bar: 999,
    barItem: 999,
  );

  BorderRadius get panelRadius => BorderRadius.circular(panel);
  BorderRadius get innerRadius => BorderRadius.circular(inner);
  BorderRadius get sheetRadius =>
      BorderRadius.vertical(top: Radius.circular(panel));

  /// [radius], drawn for Ledger (a field, a menu, a segmented control), in
  /// this theme: sharper or softer by as much as its cards are.
  double corner(double radius) => radius * panel / _ledgerPanel;

  BorderRadius cornerRadius(double radius) =>
      BorderRadius.circular(corner(radius));

  /// The corner of an icon tile that is [size] big and has [radius] in Ledger.
  /// Never more than a circle.
  double tileAt(double radius, double size) {
    final scaled = radius * tile / _ledgerTile;
    return scaled > size / 2 ? size / 2 : scaled;
  }

  static AppShape of(BuildContext context) =>
      Theme.of(context).extension<AppShape>() ?? ledger;

  @override
  AppShape copyWith({
    double? panel,
    double? inner,
    double? tile,
    double? bar,
    double? barItem,
  }) => AppShape(
    panel: panel ?? this.panel,
    inner: inner ?? this.inner,
    tile: tile ?? this.tile,
    bar: bar ?? this.bar,
    barItem: barItem ?? this.barItem,
  );

  @override
  AppShape lerp(ThemeExtension<AppShape>? other, double t) {
    // Corners change with the theme at once: a round tile (999) has no
    // sensible halfway.
    if (other is! AppShape || t < 0.5) return this;
    return other;
  }
}
