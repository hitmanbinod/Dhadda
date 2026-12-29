/// The single spacing/size scale for the Home + Accounts refinement.
///
/// Every value used by the refined screens lives here. Widgets must read these
/// constants instead of writing layout numbers inline. Units are logical dp.
abstract final class AppSpacing {
  /// Page and top-bar horizontal gutter.
  static const double page = 20;

  /// Gap between sections (Balance -> Stats -> Recent, etc.).
  static const double sectionGap = 24;

  /// Heading to its card.
  static const double headingToCard = 12;

  /// Label to its value (Balance -> amount).
  static const double labelToValue = 4;

  /// Header row sits 4dp below the status bar: its 40dp avatar starts at 8.
  static const double headerTop = 4;

  /// Fixed header row height (avatar, name, account glyph, dots).
  static const double header = 48;

  /// Header row to the month-title row.
  static const double headerToTitle = 8;

  /// Fixed month-title row height, identical on every tab.
  static const double titleRow = 48;

  /// Month-title row to the first section (Balance label).
  static const double titleToFirstSection = 8;

  /// Amount to the spend-comparison insight.
  static const double insightGap = 8;

  /// Equal edge inset for anchored popup cards.
  static const double popupEdge = 16;

  /// Shared popup vertical padding / divider padding.
  static const double popupPadding = 8;

  /// Popup rows.
  static const double popupRow = 48;

  /// Popup horizontal padding and icon-to-label gap.
  static const double popupInset = 20;
  static const double popupIconGap = 16;

  /// Live preview tile and emoji glyph footprint in the account editor.
  static const double previewTile = 64;

  /// Picker grid: 5 columns of 56dp with 12dp gaps.
  static const double pickerTile = 56;
  static const double pickerGap = 12;

  /// Search field height in the emoji picker.
  static const double searchHeight = 44;

  /// Page-dot indicator row under a picker.
  static const double pageDotsHeight = 24;

  /// Minimum tap target on refined controls.
  static const double tapTarget = 44;

  /// Gap between the selected character's ring and its illustration.
  /// An intentional 3dp component metric, not a layout gap.
  static const double ringGap = 3;
}
