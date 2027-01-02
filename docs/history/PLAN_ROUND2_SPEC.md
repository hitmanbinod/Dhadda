# Plan, round 2: build spec (1.10.0)

**Changed before release:** at the owner's request, section 3's paying through apps (eSewa,
Khalti, bank apps, the details notification, "Did you pay?") and the bill kinds, customer
details and "amount changes every time" (`kind`, `details`, `payApp`, `varies`) were removed.
Where this file mentions them, `docs/PROJECT_CONTEXT.md` is what the app does.

Approved by the owner on 2026-12-22 ("Build it"). Visual truth: `build/mocks/plan_v2.html`
(git-ignored; boards 1 to 9, "proposed" frames). This file holds the rules the mock cannot show.
Earlier design: `docs/history/PHASE3_PLANNING_PLAN.md` (goals section 5 still applies unless changed here).

The owner's bar: professional, minimal, consistent everywhere, very smooth, and nothing added
"for the sake of it": a feature must work reliably, with its failure cases handled.

## Rules for every step

- Follow `AGENTS.md`, `CLAUDE.md`, `docs/DESIGN_SYSTEM.md`. Shared widgets, 20dp edges, no raw
  `Colors.*`/hex in screens, no new dependencies, no network.
- Edit with editor tools only (PowerShell rewrites corrupt Devanagari). Keep files' line endings.
- Money maths in whole paisa (`moneyCents`). Never write money without the user's tap.
- Do not touch `webapp/index.html` (someone else's edit) or `.claude/`. Do not commit; the lead
  reviews and commits. No worktrees, no branch changes.
- Targeted tests only; one heavy job at a time; no APK builds unless the step says so.

## 1. Data (schema v15, sync, backup, maths)

**Bills** gain: `note` (text), `every` (int, default 1: with `repeat` `week` or `month` it means
"every N"), `endDate` (yyyy-mm-dd AD, nullable), `endCount` (int, nullable: ends after N cycles,
skipped cycles count), `varies` (bool: amount is an estimate), `kind` (`''`, `electricity`,
`water`, `other`), `details` (JSON list of `{label, value}`, free text), `payApp` (Android package
name, `''` = none). `repeat` keeps `month|quarter|year|week|once`. All cycle maths (BS and AD)
honours `every`, `endDate`, `endCount`; a bill past its end has no open due.

**Varying amount:** the estimate shown and reserved is the last paid amount for that bill, else the
bill's amount.

**Monthly limit:** `Ledger.monthlyLimit` (double, 0 = none), per account including Personal. Synced
and backed up with the ledger record. Budgets must be settable and removable for any account
without changing `currentLedgerId` (`setBudget(categoryId, amount, ledgerId:)`).

**Safe to spend** (`computeSafeToSpend`):
- with a limit: `plan = limit`; spent = all spending of the account this period; reserved = all
  unpaid bills still due this period.
- without a limit: `plan = sum of category budgets`; spent, today's everyday spend and reserved
  bills count **only categories that have a budget**.
The Home card and Today card keep showing the same daily figure.

**Goals:** tables `goals` (`id, ledgerId, name, iconType, iconValue, color, target, targetDate?,
createdAt, archived, rev, revBy`) and `goal_moves` (`id, goalId, amount` negative = take out,
`date, note, rev, revBy`). Sync types `goal`, `goalmove` (older peers skip them), tombstones,
snapshots/backups (format v2 with optional keys), erase-all, deleting an account moves or removes
goals the same way bills are handled. Goal moves are never expenses or income.
Saved = sum of moves, never below 0 (a take out larger than saved is refused). Monthly needed =
(target − saved) / months left to the target date in the app calendar, at least 1.

Tests: v14→v15 migration, round trips (drift, prefs, backup, sync), cycle maths with `every`/end,
safe-to-spend both modes, goal maths. Check the web client does not drop `monthlyLimit` or the new
bill fields when it syncs back a record it does not understand.

## 2. Budgets, account, pickers, popups (mock boards 1, 6, 7)

- **Plan header:** the Home account glyph (same widget look and popup menu as `AccountPickerButton`)
  to the left of `+`, on all three tabs. It changes **Plan only**, never Home. No "All accounts" in
  it. Opens on Home's account; when Home is All accounts, on the last one used in Plan, else Personal.
- **Budgets tab:** limit card ("<Month> limit", left, bar, "spent of limit · N days", pencil); with
  no limit, a card offering "Set a monthly limit" and the budgeted total. Then "Categories" rows,
  "Add budget" row, and "Other spending, not budgeted: रू X" when there is any. Over limit shows
  "over" in the expense colour.
- **Budget sheet** (tap a row): title "<Category> budget", trash beside the title (removes, with
  Undo), amount box, "Spent रू X this month · last month रू Y", Cancel / Save. Not the category
  editor. Swipe a row to remove, with Undo. The **limit sheet** is the same shape.
- **One category picker sheet** (shared widget): one title "Choose category", every category in a
  scrolling 4-column grid (no pages), a "New" tile. Used by Add budget (budgeted ones faded and not
  tappable, caption says why) and by the bill sheet. The Add screen's inline grid stays.
- **Short-list choosers:** `showPopupChoice` / `showPopupChooser` become a bottom sheet of 52dp rows
  with a tick on the current one, on the shared sheet style, so every chooser in the app moves
  together. Anchored bar menus (overflow, account) do not change.
- **Snackbars:** a long message must not render as an oval: use a fixed corner radius.
- On Plan > Bills the exact-alarm snackbar is not shown when the inline "Reminders may arrive late"
  card is on screen.

## 3. Bills and paying (boards 2, 3, 8, 9)

- **Summary card:** "Left to pay in <month>", bar, "रू X paid of रू Y · N bills left".
- **Sections:** Overdue, Due this month (both with a **Pay** pill), Upcoming (every other live bill
  with its next due, no Pay pill), "Paid in <month> · N" (collapsed), "Finished · N" (collapsed,
  ended bills). **Every bill is always reachable.** No empty round check circle any more.
- **Bill page** (pushed): icon, amount ("about" when it varies), next due, primary button, "Change
  app" / "Mark paid", "Skip this time", customer details with copy buttons, facts (repeats,
  reminder, paid from and account, category, ends, note), history (paid with the cycle it paid,
  and skipped, newest first; swipe to undo with Undo). Pencil opens the edit sheet; delete is the
  trash beside its title.
- **Pay sheet:** amount, date, payment method, Pay / Cancel. A caption says which cycle is paid
  when early ("This pays the Jan 7 bill early."). Undo after paying, as today.
- **New / Edit bill:** kind chips (Electricity / Water / Other), name, "Amount changes every time"
  switch, amount, details fields, category (shared picker), Account and Paid from, Repeats (with
  Custom: every N weeks or months) and First due, Ends (never, on a date, after N payments) and
  Remind, At, Note. Kind presets: Electricity = Counter, SC No., Customer ID; Water = Office,
  Customer number; Other = user's own label and value rows. All free text, all optional.
- **Payment app** (no new package; a `MethodChannel` `expense/pay_apps` in `MainActivity.kt`):
  list launchable apps, check one is installed, open one. Manifest `<queries>`: packages
  `com.f1soft.esewa`, `com.khalti`, plus the MAIN/LAUNCHER intent for "Another app…". Chooser:
  eSewa and Khalti when installed, then "Another app…"; the choice is saved on the bill.
  Dhadda sends the other app nothing.
  - Row "Pay" pill or "Pay with <App>" button on a bill **with** a payment app: copy the Customer ID
    (else the first detail), show the details notification, open the app. Bill without one: the
    pill opens the pay sheet; the bill page offers "Pay with app" when the bill has details or a
    kind.
  - App no longer installed: a notice on the bill and "Choose a payment app". Never a silent fail.
- **Details notification:** title "<Bill> bill details", one line per detail, private on the lock
  screen, silent, with "Copy <label>" actions for up to two details (a native broadcast receiver
  writing the clipboard). Removed when the question below is answered. Without notification
  permission, skip it quietly.
- **Did you pay?** A pending marker (bill id, cycle, tap time) kept on the phone only. It survives
  the app being killed. On return, and on the bill page and its row until answered:
  - if SMS permission is **already** granted (never request it here), read texts newer than the tap,
    through `parseSms` with the allowed senders, expense only, not already imported. If found, show
    "<Bill> paid?" with that amount and time, payment method from the text, "Mark paid" /
    "Not this one" (which leads to the plain question).
  - else "Did you pay <Bill>?" with an empty amount (prefilled only when the bill does not vary),
    date, payment method (E-wallet for eSewa/Khalti, else Bank), "Mark paid" / "Not yet"
    ("Not yet" keeps the reminder and the card; a "Didn't pay" action clears it).
  Nothing is ever marked paid without the tap. A text used for a bill is added to the imported
  SMS ids.

## 4. Goals (boards 4, 5)

Third tab "Goals": total card ("Saved across N goals", "of रू T"), one card per goal (48dp ring,
name, saved of target, "रू N a month · by <Mon YYYY>" / "No date" / "Reached"), empty state "No goals
yet". Goal page: ring, saved, "of target by date · N to go", "Add money" and "Take out" pills,
history with swipe delete + Undo, pencil → edit sheet (trash beside title). New goal sheet: name,
target amount, account, optional target date (app calendar), icon / emoji and colour with the same
picker events use. Add money / Take out sheet: amount, date, note, caption "Set aside, not spent:
budgets and Spent stay the same." Reaching the target: ring completes, shared saved check,
`Haptics.confirm()`, "Reached". No confetti. Animations honour "Remove animations".

## 5. Finish

What's new card (1.10.0) shows what is new now: highlights and hero must include paying bills and
Goals. Update `docs/PROJECT_CONTEXT.md`, `docs/DESIGN_SYSTEM.md`, `docs/CHANGELOG.md`,
`design/PARITY.md` (web pending rows with reasons), `fastlane/.../changelogs/13.txt` (≤500 chars),
`docs/SESSION_LOG.md`.
