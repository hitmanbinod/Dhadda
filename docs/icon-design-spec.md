# Icon design spec — the Account / Avatar reference (code-verified)

**Phase 0 baseline, verified read-only at `f4ac90c` on 2026-11-30.** Every
number in §1–§12 is read from that source, not from a mock or a proposal. Where
the task brief disagreed with the code, the disagreement was recorded in §11
instead of being silently resolved. **§13 is the final Phase 4b status** — it
supersedes the baseline where they differ; the baseline is kept for audit.

## Replaced drawings (2026-12-31)

The drawings and weights below are history: every icon now comes from Dhadda's own
set. The rules are in `docs/DESIGN_SYSTEM.md` under "Icons". Tile sizes, corners and
tints below still hold.

## Final status (2026-12-03)

Phases 1–4b are applied on `feat/icon-consistency`. The two Phase 4b commits
are `3e4de3b` (tiles) and `92cd2aa` (glyphs). See §13 for the final geometry,
tint rules, exceptions and glyph decisions.

Sources: `lib/widgets/account_icon.dart`, `lib/models.dart`,
`lib/widgets/form/form_sections.dart`, `lib/widgets/form/form_sheet.dart`,
`lib/widgets/account_switcher_sheet.dart`, `lib/widgets/account_picker_menu.dart`,
`lib/widgets/emoji_picker.dart`, `lib/widgets/category_icon.dart`,
`lib/widgets/category_tile.dart`, `lib/widgets/profile_avatar.dart`,
`lib/widgets/character_avatar.dart`, `lib/theme/tokens.dart`,
`lib/theme/tokens.g.dart`, `lib/theme/palette.dart`, `lib/theme/app_spacing.dart`.

---

## 1. Glyph language — `AccountIcon` (`lib/widgets/account_icon.dart`)

- **Style:** bare Material glyph, **no tile, fill or border** around the control.
- **Weight:** every font glyph uses `weight: 400`. `kAccountIconAll` (`'all'`) is the
  exception in kind, not weight: it is our own drawing
  (`assets/icons/account_all.svg` on the web; `AccountAllGlyph` paints the same
  path on the phone), in the same square box as an `Icon`. No `strokeWidth` is set on
  font glyphs.
- **Sizes:** default `size = Sizes.accountIcon = 26dp`.
  - Header / account switcher: 26dp (`account_icon.dart:21`, `account_picker_menu.dart:53,59`).
  - Menu rows: 20dp via `DesignTokens.menuIcon = 20` (`account_picker_menu.dart:98,106`).
  - Picker rows: 20dp via `DesignTokens.accountSheetIcon = 20` (`picker_sheet.dart:152,210`).
  - Account editor icon picker: 26dp (`account_switcher_sheet.dart:459`).
  - Form icon grid: 26dp (`form_sections.dart:194`).
  - Live preview: `26 * 1.6 = 41.6dp` (`form_sections.dart:318,325`).
- **Colour:** `color ?? AppColors.of(context).textSecondary`
  (dark `#8E9E99`, light `#5C6B67`). Glyphs are neutral by design; the accent
  is reserved for labels and selection chrome. Selection in a menu is an
  accented label, not an accented glyph.
- **Rendering:** `SizedBox.square(dimension: size)` → `Center` → `Icon` wrapped
  in `Semantics(label: semanticLabel ?? 'Account icon')`.
- **Unknown key:** `accountIconDataForKey(key)` returns `null` and the widget
  falls back to `Icons.account_balance_wallet_outlined` (same edge length).
- **Special keys:** `kAccountIconPersonal`, `kAccountIconBusiness` and
  `kAccountIconAll` are resolved before the page lookup. Keys beginning `code:`
  are legacy: the code point is matched against `kIconChoices`; an unmatched
  code point also renders the wallet fallback while the stored value is kept.

### `kAccountIconPages` (`lib/models.dart:363-412`)

50 stable string keys, 5 pages × 10, in this exact order:

| Page | Keys → glyphs |
|---|---|
| 1 | `wallet`→`account_balance_wallet_outlined`, `card`→`credit_card`, `toll`→`toll_outlined`, `receipt`→`receipt_long_outlined`, `rupee`→`currency_rupee`, `bar_chart`→`bar_chart`, `trending_up`→`trending_up`, `payments`→`payments_outlined`, `percent`→`percent`, `calculate`→`calculate_outlined` |
| 2 | `cart`→`shopping_cart_outlined`, `coffee`→`coffee_outlined`, `restaurant`→`restaurant_outlined`, `car`→`directions_car_outlined`, `flight`→`flight_outlined`, `school`→`school_outlined`, `gift`→`card_giftcard_outlined`, `ticket`→`confirmation_number_outlined`, `bolt`→`bolt_outlined`, `monitor_heart`→`monitor_heart_outlined` |
| 3 | `phone`→`phone_android_outlined`, `wifi`→`wifi`, `shield`→`shield_outlined`, `book`→`menu_book_outlined`, `bus`→`directions_bus_outlined`, `build`→`build_outlined`, `key`→`key_outlined`, `music`→`music_note_outlined`, `fitness`→`fitness_center_outlined`, `beach`→`beach_access_outlined` |
| 4 | `all`→`account_balance` (weight 700), `personal`→`person_outline_rounded`, `business`→`work_outline_rounded`, `home`→`home_outlined`, `favorite`→`favorite_border`, `star`→`star_border`, `track_changes`→`track_changes`, `schedule`→`schedule`, `eco`→`eco_outlined`, `auto_awesome`→`auto_awesome_outlined` |
| 5 | `bank`→`account_balance_outlined`, `savings`→`savings_outlined`, `shop`→`storefront_outlined`, `family`→`family_restroom_outlined`, `office`→`business_center_outlined`, `property`→`real_estate_agent_outlined`, `exchange`→`currency_exchange_outlined`, `farm`→`agriculture_outlined`, `shares`→`show_chart_outlined`, `lending`→`handshake_outlined` |

`kAccountIconChoices` is the flat, unmodifiable lookup built from those five
pages. Selections are stored as the **string key**; recents are reordered by
`orderedAccountIconKeys(recent)` (recent keys first, de-duplicated).

## 2. Form-sheet icon grid — `FormIconGrid` (`lib/widgets/form/form_sections.dart`)

- 6 columns; `crossAxisSpacing = mainAxisSpacing = Spacing.md = 12dp`.
- `formIconsPerPage = 12`; cell `formIconCell = 48dp`; radius
  `formIconTileRadius = 14dp`; pager cell size 48dp.
- **Selected state:** string equality `choice.key == selectedKey`.
  Selected fill = `Color.alphaBlend(tint.withValues(alpha: 0.22),
  Theme.of(context).colorScheme.surfaceContainerHighest)`; unselected fill =
  `Colors.transparent`. Selected glyph colour = `tint`, unselected =
  `colors.textSecondary`.
- **Weight:** 400 for font glyphs; the `'all'` cell draws `AccountAllGlyph`;
  glyph size = `Sizes.accountIcon = 26dp`.
- **Keys:** `Key('$keyPrefix-${keyForWidget?.call(key) ?? key}')`; `keyPrefix` is
  `account-icon` for accounts, `form-icon` for categories/events. For
  categories/events the key is `'code:<codePoint>'` and the widget key strips
  the `code:` prefix.
- The caller supplies `tint` = chosen stored colour, or `AppColors.accent` when
  no colour is chosen (`form_sheet.dart:541-543,508-510`).

## 3. Live preview tiles — two different implementations exist

| | Category / event / payment sheets (`FormPreviewTile`) | Account editor (`account_switcher_sheet._previewTile`) |
|---|---|---|
| Size | `formPreviewSize = 60dp` | `AppSpacing.previewTile = 64dp` |
| Radius | `formPreviewRadius = 16dp` | `DesignTokens.accountSheetTileRadius = 12dp` |
| Fill | `Color.alphaBlend(tint@0.16, scheme.surfaceContainerHighest)` | `colors.accent.withValues(alpha: DesignTokens.accountSheetTileFillAlpha = 0.12)` (raw alpha, no blend) |
| Glyph | `Icon(...)`, or `AccountIcon(...)` when an account/emoji; size `26 * 1.6 = 41.6dp`; colour `tint` | `AccountIcon(...)`, default 26dp; colour `colors.textSecondary` (neutral) |

Both are centred with no border. For emoji the glyph path goes through
`AccountIcon`, so the emoji font size is `size * 0.92` (38.27dp in the 60dp tile).

## 4. Colour swatches — `FormColourSwatches` (`form_sections.dart:204-281`)

- 6 columns; `crossAxisSpacing = mainAxisSpacing = Spacing.sm = 8dp`.
- `formSwatchSize = 36dp` circle inside a `formSwatchTarget = 48dp` `InkWell`.
- Selected: `Border.all(width: 2, color: colors.textPrimary)`; unselected: no border.
- Values are the 12 `kColorChoices` hexes in `lib/models.dart:46-59`
  (`#EF6C00 #1565C0 #6A1B9A #C2185B #2E7D32 #009688 #C62828 #FFA000
  #795548 #3949AB #827717 #607D8B`); `selected == 0` means "use app default"
  and leaves every swatch unselected.

## 5. Emoji handling

- `kEmojiPages` (`emoji_picker.dart:9`) has exactly 8 pages × 10 (pages 1-4 unchanged, 5-8 added):
  `🚀 💎 🌟 🎯 💰 🏆 💼 🏦 💳 🏠` / `🦊 🐼 🐧 🦉 🐢 🐨 🐰 🐻 🦁 🐬` /
  `🛒 ✈️ 🚗 ☕ 🎁 🎓 🏥 🎬 📚 🛍️` / `🌴 🎨 🎮 🧾 🪙 📈 🏢 🌈 🍀 ⚡` /
  `💵 💸 🏧 📊 📉 🧮 💹 🤑 🪪 🔖` / `🍛 🥟 🍜 🍕 🍔 🍰 🧃 🍺 🥬 🍎` /
  `🏡 💡 🚰 🔥 📶 📱 🧺 🛠️ 🛋️ 🧹` / `🚕 🛵 ⛽ 🚌 💊 🩺 🎟️ 👕 💇 🛕`.
  `orderedEmoji(recent)` puts recent emoji first, de-duplicated; `_paged`
  re-slices into pages of 10.
- `EmojiPicker`: 5 columns, `AppSpacing.pickerTile = 56dp` cells, gap
  `AppSpacing.pickerGap = 12dp`, radius `Radii.icon = 10dp`. Selected cell gets
  `Border.all(color: AppColors.accent, width: Sizes.accountIconStroke = 1.75dp)`.
  Emoji are `Text(emoji, maxLines: 1, textAlign: center,
  TextStyle(fontSize: 26, height: 1))`; **not tinted** by the theme.
- `AccountIcon` emoji: `singleAccountEmoji(iconValue)` keeps exactly one
  user-perceived character (`trimmed.characters.first`); `Text(fontSize:
  size * 0.92, height: 1)`, no colour override.
- `CategoryIcon` (`category_icon.dart`): emoji from `CategoryEmoji.of(category.id)`
  rendered as `Text(fontSize: size, height: 1, decoration: TextDecoration.none)`;
  the caller's colour is **not** applied to emoji. Without emoji it renders
  `Icon(category.iconData, size: size, color: color)` at the saved code point.
- `ProfileAvatar` emoji: `Text(fontSize: size * 0.5, height: 1)`.

## 6. Avatars

- `ProfileAvatar`: default `size = 44dp`; container is a circle filled with
  `ringColor @ 18%` (`withValues(alpha: 0.18)`) and a 2dp ring from
  `ExpenseStore.avatarRingColors` (default coral `#F4A091`). Four styles:
  `initial` (fontSize `size * 0.4`, weight 700, `colors.textPrimary`, default
  `D`), `emoji` (`size * 0.5`), `photo` (`ClipOval` + `BoxFit.cover`) and
  `character` (delegates to `CharacterAvatar`, no wrapper transform).
  `showRing: false` is used in the sheet preview to avoid a double ring.
- Header avatars: `DesignTokens.homeAvatar = 40dp` inside a 48dp tap
  (`Sizes.minTap`); the collapsing top bar uses a 56dp unscaled tap that is
  ~49dp after its 0.88 trailing scale.
- `CharacterAvatar`: 16 fixed code-drawn characters, 2 pages of 8
  (`kCharactersPerPage = 8`); 64×64 drawing space uniformly scaled by
  `size / 64`, clipped to a circle, with one `translate(0, 2)` for optical
  centring; fills/strokes use fixed hexes from `character_avatar.dart:13-29`
  and are identical in light and dark.

## 7. Tile and container inventory (all current values)

| Container | Size | Radius / shape | Fill | Glyph | Colour |
|---|---|---|---|---|---|
| Form icon grid cell | 48dp | 14dp | selected `alphaBlend(tint@22%, surfaceContainerHighest)`, else transparent | 26dp | tint selected / TS |
| Form preview tile | 60dp | 16dp | `alphaBlend(tint@16%, surfaceContainerHighest)` | 41.6dp | tint |
| Account editor preview | 64dp | 12dp | accent@12% (raw alpha) | 26dp | TS |
| Account editor icon cell | 56dp | 10dp | selected 1.75dp accent border, else none | 26dp | TS |
| Emoji cell | 56dp | 10dp | selected 1.75dp accent border, else none | 26sp text | native |
| Account-sheet row tile | 40dp | 12dp | accent@12% (raw alpha) | 20dp | TS; check 20dp accent |
| Picker-sheet tile (`picker_sheet.dart`) | 40dp | 12dp | accent@12% (raw alpha) | 20dp | TS |
| Settings badge (`menu_screen.dart`) | 36dp | 10dp | tint@14% | 19dp | accent tint |
| Summary tile (`lent_screen.dart`) | 40dp | 12dp | tone@12% | 20dp | income / expense |
| Category tile (`CategoryTile`) | 36dp default (Home rows 32dp) | `Radii.icon = 10dp` | saved colour@14% (`withValues`) | 19dp default (Home 17dp) | saved category colour |
| Event header tile | 36dp | 10dp | saved colour or accent @18/25% | 20dp | lerped white (dark) / black (light) |
| Event row tile | 32dp | 10dp | same tint family | 18dp | same |
| Empty-state circle | 44dp | circle | accent@8% (raw alpha) | 20dp | TS |
| Share trigger circle | 34dp | circle | `surface2` → `selectedFill` | 18dp | TP → accent |
| Add FAB | 64dp | circle | accent + shadow blur 18 / y6 | 28dp | `onAccent` |
| Payment method tile (Add) | 72dp | 16dp, 1.5dp border | selected accent border / neutral border | 24dp | accent selected else TP |
| Phone nav icons | 24×24 SVG, drawn at 22dp | 1.8dp stroke, round cap/join | none | `ColorFilter.srcIn`: TS → accent | — |
| Wide `NavigationRail` icons | 22dp (`Sizes.navIcon`) | none | none | outlined idle / filled selected | TS / accent |

Event thread line: 2dp rounded, drawn **only in gaps**, `Color.alphaBlend(tint
@35% dark / 25% light, card)`.

## 8. Colour roles and blend mechanics

- Roles are `AppColors extends ThemeExtension` in `lib/theme/palette.dart`,
  read with `AppColors.of(context)`. Dark Ink / light Paper:
  `background #0B100F / #F5F3EE`, `card #121A18 / #FFFFFF`,
  `surface2 #18221F / #EFEDE7`, `textPrimary #ECF3F0 / #14201D`,
  `textSecondary #8E9E99 / #5C6B67`, `onAccent #04201A / #FFFFFF`,
  `expense #F2A092 / #B84B3C`, `income #8FD3A9 / #23784A`,
  `warn #E9C27A / #8A6411`, `lent #A9A6F0 / #5B57C9`,
  `track #1AFFFFFF / #14000000`, `field #12FFFFFF / #0D000000`,
  `selectedFill #24FFFFFF / #1414201D`, `hairline/cardBorder #0FFFFFFF /
  #1414201D`, `shadow #59000000` in both.
- **Accent is seed-derived**: `AppColors.resolve` uses
  `ColorScheme.fromSeed(seedColor: seed, brightness: brightness)` and replaces
  `accent` / `onAccent` with `scheme.primary` / `scheme.onPrimary`. The static
  `#7BDCC0 / #0E8C76` are fallbacks, not guaranteed runtime values.
- Two different tint mechanics coexist: **alpha blend over
  `scheme.surfaceContainerHighest`** (form grid 22%, form preview 16%) and
  **raw alpha on the role colour** (account preview 12%, settings 14%,
  category tile 14%, empty state 8%). They produce different colours in light
  and dark mode.
- Stored category/event colours are `Color(savedInt)` and are never remapped;
  `CategoryTile` uses `color.withValues(alpha: 0.14)` in both themes.

## 9. Payment / menu glyph helpers (current, not yet unified)

- `paymentIconForType()` (`payment_icon.dart`): cash→`money_outlined`,
  bank→`account_balance_outlined`, card→`credit_card_outlined`,
  wallet→`account_balance_wallet_outlined`, other→`account_circle_outlined`,
  default→`money_outlined`.
- `menuPaymentIcon()` (`menu_icons.dart`): same mapping plus
  `ewallet` treated as `wallet`. Both fall back to `money_outlined` for unknown
  types. `menuBankAllIcon = Icons.account_balance` (bold, account concept only).
- `menuAllIcon = grid_view_outlined`, `menuReceiptIcon = receipt_long_outlined`,
  `menuExpenseIcon = trending_down`, `menuIncomeIcon = trending_up`,
  `menuAddIcon = add` (unused in `lib/`).

## 10. Concepts that do **not** exist in the code today

`AppIcons`, `AppIcon`, `AppIconTile`, `kCategoryIconPages`,
`upgradeLegacyIcon()` and any icon token class with micro/chip/row/nav/hero
sizes are **not present** at this commit. They are proposals for later phases,
not part of this spec.

## 11. Contradictions inside the reference (code vs code / code vs docs)

1. **Stroke width documented but unused.** `Sizes.accountIconStroke = 1.75`
   and `accountIconStrokeWidth()` (1.75, bank 2.5) exist and `DESIGN_SYSTEM.md`
   says "outlined strokes are 1.75dp (All Accounts bank 2.5dp)", but
   `AccountIcon` never sets a stroke width: it uses font weight 700/400.
   `accountIconStrokeWidth()` has no caller. The only live 1.75dp stroke is the
   selection border on `EmojiPicker` and the account editor icon cells.
2. **"Outlined glyph family" is not all outlined.** `kAccountIconPages`
   contains filled defaults: `card`→`credit_card`, `rupee`→`currency_rupee`,
   `bar_chart`→`bar_chart`, `trending_up`→`trending_up`, `percent`→`percent`,
   `wifi`→`wifi`, `track_changes`→`track_changes`, `schedule`→`schedule`.
3. **Neutral glyph rule is broken in the form components.** `account_icon.dart`
   and `DESIGN_SYSTEM.md` say account icons never use the accent, yet
   `FormIconGrid` paints the selected glyph in `tint` (the accent when no colour
   was chosen) and `FormPreviewTile` paints its glyph in `tint` too. The
   account editor's own preview/picker keep glyphs neutral.
4. **Two different icon grids.** `FormIconGrid` (48dp/14dp/22% fill/tint glyph,
   6×12 per page) vs `account_switcher_sheet._iconPicker`
   (56dp/10dp/1.75dp accent border/neutral glyph, 5×10 per page).
5. **Two different live preview tiles.** 60dp/16dp/16% blend/tinted 41.6dp
   glyph vs 64dp/12dp/12% raw alpha/neutral 26dp glyph. `AppSpacing.previewTile
   = 64` claims to be "the live preview tile" but `formPreviewSize = 60`.
6. **Two different account-sheet row tiles.** `picker_sheet.dart` uses 40dp/12dp
   accent@12% raw; `account_picker_menu.dart` uses bare 20dp `AccountIcon` rows.
7. **Container-shape spread.** 32/36/40/44/48/56/60/64/72dp tiles with radii
   10/12/14/16/circle; no single token covers them. `DESIGN_SYSTEM.md` lists
   "icon tile 36" while the form grid uses 48.
8. **Payment helper comments disagree with their code.** `payment_icon.dart`
   says the bank glyph "belongs to ledger accounts — never to an unspecified
   payment method", but its own `'bank'` case uses `account_balance_outlined`;
   `menu_icons.dart` says the e-wallet icon is "the app's account 'all' glyph",
   but the code uses `account_balance_wallet_outlined`.
9. **Selection border widths differ.** 1.75dp accent (emoji picker, account
   editor cells) vs 2dp `textPrimary` rings (colour swatches, avatars) vs no
   border with 22% fill (form grid).
10. **Two default sizes for the same concept.** Account glyph is 26dp in the
    header and picker but 20dp in menu/picker rows; expense-detail app-bar icons
    are 24dp while other app bars use 22dp (`DESIGN_SYSTEM.md` "nav icon 22").

## 12. Cross-check for Phase 1 (rule 7 — brief vs this spec)

The supplied `lib/theme/app_icons.dart` text was **not** applied. It disagrees
with the verified reference in these places; these need an owner decision, not
a silent choice:

- It describes "outlined glyphs … `_rounded` for plain shapes", but the
  reference glyphs are variable-weight Material icons (400/700) and several
  approved account glyphs are filled (§11.2). `back = arrow_back_rounded`,
  `more_vert_rounded`, `close_rounded`, `add_rounded`, `check_rounded` etc.
  replace the currently used filled `arrow_back`, `more_vert`, `close`, `add`,
  `check`. Expense details currently uses 24dp for back/edit, other app bars 22dp.
- Its `paymentIcon()` changes cash from `money_outlined` to `payments_outlined`,
  drops the existing `'other' → account_circle_outlined` alias from **both**
  old helpers, adds `credit`/`debit`, and uses `category_outlined` as the
  default. The brief says to "keep the alias handling from both"; the supplied
  code does not.
- `kCategoryIconPages` offers `local_cafe_outlined` for the coffee concept, but
  the supplied `_legacyUpgrade` maps legacy `Icons.coffee` to `coffee_outlined`.
  If Phase 2 compares selection by `upgradeLegacyIcon(stored).codePoint`, old
  coffee categories will not match the new page tile (two different code
  points). All 23 other legacy entries map to glyphs present in the new pages.
- The proposed token sizes (glyphs 14/16/20/22/26; tiles 32/40/64) do not cover
  live reference values: glyphs 17/18/19/24/28/41.6 and tiles 36/44/48/56/
  60/72. The brief also says "tile sizes and radii taken from the spec", while
  this spec records several conflicting tile styles (§11.4-7).
- The brief calls the `account_balance_outlined` bank glyph a *payment* glyph
  and the bold `account_balance` glyph "All Accounts". That matches code; the
  comment in `payment_icon.dart` does not (§11.8).
- `upgradeLegacyIcon()` only maps the 24 filled `kIconChoices` code points;
  `CategoryIcon` currently renders the saved glyph verbatim with no upgrade,
  and the form grid selects by the literal `'code:<codePoint>'` string.

---

## 13. Final Phase 4b spec (applied 2026-12-03)

This section is the authority after Phase 4b. §1–§12 remain the verified Phase 0
baseline and are not edited; values below supersede them where they differ.

### 13.1 Canonical geometry and tint rules (`lib/theme/icon_tokens.dart`)

| Style | Size | Radius | Fill |
|---|---|---|---|
| `AppIconTiles.small` | 32dp | 10dp | 14% direct |
| `AppIconTiles.medium` | 40dp | 12dp | 14% direct |
| `AppIconTiles.large` | 64dp | 16dp | 16% `alphaBlend` over `surfaceContainerHighest` (the `FormPreviewTile` rule) |

"Direct" means `tint.withValues(alpha:)`; "alphaBlend" means
`Color.alphaBlend(tint@alpha, surfaceContainerHighest)`. Both mechanics still
coexist by design; large alone uses the blend. Every canonical tile's tint is
its own role colour (category colour, accent or income/expense tone), never a
hard-coded palette entry.

Named exceptions kept unchanged: glyph `fabGlyph` 28, `formPreviewGlyph` 41.6;
tile `formGrid` 48/r14/22% blend, `picker` 56/r10/1.75dp accent border,
`paymentSelector` 72/r16/14% + 1.5dp border; the circular FAB (64), empty-state
circle (40, 8% accent), avatars and the form colour swatches (36 in 48 targets).

### 13.2 Tile mapping (current → final)

| Role | Before → final | Screens |
|---|---|---|
| CategoryTile default | 40/r10/14% → **medium 40/r12/14%** | generic list/event rows |
| CategoryTile small / Home slice | 32/r10/14% → **small** (unchanged values) | Home By-category, History, Add |
| Settings badge | 36/r10/14% → **medium 40/r12/14%** | Settings |
| Event header tile | 40/r10/14% → **medium** | Home Events, History |
| Event entry tile | 40/r10/14% → **small 32/r10/14%** (centred in the 40dp tile column) | Home Events, History |
| PickerSheet row tile | 40/r12/12% → **medium 14%** | Add/Edit pickers |
| Account switcher row tile | 44/r12/12% → **medium 40/r12/14%** | Home switcher, add loan |
| Add-account dashed tile | 44/r12 → **40/r12** | Account sheet |
| Lent summary tile | 40/r12/12% → **medium 14%** | Ledger |
| Insights expense row tile | 36/r11 solid `surface2` → **small 32/r10/14%** | Insights |
| Live form preview (`FormPreviewTile`, account editor preview) | 60/r16/16% and 64/r12/12% → **large 64/r16/16% blend** | every FormSheet, Edit account |
| Account editor icon cell / emoji cell | 56/r10/1.75dp border | unchanged named exception |
| Form icon grid cell | 48/r14, 18% light / 28% dark blend | unchanged named exception |
| Payment method selector | 72/r16/14% + 1.5dp border | unchanged named exception |
| Expense-details hero | 64/r20/14% direct → **64/r16/14% direct** (`details.heroTileRadius` 20→16, synced to `tokens.json`/`tokens.css`) | Expense details |

Row heights/card heights measured before and after: `AppListRow` 64, event
card 254, `SettingsRow` 72, Add category tile 72 — all unchanged. The account
switcher tile changed 44→40 as approved; the event entry tile changed 40→32
without changing the 60dp entry row or the 36dp connector line column.

### 13.3 Circle controls (all stay circles, no rounded squares)

| Control | Visual diameter | Tap area |
|---|---|---|
| AppPopupMenu default trigger | 40dp circle (was 48) | ≥48dp (`max(tapSize, 48)`) |
| Event three-dot trigger | 32dp circle (was 36) | 48dp |
| Insights share trigger | 32dp circle (was 34) | 48dp |
| PhotoMenuButton | 40dp circle | 48dp |
| FAB | 64dp circle, 28dp glyph | unchanged |
| EmptyState circle | 40dp circle, 8% accent | unchanged |
| Avatars (`ProfileAvatar`) | 40/44/80/92/188 role sizes | 48dp tap |

Named literals for the remaining raw values (values unchanged unless the owner
approved otherwise): `emojiFont` 26, `addBadgeClose` 12, `eventMenuVisual` 32,
`eventMenuTap` 48 (was 36), `popupMenuVisual` 40, `photoMenuVisual` 40,
`characterCell` 74 (64dp avatar + 2x3dp gaps + 2x2dp border),
`avatarPreviewFrame` 92, `avatarPreviewSize` 80, `avatarPhotoFrame` 188,
`shareTriggerVisual` 32 (was 34), `shareTriggerTap` 48, `lockHeroIcon` 32,
`widgetPickerAvatarRadius` 20. The Insights row tile's old r11 literal and the
details-hero r20 literal were replaced by the canonical tokens above.

### 13.4 Glyph decisions

- **All Accounts** is the custom `assets/icons/account_all.svg` (open rounded tray
  under two stacked lines, stroke 1.7 on a 24 grid; our own drawing, replaced
  `Icons.layers_outlined` on 2026-12-15) everywhere:
  `AccountIcon.all`, Home header, account switcher, account/FormSheet pickers
  (`kAccountIconPages`, `accountIconDataForKey('all')`). The weight-700 special
  case and the 2.5dp stroke-width exception are removed. `AppIcon` no longer
  has a `heavy` parameter. Phase 6 (2026-12-10) also deleted the leftover
  `accountIconStrokeWidth()` helper itself, since nothing in `lib/` called it.
- **Bank payment** keeps `Icons.account_balance_outlined` (`paymentIcon('bank')`).
  **Wallet payment** and the wallet **account** key keep
  `account_balance_wallet_outlined`.
- No user-selectable category/event/account glyph changed: `kCategoryIconPages`,
  `kAccountIconPages` (except the reserved `all` key) and Bills stay as they are.
- Applied collision fixes only:
  - Edit Home → `dashboard_customize_outlined` (already the `AppIcons.customize` value).
  - Home-screen widgets → `widgets_outlined` (already the `AppIcons.widgets` value).
  - Widget-picker Insights entry (`TopSpendWidget`) → `insert_chart_outlined`.
  - Scheduled loan reminder → `alarm_outlined`; the generic notification glyph
    stays `notifications_none_outlined`.

### 13.5 Considered, not applied

These rows of the Phase 4a collision table were reviewed and deliberately left
alone: History-tab vs Bills (`receipt_long_outlined`); Insights-tab vs bar-chart
account/widget glyph (`bar_chart`); budget/today vs date/event (`today_outlined`,
`calendar_month_outlined`, `event_outlined`); Personal account vs split-bill
member/payer (`person_outline_rounded`, `groups_outlined`); All-categories vs
category (`grid_view_outlined`, `category_outlined`); AI suggestion vs account
`auto_awesome` key (`auto_awesome_outlined`, `palette_outlined`); row delete vs
Erase all (`delete_outline`, `delete_forever_outlined`); History widget vs time
field (`history`, `schedule`). They are listed for a future decision only.

### 13.6 Out of scope (unchanged)

`webapp/` CSS glyphs and tiles, Android widget glyphs and `widget_colors.xml`,
and the fixed light-only report/share-card palette were not touched. Flutter
web shares the Dart widgets above; the standalone PWA remains web pending for
these presentation-only changes (see `design/PARITY.md`).

### 13.7 Glyph contrast floor (2026-12-10)

The saved colour stays the tile tint everywhere; only the **glyph** may lift.

- One helper, `glyphColorOnTile(saved, tileBackground, brightness)` in
  `lib/theme/palette.dart`: it measures the saved colour against the *actual
  painted* tile fill (via `AppIconTile.fillOf`) and returns the saved colour
  byte-for-byte when the ratio is **>= 3:1**. Otherwise it lerps toward the
  theme's `textPrimary` (light `#14201D`, dark `#ECF3F0`) by the smallest amount
  that reaches a 3.1 target (binary search, 24 steps; the 0.1 is a safety
  margin).
- Applied where a saved category / event / account colour paints a glyph on
  its own tint: `CategoryTile` (small/medium), Add's category grid, Home's
  By-category slice tile, the entry-details hero, `FormIconGrid`'s selected
  cell, `FormPreviewTile` (category, event and account previews), the event
  thread header, and Insights' mover row (measured against the card, since
  that row has no tint).
- **Not** applied to: tile fills or tints, progress bars, charts, donut arcs,
  legend dots, colour swatches, avatars, selection rings/borders, emoji, QR
  plates, the fixed light report palette, or any stored value. The stored
  colour is never rewritten (guarded by `test/glyph_contrast_floor_test.dart`).
- Measured effect on the 20 saved colours (12 `kColorChoices` + 8 palette
  accents), per tile style: **10/20 colours change in dark** (16 of 40
  glyph/tile pairs) and **13/20 change in light** (23 of 40). Every adjusted
  pair lands at 3.10-3.13:1. Full per-colour table in
  `docs/colour-contrast-audit.md` §7.

### 13.8 Phase 6 cleanup (2026-12-10)

Unreachable icon code removed after re-verifying zero references outside
tests (evidence in `docs/history/DEAD_CODE.md` and the session log):

- `menuAddIcon` (`lib/widgets/menu_icons.dart`) - only the menu audit test
  referenced it; that test now uses `Icons.add`.
- `accountIconStrokeWidth()` (`lib/models.dart`) - no `lib/` caller; its two
  test assertions were removed with it.
- `FormSheetValue.iconData` getter (`lib/widgets/form/form_sheet.dart`) - never
  read; `iconCodePoint` stays (it is used by Add).
- History's dead `_categoriesBody` / `_categoryCard` / `_projectsBody` /
  `_eventCard` views, their `_view` switch, `_expandedTabEvents` /
  `_toggleTabEvent`, `_addProjectDialog`, `_addCategoryDialog`,
  `_customizeCategory`, `_confirmDeleteCategory` and the unused `_pickDay`
  (`lib/screens/history_screen.dart`). `lib/screens/category_entries_screen.dart`
  was reachable only from `_categoryCard` and was deleted with its import.
- `assets/icon/dhadda-logo.svg`, `dhadda-logo-fg.svg`, `dhadda-logo.xml` -
  undeclared, unreferenced assets.
- Six unused `AppIcons` constants: `exportFile`, `budgetToday`, `barChart`,
  `allItems`, `scheduledReminder`, `lockOpen`.

No live glyph, colour, size or behaviour changed; the app builds and the full
suite passes.


## Added category / event icon pages (outlined, weight 400)

`kCategoryIconPages` has 8 pages: the original 4 x 10, then 4 x 12 appended in
this order (events share the set through `Project.iconData`; the form grid
re-pages the flat list 12 at a time: 88 glyphs, 8 pages). All resolve through
`resolveStoredIcon` and are `Icons.*` constants, so the release font
tree-shake keeps them.

| Page | Glyphs (`_outlined`) |
|---|---|
| 5 Money and banking | `account_balance_wallet`, `payments`, `credit_card`, `account_balance`, `attach_money`, `currency_exchange`, `request_quote`, `trending_up`, `show_chart`, `handshake`, `redeem`, `sell` |
| 6 Bills and home | `real_estate_agent`, `propane_tank`, `electrical_services`, `plumbing`, `cleaning_services`, `tv`, `router`, `subscriptions`, `autorenew`, `chair`, `kitchen`, `local_laundry_service` |
| 7 Food and shopping | `fastfood`, `ramen_dining`, `bakery_dining`, `icecream`, `local_bar`, `cake`, `checkroom`, `content_cut`, `local_florist`, `devices`, `headphones`, `storefront` |
| 8 Life and travel | `health_and_safety`, `local_pharmacy`, `temple_hindu`, `family_restroom`, `elderly`, `local_parking`, `local_shipping`, `local_post_office`, `agriculture`, `hiking`, `park`, `gavel` |
