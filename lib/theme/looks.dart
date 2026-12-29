import 'dart:ui' show Brightness;

import 'looks.g.dart';
import 'palette.dart';
import 'shape.dart';

/// The app's themes (Settings > Appearance). Their colours and corners are in
/// design/tokens.json; [id] is what is saved.
enum AppLook {
  ledger('Ledger', LookTokens.ledgerDark, LookTokens.ledgerLight,
      LookTokens.ledgerShape),
  midnight('Midnight', LookTokens.midnightDark, LookTokens.midnightLight,
      LookTokens.midnightShape),
  paper('Paper', LookTokens.paperDark, LookTokens.paperLight,
      LookTokens.paperShape),
  graphite('Graphite', LookTokens.graphiteDark, LookTokens.graphiteLight,
      LookTokens.graphiteShape),
  tide('Tide', LookTokens.tideDark, LookTokens.tideLight,
      LookTokens.tideShape),
  indigo('Indigo', LookTokens.indigoDark, LookTokens.indigoLight,
      LookTokens.indigoShape),
  moss('Moss', LookTokens.mossDark, LookTokens.mossLight,
      LookTokens.mossShape),
  plum('Plum', LookTokens.plumDark, LookTokens.plumLight,
      LookTokens.plumShape);

  const AppLook(this.label, this.dark, this.light, this.shape);

  final String label;
  final AppColors dark;
  final AppColors light;
  final AppShape shape;

  String get id => name;

  /// Midnight's dark page is black by design, so its Pure black is always on.
  bool get alwaysBlack => this == midnight;

  AppColors colors(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// A theme this version does not know opens as Ledger.
  static AppLook fromId(Object? id) => values.firstWhere(
    (look) => look.id == id,
    orElse: () => ledger,
  );
}

/// The app's fonts. All are in the app; [phone] is whatever the phone uses.
enum AppFont {
  google('Google Sans', 'Google Sans', 'Default'),
  phone('Phone font', null, 'Same as your phone'),
  nunito('Nunito', 'Nunito', 'Rounded'),
  serif('Source Serif', 'Source Serif 4', 'Serif');

  const AppFont(this.label, this.family, this.note);

  final String label;

  /// Null leaves the platform's own family.
  final String? family;
  final String note;

  /// Draws रू and Devanagari where the font itself has none. The phone's own
  /// fonts come after it, for any other sign.
  List<String>? get fallback => switch (this) {
    nunito || serif => const ['Google Sans'],
    google || phone => null,
  };

  String get id => name;

  static AppFont fromId(Object? id) => values.firstWhere(
    (font) => font.id == id,
    orElse: () => google,
  );
}
