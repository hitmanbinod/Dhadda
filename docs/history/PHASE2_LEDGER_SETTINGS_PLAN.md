# Phase 2, release 3: Ledger + Settings + pushed screens (plan)

Owner approved the canvas on 2026-12-16 ("Approve as recommended"): all 18
boards and the recommended pick for every decision. Canvas:
https://claude.ai/artifact/NGabFodNcGj1APJdNEG1Bv (private to the owner; mock
source `build/mocks/gen_ledger_settings.js`, not in git). Branch
`feat/ledger-settings` from `master` (`db4ade3`, 1.9.0). Audits with file:line
detail: session notes `audit-ledger.md`, `audit-settings.md` (outside the
repo); the items below are what was approved. PennyWise is a benchmark for
ideas only (AGPL).

## Intent

Ledger, Settings and every page they open read as one system with the four
tabs: one shared widget per kind of control, 20dp edges, 48dp targets,
grouped rows (one card per topic, section title above, hairlines indented to
the text), screen-reader names, no overflow at 2x text. Hide amounts works on
every money figure. No "Coming soon" or dead control is left. Minimal but
complete: no new features beyond the items below.

## Decisions (owner, 2026-12-16)

- A. Compact 56dp header on every pushed page (no large titles).
- B. Remove the Developer row's placeholder address (the row goes).
- C. PIN set/change/disable uses one sheet with the lock screen's keypad.
- D. "Customize insights" -> "Edit insights" on phone and web.
- E. Backup file name `dhadda-YYYY-MM-DD.json`, share text "Dhadda backup".
- F. Delete the unreachable `WebAccessScreen` and its cloud-sync wiring.
- G. No optional extras.

## Items

### Shared (do first; every screen moves together)

1. **`PageTopBar`** (`lib/widgets/page_top_bar.dart`), extracted from
   `FormScaffold`'s header: status-bar padding, 56dp bar, 48dp back
   (`AppIcons.back`, tooltip "Back", optional `onBack`), title
   `AppType.title` at `formTitleSize` 20 one line, optional subtitle 13
   `textSecondary`, `actions` (`TopBarAction`s) then the 16dp tail (no actions:
   20dp end padding), hairline that fades in when a given scroll controller
   leaves 0. `FormScaffold` uses it. Used by: Settings, Edit home, Edit
   insights, Payment methods, Auto-category rules, Widgets, Link to PC, Group
   detail, Group expense, QR cards, QR viewer. Keep existing keys
   (`settings-back`, `edit-home-back`, `rules-back`, ...). Extend
   `test/header_consistency_test.dart` (or a new `pushed_header_test.dart`):
   back at x=0, last action circle ends on the 20dp edge, title 20sp.
2. **Pushed-page body:** `Spacing.screen` 20dp sides, 8dp from header to the
   first thing (not `pageInsets` 16).
3. **`SettingsRow`:** 56dp minimum including padding (vertical padding moves
   inside the min height), title 16/w500 (`AppType.body` w500), subtitle 13
   `AppType.caption`; grows only with a subtitle. `SettingsCard` body becomes
   `AppCard.group(dividerIndent: 68)` (no right inset). `SettingsSectionTitle`
   is replaced by `SectionHeader` (20/w600, 24 above, 12 below; 8 above the
   first). Switch rows: `Semantics(toggled:, label:)`, visual switch excluded.
   Compact `PillSegments`: 36dp look, 48dp tap area, `inMutuallyExclusiveGroup`.
4. **`GroupRow`** is the one avatar/tile + title + caption + trailing row:
   min height 56, subtitle and trailing amount through `MoneyLabel`, merged
   semantics, `dividerIndent`. Replaces: Ledger group row, `_debtRow`,
   `_suggestion`, `_shareRow`, `_memberRow` (Split bill), `_otherRow` (QR),
   `GroupMembersCard._row`. A `LoanRow` (avatar, name, caption, progress,
   amount over "of X") is shared by Ledger loans and `SplitWithSection`.
   `ProfileAvatar` with `showRing: false` everywhere in Ledger and Split with.
5. **`showDeleteConfirm(context, title:, body:)`** in `widgets/delete.dart`
   (`expense` Delete, "Cancel"; titles without "?"): group, payment, group
   expense, QR card, event, payment method deletes.
6. **`AppSnackBar.show`** replaces every raw `SnackBar` in scope
   (`lent_screen`, `menu_screen`, `edit_home`, `edit_insights`,
   `widget_picker`, `use_on_computer`, `backup_import`, `sms_scan`).
7. **`AppIcons`** additions replace raw `Icons.*` in scope (repayment/replay,
   topUp, arrowOut/arrowIn, pin, minus, radioOn/radioOff, oneHanded,
   lockOpen, stop, password, newReleases, shield, licences, widget glyphs).
8. **Dead code:** remove `PopupItem.tag` / `PopupMenuRow.tag` and the render,
   `detailsSoonTagSize/Radius` tokens (rename `detailsSoonTagGap` ->
   `popupTrailingGap`) in `design/tokens.json`, then
   `python scripts/sync_tokens.py`; fix the `menu_screenshots_test` fixture and
   `design/UI_TABS_GUIDE.md:352`. Delete `web_access_screen.dart` and the
   CloudSync wiring (`kEnableCloudSync`, `main.dart`, `store.dart` refs) only
   where nothing else depends on it; report anything left.

### Privacy (hide amounts)

9. Every money figure honours `store.hideBalance` via `moneyOrHidden` and is
   drawn by `MoneyLabel`: Group detail (`_owing`, expense subtitles, balance
   card, delete-payment dialog), Group expense rows, Settle up suggestions,
   Split bill (equal amounts, share captions, problem caption, summary line;
   typed fields stay visible), `SplitWithSection`, Ledger snackbars. Remove the
   local `_amount` helpers. Test: a widget test with `hideBalance` on finds no
   digits of the sample amounts on those screens.

### Settings (`settings_screen.dart`, `menu_screen.dart`)

10. Groups in order: Profile row (56dp avatar, name, "Name and avatar",
    chevron) -> **General** (Display currency, Calendar AD|BS + BS note,
    One-handed mode) -> **Appearance** (Theme with title + Light|Auto|Dark,
    Accent colour, Match wallpaper [Android]) -> **Home** (Edit home, Edit
    insights [opens EditInsightsScreen], Widgets [Android]) -> **Money**
    (Payment methods, Auto-category rules) -> **Privacy** (Hide amounts =
    `store.setHideBalance` live, key `settings-hide-balance`; PIN lock switch;
    Change PIN only while on; Fingerprint only while on and supported) ->
    **Backup** (Export backup, Export encrypted backup "Needs a passphrase",
    Import backup, Receipts with "12 photos · 3.4 MB" value; tap = existing
    two-step clear, disabled at 0) -> **Computer** (Link to PC) -> **SMS**
    [Android only: `defaultTargetPlatform == android && !kIsWeb`] (SMS import
    Manual|Auto, Allowed senders with count -> sheet on `FormSheetShell` with
    `FormSheetField` + list, swipe delete with `removeSmsSenderWithUndo`, Scan
    SMS now) -> **About** (version "Dhadda 1.9.0" + "Built Dec 16, 2026", What's
    new -> `showWhatsNewSheet`, Private by design "Your data stays on this
    phone", Licences -> `showLicensePage`) -> untitled card Erase all data.
    Developer row and the loose "Private by design" caption go. Erase copy:
    "Everything on this phone will be deleted." (no "other device").
11. **Sheets instead of dialogs:** accent colour (`FormSheetShell`,
    `FormColourSwatches` 48dp targets, Custom as a second step, "Done");
    backup password ("Encrypt backup" / "Decrypt backup", `FormSheetField`s,
    live "Passwords do not match." when both filled and different, CTA
    "Encrypt"/"Decrypt", caption "Use a passphrase you will remember. It is not
    your PIN."); Profile sheet (rename "Profile", `FormSheetShell` chrome,
    48dp ring swatches, `KeyboardSpacer`, picker page semantics "Emoji, page 2
    of 8"); "Allow this PC?" (shared chrome, Allow pill, Deny). Destructive
    confirms stay dialogs via item 5.
12. **PIN (decision C):** one `PinPadSheet` built from `LockScreen`'s keypad
    (extract `PinPad` widget used by both): steps "Current PIN" (change/
    disable), "Set PIN", "Repeat PIN"; wrong repeat shakes the dots (reduced
    motion: no shake) and clears. Same vault calls, checks and throttle as
    today. `LockScreen` moves to `AppColors`/`AppType`, labelled backspace,
    error as live region. Dispose controllers (no `_askPin` leak).
13. **Backup (E):** `dhadda-YYYY-MM-DD.json`, share text "Dhadda backup";
    check `FileSync.fileNameFor` tests.
14. Copy: no " - " / "—" in messages (two sentences instead); currency rows
    "NPR · Nepali Rupee"; "Could not start linking." (log the type).

### Settings' pages

15. **Payment methods:** `AppCard.group` rows (40dp tile with
    `renderPaymentIcon(type)` tinted `accountTint`, title, "Bank · 12 entries",
    trailing `AppPopupMenu` three-dots 48dp: Archive, Merge, Delete); tap =
    Edit; header `TopBarAction(add, 'Add payment method')`; caption "Drag to
    reorder" under the card; `SectionHeader('Archived')` + group (menu
    Unarchive, Merge) + caption "Hidden from pickers"; remove the duplicate
    caption and "Archive or merge"; `EmptyState` path; type `other` -> "Other";
    Merge sheet title "Merge payment method". Keep keys
    (`account-delete-<id>`, `account-delete-confirm`).
16. **Auto-category rules:** `AppCard.group` rows with the category's own tile,
    subtitle "Food · Any type/Expense/Income", switch stays (`rule-switch-<id>`);
    tap = Edit; Delete in the edit sheet (`onDelete`, Undo kept); header +;
    caption "First match wins" under the card; `SectionHeader('Test')` + card
    with `FormSheetField` "Note" and the result; drop "Local only";
    `EmptyState` "No rules yet" / "A word in a note picks the category." /
    "Add rule". "Category deleted. Rule is off."
17. **Edit home / Edit insights:** one shared `ReorderableToggleList`
    (`AppCardSegment` rows, drag proxy keeps the segment shape, Move up/down
    semantics actions); locked row shows "Always on" (no switch); Reset is a
    header `TopBarAction(restart, 'Reset')` with `AppSnackBar.undo`; titles
    "Edit home", "Edit insights"; the Insights card label follows (D).
18. **Widgets:** one `AppCard.group` of `SettingsRow`s (40dp tile, title,
    description, trailing "4×2" cells + accent add glyph); title "Widgets" on
    row and page; one hint "Tap one to place it on your home screen." or, when
    pinning is unsupported, "Long-press your home screen to add a widget.";
    `LoadingGate` while loading.
19. **Link to PC:** `PageTopBar`, 20dp edges, card padding 20; "Linked PCs"
    `SectionHeader` over one group: Scan the PC's QR, each PC (`SettingsRow`,
    three-dots with Forget), Forget all PCs (destructive); refresh 48dp; only
    the countdown card rebuilds each second; QR and code semantics. Idle page
    unchanged apart from the header.

### Ledger (`lent_screen.dart`)

20. Header: the one-item more menu becomes `TopBarAction(AppIcons.qr,
    'QR cards')`; `header_consistency_test` keeps passing.
21. Lists in `AppCard.group` with text-indented hairlines; rows `LoanRow` /
    `GroupRow` (item 4).
22. Open loan: history as rows (32dp tile, "Lent" / "Repayment" / "Top-up",
    "Nov 20 · note", amount; repayment `income`); reminder row with "Change";
    actions one row of `TonalPillButton`s "Lend more"/"Borrow more",
    "Repayment" (hidden when settled), 48dp destructive bin (Undo kept).
    Separator " · ". `Semantics(expanded:)`, progress label "30% returned".
23. Vocabulary: Groups totals and rows "To receive" / "To pay back" (also
    Group detail balance card and member labels); `SplitWithSection` says
    "Settled" (not "Paid back").
24. Empty states: no loans at all -> today's first-use state; loans exist but
    Pending empty -> `EmptyState.done` "All settled" / "Nothing to receive or
    pay back." / "Show all" (switch to All); other filters -> "No matches" /
    "Try another filter." / "Clear filters". Groups filtered -> same "No
    matches". Events empty -> action "New event". `LoadingGate` with
    `LoadingBlock`s (totals 82dp/r20, tabs 48, list card).
25. Totals: `DesignTokens.lentSummaryAmountSize`, `Semantics(button,
    selected)` on the loan pair. Chips get a 48dp tap area (36dp look).
26. Ledger sheets: titles "Lend more"/"Borrow more", "Remind me",
    "Repayment" with caption "Anish · रू 1,200 pending" (masked when hidden).

### Group screens

27. **Group detail:** `PageTopBar` (subtitle "4 members", menu ends on 20dp);
    `SectionHeader('Suggested payments')`; debt rows `GroupRow` with avatar and
    `TonalPillButton('Settle')`; remove the "Share summary" button (menu keeps
    it); months use History's day-label style; empty Expenses ->
    `EmptyState` "No expenses yet" / "Add the first one." / "Add expense";
    "Group not found" -> `PageTopBar` + `EmptyState`. Payment row tap keeps its
    menu.
28. **Group expense:** `PageTopBar` titled "Expense details" with Edit and
    Delete actions (no `FormScaffold` hack); rows `GroupRow`; split title
    `SectionHeader`; missing expense -> pop or `EmptyState` with back.
29. **Settle up:** `SectionHeader('Suggested payments')`; rows `GroupRow` with
    avatar and radio (`AppIcons.radioOn/Off`, `Semantics(selected,
    inMutuallyExclusiveGroup)`); "Show my QR" row with right chevron; guard
    `firstWhere` / `suggested[_picked]`; errors end with full stops.
30. **Split bill:** title "Split a bill" when opened without a group, "Add
    expense"/"Edit expense" from a group; shared `CheckCircle` widget (also used
    by Settle up if it fits) with `Semantics(checked)`; per-person value field
    48dp high (`FormSheetField` metrics); `AppIcons.minus`; errors with full
    stops; check the 4 segments at 2x text.
31. **New/Edit group:** rows from item 4; "Added before" ->
    `FormSectionTitle('Suggestions')`; chip 48dp targets; "Add member" tooltip;
    reset `_saving` on failure.
32. **QR cards:** `PageTopBar` with `TopBarAction(add, 'Add QR card')` (no
    bottom button); pinned card: QR, label, caption "Holder · Pinned",
    three-dots (Edit, Unpin/Pin, Delete); `SectionHeader('Other cards')` over a
    group of rows with three-dots; editor image card `AppCard(onTap)` with
    semantics, fields as `FormRow`s with icons; viewer: `PageTopBar` titled with
    the card label, QR semantics "QR code for <label>".
33. **Add loan:** tabs "Lend" | "Borrow"; `FormSectionTitle('Person')`;
    `ProfileAvatar` initials; Date and Account rows as `GroupField`/`FormRow`
    with one label style; Remind switch row named for TalkBack; reminder date/time
    use the shared side-by-side fields; Save disabled with the reason as
    caption (as Settle up). `AppIcons` instead of raw icons.
34. Event delete confirm (item 5) copy: "Delete event" / "Entries stay in
    History." One shared share-fallback dialog for events and groups, button
    "Copy".

### Insights (relayed from release 2, board 18)

35. **Periods split (owner, 2026-12-17).** Top bar = quick periods: Month |
    3 months | 6 months | Year (`month`, `last3`, `last6`, `year`; FY leaves
    the bar). Range pill menu = rarer periods: Last month, Fiscal year (`fy`),
    All time, Custom range ("Last 6 months" leaves the menu). Year follows the
    app calendar: AD Jan-Dec, BS Baisakh-Chaitra (`appCalendar.yearPeriod`
    semantics for BS; today `insight_data.dart` always uses AD Jan 1). FY stays
    Nepal's 1 Shrawan to end of Asar in both calendars. Exactly one control is
    active at a time: a top-bar period shows the pill as inactive "Range"; a
    Range period shows the pill active (accent) with its name ("Last month",
    "Fiscal year", "All time", "Custom range"), and the summary caption names
    it ("Spent in Fiscal year 2083/84"). Saved filters or report state holding
    an old value keep working (`fy` and `last6` stay valid keys). Web Insights
    follows the same split if it has the control (PARITY row).
36. Period `SegmentedTabs`: when a Range period is active no segment is
    selected and the selection pill fades out in place over 150 ms (today
    `selectedIndex` is -1 and `PillTrack` places the pill one width left of
    "Month"). Picking a segment fades the pill in on it; moving between
    segments glides as today (300 ms, release curve). Shared widget change
    (`segmented_tabs.dart` / `pill_track.dart`: allow no selection), so every
    user of it gets the behaviour. Reduced motion: appears/disappears.
37. Smooth period switching. Phone diagnosis (2026-12-16, `.dev`, owner
    allowed taps): frames are fine (0 of 35-54 frames over 12.5 ms per
    switch), so the jerk is motion design:
    - the summary card's comparison line ("56% less than last month") exists
      for Month but not for FY, so the card changes height in one frame and
      every card below jumps about 28dp;
    - charts (Cash flow bars and axis labels, the ring, meters) swap to the
      new data in one frame while small numbers cross-fade (150 ms) and the
      big ones roll: three speeds at once;
    - cards that exist only for some periods (forecast line, Monthly rhythm)
      pop in or out.
    Fix: the summary card and any card whose content changes height glide to
    the new height (`AnimatedSize`, 300 ms, release curve, top-aligned); bars,
    ring sweeps and meter fills tween from old to new values over the same
    300 ms (no bounce; reduced motion = jump); small figures roll like the big
    ones where they are numbers, cross-fade only for text; cards that appear or
    leave fade and glide their slot. No `LoadingGate` or placeholder on a
    period change. Verify on the phone with the same frame trace (no new jank)
    and by eye.

### Accessibility and tests

38. New `test/ledger_settings_a11y_test.dart`: `androidTapTargetGuideline`,
    `labeledTapTargetGuideline`, `textContrastGuideline`, light and dark, and no
    overflow at textScaler 2.0 for Settings, Ledger (3 segments), Group detail,
    Add loan, Split bill, Payment methods, Rules, Link to PC.
39. Update affected tests (`settings_test`, `settings_restyle_test`,
    `menu_audit_geometry_test`, `groups_ui_test`, `split_with_ui_test`,
    `qr_cards_test`, `accounts_screen_test`, ...). Keep keys stable.

## Left out (on purpose)

Optional ideas (last backup line, overdue caption, loan edit, person
timeline), new swipe actions, predictive back, the full web sweep,
home-screen widgets honouring the eye.

## Web (parity rule)

`design/PARITY.md` rows: Settings regroup (phone only: the web has no
Settings page), "Edit insights" rename (web too: `webapp/js/pages/insights.js`),
Groups vocabulary "To receive"/"To pay back" (web Ledger already uses it for
loans; Groups is phone only), Payment methods/Rules copy (`webapp/js/paymethods.js`,
`rules.js`: drop the duplicate caption, "Any type" label), hide amounts in
group screens (phone only, groups are not synced), Insights "Custom range"
pill and period tabs (web Insights: same label; tab behaviour if the web has
the control), backup file name (web export if it names files `expense-`).
Mark the rest phone only with reasons.

## Work order (one Sonnet worker at a time; Opus reviews each)

1. Worker 1: items 1-9 (shared widgets, privacy) + tests.
2. Worker 2: items 10-19 (Settings and its pages).
3. Worker 3: items 20-34 (Ledger, group screens, QR, Add loan).
4. Worker 4: items 35-37 (Insights; 37 after the owner allows phone taps),
   38-39, web + PARITY, tokens sync, docs (`PROJECT_CONTEXT.md`,
   `DESIGN_SYSTEM.md` release-3 section, `CHANGELOG.md`).
5. Targeted tests while working. Once at the end: `flutter analyze
   --no-fatal-infos`, full `flutter test` (known date failures: `bs_ui_test`,
   `form_batch2_test` Remind date), `python scripts/sync_tokens.py --check`.

Commit per worker with explicit paths. No new dependencies. No push, merge or
release without the owner.

## One build, one phone test (Redmi Note 13, `com.dhadda.expense.dev`)

`flutter build apk --profile --target-platform android-arm64`, then
`adb -s 4750a3bc install -r build\app\outputs\flutter-apk\app-profile.apk`.
Ask the owner before tapping.

1. Settings: groups, 56dp rows, Hide amounts switch, PIN set/change/disable
   via the keypad sheet, Export backup file name, What's new, Licences.
2. Payment methods and Rules: tap to edit, three-dots, header +.
3. Ledger: QR header button, open loan pills, All settled state, Groups words.
4. Hide amounts: Group detail, Settle up, Split bill, Split with show dots.
5. Insights: Custom range pill, tabs with All time, period switching smooth.
6. Font size max: Settings, Ledger, Split bill without clipping.
