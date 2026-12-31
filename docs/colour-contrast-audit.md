# Tinted-tile contrast audit (Phase 5, 2026-12-09)

**Status (2026-12-10): the glyph contrast floor in §7 is implemented** as a
separate commit on top of Phase 5. The tile tint is still the stored colour,
rendered exactly as saved; no data, schema or migration was touched and no
stored value is rewritten. §1-§3 are the original Phase 5 measurements kept for
history; §4 fix 1 is superseded by §7 (fixes 2-3 were not applied).

## Method

- WCAG 2.1 relative luminance and contrast, using
  `contrastRatio()` in `lib/theme/palette.dart`.
- Themes from `AppTheme.build(Color(0xFF009688), brightness)` — the app's
  default seed. `surfaceContainerHighest` comes from that theme's `colorScheme`.
- **Direct 14% tile:** `Color.alphaBlend(tint.withValues(alpha: 0.14), card)`
  (the `AppIconTiles.small` / `.medium` rule).
- **Blend 16% tile:** `Color.alphaBlend(tint.withValues(alpha: 0.16),
  scheme.surfaceContainerHighest)` (the `AppIconTiles.large` / `FormPreviewTile`
  rule).
- **Event tile:** `Color.alphaBlend(tint @ 35% dark / 25% light, card)`; the
  glyph is `Color.lerp(tint, textPrimary, 30% dark / 15% light)` after Phase 5.
  The "old" column is the pre-Phase-5 lerp toward `Colors.white` / `Colors.black`
  and is shown only as a baseline.
- Glyph threshold **3:1**; text threshold **4.5:1**.

Theme constants used: dark `card #121A18`, `surfaceContainerHighest #303635`,
`textPrimary #ECF3F0`, `textSecondary #8E9E99`, `onAccent #003731`; light `card
#FFFFFF`, `surfaceContainerHighest #DDE4E1`, `textPrimary #14201D`,
`textSecondary #5C6B67`, `onAccent #FFFFFF`.

## 1. The 8 palette accents (`design/tokens.json` → `DesignTokens.category`)

`OK` / `FAIL` is against the 3:1 glyph threshold, except the last column,
which is 4.5:1 text.

| # | Accent | Direct 14% tile | Glyph / tile | Blend 16% tile | Glyph / tile | Event tile | Glyph / event | Glyph / event (old) | Text `onAccent` on solid accent |
|---|---|---|---|---|---|---|---|---|---|
| 0 | #7BDCC0 | #213530 | 7.94 OK | #3C514B | 5.22 OK | #375E53 | 4.96 OK | 5.16 OK | 8.07 OK |
| 1 | #E7BC73 | #303125 | 7.47 OK | #4D4B3F | 4.92 OK | #5D5338 | 4.95 OK | 5.16 OK | 7.44 OK |
| 2 | #8EA7F2 | #232E37 | 5.92 OK | #3F4853 | 3.95 OK | #3D4B64 | 4.72 OK | 4.93 OK | 5.63 OK |
| 3 | #BE9CEB | #2A2C36 | 6.04 OK | #474652 | 4.02 OK | #4E4862 | 4.75 OK | 4.97 OK | 5.75 OK |
| 4 | #F2A092 | #312D29 | 6.65 OK | #4F4744 | 4.41 OK | #604943 | 4.84 OK | 5.05 OK | 6.42 OK |
| 5 | #7FCBEA | #213335 | 7.33 OK | #3D4E52 | 4.84 OK | #385862 | 4.90 OK | 5.10 OK | 7.31 OK |
| 6 | #EE9DB9 | #312C2F | 6.62 OK | #4E464A | 4.39 OK | #5F4850 | 4.84 OK | 5.05 OK | 6.39 OK |
| 7 | #A8CF7F | #273326 | 7.46 OK | #434E41 | 4.92 OK | #46593C | 4.93 OK | 5.14 OK | 7.48 OK |

**Dark: every pair passes.** The 16% blend is the tightest (3.95–5.22).

| # | Accent | Direct 14% tile | Glyph / tile | Blend 16% tile | Glyph / tile | Event tile | Glyph / event | Glyph / event (old) | Text `onAccent` on solid accent |
|---|---|---|---|---|---|---|---|---|---|
| 0 | #7BDCC0 | #EDFAF6 | 1.53 **FAIL** | #CDE3DC | 1.21 **FAIL** | #DEF6EF | 1.91 **FAIL** | 2.01 **FAIL** | 1.64 **FAIL** |
| 1 | #E7BC73 | #FCF6EB | 1.64 **FAIL** | #DFDECF | 1.30 **FAIL** | #F9EEDC | 2.04 **FAIL** | 2.14 **FAIL** | 1.77 **FAIL** |
| 2 | #8EA7F2 | #EFF3FD | 2.11 **FAIL** | #D0DAE4 | 1.66 **FAIL** | #E3E9FC | 2.49 **FAIL** | 2.64 **FAIL** | 2.34 **FAIL** |
| 3 | #BE9CEB | #F6F1FC | 2.07 **FAIL** | #D8D8E3 | 1.63 **FAIL** | #EFE6FA | 2.46 **FAIL** | 2.60 **FAIL** | 2.30 **FAIL** |
| 4 | #F2A092 | #FDF2F0 | 1.87 **FAIL** | #E0D9D4 | 1.48 **FAIL** | #FCE7E4 | 2.27 **FAIL** | 2.38 **FAIL** | 2.06 **FAIL** |
| 5 | #7FCBEA | #EDF8FC | 1.67 **FAIL** | #CEE0E2 | 1.32 **FAIL** | #DFF2FA | 2.06 **FAIL** | 2.17 **FAIL** | 1.81 **FAIL** |
| 6 | #EE9DB9 | #FDF1F5 | 1.88 **FAIL** | #E0D9DB | 1.48 **FAIL** | #FBE7EE | 2.28 **FAIL** | 2.40 **FAIL** | 2.07 **FAIL** |
| 7 | #A8CF7F | #F3F8ED | 1.64 **FAIL** | #D5E1D1 | 1.30 **FAIL** | #E9F3DF | 2.03 **FAIL** | 2.14 **FAIL** | 1.77 **FAIL** |

**Light: every pair fails** (1.21–2.64 against 3:1). These are pastel tints on
a near-white card, so painting the same pastel as the glyph cannot reach 3:1.
The last column is hypothetical as written — no live screen paints white
`onAccent` text on a solid palette swatch (the range dialog and filled buttons
use the seed-derived `accent`, where light `onAccent/accent` is 6.50). It is
listed because a future "solid category chip" would hit it.

## 2. The 12 stored swatch colours (`kColorChoices`) actually used by categories

These are the colours saved in real data. They are checked with the same tile
math because the owner requires them to render exactly as saved.

| # | Saved | Dark direct 14% | Dark blend 16% | Light direct 14% | Light blend 16% |
|---|---|---|---|---|---|
| 0 | #EF6C00 | 4.83 OK | 3.29 OK | 2.64 **FAIL** | 2.05 **FAIL** |
| 1 | #1565C0 | 2.75 **FAIL** | 1.94 **FAIL** | 4.69 OK | 3.61 OK |
| 2 | #6A1B9A | 1.81 **FAIL** | 1.31 **FAIL** | 7.30 OK | 5.53 OK |
| 3 | #C2185B | 2.82 **FAIL** | 2.01 **FAIL** | 4.65 OK | 3.54 OK |
| 4 | #2E7D32 | 3.03 OK | 2.11 **FAIL** | 4.25 OK | 3.28 OK |
| 5 | #009688 | 4.08 OK | 2.82 **FAIL** | 3.11 OK | 2.41 **FAIL** |
| 6 | #C62828 | 2.91 **FAIL** | 2.06 **FAIL** | 4.50 OK | 3.43 OK |
| 7 | #FFA000 | 6.75 OK | 4.49 OK | 1.84 **FAIL** | 1.45 **FAIL** |
| 8 | #795548 | 2.44 **FAIL** | 1.71 **FAIL** | 5.35 OK | 4.11 OK |
| 9 | #3949AB | 2.11 **FAIL** | 1.50 **FAIL** | 6.20 OK | 4.74 OK |
| 10 | #827717 | 3.36 OK | 2.32 **FAIL** | 3.84 OK | 2.97 **FAIL** |
| 11 | #607D8B | 3.47 OK | 2.39 **FAIL** | 3.70 OK | 2.87 **FAIL** |

Dark mode fails for saturated dark saved colours; light mode fails for the
orange/amber family and for the 16% blend of teal/slate/olive. The 16% blend
is the weakest tile in both themes.

## 3. Text checks (4.5:1)

| Pair | Dark | Light |
|---|---|---|
| `textPrimary` / `card` | 15.71 OK | 16.75 OK |
| `textSecondary` / `card` | 6.32 OK | 5.59 OK |
| `onAccent` / `accent` (seed-derived) | 7.73 OK | 6.50 OK |
| `textPrimary` / accent@14% over card | 11.62 OK | 13.54 OK |
| `textSecondary` / accent@14% over card | 4.67 OK | 4.52 OK |

**No text pair fails.** Every failure above is a glyph (icon) on a tinted tile.

## 4. Proposed fixes (NOT applied — await owner decision)

1. **Derive the glyph, never rewrite the stored colour.** Keep the saved value
   as the tile tint, and paint the icon with
   `Color.lerp(saved, colors.textPrimary, dark ? 0.55 : 0.60)`. Verified
   against the same tile math:
   - the 8 palette accents in light: direct 14% becomes **5.66–6.69**, blend
     16% becomes **4.51–5.25** (all pass 3:1, most pass 4.5:1);
   - the 12 stored swatches in dark: direct 14% becomes **6.35–9.20** (all pass).
   This changes glyph appearance, so it needs explicit approval. It would also
   supersede the Phase 4b "glyph = saved colour" wording in
   `docs/icon-design-spec.md` §13.1.
2. **Alternative for the 8 palette accents only:** use the existing darker row
   in `lib/theme/category_palette.dart` as the light-mode glyph colour. It is
   already in `tokens.json`'s sibling palette (no new colour), but its index
   order does not match `DesignTokens.category`, so an explicit semantic map
   would be needed — more code and more risk than fix 1.
3. **Do not lower the thresholds** and do not darken the tile itself: the tile
   is the saved colour at a fixed tint and is part of the Phase 4b contract.

## 5. Raw-colour inventory for Phase 5

Replaced with existing roles/tokens (no new role was needed):

| Where | Before | Now | Visual effect |
|---|---|---|---|
| `range_picker_dialog.dart` | `#181E1C`, `#8A9390`, `#1A0D11`, `Colors.white@8%`, `Colors.black@60%` | `card`, `textSecondary`, `onAccent`, `cardBorder`, `shadow@60%` | Dialog now follows light/dark; the light-mode headline was previously unreadable |
| `sync_screen.dart` linked glyph | `Colors.green` | `income` | Bright green → theme income green |
| `add_screen.dart` category delete badge | `#FFE5484D` + `Colors.white` | `expense` + `onAccent` | Badge follows the theme's expense role |
| `receipt_field.dart`, `entry_details_screen.dart` remove badge | `Colors.black@60%` | `shadow@60%` | Pixel-identical |
| `edit_home_screen.dart`, `edit_insights_screen.dart` drag shadow | `Colors.black@30%` | `shadow@30%` | Pixel-identical |
| `event_thread_card.dart` glyph lerp | `Colors.white` / `Colors.black` | `textPrimary` | Slight, listed in §1 old/new columns |
| `web_access_screen.dart` delete label | `Colors.red` | `expense` | Unreachable screen; follows the theme |
| QR plates / scanner / report letter (`qr_*`, `sync_screen`, `use_on_computer_screen`, `scan_screen`, `insight_report`) | `Colors.white`, `Colors.black54` | `DesignTokens.lightSurface`, `shadow@54%` | Pixel-identical; QR plates must stay white in both themes for scanning |

Deliberately kept (not theme roles — functional or stored data):

- `models.dart` `kColorChoices`, default category/event colours, `store.dart`
  accent presets and avatar ring swatches — stored/default values, never
  remapped.
- `theme/tokens.g.dart` — the generated source-of-truth output.
- `theme/category_palette.dart` — the eight named swatch keys the Edit sheet
  persists; data, not chrome.
- `character_avatar.dart` — approved fixed canvas art, identical in both themes.
- `event_share.dart` / `insight_report.dart` chart series and the fixed
  light-only share-report palette — reports are rendered in a fixed light
  theme (Phase 4b §13.6 left these out of scope).
- `insight_data.dart` `#607D8B` — legacy fallback for a stored colour.
- `Colors.transparent` everywhere — "no colour", not a colour choice.

## 6. Before / after screenshots

`build/visual_checks/phase5/<before|after>_<screen>_<light|dark>.png` for the
range dialog, linked Sync, Add-category delete badge (edit mode) and the event
thread card. Screens whose swap was pixel-identical need no visual comparison.
Capture is reproducible with
`flutter test test/phase5_colour_screenshots_test.dart
--dart-define=SHOT_TAG=before` (and `=after`).

## 7. Implemented rule: the glyph contrast floor (2026-12-10)

### Rule

`glyphColorOnTile(saved, tileBackground, brightness)` in
`lib/theme/palette.dart`:

1. If `contrastRatio(saved, tileBackground) >= 3.0`, return `saved` unchanged
   (exactly the same colour value).
2. Otherwise lerp `saved` toward `textPrimary` by the **smallest** amount that
   reaches a 3.1:1 target (binary search over 24 steps; 0.1 is a safety margin
   over the 3.0 requirement).
3. If even `textPrimary` cannot reach 3.1 on that background, return
   `textPrimary` (the most legible available value).

`tileBackground` is the actual painted fill from `AppIconTile.fillOf`, so the
ratio is measured against what the user really sees, not a guess.

Applied to saved-colour glyphs on their own tint: `CategoryTile`, Add's
category grid, Home's By-category slice tile, the entry-details hero,
`FormIconGrid` selected cell, `FormPreviewTile` (category/event/account),
event thread header, and Insights' mover row (against the card, since that row
has no tint). Never applied to tile fills, bars, charts, dots, swatches,
avatars, borders, emoji or stored values. The tests in
`test/glyph_contrast_floor_test.dart` assert (a) result >= 3.0, (b) exact
equality when the saved colour already passes, and (c) that the stored lists
and model values are never modified (the helper is pure).

### Per-colour before -> after contrast

Tile formulas: **direct14** = `saved@14%` over card; **blend16** =
`saved@16%` over `surfaceContainerHighest`.

#### Dark

| Colour | direct14 tile | before -> after | blend16 tile | before -> after |
|---|---|---|---|---|
| #EF6C00 | #312515 | 4.83 -> 4.83 | #4F3F2D | 3.29 -> 3.29 |
| #1565C0 | #122530 | 2.75 -> **3.10** | #2C3E4B | 1.94 -> **3.10** |
| #6A1B9A | #1E1A2A | 1.81 -> **3.10** | #393245 | 1.31 -> **3.10** |
| #C2185B | #2B1A21 | 2.82 -> **3.10** | #47313B | 2.01 -> **3.10** |
| #2E7D32 | #16281C | 3.03 -> 3.03 | #304135 | 2.11 -> **3.10** |
| #009688 | #0F2B28 | 4.08 -> 4.08 | #284542 | 2.82 -> **3.10** |
| #C62828 | #2B1C1A | 2.91 -> **3.10** | #483433 | 2.06 -> **3.10** |
| #FFA000 | #332D15 | 6.75 -> 6.75 | #51472D | 4.49 -> 4.49 |
| #795548 | #20221F | 2.44 -> **3.10** | #3C3B38 | 1.71 -> **3.10** |
| #3949AB | #17212D | 2.11 -> **3.10** | #313948 | 1.50 -> **3.10** |
| #827717 | #222718 | 3.36 -> 3.36 | #3D4030 | 2.32 -> **3.10** |
| #607D8B | #1D2828 | 3.47 -> 3.47 | #384143 | 2.39 -> **3.10** |
| #7BDCC0 | #213530 | 7.94 -> 7.94 | #3C514B | 5.22 -> 5.22 |
| #E7BC73 | #303125 | 7.47 -> 7.47 | #4D4B3F | 4.92 -> 4.92 |
| #8EA7F2 | #232E37 | 5.92 -> 5.92 | #3F4853 | 3.95 -> 3.95 |
| #BE9CEB | #2A2C36 | 6.04 -> 6.04 | #474652 | 4.02 -> 4.02 |
| #F2A092 | #312D29 | 6.65 -> 6.65 | #4F4744 | 4.41 -> 4.41 |
| #7FCBEA | #213335 | 7.33 -> 7.33 | #3D4E52 | 4.84 -> 4.84 |
| #EE9DB9 | #312C2F | 6.62 -> 6.62 | #4E464A | 4.39 -> 4.39 |
| #A8CF7F | #273326 | 7.46 -> 7.46 | #434E41 | 4.92 -> 4.92 |

**Dark: 10 of 20 colours adjusted; 16 of 40 glyph/tile pairs.**

#### Light

| Colour | direct14 tile | before -> after | blend16 tile | before -> after |
|---|---|---|---|---|
| #EF6C00 | #FDEADB | 2.64 -> **3.10** | #E0D1BD | 2.05 -> **3.10** |
| #1565C0 | #DEE9F6 | 4.69 -> 4.69 | #BDD0DC | 3.61 -> 3.61 |
| #6A1B9A | #EADFF1 | 7.30 -> 7.30 | #CBC4D6 | 5.53 -> 5.53 |
| #C2185B | #F6DFE8 | 4.65 -> 4.65 | #D9C3CC | 3.54 -> 3.54 |
| #2E7D32 | #E2EDE2 | 4.25 -> 4.25 | #C1D4C5 | 3.28 -> 3.28 |
| #009688 | #DBF0EE | 3.11 -> 3.11 | #BAD8D3 | 2.41 -> **3.10** |
| #C62828 | #F7E1E1 | 4.50 -> 4.50 | #D9C6C3 | 3.43 -> 3.43 |
| #FFA000 | #FFF2DB | 1.84 -> **3.10** | #E2D9BD | 1.45 -> **3.10** |
| #795548 | #ECE7E5 | 5.35 -> 5.35 | #CDCDC9 | 4.11 -> 4.11 |
| #3949AB | #E3E6F3 | 6.20 -> 6.20 | #C3CBD8 | 4.74 -> 4.74 |
| #827717 | #EEECDF | 3.84 -> 3.84 | #CED3C1 | 2.97 -> **3.10** |
| #607D8B | #E9EDEF | 3.70 -> 3.70 | #C9D4D3 | 2.87 -> **3.10** |
| #7BDCC0 | #EDFAF6 | 1.53 -> **3.10** | #CDE3DC | 1.21 -> **3.10** |
| #E7BC73 | #FCF6EB | 1.64 -> **3.10** | #DFDECF | 1.30 -> **3.10** |
| #8EA7F2 | #EFF3FD | 2.11 -> **3.10** | #D0DAE4 | 1.66 -> **3.10** |
| #BE9CEB | #F6F1FC | 2.07 -> **3.10** | #D8D8E3 | 1.63 -> **3.10** |
| #F2A092 | #FDF2F0 | 1.87 -> **3.10** | #E0D9D4 | 1.48 -> **3.10** |
| #7FCBEA | #EDF8FC | 1.67 -> **3.10** | #CEE0E2 | 1.32 -> **3.10** |
| #EE9DB9 | #FDF1F5 | 1.88 -> **3.10** | #E0D9DB | 1.48 -> **3.10** |
| #A8CF7F | #F3F8ED | 1.64 -> **3.10** | #D5E1D1 | 1.30 -> **3.10** |

**Light: 13 of 20 colours adjusted; 23 of 40 glyph/tile pairs.**

Bold numbers are adjusted glyphs. Every adjusted pair lands at 3.10-3.13:1;
every non-adjusted pair keeps the saved colour exactly.

### Screenshots

`build/visual_checks/glyph_floor/<before|after>_<screen>_<light|dark>.png` for
Home, Add expense, the Edit category sheet, Settings, an event card and
Insights, plus `swatch_strip` (all 20 colours, saved glyph beside the adjusted
glyph on the same 14% tile). Reproduce with
`flutter test test/glyph_floor_screenshots_test.dart --dart-define=SHOT_TAG=before`
(and `=after`).

### 2026-12-31: a higher floor in dark themes

With solid drawings the dark floor is 4.5:1, and a lifted colour lands at 4.6:1. The dark
table above shows the older 3:1 numbers. Light themes are unchanged.
