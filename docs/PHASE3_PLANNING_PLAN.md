# Phase 3: Planning (plan)

Status: **plan approved by the owner on 2026-12-22**; each release's mocks
get the owner's OK before that release is built. Nothing is built yet.
Mocks: `build/mocks/planning.html` (git-ignored; serve with the `mocks` entry
in `.claude/launch.json`, port 8098). Branch: the owner decides whether Phase 3
gets its own branch (suggested `feat/planning`, cut from master once
`feat/ledger-settings` is merged). App version today: 1.9.0. PennyWise is a
benchmark for ideas only (AGPL): no code, no Material 3 Expressive look.

## Intent (the owner's words, restated)

Dhadda already records the past well. Phase 3 lets it look a little ahead,
without becoming a finance suite:

- **One honest number:** how much can I still spend today and this month
  without breaking my plan ("Safe to spend").
- **Bills I must not forget:** rent, internet, school fees, EMI. Dhadda
  reminds me before they are due, on this phone only, and paying one is one
  tap that records the entry.
- **A calendar that is mine:** a spending calendar in Bikram Sambat when the
  app is set to BS (Poush has its own length and its own first weekday), AD
  otherwise, showing what I spent each day and which bills fall when.
- **Savings goals:** put money aside towards something (a phone, Dashain,
  an emergency pot) and see how far along I am, without it counting as spent.
- **A period review:** when a month ends, a short calm summary of how it went,
  in the app's own calendar.

Minimal but complete: offline, local notifications only, no new dependency,
no cloud, no bank links, Android leads and the web follows. Every control
reuses a shared widget; nothing gets its own style.

## What already exists (checked in `lib/`, 2026-12-18)

- **No Plan screen.** There is no Budgets / Bills / Goals / Challenges tab
  anywhere in `lib/`. The four tabs are Home, History, Insights, Ledger.
- **Budgets:** per Account (`Ledger.budgets`, category id -> monthly amount),
  set in the category sheet's Budget field (`form_sheet.dart`), read with
  `store.budgetFor`. Home shows them in the **Budgets** section
  (`_budgetRow`: tile, "रू 4,200 of रू 6,000", percent, bar) only when a
  category has one.
- **Today** (Home, off by default): today's spend against
  `budgetTotal / days in period` (a fixed daily slice).
- **Forecast** (Home, off by default): month-end projection at this month's
  pace, "over / under budget at this pace".
- **Reminders:** `lib/sync/reminders.dart` schedules one-time loan reminders
  with `flutter_local_notifications` + `timezone` (already dependencies),
  exact alarms when allowed, `NotificationVisibility.private`, refreshed on
  start, resume and loan change. **There is no boot receiver**, so reminders
  are lost after a phone restart until the app is opened.
- **Calendar:** `lib/calendar/` has the BS tables and `CalendarSystem`
  (`periodOf`, `previous`, `window`, fiscal year). Home's Daily rhythm is one
  bar per day. Insights has No-spend days, Biggest day, Weekday, Recurring
  spends (`computeRecurringSpends`, the seed for bill suggestions).
- **Events** (Ledger) are spend pots, not savings; loans are money with
  people. Goals are neither, so they get their own records.
- **Sync v2** skips record types it does not know ("Old peers skip this
  unknown type"), so new record types are safe for older phones.

## Where it lives

- **Plan** is one new pushed page (not a fifth tab; the nav stays as it is).
  Header "Plan" on `AppScreen` with the shared collapsing title, `SegmentedTabs`
  **Budgets · Bills · Goals** under it (the same control as Ledger's
  Loans · Groups · Events). Opened from: the Safe to spend card on Home, the
  Budgets section's "See all", Home's more menu (new row "Plan", between Edit
  home and QR cards). No launcher shortcut.
- Spending calendar: an Insights card.
- Period review: a pushed page, reached from a Home card in the first days of
  a new period and from Insights.

**Decided (A):** a pushed Plan page; the nav stays at four tabs.

## Features, in build order

### 1. Plan page and Budgets (release 1)

- Budgets segment: one `AppCard.group` of every category with a budget, rows
  exactly as Home's `_budgetRow` (shared, moved to `lib/widgets/budget_row.dart`
  so Home and Plan draw the same widget). Above it a one-line total
  "रू 18,400 of रू 30,000 · 12 days left".
- "Add budget" row at the end opens the category picker (shared popup menu of
  categories without a budget), then the existing category sheet focused on
  Budget. No new budget storage: it is still `Ledger.budgets`.
- Empty: `EmptyState` "No budgets yet" / "Give a category a monthly limit." /
  "Add budget".
- Follows the active Account; "All accounts" shows the sum, read-only, with
  caption "Pick an account to edit budgets" (budgets are per book).

### 2. Bills with reminders (release 1)

**A bill** is a repeating payment you expect: name, amount, category,
payment, repeat, due day, reminder.

- **Bills segment:** three groups, each an `AppCard.group` under a
  `SectionHeader`: **Overdue** (expense colour caption "3 days late"),
  **This month** (or the BS month name), **Later** (next 60 days). Paid bills
  of this period drop into a collapsed "Paid · 3" row at the end.
- **Row** = `AppListRow`: category tile, name, caption "Due Poush 15 · Bank"
  (or "Due tomorrow", "Due today"), amount right-aligned on the shared amount
  edge. A 40dp round check button sits right of the amount: **tap = Mark
  paid**. Tap the row = Edit bill. Long-press = Edit bill / Pay a different amount /
  Skip this time / Delete (with Undo).
- **Mark paid** records an expense at once (amount, category, payment,
  Account, note = bill name, date = today) with the saved check, one
  `Haptics.confirm()` and `AppSnackBar.undo` "Internet paid" (Undo deletes
  the entry, the bill turns unpaid again). If the amount differs this month,
  long-press > "Pay a different amount" opens Add with the bill filled in
  (the Undo prompt keeps its single action, as everywhere). No dialog.
- **New / Edit bill** on the shared `FormSheetShell`: Name, Amount (amount
  box with sums), Category (expense categories, shared grid), Payment (the
  shared tiles), Repeats (Monthly · Every 3 months · Yearly · Weekly · Once),
  Due day (the app calendar's date picker: BS picker in BS mode), Remind
  (Off · On the day · 1 day before · 3 days before · 1 week before) and time
  (default 9:00). Create / Save pill; Delete on edit.
- **Suggestions:** when there are no bills, the empty state lists up to three
  Recurring spends from Insights ("Internet · रू 1,500 · 5 of 6 months") with
  "Add as bill" each. No automatic creation.
- **Due dates in BS mode:** "Monthly on 15" means the 15th of each BS month;
  a day past the month's length lands on its last day (Poush 30 vs Chaitra 30
  vs Shrawan 32). AD mode the same with AD months. The rule is stored with
  its calendar (`cal: 'bs' | 'ad'`) so switching the app calendar never moves
  a saved bill. Unit-tested over 2082-2084 BS.
- **Reminders:** a second channel "Bill reminders" in `Reminders`, one pending
  notification per active bill (its next unpaid due), rescheduled on start,
  resume, bill change, Mark paid and sync merge (same diff-based refresh as
  loans). Title "Internet due tomorrow", body "रू 1,500 · Bank". Private: a locked
  phone shows only "Contents hidden", not the bill or the amount; with Hide amounts on the body leaves the amount out. Tapping it
  opens Plan > Bills with that bill highlighted. Exact alarms when allowed,
  inexact otherwise (as loans). The Bills segment shows a quiet row
  "Reminders may arrive late · Allow" only while exact alarms are denied.
- **After a restart:** add the plugin's own `ScheduledNotificationBootReceiver`
  and `RECEIVE_BOOT_COMPLETED` to the manifest so loan and bill reminders
  survive a reboot. No new dependency (it ships in
  `flutter_local_notifications`). **Decided (B):** add the boot
  permission.
- No notification action buttons (Mark paid from the shade would need a
  background isolate writing the database; left out on purpose).

### 3. Safe to spend (release 1)

One number on Home: what you can still spend **per day** for the rest of the
period without breaking your plan.

- **Rule** (period = the app calendar's month, active Account):
  `plan = sum of category budgets`;
  `left = plan − spent this period − unpaid bills still due this period`;
  `per day = left this morning / days left including today`, rounded down to
  the whole currency unit. "Left this morning" adds back today's everyday
  spend (bill payments excluded), so the figure stays the same all day,
  equals the Today card's allowance, and paying a bill never moves it.
  Paid bills are already in "spent"; a bill is never counted twice. Below
  zero the card says "रू 2,300 over plan" in the expense colour, per day
  hidden. Pure function `computeSafeToSpend` in `lib/plan_math.dart`, whole
  paisa (`moneyCents`), unit-tested.
- **Card** (new Home section "Safe to spend", default on, placed right under
  the money bar; Edit Home can hide or move it): caption "Safe to spend",
  hero `RollingAmount` "रू 1,240" with "/ day" muted, then one 8dp
  `MeterFill` bar of the plan split into spent (expense) · bills reserved
  (warn, hatched) · left (track), and one caption line
  "रू 14,880 left this month · रू 4,500 in bills". Tap opens Plan.
- **No budgets:** the card shows "Set a monthly plan" / "Give categories a
  budget and Dhadda works out a daily amount." / "Add budget" (`EmptyState`
  inline), never a fake number.
- **Today and Forecast agree with it:** Today's daily allowance becomes the
  safe per-day figure as of this morning (spend before today, bills
  included), so the two cards never show different allowances. Forecast keeps
  its projection and compares it with `plan` as today.
- Hide amounts masks the hero and caption; the bar shape stays.

**Decided (C):** plan = budgets only.

### 4. Spending calendar (release 2)

- **Insights card "Calendar"**, shown for single-month periods (Month, Last
  month, a custom range inside one month); off for longer periods like
  Monthly rhythm. Default on.
- A month grid in the app calendar: weekday row S M T W T F S (week starts
  on Sunday, as Nepali calendars do), BS months start on their real weekday
  and have their real 29-32 days. Each 44dp cell: day number; a fill tint
  of the accent in four steps by that day's spend relative to the month's
  busiest day (no colour for zero spend, so no-spend days read as blank);
  a 5dp warn dot in the cell's top-right corner when a bill is due; today outlined; future
  days in `text3`. The AD date is the small caption under the BS number when
  in BS mode (decided, D).
- Under the grid: a one-line legend "Less ▢▢▢▢ More · ● Bill due" and the
  selected day's line "Poush 9 · Wed · रू 2,340 · 4 entries" with a chevron.
  Tap a day selects it (accent ring glides between cells); tap the line opens
  History filtered to that day (`HistoryDayRequest`).
- Masked: tints stay, the line says "रू ••••".
- Pure `calendarMonthCells(period, txns, bills)` in `lib/plan_math.dart`,
  unit-tested against `bs_data.dart` (Poush 2083: 30 days from Wednesday
  16 Dec 2026; Mangsir 2083: 29 days from Tuesday; Asar 2083: 32 days).

### 5. Savings goals (release 2)

- **Goals segment:** one card per goal: 48dp ring (`MeterFill` style, fills
  once), name, "रू 32,000 of रू 80,000", caption "रू 12,000 / month ·
  by Chaitra 2083" (or "No date" / "Reached"). Tap opens the goal page.
- **Goal page** (pushed): hero ring + saved amount, target, date, then
  "Add money" and "Take out" tonal pills, then the history of moves (date,
  note, amount) with swipe to delete + Undo.
- **Add money** sheet (`FormSheetShell`): amount box, date, note. When the
  goal is reached: the ring completes, the saved check plays, one
  `Haptics.confirm()`, caption "Reached". No confetti.
- **Money rule:** goal moves are **not** expenses or income. They never change
  Spent, Income, budgets, Safe to spend or widgets (as groups do not). They
  are a private tally of money you set aside elsewhere.
- New / Edit goal on the shared sheet: name, icon and colour (Icons|Emoji as
  events), target, optional target date (app calendar picker), Account.
- **Decided (E):** Safe to spend does not subtract a goal's monthly need.

### 6. Period review (release 3)

- **Review page** (pushed), for one finished period of the app calendar,
  active Account. Title "Mangsir in review" (BS) / "November in review" (AD).
  Sections, each an `AppCard`:
  1. Spent, Income, Kept (income − spent) as the shared `StatStrip`, and
     "रू 3,100 less than Kartik" with the comparison line already on Home.
  2. Against plan: "Within plan in 6 of 8 budgets", the two that went over.
  3. Top three categories with their change vs the period before.
  4. Bills: "7 of 8 paid on time".
  5. Goals: "रू 12,000 set aside · Phone reached".
  6. Days: no-spend days, biggest day (tap opens History on that day).
  Share as PNG through the existing insight report renderer (masked when
  Hide amounts is on).
- **Home card:** during the first 7 days of a new period a compact card
  "Mangsir in review · Kept रू 8,400" sits under the money bar; tap opens the
  page; × dismisses it for that period (stored per device, never synced).
- **Insights:** in Last month, a "Review" `SectionHeaderAction` on Summary.
- **Optional notification** "Your Mangsir review is ready" on day 1 at 9:00,
  Settings switch "Monthly review" (Home section), off by default (decided, F).
- Built only from existing data (`computeInsightData` for the period plus
  bills and goals); nothing new is stored except the dismissed period.

## Data model (backward-compatible)

Drift schema v13 -> **v14** (release 1) and **v15** (release 2), guarded
`_ensureColumns` / create-if-missing, idempotent and resumable like v1-v13.

| Version | Change | Notes |
|---|---|---|
| v14 | table `bills`: `id`, `ledgerId`, `name`, `amount` REAL, `categoryId`, `mode`, `accountId`, `repeat` (`month`, `quarter`, `year`, `week`, `once`), `cal` (`ad`/`bs`), `anchor` (date string `yyyy-mm-dd` in its calendar), `remindDays` (-1 off, 0, 1, 3, 7), `remindMinute` (540), `active`, `createdAt`, `rev`, `revBy` | synced |
| v14 | `transactions.billId` (nullable), `transactions.billDue` (nullable `yyyy-mm-dd`, the due date it paid) | paid state is derived from entries, so delete + Undo and sync stay right; no "lastPaid" field to drift |
| v14 | skipped cycles: setting-free, stored on the bill as `skips` (JSON list of due dates, max 12 kept) | synced with the bill |
| v15 | table `goals`: `id`, `ledgerId`, `name`, `iconType`, `iconValue`, `color`, `target`, `targetDate` (nullable), `createdAt`, `archived`, `rev`, `revBy` | synced |
| v15 | table `goal_moves`: `id`, `goalId`, `amount` (negative = take out), `date`, `note`, `rev`, `revBy` | synced |

- **Snapshots/backups:** stay format v2 (`kSnapshotVersion = 2`) with new
  optional keys `bills`, `goals`, `goalMoves`, and `billId` / `billDue` on a
  transaction written only when set (as `Loan.splitOf`). An older app reading
  a new backup ignores the unknown keys (to be **verified by a test** before
  shipping); a new app reading an old backup gets empty lists.
- **Sync v2:** new record types `bill`, `goal`, `goalMove`; older peers skip
  them. Tombstones as other records. `onBillsChanged` refreshes reminders
  after a merge, as `onLoansChanged`.
- **Settings blob:** `reviewDismissed` (period key), `reviewNotify` (bool),
  per device, never in snapshots.
- **Domain rule:** a bill has both an Account (`ledgerId`) and a Payment
  (`mode`/`accountId`), like an entry. Never conflated.

## Tests

- Unit: `computeSafeToSpend` (no budgets, paid bill not counted twice,
  overdue bill, over plan, last day of period, BS month of 29 and 32 days);
  bill due-date rules (BS clamp to last day, yearly on Chaitra 30, weekly,
  once, skips, calendar stored with the bill); `calendarMonthCells` (BS
  first weekday and length for 2082-2084 from `bs_data.dart`, tint steps);
  goal monthly need and reached; review figures.
- Migration test v13 -> v14 -> v15 on a seeded file (also part of Phase 5).
- Backup round-trip: new keys out and in; an old-format file in; new file
  read by the old reader ignores extras.
- Sync v2: bill/goal records merge, tombstones, unknown-type skip.
- Widget: Plan page segments, Mark paid + Undo, Safe to spend card states
  (normal, over, no budgets, masked), calendar selection, goal reached.
- Reminders: scheduling picks the next unpaid due and the right moment
  (pure function, no plugin), masked body.
- a11y: `androidTapTargetGuideline`, `labeledTapTargetGuideline`, contrast,
  no overflow at 2x text on Plan, the Home card, the calendar card, Review.
- `header_consistency_test` and `spacing_rhythm_test` extended to Plan.

## Web parity (`design/PARITY.md` rows, same task)

| Feature | Web |
|---|---|
| Safe to spend on Home | web pending (needs `plan_math` port; read-only figure) |
| Plan: Budgets | web pending (web already edits category budgets? verify) |
| Bills list, Mark paid, New/Edit bill | web pending; bills travel in the LAN payload from release 1 so the web can list them read-only first |
| Bill reminders | phone only (notifications live on the phone) |
| Spending calendar | web pending (Insights card) |
| Goals and moves | web pending; read-only list first |
| Period review | web pending; share PNG phone only |

## Releases

| Release | Version | Content | Schema |
|---|---|---|---|
| 3.1 | 1.10.0 | Plan page, Budgets segment, Bills + reminders + boot receiver, Safe to spend (Home), Today/Forecast agree | v14 |
| 3.2 | 1.11.0 | Spending calendar (Insights), Savings goals | v15 |
| 3.3 | 1.12.0 | Period review (Home card, page, Insights action, optional notification) | none |

Each release: one Sonnet worker per step, Opus review, targeted tests while
working, one full `flutter test` + `flutter analyze --no-fatal-infos` +
`python scripts/sync_tokens.py --check` at the end, one arm64 profile build
and one phone test on the Redmi Note 13 (owner taps), What's new notes, docs
(`PROJECT_CONTEXT.md`, `DESIGN_SYSTEM.md`, `CHANGELOG.md`, `PARITY.md`,
`SESSION_LOG.md`). The smoothness gate applies to Home (new card) and Plan.

## Left out on purpose

Bank or SMS-driven bill detection (Phase 4 may suggest bills from SMS),
notification action buttons, challenges, envelopes, rollover budgets,
net worth and balances, shared goals, cloud anything, any new dependency.

## Owner decisions (approved as proposed, 2026-12-22)

- **A** Plan is a page pushed from Home, not a fifth tab.
- **B** Add `RECEIVE_BOOT_COMPLETED` so reminders survive a restart.
- **C** Safe to spend uses budgets only.
- **D** In BS mode calendar cells show the AD day as a small caption.
- **E** Goals stay outside Safe to spend.
- **F** Monthly review notification: a Settings switch, off by default.
- **G** Open: the branch for Phase 3. The owner creates or switches it.
