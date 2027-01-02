# Design system (extracted from the code)

Android leads and the web follows. The contract lives in `design/PARITY.md`;
tokens are generated from `design/tokens.json` by
`python3 scripts/sync_tokens.py` into `lib/theme/tokens.g.dart` and
`design/tokens.css`. Visual references are in `design/reference/`.

## Consistency (standing rule)

Everything is consistent and symmetrical, as in an Apple app. One kind of
control means one shared widget with one size, spacing and position on every
screen and in every state. A screen never restyles its own copy.

- **Page rhythm** on the tabs (redrawn 2026-12-30): the first control or card starts right
  under the bar; `Spacing.block` 12dp between controls, cards and day cards. A card carries its
  own title (`TitledCard`, `CardHead`), 19dp inside its edge (`Spacing.cardInset`, 20 with the
  outline), and its rows start 6dp under it. Rows with a tile have no hairlines (`AppCard.rows`).
  Pushed pages keep 8dp under the bar and `Spacing.section` 24dp above a title that stands on the
  page; forms keep their own field rhythm. `test/spacing_rhythm_test.dart` measures it.
- **Keyboard:** nothing above a screen may read `viewInsets` in `build`; use
  `KeyboardBuilder` / `KeyboardSpacer` (`widgets/keyboard_builder.dart`).
  `test/keyboard_rebuild_test.dart` enforces it.
- **Header actions** (`TopBarAction`): bare 24dp glyph in `textPrimary`, 48dp
  target, 40dp circle only while pressed or open. Actions sit edge to edge, so
  glyphs are 48dp apart, centre to centre: 24dp between one 24dp icon and the
  next, and the same 24dp before the 36dp avatar (`home.avatar`).
  **Both sides mirror:** the first and last thing in a bar, an icon's 24dp box
  (`TopBarTokens.iconEdge`), the avatar or a large title's first letter
  (`titleOutdent`), stands on the 20dp card edge, on tabs and pushed pages.
  Nothing in the header scales on collapse.
  At rest the large title stands low in the bar, centred at 104dp, with open
  space above it. On History, Insights and Ledger it is 38sp and the actions
  and avatar stand on its line. Home's month is 28sp (`smallTitle`), under a
  row, centred at 54dp, of the avatar, the greeting (14sp) over the name
  (16sp), the account switch and the dots; the month has the same 22dp above and below
  it. Over the first 80dp of scrolling
  everything glides to the scrolled bar's centre, 28dp, and each title shrinks
  to 20sp; the greeting is gone by half of it. Beside the buttons Home's month
  shrinks further when it must (narrow phone, large text, update ring).
  **Home's last place** swaps with the scroll: the three dots are gone by half
  the collapse, the avatar fades in over the second half and opens the same
  menu. Both end on the 20dp edge. The account switch stands 48dp from the
  dots and glides 12dp left to the other tabs' first column as the avatar
  comes.
  So every tab's scrolled bar ends on the avatar. The avatar is
  never blank: a photo that can't load shows the initial. History's search
  field: search, sort and clear glyphs are one 22dp size; in the scrolled bar
  the search is a 24dp `TopBarAction` in the export button's slot.
  `test/header_consistency_test.dart` and `test/header_collapse_test.dart`
  enforce this on all four tabs.
  A page with its own large title (QR cards, an open QR card) uses
  `PageTopBar.round`: back and its one action as 40dp circles on `card` with a
  hairline (`TopBarAction.raised`), one on each 20dp edge. Every other
  pushed page, Entry details too, uses `PageTopBar`: back and the actions are
  `TopBarAction`s and both ends keep `iconEdge`. `test/pushed_header_test.dart`
  and `test/entry_share_test.dart` measure it.
- **Menus** (`AppPopupMenu`) open as a route, so Android's Back closes the menu and stays on the page.
- **QR cards** (`QrCardFace`): `HeroCard`'s gradient and inks in every theme, 196dp high, 12dp apart, the next one
  showing 48dp. Bank name 20/w500, number masked to its last four digits, QR on a white plate. Under them the front
  card's details (52dp rows, tap to copy) and actions (64dp rows), hairlines running to the screen's right edge.
  Full screen, a swipe shows the next card; `PageDots`, shared with Home's card stack, stand 24dp from the bottom.
- **Cropping** (`PhotoCrop`): one control for the profile photo and a QR card's picture: drag, pinch, or the slider
  between the two zoom buttons, inside a 2dp accent outline. The photo is a 180dp circle it always fills, 1x to 4x.
  A QR is a 240dp square on white that shows the whole picture first, 1x to 8x.
  Before there is a picture, the box to choose one is `field`, like any empty control: white is only for a real QR.
- **Money bars** (`StatStrip`): one coloured bar on every tab, `HeroCard.bar`: pale in light, deep
  in dark (`barTop`, `bar` and the `bar*` inks in `AppColors`, one `barTint` per theme). History
  has Spent, Income, Net on it (`StatStrip.onBar`), Ledger To receive and To pay back (`PairBar`),
  Insights only the summary card's own colours, no bar.
  Home's balance card is the exception, deep in both modes (`HeroCard`, `StatStrip.onHero`).
  14sp label, 16/w500 value in even-width figures. A negative value reads "−रू 100".
- **A row's amount** is at most 160dp wide (`listAmountMax(context)`), 120 on a phone under 360dp or
  with large text, then shrinks to fit. Up to billions it keeps its size, so a list reads evenly.
- **Red and green** (2026-12-31, the owner's word after living with "Less red and green" of 30 Dec; the
  1.16.0 colours are back where money is read):
  - Home's balance: `heroIncome` when more came in, `heroSpent` when more went out, ink at zero or hidden.
    No minus sign; screen readers hear "minus".
  - The comparison line (`TrendLine`, Home and the period review): arrow and figure red for more spent,
    green for less; the rest of the line stays quiet.
  - An entry's amount in History, in Home's Recent and inside an event: `expense` with a minus, `income`
    with a plus. The total beside an event's name and a day's total stay ink.
  - The money bars: Spent red (`barSpent`, `heroSpent`), Income green (`barIncome`, `heroIncome`), History's
    Net by its own direction, any other third figure ink.
  - Also a limit passed (over budget, over plan, late, an error), the two Ledger totals (To receive green,
    To pay back red, also where Insights and To settle repeat them, and a group's own balance) and deleting.
  - Not for category lists, charts, calendars, loan rows or the lists in Insights, where money in is
    `moneyIn` (quiet ink) with a plus. Charts use the theme's own colour: `held` for Spent, `earned` for
  Earned, `accent` for progress. A loan row's caption says "to pay back" or "to receive".
  Left as it was: Income is still green on Add, whose redesign waits.
- **One red and one green in every theme** (2026-12-30): `#FF6666` and `#4CC97F` in dark mode and on the deep
  cards, `#C62828` and `#1D7746` in light mode. A test holds all eight themes to it. The old red was pale
  because a strong one cannot reach 4.5:1 on a lighter blue, so `heroTop` and `hero` are deeper now. Red never
  stands at the card's lit top edge, so it is measured from halfway down (`AppColors.heroMiddle`).
  A total below zero carries a minus; only Home's balance goes without, by its colour.
  Past three digits a change reads "999%+" (`percentText`).
  A cell with `StatItem.onTap` is a button over the whole cell (Home's three); a
  tap on it opens and does not replay the glide.
- **Delete badge** (`RemoveBadge`): 24dp `expense` disc, 12dp `onAccent`
  cross, 1.5dp background ring, 4dp inside the top-right corner of the tile or
  photo it deletes. Clearing a field or closing a window keeps a plain cross.
- **Receipts** (`receipt_preview.dart`): one heading, source tiles and preview
  strip on Add, Edit and Entry details. Photos are never cropped: 300dp high at
  their own width (shorter only when wider than the screen), 12dp radius, 10dp
  gaps.
- **Selection** never recolours a category icon; label and border take the
  accent.
- **Undo prompt** (`AppSnackBar.undo`): every delete offers it through
  `widgets/delete.dart`. A `surface2` card with a trash glyph, "Name deleted"
  and Undo; 5 seconds, swipe sideways or down. `SnackBarInset` keeps it above
  the nav capsule or a pinned button.
- **Payment notification** (`AskNotification.kt`): amount and who in the title, one line under it, at most two
  categories and More; the brand's one-colour mark. "Saved to ..." is silent, has Undo and goes after 30 seconds. The
  sheet behind More (`lib/ask_sheet.dart`) is `FormSheetShell` with the category picker's own tiles (`CategoryTiles`).
- **Seed category glyphs** (`categoryGlyph` in `widgets/category_icon.dart`):
  Health a plus in crimson (`#DC143C`) where its old heart and green are stored, Gift gift box, Bonus trophy, Salary the display currency (`SymbolGlyph` text
  where Material has no glyph, e.g. रू and AED). Stored values never change.
- **Keyboard:** anything that opens over a form and is not typing (viewer,
  gallery, camera) calls `dropKeyboard()` first.
- **Edges:** page content, header and trailing controls share the 20dp gutter.

## Themes

Settings > Appearance picks one of eight looks (`AppLook`, `lib/theme/looks.dart`):
Ledger (default, Ocean blue), Midnight, Paper, Graphite, Tide, Indigo, Moss, Plum. Every
colour and corner is in `design/tokens.json` under `themes`; `sync_tokens.py`
writes `lib/theme/looks.g.dart`. Nothing about a theme is written in a widget.

- **Colours** are roles in `AppColors` (`lib/theme/palette.dart`): the page,
  `card`, `surface2`, `hairline`, `track`, text, `accent`, `accentTint`, `held`
  (kept for bills), `expense`, `income`, `warn`, `lent`, `review`, and the
  `hero` set for the balance card. `AppColors.of(context)`.
- **Corners** are roles in `AppShape` (`lib/theme/shape.dart`): panel (24;
  Midnight 20, Paper and Plum 28, Graphite 10, Indigo 16), inner, tile, bar.
  `AppShape.of(context)`; never a number for a card or a tile.
- **Outline, top gleam and shadow** differ too. `AppCard` and `CardDecoration`
  paint them. The outline is inside the card and always takes 1dp, seen or not,
  so content starts `Spacing.cardInset` (19) from it: 20 in all.
  The shadow is a mesh (`CardShadow`), not a `MaskFilter.blur`: the blur cost
  over 1 ms a frame in History. `test/card_shadow_test.dart` holds the two
  within 2 of 255. Never give a list row a live blur.
- Each card on Home stands on its own layer (`RepaintBoundary` in `cardSection`),
  as in Insights, so a scroll moves the cards and does not redraw them. The
  same goes for what stays put over a list: the top bar, `PinnedStrip` and the
  figures of History's pinned bar (over its gradient).
- **Pure black** (dark only, off by default): page #000, cards the theme's card
  colour at 58% over black with an 8% white outline, track at 85%, no gleam.
  Accent and balance card stay. Midnight is black already: its switch shows on
  and cannot be moved. Say nothing about battery life.
- **Accent**: "From theme" is the theme's own. A picked accent or the wallpaper
  is used as it is; only where text in it would not read is it made lighter or
  darker, in the same hue. It colours buttons, links, marks and tints. The balance
  card and the money bars are the theme's own and never follow it.
  All choices are on the Appearance page (`AccentPicker`): From theme, 16 presets,
  Custom, six in a row (five on a phone under 360dp), 32dp in a 48dp target, a 2dp
  ring on the one in use. Custom opens a sheet with the accent on a light and a
  dark card and `ColourPicker`: shade square, hue bar, six-digit code.
- **Contrast**: every pair of text and ground is 4.5:1 or better in every theme,
  mode, preset and a wheel of wallpaper colours (`test/looks_contrast_test.dart`).
- **A new theme** is a block in `themes` plus a line in `AppLook`.
  `test/home_looks_test.dart` draws Home in all of them;
  `--dart-define=SHOTS=<folder>` writes the pictures.

Event and category colours are the owner's and never change with a theme: the
tile is the colour at 14%, and a glyph lifts only when it would not read.

Category palette (8): `#7BDCC0 #E7BC73 #8EA7F2 #BE9CEB #F2A092 #7FCBEA
#EE9DB9 #A8CF7F` (`category` in `design/tokens.json`).
Preset accents (16) and avatar ring swatches are in `lib/store.dart`. A picked
accent is never replaced. Material You can seed the accent on Android 12+; while
Match wallpaper is on, the accent section says "Wallpaper". Picking an accent
switches Match wallpaper off.

**Never invent a colour.** Use a role or an existing token. Phase 5 (2026-12-09)
removed the last raw `Colors.green/red/white/black` and hardcoded hexes from
screens and widgets: the range dialog now reads `card`/`textSecondary`/
`onAccent`/`cardBorder`/`shadow`, the Sync link uses `income`, the Add delete
badge uses `expense`/`onAccent`, and fixed white QR plates/scanner copy use
`DesignTokens.lightSurface`. No new role was needed and stored category/event/
account colours are untouched. `design/tokens.json` remains the source of truth
(`python scripts/sync_tokens.py --check` passes).

**Glyph contrast floor (2026-12-10).** Saved category/event/account colours
still paint their tile tint unchanged, but a glyph on its own tint is now
`glyphColorOnTile(saved, actualTileFill, brightness)`: the saved colour when it
reaches 3:1, otherwise the smallest lerp toward `textPrimary` that reaches 3.1.
Since 2026-12-31 the floor in dark themes is 4.5:1 (4.6 when lifted), because a
solid drawing in a deep colour sinks into a dark tile; light themes keep 3:1.
It is never applied to fills, bars, charts, dots, swatches, avatars, borders,
emoji or stored values. Measured effect on the 20 saved colours: 10/20 change
in dark, 13/20 in light; every adjusted pair sat at 3.10–3.13:1 then. Text pairs
all pass 4.5:1. Details and the per-colour table are in
`docs/colour-contrast-audit.md` §7 and `docs/icon-design-spec.md` §13.7.

## Typography

Four fonts (`AppFont`), all in the app: Google Sans (default), the phone's own,
Nunito, Source Serif 4. Files and licences: `assets/fonts/`. Google Sans draws
रू and Devanagari for the last two; any other sign falls back to the phone's.
A `Text` takes the font by itself. **Text drawn or measured by hand does not**:
`RichText`, `TextPainter`, `DefaultTextStyle` and a button's `textStyle` need
`.inFont(context)`. `test/home_looks_test.dart` fails on a text that forgot it.

`lib/theme/typography.dart` (`AppType`), the redrawn screens: balance 52/60
w500, title 28 w700, figure 28/36 w500, cardTitle 16/24 w700, value 16/22 w500,
label 14/20, small 12/16. The screens still to be redrawn keep sectionTitle
20/w600, title 17/w600, body 16/w400, statValue 17/w600, amount 15/w600,
caption 13/w400, button 15/w600, navLabel 11/w600. Amounts use even-width
figures (`AppType.tabular`).

## Spacing, radii, motion

- `lib/theme/app_spacing.dart` (`AppSpacing`): page 20, section 24, heading→card
  12, label→value 4, header top 4, header row 48, header→title 8, title row
  48, title→first section 8, popup edge 20, popup row 48, popup inset 12,
  icon gap 12, tap target 44.
- `lib/theme/tokens.dart`: `Spacing` 4/8/12/16/24/40, `Radii` icon 10,
  chip 999, card 18, cardLarge/sheet 20/24, field 12, segmented 10,
  `Sizes` min tap 48, icon tile 36, nav icon 22, account icon 26 (pickers and
  sheets; the header account glyph is `TopBarTokens.actionIcon` 24).
  Spacing is deliberately symmetrical; prefer 4dp increments.
- `lib/theme/top_bar_tokens.dart`: collapsing bar expanded
  30+48+2+48+8 = **136dp** on every tab, collapsed 56dp, snap at 45% over 200ms.
  Controls that tuck (`TuckSnap`, `TuckFade`) start at `collapseRange`, where the bar's own snap
  ends, so only one of them pulls. `LoadingTitle` gives the placeholders the same title row.
  `lib/widgets/collapsing_top_bar.dart` + `lib/widgets/app_screen.dart` are the
  one shared implementation used by all four tabs.
- `Motion`: 150/250/350ms, `easeOutCubic`/`easeOutBack`; zero when reduced
  motion is requested.
- **Motion foundation** (Dec 2026). Numbers live in `design/tokens.json`
  under `motion` and reach Dart as `DesignTokens.motion*`; widgets never
  hard-code them. The rules: big things glide (smooth, no overshoot); selection
  pills use the release glide (300 ms ease-in-out, no overshoot, the owner's
  choice on 2026-12-12); other small controls (press, toggles) spring slightly;
  numbers never bounce; meters fill once; an earned
  moment is a check plus a haptic, no confetti; a stagger runs once on first
  visit.

  | Item | Where | Behaviour |
  |---|---|---|
  | Page transition | `lib/theme/page_transition.dart` (`AppPageTransitionsBuilder`, all Material routes) | enters rising 25% of screen height while fading in, 350 ms push / 300 ms pop, critically damped shape, page below only dims to 0.9 and never moves |
  | Selection pill | `lib/widgets/pill_track.dart` (`PillTrack`) | the one pill shared by the floating nav and every `SegmentedTabs`: the release bottom nav's glide, 300 ms on a strong ease-in-out `Cubic(0.77, 0, 0.175, 1)` (`motion.pillSlide` and `motion.pillCurve*`), no overshoot, redirects from its current position when tapped mid-flight; chosen by the owner on 2026-12-12 after comparing it with a spring on the phone. One item is centred; the tab page content still swaps instantly |
  | Rolling amounts | `lib/widgets/rolling_amount.dart` | every animated money figure (Home hero, `StatStrip`). At rest it is a `MoneyText`; for 400 ms after a change only the differing characters roll (up when it grew, down when it shrank) in a row of the same one-line `RichText` pieces, so size and baseline never move. Drawn once per roll: from frame to frame only the changing digits slide, in their own layer |
  | Meters | `lib/widgets/meter_fill.dart` | first sight in a session fills 0 to value in 600 ms ease-out, later changes ease in 300 ms; a rebuild, scroll or tab return never replays |
  | Carry | `lib/widgets/tab_carry.dart` (`TabCarry`, `CarryLabel`, `CarryTarget`) | a tap on one tab that opens another: the destination is there at once and glides in from its own side (32dp) in 260 ms, the page left fades off it as one picture in 160 ms (never through an empty screen: in dark mode that read as a flash), the tapped name or bar travels to the filter it set in 420 ms and becomes it. About half a second in all; no glow or other mark on either page (the owner's word, 2026-12-28). Back only glides, the other way (0.4 s). Texts fly as pictures drawn once, figures on the arriving page roll to their new value while the name flies and land with it (`TabCarry.arrival`), and a slow frame pauses the clock instead of skipping ahead. A jump that sets no filter only glides. A tap on the bottom bar is not carried: it stays instant |
  | Card stack | `lib/widgets/card_stack.dart` | one flat card: it stays still and lines up with its neighbours, only its content slides, clipped inside. Follows the finger; settles in 340 ms ease-out; commits past 35% of the width or on a flick; never moves by itself. Dots under the card (a sign, not a button), the shown one 18dp wide in the accent. A hold opens Edit stack |
  | Saved check | `lib/widgets/saved_check.dart`, `choice_grid` / `category_grid` `checkedId`, `add_screen.dart` | after a successful save the chosen tile's glyph cross-fades to a check and the screen holds 350 ms before closing |
  | Home entrance | `home_screen.dart` | sections fade and rise 8 px, 40 ms apart (six steps), once per app process |
  | Haptics | `lib/theme/haptics.dart`, `MainActivity.kt` | `confirm()` (saved) and `reject()` (every delete, via `delete.dart`) use the platform CONFIRM/REJECT on Android 11+ and a light/medium impact below; `AppFilterChip` ticks; `selection()` drops a second tick within 80 ms |

  **Reduce motion** (Android "Remove animations", `MediaQuery.disableAnimationsOf`):
  amounts jump to the value, meters show their final fill, the Home stagger
  is skipped, the pill snaps, a carry, the card stack and the Spending calendar change at once, the page transition is none (zero duration),
  and the saved check appears without the hold. Haptics still fire.
  Consistency: every segmented control and the nav bar use `PillTrack`,
  and every animated money figure uses `RollingAmount`; never copy either
  into a screen.
  Later idea, not built: predictive back. Production does not set
  `android:enableOnBackInvokedCallback`, and Flutter's predictive builder
  cannot wrap a custom transition, so back is the plain reverse today.
- **Small cards (Home)** share one shape, `lib/widgets/glance_card.dart`: the
  title with one quiet note or verdict, a 28sp figure with its unit, and a
  136dp picture of it (`lib/widgets/glance_graphics.dart`: ticks, day ring,
  bars, pace, 15 days of bills, goal, two tiles). Every one is 240dp high at
  normal text size and all grow together (up to 1.6x), so they line up and can
  stack. A new small card fills in `GlanceData`; never a layout of its own.
  One exception, approved by the owner on 2026-12-28: a card that draws itself
  and has a second side (`GlanceData.whole`), as tall as the others on both.
- **Spending calendar (Home)** (`lib/widgets/home_calendar.dart`): the words on
  the left, the month on the right as one square per day, weeks from Sunday,
  letters above. A deeper square is a bigger day; an empty outline is a day
  without spending, a faint square a day to come, a ring today. A tap shows two
  months in the same height (the owner's choice over a card that grows,
  2026-12-28), in 320 ms (`motion.monthOpen`): one value moves everything, one
  painter draws it. Open: the dates in the squares, both months by one measure,
  a picked day filled. A day is about 21 x 26dp to tap, below the usual 48dp:
  the card says at once which day it took, and a second tap corrects it. In the
  stack a swipe closes it, and coming back from History nothing stays marked.
- **Blank cards** (`BlankCard`): the outline of what will be there, a title, one
  line and a 44dp tinted pill (48dp to touch).
- **Edit stack** (`lib/widgets/stack_sheet.dart`): the one place to edit the card stack, opened by holding it or
  from the "Card stack" row of Edit home. 88% high: the chosen card as it looks now, "In the stack" (drag, tap to
  look, take out) and "Add a card". Changes are live, each with an Undo inside the sheet; rows glide to their new
  place. Holding is a shortcut only: the row in Edit home and the screen reader action do the same.
- In a `ReorderableToggleList`, a row that opens something has a chevron in place of the switch (`onOpen`).
- **A motion that leads** must cost little: prepare the destination before the clock starts, paint one page
  at a time, fade by drawing the page colour over it (no opacity layer), draw what travels in one painter, and
  hold the bars' glass flat (`ScrollActivityScope.hold`).
- **Press feedback answers on touch-down** (UI revamp, Dec 2026). Tappable
  `AppCard`s, nav items and the Add button use `PressScale`
  (`lib/widgets/press_scale.dart`): 0.97 (nav/Add 0.92) on a critically damped
  spring (response 0.15s down, 0.35s up) that starts from the live scale and
  velocity, releases past the touch slop, and is off under reduced motion.
  List rows get a flat, instant `textPrimary` 6% highlight; there is still no
  ripple (`NoSplash`).
- **Floating glass pill.** `lib/widgets/floating_glass_pill.dart` is the one frosted capsule (nav radius, blur, fill, border) plus the bottom scrim. The tab bar and Link to PC's "Stop linking" both use it, at the tab bar's bottom offset.
- **Materials, not dividers.** The floating nav capsule is a blurred
  translucent layer (`nav.blur` 20, fill alpha 0.72) over a lighter scrim
  (stop 0.95). The collapsing top bar fades from opaque to
  `TopBarTokens.materialAlpha` 0.8 over a blur of up to
  `materialBlur` 20 as it collapses; it draws no hairline. Both blurs use
  `BackdropFilter.grouped` under RootShell's `BackdropGroup`, so they share
  one screen read per frame (same pixels; about 1.4x the frame rate on a
  mid-range GPU). A new backdrop blur in the shell must also be grouped.
- **Glass is only for the bottom navigation capsule, the drops of its + and the notice card** (Jan 2027). The collapsing
  top bar and the pinned filter strip are the plain page background
  (`colors.background`, alpha 1, no `BackdropFilter`) at rest, while collapsing
  and while scrolling, in both themes, so nothing shows through. The capsule
  keeps `GlassSurface` (`lib/widgets/glass_surface.dart`): a blur at rest
  (`BackdropFilter.grouped` under RootShell's `BackdropGroup`) that turns into
  a flat fill at `glass.plainAlpha` 0.94 while a list scrolls
  (`ScrollActivityScope`, `motion.glassGrace` 100 ms, `motion.glassRestore`
  150 ms; zero under reduced motion). It is also flat while any other route
  (sheet, dialog, menu, pushed page) covers it, and is glass again 350 ms after
  that route starts to leave. At launch it starts flat and turns to glass after
  Home's entrance. A new frosted surface must use `GlassSurface`.
- **No popup blurs the whole screen behind it.** The scrim alone separates it. A
  full-screen blur is redrawn on every frame of the entrance. The notice card
  blurs only what is under itself, and only at rest (`GlassSurface.hold`).
- **The pinned strip** (`PinnedStrip`, `lib/widgets/pinned_strip.dart`, formerly
  `PinnedGlassStrip`): the controls pinned under the collapsed bar (History
  pills, Insights period tabs + pills) are a solid background like the bar.
  From the pin offset (`collapseRange`; `collapseRange + search row` on
  History; Insights' floating header pins at `collapseRange +
  collapsedHeight` and its first `collapsedHeight` dp sit behind the bar: `tuckedExtent` keeps
  the fill to the part below the bar, and `TuckFade` fades the tabs out as
  they tuck, like History's search row; a drag that ends half tucked settles
  to the nearer end through the shared `TuckSnap`). Pinned, the pills sit
  `TopBarTokens.pinnedStripGap` (8dp, Home's bar-to-first-section gap) under
  the bar on both screens, with the same 8dp page-colour band below them;
  any extra gap above the pills at rest scrolls away with History's search row.
  Insights' tabs leave 4dp too little, so its pills drop by 4 as the tabs tuck.
- **One scroll everywhere.** Every main tab scrolls in one `AppScreen`
  `CustomScrollView` under the shared collapsing bar, with the shared
  `TopBarTokens.titleScaleAtCollapsed` (no per-tab override). Controls a
  tab keeps in reach (Insights period tabs + pills, History pills) pin under
  the bar on an opaque `background`. History's search row instead slides
  under the bar after the title collapses and becomes a bar search icon in
  Export CSV's slot (Export fades/shrinks out by 45%, search eases in from
  35%; the row snaps to fully shown or hidden); summaries and content scroll
  beneath. `test/scroll_consistency_test.dart` checks all four tabs match.

## Icons

**One hand-picked set (2026-12-31, chosen by the owner).** Every icon comes from
MingCute (Apache 2.0), plus a phone, a calculator, a drag handle and the "All
Accounts" tray drawn for Dhadda, in our own small font `DhaddaIcons`.
- **Things are solid:** categories, events, accounts, payments, and whatever sits
  on a tinted tile. **Actions are thin lines:** search, filter, back, add, edit,
  menu rows. A tab is a line at rest and solid when open.
- **Every solid drawing is evened out** (size and centre) so a row of them looks the
  same size. In a 40dp tile the glyph is 22dp (`AppIconSize.tile`), in a 32dp tile 20dp.
- **Use:** `AppIcons.x` in screens, never `Icons.x` (a test checks). `AppIcon` inside an
  `AppIconTile` turns a line solid by itself. Stored things go through `renderIcon`.
- **What is stored stays a Material code point.** The font's own code points start at
  0x100000 and are never saved: `drawnIcon` / `renderIcon` swap the drawing at the last moment.
- **To change or add one:** put its 24-grid SVG in `design/icons/svg`, name it in
  `design/icons/icons.json`, run `python scripts/build_icon_font.py` (needs `fonttools`
  and `skia-pathops`; building the app does not).

`kIconChoices` and 50 named account glyph keys (5 pages of 10) live in `lib/models.dart`.
Menu glyphs come from `lib/widgets/menu_icons.dart`, tabs from `AppIcons.tabs`. **Account icons must not use the accent colour** —
keep them neutral and mark selection with accent tint/label only. The emoji
picker has 8 pages of 10 (80 emoji); its page dots follow the page count.

Stored category/event/account code points resolve through
`resolveStoredIcon` (`lib/models.dart`): the original category/event set, the
named account set, the eight-page category picker (88 glyphs), then legacy upgrade targets, followed
by `renderIcon`. Fallbacks are `category_outlined` for categories and
`calendar_month_outlined` for events. `CategoryIcon` is the single category glyph path
and is emoji-aware; event headers use `Project.iconData`, account rows use
`AccountIcon`. Stored values are never rewritten. `glyphColorOnTile` memoises
per (saved colour, painted tile, brightness) in a bounded map and computes the
tile luminance once per call, with identical output.

The amount box (see "Amount box and calculator") is one opaque tap target:
tapping anywhere focuses the offscreen field, and tapping again after an IME
Back-dismiss calls `TextInput.show`. Events have no Emoji tab in the shared sheet because they
have no emoji storage; category and account sheets keep Icons|Emoji. On the
Emoji tab before a pick, the preview keeps the selected icon.

## Component standards

- `AppCard`: 20dp radius, 1dp border, no elevation.
- Icon tiles (`lib/theme/icon_tokens.dart`): one canonical set — small
  32/r10/14% direct, medium 40/r12/14% direct, large 64/r16/16% `alphaBlend`
  over `surfaceContainerHighest`. Named exceptions stay: 48/r14 form grid,
  56/r10 picker cells, 72/r16 payment selector, the 64dp circle FAB and the
  40dp empty-state circle. All Accounts is
  the custom `assets/icons/account_all.svg` (the phone paints its path itself, `AccountAllGlyph`). Full mapping in `docs/icon-design-spec.md` §13.
- Event thread card (`lib/widgets/event_thread_card.dart`): one shared card for
  History and Home Events. The container is a plain `AppCard` (20dp radius,
  1dp card-border). Inside: a 64dp header with a 40dp/r12 event tile, a 12dp
  gap and 17/600 title + 13sp secondary subtitle; 60dp entry rows with a 32dp
  category tile centred in the same 40dp column, 14/500 title, 12sp
  "Nov 14 · Category · Payment" subtitle and a right-aligned 14/600 amount.
  Header and entry titles share the same 64dp left edge; the amount's right
  edge is 16dp in, aligned with History's three dots. A 2dp rounded thread
  line is tinted from the event colour (14% tile, 25/35% line, solid via
  `Color.alphaBlend`) and exists only in the gaps between tiles — never below
  the last tile or when collapsed. No inset panel, header band, divider,
  chevron, `Opacity` or extra container border. The header's right edge shows
  the event total (15/w600, entry amount grid, 16dp gutter) and the subtitle
  the date span + count. There is no three-dot button: with `showMenu`
  (History, Ledger) a long-press (History: on the header, as a hold on an entry
  selects it) opens Edit / Share / Delete anchored to the press point (header anchor only for a semantics long press, which has no
  position); Home passes `showMenu: false`. Anchored popups flip above their
  anchor when the floating nav bar is in the way. A press-point menu
  (`AppPopupMenuController.open(globalPosition:)`, `PopupMenuPlacement
  .centerOnAnchor`) opens `menuGap` 8dp below the finger, or above it when
  the room is short, centred on it and clamped to the 20dp edge margin. The
  panel's top limit is the real status bar inset (`View.viewPadding`), since
  screens consume `MediaQuery.padding.top`. History day totals are
  right-aligned on the entry amount edge (`listPaddingH`) and hidden on days
  that hold only events or a single entry.
- Merchant field (`lib/widgets/form/merchant_field.dart`): the "Add …" row is
  label-only — no leading `+` icon or extra icon gap. It keeps the 44dp
  suggestion row height, 15sp accent label and the 16dp card content edge.
  The line holds only the field. Tapping it while empty lists the last four
  merchants below, in the same 44dp rows; the list closes with the keyboard, and
  the page scrolls so the rows stand above it.
- **Add / Edit order** (2026-12-31): type tabs, amount, Category, a card with
  Note then Merchant (income: Note only), `PaymentBar`, `DetailGrid`, Receipt.
  24dp after the tabs, the amount and before Receipt; 16dp between the rest.
- `PaymentBar` (`widgets/payment_bar.dart`; Add and the bill payment sheet):
  the active payment methods as one dense 48dp `SegmentedTabs` with glyphs and
  no heading ("Payment method" / "Received in" for screen readers). A name is
  never cut: the glyphs go first, then the methods become a sideways row of
  `AppFilterChip` with the chosen one scrolled into view.
- `DetailGrid` (`widgets/form/detail_grid.dart`): choices that seldom change,
  two by two in one card, 48dp rows, hairline cross, glyph and value only (the
  name is spoken). An empty value is `textSecondary`. One per line above 1.3x
  text. Date reads Today, Yesterday or the date.
- Swipe to delete (`lib/widgets/swipe_to_delete.dart`, History rows and Home's
  Recent list; the one widget, screens style nothing): a fixed 56dp Delete panel
  (trash icon only, `expense` / `onAccent`, full row height) revealed as the
  row slides off it. The sideways drag is claimed only after 26dp of horizontal
  travel that is at least 2x the vertical travel, so a slanted scroll never
  moves a row. Once claimed the row starts from rest and follows at 0.62x; past
  the panel it rubber-bands at 0.18x. Release opens past 60% of the panel, or
  on a left flick over 600dp/s already past 40%; a right flick over 150dp/s
  always closes. Dragging right, scrolling the list closes an open row; tapping
  a row still opens its details. Numbers: `design/tokens.json` -> `swipe`
  (Dart only). Settle uses `Motion.fast` / `Motion.ease` and `Motion.of`.
  Screen readers get a "Delete" custom action on the row.
- Icon hop on long press (`AppListRow.onLongPress`; expense rows in History and
  Home's Recent list, not the entries inside `EventThreadCard`). Motion tokens
  `press*` / `hop*`: nothing moves for the first 100ms (the tap recognizer's own
  deadline); then only the category tile eases 1 -> 0.88 and the row fades in an
  accent tint at 7% (100-480ms, `cubic(.2,.8,.2,1)`). At 500ms (the normal long
  press) a light haptic tick fires and the tile hops 0.88 -> 1.12 / -7deg ->
  0.98 / +3deg -> 1.0 over 300ms; the details page opens 150ms into the hop and
  the tint fades while it covers the row. A release, scroll or swipe eases the
  tile back in 200ms (a release is still a tap and opens the entry, as always);
  nothing else about the row moves. Reduced motion: no animation, the page opens
  at the long press. The controller is created on the first press only. In History a
  hold selects instead (`onSelect`): at once, with the same tick, while the hop plays on.
- Entry details hero amount: the shared `MoneyText` (symbol in the digits' style,
  one space, number; minus sign none), centred on the screen and scaled down
  when long. The same spacing as Home, the money bars and the rows.
- Money (`MoneyText`, `RollingAmount`, `StatStrip`): the currency symbol has the
  digits' own size, weight, colour and baseline, one space before the number
  (minus sign first). See "Decimals" for the number.
- **Decimals.** One rule for showing (`money`, `moneyNumber` in `lib/format.dart`):
  decided on the value rounded to the paisa, a whole amount has no decimals
  (`रू 900`), every other amount exactly two (`रू 99.50`); 899.999999 shows as
  900, 0.1 + 0.2 as 0.30, never `-0`. Used by every screen, the rolling amount,
  exports (CSV through `plainMoney`: `12`, `99.50`), shared text and images and
  the Android widgets (`WidgetData.kt`). Percentages, counts and chart ratios
  are not money and keep their own rounding. One rule for typing
  (`formatAmountInput`, `AmountInputFormatter`): digits and one dot, the dot
  stays as soon as it is typed, at most two decimals, a second dot is
  ignored (as is the dot of "Rs." in pasted text), a leading dot becomes `0.`,
  leading zeros collapse, at most 12 whole digits, the whole part is grouped.
  Commas are grouping marks and are dropped: a comma is never a decimal mark.
  Sums and comparisons go through `lib/money_math.dart` (`moneyCents`,
  `roundMoney`, `sameMoney`, `sumMoney`, `splitMoney`).
- **Amount box and calculator** (`AmountField`, `calculator_keys.dart`,
  `lib/calculator.dart`). One 60dp line (`form.amountBoxHeight`), 16dp side
  padding, the card fill and a 1dp border (accent while focused), on the 20dp
  page edges; no visible caption (the screen-reader label is "Amount"). Symbol
  and number start from the left in one size (28dp, `form.amountInputSize`),
  weight and colour, `Spacing.xs` apart; the colour is expense/income on Add,
  text colour elsewhere, muted while empty. Long text shrinks to 20dp
  (`form.amountMinInputSize`), then keeps its end in view under a 22dp fade of
  the card colour at the left (a gradient, no ShaderMask). A sum such as
  `250 + 120 × 2` is typed into the same line; × and ÷ bind first, the answer
  is exact (BigInt fractions) and only the final answer is rounded to two
  decimals, half up. The live answer sits at the right in 15dp (`= रू 455`,
  accent); `Finish the sum` is muted; `Can't divide by 0`, `Must be above 0`
  and `Too large` use the expense colour; it is a polite live region. The box
  never changes height. On Add/Edit the box sits 24dp (`Spacing.xl`) under the
  Expense/Income tabs and the capitals of "Category" start 24dp under the box
  (the 48dp category header centres its title, so the Add layout takes
  `FormSectionTitle.inkInset` off the spacer; `test/add_amount_spacing_test.dart`).
  While the keyboard is up, `FormScaffold` swaps the Save pill for a done row
  (`PinnedSaveBar.keyboardRow`): with an amount box focused, five equal keys
  (+ − × ÷ =, 44dp, 8dp gaps) then a round 44dp check (accent fill, `onAccent`
  glyph, label "Done"); on any other field only the check, on the right 20dp
  edge. Keys never take focus; `=` replaces a valid sum with its answer; the
  check does the same, then drops the keyboard, and never saves. Save returns
  when the keyboard closes. `FormSheet` sheets keep their own button. Every reader of the box's text uses `readAmount`. The sheet amount,
  Budget and the split screen's per-person fields use the number-only rule and
  no calculator; the symbol there is in the number's colour. Money is typed
  left-aligned after its symbol; a percentage keeps its number against `%`.
- **Money bar glide** (`StatStrip`). The cells of one strip share one font size,
  never below 0.82 of the normal size (`motion.glideMinScale`); nothing scales
  while every amount fits. Only a cell that still does not fit glides: text
  starts left-aligned, holds 900 ms, moves to its end (28 ms per dp of hidden
  width, at least 900 ms, `Cubic(.45, 0, .25, 1)`), holds 1100 ms, returns in
  0.7x the time and rests. It plays once when the strip becomes visible (a tab
  is selected or a covering page pops: hidden tabs run no tickers), after the
  number roll when the amount changes, and on tap. A 16dp card-coloured
  gradient fades the edge that hides text. Reduced motion: no glide, the text
  shrinks until everything fits. The hidden-balance form never glides. The
  value row has the unscaled height and baseline at every scale.
- **History pinned totals card** (`StatStrip.leading` + `morph`,
  `MorphingStatStrip`, `FlipText`; `history_screen.dart` `_pinnedTotals`). The
  Spent/Income/Net card pins 8dp under the pinned pills while the day list
  scrolls under it (the page-colour fill reaches 8dp below it; layout at rest
  is unchanged). Pinned, it morphs into three EQUAL slots
  [date | Spent | Income]: the two dividers never move and every cell slides
  one slot right over 420 ms on `Cubic(0.77, 0, 0.175, 1)`
  (`motion.morphDuration`, `motion.pillCurve*`); Net slides out past the right
  edge fading, the date cell slides in from the left fading in; scrolling to
  the top reverses it. Same label (12dp) and value (17/w600) style and the same
  shared font size in all cells, same card height in both states. Date cell:
  short weekday over "21 Nov" (BS: BS day and month name, `appDayMonth`).
  **Day rule:** the day shown is the day whose header has scrolled up to the
  card's bottom edge; Spent and Income are that day's totals (events included,
  every filter applied), Net keeps the range's figure while it slides out. When
  the day changes the date flips vertically over 320 ms (`motion.flipDuration`;
  new text rises from below scrolling down, from above scrolling up) and the
  figures roll with `RollingAmount`. That day's header hides its right-hand
  total (200 ms fade, `motion.dayTotalFade`); other headers keep theirs. Tap
  on the pinned card scrolls to the top (jump under reduced motion);
  semantics read "Saturday 21 November: spent ..., income .... Double tap to
  go to the top." Hidden amounts mask the figures, the date shows. Reduced
  motion: no slides, flips or rolls. Cost: the day is found once per scroll
  frame after layout from the built headers' boxes (unpinned: two box reads),
  held in a `ValueNotifier`; only the card and the headers' total fades
  rebuild, the screen never does, and the card sits in a `RepaintBoundary`.
  `test/history_pinned_day_test.dart`.
- **Pressed rows.** A pressed expense row (`AppListRow`, the entries of an event
  card) paints no box of its own: the tap area is the whole row (outside the
  padding), the pressed highlight is transparent, and the only fill is the
  full-width 7% accent tint of the icon hop. Hover and keyboard focus keep the
  theme tint, full width.
- Popup cards (`popup_menu.dart`): every dropdown and three-dot menu is a `MenuSurface` of
  `PopupMenuRow`s: the card's fill, a hairline ring, 20dp radius, a soft shadow, 8dp around the
  rows. A row is 48dp with 12dp sides, a 22dp icon, 12dp gaps, a 16/22 label and a 12dp radius.
  `MenuSurface` brings its own `Material`: menus open above the page, where plain text (a section
  name such as "Expense") would otherwise get Flutter's yellow underline.
  **In a menu of choices the chosen row is tinted (`accentTint`), its icon and label take the accent
  and a 20dp tick ends it**; the other rows keep the tick's room. A menu of actions has neither.
  Filter menus (`showHistoryMenu`: History pills, sort, Insights) are placed
  with `PopupMenuPlacement` once their real size is known: the anchor's left
  edge when the card fits, otherwise shifted left to stay 20dp inside the right
  edge (never past the left gutter); `alignRight` pins the right edge at that
  gutter. 8dp gap below the anchor, or above it when there is no room below.
- Pill filters (`app_filter_chip.dart`): 36dp tall, radius 18, 14dp horizontal
  padding, 13sp label, 14dp icon, 8dp gap, flat 10% accent tint, no shadow.
  Shared by History, Insights and Ledger.
- **Clear chip and category grouping** (`filter_clear_chip.dart`, `categoryMenuItems` in
  `history_filter_bar.dart`): the first item of History's and Insights' pill row. 36dp, radius 18,
  `textPrimary` fill, `background` close glyph and "Clear · N" label (N = pills off their default,
  search excluded). It grows from zero width and fades on `PillTrack.curve`, 300 ms, so the pills
  glide; reduced motion snaps. The Category menu lists only the Type's kind; at All types it groups
  Expense and Income under quiet `HistoryMenuItem.header` rows with a hairline between.
- **One selected state for every segmented control** (`SegmentedTabs`,
  `FormSegmented`, Settings' `PillSegments`): the track is a quiet, fully round `track` fill
  without an outline; the selected segment is a round pill filled with the tone at 14%
  (10% for expense and income) plus a 40% tone hairline, its label in the tone; other labels are
  `textSecondary` at the same weight (no width jump). Tone = accent, or `selectedColor` (Add's
  Expense/Income use expense/income in both themes). Labels are centred by default. A white pill
  vanished on the white light-mode track.
- Insights period tabs and Ledger section tabs use it with no icons. Insights: Month / 3 months / Year / FY
  pinned above the pills; Last month, Last 6 months, All time and Custom range
  live in the Range pill (active only while one of those is chosen). Ledger:
  the tabs, one bar with the two totals, the filter chips, then the list (since 2026-12-30,
  from the owner's approved drawing; before, the totals stood above the tabs). Spacing
  follows the page rhythm: 12dp between totals, tabs, filter chips, the list
  and event cards. Events use History's `EventThreadCard` with the long-press
  Edit / Share / Delete menu, collapsed by default. Total cards (muted label, 22/w700 amount in
  its meaning colour: `income` for money coming in (to receive, owed to you),
  `expense` for money going out (to pay back, you owe); tap filters, active
  card gets the 12% accent tint). Loan amounts follow the same rule. The
  Pending / Settled / All (and Active / Settled / All) chips share the row in
  equal widths, edge to edge (`AppFilterChip(stretch: true)`, labels
  centred, ellipsis on narrow screens).
  Loan rows: avatar, name, "Lent Nov 20 · to receive · reminder Dec 28" (a second line
  when needed), repayment bar in the accent in the text column, amount due, over "of total" once part of it is back.
- Group page (`group_detail_screen.dart`), no tabs: one balance card (label, 28sp total, at most three people with a
  compact `TonalPillButton` "Settle", a hairline, "All balances" with "N more"), the Expenses section, and "Add expense"
  on `PinnedSaveBar`. Rows are `GroupRow` (`widgets/group_widgets.dart`): a 40dp tile (category, receipt, payment or
  avatar), title, subtitle, the amount with "Your share" under it. In a sheet they take `GroupRow.sheetInset`, so they
  start on the sheet's edge. Form rows use `GroupField` / `GroupTextField`. Deletes confirm, then offer Undo.
- People (`widgets/group_people.dart`), from the group page's `personAdd` action and New group, always the same
  `GroupPeopleCard`: one sideways row of suggested names, a card with the "Add a name" row first, then people newest
  first with a pencil, You last. The name row's tile is round (`AppIconTiles.person`) like the avatars under it. Tapping a
  person opens "Edit person". A problem is said under the box it is about.
- A text row opens the keyboard from edge to edge: `TapToType` (built into `FormRow`).
- A greyed Save may say why with `FormScaffold.saveHint`; `onKeyboardDone` keeps what was typed but not added.
- Balances (`group_balances_screen.dart`): `StatStrip`, "To settle up", "Everyone", then a text button.
- Group expense form (`split_bill_screen.dart`): amount, what and category, then Paid by / Split / Date, then a card with
  what it means for you. Every choice is one `FormRow` that opens a sheet. A fresh form shows no error: Save is only grey.
  The split sheet (`widgets/group_split_sheet.dart`) shows in quiet ink what a blank box comes to.
- The normal Add page has no split option and stays minimal (owner, 2027-01-01).
- `ChoiceGrid` (`widgets/choice_grid.dart`) is the one picker for things the
  owner can add to: a section title with "New", tiles five across by two rows per page (72dp high, a name of two words may take two lines,
  12sp name that shrinks to fit; four across below 56dp per tile or above 1.3x
  text, `ChoiceGrid.columnsFor`), long press
  to edit and reorder. `CategoryGrid` (Add expense/income) and
  `GroupKindGrid` (New / Edit group) wrap it with their sheets. Never copy it
  into a screen. Form section headings use `FormSectionTitle`. Its pager is as
  wide as the screen, with the 20dp margins inside each page, so two pages are
  40dp apart mid swipe.
- Profile photo (`avatar_photo_editor.dart`): a 180dp circle the photo always
  fills. It takes the touch at once, so the sheet never scrolls instead. Empty,
  the circle itself opens the gallery.
- New / Edit group (`new_group_screen.dart`): name card with the type's 40dp
  tile, `GroupKindGrid`, then, when new, `GroupPeopleCard`. Edit group is the name and type only.
  Group list rows show the type's `GroupKindTile` and member names. The Other type draws the category Other's icon.
- Tab bar pill slides 300ms on `Cubic(0.77, 0, 0.175, 1)`; tabs press to 0.94.
- Segmented controls (`segmented_tabs.dart`), avatars (`profile_avatar.dart`,
  `character_avatar.dart`, 16 canvas characters), floating bottom bar (blurred
  capsule with one selected pill that slides between tabs, + round Add), form
  sheets (`lib/widgets/form/` with pinned save bar). The
  Batch 1 `FormSheet` uses a 28dp top-corner sheet with a 40x4dp handle, 92%
  max height, accent w600 Cancel text and a filled accent pill CTA (14dp
  vertical / 32dp horizontal padding) disabled until valid. **The footer rule:**
  one text action on the left edge (Cancel, or the sheet's own `leftAction`:
  Custom, Deny) and the pill on the right edge, nothing else; the left text
  starts exactly on the 20dp edge inside a 48dp target. **Delete** goes on the
  title row (`FormSheetTitle`): an `expense` trash icon, tooltip "Delete", 48dp
  target, glyph ending on the right edge and centred on a title that ellipsizes;
  the row is 48dp with or without it, so titles never move. Where another
  control already deletes (the X badges on category and group-type tiles) the
  sheet has no Delete. Payment methods' "Use default" is a
  `SectionHeaderAction(flushEnd: true)` at the end of the "Colour" heading. The
  ledger loan card's delete is `TonalRoundButton`: a 44dp `expense` circle at
  the pills' tint, 12dp from them, ending on the card's 16dp inset. Its
  shared fields are 60dp with a 14dp radius, surface-variant fill, a 12sp label
  above a 16sp value and an optional trailing chevron. The icon grid uses
  6 columns of 48dp cells (12 per page, 14dp selected tile with an 18% light /
  28% dark `Color.alphaBlend`), colour swatches are 36dp circles in 48dp
  targets with a 2dp text-colour ring, and the preview tile is the canonical
  large 64dp / 16dp radius with a 16% alpha-blend. Batch 2 reuses the same sheet for loan top-up/repayment/reminder,
  settle up, rules and merge: an optional 14sp secondary caption sits under the
  title; amount fields keep the numeric keyboard and currency prefix; Date and
  Time are side-by-side shared fields with calendar/clock trailing icons; and
  picker rows use the same shared field with a chevron opening the shared chooser
  sheet (Planning, below). All metrics are local to `form_sections.dart` / `form_sheet.dart` —
  no token file or `AppSpacing` changed in either batch.
- **Split sheet and "Split with"** (`widgets/split_sheet.dart`, `widgets/split_with_section.dart`). An unsplit expense shows
  one card under its details: the round `personAdd` tile, "Split with someone", "Each part is added to Ledger", a right
  chevron. It is not repeated in the three-dot menu. The sheet, on `FormSheetShell`: title "Split रू 900", the note as its
  caption, `GroupPeopleCard` with each part and a cross (48dp target, glyph on the card's inset) instead of the pencil, You
  last, then the Split row that opens the group forms' split sheet. Once split, the details page has a `SectionHeader` with
  `SectionHeaderAction` ("Edit") over an `AppCard.rows` of `LoanRow`s: avatar, name, "Pending" / "Settled", the part; "Your
  part" last.
- **Split a bill** (`quick_split_screen.dart`) is the group expense form without a group: amount, what and category,
  "Split with" and the same `GroupPeopleCard`, then Paid by / Split / Date. The line above Save says who will owe whom, or
  what is missing once there is an amount.
- Category edit drag: one long-press-then-drag layer above the pager, so plain
  swipes still page. The dragged copy is a normal 72dp tile in a root overlay
  at 1.06 scale with a constant 8dp shadow, clamped to the screen; tile labels
  are non-selectable and use an explicit `TextDecoration.none`, so no double
  underline appears. No edge glow, gradient or chevron: the target page dot
  grows to 18x8 and a light haptic marks pick-up, slot changes and page
  switches. Tile slots animate in ~200ms (`easeOutBack`). Edit sheets centre
  the Icons/Emoji labels in their segments and use Cancel on the left with Save
  on the right (no Delete: the tiles' badges do that); chosen emoji render on
  category tiles. The grid's edit-mode caption is "Tap to edit · Drag to
  reorder" (wraps to two lines at large text).
- Scanner (`scan_screen.dart`): full-bleed camera, `shadow` scrim at 54% outside a
  240dp frame in the middle of the screen, where the camera reads (radius 20, 2dp
  accent border; at most half the screen's height), back +
  title in `lightSurface` over the camera, bottom `card` panel (hint, optional
  sub-hint, `TonalPillButton`). A wrong QR shows "That’s not a Dhadda code" in
  `expense` for 2s. `TonalPillButton` (`widgets/tonal_pill_button.dart`) is the
  quiet 44dp pill also used for Copy / Share / QR on Link to PC.
- One UI-style collapsing top bar: fade the trailing header by 50% collapse;
  four tabs share it.

## Empty and loading states

- **One `EmptyState`** (`lib/widgets/empty_state.dart`): a 72 dp radius-21 icon
  tile, an optional title (`sectionTitle`), one 14sp line in text-secondary and an optional
  `TonalPillButton` (with a plus, `actionIcon`, when it adds something). Without a title it is the old
  icon + one line. Three kinds:
  1. first use: title, a line saying what shows here, and the action that
     fills it ("Add expense", "Add loan", "Create group");
  2. no matches: "No matches" / "Try another period or filter." with "Clear
     filters";
  3. done (`EmptyState.done`): a check, title and line, no action ("All
     settled" / "Nothing to receive or pay back.").
- **Copy rules:** sentence case, no full stop on titles, one sentence ending
  in a full stop on messages. Titles say what is missing ("No entries yet"),
  messages say what will appear ("Every entry you add is listed here.").
  Actions only where a flow already exists (History and Insights get the
  shell's add through an `onAdd` callback).
- **Placement (one rule).** Section empties, where the empty state is one part
  of a page with other content (Home "By category" and "Recent", Insights
  summary and "All settled"), keep their compact `AppCard`. Whole-list empties
  use no card and fill the list area: History (both kinds), Ledger loans,
  groups and events, and QR cards. They sit centred vertically in the space
  between the content above (header, chips, strip) and the bottom edge, with
  the page's 20 dp sides. That placement lives only in `EmptyStateFill` (box)
  and `SliverEmptyStateFill` (`SliverFillRemaining`) in
  `lib/widgets/empty_state.dart`; the bottom edge is `AppScreen.bottomInset`
  on the tabs and 0 above QR cards' pinned Add button. Screens pass content
  and never their own padding or card.
- **Loading placeholder** (`lib/widgets/loading_placeholder.dart`):
  `LoadingGate` shows nothing for the first 200 ms, then quiet `LoadingBlock`s
  (the palette `track` fill, existing radii) that pulse opacity 1 to 0.55 to 1
  over 1.4 s, ease-in-out. When data arrives the content fades in over 150 ms
  only if the placeholder had appeared; otherwise it just shows. Reduce
  motion: static blocks, no fade. Timings are `motion.load*` tokens. Home
  draws blocks in its own layout (20 dp edges). Action spinners (lock, scan,
  sync, Link to PC, insights export) stay as they are.

### Welcome, What's new and the new-ledger Home (2026-12)

- **Welcome** (redrawn 2026-12-30): 20dp edges, no carousel, no entrance motion. A `HeroCard` like Home's
  balance with the red app mark, "Welcome to Dhadda" and one caption; an `AppCard.rows` of three
  `GroupRow`s (Works offline, Private, On your computer too; captions may take two lines); a `TitledCard`
  "Set up" with the Currency row and Calendar (AD / BS in a `SegmentedTabs`, with a caption that says what BS
  is); then the pinned filled accent "Start" (`PinnedSaveBar`, which takes an optional `below` row for the
  48dp "Restore a backup" text button).
- **First Home** (2026-12-30): balance with the money bar, Recent, By category. Every other card starts off and
  is added in Edit home. A saved Home keeps its order; "Reset to default" gives the clean one.
- **Notice card** (2026-12-27; `lib/widgets/notice_card.dart`, tokens `notice.*`): the one small centred
  card for What's new and Software update. 270dp wide (up to 1.4x with large text, never past the 20dp
  edges), 20dp radius. Since 2027-01-01 it is the bottom bar's glass: `nav.blur` 20 under the card colour at
  `nav.capsuleFillAlpha` 0.72 in dark and `notice.lightFillAlpha` 0.85 in light, the least that keeps grey text at
  4.5:1 over the balance card in all eight themes; `glass.plainAlpha` 0.94 in light while its line is a problem in red. The
  progress bar's track is the text colour at `notice.trackAlpha` 0.14: `track` is lost on glass. Its
  scrim is `notice.scrimAlpha` 0.3, lighter than a sheet's 0.58, or the glass turns grey. Solid while it moves, then
  the glass fades in over `motion.glassRestore`: the blur at full strength at once, hidden by the solid fill, and only
  the fill fades; the content is not rebuilt. Title 17/600, one 13sp line, an
  optional 4dp progress bar, an optional hairline with a 12/600 label, picture, up to three title and
  caption pairs, then 48dp hairline-divided text buttons, the first bold. Large text scrolls the body; the
  buttons stay. Entrance `Motion.base` on `Easing.emphasizedDecelerate`: fade and scale from 0.94, as one
  picture taken on the first frame (`SnapshotWidget`), never live text; reduced motion shows it at once.
- **What's new** (`whats_new_sheet.dart`, `whats_new_hero.dart`): "What's new in x.y" and "Dhadda is up to
  date." on the notice card. Its picture (`kWhatsNewHeroes`, plain data in `lib/whats_new.dart`) is a 104dp
  panel with three 62dp mini phones drawn from theme colours, left -8 deg, centre raised, right +8 deg,
  still: only the card moves. A version without one has no panel. The card always shows what is new in
  the version being shipped: when a release gains a user-facing feature, update `kWhatsNew` and its picture.
- **Update in the header** (`update_action.dart`): a `TopBarAction` before the tab's own actions, on every
  tab, only while an update downloads, is ready or stopped. A 26dp ring (2.5dp stroke, track and accent)
  with the percentage in 9/600; filled accent with an arrow up when ready; expense colour with "!" when it
  stopped. `CollapsingTopBar` adds it, so tabs never place it themselves (Home's own header row does). On
  phones narrower than 380dp it gives way to the eye that shows hidden amounts. Settings > About marks a
  waiting update with an 8dp accent dot before the version row's chevron.
- **New-ledger Home:** header, month, Balance and money bar, then one section
  `AppCard` with `EmptyState` ("No entries yet" / "Your month fills in as you
  add." / "Add expense").
- **Targets and large text (Home, Add):** `SegmentedTabs` is 48dp tall
  (`segmented.height`) and each segment spans the full track, so the segment
  is the 48dp target; the pill keeps its 3dp inset. Home "See all" is a 48dp
  target: `SectionHeader(minHeight: 48)` centres the title in the taller row
  and the Recent section takes 12dp from the gaps above and below, so every
  section title still sits 24dp under the previous card
  (`spacing_rhythm_test.dart` measures the title text). Category rows are
  48dp; the category bar is decorative to screen readers (the rows carry the
  choice). Add's detail cells fill their 48dp row and the Merchant field its
  56dp row. Fixed-height rows stop growing text early
  (`MediaQuery.withClampedTextScaling`): Home category percentage and amount
  at 1.1x, Add receipt tiles at 1.3x. Open: the 44dp Home header controls
  (`Spacing.tapCompact`) are below 48dp and move only as one shared header
  change.


### History and Insights (2026-12, release 2)

- **Hide amounts:** every money figure goes through `moneyOrHidden`; masked text keeps its
  colour and the symbol, with four dots drawn by `MoneyLabel` / `maskedSpan`
  (`lib/widgets/money_label.dart`) at `hiddenDotTracking` (-0.12em) so they sit closer.
  Home's eye beside Balance is the switch, and shows how it is now: open while amounts show, crossed
  out while hidden (2026-12-30; the header eyes too). While amounts are hidden, History, Insights and
  Ledger show `HideAmountsAction` (a `TopBarAction`, tooltip "Show amounts") as the first
  header action, left of the tab's own action, 48dp column like it; a tap shows amounts and
  the eye goes. While amounts show, those headers carry no eye. Home's month comparison line
  becomes one muted run of dots at the same height.
- **Filters:** This month, Type, Category, Payment, Account, Event; Insights: Range, Type,
  Category, Payment, Account. Inactive labels "Type", "Category", "Payment", "Account"; menu
  rows "All types / categories / methods / accounts / events"; "Custom range".
- **Search field:** `SearchField` (`lib/widgets/search_field.dart`), shared by History and "Add another app".
- **History search row:** a 48dp round field; sort and clear are 48dp, the sort
  icon is `colors.accent` while the order is not newest first.
- **History days** (2026-12-30): a day is one card, its title and net total as the first line,
  its entries under it without hairlines. Expenses are in ink with a minus, only income has a
  colour. Built in segments (`AppCardSegment`, `divided: false`), so a long day still scrolls.
- **Insights cards** are `TitledCard`s: the title, and at its end one quiet note ("December",
  "vs last month", "6 months") or one link ("See all", "Show all"). Numbers roll
  (`RollingAmount`). Lists are 44dp value rows, 52 with a second line.
- **Summary card** (`HeroCard.bar`): one figure and what puts it in proportion. Caption, the 52sp
  amount, the comparison ("10% less than last month ⌄", a 48dp target that opens Compare), a
  hairline and Per day. As high in every period. Income and Net are two rows under Cash flow's
  chart, when there is income.
- **How you pay** (`PartsBar`, `lib/widgets/parts_bar.dart`): one 12dp bar of all methods in steps
  of the accent, then a `GroupRow` per method: icon tile, entries, amount over share.
- **Where it went** (`lib/widgets/half_ring.dart`): a half ring, outer radius 154dp and inner
  104dp (both scale down with the card), 4dp parallel gaps, 6dp corners, no slice under 7 degrees.
  Centre: the largest category and its share. A slice tap shows that category with its amount and
  fades the others to 32% over 150 ms; a second tap, another period or filter goes back. Reduced
  motion: instant. More than 6 categories: 5 rows, a centred "N more categories" that opens the
  rest in place, and one grey slice.
- **Home "By category"** can draw the same `HalfRing` and `HalfRingCentre` instead of its bar.
  Edit home has the choice under Categories (`SegmentedTabs`, "Bar" / "Half ring", shown while
  the section is on; the half ring is the default since 1.13.0 and Reset returns to it). Its slices are the card's
  rows (six categories and "Others"), and a row or a slice picks the other.
- **Share rows** (`ShareRow`, `lib/widgets/share_row.dart`; Where it went, How you pay, Top
  merchants, Income sources, Personal vs Business, the month in review): name 16/w500 over an
  optional 14sp line (the change against the comparison period, none while Compare is off; or
  "N entries"), share, amount, and a 6dp share line in the part's colour. No tile, no hairlines.
  Payment methods and merchants use the accent, income sources the income colour; a merchant's
  line is measured against the biggest one. A tap opens History.
- **Slice shading:** the half ring's slices, and nothing else, run top to bottom from 90% of
  the category colour in white to 68% of it in the card, with a 1dp edge at 72% in white,
  45% alpha (`lib/theme/slice_shade.dart`). Stored colours are not changed. Charts stay flat
  otherwise, except the soft fill under the trend line.
- **Cash flow** (`lib/widgets/cash_flow_chart.dart`): 110dp high, two dashed lines (top, half)
  with short amounts at the right (masked while hidden), none at 0; Spent bars in `held`, Earned
  in `earned`, 16dp each and 4 apart, or 28dp when only spent is drawn; weeks labelled by their
  days ("1–6"), months by name; the `ChartKey` only when the period has income.
- **Monthly rhythm** uses the same chart under its figure ("average net"). **Weekday pattern** too,
  without lines or amounts, the busiest day in the accent.
- **Spending trend** (`lib/widgets/trend_chart.dart`): the figure (28/w500) with "on pace for
  Dec 31" when there is a projection, else "spent"; accent line over a fill fading down, the
  comparison dashed in text-2, the projection dotted, a dot at today; the first and last date
  under the plot; a key naming both lines.
- **Two figures** (Money on loan, No-spend days): tiles 8dp apart, 72dp high, tinted 11%.
- **Short lists:** Largest expenses shows five rows and "See all"; Top notes, Top merchants and
  Income sources show three and offer "Show all" / "Show less" at the title's end.
- **Spending calendar** (`lib/widgets/spending_calendar.dart`; the owner chose "Bars",
  2026-12-30): weekdays S to S (week starts Sunday), 72dp cells (84 in BS, with the AD day under
  the number). Over each number stands a 12dp bar in `held`, up to 40dp for the busiest day and
  never under 3; a day without spending has a 3dp `track` stub, a day to come nothing. The picked
  day's number stands in an accent circle and its bar turns accent; today keeps an accent ring
  while another day is picked. A bill due is a 6dp `warn` dot above the bar; the legend names the
  day when there is one, and is left out when nothing is due. The day's lines sit in a quiet panel
  8dp from the card's edge, with a chevron where they open something; the panel eases to a new
  height (250 ms, nothing moves under reduced motion).
- **Payment colours** (`chart.payment1..5` tokens) are not drawn since 2026-12-30: How you pay uses the accent.
- **Sheets without Cancel** (Choose sections, People, the Automatic tracking sheets) use
  `FormSheetFooter(showCancel: false)`: a button that is alone reaches both edges of the sheet.
- **Sheet titles** are always `FormSheetTitle` on the 20dp edge, also in `PickerSheet` and the account switcher. Small
  text under a field starts on that edge too.
- **Loading:** History and Insights use `LoadingGate` with `LoadingScreenFrame`.
- **Copy:** the loan card says "To receive" / "To pay back"; the done state "Nothing to
  receive or pay back." Insights "No matches" / "Clear filters" returns to the initial pills.

### Ledger (redrawn 2026-12-30)

- **Totals:** `PairBar` (`lib/widgets/pair_bar.dart`), To receive and To pay back on one bar.
- **Loans, groups:** rows of one card without hairlines. The progress line starts under the name.
  An open loan lists its history as `LoanLogRow`s, then Details with Edit, then the reminder ("Off", or
  its date) with Change. Both words end on the amounts' edge.
- **Events:** the card's three dots open Edit, Share and Delete; the long press still does too.
- **Avatars:** the ring is the user's own colour; other people have an accent initial on 12%.
- **Add expense and income** keep their layout for now, at the owner's word: it will be tuned
  later. Only the shared Expense/Income switch follows.

### Ledger and Settings (2026-12, release 3)

Plan: `docs/history/PHASE2_LEDGER_SETTINGS_PLAN.md`.

- **PageTopBar** (`lib/widgets/page_top_bar.dart`): the one compact 56dp header of every
  pushed page (48dp back, title 20, optional subtitle, `TopBarAction`s, hairline on scroll).
  Its text stops growing at 1.5x (1.2x with a subtitle) so the bar never overflows.
- **SettingsRow** (`lib/widgets/settings_row.dart`): 56dp rows in one grouped card per topic
  with the section title above and hairlines indented to the text. A `PillSegments` control
  moves under the title at 1.5x text and its labels stop growing at 1.5x.
- **MenuRow, RowMenu, GroupRow, LoanRow:** one row anatomy for Payment methods, linked PCs,
  QR cards, groups and loans; the row is one screen-reader node named by `semanticLabel`;
  `RowMenu` is the three-dots menu (Edit / Archive / Delete).
- **showDeleteConfirm:** one delete dialog (title, one-line consequence, Cancel and Delete).
- **HoldToAdd (drops of the +):** held 240 ms (or flicked), the + lets out one 56dp drop per
  choice, from straight up to straight left at 144dp (190dp and short names for four). The
  drops are the bar's glass: the page blurred by `navBlur` under `navCapsuleFillAlpha`, with
  a `cardBorder` edge; the circle under the finger keeps more of the accent (0.86) so its
  icon stays clear. No pill, no panel, no second row. The circle flows into the drop in its
  direction, one tick per choice; the middle cancels. The page is blurred once, when it
  opens, the page rests as one picture (`SnapshotWidget` in the shell), and one painter
  draws everything: no widget is built and no live blur runs while it
  moves. Reduced motion: no springs, same choices.
- **CalendarDialog:** the only calendar. Centred, on `colors.card`, six rows always so nothing
  jumps, AD | BS as `PillSegments` top right, tap the month name for months and years, swipe
  for the next month. Home's month title opens it on the months alone, with the same switch, Cancel
  and OK; a tap on a month is the answer, and there the switch is the whole app's. Fade and scale from 0.96 in `Motion.fast`. Never `showDatePicker`.
- **showStillDialog** (`still_dialog.dart`): a centred dialog over a page that is drawn once and
  then not at all, so only the dialog costs anything. The answer comes after it has left. Use
  it for a dialog in which something moves.
- **Gestures page:** switch rows of Settings; what Hold + shows is a list of rows that end in
  a 22dp tick circle, dimmed once four are picked. A drop has the icon its action has in the
  rest of the app (`AppIcons.expense`, `income`, `loan`...), never one of its own.
- **PinPad / PinPadSheet:** PIN set, change and disable use one sheet with the lock screen's
  keypad. A key acts on touch and its whole cell is the key (104dp wide, 56 to 88dp high by
  the screen); the circle is 14dp smaller than the row. Empty dots are 1.5dp rings, typed ones
  the accent. A wrong PIN turns the dots red and shakes them once (no shake with reduced
  motion); the next digit need not wait. Nothing in it changes size while a PIN is checked.
  On a sheet the keys are `colors.track`, on the page `colors.card`.
- **Lock screen:** app icon 64dp, "Enter your PIN", the keypad; no bar. The fingerprint key is
  bottom left, only when Fingerprint is on.
- **CheckCircle, DayLabel:** the shared tick circle and the shared day label of grouped
  rows.
- **AppFilterChip `largeTarget`:** the chip keeps its 36dp look; the tap area and the one
  screen-reader node are 48dp (Ledger filters, Add loan, New group).
- **Segmented control with no selection** (`SegmentedTabs` / `PillTrack`, `selectedIndex` -1):
  the pill fades out in place over 150 ms, fades in on the next pick without gliding, and
  glides between segments as before (300 ms, `Cubic(0.77, 0, 0.175, 1)`). Reduced motion:
  it appears and disappears.
- **Insights periods:** top bar Month | 3 months | 6 months | Year; Range pill Last month,
  Fiscal year, All time, Custom range. A top-bar period shows the pill as inactive "Range";
  a Range period shows it active with its name and clears the tabs.
- **Insights motion:** a changing card glides its height (`AnimatedSize`, 300 ms, release
  curve, top aligned); bars, ring, trend line and share lines tween to the new values
  over 300 ms with ease-out and no bounce; small money figures use `RollingAmount`; a card
  that a period does not use fades and glides out of its slot; no placeholder on a period
  change. Reduced motion: values jump.
- **Accessibility:** `test/ledger_settings_a11y_test.dart` covers tap targets, labels,
  contrast (light and dark) and 2x text on Settings, Ledger (three segments), Group detail,
  Add loan, Split bill, Payment methods, Rules and Link to PC.

### Planning (2026-12, 1.10.0)

- **Plan** (`lib/screens/plan_screen.dart`): a pushed page on `PageTopBar` with
  `SegmentedTabs` (Budgets, Bills, Goals). Header: the hidden-amounts eye,
  `AccountPickerButton` (with `ledgerId` / `onSelected` it lists accounts only and leaves
  Home's alone), then "+". Sections are `SectionHeader` + `AppCard.group`, 24 apart; 16
  under the tabs. Each tab opens with a summary card: `largeTitle` tabular figure and,
  for the limit and bills, an 8dp bar (limit: spent accent, `expense` when over, bills
  `warn` hatched; bills: paid `income`).
- **BudgetRow** (`lib/widgets/budget_row.dart`): the one budget row of Home and Plan.
- **Bill tile** (`lib/widgets/bill_tile.dart`): the one way a bill is drawn (Plan rows,
  Paid and Finished rows, bill page head): the bill's emoji or icon, else its category's,
  on the `CategoryTile` of the category's colour. Never draw a bill with a bare
  `CategoryTile`.
- **Bill row:** `AppListRow` (its `leading` is the `BillTile`) with a compact `TonalPillButton` ("Pay"); Upcoming rows have
  none. The "To pay" list is by due day, late first with an `expense` caption. Tap opens the
  bill page, long press `AppPopupMenu`. Paying uses the Undo prompt with a check icon
  (`AppSnackBar.undo(icon:)`).
- **TonalPillButton:** `compact` is the 36dp pill inside a 48dp target for list rows;
  `neutral` is the quieter second of a pair (field fill, primary ink: "Take out").
- **Bill page** (`lib/screens/bill_screen.dart`): head card (bill tile, amount, due
  line) with a 52dp stadium `FilledButton` and one "Skip this time" text action, then
  `AppCard.group`s for facts (Ends and Note only when set) and history (`SwipeToDelete`).
- **Bill sheet** (`lib/widgets/bill_sheet.dart`): `FormSheetShell`, Delete on the title
  row, two-up `SheetPair` fields that stack above 1.3x text. Rarely changed fields sit
  under a "More options" / "Fewer options" row (accent 14/w600 with a chevron, 48dp);
  a field error is shown even while they are folded away. A 64dp `FormPreviewTile` left
  of Name, as in the goal sheet, is the "Choose icon" button.
- **Choose icon** (`lib/widgets/bill_icon_sheet.dart`): `FormSheetShell`, the shared
  Icons / Emoji switch, `FormIconGrid` (first cell: the category's icon) or `EmojiPicker`
  with its own `choices`, then Cancel / Done. No colour row.
- **Sheet footer** (`FormSheetShell`): the body scrolls and the footer (Cancel and the
  pill, or the calculator keys) stays above the keyboard. Below 240dp of room (landscape,
  very large text) the footer scrolls with the body instead. A sheet with no footer
  passes `null`.
- **Sheet fields** (`lib/widgets/form/sheet_pick_row.dart`): `SheetPickRow` (a field that
  opens a picker) and `SheetPair`.
- **Chooser sheet** (`showPopupChoice` / `showPopupChooser`, `popup_menu.dart`): every
  short list is a bottom sheet of 52dp `ChooserRow`s with hairlines between, an accent
  tick on the current one and an optional caption; `subtitle` says what the choice does. Anchored menus (overflow, account,
  filters) are unchanged.
- **Category picker sheet** (`lib/widgets/category_picker_sheet.dart`): "Choose category",
  every category in four scrolling columns of the shared `ChoiceTile`, then "New";
  unavailable ones at 40% with a caption saying why. The Add screen keeps its inline grid.
- **Budget sheet** (`lib/widgets/budget_sheet.dart`): category budget and monthly limit:
  Delete on the title row, `AmountField`, one caption, Cancel / Save.
- **Goal card** (`lib/widgets/goal_card.dart`): `AppCard` with a 48dp `GoalRing` (5dp
  stroke) around the glyph, name, saved of target, the monthly pace and a chevron. The
  goal page's ring is 148dp with a 12dp stroke and shows the saved check when reached.
  The ring fills with `MeterFill`.
- **Sheet icon grid** (`SheetIconGrid`, `widgets/form/form_sheet.dart`): the paged icon
  grid of the shared form sheet, also used by the goal sheet.
- **Snackbars** use a fixed 12dp radius (`Radii.fieldRadius`), so a message of several
  lines is never an oval.
- **Safe to spend card** (`lib/widgets/safe_to_spend_card.dart`): hero in `largeTitle`
  tabular figures, an 8dp `MeterFill` bar (spent `expense`, bills `warn` hatched, rest
  `track`); over plan turns the figure `expense`; without budgets it is an `EmptyState`.
  The whole card opens Plan.
- **Review page** (`lib/screens/review_screen.dart`): a pushed page on `PageTopBar`
  ("<Month> in review", account and days; hidden-amounts eye and share). `StatStrip`
  Spent / Income / Kept, the comparison line, then `SectionHeader` sections 24 apart. Its
  cards (`lib/widgets/review_sections.dart`) are also the shared picture, drawn at 393dp,
  always light.
- **Review card** (`ReviewCard`, Home): under the money bar: a 40dp accent tile, title,
  "Kept …" or "Over income by …", and a 48dp × that puts it away.
- **Insights review row:** under the summary strip while the period is Last month: a
  hairline, then a 56dp row with a chevron.
- **TrendLine** (`lib/widgets/spend_comparison.dart`): arrow, figure and tail; Home's
  comparison and the review's.

### Selecting in a list (2026-12, 1.12.0)

- **Selected row** (`SelectionFill`): the whole row fills with `accent`, edge to edge and clipped to
  the card; title, subtitle, amount and marks turn `onAccent`; the category tile keeps its look on
  a `card` backing (`CategoryTile.backing`). `Motion.fast`. No tick circles: those are for sheets.
- **Top bar** (`TopBarSelection` on `AppScreen`): close on the left, "3 selected" right after it at
  the collapsed title size, Select all on the right, both `TopBarAction`s on the 20dp edges. Nothing
  else; the bar keeps its height.
- **Selecting bar** (`SelectionBar`): the tab bar's own capsule and items (`FloatingBarFrame`,
  `FloatingBarCapsule`, `FloatingBarItem`) in its place, without Add: up to five equal actions in
  `textPrimary`, delete in `expense`. One that cannot apply is dimmed to 35%, and a tap says why.
  Wide windows: centred, at most 480.
- Money cards on the screen total the selection, pinned or not.
- After an action selecting ends and the Undo card says what changed ("3 entries moved to Food").

### Bank SMS (2026-12, 1.11.0)

- **Review sheet** (`SmsReviewSheet`): `FormSheetShell` with `itemBuilder` (a long body built as
  it scrolls), `FormSectionTitle` sections 24 apart with the count at the end (`trailing`,
  caption), rows in one card, `FormSheetFooter` with "Add 4", or "Done" when nothing is ticked.
- **Tick rows:** `AppListRow` with `CheckCircle` at its end, 12 from the amount; the whole row is
  the target. Title and subtitle are one line each, so every money row is one height.
- **Amount caption** (`AppListRow.amountCaption`): the date under the amount, at the subtitle's
  size, text-secondary. At large text both move under the subtitle (`amountBelow`).
- **Amounts** as History: "−" expense colour, "+" income colour; moved money has no sign.
- **Question card:** "Between your own accounts?", one at a time, "1 of 4" at the heading. The
  subtitle is the weekday and time; the bank's own words sit in a quiet box (`field`,
  `Radii.fieldRadius`, 12/8 padding, caption, up to 3 lines). Three equal compact
  `TonalPillButton`s (Yes, No, Not sure) 8 apart inside the card's 14 padding, stacked at large text.
- **Select all beside Ready:** a 24dp `AppIcons.selectAll` in accent after the count, its glyph on the
  sheet's right edge, 48dp target. The target reaches into the space around the heading.
- **From SMS on Transaction details** (`SmsOriginSection`): `SectionHeader` and a `FormGroupCard`
  between Split with and Receipt: Bank or Wallet, "What was this?" (chevron), "Original SMS" (opens in
  place, `Motion.base`). "Imported" with one row when the message is not on this phone.
- **Fold row:** title, count and chevron, at least 48dp, closed when the sheet opens, announced
  as an expandable button. Its rows open in the same card under it.
- **Action snack bar** (`AppSnackBar.action`): the Undo card with another verb ("Try again",
  "Open settings").
- **Explanation before a permission** (`askForSms`): `FormSheetShell` with the lead as its
  subtitle, one `SettingsCard` of four `SettingsRow`s (title up to 3 lines, `note` in full),
  footer "Not now" and "Continue".
- **Text page** (Privacy): `PageTopBar`, then sections of a 16/w600 heading and a caption
  paragraph, 16 apart, on the 20dp edges.
- **List sheet** (`SmsListSheet`): Allowed senders and My accounts. A subtitle says what the list does; one
  `AppCard.rows` holds `AddRow`, then `GroupRow`s, newest first, each with `RemoveRowButton`. A removed row turns into
  "GIBL removed" with an Undo pill in its place. Done adds what still stands in the box. No second add button, and
  nothing that can only be found by swiping.
- **A list that grows by typing** uses `AddRow` (`widgets/add_row.dart`) as its card's first row: tile, hint, Add pill,
  and why a value was refused under it. Shared with `GroupPeopleCard`.
- **Menu count:** `PopupItem.value`, accent w600 at the row's end.
- All bottom sheets clip to their rounded top (`bottomSheetTheme`).
- One-time codes are always masked.

### Automatic tracking (from 1.18.0)

- **Page:** `PageTopBar`, one caption line, then `SettingsCard`s: what to do, Bank SMS, App notifications. A listener
  the phone stopped is said in the expense colour on the row and in Settings, value "Fix".
- **App rows:** `SettingsSwitchRow` with `leading` (also on `SettingsRow`): the app's own icon at 28 in the 40dp tile, or
  its first letter. `titleMaxLines` 2.
- **"Add another app":** `SearchField`, then "Sent a notification" and "All apps"; while searching, one card of matches. A
  row stays where it is when switched on. Rows are `AppCardSegment`s, built as they scroll into view.
- **"Access is still off":** the "Keep it working" sheet's look, with two numbered rows, a `note` each and "Open".
- **"Spent or received?"** has the look of the own-accounts question card: "Spent" tinted, "Received" and "Not sure" neutral.
- **Row icon as a button** (`AppListRow.onIconTap`): a 48dp target around the tile, nothing moves; TalkBack gets the
  action "Choose category".

### Shared pictures and PDFs (from 2027-01)

- **One page** (`lib/report/report_page.dart`) for events, groups and Insights. Never draw a report of your own: give it
  a `ReportHead` and `ReportSection`s. White (`lightSurface`), no cards, no icons, no coloured header.
- **Picture:** 393 wide, sides 24. Title 24, quiet lines, label, amount 40, up to three facts. A section is 28, a
  hairline, 20, its title (16, semi-bold), 10, then its rows: name 15, quiet line 13, amount at the right edge.
- **A4:** 595 x 842, sides 48, the same type at 0.72. The total stands beside the title; lists are tables with quiet
  column names and hairlines, amounts on the right.
- **Colour** only for data: category colours, accent and `held` in charts, `income` and `expense` for a balance.
- **Footer:** the app icon at 20, "Made with Dhadda", the day it was made, and "Page 2 of 3" past one page.
- **Share card:** `FormSheetShell` titled "Share event", `SegmentedTabs`, the preview on `track`, Save at the left and
  Share at the right (Copy for text). Save stays in the app's words: "PDF saved."

## Copy

User-facing text is minimal and never carries icons, colours or spacing of its
own. Labels stay one or two words (Payment Method and Received In on Entry
details, Receipt, Note);
buttons are single verbs (Create, Done, Cancel, Save, Delete). Input fields
use plain nouns as placeholders — "Category name", "Event name", "Account
name", "Merchant", "Note" — with no examples, parenthetical hints or
explanatory sentences. The merchant add row reads "Add “text”". The reorder
helper reads "Drag to reorder" (the category and group-type grids, where a tap
also edits, read "Tap to edit · Drag to reorder"); no other helper text is added. The standalone
PWA follows the same wording.

Say "Transaction" where the type does not matter: "Add transaction" on empty
states, the launcher shortcut and the widget; "Transaction details"; "Delete
transaction". Keep Expense or Income where the type is known: the Add screen
title, groups, split bill, type pills and filters.

## Light / dark

`themeMode` is persisted (`system|light|dark`); `AppTheme.build` creates both
themes from the same seed. Status-bar icons follow brightness. The active
accent can come from the user's preset or from the Android wallpaper.

## Web mirroring

Web Ledger (2026-12-15): Home's KPI card (`.kpi.eq`, four cells), History's toolbar
look, table rows (`.lg-row`) and sticky side panel (`#hist-side`); one shared
toast (`js/toast.js`, `.dh-toast`) for Undo messages.

Web choice tile (2026-12-15): `js/tiles.js` + `css/tiles.css` are the phone's
`ChoiceGrid` / `ChoiceTile` once, used by the Add drawer (categories, payment
tiles) and History > Categories; sizes are the generated `--tile-*` tokens
(`--tile-h` 72, `--tile-r` 16, `--tile-border` 1.5, `--tile-gap` 8, `--tile-icon` 32,
`--tile-icon-alpha` 14%) from `metrics.form` and `web.tile` in `design/tokens.json`.
Selected = accent outline + accent label; a category's icon colour never
changes with selection, a payment tile's icon follows its label. Section titles
use `.ct-head` (20px title, accent "+ New"). Never copy the tile markup in a page.

`design/PARITY.md` lists each screen and marks "web pending" where the
standalone PWA (`webapp/`) has an older presentation. Flutter-web shares the
same Dart widgets as Android. Warning: the PWA loads hand-written
`webapp/css/tokens.css`; generated `design/tokens.css` and
`archive/web-v2-prototype/tokens.css` have different values. Do not assume the
three are identical. When Android UI changes, update the web and PARITY.md in
the same task, or mark the row web pending with a reason.
