# Project context — Dhadda (code-verified, 2026-11-29)

This is the master context for the repository. It describes what is **true in
the code today**. If a statement and the code disagree, the code wins. Anything
not verified is marked `UNVERIFIED:`. The older large context file is kept at
`archive/legacy-docs/PROJECT_CONTEXT_2026-09.md` for history only.

## 1. Purpose and principles

- Dhadda is a minimal, privacy-focused, single-user expense tracker. It is
  meant to feel professional and calm (an "Apple-level" standard) without
  growing into a finance suite.
- The **phone is the host and source of truth**. There is no cloud account, no
  login server and no background service that uploads data.
- Offline-first: every feature works without a network. Sync is an explicit,
  user-controlled addition over the user's own LAN.
- Data is local: Drift/SQLite for records plus a settings blob in
  SharedPreferences. Exports are explicit; backups are rolling and local.
- Keep the app small. Do not add features that were not requested. Android
  leads; the web follows (see `docs/DESIGN_SYSTEM.md`).

## 2. Tech stack

| Area | What is used | Where |
|---|---|---|
| UI | Flutter, Dart 3, Material 3 | `lib/`, theme in `lib/theme/` |
| State | one `ExpenseStore extends ChangeNotifier` + short-lived notifiers | `lib/store.dart`, `lib/main.dart` |
| Persistence | Drift/SQLite (schema **v17**) on Android/desktop; SharedPreferences JSON fallback on web/tests | `lib/data/app_db.dart`, `drift_domain_store.dart`, `prefs_domain_store.dart` |
| Native Android | Kotlin: widgets, LAN foreground service, mDNS, SMS, brightness, shortcuts | `android/app/src/main/kotlin/com/dhadda/expense/` |
| Web UI | plain JS/CSS PWA, hash router, vendored crypto + QR | `webapp/` |
| Servers | phone-hosted LAN server (live); Cloudflare Worker (shelved) | `lib/sync/lan_server.dart`, `archive/cloudflare-sync/` |
| Sync | record-level v2 merge, link/relay, direct WiFi, LAN pairing | `lib/sync/` |
| Charts / QR / PDF | own painters, `qr_flutter`, `flutter_zxing`, `pdf` | `pubspec.yaml` |
| Security | PIN with PBKDF2-HMAC-SHA256, biometric, encrypted backup (Argon2id + XChaCha20-Poly1305) | `lib/security.dart`, `lib/sync/backup_crypto.dart` |
| Version | `1.21.0+27` | `pubspec.yaml`, `lib/version.dart` |

## 3. Architecture in one paragraph

`main.dart` creates one `ExpenseStore`, applies the theme and PIN gate, and hosts
four tabs in an `IndexedStack`. Screens read/write the store; the store writes
through a `DomainStore` interface (SQLite on the phone, SharedPreferences
elsewhere) and keeps sync revisions/tombstones. Analytics and Insights are
computed from the store into plain data objects. Native Android features are
reached through MethodChannels. Full detail: `docs/ARCHITECTURE.md`.

## 4. Data model and database schema

Source of truth: `lib/models.dart`, `lib/data/app_db.dart` (generated
`app_db.g.dart`), `lib/data/drift_domain_store.dart`.

### The two concepts that must never be mixed

| Concept | Code | UI word | Rules |
|---|---|---|---|
| Whose books an entry belongs to | `Ledger`, `Txn.ledgerId`, `Loan.ledgerId` | **Account** | Built-ins `ledger_personal` (default) and `ledger_business`; custom books get UUIDs. `AccountSelection.all` (`ledgerId == null`) is a view across all books, never a stored ledger. Budgets are per book. |
| How an entry was paid | legacy class `Account`, `Txn.mode` (`cash|bank|card|ewallet`), `Txn.accountId` | **Payment** | Defaults `acct_cash`, `acct_bank`, `acct_card`, `acct_ewallet`. No balance lives here. Payment tiles set both `mode` and `accountId`. Method names in code are legacy and deliberately not renamed. |

Every entry has **both** fields. Home/History/Insights/Ledger filter by the
active book; "All accounts" aggregates each record once. Reports by Account and
by Payment are separate.

### Tables (schema v17)

`accounts`, `ledgers`, `receipts`, `categories`, `transactions`, `projects`,
`loans`, `loan_topups`, `loan_repayments`, `groups`, `group_members`,
`group_expenses`, `group_expense_shares`, `group_settlements`, `qr_cards`, `bills`,
`goals`, `goal_moves`, `captures`,
`tombstones` (composite key `type` + `recordId`). Money is stored as REAL.
`transactions` is indexed by date, category, project, account and ledger.

Groups, QR cards, receipts and captures are phone-local: no `rev`/`revBy`, no sync.
Group data never changes Home/History/Insights totals.

Group types (name, icon or emoji, colour, order) are the setting
`group_kinds_v1`, written only once changed; backups carry them as
`groupKinds`. A group stores a type id; a deleted one draws as Other.

### Migrations (all idempotent and resumable)

- **v1→2:** sync revisions on categories/transactions/projects/loans/topups/
  repayments; `tombstones`; date/category/project indexes.
- **v2→3:** `accounts`, `receipts`, `transactions.accountId`; seed four payment
  methods; backfill `account_id` from `mode` without rewriting `mode`.
- **v3→4:** `ledgers`, `ledgerId` on transactions and loans; seed Personal and
  Business; backfill blank ids to Personal.
- **v4→5:** `ledgers.icon`, `ledgers.budgets`.
- **v5→6:** `ledgers.iconType`, `ledgers.iconValue`; backfill built-ins.
- **v6→7:** nullable `transactions.merchant`.
- **v7→8:** `categories.type` (old rows = expense).
- **v8→9:** five split-bill group tables.
- **v9→10:** `qr_cards`.
- **v10→11:** `group_expenses.categoryId`, `group_expense_shares.weight`,
  `group_settlements.note` (all defaulted). The "You" member row is stored as
  `member_you@<groupId>` because `group_members.id` is unique table-wide.
- **v11→12:** `groups.kind` (`trip`, `home`, `couple`, `other`; defaulted
  to '').
- **v12→13:** nullable `loans.splitOf` (guarded `_ensureColumns`): the id of the
  transaction a loan was split from. Old rows and peers without the field read null;
  it travels in snapshots/backups (`Loan.toJson`, written only when set), sync v2
  loan records and the LAN/web payload.
- **v13→14:** `bills`; nullable `transactions.billId` / `billDue`.
- **v14→15:** bill columns `note`, `every`, `endDate`, `endCount`;
  `ledgers.monthlyLimit`; tables `goals` and `goal_moves`. All additive, defaulted or
  nullable. A development database made before release may still hold the dropped bill
  columns `varies`, `kind`, `details`, `pay_app`; they have defaults and are ignored.
- **v15→16:** bill columns `iconType`, `iconValue` (default ''), added only where the
  `bills` table does not have them yet.
- **v16→17:** `captures`, created only when missing.

Extra Dart-side migrations in `lib/store.dart` move legacy SharedPreferences
data into SQLite and seed/update account and icon fields. Snapshot format is
**v2** (`kSnapshotVersion = 2`); older backup files are still readable.

### Settings storage

All settings live in the `expense_meta_v1` JSON blob: theme, accent, currency,
user name/avatar fields, hide balance, calendar system,
category rules, Home/Insights layout, payment/ledger selection, SMS mode and
senders, `smsAutoSince`, `ownAccounts`, `notOwnAccounts`, and LAN link fields. Other keys include `expense_pin_hash_v1`,
`expense_biometric_v1`, `expense_pin_fails_v1`, `expense_sms_ids_v1`,
`expense_lan_trusted_v1`, `expense_merchants_v1`, `expense_last_payment_v1` (last payment method per type, this
phone only, never in a backup or sync), `expense_backups_v1` (max 5),
and cloud-prefix keys from the shelved feature. First-run state lives in the same
blob, per device and never in snapshots: `onboarded` (bool) and
`lastSeenVersion` (the app version whose "What's new" was last shown). On load an
install that already holds entries is marked onboarded silently, so only a new
install sees Welcome (`ExpenseStore.needsWelcome`); in widget tests the gate
treats the store as onboarded unless `ExpenseStore.firstRunInTests` is set. Exact key lists are in
`lib/store.dart`, `lib/security.dart` and `lib/data/prefs_domain_store.dart`.

## 5. Features by screen

- **Appearance** (`lib/screens/appearance_screen.dart`, from Settings): theme
  (`look`), Light / Auto / Dark, Pure black (`pureBlack`), accent, Match
  wallpaper and font (`font`). All are in the `expense_meta_v1` blob and in
  backups; an older backup leaves them as they are. `ExpenseStore.accentSeed` is
  null for "From theme". On the first start after the update a saved accent
  other than Ocean stays the owner's; Ocean, the old untouched default, cannot be
  told from a picked Ocean and becomes "From theme". Match wallpaper stays on
  until an accent is picked. The accent choices are on the page itself
  (`accent_picker.dart`); a colour of one's own uses `colour_picker.dart`.
- **Home** (`lib/screens/home_screen.dart`): AD/BS month pager, the balance card
  (`HeroCard`: hide eye, comparison, and Stats as a panel in it when the two
  stand together), By category, Budgets, Events, Recent,
  and eight small cards (Safe to spend, Today, Daily rhythm, Forecast, Coming
  up, Goals, To settle, Spending calendar). The last seven are optional and built by
  `lib/home_glance.dart` as `GlanceData`: null means nothing to show, and the
  section is left out. They are reckoned only when switched on, and cached in
  the screen by (store revision, day, month, look). Any of the eight can share
  one place, the `CardStack`: `HomeSectionSetting.stacked`, saved with the
  layout; `normalizeHomeLayout` keeps them together and Edit home moves them as
  one row (`homeRows`). `showStackSheet` edits it. The older all-or-nothing
  switch (`home_stack_v1`) is read once on load. Safe to spend shows in the
  stack only with a plan. Forecast and Insights share `projectSpend` (`lib/analytics.dart`): bills
  count once each, paid or due, and only the rest carries on at its pace.
  Spending calendar (`HomeSection.calendar`, `widgets/home_calendar.dart`) is
  not the Insights one (`widgets/spending_calendar.dart`). `MonthDots`
  (`lib/month_dots.dart`) works it out in one pass: whole Sunday weeks, this
  week to today against last week to the same weekday (a past month: its
  biggest week), days shaded against the 90th percentile of the last 92 days.
  Entries dated ahead do not count until their day, except in the months'
  totals, which match Home's Spent. A tap shows the month before beside the
  shown one in the same card, sized by the same `top`; a day picked in either
  stays in the words until picked again or Home is left.
  Events uses the same `EventThreadCard`
  as History, with no long-press menu; cards start
  collapsed and the screen owns their expansion state. Sections are
  reordered/hidden in Edit Home (`lib/home_layout.dart`). A new install starts with
  the balance, the money bar, Recent and By category only; a saved layout is kept. Header avatar →
  Settings; tray glyph → Account switcher (All Accounts is the custom
  `assets/icons/account_all.svg`); three dots, or the avatar they turn into when scrolled → Home menu (Edit Home,
  Plan, QR cards, Scan messages, Link to PC, Settings).
- **Taps that lead to another tab** go through `_lead` in `lib/main.dart`: it
  announces the carry to `TabCarry` (`lib/widgets/tab_carry.dart`), sets the
  filter and remembers the tab it came from, so Android Back returns there.
  Any other change of tab, and locking, forgets it.
- **Performance** (Dec 2026): all four tabs stay mounted in an
  `IndexedStack` (inside `TabCarry`). Only the open tab builds on the first frame; the others warm
  up one per frame once Home's entrance is over (`_warmNextTab`) and stay built. Nothing is laid out until
  Android has made the window (`RootShell.build`): both use one thread. The page widgets are cached
  in the shell, so a tab hop does not rebuild hidden tabs; each page watches the
  store itself and rebuilds on store changes. The app root is a
  `Selector` over the theme settings, so `MaterialApp` and the theme
  rebuild only when a theme setting changes. Keep per-build work
  O(entries) with no per-entry date/calendar setup: History builds its date
  window once per filter pass, `computeInsightData` caches day/month keys, and
  `AppTheme.build` is cached per (accent, brightness, theme, pure black, font). Benchmarks (10k synthetic
  entries, run on demand, not in the suite): `flutter test
  test_perf/ui_bench_test.dart` (whole app), `screen_bench_test.dart` (per
  tab), `fn_bench_test.dart` (per function).
  **Renderer per device** (`lib/renderer_policy.dart`, Android
  `RendererPolicy.kt`, channel `expense/renderer`; policy version 2): every
  install starts on Impeller. The app times the raster thread only for frames
  of a moving vertical list or an animating route, and adds them across
  launches to a 0.5 ms histogram plus a count of separate gestures (prefs
  `hist`, `gestures`). With at least 600 such frames from 3 gestures the p75 is
  compared with the display's frame period (`display.refreshRate`): over 1.2x
  it saves Skia, under 1.0x it keeps Impeller for good, in between it keeps
  measuring up to 2,000 frames and then splits the band at 1.1x. From the next
  launch `MainActivity.onCreate` starts the engine with
  `--enable-impeller=false` for Skia. After one measured Skia stretch (same
  600/3 rule) it keeps Skia only if p75 is at most 0.8x Impeller's. A decision
  stores `sdk` (`Build.VERSION.SDK_INT`) and re-opens only when that changes
  (back to Impeller, counters reset), never on an app update, and never for
  the `.bench` package. Migration to `policy_v` 2 is done in Dart
  (`planMigration`, unit-tested): Skia decided stays Skia; Impeller decided
  becomes undecided; undecided resets the counters; old keys stay readable.
  Two consecutive Skia launches that never reach Dart revert to Impeller at
  the next launch (one miss can be a swipe-away or a system kill, so it is
  forgiven); that path is native and independent. The other way round
  (Android 11+, also native): if the last run ended in a native crash on
  Impeller, the next launch saves Skia, once per Android version; a native
  crash on Skia goes back to Impeller the same way (`skia_crash_sdk`), so both
  ways together always end. A launcher
  `enable-impeller` extra (benchmarks) overrides the saved choice and skips
  measuring. If a future Flutter removes the Skia option the argument is
  ignored and the app
  runs on Impeller. Measured on a Redmi Note 13 (Adreno 610), blur kept:
  Impeller Vulkan 46-56 fps, Impeller GLES the same, Skia 91-110 fps;
  screenshots of all tabs match to sub-pixel text edges. HyperOS ignores
  `preferredDisplayModeId`, so the app does not try to lock 60 Hz.
  **Scroll symmetry:** Home, History, Insights and Ledger all use one
  `AppScreen` `CustomScrollView` (same physics, collapse curve, snap, fling,
  overscroll and collapsed title); `test/scroll_consistency_test.dart`
  enforces it. History's search row scrolls up under the bar once the title
  has collapsed (right after the title's 80dp) and hands its slot to a search
  icon that replaces Export CSV in the bar, frame by frame with the finger,
  snapping to either end; tapping the icon scrolls to the top and focuses
  search (accent icon while a query is active). The pills pin in a
  `PinnedHeaderSliver`, and the list is one `SliverList` item per day header, per plain entry (an
  `AppCardSegment` of the day's grouped card) and per event card. The filtered
  list and day groups are cached on `ExpenseStore.revision` and the filters.
  **Header and money bars** are shared on every tab (`TopBarAction`,
  `StatStrip`); see "Consistency" in `docs/DESIGN_SYSTEM.md`.
  **App size** (1.19.0, arm64 release): APK 30.2 MB = Dart `libapp.so`
  11.9 MB (with `--obfuscate --split-debug-info`), engine 11.7 MB, sqlite3
  1.7 MB, dex 1.5 MB, `flutter_zxing` 0.9 MB. Gzipped it is 14.7 MB, which is
  what the updater downloads. `android/build.gradle.kts` builds `flutter_zxing`
  for QR codes only: scanning another type needs its switch back on. The page's
  logo is the app icon (`lanAssetKey`), so the picture is packed once. Dart
  release builds tree-shake unreferenced files, so dead Dart files cost no
  bytes. Receipts decode via `_decodePhoto` (JPEG/PNG/WebP/GIF/BMP only;
  `img.decodeImage` pulls every format). Reminders keep
  `timezone/data/latest_all.dart` on purpose: the smaller sets drop legacy
  ids such as `Asia/Katmandu` that Android may report. A single-ABI build
  still packs other ABIs' plugin `.so` files (~4.8 MB); split-per-ABI or an
  App Bundle removes them.
  On-device scroll benchmark (real frames, profile mode):
  `flutter run --profile --android-project-arg bench=true -t integration_test/scroll_perf_test.dart -d <id>`
  prints `PERF app <tab> {fps, dropped, build_*, raster_*}` per tab;
  `integration_test/popup_perf_test.dart` does the same for What's new and a sheet. With
  `bench=true` profile builds install as `com.dhadda.expense.bench`, separate
  from .dev and production. Without it a profile build IS the owner's fast
  .dev test app (Dec 2026, owner's choice): same package, label, blue icon and
  debug signing as the debug build, compiled ahead of time, so it opens in
  ~1.5 s instead of ~7 s on the Redmi. Test builds for the phone:
  `flutter build apk --profile --target-platform android-arm64`, install
  `app-profile.apk`. Redmi Note 13 (120 Hz), 10k entries, Dec 2026: the frosted
  bars' backdrop blur is the GPU limit (no blur 79-92 fps; two separate blurs
  36-38 fps). Both blurs now share one `BackdropGroup` read: Home 37->46,
  History 36->51, Insights 38->52 fps, Ledger 59 (nav blur only). History
  rows read receipts from `ReceiptStore.entriesWithReceipts` (one disk scan,
  kept current by attach/remove/clear) instead of a disk check per row build.
  Keyboard-open A/B on the Add screen (release, same signing, same temporary
  package, cleared data, 5 runs each): this branch after the glyph-cache fix
  averaged 9.64% janky frames vs 10.71% on master, 56 frames per run. The
  remaining lag is pre-existing. Deferred, not scheduled:
  `resizeToAvoidBottomInset: false` with bottom scroll padding and
  ensure-visible for Merchant/Notes.
- **Icon consistency** (Dec 2026): one `resolveStoredIcon` resolver in
  `lib/models.dart` covers `kIconChoices`, `kAccountIconChoices`,
  `kCategoryIconPages` and legacy upgrade targets; `Category.iconData`,
  `Project.iconData`, `Ledger.iconData`, the sheet preview and the event card
  all use it before `renderIcon`, which draws it from Dhadda's own icon font
  (`DhaddaIcons`, made by `scripts/build_icon_font.py` from `design/icons`).
  Fallbacks are `category_outlined` and `calendar_month_outlined`. Category glyphs go through `CategoryIcon` (emoji-aware)
  on Home slices, filter menus, details, rules and the report; account filter
  rows use `AccountIcon`. Stored code points, emoji strings and colours are
  never rewritten. The event sheet hides Icons|Emoji (events have no emoji
  storage) and the Emoji tab keeps the current icon in the preview until a pick.
  `glyphColorOnTile` is memoised per (colour, tile, brightness) with a bounded
  128-entry map and one tile-luminance computation per call.
- **UI revamp** (Dec 2026, owner request, "refine current look", Android
  only): pass 1 covers Home plus shared press feedback, nav and top-bar
  materials (see `docs/DESIGN_SYSTEM.md`). History, Insights, Ledger, Add and
  Settings follow once pass 1 is approved. Restore point: git tag
  `restore/pre-ui-revamp` (`b105c6b`).
- **History** (`history_screen.dart`): search (note, merchant, category,
  payment, account), pill filters (date window or
  custom range, type, category, payment, event, account, sort), collapsing
  header, day groups, CSV export, category drill-down, entry details. Events
  use `lib/widgets/event_thread_card.dart` on both screens: a 64dp header
  (40dp / r12 tile in the event's own saved icon/colour, calendar + accent
  fallback) and 60dp entry rows with a 32dp tile, joined by a 2dp solid thread
  line in the gaps only. The header subtitle is the date span and count
  ("Nov 14 – 16 · 4 entries", `appDayRange`) and its right edge carries the
  event's spent total (income total for an income-only event) on the entry
  amount grid. A day is one card with its title and total as the first line; a day
  holding only events has no title of its own.
  The Spent · Income · Net card pins under the pills and morphs to
  [date | Spent | Income] for the day whose header has passed its bottom
  edge (`MorphingStatStrip` in `lib/widgets/stat_strip.dart`; that day's
  header hides its total; tap goes to the top). A "Clear · N" chip
  (`lib/widgets/filter_clear_chip.dart`) leads the pills on History and
  Insights when filters are off their defaults; the Category menu follows
  Type (`categoryMenuItems`).
  Day groups start expanded, the Events tab collapsed; Ledger opens
  Edit/Share/Delete with the event card's three dots or a long press, History by
  long-pressing its header (no visible button). Every
  anchored popup (`PopupMenuPlacement`) opens 8dp below its anchor, or above
  it when it would reach the floating nav bar, and is never clipped. Share opens
  the share card (`lib/report/`, see Shared reports). No inset panel, header
  band, divider or chevron remains.
  The old Categories/Events views were unreachable (`_view` was only ever
  `'entries'`) and were removed in Phase 6 together with the
  `category_entries_screen.dart` they alone could open.
- **Insights** (`insights_screen.dart`, `insight_data.dart`): pinned pill
  period tabs (Month / 3 months / 6 months / Year; Last month, Fiscal year,
  All time and Custom range in the Range pill; exactly one control is active,
  keys `month last3 last6 year` and `lastMonth fy all custom`; Year follows the
  app calendar, FY is 1 Shrawan to end of Asar in both) over pinned pill filters,
  20 selectable cards (incl. "Calendar" and "Top merchants", on by
  default; Monthly rhythm hides for 6+ month periods). Period changes glide:
  `_CardSlot` / `_Glide` in `insights_screen.dart`; the painters tween themselves
  (`widgets/{half_ring,cash_flow_chart,trend_chart,share_row}.dart`),
  Customize screen, masked PNG/A4 PDF share report. Cards added in an update
  join saved layouts with their default visibility (at the end; `calendar` goes
  right after `cashFlow`).
- **Where it went and How you pay** (2026-12-25 design): half ring with the largest
  category inside (a slice tap shows that category; layout of 2026-12-30), `ShareRow`s (How you pay: one `PartsBar` and rows), a change line against the
  comparison period (none while Compare is off, for All time, or when that period had no
  spending), and past six categories five rows plus "N more categories". The picked
  slice, the open fold and "Show all" reset when the period, filters or calendar change.
  `InsightData.paymentCounts` gives each method's entries. The web draws the same
  "Where it went" (`webapp/js/pages/insights.js`, `test/web/insights.test.mjs`).
- **Home chart choice:** "By category" draws a bar or that half ring
  (`ExpenseStore.homeRing`, meta `home_chart_v1` = `ring`/`bar`, synced as the setting
  `homeChart`). The ring is the default since 1.13.0; without `home_ring_v1` in the meta a saved
  `bar` is the old default, so it becomes the ring once. The phone's Edit home and the web's Edit home both change it.
- **Shared reports** (`lib/report/`, from 2027-01): an event, a group and Insights go out through one card
  (`share_report_sheet.dart`): a live preview, Image or PDF (and Text for events and groups), Save and Share. The month review goes through it too, as a picture.
  - `report_page.dart` is the one page they are made of; `event_report.dart`, `group_report.dart` and
    `insight_report.dart` only say what stands on it. The month review's picture uses its title and footer.
  - Always on white, in the user's look, font and accent, without the phone's text size. Event and group amounts are
    shown; Insights amounts are masked while amounts are hidden in the app.
  - `report_render.dart` lays pages out in a tree of its own, not in the page on screen. A picture is 3x (less when it
    would pass 8192 pixels) and lists 20 entries, then "and 12 more". A PDF has every entry; table headings repeat, a
    row is never cut, other sections stay whole. A4 at 288 dots an inch, 216 past eight pages.
  - `report_pdf.dart` writes the file itself (the `pdf` package is gone): one compressed picture a page, packed off the
    screen's thread. Pictures, because PDF fonts alone do not shape Devanagari; so its text cannot be selected.
  - Save opens Android's Save screen through the backup's channel (`saveOnDevice` in `sync/backup_save.dart`): no
    storage permission, and no copy stays behind. Where there is no such screen the file is shared.
  - A group's row reads paid, less share, plus paid back, equals balance, from the app's own `groupBalances`.
- **Spending calendar** (`InsightCard.calendar`, `widgets/spending_calendar.dart`,
  `calendarMonthCells` in `plan_math.dart`):
  - Shown only when the period lies in one month of the app calendar
    (`insightCalendarRange`: Month, Last month, a custom range inside one month).
    In BS mode every Insights month (Month, Last month, 3 and 6 months, comparisons,
    monthly bars) is a BS month, as on History. A period of
    whole months is compared with whole months in both modes (custom ranges, and the fiscal
    year in AD, compare the same number of days); a period's length excludes its end.
  - Hidden for Income, and when the month has no matching expense and no open bill.
  - Days sum expenses in whole paisa under the same pills (`insightPillsMatch`);
    bills follow account, category and payment (`insightPillsMatchBill`) and use
    `openBillDues`, so paused, paid, skipped and more than 60 days late have no dot.
  - Selected day: today if in the period, else the last day with spending, else the
    last day. The pick is screen state and resets when period, pills or calendar change.
  - Tapping the day's total calls `HistoryDayRequest.openSpendingDay`: that day, the
    same pills, Type Expense, newest first. History then reads every book for a named
    account (or for Insights' "All accounts"), so its total matches the cell.
  - Each day is a bar, as high as its share of the busiest day.
  - Not part of the shared report or "Choose sections".
- **Split with** (Entry details, expenses only): the row "Split with someone" opens the Split sheet
  (`widgets/split_sheet.dart`): people from Ledger loan names, group members or typed (`BillPeople` on `GroupPeopleCard`),
  and the group forms' `GroupSplit` (equally, by amount, percent or shares; the odd paisa is yours). Saving calls
  `ExpenseStore.splitTransaction`: one lent-out loan per person
  (transaction date, note "Split · <note or category>", same ledger, `splitOf`). Taking everyone off undoes the split.
  **Money rule ("full amount"):** the transaction keeps the full amount paid; Spent,
  Insights, budgets and widgets do not change; the other people's parts are loans.
  Entry details shows a "Split with" section (Pending / Paid back, Your part; a row
  opens the loan in Ledger via `LoanAddRequest.current.openLoan`); Edit reopens the
  sheet, and removing a person with repayments asks first. Deleting the transaction asks
  whether to keep or delete its loans (`deleteWithUndo`); Undo restores both
  (`restoreSplitDeletion`). Web shows the list read-only.
- **Split a bill** (`quick_split_screen.dart`, Ledger > Groups > +): a new bill shared with anyone, no group made or needed.
  Paid by you: `ExpenseStore.addSplitBill` saves the expense (payment method last used, full amount) and splits it as above.
  Paid by someone else: one borrowed loan for your share (`addBorrow`), nothing in Spent; the other people's shares are
  between them and the payer and are not kept (owner, 2027-01-01). Saving shows Ledger > Loans.
- **Ledger** (`lent_screen.dart`; formerly "Lent"): Loans (pending/settled,
  lend/borrow, top-ups, repayments, reminders), Groups (split bills equally,
  by amounts, percent or share counts; a group has a type that picks its
  icon, and types can be added, edited, deleted and reordered like categories;
  new names can be tapped from other groups, creating one opens it, and
  a group with nothing recorded counts as active; group page = your balance with up to three people you settle with,
  each with Settle, and "All balances" (`group_balances_screen.dart`: totals, who pays whom (`simplifyDebts`:
  matched in member order, so a payment changes only its own transfer), everyone, "Record
  another payment"), then Expenses by month (tap for details with Edit/Delete) and a pinned Add expense; three dots:
  share, edit, delete with Undo; the person-plus button opens People (`widgets/group_people.dart`), where adding, renaming
  (`renameGroupMember`: shares and payments point at the id) and removing save at once, and someone with expenses or payments
  stays (`groupMemberInUse`); expenses carry a date and an optional category; payments (`widgets/group_settle_sheet.dart`)
  a date and note, plus "Show my QR" when you are being paid; one payer per expense),
  Events (project pots, shown with History's
  `EventThreadCard`: tap to expand, three dots for Edit/Share/Delete). Three dots → QR cards.
  The + button follows the selected segment. An open loan's Edit opens `AddLoanScreen(loan:)`: lent or borrowed,
  person, amount, date, account, note (`ExpenseStore.updateLoan`, synced like any loan change). Repayments, top-ups
  and the reminder stay. The amount can't go below what is already repaid; a split's loan stays lent, keeps one
  loan per person and can't exceed what the expense has left.
- **Group expense form** (`split_bill_screen.dart`): opens as paid by You, split equally between all. The choices of the
  split sheet are one value, `GroupSplit` (`lib/group_split.dart`: shares, problem, summary, label). By amount and by
  percent, a blank shares what is left equally and a typed 0 leaves the person out; the stored expense keeps the same
  fields as before (`splitMethod`, `shares`). Editing gives whoever was not part of it a 0, so a changed total never pulls
  them in. Opened from Ledger's + it asks for the group and starts on the one last used (`latestGroup`). Group money still
  never reaches Loans, History, Insights or Spent.
- **Shared form sheet** (`lib/widgets/form/form_sheet.dart` +
  `form_sections.dart`): the single bottom sheet used by New/Edit category,
  New/Edit event, Add account and payment methods, plus the Account & avatar
  footer. It has accent w600 Cancel text on the left with optional secondary
  text actions beside it (error-coloured Delete on edit, "Use default colour"
  for payment methods) and a filled accent pill ("Create"/"Save", 14dp/32dp
  padding) on the right, disabled until valid. Shared fields are 60dp with a
  14dp radius, surface-variant fill, a 12sp label above a 16sp value and an
  optional trailing chevron; the icon grid is 6 columns of 48dp cells (12 per
  page with dots, 18% light / 28% dark blended selection), colours are the
  app's 12 values in a 6x2 grid, and the live preview tile is 60dp/16dp.
  Batch 2 adds optional subtitle, amount (currency-prefixed), switch and
  side-by-side Date/Time sections plus generic picker rows backed by the shared
  popup menu; top-up and reminder write Date + Time into the existing
  `Topup.date` / `Loan.remindAt` timestamps. Category uses `Category.icon` /
  `Category.color` / `budget`, events use `Project.icon` / `Project.color`,
  payment methods use `Account.type` / `Account.color`; no new data fields are
  stored. Event sheets hide the Icons|Emoji switch entirely (events have no
  emoji storage); category and account sheets keep both, and the Emoji tab
  keeps the current icon in the preview until an emoji is picked.
- **Add / edit** (`add_screen.dart`), in this order: expense/income, amount,
  category grid (drag reorder), note, merchant with recents and suggestions (the
  "Add …" row is label-only, with no leading `+` icon), payment bar, date, time,
  account and event in one card, receipt photo; plus an auto-category suggestion.
  A new entry opens on the payment method last used for its type
  (`startingPayment` / `rememberPayment`, written after a new entry is saved by
  hand; edits, bill payments and captured messages never change it; a method that
  is gone falls back to the first). A method chosen by hand stays when the type
  is switched. Categories are one flat
  ordered list per type, paged in tens (two rows of five). One long-press-then-drag gesture layer
  sits above the pager, so a plain swipe still pages the grid; in edit mode the
  ✕ badge deletes and a tile tap opens the "Edit category" `FormSheet` (name,
  centred Icons|Emoji tabs, icon/emoji grid, colour swatches, Delete on the left
  and Save on the right; no Cancel). An emoji choice is stored per category in
  the settings blob and rendered on its tiles; the icon code point stays as a
  fallback. During a drag user scrolling is disabled, the dragged copy lives in
  a root overlay at 1.06 scale with an 8dp shadow and stays inside the screen,
  and cells are hit tested by nearest centre on the page currently shown. A
  hold on the outer two thirds of a side column for 400ms pages once and re-arms after 600ms; the growing page
  dot and a light haptic are the only cues — there is no edge glow. A hold at
  the end of a full last page opens one temporary page; empty pages go on exit.
  Drop animates the copy into its slot, then writes the order once.
  The amount takes the expense/income colour from zero. A selected category
  keeps its icon colour; the label and border take the accent. Receipts (Add,
  Edit, Entry details) share `receipt_preview.dart`: one heading with a right ⋯
  menu once something is attached, and a sideways strip of uncropped previews
  (300dp high, tap to zoom) that carry the shared `RemoveBadge`. Every delete
  goes through `widgets/delete.dart`, which captures what is about to go and
  offers `AppSnackBar.undo`; the store's `restore*` methods put back moved
  records too and give them a revision that outranks the tombstone. Receipt and
  QR image files are erased only when the prompt leaves without Undo. Erase
  all data, Clear receipts and forgetting a linked computer have no Undo. Seed
  categories draw through `categoryGlyph`: Gift, Bonus and a Salary that shows
  the display currency, without rewriting the stored code point. The receipt
  viewer, gallery and camera drop text focus so the keyboard stays down.
  Copy is minimal: plain name
  placeholders, one/two-word labels (Receipt, Note) and single-verb buttons (Create, Save, Done, Cancel); no examples,
  parenthetical hints or explanatory sentences. The shared creation sheet uses
  "Category name", "Event name" or "Account name"; the merchant field uses
  "Merchant" and an "Add “text”" row. The whole amount box (one 60dp line)
  is an opaque tap target: it focuses the offscreen field, and a tap after an
  IME Back-dismiss calls `TextInput.show` so the keyboard reopens.
- **Amounts and decimals** (`lib/format.dart`, `lib/money_math.dart`,
  `lib/calculator.dart`): amounts are stored as REAL/double and are never
  migrated or rewritten. Whole amounts show without decimals, others with exactly
  two, decided at the paisa (`money`, `moneyNumber`; CSV `plainMoney`). Typing:
  one dot, two decimals, commas are grouping only (`formatAmountInput`).
  Sums, loan settlement (`Loan.pending`/`settled`), group balances, splits
  (equal / percent / shares give leftover paisa to the payer first, then the
  list order; percent uses largest remainders) and budget comparisons work in
  whole paisa (`moneyCents`, `roundMoney`, `sumMoney`). Editing an entry
  prefills its exact value; saving it unchanged keeps the stored number even
  if it is off the paisa grid. The amount box on Add, Lend/Borrow, Settle up and
  Split bill also takes a sum (`250 + 120 × 2`); every reader of its text uses
  `readAmount`; only the answer is stored. `parseAmount` stays strict (SMS,
  import).
- **Keyboard performance:** the shell and tabs must not rebuild while the
  keyboard moves. `lib/widgets/keyboard_builder.dart` watches the view inset
  and rebuilds only when the value a widget selects changes. The tabs keep the
  full screen height under the resizing scaffold, and the nav capsule is not
  drawn once the keyboard covers it. On-phone timing:
  `integration_test/keyboard_perf_test.dart` (profile build).
  Form screens (`FormScaffold`): while the keyboard is up the Save pill is replaced by a
  done row (calculator keys + round check on an amount box, the check alone on other
  fields); the check applies a valid sum, drops the keyboard and never saves.
- **Settings** (`settings_screen.dart` → `menu_screen.dart`): avatar/name,
  Appearance (its own page), AD/BS calendar, Gestures, Edit Home, widget picker, currency,
  payment methods, category rules, Security, Data (Automatic tracking, Backup,
  Link to PC), About, Erase all. The page is built once, before it slides in: a
  live row listens for its own value (`Selector`, `ListenableBuilder`), never the
  page for the store, and Android is asked (`autoBackup.check`,
  `payApps.refreshStopped`) only when the slide is over
  (`test/settings_open_speed_test.dart`).
- **Security** (`security_screen.dart`): App lock (PIN lock, Fingerprint, Lock after,
  Change PIN) and Amounts (Hide amounts, Hide in widgets). Without a
  PIN, the rows that need one are not there. Choices live in `PinVault`:
  `expense_lock_after_v1` (seconds, 0 at first), `expense_widget_hide_v1` (on at first,
  read by `WidgetData.kt`).
- **Gestures** (`lib/gestures.dart`, `gestures_screen.dart`): the choices, each a notifier
  kept in SharedPreferences on this phone only, never in a backup or sync. Shake to hide
  (`expense_shake_hide_v1`, off), Face down (`expense_face_down_v1`, off), Hold the eye
  (`expense_peek_v1`, on), Hold + (`expense_hold_add_v1`, on) and its drops
  (`expense_hold_add_drops_v1`, one to four `QuickAdd` ids; never rename an id).
- **Hold the eye** (`hold_to_peek.dart`): `store.hideBalance` is what pages read and is false
  while the eye is held; `store.hidesAmounts` is the saved choice. Whatever outlives the
  screen (notifications, reminders, the saved file) reads `hidesAmounts`. Leaving the app
  ends the peek, so the list of recent apps never shows amounts.
- **Hold +** (`hold_to_add.dart`, `theme/drop_route.dart`, `_openDrop` in `main.dart`): drops
  over the page in an `OverlayPortal`, not a route: a pushed route would cancel the finger.
  Pages open out of the drop; sheets, Search and Scan messages open as usual.
- **Lock after** (`main.dart`): 0 locks on leaving, as before. Otherwise the time of
  leaving is kept and the clock is read on `inactive`, before the page is drawn again;
  a timer locks an app that keeps running. A closed app always opens locked.
- **Shake and face down** (`lib/phone_motion.dart`, `MotionBridge.kt`, `MotionDetectors.kt`):
  the sensor runs only while an unlocked Dhadda is in front and a switch is on. A shake is
  half a second in which two readings of three are above 13 m/s² without gravity; it counts
  once until the phone has rested 0.8 s. Face down must come from another position and lie
  flat and still for 0.8 s. The detectors have no Android in them, so they can be tried on
  made-up readings.
- **Calendar** (`widgets/calendar_dialog.dart`, through `showAppDatePicker` and
  `showRangePickerDialog`): one dialog for a day and a range, AD or BS. Its switch changes
  that dialog only, not the calendar chosen in Settings. Home's month list is the exception:
  a month picked there (or OK) also sets the app's calendar, so months can be compared in
  both; Cancel changes nothing. The owner may drop the switch for the global version.
- **About** (`about_screen.dart`, the version row): Check for updates, Check
  automatically, What's new, the developer, Email, Report a problem. `lib/contact.dart`
  and `ContactBridge.kt` open the mail app; the report holds the app version, Android
  version and phone model, nothing else. Without a mail app the address is copied. Copies
  without an updater have no update rows.
- **Backup** (`backup_screen.dart`, from Settings > Data): export, encrypted
  export, Include receipts, Auto backup and its folder, both imports and the
  receipts' storage. A failed auto backup also shows on the Settings row.
- **Other routes:** payment methods (`accounts_screen.dart`), auto-category
  rules, Edit Home/Insights, entry details, category entries, add loan, new
  group, split bill, group detail, QR cards (+ editor/viewer), sync, Use on
  computer, widget picker, lock gate, SQLite recovery screen.
- **Placeholders / dead code:** "Share" and "Split expense" in entry details
  only show "Coming soon"; `lib/screens/web_access_screen.dart` is unreachable
  because cloud sync is disabled. Do not treat these as finished features.

### Planning (2026-12, 1.10.0)

- **Plan** page (Home menu second item; "See all" on Home's Budgets): Budgets, Bills and
  Goals. It shows one account, chosen with its own header button (no "All accounts");
  changing it never changes Home's. It opens on Home's account, or under All accounts on
  the last one used in Plan (preference `plan_account`, phone only), else Personal.
- **Budgets:** a limit card, the budgeted categories, "Add budget" and "Other spending,
  not budgeted". The budget and monthly limit sheets (`widgets/budget_sheet.dart`) have
  one amount, "spent this month · last month" and a trash with Undo; budget rows also
  swipe to remove. `setBudget(id, amount, ledgerId:)` and `setMonthlyLimit` work on any
  account without selecting it. "Add budget" and the bill sheet share one category picker.
- **Monthly limit** (`Ledger.monthlyLimit`, 0 = none; per account, Personal too; synced
  and backed up with the account).
- **Safe to spend** (`computeSafeToSpend`, `lib/plan_math.dart`; Home section
  `safeToSpend`, after Stats, current month only):
  - with a limit: the plan is the limit; all of the account's spending counts, and every
    unpaid bill due this period is reserved.
  - without one: the plan is the sum of category budgets; spending, today's spending and
    reserved bills count only categories that have a budget.
  Under All accounts each account is worked out by its own rule and the results added;
  accounts with no plan are left out.
- **Today** (Home's small card, `HomeGlance.today`): the figure, ring and list are everything spent
  today, the same as History's day. The plan only decides what the ring says: "left" or "over" when
  all of it counts to the plan, "left in plan" or "over plan" when some does not (a bill, or a
  category without a budget).
- **Bills** (`bills` table, synced; expenses carry `billId` / `billDue`): a "Left to pay"
  card, then "To pay" (unpaid and due by the end of the period, late ones up to 60 days
  first; each with a Pay pill), Upcoming (every other live bill's next due, no pill),
  "Paid in <month>" and "Finished" (both collapsed). Paid state is derived from entries.
  Long press: edit, pay a different amount (opens Add prefilled), skip, delete. With no
  bills, up to three recurring spends offer "Add as bill". The due day keeps its calendar
  (`bs` or `ad`) until it is changed.
- **Bill fields** beyond name, amount, category, account, payment, repeat, calendar and
  reminder: `note`, `every` (every N weeks or months), `endDate` or `endCount` (skipped
  cycles count). The sheet keeps account, reminder time, end and note under "More options".
- **Bill icon:** `iconType` (`icon` / `emoji`) and `iconValue` (a `kBillIconKeys` key or
  one emoji, never a code point); both '' means the category's icon. The tint is always
  the category's colour. Picked from the tile beside Name ("Choose icon"), synced and
  backed up with the bill. It shows wherever the bill itself is shown; transaction
  entries and history keep their own marks.
- **Bill page** (`screens/bill_screen.dart`): amount and due day, Pay, Skip this time,
  facts, and history (paid and skipped cycles; swipe to undo).
- **Paying** (`widgets/bill_pay_sheets.dart`): the Pay sheet (amount, date, payment
  method) records one expense, with Undo. A different amount becomes the bill's amount
  (`payBill`), so the next Pay starts from what was paid last; Undo restores it. "Pay a
  different amount" goes through Add and leaves the bill's amount alone. Dhadda opens no
  payment app.
- **Goals** (`goals` and `goal_moves` tables): name, icon or emoji, colour, target,
  optional target date, account. Saved is the sum of moves (negative = take out), never
  below 0; taking out more than is saved is refused. A month's share is what is left
  divided by the calendar months to the date (app calendar, at least 1), rounded up to
  the paisa. Moves are never expenses or income. `archived` is stored; no screen sets it.
- A tapped bill reminder opens Plan > Bills on that bill. A payment method cannot be
  deleted while a bill still to come uses it; finished one-off bills do not count.
- **Period review** (`lib/review_math.dart`, `widgets/review_sections.dart`,
  `screens/review_screen.dart`): one finished month of one account (or all), in the app
  calendar. Spent, Income and Kept come from `computeInsightData`, compared with the whole
  month before. "Against plan" uses today's limit and budgets (past plans are not stored).
  Bills counts the month's due dates from the day each bill was added: the paid ones, and
  unpaid ones that are live and not skipped; late means paid after the due day. Goals lists those with a move in the month. A section with nothing to say is left out.
  Ways in: a Home card on the first seven days of a month (its × puts it away for that month;
  `review_dismissed_v1`, phone only), a row in Insights' summary card while the period is
  Last month, and an optional 9:00 reminder on the 1st (Settings > Home > Monthly review,
  `review_notify_v1`, off by default; only the next one is scheduled, renewed whenever
  reminders are refreshed; no amounts in it). Share sends the same cards as a light PNG,
  masked when amounts are hidden. A review that opened over another page (a reminder) has
  no link from its biggest day to History.

### Bank SMS (2026-12, 1.11.0)

- **Reader** (`lib/sync/sms_parse.dart`, `readSms`): one message in, either a candidate (amount,
  direction, kind, merchant, note, reference, charge, other account, whether it is clear) or the
  reason it is left out. A bank message it cannot place is unclear, never dropped.
- **Known banks** (`lib/sync/sms_banks.dart`): a table of exact narrations per bank, tried first.
  Only Siddhartha Bank so far, from real messages. In it `NABIL BANK LTD -LAW` is eSewa paying
  the owner's bank and `ESEW-` is eSewa.
- **Categories** (`lib/sync/category_guess.dart`): rules, then what past entries with the same
  merchant or words got, then a category's own name, then word lists; else Other. On the phone,
  nothing sent anywhere. The Add screen still uses rules only. Payment apps (`_goBetweens`: eSewa, Khalti...)
  and the word "utility", which Dhadda writes itself, teach nothing.
- **Speed:** messages are read on the main isolate in 6 ms slices and kept in memory, so a second
  scan reads only new ones. Debug builds print the times.
- **Sorting** (`lib/sync/capture_sort.dart`, `sortCaptures`): Ready, Check first, Moved and Left
  out. Two sides of a move are paired; repeats are found by text, by reference, and by amount
  and time against entries.
- **`captures`** holds what was done with each message (`added`, `moved`, `skipped`, `held`) as
  hashes, never its text. It is in backups (`captures`, only when there are some) and left out
  of LAN and link sync. A record outlives an entry deleted by hand, so it does not come back.
- **Saving:** `ExpenseStore.saveCaptured` and `undoCaptured` write entries and records in one
  database transaction. Undo leaves the records `held`, so the messages wait for review again.
- **Review sheet** (`lib/widgets/sms_review_sheet.dart`): opened by `scanSmsNow`. One question
  at a time, then Check first, Ready, and a folded card (Moved, Left out). Add saves the ticked
  rows and remembers the others; Cancel saves only "Is this account yours?" answers.
- **Left out by the owner:** `skipped` records are read again and come back in
  `CaptureSorted.skipped`: tickable under "Left out", never paired, counted or added by Auto.
- **Asking** (`askForSms`, `lib/widgets/sms_consent_sheet.dart`): the one way to
  `ensurePermission`. A sheet explains first; only Continue reaches Android's question. Used by
  a scan and by switching Auto on; no sheet once access is given.
- **Privacy page** (`lib/screens/privacy_screen.dart`, `kPrivacySections`): the same words as
  `PRIVACY.md`, held together by a test.
- **Erase all** also deletes `dhadda.pre-*.sqlite`, `dhadda.corrupt-*.sqlite`, `avatar_*.png`
  and the share and picker files in the Android cache (`deleteOwnerFiles`,
  `lib/data/db_recovery_io.dart`), after compacting the database. A new place the app writes to
  must be added there.
- **Data safety** (`docs/PERSISTENCE.md` 7C and 8): a save that fails changes nothing and is told
  (`ExpenseStore.saveFailures`); the database is copied before each schema upgrade; the page for a
  database that will not open restores such a copy or a backup file. Mutators return `false` (or an
  empty id) when nothing was saved: check it before closing a form or saying "deleted".
- **Failures:** `SmsReader.readInbox` throws `SmsReadFailed` (a null channel answer and a null
  cursor included). A scan says so with "Try again"; Auto stays quiet and retries at the next
  open. Auto does nothing without the permission; Settings asks for it and shows "Needs
  permission".
- **Auto** (`runAutoCapture`): adds only messages from after `smsAutoSince` whose sender is in
  `kTrustedSmsBanks` (Siddhartha Bank); it counts the rest as waiting (`smsToCheck`, not saved).
- The native side reads up to 3000 messages, never older than 90 days, off the UI thread.
  `readAt` reads the few within a second of one time, however old.
- **"Not sure"** (1.13.0): `CaptureSorter` answers are `bool?`; null puts the row in `skipped`, and
  finishing the sheet saves it so.
- **From SMS on an entry** (`lib/widgets/sms_origin_section.dart`): `SmsReader.original` finds the
  message again by the record's time and id; its text is never stored. "Moved between my accounts" is
  `ExpenseStore.moveCaptured` / `undoMove`: the entry goes, its records become `moved`.

### Payment app notifications (2027-01, from 1.18.0)

- **Android side:** `PaymentListener.kt` (the system binds it once access is given), `PaymentStore.kt` (preferences file
  `dhadda_payapps`: agreed, chosen apps, seen names, at most 300 waiting notices for 90 days) and
  `PaymentAppsBridge.kt` (channel `expense/payapps`). The package is checked first: of an app that is not switched on only
  the name is noted. Skipped: group summaries, ongoing ones unless from a known payment app, text without a digit.
  The same words again within 10 seconds are one payment. From a list (`EXTRA_TEXT_LINES`) each line
  that was not there last time is kept, and the notification's own text only if no line has the same numbers. Only
  fingerprints of a list's lines are remembered. Nothing is logged.
- **One unreadable message never stops a scan** (`_safely` in `sms_scan.dart`). Such a notice stays on the phone.
- **Known payment apps** are in `PaymentStore.KNOWN` and, the same list, in the manifest's `<queries>`; a test compares
  them. `QUERY_ALL_PACKAGES` is never used.
- **"Add another app"** lists `payApps.every`: what the phone answers to `installed` (apps with a launcher icon, seen through
  an intent in `<queries>`) with the known, seen and chosen ones. Icons are asked for row by row (`icon`). Switching an app
  on also reads what it still shows (`PaymentListener.readShowing`).
- **Reconnecting** is `requestRebind` only. Switching the component off and on is avoided: newer Android versions may take
  the access away. The phone sends `changed` when the listener connects or stops. On Xiaomi it only comes back after a
  swipe with Autostart on.
- Without the channel (web, tests) `payApps.available` is false, and only bank SMS is shown.
- **Reader** (`lib/sync/app_notice.dart`, `readNotice`): writes home money the way banks do, drops balances, and lets
  `readSms` do the rest, so codes, failures, offers and requests have one set of rules. Exact rules for eSewa and
  Google Wallet come first. A direction it is not sure of sets `SmsCandidate.askWay`; it never guesses.
- **A greeting** ("Dear Sita,") and eSewa's "Thank you. eSewa." are taken off before reading; real eSewa messages have both.
- **"Your bank" in a wallet's message** is own money only when money was sent on to it or loaded from it. "Paid to X
  from your HDFC Bank" is spending.
- **Sorting:** the same `sortCaptures`. `SmsCandidate.source` is the app's name (empty for SMS). SMS go first, so of a
  payment told twice the app's is asked about. An app payment's time is part of its text key, because eSewa's QR text
  is the same for every payment of a sum. App payments are never trusted, so Auto never adds one.
- **"Spent or received?"**: `CaptureSorter` takes a second map, `ways`. "Not sure" is saved as `skipped`.
- **On the phone's side** (`lib/sync/pay_apps.dart`, `payApps`): status, chosen apps, what waits. `captureOnOpen`
  runs on open and resume; Manual never reads the inbox. One-time codes, notices that are no payment and decided
  ones are dropped there; the rest after a review is finished, and once Undo is off offer (`payApps.held`).
- **Page** (`lib/screens/tracking_screen.dart`, sheets in `lib/widgets/pay_app_sheets.dart`).
- **Access still off** after Android's page: `showAccessBlockedSheet` explains "Allow restricted settings" (App info,
  then access) and goes on to Payment apps once access is given. `payApps.givingAccess` remembers that access was being
  given, because the app lock closes the page on the way out; then the sheet comes when the page is next opened. Not
  shown when access was taken away, or when the phone says `lockable: false`.
- **Tests:** a widget test that scans or erases must mock the channel (`noPayApps()` in
  `test/pay_apps_support.dart`), or it waits for an answer that never comes.

### Ask right away (2027-01, unreleased)

- **Switch** on Automatic tracking, off by default, phone only. `AskWorker.setOn` also enables `SmsReceiver`.
  PennyWise's notification was the model for the idea; no code of it is used (AGPL).
- **One writer:** `ExpenseStore` lives in memory and writes whole lists, so only one engine may have it loaded.
  `AskWorker.kt` takes JSON jobs (channel `expense/ask`) and gives them to the open app's engine, else starts one
  headless engine (`askWorkerMain`), which stops 35 seconds (longer than Undo's 30) after its last job. If the app opens meanwhile, it gets
  `--dhadda-wait` and `main` waits for `idle` before it reads anything. Never load a store in another engine.
- **Jobs** (`lib/sync/payment_ask.dart`): arrived, answer, newCategory, moved, skip, undo, describe. Each finds its
  payment again by record key and date, so running one twice does nothing more.
- **SMS:** `SmsReceiver` passes on no text. It waits for the message in the inbox, whose date is the payment's identity,
  and sends that date. **Apps:** `PaymentListener` sends the time of a notice it has kept.
- **What is saved unasked:** only what Auto would add on opening. The rest is saved when answered. No notification for a
  duplicate, an unclear message, a pair or an unknown direction: those wait in Check payments.
- **More** opens `AskActivity`: a see-through activity with an engine of its own (`lib/ask_sheet.dart`) and no store. It
  asks for the PIN first when the lock is on. Android 12 lets no receiver open a screen, so it opens from the
  notification directly.
- **Private:** the notification is `VISIBILITY_PRIVATE` with a public version that only says there was a payment. Android
  shows that one only where the phone is set to hide notification content on the lock screen; else the amount shows there,
  so never promise that it is hidden. Every button needs an unlocked phone; hidden amounts stay hidden.

### Updates in the app (2026-12, 1.14.0)

- **Which copies:** only APKs whose manifest asks for `REQUEST_INSTALL_PACKAGES`: a signed release APK, or
  `-P dhaddaUpdater=true`. A Play bundle, an unsigned (F-Droid) build, debug and profile builds and copies a
  store installed have no updater; `UpdateBridge.setup` then answers null and nothing asks GitHub.
- **Flow** (`lib/updates/`, global `appUpdates`): `UpdateController.start` once the app is open and unlocked,
  two seconds after the first frame; `check` at most every 15 minutes (`check(asked: true)`, from About, always), one request for the latest release's
  `update.json` (version, files, notes), written by `tool/update_manifest.dart`. It is a plain download on
  purpose: `api.github.com` answers 60 questions an hour per internet address, which many phones can share
  (1.14.0 and 1.15.0 still ask there). A check that fails is tried at the next opening. State is one `ValueListenable<UpdateState>`: none, available, downloading,
  ready, failed. Only the ring, the card and the dot listen to it; no screen rebuilds for progress.
- **Gzipped copy** (from 1.19.0): each per-phone APK is also published as `<apk>.gz`, listed as `packed` beside the
  APK in `update.json`; older versions ignore it. `.gz.part` is downloaded, checked, unpacked to the APK and checked
  again. Missing, damaged or no room to unpack: the plain APK is downloaded instead (`DownloadPlain`).
- **Download** (`update_download.dart`): its own isolate for network, disk and SHA-256. `.part` is resumed
  with a Range request; five failures in a row stop it. Progress is sent only when the percentage changes,
  at most four times a second. Kept in the app's cache; older files are cleared at the next opening.
- **Safety:** `update.json` names versions, sizes and SHA-256, never addresses: the app works out the link
  itself, always under Dhadda's own GitHub releases over https. The file must match size and SHA-256; then
  Android's package reader must see the same app id, a higher version code and the same signer
  (`UpdateBridge.kt`); then Android's installer asks the user and checks the signer itself.
- **Prompts:** the card comes up by itself only on the tabs, with nothing open and no keyboard. Closing it any
  way puts it off a day for that version. If something was open, it comes up on the way back to the tabs. Android's one-time "Allow from this source" is explained
  first; a tapped Install carries on for ten minutes, even if Android closed Dhadda meanwhile.
- Preferences (this phone only, not in backups): `update_check_v1`, `update_checked_at_v1`,
  `update_found_v1`, `update_later_v1`, `update_install_asked_v1`. Erase all data clears them.
- Trying it: `--dart-define=DHADDA_UPDATE_FEED=<url>` with `--android-project-arg dhaddaUpdater=true` on a
  profile build reads another host laid out like GitHub: `<host>/releases/latest/download/update.json` and
  `<host>/releases/download/v<version>/<file>`.

### Import statement (2026-12, 1.13.0)

- **Flow** (`lib/sync/statement_import.dart`): pick, read, then the SMS review sheet with another
  `ReviewSource`. The picker's copy is deleted after reading. No new package.
- **Readers** (`statement_xls.dart` BIFF8, `statement_csv.dart`, `statement_read.dart`): what a file is
  comes from its content. Kinds: eSewa `.xls`, Dhadda's CSV, any CSV with a date and debit and credit,
  or one amount with a sign or a type. 10 MB at most; over 100 KB it is read off the main isolate.
- **All or nothing:** an unreadable row refuses the file. An eSewa file with Channel and Dr/Cr both ALL
  must also have balances that follow from row to row. eSewa's layout comes from a public project;
  no real statement has been tried.
- **Same payment:** eSewa by Reference Code; a bank CSV by reference and day, else date, text and amount;
  Dhadda's CSV by time, type, amount and note. Equal rows in one file are numbered, so each counts.
  `CaptureSorted.already` is how many were dealt with before.
- **One file is one account:** its rows are never paired as two sides of a move (`sortCaptures(file:)`).
- **Banks by name:** a load that names only a bank (`SmsCandidate.otherBank`) is asked once per bank;
  `rememberBank` keeps the name in `ownAccounts` / `notOwnAccounts` beside the numbers.
- **Dates** that read both ways are asked (`StatementAskDate`). BS dates, PDF, `.xlsx` and
  password-protected files are refused.

### Motion foundation (2026-12)

Shared motion lives in `lib/theme/page_transition.dart` and
`lib/widgets/{pill_track,rolling_amount,meter_fill,saved_check}.dart`; the
numbers are in `design/tokens.json` `motion` (generated as
`DesignTokens.motion*`). Every segmented control and the nav bar use
`PillTrack`; every animated money figure uses `RollingAmount`; Home's
meters use `MeterFill`; Add shows the saved check (`checkedId` on the grids)
and fires `Haptics.confirm()`, deletes fire `Haptics.reject()` (platform
CONFIRM/REJECT on Android 11+ via `MainActivity.kt`, `expense/haptics`).
Home's stagger plays once per process. All of it honours "Remove animations".
Rules and numbers: `docs/DESIGN_SYSTEM.md`.

### First run, What's new, new-ledger Home (2026-12, Phase 2 release 1)

- **Welcome** (`lib/screens/welcome_screen.dart`): one page, shown by
  `RootShell` after the lock screen when `needsWelcome` (no `onboarded`, no
  entries). App mark, "Welcome to Dhadda", three offline/private/Link to PC
  rows, the shared currency chooser (`widgets/currency_picker.dart`, also used
  by Settings), AD/BS `SegmentedTabs`, a pinned "Start" (`PinnedSaveBar`) and a
  "Restore a backup" text button that opens the file picker and runs the same
  import as Settings' Backup & Import (`importBackupFile`,
  `widgets/backup_import.dart`: pick, ask the passphrase if encrypted, merge,
  say the result); a restore that brings entries in ends Welcome and shows Home.
- **No Sync page.** `lib/screens/sync_screen.dart` (phone-to-phone link, Direct
  WiFi, file backup, Local backups n/5) was removed on 2026-12-16, with Settings'
  "Sync" section and the "More ways to sync" row on Link to PC. The engine
  (`lib/sync/`, `LinkEngine`, `ExpenseStore` backup snapshots) and the LAN server
  are unchanged; only their UI is gone. Settings keeps Backup & Import.
- **Copy:** "Transaction" where the type does not matter (empty-state actions,
  launcher shortcut, widget, Entry details title and Delete); the type stays where
  it is known (Add title, groups, split bill).
- **What's new** (`lib/whats_new.dart`, `widgets/whats_new_sheet.dart`): a
  small card once, on the first launch where `lastSeenVersion` is older than
  the app version and the user is onboarded. Notes are one const map keyed by
  version (up to three rows); a version with no entry shows nothing and is
  just marked seen. Any dismissal writes `lastSeenVersion`; Start writes the
  current version so a new install never sees it. The card is the bottom bar's
  glass (`GlassSurface`), shared with Software update.
- **Home on a new ledger:** when the active ledger has no entries at all, Home
  shows the header, month, Balance and money bar, then one "No entries yet"
  `EmptyState` card; every section that would only show its own empty is
  skipped until the first entry.
- **Entry details Share** sends one plain line (`entryShareText`); "Split
  expense" is gone from that menu. Add uses `AppFilterChip` for the category
  suggestion and `AppSnackBar` for "Saved".
- Tests: `first_run_test.dart`, `home_first_use_test.dart`,
  `entry_share_test.dart`, `home_add_a11y_test.dart`.

### Select several entries (2026-12, 1.12.0)

- **History only:** hold selects, tap opens; while selecting a tap or hold toggles. The ids live
  in `HistorySelection` (`lib/history_selection.dart`), owned by `RootShell`, which swaps the tab
  bar and Add for `HistorySelectionBar` (`lib/screens/history_bulk_actions.dart`). Home's Recent
  rows still open details on a hold.
- An entry that filters, search or a sync take off the list is unselected. Back, Escape, close,
  another tab, the app lock and a finished action leave selecting. Selecting never re-runs the filter.
- **Store:** `changeEntries` / `undoEntryChange` (one of category, account, event),
  `deleteEntries` / `restoreEntries`, `addEntriesToGroup` / `undoGroupAdd`; results in
  `lib/entry_batch.dart`. Each is one `DomainStore.saveBatch` transaction and one notify, all or
  nothing. Undo skips an entry edited since.
- Category needs one type. Changing the account does not move an entry's split loans, as when
  editing one entry. Capture records stay after a delete, so a bank message does not come back.
- **Group:** a `GroupExpense` with id `entry-<entry id>`, paid by You, split equally, dated as the
  entry. The id keeps an entry in one group once; one with split loans is skipped. It is a copy:
  later edits to either side do not follow, and group money still enters no totals.

### History + Insights pass (2026-12, Phase 2 release 2)

Plan: `docs/history/PHASE2_HISTORY_INSIGHTS_PLAN.md`.

- **Hide amounts** (`store.hideBalance`, persisted per device): `moneyOrHidden(v, hidden)` in
  `lib/format.dart` is the one way to print a figure. Masked places: History strip
  (`StatStrip(masked:)`), rows, day totals; `EventThreadCard` (`AmountText(hidden:)`);
  Home By category, Today (text and screen-reader label), Forecast, Recent, Month total;
  Entry details hero (`MoneyText(hidden:)`), Split with rows and Your part; Ledger loan
  lines; Insights (already). Left visible on purpose: the plain-text Share of an entry, the
  Split sheet's own input fields, snackbars that repeat what the user just typed,
  percentages, bar and ring shapes, and home-screen widgets. `HideAmountsAction`
  (`lib/widgets/hide_amounts_action.dart`) is the "Show amounts" eye of History, Insights,
  Ledger: shown only while hidden, first in the header row. Masked strings render through
  `MoneyLabel` (tighter dots); Home's `SpendComparisonLine(hidden:)` masks the trend line.
- **History:** filter order, "Type" pill, 48dp search row (the 44dp field is painted behind
  a transparent 48dp text field; 2dp come off the gap above and the pinned strip's top gap),
  `historyExportName`, `HistoryDayRequest.openPayment(mode)` (Insights How you pay), shared
  `LoadingScreenFrame` placeholder. `onOpenSync` is gone.
- **Insights:** `AppCard` cards (`_insightCard` only sets the 20dp padding), `RollingAmount`
  numbers, `SectionHeaderAction`, `AppListRow` for Largest expenses, grouped label/value
  rows (`_valueRow`), `computeRecurringSpends` in `lib/insight_data.dart` (`InsightData.recurring`,
  also in the shared report), `chart.payment1..5` tokens, Choose sections on `FormSheetShell`
  (`FormSheetFooter(showCancel: false)`).
- Tests: `hide_amounts_test`, `history_pass_test`, `insights_pass_test`,
  `history_insights_a11y_test`, `insight_data_test` (recurring).

### Empty and loading states (2026-12)

`EmptyState` (title, message, action; `EmptyState.done`) is the one empty
design for Home, History, Insights, Ledger and QR cards. `LoadingGate` /
`LoadingBlock` (`lib/widgets/loading_placeholder.dart`) draw Home's delayed,
pulsing placeholder; timings are `motion.load*`. History and Insights take an
`onAdd` callback that the shell wires to its own add flow. Rules in
`docs/DESIGN_SYSTEM.md`.

## 6. Sync design

- **Record-level v2 merge** (`lib/sync/sync_v2.dart`): each record carries
  `{t,id,rev,by,dead,parent,d}`. Higher revision wins; ties are broken by the
  larger device id. No wall-clock decision. Deletes write tombstones.
  Goals travel as types `goal` and `goalmove`, which older peers skip. A bill or
  account record missing a key (an older peer) keeps this device's value. Snapshots and
  backups add optional `goals` / `goalMoves` keys; a file without them leaves the
  phone's goals alone. Deleting an account moves its goals to Personal, as bills.
- **Link/relay** (`link_sync.dart`, `link_store.dart`, `relay_client.dart`):
  codes + PINs, mailboxes on a PC relay or the phone; auto-sync after changes,
  on a timer and on resume. The high-entropy link secret travels in the QR,
  never in request headers.
- **Direct WiFi** (`wifi_host_io.dart`, `wifi_client.dart`): phone hosts a
  shelf server; pairing by `EXPENSESYNC::` QR with a 6-digit PIN.
- **Link to PC (screen class `UseOnComputerScreen`, formerly "Use on computer") / LAN** (`lan_server.dart`, `lan_host.dart`,
  `lan_crypto.dart`, `use_on_computer_screen.dart`): phone hosts on port 8765,
  shows a 6-digit code and QR, prefers the Wi‑Fi address, approves pending
  computers, and remembers trust for **this session only** or **30 days**.
  Web crypto mirrors Dart crypto and is checked against
  `design/test-vectors/lan.json`.
- **LAN settings rows** (`lan_store_adapter.dart`, out and accepted back): `homeLayout`
  (+ spans in `home_spans_v1`), `insightLayout` (Customize insights: the phone's
  whole ordered `[{id, visible}]` list; a write from the computer is normalised
  by `decodeInsightLayout`, a value with no known card is ignored) and
  `categoryRules` (Auto-category rules, ordered; a write replaces the list after
  `sanitizeCategoryRules`, so rules now reach the computer although the phone
  screen still says "Local only"). Payment-method Merge from the computer is
  plain `txn` + `acct` records (entries get the target's id and payment, the
  source is saved archived; no tombstone, unlike `Store.mergeAccount`). A loan's
  `remindAt` arriving through sync reschedules the phone's reminders because the
  merge path ends in `onLoansChanged` (`Reminders.refresh`).
- **Notification permission:** `Reminders.refresh` asks only with `askPermission: true`: at the start
  of the app and on a tap that sets or turns on a reminder. Never on resume: Android's question is a
  window of its own, so every answer resumes the app, and asking there loops until Android removes
  the app ("rapid activity launch"; seen on a Galaxy S24, 204 questions in 14 seconds). Held by
  `test/notification_ask_test.dart`. The same goes for anything else that opens a window on resume.
- **Link to PC service:** stops itself on Android 15's 6-hour daily limit (`onTimeout`), survives a
  refused `startForeground`, and is not restarted by Android (the server lives in Dart).
- **Shelved:** Cloudflare Worker/D1 vault (`archive/cloudflare-sync/`,
  `lib/sync/cloud_sync.dart`) is behind `kEnableCloudSync = false`; do not
  deploy it. Settings → Web access has no reachable UI.
- **Not synced:** group bills, QR card images, receipts, analytics settings.
- LAN traffic is plain HTTP on a trusted home network (see `docs/SECURITY_LAN.md`).
- **LAN broadcasts** (`lan_host.dart`): a store change does nothing while no
  computer has a live event socket (a computer pulls a full snapshot when it
  connects). Otherwise bursts are coalesced (150 ms) and only changed records
  are sent: the store journals changed record keys (`lib/data/tracked_map.dart`),
  so the cost follows the change, not the ledger size (about 0.5 ms per change
  at 50 000 entries). Snapshots and large updates are built in 500-row slices
  and sealed on a background isolate (`lan_seal.dart`). One adapter per server
  keeps settings-row revisions stable.
- **The web follows the phone:** the adapter sends `glyphs` (resolved icon code
  points, emoji, colours, picker lists, chrome glyphs, the tabs at rest and open; the
  fonts are served at `/fonts/DhaddaIcons.ttf` and, as a fallback,
  `/fonts/MaterialIcons-Regular.otf`), `themeMode`, per-theme accent roles,
  `calendarSystem` and `currencySymbol`. The web never re-implements these.
  Dev harness without a phone: `dart run tool/web_dev_server.dart`.
- **Web Ledger:** `webapp/js/pages/ledger.js` (Loans, Groups, Events tabs; loan
  delete is held 5 s for Undo and then sent as a loan tombstone, as
  `Store.deleteLoan`). Events live here, not in History.
- **Web edits keep the whole record:** the PWA drawer (`webapp/js/drawer.js`)
  copies the stored entry and replaces only the fields it shows (type, amount,
  category, date, time, merchant, account (ledger), event, note, Payment). The
  Details card follows the phone's Add page as it was before 2026-12-31; the date is the day plus the picked
  hour and minute (seconds zero; an unchanged edit keeps its stored time).
  Merchant is expense only, trimmed, reusing an existing spelling. `accountId`
  and unknown fields survive. A changed Payment clears `accountId` so the phone derives it
  from `mode`. Amounts follow the phone rule: one decimal point, two
  decimals, 12 digits. Tests: `node test/web/drawer_edit.test.mjs`, `drawer_details.test.mjs`.
  The top-bar + follows the page (`shell.js` `addTarget`): entry, or on Ledger
  Add loan / New event / a phone-only note for Groups.

## 7. Widgets and backups

- Nine registered providers in `DhaddaWidgets.kt`: Today, Month, Lent, Quick
  add, Strip, Top spend, Recent, **People**, **Week**. They read
  `WidgetSnapshot.load()` (`WidgetData.kt`), which reads Flutter SharedPreferences
  and the SQLite file read-only. PIN or hide-balance masks all numbers.
  Actions route through `AppShortcuts.kt` → `app_shortcuts.dart` → `RootShell`.
  Details: `docs/WIDGETS_CATALOG.md`, `docs/WIDGET_RULES.md`.
- Four static launcher shortcuts: Add expense, Link to PC, Widgets, Show QR. White glyphs on an Ocean disc
  (`@color/shortcut_disc`). A shortcut runs once: opening from Recents, or after Android closed the app, hands over the
  old intent and `MainActivity` ignores it.
- **QR cards** (`qr_cards_screen.dart`): swiped side by side, pinned first; under them the front card's account name and
  number (tap copies as typed; an empty one is hidden), Show full screen, Edit, Pinned, Delete. The number is
  `QrCard.maskedRef`, kept on the phone and in backups, never sent to the computer page. An open card leaves the
  phone's brightness alone and closes when the app is left. The editor crops a new or saved picture (`PhotoCrop`,
  `cropContained`): cut from the picture's own pixels, never resized, so it still scans. Not zoomed in, the file is
  stored as it is. The whole picture and the framing are kept beside a cropped one (`QrCardStore.originalOf`:
  `_original.png`, `_crop.json`), so the editor opens it as it was cropped and it can be widened again. A changed
  picture gets a new file name; the old files are deleted, and all of them go with the card.
- **Several cards can be pinned.** Full screen (`QrCardViewerScreen`) a swipe shows the next card, in the page's order
  (`qrCardsInOrder`: pinned, then newest). The Show QR shortcut and a group's Show my QR show the pinned ones, first
  card first; from the QR cards page it is all cards, starting with the one opened.
- **Default categories:** Food & Drinks, Travel, Fuel, Rent, Shopping, Bills & Utilities, Health, Education, Groceries,
  Other. An older install gets the longer names (only if still "Food" / "Bills"), Education and Groceries once
  (`expense_default_categories_v2`, now 2). Groceries replaces a Fun nobody used or changed (`_untouchedFun`: no entry,
  bill, rule, budget, emoji); any other Fun stays beside it. Without Fun, a guessed movie or game goes to Other.
  Restoring an older backup keeps that backup's own list.
- **Health is a crimson plus** (`kHealthCrimson`). The old seed's green and heart stay stored and are drawn crimson
  (`Category.shownColor`) and as a plus (`Category.iconData`): draw with `colorValue` or `shownColor`, never `color`.
  Green picked by hand is stored one step off (`pickedCategoryColor`); the picker's heart is another code point.

### Android scrolling screenshots

- The system "Capture more" / Xiaomi HyperOS "Scroll" screenshot now works on
  scrollable screens. Flutter draws into one surface and registers no scroll
  capture target, so `lib/scroll_capture.dart` plus
  `ScrollCaptureBridge.kt` / `MiuiLongScreenshotBridge.kt` provide both:
  - AOSP (API 31+): a `ScrollCaptureCallback` on the FlutterView; Dart finds
    the largest visible vertical scrollable, jumps it to each requested tile,
    rasterises the frame through a root `RepaintBoundary` and returns PNG
    tiles; the original offset is restored when capture ends.
  - HyperOS/MIUI: an invisible native `ScrollView` proxy that the system can
    drive. Dart caches whether the active scrollable can scroll each way and
    forwards the proxy's `scrollBy` back to Flutter's scroll position.
- No new dependencies; no UI or data-model change. Overlays painted above a
  list (floating nav bar, snackbars) can still appear in every tile.

- Backups: five rolling local snapshots, JSON export (Android's Save screen, `lib/sync/backup_save.dart` and
  `BackupBridge.kt`; History's CSV still opens the share sheet) and import (file picker), optional encrypted envelope, CSV export. Old backups remain
  readable.
- What never syncs is added by a file import itself (`_mergeAndApply(file:)`, `mergeGroups`, `mergeGroupKinds`): groups,
  the people, expenses and payments a group lacks, group types and QR cards, in the same database write as the rest. A
  record that is in both stays as it is on the phone.
- Pictures in backups (`lib/sync/backup_receipts.dart`, `backupText`): QR cards as `qrPictures` (`{name, data}`, with the
  original and the crop), the profile photo as `profilePhoto` (the finished picture only, so the editor then starts from
  it). Always in both exports and auto backup; no switch. `QrCardStore.adopt` gives an imported card this phone's own
  path: a path or name from a file is not trusted. Rolling local snapshots and sync carry no pictures.
- Receipts in backups: Settings > Backup (its own page) > Include receipts (`backup_receipts_v1`,
  on by default, this phone only) adds the photos of existing entries to both
  exports, as a `receipts` list of `{entryId, name, data}` (base64) in the same
  JSON (`lib/sync/backup_receipts.dart`). Older app versions ignore the list. An
  import adds photos an entry lacks and never replaces one (`ReceiptStore.restore`,
  which does not trust names or contents). Local snapshots, `exportJson()` and
  sync never carry photos. An encrypted backup may hold 256 MB; app versions up to
  1.16.0 read 64 MB.
- Auto backup (`lib/sync/auto_backup.dart`, `BackupFolder.kt`): off by default,
  this phone only (`auto_backup_v1`). Saves on `hidden` when the fingerprint of
  the export (entries, receipt names) changed, as `dhadda-auto-<day>-<time>.json`,
  in a folder picked with `ACTION_OPEN_DOCUMENT_TREE`. Optional password ("Encrypt auto backups", off by default): the
  same envelope as the encrypted export, named `….enc.json`. The phone keeps the key made from the password and its salt
  in `auto_backup_v1`, never the password; each file has a new nonce and nothing readable is written to the cache.
  Switching it on writes today's file again. One file a
  day, newest 7; a new file is written, checked and renamed before an older one
  goes, and only files on the app's own list are deleted. Never saves while the
  database could not be opened. Erase all data switches it off and leaves the files.

## 8. App ids, flavours, version

- Release: `com.dhadda.expense`, red icon, built from this checkout with
  `flutter build apk --release`.
- Dev/debug: `com.dhadda.expense.dev`, **blue** icon overlay in
  `android/app/src/debug/res`, built with `--debug`. Never ship the blue icon.
- Both come from the same source tree; no file copying between checkouts.

## 9. Known issues (as observed in the code/docs)

- `docs/history/ACCOUNT_VS_PAYMENT_AUDIT.md` is an **old** audit that says Ledger is not
  implemented; the code contradicts it. Trust this file instead.
- `docs/history/DESIGN_STATUS.md` and `design/PARITY.md` contain older branch/HEAD
  references and several "web pending" rows.
- `webapp/css/tokens.css` is generated from `design/tokens.json` by
  `scripts/sync_tokens.py` (dark, light, system); do not edit it by hand.
- Full `flutter test` after Batch 1 and the cleanup was **722 passed, 0 failed**;
  after Batch 2 it is **740 passed, 4 failed** — the four failures are
  pre-existing date-rollover assertions in `history_redesign_test.dart` and
  reproduce at the pre-Batch-2 HEAD (triage
  point: 649/13; pre-cleanup tag `backup-before-cleanup`: 624/11; HEAD
  `b364c33`: 658/19). The two archived-feature tests were `cloud_sync_test.dart`
  (read `sync/test-vectors.json`) and `lan_security_test.dart` (started
  `server/serve-expense.cjs`); both now sit next to that archived code under
  `archive/`, and no live code imports them (`archive/**` is excluded from
  analysis).
- All 13 triaged failures are resolved: one app defect (`bs_layout_test.dart`,
  a ~100px `RenderFlex` overflow in History at 360dp) was fixed by wrapping the
  day label in `Flexible`; 11 stale tests were updated to current UI (w400
  menu labels, shortened copy, current-month data for the collapse geometry,
  pill-menu interactions, event card menu, real rect non-overlap in one-handed
  mode); `test/category_drilldown_test.dart` was deleted with owner approval
  because `CategoryEntriesScreen` is only reachable from dead History code.
  No goldens were updated; the unreachable code is inventoried in
  `docs/history/DEAD_CODE.md`.
- `lib/version.dart` now matches `pubspec.yaml` (`1.5.1`, stamp
  `2026-11-30 (1.5.1+8)`). The stale embedded Flutter-web bundle has been moved
  to `archive/embedded-web-bundle/` and removed from the repository on 2027-01-02
  (45 files, was `assets/webapp/`; still in the git history). It was
  **not** a declared Flutter asset and was not loaded by the app:
  `lan_server.dart` serves `webapp/` directly (the old `phone_host_io.dart`
  path is unreachable — see `docs/history/DEAD_CODE.md`). The live phone-hosted UI is
  `webapp/`, a different artifact. `tool/build_embedded_web.dart` has no CI
  caller now. The F-Droid recipe removes that folder before building (docs/FDROID.md §6).
- CI: `.github/workflows/build.yml` is the only workflow and runs on pushes to
  `main`/`master` plus manual dispatch. `web` checks that the web build compiles,
  `test` runs analyze and the tests, `goldens` compares the recorded images and `apk`
  builds the release APKs, all side by side. `fdroid` builds the extra APK that F-Droid can publish with our
  signature: no updater, SQLite from source (`scripts/fdroid_prepare.py`, docs/FDROID.md §6). For a version that has no tag yet the APKs
  are signed and `draft` puts them in a hidden draft release; publishing it is the
  owner's decision (docs/RELEASE.md 3.4). A clean export of this branch was simulated locally
  (`flutter pub get --enforce-lockfile`, `dart run build_runner build`,
  `flutter analyze --no-fatal-infos`, `flutter test`,
  `flutter build web --release --base-href /Dhadda/`): all steps passed after
  regenerating tokens. `build_runner` **deleted** `lib/theme/tokens.g.dart` and
  rewrote `lib/data/app_db.g.dart` (line endings only), so
  `python scripts/sync_tokens.py` now runs immediately after `build_runner` in
  both jobs. `flutter test` remains blocking in **both** jobs. The obsolete
  `embedded-web` job and the `dart tool/build_embedded_web.dart` step were
  removed.
- Release signing needs `android/key.properties` (never commit it).
- Phase 5 (2026-12-09): raw `Colors.green/red/white/black` and hardcoded hexes
  in screens/widgets now use existing roles/tokens (`income`, `expense`,
  `onAccent`, `card`, `textSecondary`, `cardBorder`, `shadow`,
  `DesignTokens.lightSurface`). No new role and no stored category/event/
  account colour changed; `python scripts/sync_tokens.py --check` passes. The
  contrast audit in `docs/colour-contrast-audit.md` found that all eight palette
  glyph-on-tinted-tile pairs fall below 3:1 in light mode and several stored
  swatches fall below 3:1 in dark; text pairs all pass 4.5:1. The follow-up
  commit implements a glyph contrast floor (`glyphColorOnTile`): the saved
  colour stays the tile tint and is returned untouched when it reaches 3:1;
  otherwise the glyph lerps toward `textPrimary` by the smallest amount that
  clears 3.1. Stored values are never rewritten. (Since 2026-12-31: 4.5:1 and
  4.6 in dark themes.)

## 10. Short changelog

- 2026-09: v1.3.1 — SharedPreferences-only beta, file/WiFi sync, SMS import.
- 2026-10–11: Drift/SQLite v1→v8, accounts vs payments, Insights v2, avatar
  system, backups v2, F-Droid metadata.
- 2026-11-13: v1.5.x line — event branches, category drill-down, resilient
  file import (`master` tip `2afcd8f`).
- 2026-11-20→29: UI refinement, widgets v2, People/Week widgets, LAN pairing,
  Ledger tab, groups/split bills, QR cards, Show QR shortcut, shared top bars
  and filter chips (branches `ui-refine` … `ledger-tab`).
- 2026-11-29: repository cleanup — archive old experiments/docs, reorganise
  design references, rewrite documentation; no app behaviour changes.
- 2026-12-12: motion foundation (page transition, selection pill glide, rolling amounts, meter fill-once, saved check, Home entrance, haptics vocabulary) on `feat/motion-foundation`.
