import 'package:flutter/material.dart';

/// The eight category colour choices, keyed by name instead of a raw hex
/// value. The light shades are the existing category colour tokens from
/// `kColorChoices` (models.dart); the dark shades come from the existing
/// category palette tokens in `DesignTokens.category`, with brown derived
/// from its token because the mock palette has no brown entry.
///
/// Keys are stored per category in settings, so each brightness resolves its
/// own shade without rewriting the category record.
const kCategoryColorKeys = [
  'red',
  'pink',
  'purple',
  'blue',
  'teal',
  'green',
  'amber',
  'brown',
];

abstract final class CategoryPalette {
  static const light = [
    Color(0xFFC62828), // red
    Color(0xFFC2185B), // pink
    Color(0xFF6A1B9A), // purple
    Color(0xFF1565C0), // blue
    Color(0xFF009688), // teal
    Color(0xFF2E7D32), // green
    Color(0xFFFFA000), // amber
    Color(0xFF795548), // brown
  ];

  static final dark = [
    const Color(0xFFF2A092), // red / coral
    const Color(0xFFEE9DB9), // pink / rose
    const Color(0xFFBE9CEB), // purple / lilac
    const Color(0xFF8EA7F2), // blue / periwinkle
    const Color(0xFF7BDCC0), // teal / sage
    const Color(0xFFA8CF7F), // green / moss
    const Color(0xFFE7BC73), // amber
    Color.lerp(const Color(0xFF795548), Colors.white, 0.25)!, // brown
  ];

  /// Set by [AppTheme.build] whenever the app theme is rebuilt.
  static Brightness brightness = Brightness.dark;

  /// Category id -> palette key, restored from settings on load.
  static final Map<String, String> keys = {};

  static int indexOf(String? key) =>
      key == null ? -1 : kCategoryColorKeys.indexOf(key);

  static bool isValid(String? key) => indexOf(key) >= 0;

  static Color shade(String key) {
    final i = indexOf(key);
    if (i < 0) return light.first;
    return (brightness == Brightness.dark ? dark : light)[i];
  }

  /// Resolves a category's colour: a stored palette key wins, legacy records
  /// keep their original hex value exactly as before.
  static Color resolve(String id, int legacy) {
    final key = keys[id];
    final i = indexOf(key);
    if (i < 0) return Color(legacy);
    return (brightness == Brightness.dark ? dark : light)[i];
  }

  /// Nearest palette key for a legacy hex colour, used to preselect a swatch
  /// when an existing category is edited for the first time.
  static String nearestKey(int legacy) {
    final target = Color(legacy);
    var best = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < light.length; i++) {
      final d = _distance(target, light[i]);
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    return kCategoryColorKeys[best];
  }

  static double _distance(Color a, Color b) {
    final dr = a.r - b.r;
    final dg = a.g - b.g;
    final db = a.b - b.b;
    return dr * dr + dg * dg + db * db;
  }
}
