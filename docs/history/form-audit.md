# Form audit (code-verified 2026-12-01)

Total forms: 35 (5 use the new sheet style, 18 use old dialogs/overlays, 12 are full screens).

Scope: the Flutter app in `lib/`. Routes were enumerated from `lib/main.dart` (`RootShell` tab `IndexedStack`, `_openAdd`, `_openSync`, `_openSettings`, `_openQrCards`, shortcut routes) and from every `Navigator.push` in `lib/screens/` and `lib/widgets/`. Each row below was read in source; no classification is taken from file names alone. Add and Edit variants that share one widget are counted once.

| # | Form name (as the user sees it) | Add / Edit / Both | File and widget name | Presentation | Style | Fields it contains (label and type) | Has icon picker? Has colour picker? | Where it is opened from | How big or complex |
|---|---|---|---|---|---|---|---|---|---|
| 1 | New category / Edit category (shared sheet) — **Batch 1 migrated** | Both | `lib/widgets/form/form_sheet.dart` — `showFormSheet` / `FormSheet` (called from `lib/screens/add_screen.dart` `_newCategory`, `_editCategory`; `lib/screens/history_screen.dart` `_addCategoryDialog`) | bottom sheet | NEW – 28dp rounded sheet, handle, shared filled fields, Cancel + filled pill CTA (`Create` / `Save`); Edit adds error-coloured `Delete` beside Cancel | Name: text; Budget: number (category editors only); Icons/Emoji: segmented control; Icon: 6-column paged grid; Emoji: paged grid; Colour: 12 swatches (both Add and Edit) | icon yes; colour yes (both) | Add screen → Category → `New`, or category tile tap in reorder mode; History → Categories/Events → `Add category` | medium (4; 6 in Edit) |
| 2 | New event — **Batch 1 migrated** | Add | `lib/widgets/event_actions.dart` — `showNewEventSheet`; also `lib/screens/add_screen.dart` `_pickEvent` → `showFormSheet` | bottom sheet | NEW – rounded sheet, handle, shared filled fields, Cancel + filled `Create` pill | Name: text; Note: text; Icons/Emoji: segmented control; Icon: 6-column paged grid; Colour: 12 swatches | icon yes; colour yes | Add screen → Event row → `New event`; History → Events → `New event`; Ledger + button on Events segment | small (2–3) |
| 3 | Add account (ledger/book) — **Batch 1 footer** | Add | `lib/widgets/account_switcher_sheet.dart` — `showAccountAddSheet`; also `lib/screens/add_screen.dart` `_pickAccount` → `showFormSheet` | bottom sheet | NEW – rounded sheet, handle, Cancel + filled `Create` pill | Name: text; Icons/Emoji: segmented control; Icon: paged 40-glyph grid; Emoji: paged grid | icon yes; colour no | Home account switcher → Add row; account picker menu → Add; Add screen → Account row → `New account` | small (2–3) |
| 4 | Edit account (ledger/book) — **Batch 1 footer** | Edit | `lib/widgets/account_switcher_sheet.dart` — `showAccountEditSheet` (uses `_accountEditor`) | bottom sheet | NEW – rounded sheet, handle, Cancel + error-coloured `Delete` on the left, filled `Save` pill on the right | Name: text; Icons/Emoji: segmented control; Icon: paged 40-glyph grid; Emoji: paged grid; Delete action (custom books only) | icon yes; colour no | Long-press a book in Home account switcher or in the form account picker | medium (3) |
| 5 | Account & avatar — **Batch 1 footer** | Edit | `lib/widgets/account_avatar_sheet.dart` — `showAccountAvatarSheet` | bottom sheet | NEW – rounded sheet, handle, filled name field, `Cancel` text + accent `Save` pill | Name: text; Initial/Character/Emoji/Photo: segmented control; Character: 16-character pager; Emoji: paged grid; Photo: picker + crop/scale/offset editor; Ring colour: swatches | icon no (character/emoji/photo); colour yes (ring swatches) | Settings → account card / avatar / pencil (`menu_screen.dart` `_accountDialog`) | large (7+) |
| 6 | Add payment method / Edit payment method — **Batch 1 migrated** | Both | `lib/screens/accounts_screen.dart` — `_edit` | bottom sheet | NEW – shared `FormSheet`: Cancel + secondary `Use default colour` on the left, filled `Create`/`Save` pill on the right | Name: shared filled field; Type: filled picker row with chevron opening the shared popup menu; Colour: 12 swatches | icon no (preview shows the type glyph); colour yes | Settings → Payment methods → `Add`, or long-press a method row | medium (4) |
| 7 | Merge payment method into another — **Batch 2 migrated** | Edit (applies a change) | `lib/screens/accounts_screen.dart` — `_merge` | bottom sheet | NEW – shared `FormSheet` titled `Merge`, Cancel + filled `Merge` pill | Target method: filled picker row with chevron opening the shared popup menu | icon no; colour no | Settings → Payment methods → merge icon on active row, or `Merge` on an archived row | small (1) |
| 8 | Add rule / Edit rule (auto-category) — **Batch 2 migrated** | Both | `lib/screens/category_rules_screen.dart` — `_editRule` | bottom sheet | NEW – shared `FormSheet` titled `New rule` / `Edit rule`, Cancel + filled `Create`/`Save` pill | Note contains: shared filled text; Category / Applies to: filled picker rows with chevrons opening the shared popup menu | icon no; colour no | Settings → Auto-category rules → `Add rule`, or long-press a rule row | small (3) |
| 9 | Edit category (legacy editor with budget) — **Batch 1 migrated** | Edit | `lib/screens/history_screen.dart` — `_customizeCategory` | bottom sheet | NEW – shared `FormSheet` (legacy AlertDialog removed) | Name/Budget: shared filled fields; Icons/Emoji + Icon grid; 12 colour swatches; Cancel + `Delete` on the left, `Save` pill on the right | icon yes; colour yes | History → Categories drill-down → category menu → Edit/customize | medium (4) |
| 10 | Edit event (legacy editor) — **Batch 1 migrated** | Edit | `lib/widgets/event_actions.dart` — `showEditEventDialog` | bottom sheet | NEW – shared `FormSheet` (legacy AlertDialog removed) | Name/Note: shared filled fields; Icon grid; 12 colour swatches; Cancel on the left, `Save` pill on the right | icon yes; colour yes | History → Events → event menu → Edit; Ledger → Events → event menu/tap → Edit | medium (4) |
| 11 | Accent colour | Edit (setting) | `lib/screens/menu_screen.dart` — `_accentDialog` | centered dialog | OLD – AlertDialog with swatch wrap, `Close` + `Custom…` | Accent: 15 preset swatches (+ current custom swatch) | icon no; colour yes | Settings → Appearance → Accent colour row | small (1) |
| 12 | Pick an accent (custom colour) | Edit (setting) | `lib/screens/menu_screen.dart` — `_pickCustom` | centered dialog | OLD – AlertDialog containing `ColorPicker` wheel + hex code, `Cancel` + `Use` | Accent: colour wheel / colour-code field | icon no; colour yes | From the Accent colour dialog → `Custom…`, or tapping the custom swatch | small (1) |
| 13 | Display currency | Edit (setting) | `lib/screens/menu_screen.dart` — `_currencyDialog` → `widgets/popup_menu.dart` `showPopupChoice` | centered dialog | OLD – centred transparent `Dialog` popup list (dropdown equivalent), immediate apply | Currency: single-choice list (`code - name`) | icon no; colour no | Settings → Money → Display currency row | small (1) |
| 14 | PIN (Set / Change / Disable) | Both (setting) | `lib/screens/menu_screen.dart` — `_pinDialog` action menu + `_askPin` input dialog | centered dialog | OLD – AlertDialog, outlined masked field, `Cancel` + `OK` | 4-digit PIN: masked numeric text (asked twice when setting/changing; once when disabling) | icon no; colour no | Settings → Security → PIN lock row → Set / Change / Disable PIN | small (1) |
| 15 | Encrypt backup / Decrypt backup password | Both (setting action) | `lib/widgets/backup_password.dart` — `askBackupPassword` | centered dialog | OLD – AlertDialog, outlined password fields, `Cancel` + `Continue` | Backup password: masked text; Repeat password: masked text (export only) | icon no; colour no | Settings → Data → `Encrypted export`; Settings import or Sync import of an encrypted file (`_maybeDecrypt`) | small (1–2) |
| 16 | Add entries from SMS | Add | `lib/sync/sms_scan.dart` — `_pickSmsDialog` (via `scanSmsNow`) | centered dialog | OLD – AlertDialog, selectable rows (checkbox-like), `Cancel` + `Add` | Candidate SMS rows: multi-select toggles | icon no; colour no | Settings → SMS → `Scan SMS now`; Home three-dots → Scan messages | small (1 multi-select) |
| 17 | Lent more / Borrowed more (top-up) — **Batch 2 migrated** | Add | `lib/screens/lent_screen.dart` — `_topupDialog` | bottom sheet | NEW – shared `FormSheet` titled `Lent more` / `Borrowed more` with the person as a 14sp caption, Cancel + filled `Save` pill | Amount: shared filled number field with currency prefix; Note: shared filled text; Date + Time: side-by-side shared fields with calendar/clock icons using the Add-expense pickers | icon no; colour no | Ledger → Loans → loan row menu → top-up action | small (3) |
| 18 | Repayment — **Batch 2 migrated** | Add | `lib/screens/lent_screen.dart` — `_repaymentDialog` | bottom sheet | NEW – shared `FormSheet` titled `Repayment`, Cancel + filled `Save` pill | Amount: shared filled number field prefilled with pending; Note: shared filled text | icon no; colour no | Ledger → Loans → loan row menu → repayment action | small (2) |
| 19 | Remind me to ask / to return (one-time reminder) — **Batch 2 migrated** | Edit | `lib/screens/lent_screen.dart` — `_remindDialog` | bottom sheet | NEW – shared `FormSheet` titled `Remind me`, Cancel + filled `Save` pill | Remind once: switch row; Date + Time: side-by-side shared fields with calendar/clock icons | icon no; colour no | Ledger → Loans → loan row menu → Remind action | small (3) |
| 20 | Settle up — **Batch 2 migrated** | Add | `lib/screens/group_detail_screen.dart` — `_settleUp` | bottom sheet | NEW – shared `FormSheet` titled `Settle up`, Cancel + filled `Save` pill | From / To: filled picker rows with chevrons opening the shared popup menu; Amount: shared filled number field prefilled with the suggested transfer | icon no; colour no | Group detail → `Settle up` button | small (3) |
| 21 | Choose sections (report) | Edit (setting) | `lib/screens/insights_screen.dart` — `_chooseSections` | bottom sheet | OLD – custom rounded card sheet with switch rows, single `Done` button (no `Cancel`) | Report sections: 17 switch rows (all `InsightCard` except summary) | icon no; colour no | Insights → Share report → `Choose sections` | large (17 switches) |
| 22 | Date / time pickers (shared) | Both | `lib/app_dates.dart` `showAppDatePicker`; `lib/widgets/bs_date_picker.dart` `showBsDatePicker`; Flutter `showDatePicker` / `showTimePicker` | centered dialog | OLD – platform Material date/time dialogs; BS variant is app-owned AlertDialog with year/month/day grids | Date: calendar day grid (AD platform picker or BS year/month/day grid); Time: clock picker | icon no; colour no | From Add/Edit entry, Lend/Borrow money, loan top-up, loan reminder; also History custom-day filters | small (1–2) |
| 23 | Select range (custom date range filter) | Edit (view setting) | `lib/widgets/range_picker_dialog.dart` — `showRangePickerDialog` | centered dialog | OLD – custom `Dialog` (28dp radius, hard-coded dark surface), month grid, `Cancel` + `OK` | Start day / End day: two-tap day grid with month arrows | icon no; colour no | History date filter → custom range; Insights date filter → custom range | small (2 dates) |
| 24 | Add expense / Add income / Edit expense / Edit income | Both | `lib/screens/add_screen.dart` — `AddScreen` (uses `FormScaffold`) | full screen | NEW chrome – quiet app bar + pinned filled `Save` pill, filled/borderless fields and tiles | Expense/Income: segmented control; Amount: number field; Category: paged 4×2 grid + drag reorder; Payment Method / Received In: 4 payment tiles; Merchant: text + suggestions; Date: picker; Time: picker; Account: picker sheet; Event: picker sheet; Note: text; Receipt: photo picker | icon no (category tiles show icons); colour no | Home/History/Insights/Ledger floating `+`; Home three-dots `Add expense`; desktop top bar `Add`; widget/launcher quick-add shortcuts; entry details → Edit | large (10+) |
| 25 | Lend money / Borrow money | Add | `lib/screens/add_loan_screen.dart` — `AddLoanScreen` (uses `FormScaffold`) | full screen | NEW chrome – quiet app bar + pinned `Save` pill (with error caption) | Lent/Borrowed: segmented control; Amount: number field; Person: autocomplete text + recent-person chips; Lent on/Borrowed on: date picker; Account: picker sheet; Remind me: switch; reminder date + time: pickers; Note: text | icon no; colour no | Ledger → Loans → shared `+`; launcher `Add lent` shortcut (preset to lent) | large (7+) |
| 26 | New group | Add | `lib/screens/new_group_screen.dart` — `NewGroupScreen` (uses `FormScaffold`) | full screen | NEW chrome – quiet app bar + pinned `Save group` pill | Group name: text; Members: text field + Add button in `GroupMembersCard`, remove buttons | icon no; colour no | Ledger → Groups → shared `+` | small (2) |
| 27 | Split a bill / Edit expense (group) | Both | `lib/screens/split_bill_screen.dart` — `SplitBillScreen` (uses `FormScaffold`) | full screen | NEW chrome – quiet app bar + pinned `Save` pill (with validation caption) | Amount: number field; Note/title: text; Group: dropdown popup; Paid by: dropdown popup; Split between: member chips; Equal/Exact/Percent: segmented control; per-member amount or percent fields | icon no; colour no | Ledger → Groups → `Split a bill` card; Group detail → `+`; Group detail expense menu → Edit | large (7+) |
| 28 | Add QR card / Edit QR card | Both | `lib/screens/qr_card_editor_screen.dart` — `QrCardEditorScreen` (uses `FormScaffold`) | full screen | NEW chrome – quiet app bar + pinned `Save` pill | Image: gallery picker with preview; Label: text; Holder name: text; Reference: text | icon no; colour no | Ledger three-dots → QR cards → Add button / card menu → Edit | medium (4) |
| 29 | Edit Home | Edit (layout setting) | `lib/screens/edit_home_screen.dart` — `EditHomeScreen` | full screen | OLD – plain Scaffold with reorderable list, switches, `Reset to default` text button (no save bar; writes live) | Section visibility: one switch per section; section order: drag handles; reset action | icon no; colour no | Home three-dots → `Edit Home`; Settings → Preferences → `Edit Home` | large (9 switches + reorder) |
| 30 | Customize insights | Edit (layout setting) | `lib/screens/edit_insights_screen.dart` — `EditInsightsScreen` | full screen | OLD – plain Scaffold with reorderable list, switches, `Reset to default` text button (no save bar; writes live) | Card visibility: one switch per card; card order: drag handles; reset action | icon no; colour no | Insights → `Customize insights` card | large (17 switches + reorder) |
| 31 | Settings (inline controls) | Edit | `lib/screens/settings_screen.dart` → `lib/screens/menu_screen.dart` — `MenuScreen` (with `SettingsRow`, `PillSegments`, `SettingsSwitchRow`) | full screen | OLD – settings cards with inline segmented controls, switches and text field; changes write straight to the store | Theme: Light/Auto/Dark segmented; Calendar: AD/BS segmented; Hide balance on launch: switch; One-handed mode: switch; Fingerprint: switch (conditional); Accent colour: swatch display (opens dialogs 11/12); SMS import: Manual/Auto segmented; Allowed senders: text field + add button + removable chips | icon no; colour yes (accent swatch display only) | Home avatar / tab header avatar → Settings; desktop sidebar avatar | large (8+ controls) |
| 32 | Auto-category rules (inline enable toggles) | Edit (setting) | `lib/screens/category_rules_screen.dart` — `_CategoryRulesScreenState.build` | full screen | OLD – rule list rows with inline switches and drag reorder; writes live | Rule enabled: one switch per rule; rule order: drag handles | icon no; colour no | Settings → Money → Auto-category rules | medium (one switch per rule) |
| 33 | Add member (group detail) | Add | `lib/screens/group_detail_screen.dart` — `GroupDetailScreen` with `lib/widgets/group_members_card.dart` `GroupMembersCard` | full screen | OLD – inline name field inside Members card, Add button, no save bar | Member name: text field; Add button; per-member remove buttons | icon no; colour no | Group detail → Members section | small (1) |
| 34 | Sync / pairing fields | Edit (settings/pairing) | `lib/screens/sync_screen.dart` — `SyncScreen` | full screen | OLD – plain Scaffold cards with outlined `Code`, `Server`, `Code`/`PIN`, `Address`/`PIN` fields and action buttons | Quick code: text; Server: URL text; Code: text; PIN: numeric text; Address: text; Receive PIN: numeric text | icon no; colour no | Settings → Sync → `Open sync`; Home three-dots → Link to PC; `Link to PC` launcher shortcut | medium (6 fields) |
| 35 | Scan (manual pairing code) | Add | `lib/screens/scan_screen.dart` — `ScanScreen` | full screen | OLD – camera view with manual outlined `Code` field and `Use` button | Code: text field (manual fallback to camera) | icon no; colour no | Sync screen → `Scan`; Use on computer → scan QR | small (1) |

## Already new-style

These Batch 1 surfaces use the newer bottom-sheet design (Batch 2 adds six
more: top-up, repayment, reminder, settle up, rules and merge):

- **New / Edit category**, **New event**, **Add account** — all share `showFormSheet` / `FormSheet` in `lib/widgets/form/form_sheet.dart`, with `SheetStyle` chrome from `lib/widgets/form/sheet_style.dart`, shared filled fields, the shared Icons/Emoji `FormSegmented`, `EmojiPicker` or icon grid, and the Cancel + pill footer.
- **Edit account** — `showAccountEditSheet` in `lib/widgets/account_switcher_sheet.dart`; it uses the shared `_accountEditor` body (live preview, name field, Icons/Emoji segmented control, paged icon grid / emoji grid) inside the same rounded-sheet chrome and footer.
- **Account & avatar** — `showAccountAvatarSheet` in `lib/widgets/account_avatar_sheet.dart`; it uses the same `FormSheetFooter` (Cancel + filled accent `Save` pill) and a live avatar preview.

Full-screen forms 24–28 also use the new form chrome (`FormScaffold` + `PinnedSaveBar`) but are counted as full screens, not sheets.

## Shared widgets

- `lib/widgets/form/form.dart` — barrel export of the form kit.
- `lib/widgets/form/form_sheet.dart` — `FormSheet`, `showFormSheet`, `FormSheetValue`, `FormIconSet`, `FormSheetFooter`; includes optional subtitle, amount, switch, Date/Time and generic picker-row sections (`FormSheetPicker`), plus the shared Cancel + pill footer with secondary text actions.
- `lib/widgets/form/form_sections.dart` — `FormSheetField` (optional trailing icon), `FormIconGrid`, `FormColourSwatches`, `FormPreviewTile`, `FormSegmented`; all presentation-only, no token or `AppSpacing` changes.
- `lib/widgets/form/sheet_style.dart` — `SheetStyle` (top radius, scrim, 40×4 handle) shared by sheets.
- `lib/widgets/form/picker_sheet.dart` — `PickerSheet` / `showPickerSheet`, the selection sheet with a "new" last row (selection only).
- `lib/widgets/form/form_scaffold.dart` + `lib/widgets/form/pinned_save_bar.dart` — full-screen form shell with scrolling body and pinned `FilledButton` save bar.
- `lib/widgets/form/form_group_card.dart` (`FormGroupCard`, `FormRow`), `lib/widgets/form/choice_tile.dart` (`ChoiceTile`), `lib/widgets/form/amount_field.dart` (`AmountField`, `AmountDigits`), `lib/widgets/form/merchant_field.dart` (`MerchantField`).
- `lib/widgets/emoji_picker.dart` (`EmojiPicker`), `lib/widgets/picker_pager.dart` (`PickerPager`), `lib/widgets/segmented_tabs.dart` (`SegmentedTabs`), `lib/widgets/account_icon.dart` (`AccountIcon`), `lib/theme/category_palette.dart` (colour swatch source).
- `lib/widgets/avatar_name_field.dart`, `lib/widgets/avatar_photo_editor.dart`, `lib/widgets/photo_menu_button.dart`, `lib/widgets/profile_avatar.dart`, `lib/widgets/character_avatar.dart` — avatar-editor pieces.
- `lib/widgets/group_members_card.dart` (`GroupMembersCard`) — shared member-name field used by New group and Group detail.
- `lib/widgets/receipt_field.dart` (`ReceiptField`) — photo input inside Add/Edit entry.
- `lib/widgets/settings_row.dart` (`SettingsCard`, `SettingsRow`, `SettingsSwitchRow`, `PillSegments`) — inline settings controls.
- `lib/widgets/account_switcher_sheet.dart` — `_accountEditor`, `showAccountAddSheet`, `showAccountEditSheet`, `AccountSwitcherSheet`.
- `lib/widgets/account_picker_menu.dart`, `lib/widgets/event_actions.dart` — entry points that reuse the account/event sheets.
- `lib/widgets/popup_menu.dart` (`showPopupChoice`, `showPopupChooser`, `AppPopupPanel`) — shared dropdown/chooser surface.
- `lib/widgets/range_picker_dialog.dart`, `lib/widgets/bs_date_picker.dart`, `lib/app_dates.dart` — date-range and AD/BS date picking.
- `lib/widgets/backup_password.dart` — shared encrypted-backup password dialog.

## Confirmation dialogs

Confirmation-only (no user input other than the decision) — not counted in the table:

- `lib/widgets/delete.dart` — `confirmDeleteTxn`: "Delete this entry?" (Keep / Delete).
- `lib/screens/entry_details_screen.dart` `_deleteReceipt` — "Delete receipt?" (Keep / Delete).
- `lib/screens/accounts_screen.dart` `_delete` — "Delete <payment method>?" (Cancel / Delete).
- `lib/screens/history_screen.dart` `_customizeCategory` follow-up — "Delete "<category>"?" (Keep / Delete).
- `lib/widgets/event_actions.dart` `confirmDeleteEvent` — "Delete event?" (Cancel / Delete).
- `lib/screens/group_detail_screen.dart` `_expenseMenu` follow-up — "Delete expense?" (Cancel / Delete).
- `lib/screens/qr_cards_screen.dart` — "Delete QR card?" (Cancel / Delete).
- `lib/widgets/account_switcher_sheet.dart` `showAccountEditSheet` follow-up — "Delete account?" (Keep / Delete).
- `lib/screens/menu_screen.dart` `_clearReceipts` — "Clear all receipts?" then "Last chance" (Cancel / Clear, Cancel / Delete photos).
- `lib/screens/menu_screen.dart` `_erase` — "Erase everything?" then "Last chance" (Keep / Erase, Cancel / Erase everything).
- `lib/screens/use_on_computer_screen.dart` `_showAllowSheet` — "Allow this computer?" (Allow / Deny); `_confirmRemove` — "Remove <device>?" (Remove / Cancel).
- `lib/sync/file_sync.dart` `exportJson` fallback — "Copy backup JSON" (Copy & close / Close); `lib/widgets/event_share.dart` — event summary copy dialogs; `lib/widgets/receipt_viewer.dart` — photo viewer. These are display/copy dialogs, included here only for completeness.

## Unsure

- **Standalone PWA (`webapp/`)** — the Flutter search terms do not cover the phone-hosted JS web UI. Code inspection confirms it has its own inputs (`webapp/app.js`: entry amount/note/date, account name, loan person/amount, pairing code + "Trust this device"; `webapp/js/drawer.js`: amount/note and date selects; `webapp/js/pairing.js`: code cells, computer name, trust checkbox; `webapp/js/pages/home.js`, `webapp/js/pages/history.js`: date picker/search fields). These were not classified into the table because the requested audit scope was the Flutter app (`lib/`); they need a separate JS pass if the PWA is in scope.
- **Selection-only sheets/menus** — `showPickerSheet` (Account/Event pickers inside Add/Edit entry), `AccountSwitcherSheet.pick` and `AccountSwitcherSheet.show`, `showPopupChoice` / `showMenu` filter dropdowns (date, type, category, payment, event, account, sort, group, payer). They change form or view state immediately and have no Save step, so they were not counted as separate forms. `showPickerSheet` can open a counted creation sheet through its last "New …" row.
- **Search and live-preview fields** — History search (`_searchField`), desktop top-bar search (`lib/main.dart` `_topBar`), Auto-category rules "Test a note", PWA palette search. They filter or preview and are not saved; not counted.
- **Lock screen PIN pad** (`lib/screens/lock_screen.dart`) — authenticates an existing PIN; it does not add or edit data or settings. PIN *setting* is counted in row 14.
- **Entry details receipt actions** (`lib/screens/entry_details_screen.dart`) — display screen with Add/Replace/Delete receipt actions backed by the system image picker and Camera/Gallery popup; no in-app editable field or Save step, so not counted as a form. The same popup appears inside `ReceiptField` (row 24).
- **Android date/time pickers** (row 22) — counted together as one shared surface; they are platform dialogs, not app-owned layouts, and are invoked from several of the counted forms.
- **Widget picker screen** (`lib/screens/widget_picker_screen.dart`) — picks a launcher widget; no app data/settings input, so not counted.
- **Unreachable / action-only screens** — `lib/screens/web_access_screen.dart` is unreachable with cloud sync disabled and has no inputs; `lib/screens/database_problem_screen.dart`, Sync backup Restore buttons and file import/export pickers are actions without in-app fields.

## Batch 1 status (verified 2026-11-30)

Migrated in this batch (table rows marked above):

- Rows 1, 9: one shared `FormSheet` for New/Edit category, with Name, Budget in
  the existing category editors, Icons/Emoji + icon grid, the 12 app colours on
  both Add and Edit, and Delete on Edit. The legacy `_customizeCategory`
  AlertDialog was removed; its delete confirmation and budget parsing stay as
  before.
- Rows 2, 10: New event and Edit event use the same sheet with Name, Note, Icon
  and Colour. The legacy `showEditEventDialog` AlertDialog was removed.
- Row 6: payment methods now open the shared sheet with Name, a Type picker row
  using the shared field (chevron → shared popup menu), Colour and the
  secondary "Use default colour" action beside Cancel. Titles are "New payment
  method" / "Edit payment method", CTA Create / Save.
- Rows 3–5: every `FormSheet` and Account & avatar now use the same footer:
  accent Cancel (weight 600) on the left, optional secondary text actions
  beside it (error-coloured Delete on edit, "Use default colour" in secondary
  text where relevant), and a filled accent pill CTA (14dp vertical / 32dp
  horizontal padding) on the right, disabled until the form is valid. No save
  semantics changed.
- Shared primitives live once in `lib/widgets/form/form_sections.dart`
  (`FormSheetField` with optional trailing icon, `FormIconGrid` with 18%/28%
  blended selection, `FormColourSwatches`, 60dp `FormPreviewTile`,
  `FormSegmented`) and `FormSheetFooter` in `form_sheet.dart`. No
  `tokens.json`, `tokens.g.dart`, `tokens.css` or `AppSpacing` value changed.
  Colours use the existing `Category.color`, `Project.color` and
  `Account.color` integer fields; no schema or model field was added.
- Gates: 722 tests passed at the end of Batch 1, including new
  footer/validation/preview tests and light/dark goldens for Edit event, Edit
  category, New category and Payment method; PNG screenshots for all six sheets
  are written to `build/visual_checks/forms/`.

## Batch 2 status (verified 2026-12-01)

Migrated in this batch (table rows marked above):

- Rows 17–19: top-up, repayment and reminder now use the shared `FormSheet`.
  Top-up and reminder show Date and Time side by side with the same
  `showAppDatePicker` / `showTimePicker` the Add screen uses. The top-up's Date
  and Time combine into the existing `Topup.date` epoch-millis field; no model,
  database or sync change was made (owner-approved).
- Row 20: Settle up uses two filled picker rows (From / To) and the shared
  amount field; same balance calculation and `addGroupSettlement` call.
- Rows 7–8: Merge and auto-category rule use picker rows backed by the shared
  popup menu. Rule titles are `New rule` / `Edit rule`, CTA `Create` / `Save`;
  the rule dialog never had a Delete action, so none was added (rule deletion
  stays on the list row).
- All six forms keep the same fields, validation and save logic; only the
  presentation changed. No second sheet widget was created and no token or
  `AppSpacing` value changed.
- Gates: `flutter test` reached 740 passed / 4 failed; the four failures are in
  `history_redesign_test.dart` and reproduce unchanged at the pre-Batch-2 HEAD
  (date-rollover stale data: yesterday/salary/bus rows fall outside the current
  month). All Batch 2 and Batch 1 form suites pass, plus light/dark screenshots
  for every migrated form and goldens for Lent more and New rule.

Not migrated (outside Batches 1–2): rows 11–16, 21–23 (settings dialogs,
custom sheets and platform pickers) and rows 24–35 (full screens). The separate
scroll-capture session's files were left untouched.
