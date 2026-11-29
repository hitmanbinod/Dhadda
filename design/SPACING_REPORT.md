# Spacing & symmetry audit — Home + Accounts + Avatar refinement

Date: 2026-11-26. Scope: Home, popup menus, Add/Edit account sheet,
Account & avatar sheet. All values are logical dp. "Changed" means changed by
this refinement; "kept" means it was already on the 8dp scale or belongs to a
component outside this scope.

## Source of truth

`lib/theme/app_spacing.dart` (`AppSpacing`) is the one constants file for the
new layout values. `lib/theme/tokens.dart` (`Spacing`, `Sizes`, `Radii`) keeps
its established short names but now reads its values from `AppSpacing`.
`lib/theme/top_bar_tokens.dart` (`TopBarTokens`) derives the shared bar height
from the same constants, and `design/tokens.json` -> `lib/theme/tokens.g.dart`
feeds the generated component metrics. No new ad-hoc layout number was added
to a widget.

| Constant | Value | Use |
|---|---|---|
| `AppSpacing.page` | 20 | page / top-bar gutter / sheet side padding |
| `AppSpacing.sectionGap` | 24 | section-to-section gap |
| `AppSpacing.headingToCard` | 12 | heading-to-card gap |
| `AppSpacing.labelToValue` | 4 | label-to-value gap |
| `AppSpacing.headerTop` | 32 | header top inset |
| `AppSpacing.header` | 44 | fixed header row |
| `AppSpacing.headerToTitle` | 24 | header-to-title gap |
| `AppSpacing.titleRow` | 48 | fixed month-title row |
| `AppSpacing.titleToFirstSection` | 8 | title row to first section (16 total with the bar's 8dp bottom) |
| `AppSpacing.insightGap` | 8 | amount-to-comparison, divider padding |
| `AppSpacing.popupEdge` | 16 | popup right gutter / row radius |
| `AppSpacing.popupPadding` | 8 | vertical card padding |
| `AppSpacing.popupRow` | 48 | popup row height |
| `AppSpacing.popupInset` | 20 | popup horizontal padding |
| `AppSpacing.popupIconGap` | 16 | popup icon-to-label gap |
| `AppSpacing.previewTile` | 64 | live preview / avatar preview |
| `AppSpacing.pickerTile` | 56 | icon/emoji/character tile |
| `AppSpacing.pickerGap` | 12 | grid gap |
| `AppSpacing.searchHeight` | 44 | emoji search field |
| `AppSpacing.pageDotsHeight` | 24 | picker dot row |
| `AppSpacing.tapTarget` | 44 | minimum tap target |
| `AppSpacing.ringGap` | 3 | intentional component metric between the selected character ring and its art |

## Screen 1 — Home (`lib/screens/home_screen.dart`, shared `CollapsingTopBar`)

| Element / gap | Before | After | Status |
|---|---|---|---|
| Page / top-bar side padding | 20 / 20 | 20 / 20 (`AppSpacing.page`) | kept — equal on all tabs |
| Header top inset | 8 (`home.headerTop`) | 32 | changed — header sits slightly lower |
| Header row height | 44 | 44 (`AppSpacing.header`) | kept — fixed |
| Avatar → name | 12 | 12 | kept |
| Name block → account glyph | 8 | 8 | kept |
| Account glyph → dots | 8 | 8 | kept |
| Header → month title | 24 | 24 | kept — title y is identical on every tab |
| Month title row | 48 | 48 (`AppSpacing.titleRow`) | kept — fixed row, not content-driven |
| Title row → Balance label | 24 (8 + 16) | 16 (8 + 8) | changed — spec's 16dp |
| Balance label → amount | 4 | 4 (`AppSpacing.labelToValue`) | kept |
| Amount → comparison line | — | 8 (`AppSpacing.insightGap`) | added |
| Comparison arrow | — | 14 | added — glyph size, not spacing |
| "Overspent" prompt | removed earlier | still absent | kept |
| Balance → Stats card | 24 | 24 (`AppSpacing.sectionGap`) | kept |
| Stats card → Recent heading | 24 | 24 | kept |
| Section heading → card | 12 | 12 (`AppSpacing.headingToCard`) | kept on all seven Home sections |
| Account tap target | 44×44 bare 26dp glyph | unchanged | kept — no tile/border/background |
| Dots tap target | 44×44 | unchanged | kept |

Expanded bar: `32 + 44 + 24 + 48 + 8 = 156`; collapsed `4 + 48 + 4 = 56`;
collapse range 100, snap at 45 (45%). The title's y position cannot drift with
the name, greeting or account icon because the header slot is fixed. Home's
header shows only the bare greeting (`Good afternoon`) plus the name, and the
comparison wording lives in one constant set in
`lib/widgets/spend_comparison.dart`.

## Screen 2 — popup menus (`lib/widgets/popup_menu.dart`)

`AppPopupMenu` / `AppPopupPanel` remain the single anchored-popup component:
the Home 3-dots menu, the Home account picker, HomeMoreMenu and the
entry-details/receipt menus all use them.

| Property | Value | Status |
|---|---|---|
| Card surface / border / radius | surface2 / 1dp `cardBorder` / 20dp | kept |
| Shadow | `colors.shadow` 45%, blur 32, y 16 | kept |
| Card width | 232 | kept |
| Card vertical padding | 6 | **changed to 8** (`menu.padding`) |
| Row height | 48 | kept |
| Row horizontal padding | 20 | kept |
| Icon-to-label gap | 16 | kept |
| Icon / label | 20dp / 15sp, w500 (w600 accent when selected) | kept |
| Divider padding | 8 | kept |
| Scrim | 18% | **changed to 35%** (`menu.scrimAlpha`) |
| Edge gutter / anchor gap | 16 / 8 | kept — now right-aligned to the edge for every anchored menu |

Rows have a transparent 48dp tap surface with a subtle pressed fill; taps use
light haptics and long-presses a slightly stronger one. Account icons are
always neutral (`textSecondary`) — accent is limited to the selected label,
primary buttons and selected tile borders.

## Screen 3 — Add/Edit account sheet (`lib/widgets/account_switcher_sheet.dart`)

| Element / gap | Before | After | Status |
|---|---|---|---|
| Side padding | 16 (generated token) | 20 (`AppSpacing.page`) | changed — matches Home and the avatar sheet |
| Top / bottom padding | 12 / 24 + keyboard inset | unchanged | kept |
| Handle → title → editor | 12 / 12 | 12 / 12 | kept |
| Live preview tile | 44 | 64 (`AppSpacing.previewTile`) | changed |
| Preview → name field | 12 | 12 | kept |
| Name → Icons/Emoji switch | 12 | 12 | kept |
| Switch → picker | 12 | 12 | kept |
| Picker grid | one 10-icon grid, 8dp gaps | three 10-tile pages, 12dp gaps | changed |
| Icon tile | 56 | 56 (`AppSpacing.pickerTile`) | kept |
| Selected tile border | accent fill + 1.75 border | accent border only | changed — glyph stays neutral |
| Emoji picker | text field + `Wrap` | 44dp search field + paged/searchable grid | changed |
| Emoji glyph | 24 | 26, centred, `maxLines: 1` | changed — no clipping |
| Page dots | — | 24dp row, active dot 16 vs 4 | added |
| Save / Delete / Create | 48 min | 48 min | kept |
| Editor → footer | 12 | 12 | kept |

The sheet is wrapped in `SingleChildScrollView` with
`MediaQuery.viewInsetsOf(context).bottom` in its bottom padding, so the search
field's keyboard cannot hide the grid or the Create button.

## Screen 4 — Account & avatar sheet (`lib/widgets/account_avatar_sheet.dart`)

| Element / gap | Before | After | Status |
|---|---|---|---|
| Container | plain `AlertDialog` | 28dp top-radius modal sheet with handle | changed |
| Side padding | 16 (dialog inset) | 20 (`AppSpacing.page`) | changed — equal left/right |
| Handle → title | 12 | 12 | kept |
| Title → preview | 12 | 12 | kept |
| Preview avatar / ring | 56, no ring | 88 with 2dp accent ring | changed |
| Preview → name | — | 4 (`AppSpacing.labelToValue`) | added |
| Name → segmented switch | 12 | 12 | kept |
| Segments | 2 (Minimal/Classic) | 4 (Initial/Character/Emoji/Photo) | changed |
| Character grid | — | 4 columns, 64dp tiles, 12dp gaps | added |
| Selected character ring offset | — | 3 (`AppSpacing.ringGap`) — documented non-8dp component metric | added |
| Ring swatches | — | 6 × 32dp, 8dp gaps | added |
| Footer | Cancel / Save | Cancel / accent Save | kept |
| Tap targets | 48 | >= 44 everywhere | kept |

## Left unfixed (with reason)

- `AppSpacing.ringGap` is 3dp because the brief explicitly specifies a 3dp
  gap between a selected character's accent ring and its artwork. It is a
  component metric, not a layout gap.
- Generated component metrics (`statsPadV` 14, `statsLabelGap` 6,
  `homeGap` 12, `accountSheetTopPadding` 12, `accountSheetBottomPadding` 24,
  `menuIcon` 20, `menuItemRadius` 14, etc.) were kept: they are shared by
  charts/cards on other tabs or are icon/stroke sizes rather than spacing.
- Border widths (1, 1.5, 1.75, 2) and icon glyph sizes (14, 20, 22, 26) are
  not spacing and were not rounded.
- The old payment-method `AccountsScreen`, History, Insights and Lent were
  not restyled: the task limits the audit to the four screens above. Their
  title row still follows the shared `TopBarTokens`, so tab baselines align.
- `HistoryMenuCard` is a specialised, scrollable filter menu with its own
  contract; migrating it would change History behaviour, which is out of scope.

## Popup consistency

All anchored menus share `AppPopupMenu` -> `AppPopupPanel`:

| Property | Shared value | Change |
|---|---|---|
| Surface / border / radius | surface2 / 1dp / 20dp | unchanged |
| Shadow | 45% `colors.shadow`, blur 32, y 16 | unchanged |
| Width | 232 | unchanged |
| Vertical padding | 8 | 6 -> 8 |
| Row height / horizontal padding | 48 / 20 | unchanged |
| Icon-to-label gap / icon / label | 16 / 20dp / 15sp | unchanged |
| Divider padding | 8 | unchanged |
| Scrim | 35% black, tap to dismiss | 18% -> 35% |
| Placement | right edge 16dp from screen edge, 8dp under the anchor | account picker was a bottom sheet; now identical to the dots menu |
| Entrance | 180ms scale 0.92 -> 1 + fade | unchanged |

`setLocal` of the standalone PWA was not changed: its settings renderer is a
user-modified file in this checkout. The LAN payload now carries account
`iconType`/`iconValue`/`sortOrder` and the avatar settings, and the PWA
displays the saved emoji/initial in its avatar slots.
