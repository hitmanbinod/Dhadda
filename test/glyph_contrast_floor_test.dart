import 'package:expense/models.dart';
import 'package:expense/theme/app_theme.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/theme/tokens.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Solid drawings need more light on a dark tile than on a light one.
double floorOf(Brightness brightness) =>
    brightness == Brightness.dark ? 4.5 : 3.0;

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
        saved.withValues(
          alpha: theme.brightness == Brightness.dark ? 0.35 : 0.25,
        ),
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

          expect(
            after,
            greaterThanOrEqualTo(floorOf(brightness)),
            reason:
                '${saved.toARGB32().toRadixString(16)} on '
                '${tile.toARGB32().toRadixString(16)}',
          );
          if (before >= floorOf(brightness)) {
            expect(
              result,
              equals(saved),
              reason: 'a passing colour must be returned untouched',
            );
          } else {
            expect(
              result,
              isNot(saved),
              reason: 'a failing colour must be adjusted',
            );
            changed++;
          }
        }
      }

      // (c) the stored values are never modified.
      expect(kColorChoices, equals(savedSnapshot));
      expect(DesignTokens.category, equals(paletteSnapshot));
      expect(
        changed,
        greaterThan(0),
        reason: 'at least one tile needs the floor in ${brightness.name}',
      );
    });
  }

  test('memoised result equals the uncached computation', () {
    Color reference(
      Color saved,
      Color tile,
      Brightness brightness,
    ) {
      final floor = floorOf(brightness);
      final targetContrast = floor + 0.1;
      if (contrastRatio(saved, tile) >= floor) return saved;
      final target = brightness == Brightness.dark
          ? AppColors.dark.textPrimary
          : AppColors.light.textPrimary;
      if (contrastRatio(target, tile) < targetContrast) return target;
      var low = 0.0;
      var high = 1.0;
      for (var i = 0; i < 24; i++) {
        final mid = (low + high) / 2;
        if (contrastRatio(Color.lerp(saved, target, mid)!, tile) >=
            targetContrast) {
          high = mid;
        } else {
          low = mid;
        }
      }
      return Color.lerp(saved, target, high)!;
    }

    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = AppTheme.build(seed, brightness);
      for (final saved in allColours()) {
        for (final tile in tileBackgrounds(saved, theme)) {
          expect(
            glyphColorOnTile(saved, tile, brightness),
            reference(saved, tile, brightness),
          );
        }
      }
    }

    // Force eviction past the cache bound: every result must still match.
    for (var i = 0; i < 300; i++) {
      final saved = Color(0xFF000000 | ((i * 7919) & 0xFFFFFF));
      final tile = Color(0xFF000000 | ((i * 104729) & 0xFFFFFF));
      expect(
        glyphColorOnTile(saved, tile, Brightness.dark),
        reference(saved, tile, Brightness.dark),
        reason: 'cache entry $i',
      );
    }
  });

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
    final second = glyphColorOnTile(
      Color(project.color),
      tile,
      Brightness.dark,
    );
    expect(first, equals(second));
    expect(project.color, equals(originalProject));
    expect(account.color, equals(originalAccount));
    expect(
      glyphColorOnTile(Color(account.color), tile, Brightness.light),
      equals(glyphColorOnTile(Color(account.color), tile, Brightness.light)),
    );
    expect(project.color, equals(originalProject));
    expect(account.color, equals(originalAccount));
  });
}
