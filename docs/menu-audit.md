# Menu / popup / chip / tab audit

- Date: 2026-11-27. Branch: `design-refinement`. Phase 1 was read-only.
- Reference: Home 3-dots (`lib/widgets/home_more_menu.dart`) and account picker
  (`lib/widgets/account_picker_menu.dart`) — the correct row/surface baseline.
- Note on the rules: `AGENTS.md` has no paragraph literally titled "popup/menu
  rules"; the applicable standing contract is `AGENTS.md` §9 plus the decisions
  in this task. The "canvas comments" block was supplied as the literal text
  `<paste your comments here>`, so there were no canvas overrides to apply.
- Update 2026-11-28: the no-selected-pill decision below applies to popup/menu
  ROWS only. Segmented controls and tab switchers MUST show a rounded
  selected-segment pill; see `docs/segmented-audit.md`.
- Problem codes: **A** width not hugging widest row; **B** text not left-aligned
  / rows centred; **C** faded text (Opacity, alpha colour, colour animation);
  **D** selected pill/background (menu rows only), tick/check, pencil; **E** blank icon slot or
  icon set that violates the given icon decisions; **F** row geometry not
  16dp pad / 20dp icon / 12dp gap / 48dp height; **G** separate row
  implementation instead of `PopupMenuRow`; **H** text glitch/jump on open or
  selection (text scaling, colour animation, bold-width shift).

## Audit table (all rows are fixed in Phase 2; tick off as they pass)

| # | file | widget | menu name | problems | fix needed | status |
|---|---|---|---|---|---|---|
| 1 | `lib/widgets/popup_menu.dart` | `AppPopupPanel` | every anchored card menu (incl. Home 3-dots/account, entry details, receipt, Insights share) | H | Remove `Transform` scale from open animation: fade only. Keep the shared 160..screen-32 `IntrinsicWidth`/stretch card. | fixed |
| 2 | `lib/widgets/popup_menu.dart` | `PopupMenuRow` | shared row for all `AppPopupMenu`/`AppPopupPanel` menus | H | Use one stable label weight (w600) so selection changes colour only; no bold-width shift. Remove forced `circle_outlined` fallback icon in `AppPopupPanel` (`:249`) so icon-free menus stay icon-free. | fixed |
| 3 | `lib/widgets/history_filter_bar.dart` | `HistoryFilterPill` | History filter pills + Insights Date/Account/Type/Category/Payment/Compare pills | C, D, H | Never switch label colour on `open`; full-opacity theme text colour, selected = accent + w600, no selected tint/background. Keep 16dp pad and chevron affordance. | fixed |
| 4 | `lib/screens/history_screen.dart` | `_customRangePill` | applied Custom Range pill | G | Replace the bespoke pill with a shared `HistoryFilterPill` variant carrying a close glyph and separate reset tap. | fixed |
| 5 | `lib/screens/history_screen.dart` | `_dateItems` | Period (This month / Last month / Current FY / All time / Custom Range) | E | Remove the lone calendar icon from Custom Range; period menu becomes icon-free; labels start at 16dp. | fixed |
| 6 | `lib/screens/history_screen.dart` | type pill items | All / Expense / Income | E | Add receipt / trending-down / trending-up icons to all three rows. | fixed |
| 7 | `lib/screens/history_screen.dart` | `_categoryItems` | Category | E | Give `All categories` the app grid glyph. | fixed |
| 8 | `lib/screens/history_screen.dart` | `_paymentItems` | Payment | E | Give `All methods` the app all/grid glyph; map `ewallet` to the wallet glyph (it currently falls through to cash). | fixed |
| 9 | `lib/screens/history_screen.dart` | `_eventItems` | Event | E | Give `All events` the app grid glyph so no label has a blank slot. | fixed |
| 10 | `lib/screens/history_screen.dart` | `_accountItems` | Account filter | E | Give `All Accounts` the app bank/all glyph. | fixed |
| 11 | `lib/screens/insights_screen.dart` | `_pillRow` date items | Period (incl. Custom Range) | E | Same as row 5: remove the calendar icon; icon-free menu. | fixed |
| 12 | `lib/screens/insights_screen.dart` | `_pillRow` account items | All accounts / ledgers | E | Add the bank/all glyph to `All accounts`. | fixed |
| 13 | `lib/screens/insights_screen.dart` | `_pillRow` type items | All / Expense / Income | E | Same as row 6: receipt / trending-down / trending-up. | fixed |
| 14 | `lib/screens/insights_screen.dart` | `_pillRow` category items | All categories / categories | E | Add the grid glyph to `All categories`. | fixed |
| 15 | `lib/screens/insights_screen.dart` | `_pillRow` payment items | All methods / payment methods | E | Add the all/grid glyph to `All methods`; use the wallet glyph for E-wallet. | fixed |
| 16 | `lib/widgets/segmented_tabs.dart` | `SegmentedTabs` | Lent/Borrowed, Add expense/income, Add-loan direction, avatar sheet tabs, account-switcher icon tabs | B, C, D, H | Left-align labels at 16dp, remove selected fill, full-opacity text, selected = accent + w600, no animated colour/weight, stable weight to reserve width. | fixed |
| 17 | `lib/widgets/settings_row.dart` | `PillSegments` | Settings theme / calendar / SMS segments | B, D, H | Same as row 16 (no accent-filled pill, no centred text, no weight/colour jump). | fixed |
| 18 | `lib/widgets/app_chip.dart` | `AppChip` | Lent Pending/Settled/All, Add-loan people chips | D, H | Remove `selectedFill` chip background; selected = accent label + w600, stable weight; full-opacity text. | fixed |
| 19 | `lib/widgets/form/choice_tile.dart` | `ChoiceTile` | Add category pills + payment tiles | C, D, H | Remove animated text/icon colour and accent tile fill; accent label + w600 with full-opacity text; update Add label colours that relied on `onAccent`. | fixed |
| 20 | `lib/widgets/photo_menu_button.dart` | `PhotoMenuButton` | Photo tab: Take photo / Gallery / Remove photo | A, G, F | Replace `PopupMenuItem` rows with `AppPopupMenu`/`PopupMenuRow` so the card uses the shared clamp and 16/20/12/48 row; keep the round tap highlight. | fixed |
| 21 | `lib/screens/add_screen.dart` | `_pickEvent` | Event picker dialog | A, F, G | Replace `SimpleDialog`/`SimpleDialogOption` with `showPopupChooser` + `PopupMenuRow`. | fixed |
| 22 | `lib/screens/add_loan_screen.dart` | `Autocomplete.optionsViewBuilder` | Person-name suggestions dropdown | A, F, G | Wrap in the shared width clamp and use `PopupMenuRow(reserveIconSlot: false)`. | fixed |
| 23 | `lib/screens/accounts_screen.dart` | `_edit` / `_merge` dropdowns | Payment method Type / Merge target | A, F, G | Replace `DropdownButtonFormField` with a button opening `AppPopupPanel` rows (icons consistent across each menu). | fixed |
| 24 | `lib/screens/category_rules_screen.dart` | `_editRule` dropdowns | Category / Applies to | A, F, G | Same as row 23: shared popup rows inside the form dialog. | fixed |
| 25 | `lib/screens/menu_screen.dart` | `_currencyDialog` | Display currency picker | A, F, G | Replace dense `ListTile` rows with shared popup rows. | fixed |
| 26 | `lib/sync/sms_scan.dart` | `_pickSmsDialog` | SMS candidate picker | A, F, G | Replace `ListTile` rows with shared popup rows (multi-select behaviour unchanged). | fixed |
| 27 | `lib/screens/insights_screen.dart` | `_chooseSections` | Choose sections sheet | G, F | Convert the `SwitchListTile` rows to the shared row anatomy while keeping the switches; no accent fill or animated text. | fixed |
| 28 | `lib/screens/entry_details_screen.dart`, `lib/widgets/home_more_menu.dart`, `lib/widgets/account_picker_menu.dart` | `AppPopupMenu` users | Entry more / receipt options / Camera-Gallery chooser / Home 3-dots / account picker | H (inherited) | No local change: fixed by rows 1–2. | fixed |

## Reviewed, no change (verified in code, not in the fix table)

- `lib/widgets/history_filter_bar.dart` `HistoryMenuCard`: card already uses
  `ConstrainedBox(160, screen-32) > IntrinsicWidth > stretch Column` and
  `PopupMenuRow`; no tick, no pill, 48dp rows. Selection weight fix is shared.
- `lib/screens/history_screen.dart` sort menu and `lib/screens/insights_screen.dart`
  Compare menu: no row has an icon, so they stay icon-free correctly.
- `lib/widgets/account_picker_menu.dart` account rows: `All Accounts` already
  uses `AccountIcon.all`, icons are neutral, selection is accent label only.
- `lib/widgets/account_switcher_sheet.dart` rows, emoji/icon grids and
  `lib/widgets/account_avatar_sheet.dart` grids: sheet/grid anatomy (64dp rows
  with 44dp tiles, accent border or dot only), not card-menu rows; no A–H
  defect in their own category.
- `lib/widgets/range_picker_dialog.dart`, `lib/widgets/bs_date_picker.dart`,
  `lib/widgets/emoji_picker.dart`, `lib/widgets/picker_pager.dart`: calendar
  grids / emoji grids with centred cell glyphs and solid (alpha-FF) colours;
  not menu rows. `ChoiceChip(showCheckmark: false)` in the BS picker has no tick.
- `lib/screens/add_screen.dart` `ActionChip` suggestion and category reorder
  rotation: chip affordance / reorder animation, not menu text glitch.
- Form/confirmation dialogs (`backup_password.dart`, `event_share.dart`,
  `delete.dart`, History new/edit dialogs, PIN/accent/clear dialogs): buttons
  and text fields, no menu rows.
- Text roles in `lib/theme/tokens.g.dart` (`lightText`, `lightTextTwo`,
  `lightTextThree`, dark equivalents) are all alpha `FF`; faded menu text only
  comes from the explicit colour switches/animations listed above.

## Phase 2 tick-off log

- Rows 1–2: fade-only panel + uniform w600 labels; 36 new tests pass in light
  and dark; the one stale `account_picker_menu_test.dart` weight assertion was
  adjusted (w500 → w600) and the stale photo-menu `PopupMenuButton` assertion
  was adjusted to the new round `InkWell`. No other existing test was rewritten.
- Rows 3–10: `HistoryFilterPill` no longer changes label colour on open and
  has no selected tint; Custom Range pill now uses that shared widget; all six
  History menus have a consistent icon set (period icon-free). Tests pass.
- Rows 11–15: the same icon decisions applied to Insights; tests pass.
- Rows 16–18: `SegmentedTabs`, `PillSegments` and `AppChip` now left-align,
  use full-opacity text, accent + w600 selection with no filled pill and no
  text animation; tests pass.
- Row 19: `ChoiceTile` no longer animates/fills; Add's category and payment
  label colours were updated only where they relied on the removed fill.
- Row 20: Photo menu now uses `AppPopupMenu` + `PopupMenuRow`; round tap
  highlight retained.
- Rows 21–27: Add event picker, Add-loan suggestions, payment-method Type and
  Merge target, rule Category/Applies-to, Display currency, SMS candidates and
  Insights Choose sections all use the shared popup surface/rows.
- Row 28: no local change; inherits rows 1–2.
- Gates: `flutter analyze --no-fatal-infos` has no errors (only the pre-existing
  infos in concurrent `files/` drafts and generated imports); focused menu
  suites pass; full `flutter test` 474 pass / 10 pre-existing stale History/BS
  failures (unchanged from before this task).
- Screenshots: `build/visual_checks/menus/` holds 36 PNGs (18 menu/control
  fixtures × light + dark) captured by `test/menu_screenshots_test.dart`.
  Light/dark pairs were reviewed for left edges, full-opacity labels, accent
  selection and no blank icon slots.
- Web: `design/PARITY.md` gained a "web pending" row because this task forbids
  token/CSS changes and the standalone PWA owns its own chip/menu styling.
