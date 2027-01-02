# Android <-> Web parity

The computer dashboard (`webapp/`, served by the phone over Wi-Fi) must stay
consistent with the phone app. **Rule (owner, 2026-12-13):** every phone
feature or UI change that could be used on the computer gets a row here in the
same task, so it can be brought to the web. The phone is the only source of
data; the web reads and writes it live and stores nothing.

Status: **done** (web has it), **web pending** (planned or not yet built),
**phone only** (needs the phone itself; reason given).

## Feature parity

| Phone feature | Web status | Notes |
|---|---|---|
| All Accounts icon (custom tray SVG) | done | `assets/icons/account_all.svg` shared; web `glyphs.ui.accountAll` URL, drawn as a mask (Home fallback, account picker) |
| Home: month, balance, money bar, by category, recent, payment, lent out | done | Rows 2/3 + 1/3; lists fill their card; Lent out is one line until someone owes |
| Home: balance colour and "N% less/more than this time last month" | done (comparison), web pending (balance, entry amounts) | Since 2026-12-31 the phone colours the balance, the comparison and entry amounts (Home, History, events) red and green; the web colours only the comparison, and gets the rest with its own redesign. Same rule and glyphs as `lib/widgets/spend_comparison.dart` (2026-12-15); months follow AD or BS on both (2026-12-25) |
| Currency symbol (रू, ₹, $ …) follows the phone | done | Phone sends `currencySymbol`; amount fields read "रू 0" like the phone |
| Home: Edit Home (section order and visibility) | done | Follows the phone's layout; card widths now persist on the phone (`home_spans_v1`) |
| Home small cards: Today, Daily rhythm (dates), Forecast, Coming up, Goals, To settle, Spending calendar (week figure, squares, two months side by side) | web pending | The web Home has its own cards; these come with its next Home round. The figures' rules are in `lib/home_glance.dart` and `lib/month_dots.dart` |
| Home: card stack, Edit stack | phone only | Saves height on a phone; the web page has the room |
| Forecast counts each bill once | web pending | The web shows no projection today; if it gets one, use `projectSpend` (`lib/analytics.dart`) |
| Tap that opens History: carried motion and Back | phone only | The web has links and the browser's own Back; its pages show the filter at once |
| Calendar AD/BS follows the phone | done | One shared calendar on Home, History, Insights, Ledger; switching on Home applies everywhere, on the phone too (2027-01-02) |
| Theme (Light/Dark/Auto) follows the phone | done | Live; tokens generated from `design/tokens.json` by `scripts/sync_tokens.py` |
| Eight themes (Ledger, Midnight, Paper, Graphite, Tide, Indigo, Moss, Plum) | web pending | The computer page has not been designed yet; it keeps today's look. Colours are ready in `design/tokens.json` (`themes`) |
| Ledger in Ocean blue, no green default | done | The page's dark and light greys are blue-grey too, and its browser bar colour is Ocean |
| Redrawn History, Insights and Ledger (titles in cards, one coloured totals bar, round tabs and chips, calendar in bars) | web pending | Same reason: the computer page has not been designed yet and follows in one go with the themes and Home |
| Add page, rearranged 2026-12-31 (Note and Merchant after Category, slim payment line, date/time/account/event two by two, categories five across) | web pending | Same reason: the drawer keeps the earlier order, the 72dp category and payment tiles and the 56dp rows; it saves the same fields |
| Add opens on the last payment method, per type | web pending | Kept on the phone only and not in the sync payload; the web drawer opens on its own default |
| First Home of a new install: balance, money bar, Recent, By category | web pending | The web draws the phone's saved order; its own default order and Reset to default change with its redesign. Welcome is phone only |
| Pure black | web pending | Same reason: comes with the themes |
| Accent "From theme" | web pending | Same reason: the page gets the last picked accent, Ocean if none |
| Accent section and the custom colour picker (Settings > Appearance) | phone only | The page follows the accent the phone sends; it is picked on the phone (2026-12-31) |
| Font: Google Sans, phone, Nunito, Source Serif 4 | web pending | Same reason; the files would also have to be served by the phone |
| Redrawn Home (balance card with money bar, titles in cards, tick bar) and the 112dp header | web pending | Same reason |
| Appearance page | phone only | The phone's own setting; the page follows it |
| Accent colour follows the phone, Ocean default | done | Default Ocean `#28638A` before pairing |
| Category, account and event icons and emoji | done | Drawn from the phone's `glyphs` setting and its own icon font (`/fonts/DhaddaIcons.ttf`), tabs included: a line at rest, solid when open; no copies on the web. The editors list the phone's `pick` lists, so the added pages (8 category/event icon pages, 5 account pages, 8 emoji pages) appear with no web change |
| Health drawn as a crimson plus where its old green and heart are stored | done | The phone's drawn icon and `Category.shownColor` go out in `glyphs`; the web's Edit category follows `pickedCategoryColor` (2027-01-02) |
| Date formats as on the phone | done | `webapp/js/calendar.js` mirrors `lib/app_dates.dart`: AD month-first ("Tue, Dec 15", "Dec 15, 2026", "Nov 12 – 14"), BS day-first, History headers Today/Yesterday (2026-12-15) |
| Add, edit, delete entry | done | Drawer; its date follows the shared AD/BS calendar |
| Add entry fields: Details card (Date \| Time, Merchant, Account, Event, Note) | done | Same order as `add_screen.dart` had before 2026-12-31: type, amount, Category, Payment Method / Received In, then one card with 56dp rows and inset hairlines. Time is hour / minute / AM-PM menus ("8:40 PM"), saved as the day plus that time (seconds zero, like the phone; an unchanged edit keeps its stored time). Merchant is expense only; recents (8) and suggestions (prefix first, then contains, 4) come from the merchants already on synced entries, and typed text is trimmed and reuses an existing name's spelling (as `ensureMerchant`). Account is the ledger menu (new entries default to the active account, edits keep their own). Event menu: No event, the events, last row New event opens the event editor over the drawer and selects the result. Note shares the card. Details view gains Time and Merchant. Differs: the web shows merchants from entries only (the phone also keeps names from deleted entries); native menus instead of the phone's pickers; receipts are phone-only (caption "Receipt photos are added on your phone") |
| Duplicate entry | done | Row menu and details: opens a new entry filled in from the source, dated now (the phone has no Duplicate; this follows its Repeat chips) |
| Select several entries: change category, account, event, delete | done | On both since 1.12.0. The phone: hold to select, then a bar of actions. Its money card totals the selection; the web shows the net in the bar. The web: checkbox per row (Shift selects a range), bar with count and total; one push for any number of entries |
| Select several entries: add to a group, and Undo | phone only | Groups live only on the phone. The web's bulk actions have no Undo; its delete asks first |
| History search and filters (category, payment, account, period, sort) | done | Search plus five compact menus. Sort has the phone's four options; by amount the list is sorted and collected under day headers in the order each day first appears (as `_dayGroups`). Event cards are not grouped on the web |
| Categories: create, edit, re-order, delete | done | Phone has no archive: delete moves entries to Other. Order per type saved as `sortOrder` (only moved categories are written, as `moveCategoryTo`); icons, emoji and 12 colours are the phone's |
| Category tiles on the web (Add drawer and History > Categories) | done | One shared tile (`js/tiles.js`, `css/tiles.css`, tokens `--tile-*` from `design/tokens.json`): 72dp tile, 16dp radius, 1.5dp border, tinted 32dp icon square, name, accent outline + accent name when selected. Drawer: every category of the chosen type in rows of four (the phone pages 5x2 since 2026-12-31), "+ New" beside "Category" opens the category editor over the drawer and selects the new one; right-click or the tile's menu gives Edit / Delete; drag (or Alt+Arrow) re-orders. History: Expense and Income sections with counts and "+ New", 6 per row from 1240px, 4 from 1000px, 3 below, "N · amount" under each name. Differs: selected label uses the AA accent text colour on dark; no edge-paging, haptics or drag-lift animation |
| Payment tiles (Add drawer: "Payment Method" / "Received In") | done | The active payment methods in their order as equal tiles (more than four wrap in rows of four, fewer share the row); the entry saves the method's id and its kind's payment, as the phone's `_paymentTile`. Icons are the phone's `renderPaymentIcon` (new `payment` entry in the `glyphs` setting) |
| Events: create, edit, delete | done | Phone has no archive/close: delete leaves entries untagged. Now the Events tab of Ledger (as on the phone), no longer in History: table with dates, entries and spent, side panel with by-category bar and entries, Edit/Delete use the same editor (2026-12-15) |
| Insights periods (Month, 3 months, 6 months, Year) | done | |
| Insights "Where it went": half ring with centre total and dates, slice tap, share rows with change line, five rows plus "N more categories" past six | done | `webapp/js/pages/insights.js`, `css/pages.css`, `test/web/insights.test.mjs`. Differs: the change is against the previous whole period (the web has no Compare choice), the slices do not animate between periods, and the web's centre has no Income wording (no Type filter). 2026-12-25 |
| Home "By category": half ring (the default since 1.13.0) or bar, chosen in Edit home | done | `webapp/js/pages/home.js`, `test/web/home_ring.test.mjs`; the choice syncs both ways (`homeChart`). The web ring does not animate between months |
| Insights summary: Income, Net, Per day as three equal centred cells | done | 2026-12-25 |
| Filter and three-dot menus: tinted, ticked choice on the card's fill (2026-12-30) | web pending | Comes with the web's redesign; its menus work as before |
| Insights redesign of Cash flow, Spending trend, How you pay, Largest expenses and the three-row lists with "Show all" | phone only | The web Insights has none of these cards (see the Edit Insights row) |
| Insights: category drill-down with trend | done | Side panel: total, share, month by month, newest 100 entries |
| Edit Insights (card order) | done | "Edit insights" button on the Insights header opens a panel (drag, move up/down buttons, switch per card, Reset to default, "Insights reset to default." toast). The phone's `insightLayout` list is sent and accepted (`lan_store_adapter.dart`). Cards on both sides: Summary, Where it went, Monthly rhythm (phone "Monthly rhythm"), Money on loan. Phone only: Cash flow, Spending trend, Category movers, Largest expenses, How you pay, Top notes, Top merchants, Weekday pattern, Income sources, Personal vs Business, No-spend days, Recurring spends, Biggest day, Loan ageing, Events totals (kept in place when the computer re-orders). Web only: Top days (always last, not in the panel) |
| Ledger: lent and borrowed loans, settle | done | Read-only list plus Settle |
| Ledger layout as on the phone | done | Four totals (To receive, To pay back, Net, Reminders), tabs Loans · Groups · Events, Pending/Settled/All, Lent and borrowed menu, people search; one row per loan, newest first, with "रू X of Y" progress and a details panel (2026-12-15). Differences: dashboard table (progress bar income-coloured and hidden once settled, as on the phone), no loan edit on the web yet (next row); the reminder is changed from the details panel. Groups tab only says groups stay on the phone |
| Edit a loan (lent or borrowed, person, amount, date, account, note) | web pending | Phone since 2026-12-31: `AddLoanScreen(loan:)`, `ExpenseStore.updateLoan`. Edits reach the web through the normal loan sync. Pending because the owner asked for it on the phone; the web needs an edit mode of its Add loan panel with the phone's limits (not below what is repaid, split shares) |
| Delete a loan | done | Like `deleteLoanWithUndo`: gone at once, "<Person> loan deleted · Undo" toast for 5 s, the delete (loan tombstone only; repayments and top-ups live inside the loan on the phone) is sent when the toast ends; Undo sends nothing; closing the page sends it |
| Split with: split an expense with people (Entry details > Split with someone, "Split with" section, `Loan.splitOf`, schema v13) | done (read-only) | The Split sheet is phone only: each part becomes a lent-out loan, the transaction keeps the full amount (Spent, Insights and budgets do not change). Web Details drawer shows the "Split with" list (name, Pending / Paid back, amount, Your part) from the synced loans' `splitOf`; creating, editing and the keep-or-delete choice on deleting stay on the phone. Web loan writes keep `splitOf` |
| Split a bill without a group (Ledger > Groups > +, 1.18.1) | web pending | Phone: `quick_split_screen.dart`, `ExpenseStore.addSplitBill`. The expense and the loans it makes reach the web through the normal sync, and its details list them. Making one on the web waits for the web's own Split sheet (row above) |
| Ledger: add loan, repayment, top-up, settle, reminder | done | Slide-over panels with the phone's fields; repayments and top-ups are their own records. Change on the details panel's Reminder row opens "Remind me" (Remind once switch, date, time; the phone's result text) and writes the loan's `remindAt` as `setReminderAt` does; the phone reschedules its notification when the change arrives (2026-12-15) |
| Groups, group expense, split sheet, balances, settle up (redrawn in 1.18.0), People: add, rename, remove (1.18.1) | phone only | Groups are phone-local and never sync (`Store.groups` is outside the record sync) |
| Accounts: switch | done | |
| Accounts: add, edit | done | Account menu on Home: Add account, Edit account (name, icon or emoji) |
| Payment methods: list, add, edit, delete, archive, unarchive, re-order, merge | done | Profile menu > Payment methods is the phone's screen as a panel: drag handle, colour dot, name, "<Kind> · N entries", Delete / Archive / Merge buttons, Add, Archived section (Unarchive, Merge) with the caption "Hidden from pickers" (the phone's duplicate "Payment methods" and "Archive or merge" captions are gone on both). Phone only: three-dots row menu, header + button, drag by long-press. Click a row = the phone's long-press Edit (New / Edit payment method: name, type, colour, "Use default colour"). Same refusals and texts as `accounts_screen.dart` ("Has N entries: archive it or merge it...", "Keep at least one active payment method.", last-active delete). Written as `acct` records (`addAccount`, `updateAccount`, `archiveAccount`, `reorderAccounts` numbering: active first then archived; `deleteAccount` as a tombstone) and merge as plain `txn` + archived `acct` records; the phone accepts each (`test/lan_web_writes_test.dart`). Differs: Delete is gone at once with an Undo toast and the tombstone is sent when the toast ends (as loans); the phone's `mergeAccount` also writes a tombstone for the archived source, the web does not; the type menu is a plain list |
| Auto-category rules | done | Profile menu > Auto-category rules: list (first match wins) with drag and move buttons, switch, Edit, Delete with Undo, Add rule (Note contains, Category, Applies to), Test a note. Rules sync both ways (`categoryRules` setting). The add-entry drawer shows the phone's "Category?" suggestion chip, never changes the choice itself and stops once a category was picked by hand (reset when the type changes) |
| Export CSV to the computer | done | Profile menu > Export; same columns as the phone's CSV; saved by the browser only |
| Amount calculator (sums in the amount box) | done | `webapp/js/calc.js` ports `lib/calculator.dart` (exact fractions, half-up cents, same messages: "Finish the sum", "Can't divide by 0", "Must be above 0", "Too large"); + − × ÷ = keys under the box (always shown) and keyboard (+ - * / =); Save stores the answer. `node test/web/calculator.test.mjs`. The amount box now groups digits (1,250) as on the phone |
| Keyboard check replaces Save while the soft keyboard is up (Add/Edit, Lend, Settle up, Split bill, group expense, new group, QR card) | phone only | The web has no soft keyboard: Save stays visible. The web Add drawer is a different layout (centred 64px amount, no box), so the phone's 24/24 amount-box rhythm does not apply; its amount already has 24px above it |
| Welcome (first run: currency, AD/BS, Start, Restore a backup) | phone only | A first-launch event on the phone (nothing recorded, no entries); the computer shows data only once the phone has paired, so it has no first run (2026-12-16) |
| Old Sync page (Settings > Sync > Open sync, Welcome and Link to PC entries): phone-to-phone link, Direct WiFi, file backup, Local backups (n/5) | phone only, removed | The page is gone from the phone (2026-12-16). Settings keeps Backup & Import (the one shared `importBackupFile`), and Welcome's "Restore a backup" opens the file picker and runs that same import. Link to PC and the web dashboard are unchanged; the sync engine and its automatic pre-sync backup stay, only their UI is removed. The web never had this page |
| Wording: "Add transaction" where the type does not matter (Home, History, Insights empty states, launcher shortcut, widget), "Transaction details", "Delete transaction" | done | Web Home's first-use card says "Add transaction"; the web details panel already reads "Details" and "Delete". The type stays where it is known: the Add title, groups, split bill (2026-12-16) |
| Updates in the app (card, header ring, About dot, About page with Check for updates and its switch) | phone only | The phone installs the app and serves the web page, so updating the phone updates the web too; a computer has nothing to install (2026-12-27) |
| What's new sheet after an update | phone only | Shown once per version on the phone after an update; the web is updated by the phone and has no release notes (2026-12-16) |
| Home on a new ledger: one "No entries yet" card | done | When the active account has no entries at all, Home shows the money card and one card ("No entries yet", "Your month fills in as you add.", Add transaction); the other cards wait for the first entry. A month without entries in an account that has some keeps the usual cards (2026-12-16) |
| Share an event, a group or Insights as an image, PDF or text, with a preview; Save to the device (2027-01) | web pending | Phone: `lib/report/`. The web has no event, group or Insights export yet and no groups; the browser can print or save its pages. Not asked for |
| Entry details: Share as plain text | web pending | Phone sends one line (`Lunch, रू 450, Food, 14 Poush, Cash`) through the share sheet and the "Split expense · Soon" item is gone. The web details panel has only Edit, Duplicate and Delete, no placeholder to remove; a Share/Copy action is not requested (2026-12-16) |
| Add: category suggestion chip and "Saved" message | done | The suggestion is the shared chip, 36px tall as the phone's 36dp pill; saving shows "Saved" through `js/toast.js` as the phone's snack bar (2026-12-16) |
| 48dp targets, screen-reader names, large-text fit (Home, Add, Welcome, What's new) | phone only | Touch-target sizes and Android text scaling; the segmented control track is 48dp on the phone (token `segmented.height`) and the web has no such control (2026-12-16) |
| Default categories: Food & Drinks, Bills & Utilities, Education and Groceries; a name may take two lines in the picker | done | The page lists the phone's own categories, so the names and new ones arrive by themselves; its tiles are 72px or taller and wrap the name (2026-12-31) |
| Scan, receipts photos, QR cards (cards to swipe, also full screen, several pinned, copy account name and number, crop the picture and change the crop later) | phone only | Need the camera and phone storage; account numbers never leave the phone (2026-12-31) |
| PIN lock, Lock after, home-screen widgets and hiding amounts in them, SMS import | phone only | Phone features |
| Gestures page: Shake to hide, Face down to lock, Hold the eye to peek, Hold + for up to four quick actions | phone only | Made for a phone in the hand: the motion sensor, and holding a button with the thumb (2027-01-02) |
| One calendar for a day and a range, AD or BS in its corner | web pending | The web uses its own date field, which follows the phone's AD/BS choice; it comes with the computer page's redesign (2027-01-02) |
| About page (developer, Email, Report a problem) | phone only | The report names the phone and its app version; the web page belongs to that phone (2027-01-02) |
| Backup (its own page since 2026-12-31, with Auto backup, its folder and its optional password), import, sync and web-access settings | phone only | Must be done on the phone (source of truth) |
| History filter order and words: This month, Type, Category, Payment, Account, Event; "Type" while inactive; "All types / categories / methods / accounts / events"; "Custom range" (History and Insights) | done (order), phone only (words) | The web History filters now read Period, Category, Payment, Account, Sort (the web has no Type or Event filter). The phone's pill labels and menu row words have no web counterpart (native selects). 2026-12-16 |
| History: no day total for a day with one plain entry; sort icon in the accent while not newest first; 48dp sort/clear buttons; day header names for screen readers; loading placeholder | phone only | Touch-target sizes, screen readers and the Flutter loading gate. The web History rows keep their day totals |
| Export file name follows the period shown (`dhadda-2026-12.csv`, `dhadda-fy-2083-84.csv`, `dhadda-all.csv`, `dhadda-<from>-to-<to>.csv`) | web pending | The web export (`js/export.js`) names its own files; align it with the phone's `historyExportName` in a later web pass |
| Hide amounts everywhere (`moneyOrHidden`) and the "Show amounts" eye on History, Insights and Ledger while hidden (`HideAmountsAction`) | web pending | The phone's Hide amounts switch lives in the phone's own settings and is not in the sync payload; the web has no hide toggle yet. Until it has one there is nothing to mirror. Home-screen widgets do not honour it either (2026-12-16) |
| Insights wording "To pay back" (was "To return") on the loan card and the shared report | done | Web `insights.js` loan card reads "To pay back" |
| Insights: How you pay rows with a tap into History filtered to the payment mode (`HistoryDayRequest.openPayment`, `chart.payment1..5` tokens) | phone only | The web Insights has no How you pay card (listed under phone-only cards above); the five chart colours are Dart tokens |
| Insights: Recurring spends (merchant, else note, present in 3 of the last 6 months, per-month amount, top 5) and the same rows in the shared report | phone only | One of the phone-only cards the web list keeps in place; computed by `computeRecurringSpends` |
| Insights: bordered `AppCard` cards, rolling Spent / Income / Net / Per day, 48dp legend rows, Largest expenses as list rows, grouped fact and row cards, No matches state with Clear filters, Choose sections on the shared sheet, Compare as a 48dp target | phone only | Presentation and touch targets; the web Insights keeps its own cards and drawer. No data or storage change |
| History and Insights accessibility (`history_insights_a11y_test`: tap targets, labels, contrast, 2x text) | phone only | Android accessibility guidelines |
| Insights periods split (2026-12-17): top bar Month, 3 months, 6 months, Year; Range pill menu Last month, Fiscal year, All time, Custom range; exactly one control active; Year follows the app calendar (AD Jan-Dec, BS Baisakh-Chaitra); caption "Spent in Fiscal year 2083/84"; segmented control with no selection fades its pill | `lib/insight_data.dart`, `lib/screens/insights_screen.dart`, `lib/widgets/{segmented_tabs,pill_track}.dart` | `webapp/js/pages/insights.js` (tabs only) | web pending: the web Insights already has the same four tabs (Month, 3 months, 6 months, Year) but no Range pill, so Last month, Fiscal year, All time and Custom range are not on the web; its Year is the rolling last 12 months, not the calendar year. Presentation and filters only; no stored or synced data changes. Old filter keys `fy` and `last6` stay valid on the phone. |
| Insights smooth period switching (cards glide height, bars, ring, line and meters tween over 300 ms, small figures roll) | `lib/screens/insights_screen.dart` | same Flutter file; `webapp/js/pages/insights.js` | phone only: motion on the phone's own cards; the web redraws its panel with no phone-style card motion. |
| Settings regroup (grouped 56dp cards, section titles, PIN keypad sheet, Hide amounts switch, no placeholder Developer row, "Edit insights" wording) | `lib/screens/{settings_screen,menu_screen}.dart`, `lib/widgets/{settings_row,page_top_bar}.dart` | — | phone only: the web has no Settings page (its pairing and calendar choice live in the dashboard header). The "Edit insights" rename is done on the web too (`webapp/js/pages/insights.js`). |
| Groups vocabulary ("To receive" / "To pay back") and Ledger Groups rows | `lib/screens/lent_screen.dart`, `group_detail_screen.dart` | `webapp/js/pages/ledger.js` (loans only) | phone only for Groups (groups are phone-local and never sync); the web Ledger already uses "To receive" / "To pay back" for loans. |
| Hide amounts in group screens (Group detail, expense, Settle up, Split bill, Split with) | `lib/screens/group_*.dart`, `split_bill_screen.dart`, `lib/widgets/split_with_section.dart` | — | phone only: groups are phone-local; the web has no hide toggle yet (see the Hide amounts row above). |
| Delete placement in sheets and cards (sheet footer = one left text action + pill; trash on the title row; "Use default" on the Colour heading; round loan delete; "Tap to edit · Drag to reorder" caption) | `lib/widgets/{form/form_sheet,form/form_sections,choice_grid,section_header,tonal_pill_button,accent_sheet,account_switcher_sheet,category_grid,group_kind_grid}.dart`, `lib/screens/{lent,accounts,category_rules,use_on_computer}_screen.dart` | — | phone only: the web has no bottom-sheet footers, its Delete sits on its own row (category and event editor, details panels) or in a confirm row, and its tiles have no edit mode or caption (right-click menu edits and deletes). |
| Payment methods and Rules copy (duplicate caption dropped, "Any type" label) | `lib/screens/{accounts,category_rules}_screen.dart` | `webapp/js/paymethods.js`, `webapp/js/rules.js` | web pending: wording only, no data change; the phone copy is the reference. |
| Backup / export file names: phone backup `dhadda-YYYY-MM-DD.json`, share text "Dhadda backup"; web CSV export `dhadda-YYYY-MM.csv` (was `expense-`) | `lib/sync/file_sync.dart` | `webapp/js/export.js` | done: the web CSV now carries the same `dhadda-` prefix. |
| Release 3 accessibility (`ledger_settings_a11y_test`: tap targets, labels, contrast, 2x text on Settings, Ledger, Group detail, Add loan, Split bill, Payment methods, Rules, Link to PC) | `lib/widgets/{app_filter_chip,menu_row,page_top_bar,settings_row}.dart`, `lib/screens/add_loan_screen.dart` | — | phone only: Android accessibility guidelines. |
| Safe to spend on Home (1.10.0) | web pending | Needs a `plan_math` port for one read-only figure. A layout saved on the computer keeps the phone's Safe to spend row (place and switch): the web only rewrites the ids it knows. The web Home shows no daily allowance, so nothing there differs from the phone's Today card |
| Plan: page account button, Budgets, budget sheet | web pending | The web has no Plan page or category budget editor (it only keeps a budget it was sent) |
| Plan: monthly limit | web pending | No web editor. An account saved on the computer keeps the phone's `monthlyLimit` |
| Plan: Bills list, bill page, New / Edit bill, pay, skip, a bill's own icon or emoji | web pending | The web pages do not read or write bills, so the computer never pushes one; a read-only list comes first. A web edit of a paid entry keeps its bill link |
| Plan: Goals, goal page, add and take out money | web pending | The web pages do not read or write goals, so the computer never pushes one |
| Period review (1.10.0): the month's review page, Home's card and the Insights row | web pending | Needs the plan, bill and goal figures the web does not have. The share picture and the 9:00 reminder on the 1st are phone-only |
| Category picker sheet (Add budget, bill) | web pending | Part of the Plan screens the web does not have |
| Short lists as bottom sheets; snackbar radius | web pending | Presentation only: the web keeps its own menus and toast |
| Imported e-wallet texts filed under E-wallet (was Cash) | phone only | SMS import is on the phone |
| Bank SMS (1.11.0): review sheet, My accounts, the "to check" counts, "Check payments" (was "Scan messages") | phone only | Messages are on the phone, and what was done with them is not sent to the computer. Entries it adds sync like any other |
| Allowed senders and My accounts as one card with Add and a cross, a lone Done across the sheet, one sheet title size (1.20.0) | phone only | The lists are about the phone's SMS. The web has no bottom sheets, and its Add and Edit account are one dialog already |
| Automatic tracking page (1.18.0): SMS import, payment app notifications, "Spent or received?", a category picked from a row's icon | phone only | Messages and notifications are on the phone. Entries added sync like any other |
| Import statement (1.13.0): eSewa `.xls`, bank CSV, Dhadda's CSV | phone only | Uses the phone's records of what was already added, which are not sent to the computer. Entries it adds sync like any other |
| "Ask right away": a notification after each payment, and its "What was this for?" sheet | phone only | The messages and notifications are on the phone. Entries added sync like any other (2027-01-02) |
| Transaction details "From SMS" and "What was this?" (1.13.0) | phone only | The messages and the records of them are on the phone |
| Home money bar: Spent, Income and Lent out open their lists (1.13.0) | web pending | The web's History has no type filter and only this or last month, and its Ledger filters can't be set from another page |
| SMS explanation sheet before Android's question, and the Privacy page (1.11.0) | phone only | The permission and the messages are on the phone; the Privacy page is in the phone's Settings, and `PRIVACY.md` holds the same text |
| Category rules matched on the merchant, and offered for it (1.11.0) | web pending | The web's suggestion and rule prompt were not changed |
| Insights spending calendar (day tints, bill dots, the day's total and bills, open in History) | web pending | The web Insights draws only four of the phone's cards and reads no bills; it keeps the card's place and on/off state in the shared layout |
| Bill reminders | phone only | Notifications live on the phone |
| Delete a payment method a bill uses (refused with the reason) | web pending | The phone refuses and says to change the bill; the web's own delete check was not changed |

## History

**Prompt 2 sync (branch `sync`):** the new PWA lives in `webapp/` (copy of
web-v2 plus manifest/service worker), served from Cloudflare Pages
`https://dhadda-web.pages.dev`; the sync Worker is
`https://dhadda-sync.<subdomain>.workers.dev` with D1 `dhadda-vault`.
`archive/web-v2-prototype/` is now only the presentation source. Both sides use
`design/SYNC_PROTOCOL.md`; the phone creates the vault/key in Settings →
Web access. Existing LAN sync and the embedded Flutter-web bundle are unchanged.


Last synced Android commit: `62144f3` (2026-11-29) — minimal-copy pass; no
token, palette, icon or layout changes.

**Prompt 3 (branch `lan-sync`, in progress):** the cloud path is being replaced
by a phone-hosted LAN mode. Phases 3–4 landed the matching "Link to PC"
screens on both sides. No new design tokens were introduced.

**`web-v2` experiment:** this branch adds a separate lightweight web app under
`archive/web-v2-prototype/` (plain JS/CSS, no framework, ~17 KB gzip including demo data). It
does **not** change Android or the existing Flutter-web build. The legacy rows
below still describe the shipped Flutter-web path. See
`design/WEB_V2_PHASE0.md` and `design/WEB_V2_REPORT.md`.

Both platforms are one Flutter codebase. "Android file" and "Web file" are
often the same file; that is expected and listed under Intentional differences.

Batch 1 and 2 forms (2026-12-01): the shared `FormSheet`, its Cancel + pill footer
with secondary text actions beside Cancel, the shared field with an optional
trailing chevron, 6-column icon grid, 12 colour swatches, 60dp live preview
tile, and the migrated event/category/payment-method/loan-action/settle-up/rule/
merge sheets are **web pending** for the standalone PWA. Reason: this task explicitly forbids changing
`design/tokens.json`, `lib/theme/tokens.g.dart`, `design/tokens.css` and
`AppSpacing`, and the PWA has no equivalent bottom-sheet editor. Flutter web
shares the Android widgets unchanged.

Minimal-copy pass (`62144f3`): sheet name fields, placeholder/label copy and
button verbs were shortened in the shared Flutter widgets. The standalone PWA
(`webapp/app.js`, `webapp/js/drawer.js`, `webapp/js/pages/history.js`,
`webapp/js/pairing.js`, `webapp/lan-sync.js`) was updated in the same task for
search/note/pairing placeholders and save buttons. No new colours, icons,
spacing or tokens, so no CSS regeneration was needed; the PWA still serves from
`webapp/` (HTTP 200 verified).

| Screen / component | Android file(s) | Web file(s) | Status |
|---|---|---|---|
| Icon tiles and glyphs (Phase 4b) | `lib/theme/{icon_tokens,tokens,tokens.g}.dart`, `lib/widgets/{app_icon,category_tile,event_thread_card,popup_menu,photo_menu_button,account_icon,account_switcher_sheet,settings_row,empty_state,emoji_picker}.dart`, `lib/screens/{add_screen,insights_screen,lent_screen,entry_details_screen,lock_screen,widget_picker_screen}.dart`, `lib/models.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` has its own CSS tiles/glyphs | web pending for the standalone PWA: this task explicitly scoped `webapp/` out of scope; Flutter web shares the Android widgets. Canonical 32/40/64 tiles, 14%/16% tints, circle controls and `layers_outlined` All Accounts are Dart-only; `design/tokens.json` → `tokens.g.dart`/`tokens.css` re-synced (details hero radius 20→16). No data/schema change. |
| Semantic colour tokens (Phase 5): range dialog follows light/dark, Sync link uses `income`, Add delete badge uses `expense`/`onAccent`, receipt/drag shadows use `shadow`, QR plates/scanner use `lightSurface`; stored category/event/account colours untouched | `lib/widgets/{range_picker_dialog,event_thread_card,receipt_field,insight_report}.dart`, `lib/screens/{sync_screen,add_screen,web_access_screen,edit_home_screen,edit_insights_screen,scan_screen,qr_card_viewer_screen,qr_card_editor_screen,qr_cards_screen,use_on_computer_screen}.dart` | same Flutter files; standalone `webapp/` PWA keeps its own hand-written CSS tokens | web pending: the standalone PWA has no Flutter range dialog and reads `webapp/css/tokens.css` (dark-only palette) instead of the generated tokens; Flutter web shares the Android widgets. No token value changed — `python scripts/sync_tokens.py --check` passes. Contrast findings in `docs/colour-contrast-audit.md`. |
| Glyph contrast floor (saved category/event/account colour on its own tile tint lifts only when below 3:1) | `lib/theme/palette.dart` (`glyphColorOnTile`), `lib/widgets/{app_icon,category_tile,category_icon,event_thread_card}.dart`, `lib/widgets/form/form_sections.dart`, `lib/screens/{add_screen,home_screen,entry_details_screen,insights_screen}.dart` | same Flutter files; standalone `webapp/` PWA keeps its own CSS glyph colours | web pending: the standalone PWA has its own CSS tiles/glyphs and no shared Dart theme; Flutter web shares the Android widgets. No token value changed (`sync_tokens.py --check` passes). Rule and numbers in `docs/colour-contrast-audit.md` §7. |
| Motion foundation: page transition, selection pill glide (nav + segmented), rolling amounts, meter fill-once, saved check, Home entrance, haptics; `motion.*` tokens | `lib/theme/{page_transition,haptics,app_theme}.dart`, `lib/widgets/{pill_track,rolling_amount,meter_fill,saved_check,floating_bottom_bar,segmented_tabs,stat_strip,choice_grid,category_grid,app_filter_chip,delete}.dart`, `lib/screens/{home_screen,add_screen,history_screen}.dart`, `MainActivity.kt`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widgets (haptics are Android-only). `tokens.g.dart` / `tokens.css` regenerated; the PWA reads its own CSS. |
| Decimals: one typing rule, one display rule (whole amounts plain, others two decimals), paisa-exact sums | `lib/format.dart`, `lib/money_math.dart`, `lib/screens/*` | `webapp/js/format.js`, `webapp/js/drawer.js` | done for display and edit (web `money()` follows the rule; an untouched edit keeps the stored number). The web `cleanAmount` already matched the phone's typing rule. |
| Amount box: one 60dp left-aligned line, calculator keys (+ − × ÷ =) and live answer | `lib/widgets/form/{amount_field,calculator_keys}.dart`, `lib/calculator.dart` | `webapp/js/drawer.js` | web pending: the PWA's drawer keeps its plain amount input; the calculator is a phone-keyboard aid first (owner's brief). |
| Money bar glide (shared font size down to 0.82, one glide for a cell that still does not fit) | `lib/widgets/stat_strip.dart`, `design/tokens.json` (`motion.glide*`) | PWA stat strips | web pending: the PWA strips truncate; mobile-first for this programme. |
| Top bar and pinned strip solid, glass only on the bottom bar; pressed rows paint no box | `lib/widgets/{collapsing_top_bar,pinned_strip,glass_surface,app_list_row}.dart` | `webapp/css` | no change needed on the web: the PWA has no `backdrop-filter` (its bars are already solid). |
| Glass bars go flat while a list scrolls (`GlassSurface`, `ScrollActivityScope`); `glass.plainAlpha`, `motion.glassRestore`, `motion.glassGrace` | `lib/widgets/{glass_surface,pinned_glass_strip,scroll_activity,floating_bottom_bar,collapsing_top_bar}.dart`, `lib/main.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widgets. The renderer policy (v2) is Android-only. The pinned History/Insights strip also takes the bar glass (`PinnedStrip`); web pending with the same reason. |
| Empty states (title + message + action, `EmptyState.done`) and the delayed loading placeholder; `motion.load*` tokens | `lib/widgets/{empty_state,loading_placeholder}.dart`, `lib/screens/{home,history,insights,lent,qr_cards}_screen.dart`, `lib/main.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widgets. |
| Default accent "Ocean" `0xFF28638A` (the owner's wallpaper colour), first accent choice; Settings accent row shows the wallpaper colour when Match wallpaper is on | `lib/store.dart` (`kDefaultAccent`), `lib/screens/menu_screen.dart` | `design/tokens.json` web reference accent (teal seed), `webapp/` | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Web values left alone; stored accents are never changed. |
| Design tokens | `lib/theme/{tokens,palette,typography,app_theme}.dart` | same + `design/tokens.json` -> `lib/theme/tokens.g.dart`, `design/tokens.css` | ✅ synced |
| App shell / nav | `lib/main.dart` | same (sidebar >=900, tab bar <900) | ✅ synced |
| Top bar, desktop Add, shortcuts | `lib/main.dart` | same | ✅ synced |
| The top-bar + follows the page (phone `_openAdd` / `_applySectionAdd`): Home, History, Insights = new entry; Ledger > Loans = Add loan; Ledger > Events = New event; Ledger > Groups = toast "Groups are added on your phone" | `lib/main.dart`, `lib/screens/lent_screen.dart` | `webapp/js/shell.js` (`addTarget`), `webapp/js/pages/ledger.js`, `webapp/js/pages/manage.js` | done: the button's label and tooltip follow (Add / Add loan / New event / New group), stay enabled on Groups, and the `n` shortcut does the same. Groups are phone-only (not in the sync payload). The phone's menu there also has Split a bill (1.18.1), see its row |
| One-handed mode | removed (2026-12-17) | Removed from the phone (Settings row, bottom-pinned Ledger tabs/chips, `oneHanded` setting). Never on the web. Old backups keep `one_handed_mode` / `one_handed_choice_v1` and import ignores them. Older notes below that mention one-handed pinning are historical |
| Home | `lib/screens/home_screen.dart`, `lib/home_layout.dart` | same Flutter files; standalone `webapp/` PWA (`js/pages/home.js`, `css/home.css`, `css/home-edit.css`) | ✅ synced — the PWA dashboard now follows the phone's `calendarSystem` setting (BS by default, AD when the phone is in AD) and offers an AD/BS toggle in the month picker that writes the choice back through LAN sync. KPI columns share one value baseline and caption row; edit-mode cards no longer tilt/scale when dragged (the whole card is a drag handle) and Reset is a pill beside Done. |
| Home account switcher | `lib/widgets/account_switcher_sheet.dart`, `lib/screens/home_screen.dart`, `lib/format.dart` | same | ✅ synced — bank icon opens the Ledger list; greeting names the active account |
| Home header refinement (32dp top inset, fixed 44dp row, bare 26dp **neutral** account icon, greeting-only name, fixed 48dp title row, 16dp Balance gap, month-to-date spend comparison, no Overspent) | `lib/screens/home_screen.dart`, `lib/widgets/spend_comparison.dart`, `lib/widgets/account_icon.dart`, `lib/theme/top_bar_tokens.dart`, `lib/theme/app_spacing.dart` | same Flutter files; standalone `webapp/` PWA | web pending for the PWA header rhythm/comparison (presentation-only change; `Overspent` was removed from `webapp/js/pages/home.js`). Flutter web shares the Android files. |
| Account picker popup + shared `AppPopupMenu` (neutral glyphs, 8dp vertical padding, 35% scrim, right-aligned 16dp from edge) | `lib/widgets/account_picker_menu.dart`, `lib/widgets/popup_menu.dart`, `lib/widgets/home_more_menu.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA (`css/home.css`, `js/pages/home.js`) | partially synced: the PWA account popup now sizes to its content (no fixed 224px), drops the check mark and marks the active account with accent colour + 600 weight, matching Android. Flutter web shares the Android widgets. See `SPACING_REPORT.md` → "Popup consistency". |
| Add/Edit account sheet (4 icon pages + 4 emoji pages, recents-first ordering, no emoji search, long-press edit) and the shared `FormSheet` / `PickerSheet` used by Add's New category, New event and Account selection | `lib/models.dart`, `lib/widgets/account_switcher_sheet.dart`, `lib/widgets/form/{form_sheet,picker_sheet,sheet_style}.dart`, `lib/widgets/emoji_picker.dart`, `lib/widgets/picker_pager.dart` | same Flutter files; `archive/webapp-legacy/app.js` (archived Dec 2026, never loaded by `webapp/index.html`) settings | web pending for the standalone PWA editor and recents UI (presentation-only); account fields and recents travel in the LAN/backup payload. |
| Account & avatar sheet (four styles, 16 approved canvas characters on two paged grids, 12 ring swatches, 80dp preview ring, 180dp photo crop with source menu at the preview's top-right, source label "Gallery" with a circular tap highlight, pinned Save footer, compact unlabelled name pill; sheet height follows content — short tabs pull the card down, Photo grows) | `lib/widgets/account_avatar_sheet.dart`, `lib/widgets/character_avatar.dart`, `lib/widgets/avatar_name_field.dart`, `lib/widgets/photo_menu_button.dart`, `lib/widgets/avatar_photo_editor.dart`, `lib/widgets/profile_avatar.dart`, `lib/store.dart` | same Flutter files; `archive/webapp-legacy/app.js` (archived Dec 2026, never loaded by `webapp/index.html`) avatar glyph | web pending for the standalone PWA: its editor still shows emoji/initial only; canvas characters, ring swatches, the photo crop editor and the content-height sheet are not ported (presentation-only; no token changes this task). Flutter web shares the Android widgets. |
| Backup / Link-to-PC payload (account icon fields + profile/avatar + photo path/framing + icon/emoji recents, schema v2) | `lib/models.dart`, `lib/store.dart`, `lib/sync/lan_store_adapter.dart`, `lib/sync/cloud_sync.dart` | `archive/webapp-legacy/app.js` (archived Dec 2026, never loaded by `webapp/index.html`), `webapp/js/pairing.js` (unmodified) | ✅ synced — v2 backup restores old files with Initial/coral/canvas-index-5 default and keeps the 0–15 index, ring colour, photo path/framing and previous style; LAN `accounts`/`avatar` rows carry the same data, photo bytes stay on the phone (path + framing only). |
| Home amount treatment | `lib/widgets/money_text.dart` | same | ✅ synced |
| Header actions (`TopBarAction`: one size, spacing and edge on all four tabs, no shrink on collapse) and shared money bar (`StatStrip`) | `lib/widgets/{top_bar_action,stat_strip,collapsing_top_bar}.dart`, tab screens | same Flutter files; standalone `webapp/` PWA | web pending: Flutter web shares both widgets; the standalone PWA has no collapsing bar, header action row or History summary bar to align. |
| History | `lib/screens/history_screen.dart` | same (Flutter web) / `archive/webapp-legacy/app.js` (archived Dec 2026, never loaded by `webapp/index.html`) (standalone PWA) | web pending: Flutter web renders the same screen; the standalone PWA still has its older search/type-only History with no pill filters (prompts 1–2), so the adaptive Spent / Income / Net bar cannot be mirrored there yet. Search matching merchant names is mirrored in both. Pinned search + pills (Dec 2026 scroll symmetry) and the search row folding into a bar search icon in Export's slot (Dec 2026) are Flutter-only for the same reason (the PWA has no collapsing bar or header export); day totals already right-align on the PWA and it has no event groups inside days, so no "+0" there; the renderer-per-device policy is Android-only (no web equivalent). |
| Event thread card on History + Home Events (shared 64dp header / 60dp rows, tiled thread line, event icon+colour, header total + date span, long-press Edit/Share/Delete on History/Ledger, adaptive popup placement, image share) | `lib/widgets/event_thread_card.dart`, `lib/screens/{history_screen,home_screen}.dart`, `lib/widgets/popup_menu.dart`, `lib/report/` | same Flutter files; standalone `webapp/` PWA keeps its own older History/Home | web pending: this task was scoped to the Flutter History card, Home Events section and Share action, with `design/tokens.json`, `tokens.g.dart`, `tokens.css` and `AppSpacing` explicitly unchanged. Flutter web shares the Android widgets; the standalone PWA keeps its older event presentation, but its Events list now mirrors the date span + total subtitle (Dec 2026). |
| Insights (History-style pinned pill row, quiet hero with Per day, borderless 20dp cards, muted cash-flow bars, thin donut, cumulative trend, Compare-only movers, six-month rhythm, loans, largest expenses, masked PNG/PDF report) | `lib/screens/insights_screen.dart`, `lib/insight_data.dart`, `lib/insight_layout.dart`, `lib/report/`, `lib/screens/edit_insights_screen.dart`, `lib/widgets/{app_screen,collapsing_top_bar}.dart` | same Flutter files; standalone `webapp/js/pages/insights.js` | web pending: this task was explicitly Android-only by request ("do not touch the web app"). Flutter web shares the new widgets; the standalone PWA keeps its older Insights page. Presentation-only; no token/palette or storage changes. The "Top merchants" card (on by default) is likewise Flutter-only; the PWA has no Insights cards to add it to. |
| Lent | `lib/screens/lent_screen.dart` | same | ✅ synced |
| Insights period tabs (Month / 3 months / Year / FY + Range pill), no sparkle icon, Monthly rhythm hidden for 6+ month periods; Ledger tabs-first layout with side-by-side totals and reworked loan/group rows; tab-bar slide curve | `lib/screens/insights_screen.dart`, `lib/screens/lent_screen.dart`, `lib/widgets/floating_bottom_bar.dart` | same Flutter files; standalone `webapp/` PWA | web pending: owner asked for the dev (Android) build only; Flutter web shares the widgets. No tokens changed. |
| Settings | `lib/screens/settings_screen.dart`, `menu_screen.dart` | same (pushed from avatar) | ✅ synced |
| Add / Edit sheet (safe-area header/Save bar hidden while a sheet is open, light selected pill, plain left-aligned amount Text (40→24sp, hidden keyboard field, grouped digits) and centred details digits, per-type 4x2 equal-weight paged categories with 72dp tiles that keep their size in edit mode and carry an embedded 24dp delete badge, one-gesture long-press drag reorder with animated slots, aligned Account/Event value columns, 56dp Merchant row with 30dp recents/44dp suggestions aligned to the 16dp card content edge, one "Receipt optional" heading with right ⋯ menu, one-plus add labels) | `lib/screens/add_screen.dart`, `lib/widgets/form/{amount_field,merchant_field,form_scaffold,form_sheet,picker_sheet,sheet_style,pinned_save_bar,segmented_tabs,choice_tile}.dart`, `lib/widgets/receipt_field.dart`, `lib/merchants.dart`, `lib/models.dart`, `lib/store.dart`, `lib/data/app_db.dart` | same Flutter files; standalone `webapp/` PWA | web pending for the standalone PWA (presentation-only; the category `type` and merchant name travel in the existing backup/sync record; the merchant "Add …" row is now label-only with no `+` icon and the standalone PWA has no merchant row to mirror; no token or palette changes — `design/tokens.json` gained form/merchant/sheet/amount metrics only; cross-page edge-hold drag, the temporary trailing page and the "Edit category" sheet with per-device palette keys are Flutter-only additions — web pending for the standalone PWA, which has no paged category grid or edit sheet, and palette keys are not part of the LAN payload; refined drag uses one gesture layer above the pager, no edge glow, a growing page dot + light haptics, and a single write on drop — also Flutter-only; the Edit sheet now saves emoji per category (settings key), centres Icons/Emoji labels and uses Cancel + Delete on the left with Save on the right) |
| Expense / Income details (safe-area header, centred sign-free amount in the expense/income colour, "Payment Method" / "Received In" label, Merchant row after Category on expenses, "Receipt optional" tiles / 84dp thumbnails with red remove badge and left-anchored ⋯ menu) | `lib/screens/entry_details_screen.dart`, `lib/widgets/popup_menu.dart`, `lib/widgets/form/amount_field.dart` | same Flutter files; standalone `webapp/` PWA | web pending for the standalone PWA (presentation-only; no token or palette changes) |
| Receipt preview strip, shared delete badge, amount coloured at zero, category icon keeps its colour when selected | `lib/widgets/{receipt_preview,remove_badge,receipt_field}.dart`, `lib/widgets/form/amount_field.dart`, `lib/screens/{add_screen,entry_details_screen}.dart` | `webapp/js/drawer.js`, `webapp/css/drawer.css` | ✅ amount colour synced (not checked in a browser); selected category chip already keeps its colour on the PWA; receipts and edit-mode delete badge do not exist there |
| Undo prompt for every delete, prompt above the nav capsule, receipt menu with Gallery/Camera | `lib/widgets/{app_snack_bar,delete,receipt_preview,floating_bottom_bar}.dart`, `lib/main.dart`, `lib/store.dart` | standalone `webapp/` PWA | web pending: the PWA keeps its inline delete confirmation and has no Undo (it would need the same revision rules in its sync code); receipts do not exist there |
| Income category icons (gift, trophy, Salary follows currency) | `lib/widgets/category_icon.dart`, `lib/models.dart` | standalone `webapp/` PWA | web pending: the PWA has no income icon set and draws every income category with the Other glyph |
| Groups (list, new/edit group, group page, balances, expense details, add expense, split sheet, settle sheet, share summary) | `lib/screens/group_detail_screen.dart`, `group_expense_screen.dart`, `group_balances_screen.dart`, `split_bill_screen.dart`, `new_group_screen.dart`, `lib/group_split.dart`, `lib/widgets/{group_widgets,group_split_sheet,group_settle_sheet,group_people,group_kind_grid,category_grid,choice_grid}.dart`, `lib/screens/add_screen.dart` (grid moved, no visual change) | — | n/a for the standalone PWA: groups are phone-local and the PWA has none. Flutter web shares these widgets. No tokens changed. |
| Add loan | `lib/screens/add_loan_screen.dart`, `lib/widgets/form/` | same | ✅ synced |
| Toasts / sheets | `lib/widgets/app_snack_bar.dart`, theme | same | ✅ synced |
| Embedded bundle / phone-hosted web UI | `lib/sync/phone_host_io.dart` (`pubspec.yaml` bundles `webapp/`, `webapp/css/`, `webapp/js/`, `webapp/js/pages/`, `webapp/assets/`, `webapp/vendor/`) | `webapp/` plain-JS PWA — the phone host now serves it directly as `webapp/<name>` (no copy into `assets/webapp/`; `tool/build_embedded_web.dart` is obsolete for this path) | ✅ synced — served from `webapp/` directly |
| Link to PC (phone-hosted LAN; was "Use on computer"; PC wording on web pairing) | `lib/screens/use_on_computer_screen.dart`, `lib/sync/lan_host.dart` (Wi-Fi-first address + 5 s refresh), `lib/sync/lan_server.dart` | `webapp/index.html`, `css/pairing.css`, `css/tokens.css`, `js/pairing.js` (landing + code screens), `lan-sync.js` (remote store), `lan-crypto.js` | ✅ synced — same three-step flow and 6-digit numeric code. The web now has two screens: a left-aligned landing hero (brand mark, "Your spending, on a bigger screen", numbered steps card, "Connect to my phone" CTA, read-only footnote) and a pairing dialog (what access is granted, exactly six code cells, Cancel/Connect). Phone's displayed URL/QR prefers Wi-Fi over mobile data and refreshes every 5 s. No new design tokens; the missing `--s1`..`--s7` spacing scale was added to `webapp/css/tokens.css` from `design/tokens.json`. |
| Widget picker (launcher shortcut + Settings → Widgets) | `lib/screens/menu_screen.dart`, `lib/screens/widget_picker_screen.dart`, `lib/widget_picker_bridge.dart`, `WidgetPickerBridge.kt` | — | web pending: Android-only OS entry point; the Settings row is Android-gated and web has no home-screen widgets |
| Shared scroll scaffold / over-scroll fix | `lib/widgets/app_screen.dart`, all four main screens, `lib/theme/top_bar_tokens.dart` | same Flutter files; standalone `webapp/` PWA uses native document scroll | Flutter web shares the Android fix. Web pending for the standalone PWA: it has no Flutter scroll view or floating nav/FAB, so there is no slack to remove there; no colours or tokens changed. |
| UI revamp pass 1 (press feedback, materials, motion): `PressScale` spring press on tappable cards, nav items and Add; instant 6% press highlight on rows (no ripple); blurred translucent nav capsule (`nav.blur` 20, fill 0.72, scrim stop 0.95) with one sliding selected pill; collapsing top bar turns into a blurred translucent material (no hairline); Home balance slides with the month swipe and reads "minus" to screen readers | `lib/widgets/press_scale.dart`, `app_card.dart`, `floating_bottom_bar.dart`, `collapsing_top_bar.dart`, `lib/theme/{app_theme,top_bar_tokens}.dart`, `lib/screens/home_screen.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose Android-only for the revamp; Flutter web shares the widgets. `design/tokens.css` regenerated, but the PWA reads its own `webapp/css/tokens.css`, so it is unchanged. |
| Page rhythm (16 between blocks, 24 above section titles) and keyboard rebuild isolation | the four tabs, `group_detail`, `split_bill`, `new_group`, `qr_cards`, `use_on_computer`, `widget_picker`, `lib/widgets/keyboard_builder.dart` | `webapp/` | web pending: the Flutter web build shares the screens; the standalone PWA keeps its own gaps |
| Menu / popup / chip / tab anatomy (fade-only open, 16/20/12/48 rows, hugging width, accent label + w600 selection, no pill/tick/pencil, consistent icons) | `lib/widgets/popup_menu.dart`, `history_filter_bar.dart`, `app_chip.dart`, `segmented_tabs.dart`, `settings_row.dart`, `form/choice_tile.dart`, `menu_icons.dart`, `photo_menu_button.dart` + History/Insights/Lent/Settings/Add/Add-loan/Accounts/Rules/SMS hosts | same Flutter files; standalone `webapp/` PWA keeps its own CSS chips/menus | web pending: this task was explicitly scoped to these menus and forbade token/CSS changes (`tokens.json`, `tokens.g.dart`, `tokens.css`, `AppSpacing`); Flutter web shares the Android widgets. Full findings in `docs/history/menu-audit.md`. |

The standalone PWA's default accent is now the Dhadda icon red (`#B8483C`), with white on-accent text. Once paired, `webapp/js/pairing.js` overrides `--accent` / `--on-accent` at runtime with whatever accent the phone sends in the LAN settings row, so the web always follows the phone's choice.

Latest UI changes (both platforms share the same Flutter files): Home's By
category card dropped its duplicated featured header for a proportional,
tappable pill segment bar with glow/dim highlight synced to row selection;
tapping the active category clears back to the overview. all four Android
home-screen widgets were redesigned with light/dark surfaces, 24dp corners,
grouped comma-formatted currency and zero dead space; each provider now has a
real `previewImage` drawable and `previewLayout` so HyperOS/MIUI and Android 12+
show widget thumbnails. Insights' pinned one-handed bar is opaque; Home's
Edit Home and Sync actions have more breathing room. one-handed mode
is off by default, pinned bars sit just above the bottom nav, the AI-ish
title/helper captions were removed from History, Insights and Lent, Settings was
restyled to Home's surface language, Home has a collapsible One-UI top reach
zone and uniform 20dp cards/badges, and Insights pins its period bar to the
viewport bottom in one-handed mode. Add/Income now uses an accent-bound pill
track, hero amount card, 3-column category grid, 4-column account tiles, a
consolidated details card, dashed/solid receipt card with cached 128px
thumbnails, and a sticky Save pill. Receipt downscaling runs on a background
isolate; thumbnails never decode full-resolution images in the form. Tokens
gained `cardLarge` (20) and were re-synced. Settings dropped its topic captions,
moved the Android-only Home-screen widgets row into Preferences, shows the theme
control without a label, gained Copper/Coffee/Euca accents (15 presets), renames
the backup card to Backup &amp; Import with Export beside the icon and Encrypted
export + Import below, and caches receipt usage / paints ahead for smoother
scrolling; the web uses the same Flutter screen. Tokens gained a `metrics`
block (nav, add, scrim, segmented, chip, list, search, menu, pill, form)
mirrored to CSS variables and generated Dart doubles; `AppCard` moved to a
20dp card-radius, `SegmentedTabs` to a full-width 44dp card track with a
selectedFill pill, and the new `AppChip` / `AppListRow` share those sizes.
Both platforms render these same Flutter widgets, so no separate web UI edit.
Phone chrome swapped the Material `NavigationBar` and Home-only Add pill for
one `FloatingBottomBar` on all four tabs: SVG tab glyphs from
`assets/icons/nav_*.svg`, a surface2 capsule with a selectedFill pill, and a
round accent Add button; wide layouts keep the NavigationRail untouched.
Tokens gained nav/add/scrim metrics and a `shadow` role; scroll and
one-handed bottom clearances were updated to match the overlaid bar.
The shared `CollapsingTopBar` gained an optional fading header slot but kept
all its metrics: History's bar now holds only Export CSV (dim when empty) and
the 40 dp avatar; Insights and Lent hold just the avatar. Sync and calendar
left the History bar (the picker is reserved for the search field). Home's
account row moved into the expanded bar above the month title; the old
profile row and bottom Edit Home button are gone. A 224 dp overflow menu
holds Edit home / Sync now / Scan messages (shared SMS helper) / Link to PC
(Settings below a hairline). The bank icon now opens the Accounts sheet: it
lists the real Ledger books (Personal, Business and custom ones, bank icon and
accent check on the active book) with an inline Add account field calling
`addLedger` — never Cash/Bank/Card/E-wallet; picking a book switches it via
`setCurrentLedger`, and Home's greeting reads "Good afternoon · Personal".
Home's account button now shows one of three theme-driven outline glyphs from
`lib/widgets/account_mode_icon.dart` (Personal, briefcase, stacked layers +
check) for the two built-in books; custom books keep their own icon. Both
Flutter platforms render the same widget from that file — no standalone
`webapp/` change needed.
All Accounts is now a real, persistent selection: the Home switcher gains a
permanent top row with the same stacked-layers glyph and check, the header
shows that glyph (a custom book shows its owner's icon), and Home, History,
Insights and Lent figures aggregate Personal, Business and every custom book
without duplicating records. The selection is a local prefs flag
(`all_accounts_v1`), not part of the Snapshot sync; both Flutter platforms
share these files, so no separate web edit.
Home's sections now use a uniform 24 dp gap and 12 dp title-to-card spacing:
Balance carries an expense-coloured " · Overspent" cue when short (none while
masked) and a plain 22 dp eye in the right gutter; Stats is one 14 dp-padded
card with 16 dp column insets; the By category bar is 6 dp with 3 dp gaps and
no glow, with 44 dp rows selected in `selectedFill`; Budgets share that compact
row; Recent uses the shared `AppListRow` in one card with an accent "See all".
New `homeSections` metrics were added and synced to CSS/Dart; both platforms
share these Flutter widgets, so no separate web UI edit.
History now puts `SegmentedTabs` 20 dp under the bar and the search field
12 dp under the tabs; the field is a 44 dp card-fill surface with a 14 dp
padding, 18 dp leading search icon and a 48 dp trailing "Jump to date" button
(the clear button joins it while typing). Filters are `AppChip`s, day groups
use 22/8 dp header spacing with tabular net amounts, and entries are shared
`AppListRow`s in one clipped card. The shared `EventBranchGroup` lost its tree
connectors for 32 dp hairline-separated rows under a 36 dp event tile;
Categories/Events keep their actions with accent "New" buttons. New `history`
and `eventGroup` metrics were synced to CSS/Dart; no separate web UI edit.
Insights' period tabs are now 20 dp under the bar, full-width with equal
12.5 sp segments (one-handed pinning keeps the new bottom offset and fiscal
caption); empty periods use a 168 dp minimum card with a centred EmptyState.
"Money on loan" is a section header with a 13 sp "Now" and one grouped card
of 16 dp-padded, hairline-separated rows; the other sections keep their
charts and interactions but use 24 dp gaps, type roles and the shared
`AppListRow` for largest expenses. New `insights` metrics synced to CSS/Dart.
Lent's summary is one grouped card of two identical 14 dp-padded rows: 40 dp
accent tiles, 13 sp captions over 22 sp/600 amounts, and fixed 104×34 dp
accent pills "Lent"/"Borrowed"; "To receive" uses the nav `nav_lent.svg`
handshake. Direction tabs (20 dp under the card) are followed by left-aligned
"Pending"/"Settled"/"All" `AppChip`s, both pinned in one-handed mode. Loan
cards keep their behaviour with 40 dp avatars, 4 dp track bars and 12 dp
gaps; the empty card is at least 200 dp with the same SVG handshake. `EmptyState`
gained an optional `iconWidget`, `pill.radius` was added, and new `lent` metrics
were synced to CSS/Dart.
New shared form primitives live in `lib/widgets/form/` (`FormScaffold`,
`AmountField`, `ChoiceTile`, `FormGroupCard`/`FormRow`, `PinnedSaveBar`) with
extended `form` metrics. They are not mounted on any screen yet, so there is
no visible web (or Android) screen change from this prompt; `AppCard.group`
gained an optional divider inset for the form rows. `ChoiceTile` gained
radius/padding/content/long-press overrides, `AmountField` kept the amount
formatter/focus behaviour, and `SegmentedTabs` gained a semantic
`selectedColor`.
The Add expense/income screen now uses `FormScaffold`, `SegmentedTabs`,
`AmountField`, `ChoiceTile` grids/tiles and `PinnedSaveBar` with the specified
12/16/24 dp rhythm; the category pills and four payment tiles are fixed-size
`ChoiceTile`s, and "Account" is now "Payment" in the UI only (no data-key
change). Details card, receipt, defaults, validation, rules and save behaviour
are unchanged; prompt 11 will restyle the details/receipt. Web shares the
same Flutter screen, so no separate web edit.
Part 2 restyles the Add details card as a `FormGroupCard` (split date/time
tap targets, a chevron event row without the underlined dropdown and a
borderless multi-line note) and the receipt card (56 dp top row with gallery
and camera icon buttons, 76 dp thumbnails with per-photo remove buttons).
`showEntryActions` now pushes the same `AddScreen` prefilled for edits, titled
"Edit expense"/"Edit income" with "Save changes"; Delete/Cancel were removed
from the form (Delete moves to prompt 12's details page). Receipt change
planning, category-rule snackbars, validation and save semantics are
unchanged; web uses the same Flutter code.
Tapping or long-pressing an entry in Recent, History (including event groups)
and Insights "Largest expenses" now opens a full-screen Expense/Income details
page (`lib/screens/entry_details_screen.dart`) instead of the form;
swipe-to-delete with Undo stays on the lists. The page has a 56 dp bar
(back / edit / overflow), a centred category-tinted hero and a read-only
`FormGroupCard`, then a receipt section with a 232 dp popup (Add / Replace /
Delete receipt), a 240 dp pager and 6 dp dots. The shared `AppPopupMenu` /
`AppPopupPanel` reuse the Home menu's surface, hairline, shadow and
reduced-motion entrance at a 232 dp width. The edit icon pushes the prompt 11
form and Delete closes the page before showing the existing Undo snackbar. New
`details` metrics were synced to CSS/Dart; both platforms use these Flutter
widgets, so no separate web UI edit.
The new-loan dialog is replaced by a full-screen `AddLoanScreen` built from
the prompt 9 primitives (`FormScaffold`, `SegmentedTabs`, `AmountField`,
`FormGroupCard`, `AppChip`, `PinnedSaveBar`). The Lent tab's Add button (using
the current Lent/Borrowed toggle) and both summary pills push it with the
right preset direction. It adds the tinted 40 dp name avatar, recent-people
chips, "Lent on"/"Borrowed on" and "Remind me" rows, the two-halves reminder
date/time and inline exact-alarm guidance, and a "Save loan" bar with the
existing "Need a name and a valid amount" validation as a caption above it.
Loan data, `parseAmount` validation and the other loan dialogs are unchanged.
`form.dividerWidth` was added and synced to CSS/Dart; web shares the Flutter
screen, so no separate web UI edit.
The Add/Edit form keeps its four Payment chips (Cash, Bank, Card, E-wallet)
but adds an "Account" row in the details card: it shows the active ledger,
and tapping it opens the account sheet in pick mode (check on the chosen book)
without switching the app's active ledger. New entries still default to — and
save — the active ledger; edits keep their own book. Payment tiles and the
entry details Payment row use `paymentIconForType` (`lib/widgets/payment_icon.
dart`): money/bank/card/wallet with a cash fallback, so the bank glyph stays on
the Home account button and account rows only. Every legacy payment-method
label now reads "Payment": Settings → "Payment methods" (formerly Accounts),
that screen's add/edit/merge/delete copy, the History filter chip and the
Insights "Other payments"/"Unknown payment" legend labels; ledger labels stay
"Account". Entry details shows both an Account row (bank icon, ledger name)
and a Payment row (method-specific icon). No tokens changed; both platforms
share these Flutter files, so no separate web edit.
Accounts are now fully usable: the Home button uses `switch_account_outlined`;
the sheet has a 36×4 handle, surface2 fill, 58 % black barrier, 20/600 title,
64 dp rows with 40 dp/12 dp-radius icon tiles, accent check and 54 dp-indent
hairlines. "Add account" opens a small sheet with a name field and an icon
grid; long-pressing an added account re-icons/renames or deletes it (delete
confirms and moves its entries, loans and budgets to Personal). `Ledger` gained
an icon and a per-book budget map, so every entry, loan and budget belongs to
one book; legacy category budgets migrate into Personal once under marker
`expense_ledger_accounts_migrated_v1`, alongside SQLite schema v5. Selecting
a book filters Home, History, Insights and Lent; Add expense/income and Add
loan default to it and expose an Account row. New `accountSheet` tokens were
synced to CSS/Dart; web shares these Flutter files.
Final QA (prompt 15) confirmed the shared `CollapsingTopBar` title/avatar
placement on History/Insights/Lent, Home's account row + `switch_account_outlined`
button + `home-more` menu, one `FloatingBottomBar` with four `nav_*.svg` glyphs
and `home-add` on every phone tab, and 24 dp end-of-list clearance (12 dp above
the bar in one-handed mode). Every card uses the 20 dp radius, including raw
`Card` widgets via `CardThemeData` and the Edit Home reorder rows;
`SegmentedTabs`, `AppChip`, the search field, list rows and `ChoiceTile` keep
their prompt 1-11 tokens. QA fixes moved the search field's 44 dp leading tap
target and the Add jiggle duration to tokens (`history.searchLeadingTap`,
`Motion.base`) and replaced Category Entries' material colours with expense /
income / text roles. `flutter analyze --no-fatal-infos` and `flutter test` pass
across a 360/412 dp, light/dark, two-accent, 1.15x text, one-handed,
hidden-balance and empty-app matrix; wide layouts keep the rail.
History now places a Spent / Income / Net summary bar 16 dp under the filter
pills and 12 dp above the first day group: one 20 dp card, 14 dp vertical
padding, three equal centred columns split by 1 px dividers, 13 sp muted labels
6 dp above 18 sp/700/−0.3 values, a 12 sp/600/85% currency symbol, and
expense/income colours with a real minus for negative Net. It sums exactly the
entries left after all filters and recomputes on every filter change, including
Account; with no matches all three read रू 0. New `history.summary*` metrics
were synced to CSS/Dart. Flutter web renders this same screen; the standalone
PWA's older History is still pending the pill-filter + summary-bar port.

## Intentional differences

- Android home-screen widgets are N/A on web.
- Android launcher app shortcuts (Add expense / Link to PC / Lent) are OS-level
  and N/A on web; they reuse the same Flutter screens, not separate web UI.
- Desktop uses a sidebar + top bar; phone uses a bottom tab bar + FAB.
- Sheets are centred modals on desktop, bottom sheets on phone.
- Avatar opens Settings; desktop also has an avatar in the topbar.
- Web camera/gallery receipt capture has no platform implementation (not verified).
- Mock-only features deliberately not ported: daily-allowance ring, budgets
  card, cash-flow card, saved views, Sync & Devices, restore sample data,
  PIN/PBKDF2 demo, device list. (Budgets/Events/Today/Rhythm/Forecast exist on
  Android as optional Home sections and are reached through Edit Home.)

## Sync procedure ("sync web")

1. Read "Last synced Android commit" above.
2. `git log --oneline <hash>..HEAD -- lib/theme lib/screens lib/widgets lib/main.dart lib/analytics.dart lib/insights.dart lib/home_layout.dart`
3. `git diff <hash>..HEAD -- <same paths>`
4. Apply every UI change to the matching web file (usually the same file).
5. If tokens changed, edit `design/tokens.json` and run
   `python3 scripts/sync_tokens.py --check` (and regenerate if needed).
6. Update this table and set "Last synced Android commit" to the new HEAD.
7. Run `flutter analyze --no-fatal-infos` and `flutter test`.
| Swipe-to-delete (`SwipeToDelete`, `swipe.*` tokens, Dart only) and swiped rows clipped to the card's inner rounded edge (`AppCard`, `AppCardSegment`) | `lib/widgets/{swipe_to_delete,app_card}.dart`, `lib/screens/{history,home}_screen.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widgets. `flutter_slidable` is no longer used by `lib/` (still in pubspec). |
| Icon hop on long press (`AppListRow.onLongPress`, `motion.press*` / `motion.hop*`) | `lib/widgets/app_list_row.dart`, `lib/screens/{history,home}_screen.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widget (touch only; no haptic). |
| Entry details hero amount centred with a full-size symbol (`AmountDigits`) | `lib/widgets/form/amount_field.dart`, `lib/screens/entry_details_screen.dart` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widget. |
| Money symbol at the digits' size and colour; `StatStrip` cells share one font size | `lib/widgets/{money_text,rolling_amount,stat_strip}.dart` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme (2026-12-11). Flutter web shares the widgets. |
| Tab header polish: at rest the large title (38sp; Home's month 28sp) stands low in the bar with the actions on its line (on Home beside the greeting above) and all of it glides up into the bar over 80dp on all four tabs, both sides on the 20dp edge, as in 1.16.0, Home's three dots turn into the avatar when scrolled (2026-12-31, replaces 1.17.0's one-row headers), 36dp avatar, avatar falls back to the initial when the photo can't load | `lib/widgets/collapsing_top_bar.dart`, `lib/theme/top_bar_tokens.dart`, `lib/widgets/home_more_menu.dart`, `lib/widgets/profile_avatar.dart`, `lib/screens/home_screen.dart` | same Flutter files; standalone `webapp/` PWA | n/a for the standalone PWA: it has no collapsing tab bar and no profile avatar in its header. Flutter web shares the widgets. |
| Home more menu: QR cards in place of Sync now (sync = pull to refresh); History search field glyphs one 22dp size | `lib/widgets/home_more_menu.dart`, `lib/screens/home_screen.dart`, `lib/main.dart`, `lib/screens/history_screen.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | n/a for the standalone PWA: it has no Home more menu (its header keeps its own live-sync button) and its search box draws no token-sized glyphs. Flutter web shares the widgets. |
| Clear · N filter chip; Category menu follows Type | `lib/widgets/filter_clear_chip.dart`, `lib/widgets/history_filter_bar.dart`, `lib/screens/history_screen.dart`, `lib/screens/insights_screen.dart` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first for the PennyWise programme |
| Scrolled filter pills 8dp under the bar with an 8dp band below (`TopBarTokens.pinnedStripGap`) | `lib/theme/top_bar_tokens.dart`, `lib/screens/history_screen.dart`, `lib/screens/insights_screen.dart` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first (2026-12-18) |
| What's new centred card (270dp notice card since 1.14.0) with a per-release hero, once per version | `lib/widgets/whats_new_sheet.dart`, `lib/widgets/whats_new_hero.dart`, `lib/whats_new.dart` | same Flutter files; standalone `webapp/` PWA | web pending: needs the same title, hero, rows and Got it, shown once per version read from the host; glass card (2027-01-01): blur 20, fill 0.72 dark / 0.85 light, scrim 0.3 (tokens `notice.*`) |
| History pinned totals card morphs to the day in view (`StatStrip.leading`/`morph`, `MorphingStatStrip`, `FlipText`, `motion.morphDuration`/`flipDuration`/`dayTotalFade`) | `lib/widgets/stat_strip.dart`, `lib/screens/history_screen.dart`, `lib/app_dates.dart`, `design/tokens.json` | same Flutter files; standalone `webapp/` PWA | web pending: owner chose mobile-first (2026-12-18). Flutter web shares the widgets. |
