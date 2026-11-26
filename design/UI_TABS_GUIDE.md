# Dhadda — UI reference for the four main tabs (paste-ready)

> Use this with the screenshots of Home, History, Insights and Lent. It describes
> the **current source** (including staged, not-yet-committed changes) on branch
> `widgets-v2`. Older prose docs (`docs/DESIGN_STATUS.md`,
> `docs/REPORT_APP_DESIGN.md`) are partly stale; this file follows the code.
> Source files live under `lib/`; tokens come from `design/tokens.json`.

## 0. App shell — `lib/main.dart`

- One Flutter codebase for Android and web. `RootShell` = 4 tabs in an
  `IndexedStack` (state, scroll offsets and filters survive tab switches):
  Home (0) / History (1) / Insights (2) / Lent (3).
- Phone: one floating bar on all four tabs (`FloatingBottomBar`): a capsule
  with four equal items using `assets/icons/nav_*.svg`, a 12 dp gap and a
  64 dp round Add button. Width > 900 dp: left `NavigationRail` unchanged
  (224 dp, extended, brand + footer) and no floating bar; wide top bar has
  page title, `Search entries` field, theme cycle button, `Add` button and
  the avatar.
- Settings is a **pushed route** from the per-tab avatar, never a 5th tab.
  The shared `SettingsAvatarButton` is a 40 dp circle (accent at 14 % over the
  surface) with a 48 dp effective tap target; it is the top-right item on
  History/Insights/Lent, with no name or greeting. PIN/biometric lock gates
  the whole shell when configured.
- Content max width 960 dp (`kPageMaxWidth`), page margin 16 dp, phone
  horizontal gutter 20 dp (`Spacing.screen`). Scroll-bottom padding
  `tabScrollBottomPadding` = system inset + 64 dp bar + 18 dp + 24 dp;
  one-handed pinned controls use inset + 64 + 18 + 12.
- The round **Add** button is part of the shared phone bar on every tab:
  accent fill, 28 dp `Icons.add`, 18 blur / 6 y shadow; it opens the Add
  flow on Home/History/Insights and the new-loan dialog on Lent. Wide uses
  the top-bar Add button.
- Keyboard shortcuts (`N` = Add, etc.) are disabled while typing.

## 1. Shared design language

- **Palette** (`lib/theme/palette.dart`, roles from `tokens.g.dart`):
  `background`, `card`, `surface2`, `cardBorder`, `hairline`,
  `textPrimary`, `textSecondary`, `accent`, `onAccent`, `expense`, `income`,
  `warn`, `lent`, `track`, `field`, `selectedFill`.
  Dark "Ink": bg `#0B100F`, surface `#121A18`, surface2 `#18221F`,
  text `#ECF3F0` / `#8E9E99`, accent `#7BDCC0`, expense `#F2A092`,
  income `#8FD3A9`, warn `#E9C27A`, lent `#A9A6F0`.
  Light "Paper": bg `#F5F3EE`, surface `#FFFFFF`, surface2 `#EFEDE7`,
  text `#14201D` / `#5C6B67`, accent `#0E8C76`, expense `#B84B3C`,
  income `#23784A`, warn `#8A6411`, lent `#5B57C9`.
  Accent can be re-seeded by the user (`ColorScheme.fromSeed`); 12 accents
  plus Material You on Android. Direction is carried by colour, not sign
  alone where possible; amounts use tabular figures.
- **Spacing** 4/8/12/16/24/32; **radii** icon 10, field/input 12, card 18,
  large card 20, sheet 24, segmented 14, pill 999; **sizes** min tap 48 dp,
  icon tile 36 dp, glyph 19 dp, segmented height 44 dp (3 dp inset, 11 dp pill).
- **Type roles** (`lib/theme/typography.dart`): `largeTitle` 34/700/−0.6,
  `heroAmount` 56/700/−2, `sectionTitle` 20/600, `title` 17/600,
  `body` 16/400, `statValue` 17/600, `amount` 15/600, `caption` 13/400,
  `captionStrong` 13/600, `button` 15/600. Amounts are tabular.
- **Motion** (`Motion.fast/base/slow` = 150/250/350 ms, `easeOutCubic`,
  sheets/rows may use `easeOutBack`); zero duration under reduced motion.
- **Components**: `AppCard` / `AppCard.group` (flat card, 1 dp `cardBorder`,
  radius 20, no elevation; hairline dividers only *between* rows), `SegmentedTabs`
  (44 dp full-width `card` track, 1 dp `cardBorder`, raised `selectedFill` pill,
  haptic on change), `AppChip` / `AppListRow` (shared chip and category row),
  `MoneyText` (currency symbol 0.62× size in `textSecondary`, grouping, no
  decimals by default; default symbol `रू`), `AmountText` (signed −/+ with
  expense/income colour), `EmptyState` (44 px tinted circle, 20 px icon,
  caption, optional action), `CategoryTile` (36 px tile at 14 % category
  tint), `ProfileAvatar` / `SettingsAvatarButton`, `SectionHeader`,
  `EventBranchGroup`, `showEntryActions` (shared edit dialog).
- **No glass / blur** in these tabs. Depth = flat surfaces + hairlines + the
  Add button's shadow; the only gradient is the 120 dp background scrim
  behind the floating bar. Status bar is transparent via `AnnotatedRegion`.

## 2. Collapsing top bar — all four tabs

`lib/widgets/collapsing_top_bar.dart`, tokens in `lib/theme/top_bar_tokens.dart`.

- Pinned `SliverPersistentHeader`: 132 dp expanded → 56 dp collapsed over the
  first 76 px of scroll (`t = offset / 76`). Background = `colors.background`,
  1 dp bottom divider (dark `#1E2623`, light `#DCE5E1`) whose alpha = `t`.
- Title (38/700, letter spacing −0.8) scales 1 → 0.55 (~21 sp) from the left
  using `Transform.scale` — **never** by animating font size; bottom padding
  16 → 8. Accessibility font scale capped at 1.15.
- Trailing icons scale 1 → 0.88 from the right; 56 dp layout tap targets keep
  a >= 48 dp visual target when collapsed.
- On scroll end it snaps past 34 dp (45 %) to either end: 200 ms
  `easeOutCubic`; reduced motion jumps. A new touch cancels the snap.
- `AppScreen` (`lib/widgets/app_screen.dart`) is the single scroll scaffold for
  all four tabs: the shell owns the safe area and the one floating nav/FAB,
  while the screen supplies only its content slivers. Scroll extent equals
  content height, physics are `ClampingScrollPhysics`, and the bottom clearance
  for the nav/FAB is the only trailing space. The bar collapses only on tabs
  with enough real content to scroll.

## 3. Home — `lib/screens/home_screen.dart`

**Top → bottom:** pinned bar (account row above the title) → optional
BS-calendar note → sections → bottom clearance for the floating bar (Add lives
in the shared bar).

- Bar title = tappable month (`monthStr`: "November 2026" AD / "Mangsir 2083"
  BS; year in `textSecondary`) with a 22 dp `keyboard_arrow_down`; semantics
  and swipe/tap gestures unchanged. Collapsed bar keeps the title and the
  `more_vert` button; Edit Home and Sync are no longer bar icons.
- Account row (above the title, fades out by 50% collapse): 40 dp avatar,
  name or "Set your name" over a 13 sp greeting "Good <daypart> · <Account>",
  an icon-only `switch_account_outlined` button that opens the Accounts sheet
  and the overflow button. Tap on the avatar/name opens Settings.
- Overflow menu: 224 dp surface2 card with Edit home, Sync now, Scan messages
  (shared `scanSmsNow` helper), Link to PC (`onLinkToPc`) and Settings.
- Sections are user-reorderable/hideable via persisted `store.homeLayout`
  (`lib/home_layout.dart`). Default visible: Balance, Stats, By category,
  Budgets, Events, Recent. Hidden by default: Today, Daily rhythm, Forecast.
  Balance is locked first; Budgets/Events are skipped when empty. Uniform
  24 dp gap between sections; 12 dp from a section title to its card.
- **Balance**: caption "Balance" (` · Overspent` in expense colour when the
  balance is negative and visible), 56 sp hero amount (`MoneyText`) coloured
  by sign only (deficit = expense, surplus = income, zero = primary; no minus
  sign); hidden mode shows `रू ••••` with no cue; plain 22 dp eye icon in the
  right gutter with a 48 dp tap target toggles it.
- **Stats**: one card, 14 dp vertical padding, 3 equal columns with 16 dp
  horizontal padding and 1 dp hairline dividers: "Spent" (expense), "Income"
  (income), "Lent out" (primary); 12 sp labels over 17 sp `statValue` figures,
  masked when balance is hidden.
- **By category**: section header + card with a proportional tappable
  segment bar (top 6 categories + "Others", 6 dp tall, 3 dp gaps, radius 3,
  6 dp min segment, unselected alpha 0.38, no glow or divider), then 44 dp
  rows: 32 dp tile, 15 sp/500 name, 13 sp percent (`<1%` for fractions),
  15 sp/600 amount (76 dp minimum, right aligned); selected row uses
  `selectedFill` with radius 12.
- **Budgets**: grouped card rows — same compact 32 dp tile, 15 sp name and
  13 sp percent, "Over by X" or "X of Y", 6 dp progress bar (category colour,
  expense when over).
- **Events**: card of `EventBranchGroup`s, collapsed initially.
- **Recent** (untagged entries, max 5): "See all" (accent, 14 sp/500) →
  History; one card using the shared `AppListRow` (note or category,
  "day · category · account", coloured amount).
- Optional **Today**: 64×64 ring (6 dp stroke), `%` or today icon, "Today"
  + 24 sp amount + "Today X" / "X over today" / "X left today". Non-current
  month: "Today only appears in the current month."
- Optional **Daily rhythm**: 64 dp daily bar chart (radius 2, capped height);
  future/zero = `track`, >2× average = expense, today = accent, else muted;
  footer "Tap a day to open History" and "1 – N".
- Optional **Forecast**: "Projected month end" + amount + days-left copy;
  before day 5 "A forecast appears after five days.", closed months show
  "Month total" / "Closed month".

**Interactions:** tap month → date picker ("Jump to month"); horizontal drag
>= 56 px pages months (haptics, slide/scale/fade 350 ms); category bar/row
tap or long-press toggles spotlight (tapping active clears); eye toggles
hidden balance; Recent tap/long-press → edit dialog; swipe left (0.32
threshold) → Delete + Undo snackbar; rhythm tap → `onOpenDay` (History);
pull-to-refresh → sync + SnackBar. Empty Recent: `EmptyState` "No entries
yet." with "Add expense" action.

## 4. History — `lib/screens/history_screen.dart`

**Top → bottom:** collapsing bar → 20 dp → `SegmentedTabs` (Entries /
Categories / Events) → view content. Views fade + rise 6 px over 250 ms on
change.

- Bar title "History"; trailing: `file_download_outlined` "Export CSV" (dim
  when no results) then `SettingsAvatarButton`. Sync and the calendar action
  are no longer in the bar; the date picker is the search field's trailing
  icon.
- Segments sit 20 dp under the bar, but move to just above the floating bar
  when `store.oneHanded` is on (bottom inset + 64 + 18 + 12 dp).
- **Entries**: collapsible search + filter block fades/shrinks away over the
  first 220 px of scroll. Search field is 12 dp under the tabs: 44 dp tall,
  radius 14, card fill and 1 dp cardBorder, 14 dp padding, 18 dp search icon,
  15 sp hint "Search notes, categories, modes", trailing 48 dp
  `calendar_today_outlined` "Jump to date" (plus "Clear search" when typed),
  300 ms debounce. Filter `AppChip`s (horizontal scroll, 12 dp under the
  field): All / Expense / Income / Category (chevron popup), plus conditional
  date and account chips with close icons, plus "Clear" text button.
- Entries list: day headers 22 dp above / 8 dp below, "TODAY" / "YESTERDAY"
  / short date (12 sp weight 600, letter spacing 0.6, uppercase, secondary)
  with a 13 sp tabular net amount; one clipped card of shared `AppListRow`s
  with hairlines, expense/income amounts signed `−` / `+`, `attach_file` 14
  if receipt. Days newest-first. Event-tagged entries fold into an
  `EventBranchGroup` at their newest position; untagged stay chronological.
- Empty: "No entries yet. Add one from Home." or `search_off` "Nothing
  found." + "Clear filters" action.
- **Categories** view: header "Categories & budgets" + accent "New";
  reorderable cards (32 dp tile/18 dp icon), 15 sp/600 name, "X spent ·
  Budget Y" or "No budget" (expense colour when over), "Customize" edit icon,
  `drag_handle`; drag reorder via `ReorderableDragStartListener` (lift scale
  +1.5 %). Empty: "No categories yet." / "Add category".
- **Events** view: header "Events" + accent "New"; per event an
  `EventBranchGroup` + divider + "Share", "Edit", "Delete event" (red) text
  buttons. Empty: "No events yet." / "New event".
- **Event group** (`lib/widgets/event_branch_group.dart`, also on Home):
  36 dp event-colour tile, 15 sp/600 name, "N entries · Spent रू X" caption,
  up/down chevron; nested rows have a 32 dp tile, 28 dp left indent and a
  1 dp hairline above each. No tree connectors or dots.
- **Dialogs**: new/edit event (Name "(Trekking, Outing...)", Note, 6-column
  icon/colour grids); delete event confirm ("Its entries stay in History,
  just untagged."); new/edit category (Name, "Monthly budget (0 = none)",
  icon/colour grids, Delete except "other", confirm "N entries move to
  Other."); date picker; CSV export `expense-yyyy-m.csv`.
- Row tap/long-press → details page (edit icon there opens the prefilled
  `AddScreen`, "Edit expense"/"Edit income", "Save changes", "Always put …?"
  rule snackbar). Swipe
  delete → "Deleted …" + Undo. No loading spinner on this tab.

## 5. Insights — `lib/screens/insights_screen.dart`

**Top → bottom:** collapsing bar ("Insights" + avatar) → period segments →
summary → forecast → category donut → "How you pay" → monthly rhythm →
money on loan → largest expenses.

- Period `SegmentedTabs` sit 20 dp under the bar (hidden in one-handed mode,
  then pinned above the floating bar in an opaque `AppCard` using the pinned
  bottom offset): `Month`, `3 months`, `6 months`, `Year`, plus `Fiscal year`
  when supported. Fiscal shows a caption like
  `FY 2083/84 · 1 Jan 2026 to 31 Dec 2026` (BS dates/Nepali month names in
  BS mode). Full width, equal segments, 12.5 sp labels.
- Empty period: content-sized `AppCard` with a centred
  `EmptyState(query_stats)` "No activity in this period." (no fixed height or
  extra scroll space).
- **Summary card**: caption "Spent this month" / "Spent in the last 3/6/12
  months" / "Spent this fiscal year"; 56 sp `MoneyText` in `expense`;
  comparison line vs previous period; hairline; mini stats "Income" /
  "Net" / "Daily average" (11 px captions + 15 px values).
- **Forecast card** (only while the window is running): `trending_up` 20 dp
  in accent, "Month-end forecast", amount, "At the current daily pace".
- **"Where it went"**: 168×168 donut (`_RingPainter`, 14 dp thickness,
  0.018 rad gaps, track = `colors.track`), centre = total spend + "spent";
  legend rows; > 5 categories fold into "<n> smaller categories" at 45 %
  `textSecondary`.
- **"How you pay"**: stacked 8 dp bar (3 px gaps, radius 4, flex ∝ amount)
  + account legend; top 5 accounts plus "Other accounts" tail
  (`computeHowYouPay` in `lib/insights.dart`).
- **"Monthly rhythm"**: paired spend/income bars (5–12 dp wide, <= 88 dp
  high, radius 3, current month full colour, others 35 % alpha), 10 px
  labels (current month accent/w600), legend "Spent"/"Earned", footer
  "Highest: <money> · <month>".
- **"Money on loan"** (section header with trailing "Now", 13 sp
  `textSecondary`): one grouped card, 16 dp padding, rows "To receive" /
  "To return" — 15 sp/500 label, 15 sp/600 tabular value, hairline between.
- **"Largest expenses"**: up to 8 shared `AppListRow`s in one card — note or
  category, "day · category", amount in `expense`. Sections are 24 dp apart.
- Interactions: period tap = haptic + re-render; account legend tap (except
  "Other accounts") opens History filtered to that account; expense row tap
  → shared `showEntryActions` edit dialog. No drag/reorder, no spinner.

## 6. Lent — `lib/screens/lent_screen.dart`

**Top → bottom:** collapsing bar ("Lent" + avatar) → summary card → 20 dp
→ direction segments → 12 dp → status chips → loan list.

- **Summary** (`AppCard.group`): two identical rows "To receive" (nav
  `nav_lent.svg` handshake) and "To return" (`outbox_outlined`), each with
  14 dp padding, a 40 dp/12 dp-radius tile at 12 % accent with an accent
  icon, a 13 sp `textSecondary` caption over a 22 sp/600 `MoneyText`, and a
  fixed 104×34 dp pill (radius 17, accent at 14 %) "Lent" / "Borrowed" that
  opens the full-screen Add loan form preset to that direction.
- Toggles (hidden in one-handed mode, then both pinned at the bottom):
  `SegmentedTabs(['Lent','Borrowed'])` and left-aligned `AppChip`s
  "Pending" / "Settled" / "All" in a horizontal scroller.
- Loan card (`AppCard`, key `loan-<id>`): header row = 40 dp avatar, person
  name, "<Lent|Borrowed> <money> · <day>" caption, pending amount (green if
  settled, red otherwise), chevron; 4 dp progress bar
  `(totalLent - pending)/totalLent` on `track`, filled income/accent.
  `AnimatedSize` (250 ms) expands to: optional "Note: …", principal line,
  repayment lines ("Returned/Paid back …"), top-up lines ("Lent more /
  Borrowed more …"), a reminder row ("No reminder" or "Once · day · time",
  trailing "Change"), and buttons "Lend more"/"Borrow more",
  "Repayment"/"Paid back" (only when not settled), and red "Delete".
- **Dialogs**: top-up ("Still pending: <money>"); repayment (amount prefilled
  with pending; "<name> settled up!" when fully paid); reminder ("Remind me
  to ask <name>" / "Remind me to return to <name>", `SwitchListTile` "Remind
  once", date + time pickers, default tomorrow 9:00, exact-alarm guidance
  with "Open settings" if needed). Delete is immediate, no confirmation.
- Empty: `SliverFillRemaining(hasScrollBody: false)` centres the card in the
  visible area below the chips, with an `EmptyState` using the `nav_lent.svg`
  handshake — "No lent money here yet."
  / "No borrowed money here yet.". No FAB belongs to this tab; the shared
  floating Add button (and the Lent launcher shortcut) opens the Add loan
  screen using the current Lent/Borrowed toggle.

## Shared form components (now used on Add)

- `lib/widgets/form/` (barrel `form.dart`): `FormScaffold` (56 dp bar, 48 dp
  back target, 20 sp/600 title, optional trailing actions, 20 dp body padding,
  hairline fading in on scroll), `AmountField` (plain 96 dp minimum card,
  13 sp caption, 0.62× currency symbol and 44 sp/700 tabular input, numeric
  keyboard, no focus border), `ChoiceTile` (always 1.5 dp border, 150 ms
  cross-fade, accent/onAccent when selected, selection haptic),
  `FormGroupCard`/`FormRow` (56 dp rows, 16 dp padding, 20 dp plain icon,
  12 dp gap, 48 dp-inset hairlines) and `PinnedSaveBar` (56 dp/28 dp-radius
  accent button, 20 dp side margins, 24 dp scrim, clears insets/keyboard).
- `AppCard.group` gained an optional `dividerIndent` for the inset form rows.
  `ChoiceTile` also accepts radius/padding/replacement content and a long
  press; `AmountField` accepts the amount formatter and focus behaviour;
  `SegmentedTabs` accepts a semantic `selectedColor`.

## Add expense / Add income (part 2) — `lib/screens/add_screen.dart`

- `FormScaffold` bar with "Add expense" / "Add income"; 12 dp → `SegmentedTabs`
  Expense / Income (labels only, selected label in `expense` / `income`);
  16 dp → `AmountField`; 24 dp → "Category" header (20 sp/600) with an accent
  "New" text button (18 dp add icon, 15 sp/500, 48 dp target); 12 dp → grid;
  24 dp → "Payment" header; 12 dp → payment tiles; 24 dp → details
  `FormGroupCard`; 24 dp → "Receipt optional" header; 12 dp → `ReceiptField`.
  Save is `PinnedSaveBar` with "Save expense" / "Save income" ("Save changes"
  when editing).
- Category grid: non-scrolling `GridView`, 3 columns (2 under 340 dp),
  48 dp extent, 8 dp gaps; fixed-size `ChoiceTile`s with radius 24, 12 dp
  horizontal padding, a 20 dp icon slot (18 dp icon), 6 dp gap and a 13.5 sp
  ellipsised label. Icons are one outlined family at one size, category colour
  when unselected, `onAccent` when selected; "Other" uses `textSecondary`.
  Long-press still enters reorder mode.
- Payment tiles: "Payment" is the section and payment-method label (data keys
  unchanged); the bank glyph is only for ledger accounts. Four equal 72 dp
  `ChoiceTile`s, radius 16, 8 dp gaps; a 24 dp icon above a 13 sp label with an
  8 dp gap, centred, no inner squares. Icons: `money_outlined` (cash/default),
  `account_balance_outlined`, `credit_card_outlined`,
  `account_balance_wallet_outlined`; unselected icon/label are `textSecondary`
  at full opacity.
- Details card (`FormGroupCard`, hairlines inset 48 dp): row 1 has two equal
  halves with a 1 dp vertical hairline — `calendar_today_outlined` + date and
  `schedule` + time, each opening its own existing picker. Row 2:
  `account_balance_outlined`, "Account", the active ledger's name and a
  chevron; tapping opens the account sheet to pick a book for this entry.
  Row 3: `event_outlined`, "Event" 15 sp/500, right-hand value 15 sp
  (`textSecondary` "No event" or event name in `textPrimary`) and a chevron;
  the underlined dropdown is gone and the existing event picker still opens.
  Row 4: `notes_outlined` + borderless, unfilled 15 sp note field,
  hint "Note (optional)", 1–4 lines, 16 dp vertical padding, accent cursor.
- Receipt: one `AppCard`; 56 dp top row with `attach_file`, "Add receipt" /
  "1 receipt" / "2 receipts", and two minimal 48 dp icon buttons (22 dp
  `image_outlined` gallery, `photo_camera_outlined` camera), no plus. With
  photos, an inset hairline precedes a row of 76 dp/12 dp-radius thumbnails
  (10 dp gaps, 14 dp padding), each with a 22 dp close-on-shadow remove
  button; tapping a thumbnail opens the existing viewer.
- Edit: `showEntryActions` now pushes the same `AddScreen` prefilled from the
  entry (amount, note, category, payment, date/time, event, receipts) with
  title "Edit expense"/"Edit income" and "Save changes"; update, receipt
  change planning, rule snackbar and capture cleanup are unchanged. Delete
  and Cancel are gone from the form.
- All existing defaults, amount validation, category rules, date/time/event,
  note, receipt capture and save behaviour are unchanged.

## Expense / Income details — `lib/screens/entry_details_screen.dart`

- Entry tap/long-press in Home Recent, History entries and event groups, and
  Insights "Largest expenses" now opens this full-screen page via
  `showEntryActions`; swipe-delete with Undo stays on the lists.
- 56 dp bar (like `FormScaffold`): back, 20 sp/600 "Expense details" /
  "Income details", a 24 dp `edit_outlined` (48 dp target) opening the
  prefilled prompt 11 `AddScreen`, and a `more_vert` overflow (48 dp).
  Overflow: Share, Split expense (+ "Soon" tag), hairline, Delete expense in
  the expense colour; Share/Split show a "Coming soon" snackbar, Delete closes
  the page then uses the existing Undo snackbar.
- Hero, centred 20 dp under the bar: 64 dp category-tinted tile (radius 20,
  28 dp icon), 20 sp/600 category name, 48 sp/700 expense/income amount with
  −/+ and a 0.62× symbol, then a 14 sp textSecondary "date · time" caption.
- 28 dp below: read-only `FormGroupCard` with 20 dp leading icons and
  textSecondary labels / 500-weight textPrimary values for Category, Account
  (bank icon, ledger name), Payment (method-specific money/bank/card/wallet
  icon), Event and Note ("No note" / "No event" muted; long notes wrap).
- 24 dp below: "Receipt" header with one 22 dp `more_horiz` button (48 dp,
  label "Receipt options"). Its 232 dp popup (shared `AppPopupMenu`, Home-menu
  surface) offers Add receipt (Camera/Gallery chooser), Replace receipt and,
  after a divider, Delete receipt (expense colour, Keep/Delete confirm).
  No receipt: a 56 dp "Add receipt" row with gallery/camera icon buttons.
  With receipts: a full-width 240 dp card (radius 20, cardBorder, field fill)
  with contain-fitted images; tapping opens the existing viewer. Multiple
  receipts become a pager with centred 6 dp dots 12 dp below.
- New `details` metrics were added to `design/tokens.json` and synced to
  CSS/Dart. Web uses the same Flutter screen; no separate web UI edit.

## Add loan — `lib/screens/add_loan_screen.dart`

- Replaces the new-person dialog. The Lent tab's shared Add button and the
  "Lent"/"Borrowed" summary pills push this full-screen route; the title is
  "Lend money" / "Borrow money" and the type follows the toggle.
- `FormScaffold` bar → 12 dp → `SegmentedTabs` Lent/Borrowed → 16 dp →
  `AmountField` → 24 dp → 20 sp/600 "Person" header → 12 dp → person card
  (40 dp circle avatar, accent at 12 %, initials or person glyph, borderless
  `Autocomplete` "Person name"; suggestions use the Home-menu surface).
  12 dp below: up to six `AppChip`s of recent people (newest first, unique),
  hidden when none; tapping fills the name. No contacts permission.
- 24 dp → read-only `FormGroupCard`: 20 dp icons and "Lent on"/"Borrowed on"
  with the date on the right; "Remind me" with a `Switch` and 13 sp subtitle
  "To ask <name>" / "To return to <name>"; when on, a two-halves date/time row
  (default tomorrow 9:00) and, only when exact alarms are unavailable, the
  existing guidance inline with "Open settings"; then the borderless note
  field. No payment row (the `Loan` model stores none).
- `PinnedSaveBar` "Save loan"; the existing "Need a name and a valid amount"
  validation is a 13 sp expense-coloured caption 8 dp above the button.
  Loan data, `parseAmount`, and the top-up/repayment/reminder dialogs are
  unchanged. `form.dividerWidth` was added and synced to CSS/Dart.

## Accounts (books) — `lib/widgets/account_switcher_sheet.dart`

- Bottom sheet from Home's account button: surface2 fill, top radius 28, 1 dp
  top border, 36×4 handle, black 58 % barrier, 20 sp/600 "Accounts" title.
  64 dp rows with 40 dp/12 dp-radius accent-tinted tiles (person_outline /
  work_outline / chosen glyph), 16 sp name, accent check on the selected book
  and 1 dp hairlines inset 54 dp. The active book filters Home, History,
  Insights and Lent and is saved across launches.
- Last row: "Add account" in accent with a dashed-outline plus tile. It opens
  a small sheet with an account-name field and a 6-column icon grid → Save.
  Long-press an added account opens an Edit sheet (name, icon, "Delete
  account"); deletion confirms, then moves its entries, loans and budgets to
  Personal. Built-ins are protected from long-press and deletion.
- `Ledger` stores an icon and a `{categoryId: amount}` budget map; legacy
  category budgets migrate into Personal once. Budgets in Home/History use
  `store.budgetFor`, so each book has its own. Add expense/income, Add loan and
  entry details expose the Account row; new items default to the active book.

## Final QA (prompt 15)

- History, Insights and Lent share `CollapsingTopBar`'s title and avatar
  placement (History keeps only its Export CSV action); Home keeps the account
  row with `switch_account_outlined`, `home-account-switch` and `home-more`.
- One `FloatingBottomBar` is overlaid on all four phone tabs with `nav_home`,
  `nav_history`, `nav_insights`, `nav_lent` SVGs and `home-add`; list ends keep
  24 dp clearance (12 dp above the bar in one-handed mode). Wide layouts keep
  the `NavigationRail` with no phone bar.
- Every card radius is 20 dp (`AppCard` default, `CardThemeData`, Edit Home
  rows); SegmentedTabs/AppChip/search/list rows/ChoiceTiles keep their tokens.
  Add expense category tiles are fixed and unchanged when selected; Payment
  tiles use `textSecondary` unselected and solid accent selected with no
  outline or glow; the amount card is plain. Both Lent pills are 104×34.
- QA fixes: `history.searchLeadingTap` (44), `Motion.base` for the Add jiggle,
  and theme roles instead of material colours in Category Entries. No features
  were added; `test/final_qa_test.dart` covers the light/dark, two-accent,
  360/412 dp, 1.15x text, one-handed, hidden-balance and empty-app matrix.

## 7. Rules to keep when refining these tabs

1. Change tokens in `design/tokens.json` (run `python3 scripts/sync_tokens.py`)
   or edit `lib/theme/{tokens,palette,typography,app_theme}.dart` — never
   hard-code a colour, radius or spacing in a widget.
2. Keep the 132 → 56 dp bar, its 38 → ~21 sp title scale and the 34 dp snap;
   use `TopBarTokens` rather than new numbers.
3. Keep 48 dp minimum tap targets, tabular amounts, group-card hairlines and
   reduced-motion behaviour. Do not introduce blur/glass into these tabs.
4. Labels shown here are the current English strings; currency symbol `रू`
   and BS calendar strings come from `lib/format.dart` / `lib/app_dates.dart`.
5. Android leads and web follows: `design/PARITY.md` maps each screen to the
   same Flutter files; web changes are presentation only.
6. The collapsing-top-bar refactor is currently staged but uncommitted —
   verify against the screenshots before treating any spacing as final.
