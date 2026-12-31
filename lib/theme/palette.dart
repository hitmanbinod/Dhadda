
import 'package:flutter/material.dart';

import 'looks.dart';
import 'looks.g.dart';

/// Semantic colour roles for the whole app. Screens read these through
/// [AppColors.of] instead of picking raw Material colours, so every theme,
/// light and dark, stays in step.
///
/// The values are the themes of design/tokens.json (scripts/sync_tokens.py
/// writes lib/theme/looks.g.dart); [resolve] picks one and applies the user's
/// accent and Pure black.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.card,
    required this.surface2,
    required this.cardBorder,
    required this.hairline,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.onAccent,
    required this.accentTint,
    required this.held,
    required this.expense,
    required this.income,
    required this.warn,
    required this.lent,
    required this.shadow,
    required this.track,
    required this.field,
    required this.selectedFill,
    required this.cardEdge,
    required this.gleam,
    required this.cardShadow,
    required this.heroTop,
    required this.hero,
    required this.heroInk,
    required this.heroMute,
    required this.heroPanel,
    required this.heroLine,
    required this.heroSpent,
    required this.heroIncome,
    required this.heroEdge,
    required this.review,
    required this.reviewMute,
    required this.barTint,
  });

  final Color background;
  final Color card;
  final Color surface2;

  /// The line around a control (a chip, a field, a popup) and [hairline]
  /// between rows. A card's own outline is [cardEdge].
  final Color cardBorder;
  final Color hairline;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color onAccent;

  /// The quiet accent fill behind a picked tab or an accent icon.
  final Color accentTint;

  /// The part of a bar that is set aside (bills reserved).
  final Color held;
  final Color expense;
  final Color income;
  final Color warn;
  final Color lent;
  final Color shadow;
  final Color track;
  final Color field;
  final Color selectedFill;

  /// A card's outline, its lit top line and its shadow. Each theme uses the
  /// ones it needs; the others are transparent.
  final Color cardEdge;
  final Color gleam;
  final Color cardShadow;

  /// The balance card: its gradient, texts, inner panel and outline.
  final Color heroTop;
  final Color hero;
  final Color heroInk;
  final Color heroMute;
  final Color heroPanel;
  final Color heroLine;
  final Color heroSpent;
  final Color heroIncome;
  final Color heroEdge;

  /// The review card and the text on it.
  final Color review;
  final Color reviewMute;

  /// The money bar and the Insights summary in light mode: a pale fill over
  /// the balance card's colours. See-through where they are those colours (dark
  /// mode, and Midnight).
  final Color barTint;

  /// The balance card's colour halfway down.
  Color get heroMiddle => Color.lerp(heroTop, hero, 0.5)!;

  /// Money in, in a list: the plus says it, so it steps back in quiet ink.
  /// Red and green are kept for a limit passed, the two Ledger totals and
  /// deleting.
  Color get moneyIn => textSecondary;

  /// The "Earned" bars, beside "Spent" in [held]: the theme's own colour, taken
  /// towards the ink.
  Color get earned => Color.lerp(held, textPrimary, 0.6)!;

  Color get barTop => Color.alphaBlend(barTint, heroTop);
  Color get bar => Color.alphaBlend(barTint, hero);
  Color get barInk => _onBar(heroInk, textPrimary);
  Color get barMute => _onBar(heroMute, reviewMute);
  Color get barLine => _onBar(heroLine, hairline);
  Color get barSpent => _onBar(heroSpent, expense);
  Color get barIncome => _onBar(heroIncome, income);
  Color get barPanel => _onBar(heroPanel, const Color(0xB3FFFFFF));

  Color _onBar(Color deep, Color pale) => Color.lerp(deep, pale, barTint.a)!;

  /// Ledger, the default theme.
  static const AppColors dark = LookTokens.ledgerDark;
  static const AppColors light = LookTokens.ledgerLight;

  static final Map<(int, Brightness), ColorScheme> _schemes = {};

  /// The seeded scheme, computed once per (seed, brightness): it costs a few
  /// ms, and the theme and the roles both need it.
  static ColorScheme schemeFor(Color seed, Brightness brightness) =>
      _schemes[(seed.toARGB32(), brightness)] ??= ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
      );

  /// The roles of [look]. Without a [seed] the accent is the theme's own; with
  /// one (a picked accent, the wallpaper) it is that colour, as near as text in
  /// it stays readable. Everything else stays the theme's.
  factory AppColors.resolve({
    Color? seed,
    required Brightness brightness,
    AppLook look = AppLook.ledger,
    bool pureBlack = false,
  }) {
    var colors = look.colors(brightness);
    if (seed != null) {
      colors = colors._withAccent(seed);
    }
    if (pureBlack && brightness == Brightness.dark && !look.alwaysBlack) {
      colors = colors._onBlack();
    }
    return colors;
  }

  /// The accent, and what is filled or tinted with it. The balance card and
  /// the money bar are the theme's own and never follow a picked accent.
  AppColors _withAccent(Color picked) {
    Color tinted(Color c, double alpha, [Color? on]) =>
        Color.alphaBlend(c.withValues(alpha: alpha), on ?? card);
    // Text in the accent has to stay readable on this theme's page, card,
    // fields and on its own tint, on a card or on the page (tonal buttons).
    final surfaces = [background, card, Color.alphaBlend(surface2, card)];
    final accent = _nearest(
      picked,
      (c) =>
          surfaces.every((s) => contrastRatio(c, s) >= 4.5) &&
          [card, background].every(
            (s) => contrastRatio(c, tinted(c, _deepestTint, s)) >= 4.5,
          ),
    );
    // So does quiet text on the tint: a loud colour gets a fainter one.
    var tint = accentTint.a;
    while (tint > 0.05 &&
        contrastRatio(textSecondary, tinted(accent, tint)) < 4.5) {
      tint -= 0.01;
    }
    const white = Color(0xFFFFFFFF);
    const ink = Color(0xFF14171A);
    return copyWith(
      accent: accent,
      onAccent: contrastRatio(white, accent) >= 4.5 ? white : ink,
      accentTint: accent.withValues(alpha: tint),
      held: Color.lerp(card, accent, 0.5),
    );
  }

  /// The page black, the cards just off it with a faint outline. The balance
  /// card and the accent keep their colours.
  AppColors _onBlack() {
    const black = Color(0xFF000000);
    Color toBlack(Color c, double keep) => Color.lerp(black, c, keep)!;
    return copyWith(
      background: black,
      card: toBlack(card, 0.58),
      surface2: toBlack(surface2, 0.62),
      track: toBlack(track, 0.85),
      review: toBlack(review, 0.7),
      cardEdge: const Color(0x14FFFFFF),
      gleam: const Color(0x00FFFFFF),
    );
  }

  /// The strongest tint that has text in the accent on it.
  static const double _deepestTint = 0.16;

  /// [color] itself where it [reads]; else the nearest lighter or darker shade
  /// of the same hue that does.
  static Color _nearest(Color color, bool Function(Color c) reads) {
    if (reads(color)) return color;
    final hsl = HSLColor.fromColor(color);
    for (var step = 0.01; step <= 1; step += 0.01) {
      for (final l in [hsl.lightness - step, hsl.lightness + step]) {
        if (l < 0 || l > 1) continue;
        final tried = hsl.withLightness(l).toColor();
        if (reads(tried)) return tried;
      }
    }
    return color;
  }

  static AppColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AppColors copyWith({
    Color? background,
    Color? card,
    Color? surface2,
    Color? cardBorder,
    Color? hairline,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? onAccent,
    Color? accentTint,
    Color? held,
    Color? expense,
    Color? income,
    Color? warn,
    Color? lent,
    Color? shadow,
    Color? track,
    Color? field,
    Color? selectedFill,
    Color? cardEdge,
    Color? gleam,
    Color? cardShadow,
    Color? heroTop,
    Color? hero,
    Color? heroInk,
    Color? heroMute,
    Color? heroPanel,
    Color? heroLine,
    Color? heroSpent,
    Color? heroIncome,
    Color? heroEdge,
    Color? review,
    Color? reviewMute,
    Color? barTint,
  }) {
    return AppColors(
      background: background ?? this.background,
      card: card ?? this.card,
      surface2: surface2 ?? this.surface2,
      cardBorder: cardBorder ?? this.cardBorder,
      hairline: hairline ?? this.hairline,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentTint: accentTint ?? this.accentTint,
      held: held ?? this.held,
      expense: expense ?? this.expense,
      income: income ?? this.income,
      warn: warn ?? this.warn,
      lent: lent ?? this.lent,
      shadow: shadow ?? this.shadow,
      track: track ?? this.track,
      field: field ?? this.field,
      selectedFill: selectedFill ?? this.selectedFill,
      cardEdge: cardEdge ?? this.cardEdge,
      gleam: gleam ?? this.gleam,
      cardShadow: cardShadow ?? this.cardShadow,
      heroTop: heroTop ?? this.heroTop,
      hero: hero ?? this.hero,
      heroInk: heroInk ?? this.heroInk,
      heroMute: heroMute ?? this.heroMute,
      heroPanel: heroPanel ?? this.heroPanel,
      heroLine: heroLine ?? this.heroLine,
      heroSpent: heroSpent ?? this.heroSpent,
      heroIncome: heroIncome ?? this.heroIncome,
      heroEdge: heroEdge ?? this.heroEdge,
      review: review ?? this.review,
      reviewMute: reviewMute ?? this.reviewMute,
      barTint: barTint ?? this.barTint,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      background: Color.lerp(background, other.background, t)!,
      card: Color.lerp(card, other.card, t)!,
      surface2: Color.lerp(surface2, other.surface2, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentTint: Color.lerp(accentTint, other.accentTint, t)!,
      held: Color.lerp(held, other.held, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      income: Color.lerp(income, other.income, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      lent: Color.lerp(lent, other.lent, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      track: Color.lerp(track, other.track, t)!,
      field: Color.lerp(field, other.field, t)!,
      selectedFill: Color.lerp(selectedFill, other.selectedFill, t)!,
      cardEdge: Color.lerp(cardEdge, other.cardEdge, t)!,
      gleam: Color.lerp(gleam, other.gleam, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      heroTop: Color.lerp(heroTop, other.heroTop, t)!,
      hero: Color.lerp(hero, other.hero, t)!,
      heroInk: Color.lerp(heroInk, other.heroInk, t)!,
      heroMute: Color.lerp(heroMute, other.heroMute, t)!,
      heroPanel: Color.lerp(heroPanel, other.heroPanel, t)!,
      heroLine: Color.lerp(heroLine, other.heroLine, t)!,
      heroSpent: Color.lerp(heroSpent, other.heroSpent, t)!,
      heroIncome: Color.lerp(heroIncome, other.heroIncome, t)!,
      heroEdge: Color.lerp(heroEdge, other.heroEdge, t)!,
      review: Color.lerp(review, other.review, t)!,
      reviewMute: Color.lerp(reviewMute, other.reviewMute, t)!,
      barTint: Color.lerp(barTint, other.barTint, t)!,
    );
  }
}

/// WCAG relative contrast, used by the theme tests to keep body text
/// readable in both brightnesses.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// The dark or the light ink, whichever reads better on a solid [fill] (a
/// category's colour behind a date or a glyph).
Color inkOn(Color fill) {
  const dark = Color(0xFF07100E);
  const light = Color(0xFFFFFFFF);
  return contrastRatio(dark, fill) >= contrastRatio(light, fill) ? dark : light;
}

/// Smallest legible adjustment to a saved glyph colour on its own tinted tile.
///
/// [saved] is a stored category / event / account colour and is returned
/// byte-for-byte when it already reaches the floor against the *actual painted*
/// [tileBackground] (e.g. `Color.alphaBlend(tint @ 14%, card)`). Only failing
/// colours are nudged toward the theme's `textPrimary` by the minimum amount
/// that clears the target, found by binary search. The floor is 3:1 in light
/// themes and 4.5:1 in dark ones, where solid drawings need more light. Nothing is written
/// back: the stored value stays the source for tile fills, charts, swatches
/// and every other use. Emoji never go through this helper.
///
/// Results are memoised for repeated tiles in one build; the map is bounded
/// and evicts the oldest entry, and the returned colour is identical to the
/// uncached computation.
Color glyphColorOnTile(
  Color saved,
  Color tileBackground,
  Brightness brightness, {
  double? targetContrast,
}) {
  final dark = brightness == Brightness.dark;
  final floor = dark ? 4.5 : 3.0;
  final target = targetContrast ?? floor + 0.1;
  final key = (
    saved.toARGB32(),
    tileBackground.toARGB32(),
    brightness.index,
    (target * 1000).round(),
  );
  final cached = _glyphCache[key];
  if (cached != null) return cached;
  final result = _computeGlyphColorOnTile(
    saved,
    tileBackground,
    brightness,
    target,
    floor,
  );
  if (_glyphCache.length >= _glyphCacheLimit) {
    _glyphCache.remove(_glyphCache.keys.first);
  }
  _glyphCache[key] = result;
  return result;
}

final Map<(int, int, int, int), Color> _glyphCache = {};
const int _glyphCacheLimit = 128;

Color _computeGlyphColorOnTile(
  Color saved,
  Color tileBackground,
  Brightness brightness,
  double targetContrast,
  double floor,
) {
  // The tile luminance is fixed for the whole search: compute it once instead
  // of once per binary-search step.
  final tileLuminance = tileBackground.computeLuminance();
  double ratio(Color color) {
    final luminance = color.computeLuminance();
    final hi = luminance > tileLuminance ? luminance : tileLuminance;
    final lo = luminance > tileLuminance ? tileLuminance : luminance;
    return (hi + 0.05) / (lo + 0.05);
  }

  if (ratio(saved) >= floor) return saved;

  final target = brightness == Brightness.dark
      ? AppColors.dark.textPrimary
      : AppColors.light.textPrimary;
  // If even the fully adjusted colour cannot clear the target, use it anyway:
  // it is still the most legible value on this background.
  if (ratio(target) < targetContrast) return target;

  var low = 0.0;
  var high = 1.0;
  for (var i = 0; i < 24; i++) {
    final mid = (low + high) / 2;
    if (ratio(Color.lerp(saved, target, mid)!) >= targetContrast) {
      high = mid;
    } else {
      low = mid;
    }
  }
  return Color.lerp(saved, target, high)!;
}
