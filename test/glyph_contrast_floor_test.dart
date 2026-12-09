import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const seed = Color(0xFF009688);

  List<Color> allColours() => [
        for (final value in kColorChoices) Color(value),
        ...DesignTokens.category,
      ];

  // The three ways a saved colour becomes a tile background in the app.
  List<Color> tileBackgrounds(Color saved, ThemeData theme) {
    final colors = theme.extension<AppColors>()!;
    return [
      Color.alphaBlend(saved.withValues(alpha: 0.14), colors.card),
      Color.alphaBlend(
        saved.withValues(alpha: 0.16),
        theme.colorScheme.surfaceContainerHighest,
      ),
      Color.alphaBlend(
        saved.withValues(alpha: theme.brightness == Brightness.dark ? 0.35 : 0.25),
        colors.card,
      ),
    ];
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    test('contrast floor for all 20 colours in ${brightness.name}', () {
      final theme = AppTheme.build(seed, brightness);
      final savedSnapshot = List<int>.from(kColorChoices);
      final paletteSnapshot = List<Color>.from(DesignTokens.category);
      var changed = 0;

      for (final saved in allColours()) {
        for (final tile in tileBackgrounds(saved, theme)) {
          final before = contrastRatio(saved, tile);
          final result = glyphColorOnTile(saved, tile, brightness);
          final after = contrastRatio(result, tile);

          expect(after, greaterThanOrEqualTo(3.0),
              reason: '${saved.toARGB32().toRadixString(16)} on '
                  '${tile.toARGB32().toRadixString(16)}');
          if (before >= 3.0) {
            expect(result, equals(saved),
                reason: 'a passing colour must be returned untouched');
          } else {
            expect(result, isNot(saved),
                reason: 'a failing colour must be adjusted');
            changed++;
          }
        }
      }

      // (c) the stored values are never modified.
      expect(kColorChoices, equals(savedSnapshot));
      expect(DesignTokens.category, equals(paletteSnapshot));
      expect(changed, greaterThan(0),
          reason: 'at least one tile needs the floor in ${brightness.name}');
    });
  }

  test('helper is pure and never writes to stored data', () {
    final project = Project(
      id: 'pure',
      name: 'Trip',
      created: 0,
      icon: 0,
      color: 0xFF6A1B9A,
    );
    final account = Account(
      id: 'acct',
      name: 'Everyday',
      type: 'cash',
      color: 0xFFFFA000,
    );
    final originalProject = project.color;
    final originalAccount = account.color;
    final tile = const Color(0xFF232E37);

    final first = glyphColorOnTile(Color(project.color), tile, Brightness.dark);
    final second = glyphColorOnTile(Color(project.color), tile, Brightness.dark);
    expect(first, equals(second));
    expect(project.color, equals(originalProject));
    expect(account.color, equals(originalAccount));
    expect(glyphColorOnTile(Color(account.color), tile, Brightness.light),
        equals(glyphColorOnTile(Color(account.color), tile, Brightness.light)));
    expect(project.color, equals(originalProject));
    expect(account.color, equals(originalAccount));
  });
}
