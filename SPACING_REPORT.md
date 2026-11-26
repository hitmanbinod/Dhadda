# Spacing & symmetry audit — Home refinement

Date: 2026-11-26. Scope: Home, Accounts bottom sheet, Add/Edit account sheet.
All values are logical dp. "Changed" means changed by this task; "kept" means
the existing value was already on the agreed scale or belongs to another
screen/component and was intentionally left alone.

## Source of truth

`lib/theme/tokens.dart` (`Spacing`, `Sizes`) and
`lib/theme/top_bar_tokens.dart` (`TopBarTokens`). No spacing literal was added
to a widget. New named constants:

| Constant | Value | Use |
|---|---|---|
| `Spacing.tapCompact` | 44 | compact tap target / header slot height |
| `Sizes.accountIcon` | 26 | bare account glyph in the header |
| `Sizes.accountTile` | 44 | account row tile and live preview |
| `Sizes.accountPickerTile` | 56 | icon/emoji picker tile |
| `Sizes.accountIconStroke` | 1.75 | Business rounded-square outline, selected picker border |

## Screen 1 — Home (`lib/screens/home_screen.dart`, shared `CollapsingTopBar`)

| Element / gap | Before | After | Status |
|---|---|---|---|
| Page side padding (left / right) | 20 / 20 (`Spacing.screen`) | 20 / 20 | kept — equal |
| Top bar horizontal padding | 18 / 18 | 20 / 20 (`TopBarTokens.horizontalPadding = Spacing.screen`) | changed — now matches page margin on all four tabs |
| Header slot height | intrinsic (~40, content-driven) | fixed 44 (`TopBarTokens.headerHeight`) | changed — title can no longer shift |
| Header top inset | 8 (`DesignTokens.homeHeaderTop`) | 8 | kept |
| Avatar → name | 12 (`DesignTokens.homeGap`) | 12 | kept |
| Name block → account icon | 8 | 8 (`Spacing.sm`) | kept |
| Account icon → 3-dots | 4 | 8 (`Spacing.sm`) | changed — 8dp grid |
| Header height | (none) | 44 | changed |
| Header → title gap | ~28 (derived from intrinsic header) | 24 (`TopBarTokens.headerToTitle`) | changed — fixed |
| Title block height | 40 | 48 (`TopBarTokens.titleLineHeight`) | changed — fixed row |
| Title → bar bottom | 16 expanded / 8 collapsed | 8 expanded / 4 collapsed | changed — centres the 48dp row |
| Bar bottom → first section | 24 | 16 (`TopBarTokens.titleToFirstSection`) | changed — title block bottom to Balance label is still 24 (8 + 16) |
| Section → section gap | 24 | 24 (`Spacing.xl`) | kept |
| Section heading → card | 12 | 12 (`Spacing.md`) | kept |
| Balance label → amount | 4 | 4 (`Spacing.xs`) | kept — label and amount move together |
| Balance "· Overspent" prompt | present when negative | removed | changed — label is only "Balance" |
| Stat label → value | 6 (token) | 6 (`homeSectionsStatsLabelGap`) | kept — generated component metric |
| Stat card vertical padding | 14 (token) | 14 (`homeSectionsStatsPadV`) | kept — generated component metric |
| Category bar / budget bar gaps | 3 / 6 (tokens) | unchanged | kept — chart metrics, not layout spacing |
| Today card label/value gaps | 2 (literal, ×5) | 4 (`Spacing.xs`) | changed — 8dp grid |
| Card insets (category, rhythm, budget, events) | 16/12/16/12 | unchanged (`Spacing.lg`/`Spacing.md`) | kept |
| List rows (Recent, budgets, categories) | 12 vertical / 14 horizontal | unchanged (`AppListRow`, `list.paddingV/H`) | kept |
| Account control tap area | 48×48 with a 40dp glyph | 44×44 (`Spacing.tapCompact`) with a 26dp bare glyph | changed |
| 3-dots tap area | 48×48 | 44×44 (`Spacing.tapCompact`) | changed |
| Profile tap area | intrinsic | 44 high | changed |

Vertical formula (expanded, identical on Home / History / Insights / Lent):
`8 (header top) + 44 (header) + 24 (gap) + 48 (title) + 8 (bottom) = 132`.
Collapsed: `4 + 48 + 4 = 56`. The title's y position cannot be affected by
the name, greeting or account icon because the header slot has a fixed height.

Symmetry checks: left/right gutters are 20 on every tab; the account control is
a bare accent glyph with a transparent 44×44 target and no tile, border or
fill; the faded header copy is paired with a live trailing copy so the Accounts
sheet opens at every scroll offset. Tap targets are all >= 44.

## Screen 2 — Accounts bottom sheet (`lib/widgets/account_switcher_sheet.dart`)

| Element / gap | Before | After | Status |
|---|---|---|---|
| Left / right padding | 16 / 16 | 16 / 16 (`accountSheetHorizontalPadding`) | kept — equal, on 8dp grid |
| Top / bottom padding | 12 / 24 + keyboard inset | unchanged | kept |
| Handle → title | 12 | 12 (`Spacing.md`) | kept |
| Title → first row | 8 | 8 (`Spacing.sm`) | kept |
| Row height | 64 | 64 (`accountSheetRowHeight`) | kept |
| Row tile | 40 | 44 (`Sizes.accountTile`) | changed |
| Row tile → name | 12 | 12 (`Spacing.md`) | kept |
| Row glyph | 20 | 26 (`Sizes.accountIcon`) | changed |
| Check colour | accent | coral (`colors.expense`) | changed (not spacing) |
| "All accounts" label | lower-case a | "All Accounts" | changed (not spacing) |
| Add row tile | 40 | 44 | changed |
| Sheet header/rows icon family | mixed painted + person/work | one Material set | changed (not spacing) |

All row tap targets are 64dp high; the icon tiles are 44dp. Hairline dividers
are 1dp borders, not spacing.

## Screen 3 — Add / Edit account sheet (same file)

| Element / gap | Before | After | Status |
|---|---|---|---|
| Left / right padding | 16 / 16 | 16 / 16 | kept — equal |
| Handle → title → editor | 12 / 12 | 12 / 12 (`Spacing.md`) | kept |
| Preview tile | none | 44×44 (`Sizes.accountTile`) | changed — live preview |
| Preview → name field | 12 | 12 (`Spacing.md`) | kept |
| Name → Icons/Emoji toggle | 12 | 12 (`Spacing.md`) | kept |
| Toggle → picker | 12 | 12 (`Spacing.md`) | kept |
| Icon grid | 6 columns, 40dp tiles | 5 columns, 56dp tiles (`Sizes.accountPickerTile`) | changed |
| Grid cross / main spacing | none | 8 / 8 (`Spacing.sm`) | changed — 8dp grid |
| Selected tile border | tinted fill | accent border, 1.75 (`Sizes.accountIconStroke`) | changed |
| Emoji field → picker row | none | 12 (`Spacing.md`) | added |
| Emoji tile spacing | none | 8 (`Spacing.sm`) | added |
| Save / Delete buttons | 48 min | 48 (`Sizes.minTap`) | kept |
| Editor to Save gap | 12 | 12 (`Spacing.md`) | kept |

Tap targets: icon/emoji tiles 56dp, toggle segments 48dp, Save/Delete 48dp.

## Left unfixed (with reason)

- `accountSheetHorizontalPadding` (16), `accountSheetTopPadding` (12) and
  `accountSheetBottomPadding` (24) remain generated tokens in `tokens.json`.
  They are equal left/right and already on the 8dp grid; changing the sheet
  gutter to 20 would require regenerating `tokens.g.dart`, `tokens.css` and
  the web parity contract for a value the task did not ask to move.
- Component metrics such as `homeGap` 12, `statsPadV` 14,
  `statsLabelGap` 6, `categoryBarGap` 3 and `budgetBarHeight` 6 are generated
  design tokens consumed by charts and cards on several tabs. They are not
  ad-hoc literals, and rewriting them would change non-Home screens, which is
  outside this task.
- Border/stroke widths (1, 1.5, 1.75) and icon glyph sizes (20, 22, 24) in
  unrelated components are not spacing and were not changed.
- History, Insights, Lent and Menu internals were not audited: the task limits
  the symmetry review to Home and the two account sheets. Their title row
  still follows the shared `TopBarTokens` geometry, so top/baseline alignment
  with Home is preserved.

## Popup consistency (follow-up)

`AppPopupMenu` / `AppPopupPanel` (`lib/widgets/popup_menu.dart`) are now the
single source for the Home 3-dots menu, the new Accounts popup and the
entry-details/receipt popups. `HomeMoreMenu` is a thin adapter that only
supplies items and callbacks. Verified identical:

| Property | Shared value | Before / change |
|---|---|---|
| Surface / border / radius | `colors.surface2` / `colors.cardBorder` / `menu.radius` 20 | unchanged |
| Shadow | `colors.shadow@0.45`, blur 32, y 16 | unchanged |
| Card width | `menu.width` 232 for all anchored menus | Home popup 224 → 232; entry details kept 232; `accountSheetMenuWidth` (232) now used as the same value |
| Panel padding | `menu.padding` 6 | unchanged |
| Row height | `menu.itemHeight` 48 | Accounts popup replaced 64dp sheet rows with 48dp popup rows |
| Row horizontal padding | `menu.itemPaddingX` 20 | was 12 in every menu; changed in `tokens.json` and re-synced |
| Icon-to-label gap | `menu.itemGap` 16 | was 12; changed in `tokens.json` and re-synced |
| Icon size | `menu.icon` 20 | Accounts glyph/emoji now 20 (was 26 in the sheet); 3-dots unchanged |
| Label | `AppType.body`, 15sp, w500; selected account w600 accent | shared |
| Divider | `colors.hairline`, 1dp, `menu.gap` 8 vertical padding | was 6; changed in `tokens.json` and re-synced |
| Scrim | `colors.shadow@0.18` over the whole screen, tap to dismiss | Home/entry popups had an invisible hit target; Accounts sheet used `shadow@0.58` |
| Entrance | `Motion.fast` token equivalent 180ms, easeOutCubic, 0.92→1 scale + fade | Accounts popup now uses the same animation instead of none/route |

Positioning is shared too: right-aligned clamped 16dp from either edge
(`Spacing.lg`), `menu.gap` 8 below the anchor button. The older entry-details
popups adopted the new row padding/gap/width and scrim automatically because
they already used `AppPopupMenu`.

Not migrated: `HistoryMenuCard` (`lib/widgets/history_filter_bar.dart`) is a
specialised, scrollable 200dp filter menu with 44dp rows, trailing check marks
and a route-based 0.6 barrier. It shares the 20dp corner radius but is a
different component contract; migrating it would change History behaviour,
which this task explicitly excludes. The centred `showPopupChooser` already
uses `AppPopupPanel`. Modal bottom sheets (Add/Edit account, range picker,
computer-trust sheets) are full sheets, not dropdowns, and were left alone.
