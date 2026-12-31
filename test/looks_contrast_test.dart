// Text in every theme, dark, light and pure black, with the theme's own
// accent, every preset and a wheel of wallpaper colours: 4.5:1 or better.
import 'package:expense/store.dart';
import 'package:expense/theme/looks.dart';
import 'package:expense/theme/palette.dart';
import 'package:expense/widgets/home_calendar.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The wallpaper can hand over any colour at all.
final _wallpaper = [
  for (var hue = 0.0; hue < 360; hue += 30)
    for (final (saturation, lightness) in [(1.0, 0.5), (0.35, 0.75), (0.6, 0.2)])
      HSLColor.fromAHSL(1, hue, saturation, lightness).toColor(),
  const Color(0xFF000000),
  const Color(0xFFFFFFFF),
  const Color(0xFF808080),
];

Color _on(Color over, Color base) => Color.alphaBlend(over, base);

/// (what, text, what it stands on)
List<(String, Color, Color)> _pairs(AppColors c) {
  final tint = _on(c.accentTint, c.card);
  return [
    for (final (name, base) in [
      ('page', c.background),
      ('card', c.card),
      ('field', _on(c.surface2, c.card)),
    ]) ...[
      ('text on $name', c.textPrimary, base),
      ('quiet text on $name', c.textSecondary, base),
      ('accent on $name', c.accent, base),
    ],
    ('spent on card', c.expense, c.card),
    ('income on card', c.income, c.card),
    ('text on accent', c.onAccent, c.accent),
    ('accent on its tint', c.accent, tint),
    ('text on its tint', c.textPrimary, tint),
    ('quiet text on its tint', c.textSecondary, tint),
    (
      'date on the deepest day',
      c.textPrimary,
      _on(c.accent.withValues(alpha: calendarDepth(c)), c.card),
    ),
    for (final (name, base) in [('top', c.barTop), ('foot', c.bar)])
      for (final (where, on) in [('bar', base), ('panel', _on(c.barPanel, base))])
        for (final (what, text) in [
          ('ink', c.barInk),
          ('label', c.barMute),
          ('income', c.barIncome),
        ])
          ('$what on the money $where, $name', text, on),
    // Red starts halfway down the card (see AppColors.heroMiddle).
    ('spent on the money bar', c.barSpent, Color.lerp(c.barTop, c.bar, 0.5)!),
    ('balance more', c.heroSpent, c.heroMiddle),
    ('money bar spent', c.heroSpent, _on(c.heroPanel, c.heroMiddle)),
    ('review', c.textPrimary, c.review),
    ('review, quiet', c.reviewMute, c.review),
    for (final (name, base) in [('top', c.heroTop), ('foot', c.hero)]) ...[
      ('balance, $name', c.heroInk, base),
      ('balance label, $name', c.heroMute, base),
      ('balance less, $name', c.heroIncome, base),
      ('money bar, $name', c.heroInk, _on(c.heroPanel, base)),
      ('money bar label, $name', c.heroMute, _on(c.heroPanel, base)),
      ('money bar income, $name', c.heroIncome, _on(c.heroPanel, base)),
    ],
  ];
}

void main() {
  final seeds = <(String, Color?)>[
    ('own accent', null),
    for (final a in ExpenseStore.accentChoices)
      ('preset ${a.toRadixString(16)}', Color(a)),
    for (final c in _wallpaper) ('wallpaper ${c.toARGB32().toRadixString(16)}', c),
  ];

  for (final look in AppLook.values) {
    for (final (mode, brightness, black) in [
      ('dark', Brightness.dark, false),
      ('light', Brightness.light, false),
      ('pure black', Brightness.dark, true),
    ]) {
      test('${look.label}, $mode', () {
        final low = <String>[];
        for (final (name, seed) in seeds) {
          final colors = AppColors.resolve(
            seed: seed,
            brightness: brightness,
            look: look,
            pureBlack: black,
          );
          for (final (what, text, base) in [
            ..._pairs(colors),
            // Tide's own light accent is 4.20 here; a picked one must read.
            if (seed != null)
              (
                'accent on a tonal button',
                colors.accent,
                _on(colors.accent.withValues(alpha: 0.14), colors.background),
              ),
          ]) {
            final ratio = contrastRatio(text, base);
            if (ratio < 4.5) {
              low.add('$name: $what ${ratio.toStringAsFixed(2)}');
            }
          }
        }
        expect(low, isEmpty);
      });
    }
  }

  test('red and green are the same in every theme', () {
    for (final brightness in Brightness.values) {
      Set<Color> all(Color Function(AppColors c) role) => {
        for (final look in AppLook.values) role(look.colors(brightness)),
      };
      expect(all((c) => c.expense), hasLength(1));
      expect(all((c) => c.income), hasLength(1));
      // On the balance card, deep in both modes but for Midnight's white one,
      // they are the same two pairs.
      final pair = {
        for (final b in Brightness.values)
          for (final look in AppLook.values)
            (look.colors(b).expense, look.colors(b).income),
      };
      expect(
        pair,
        containsAll({
          for (final look in AppLook.values)
            (look.colors(brightness).heroSpent, look.colors(brightness).heroIncome),
        }),
      );
    }
  });

  // Bars, not text: 3:1 against the card they stand on.
  test('the Earned bars stand off the card in every theme', () {
    for (final look in AppLook.values) {
      for (final brightness in Brightness.values) {
        final c = look.colors(brightness);
        expect(
          contrastRatio(c.earned, c.card),
          greaterThanOrEqualTo(3),
          reason: '${look.label} ${brightness.name}',
        );
      }
    }
  });

  test('pure black: the page is black, the balance card keeps its colours', () {
    for (final look in AppLook.values) {
      final dark = AppColors.resolve(brightness: Brightness.dark, look: look);
      final black = AppColors.resolve(
        brightness: Brightness.dark,
        look: look,
        pureBlack: true,
      );
      expect(black.background, const Color(0xFF000000), reason: look.label);
      expect(black.accent, dark.accent, reason: look.label);
      expect(black.heroTop, dark.heroTop, reason: look.label);
      expect(black.hero, dark.hero, reason: look.label);
      // Light mode does not know it.
      List<Color> light({required bool pureBlack}) {
        final c = AppColors.resolve(
          brightness: Brightness.light,
          look: look,
          pureBlack: pureBlack,
        );
        return [c.background, c.card, c.track, c.cardEdge, c.textPrimary];
      }

      expect(light(pureBlack: true), light(pureBlack: false));
    }
  });
}
