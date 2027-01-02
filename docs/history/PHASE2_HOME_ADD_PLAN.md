# Phase 2, release 1: Home + Add pass (plan)

Owner approved the mock on 2026-12-16 ("Approve all six"). Branch
`feat/home-add-pass` from `813a4ec` (1.7.0). Target version 1.8.0.
PennyWise is a benchmark for ideas only (AGPL): no code, no Material 3
Expressive look.

## Intent

From first launch to first saved entry, Dhadda feels finished: no dead ends
("Coming soon"), no wall of empty cards on a new install, one shared widget per
kind of control, nothing that breaks at large text sizes. Minimal but complete:
nothing beyond the six items below.

## The six items

1. **Welcome (first run only).** One page, no carousel. Shown when the
   `onboarded` setting is absent and the store has no transactions; set
   `onboarded = true` (and `lastSeenVersion = kAppVersion`) on Start or after a
   restore. Existing installs with entries are marked onboarded silently on
   first launch of 1.8.0 and never see it.
   - Red app mark (64dp large tile, `Radii` 16), "Welcome to Dhadda",
     caption "Your spending, kept on this phone."
   - Three rows, accent glyph + body text: "Works offline. No account.",
     "Your data never leaves the phone.", "Open it on your PC with Link to PC."
   - Currency: the existing currency picker row (shared field + popup menu, the
     one Settings uses). Calendar: `SegmentedTabs` AD / BS
     (`store.setCalendarSystem`). Defaults stay NPR / AD.
   - Pinned filled accent pill "Start" (the `PinnedSaveBar` / form CTA), then a
     text button "Restore a backup" that opens the existing restore in
     `sync_screen.dart` and returns to Home when it succeeds.
   - 20dp edges, page rhythm from `DESIGN_SYSTEM.md`. Shown after the lock
     screen, before `RootShell`'s tabs. Reduced motion: no entrance.
2. **Home on a new ledger.** When the active ledger has no transactions at all
   (not just none this month), Home shows the header, month, Balance and the
   money bar, then one first-use `EmptyState` card: title "No entries yet",
   message "Your month fills in as you add.", action "Add expense" (shell's
   add flow). Sections that would only show their own empty (By category,
   Recent, Budgets, Events, Today ring, Daily rhythm, Forecast) are skipped
   until the first entry. A month with no entries in a ledger that has entries
   elsewhere keeps today's behaviour. The section compact-card placement rule
   still applies.
3. **What's new.** A bottom sheet, once, on the first launch where
   `lastSeenVersion` < `kAppVersion` and the user is already onboarded (never on
   a fresh install). Uses the shared `FormSheet` shell: handle, title
   "What's new", caption "Version 1.8.0", up to three rows (32dp small icon tile
   in accent at 14%, title 15/w600, one caption line), filled pill "Done".
   Content is one const list in `lib/whats_new.dart` keyed by version; a
   version with no entry shows nothing. Dismiss (Done, swipe, back) writes
   `lastSeenVersion`. 1.8.0 rows: Share an entry; Easier to read (large text);
   Welcome / restore on a new phone. Copy follows the Copy rules.
4. **No "Coming soon" on Entry details** (`entry_details_screen.dart`,
   reached from Home's Recent). Share sends plain text through `share_plus`
   in the same style as `widgets/event_share.dart`:
   `Lunch, रू 450, Food, 14 Poush, Cash` (note/merchant, money(), category,
   app date format, payment; account only when not the default). Remove the
   "Split expense · Soon" item and `_soon()`.
5. **Add polish** (`add_screen.dart`). The category suggestion becomes the
   shared `AppFilterChip` (sparkle 14dp icon, label "Bills?", 48dp target) in
   place of the Material `ActionChip`. Both `SnackBar(Text('Saved'))` calls
   become `AppSnackBar.show(context, 'Saved')`.
6. **Accessibility on Home and Add.** 48dp targets (Home "See all" drops
   `MaterialTapTargetSize.shrinkWrap`; check the balance eye, month arrows,
   header actions, Add chips and tiles); semantics labels on every icon-only
   control; text scale 2.0 shows no overflow on Home (incl. `StatStrip`, hero),
   Welcome, What's new and Add (amount box with `1,24,50,000`). New
   `test/home_add_a11y_test.dart`: `androidTapTargetGuideline`,
   `labeledTapTargetGuideline`, `textContrastGuideline` in light and dark, and
   a no-overflow pass at textScaler 2.0 for the four surfaces.

Also in this release: fix the stale `kBuildStamp` in `lib/version.dart` and
bump to 1.8.0 only when the owner approves the release.

## Left out (on purpose)

Auto-shrinking amounts (already done: Home hero `FittedBox`, Add 28 to 20dp
with fade, `StatStrip` glide), skeleton loading (Home `LoadingGate` exists),
onboarding carousel / tips tour / permission prompts / sample data, a
Settings "What's new" row (Settings release), building Split expense, What's
new on the web.

## Web (parity rule)

- Item 2: web Home shows the same single first-use card when the phone sends
  no transactions.
- Item 4: if the web has an entry details view with Share/Soon, mirror it;
  otherwise note it in PARITY.
- Item 5: `webapp/js/drawer.js` `.dw-suggestion` already uses the shared
  `.chip`; check its height matches the 36dp pill, and the "Saved" message uses
  `js/toast.js`.
- Items 1 and 3: rows in `design/PARITY.md` marked "phone only" (first run and
  update notes are phone events).
- `design/tokens.json` only if a new number is needed (none expected), then
  `python scripts/sync_tokens.py --check`.

## Work order (one worker brief, Sonnet; Opus reviews)

1. Items 5 and 4 (small, isolated). Targeted tests: `add_pass_test.dart`,
   `add_refinement_test.dart`, a new Entry details share test.
2. Item 2 with a widget test (empty ledger shows one card; ledger with entries
   in another month keeps sections).
3. Items 1 and 3 (settings keys, gate in `main.dart`, `lib/whats_new.dart`,
   tests for: fresh install sees Welcome, upgrade with entries does not,
   upgrade sees What's new once, fresh install never sees it).
4. Item 6 test and fixes.
5. Web + PARITY rows.
6. Once: `flutter analyze --no-fatal-infos`, full `flutter test`,
   `python scripts/sync_tokens.py --check`, then
   `flutter build apk --debug --target-platform android-arm64`.
7. Docs: `PROJECT_CONTEXT.md`, `DESIGN_SYSTEM.md` (Welcome, What's new,
   new-ledger Home), `CHANGELOG.md`, `SESSION_LOG.md`.

Commit per item with explicit paths. No new dependencies. No push, merge or
release without the owner.

## One phone test (Redmi Note 13, wireless adb, `com.dhadda.expense.dev`)

`adb devices`, then
`adb install -r build\app\outputs\flutter-apk\app-debug.apk`.

1. Clear `.dev` app data: Welcome shows; pick रू and BS; Start; Home shows one
   "No entries yet" card; Add expense saves; sections appear.
2. Entry details: Share opens the share sheet with the text line; no "Soon".
3. Add: type a merchant with a rule; the chip appears and is easy to tap;
   "Saved" uses the Dhadda snack.
4. Upgrade path: install the 1.7.0 .dev build with data, then this build:
   no Welcome, What's new once, not again after relaunch.
5. Android font size max + display size large: Home, Add, Welcome, What's
   new read without clipping. TalkBack: icon buttons have names.

## Open follow-up (not this release)

Master CI fails the web compile check on the 64-bit FNV literals in
`lib/sync/lan_server.dart:1124`; needs its own small fix.

## Round 2 (owner, 2026-12-16, after the first phone test)

Approved on the phone build: (1) remove the old Sync page completely (Welcome's
"Restore a backup" opens the file import; automatic local backups' UI dropped);
(3) Entry details header uses `TopBarAction`; (5) "Add transaction" where the
type does not matter, "Transaction details", "Delete transaction". Then:

### Split with (mock approved 2026-12-16, "full amount")

- Entry details menu: Share, **Split**, Delete transaction. Expenses only.
- Split sheet (shared `FormSheet`): title "Split रू 900", caption "Each part is
  added to Ledger as lent out"; "With" chips (`AppFilterChip`) from names
  already used in Ledger loans and groups, plus "+ Person"; `SegmentedTabs`
  Equal / By amount; one row per person (avatar initial, name, amount), then
  "Your part" = the rest; CTA "Split". Equal uses `splitMoney` (cents exact).
  By amount: fields per person, number-only rule, Your part must stay >= 0.
- Saving creates one lent-out `Loan` per person (person, amount, date of the
  transaction, note "Split · <category or note>", same ledger) with a new
  nullable `splitOf` (transaction id). Schema bump with an idempotent
  `_ensureColumns` migration, carried in snapshots, backups, sync v2 and the
  LAN/web payload. Old data and peers without the field keep working.
- Entry details shows a "Split with" section (`SectionHeader` + "Edit"):
  one row per linked loan (avatar, name, "Pending" / "Paid back" from
  `loan.settled`, amount in `income` while pending, muted when paid; row opens
  the loan), then "Your part". Edit reopens the sheet; removing a person
  whose loan has repayments asks first.
- Deleting the transaction asks whether to keep or delete its split loans;
  Undo restores both.
- **Money rule:** the transaction keeps the full amount paid. Spent, Insights,
  budgets and widgets do not change; the lent parts appear under Lent out.
- Web: Entry details on the web shows the Split with list read-only (row in
  PARITY); creating a split stays on the phone ("web pending" if not done).
- Tests: model/migration round trip, equal and by-amount maths (रू 100 / 3),
  sheet validation, details card, delete with loans, sync payload.

### Cold start (last)

Measure `adb shell am start -W` cold start on a release-mode build of this
branch (5 runs, median) before and after; find the slow first-frame work
(store load, plugin init, fonts, renderer probe) and fix without behaviour
change. Target ~550-600 ms (roadmap).
