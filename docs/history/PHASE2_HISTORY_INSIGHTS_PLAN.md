# Phase 2, release 2: History + Insights pass (plan)

Owner approved the canvas on 2026-12-16 ("Approve and build"), after one round
of comments. Canvas: https://claude.ai/artifact/WP9F4WkGxRMxEbqYQSmGAQ (private
to the owner; mock source `build/mocks/history_insights.html`, not in git).
Branch `feat/history-insights` from `master` (`390f0fb`, 1.8.0). PennyWise is a
benchmark for ideas only (AGPL): no code, no Material 3 Expressive look.

## Intent

History and Insights read as one system with Home and Add: one shared widget
per kind of control, the same empty and loading behaviour, 48dp targets, names
for screen readers, no overflow at 2x text. Privacy works everywhere: the eye
hides every amount on every screen, and History, Insights and Ledger get the
eye in their header. Minimal but complete: nothing beyond the items below.

## Items

### History (`lib/screens/history_screen.dart`)

1. **Filter order and words.** Keep today's order, Account moves ahead of
   Event: This month, Type, Category, Payment, Account, Event. The type pill
   reads "Type" while inactive (was "All"). Menu rows "All types",
   "All categories", "All methods", "All accounts", "All events" (sentence
   case). "Custom Range" -> "Custom range" (History and Insights).
2. **Day totals.** A day whose items hold exactly one plain entry shows no
   day total (it only repeats the row). Two or more keep it. Days of only
   events already show none.
3. **Sort and clear buttons** in the search field: 48x48 hit area without
   changing the 44dp field (if that is impossible, report it, do not grow the
   field). While sort != newest, the sort icon is `colors.accent` (as the bar
   search icon with a query). Tooltip "Sort: Highest amount" etc.
4. **Day header semantics:** `Semantics(header: true)` with label
   "Today, minus रू 750" (masked when hidden).
5. **Export file name** follows the period shown: `dhadda-<period>.csv`
   (month: `dhadda-2026-12` in AD, `dhadda-2083-09` in BS; last month the
   same; FY `dhadda-fy-2083-84` / AD equivalent; all time `dhadda-all`;
   custom `dhadda-<from>-to-<to>` as yyyy-mm-dd).
6. **Loading:** `LoadingGate(loading: !store.loaded)` with quiet
   `LoadingBlock`s (strip 72dp/r20, then three day-label 14x90 + 64dp/r20
   card), as Home. Insights the same (summary block 260dp, card block 200dp).
7. Remove the unused `onOpenSync` parameter (Sync page is gone); fix callers.

### Insights (`lib/screens/insights_screen.dart`, `lib/insight_data.dart`)

8. **Cards are `AppCard`** (1dp border, `PressScale` when tappable), padding
   stays 20. Delete `_Card`, `_SoftTap`. `_SectionAction` -> shared
   `SectionHeaderAction` with `SectionHeader(minHeight: Sizes.minTap)` and the
   extra taken from the gaps (as Home's Recent) so titles keep the rhythm.
9. **Filter order** as History: Range, Type, Category, Payment, Account.
   Labels "Type" (inactive), "Category", "Payment"; Account shows the ledger
   name or "Account".
10. **Rolling numbers:** Spent, Income, Net, Per day use the shared
    `RollingAmount` (no cross-fade for these). Masked: plain hidden text.
11. **Where it went legend:** 48dp rows with hairlines between (indent to the
    text), as Home's category rows.
12. **How you pay:** the 8dp bar must render (today it is missing on screen;
    find why). Dots use the same calmed tone as the bar. The five colours move
    to `design/tokens.json` (`chart.payment1..5`), then
    `python scripts/sync_tokens.py`; no hex left in the screen. Rows 48dp,
    chevron, tap opens History filtered to that payment mode: add
    `HistoryDayRequest.openPayment(String mode)` and wire it in the shell like
    `openCategory`.
13. **Largest expenses:** rows are the shared `AppListRow` (category tile,
    note or category, "Dec 1 · Rent", red amount) inside `AppCard.group`.
14. **Money on loan:** "To receive" (`income`) / "To pay back" (`expense`), as
    Ledger. Done state message "Nothing to receive or pay back."
15. **Row cards** (`_rows`: top notes, merchants, income sources, accounts,
    events) lose the double inset: text on the card's 20dp edge, 48dp rows.
16. **Fact cards** become label/value rows in the same grouped card:
    No-spend days (`No-spend days` / `20`; `Longest streak` / `16 days`,
    singular "1 day"), Biggest day (`Tue, Dec 1` / amount), Loan ageing
    (person + caption "Lent Dec 2" / `14 days`). Weekday labels 12sp
    `textSecondary`.
17. **Recurring spends, finished:** expenses of the last 6 calendar months
    (app calendar, independent of the period pills, honours the Account
    filter), grouped by merchant, else note (trimmed, case-insensitive, shown
    as first seen); keep those present in 3 or more distinct months; value =
    total / months present; sort by value; top 5. Row: name + caption
    "5 of 6 months" / "रू 1,200 / mo". Section trailing "6 months" like Monthly
    rhythm. Hidden when none. Same data in the share report
    (`lib/widgets/insight_report.dart`). Unit-test the grouping.
18. **Empty states:** no entries in the account at all -> today's
    "No insights yet" card; entries exist but the filters match none ->
    `EmptyState` "No matches" / "Try another period or filter." /
    "Clear filters" (reset to the initial filters).
19. **Choose sections** sheet on the shared sheet chrome (`FormSheetShell` /
    `SheetStyle`: handle, 17/700 title, caption "Cards in the shared report",
    rows with switches, filled Done pill on the right). No Cancel: swipe down
    closes (keeps the old selection). Add an option to the shell if needed.
    Report error -> `AppSnackBar.show`.

### Privacy: hide amounts everywhere

20. One helper in `lib/format.dart`: `String moneyOrHidden(double v, bool hidden)`
    (sign added by callers as today). Every money figure honours
    `store.hideBalance`: History (strip via `StatStrip(masked:)`, rows, day
    totals, search results), `EventThreadCard` (header total, entry amounts;
    Home, History, Ledger), Home (By category amounts, Recent, Today, Daily
    rhythm, Forecast; percentages stay), Transaction details (hero, Split with
    rows, Your part), Insights (already), Ledger (already: check). Masked text
    keeps its colour. Home-screen widgets are out of scope.
21. **Header eye:** new shared `HideAmountsAction` (in `lib/widgets/`): a
    `TopBarAction`, `visibility_outlined` / `visibility_off_outlined`, tooltip
    "Hide amounts" / "Show amounts", toggles `store.setHideBalance`. On
    History, Insights, Ledger, left of the avatar (History: after the
    export/search slot; Insights: after Share; Ledger: after the menu). Home
    keeps its own eye beside Balance. `header_consistency_test` keeps passing
    (48dp apart, last on the 20dp edge).

### Accessibility test

22. New `test/history_insights_a11y_test.dart`: `androidTapTargetGuideline`,
    `labeledTapTargetGuideline`, `textContrastGuideline` on History and
    Insights in light and dark; no overflow at textScaler 2.0 for both.

## Left out (on purpose)

Bulk select and CSV import (Phase 4), spending calendar and new cards
(Phase 3), Edit Insights and other pushed screens, page titles in the
icon/emoji pickers (release 3), predictive back, new swipe actions, the full
web sweep, home-screen widgets honouring the eye.

## Web (parity rule)

Rows in `design/PARITY.md` for: filter order (web History menus follow the
same order: period, type, category, payment, account), hide amounts
everywhere + header eye (web pending unless the web already has a hide
toggle), Insights wording "To pay back" (change it if the web Insights loan
card says "To return"), Recurring spends (phone only card on the web list),
the rest "phone only" with reasons (touch targets, sheet chrome).

## Work order (one Sonnet worker; Opus reviews)

1. Items 20-21 (privacy, header eye) with tests.
2. History items 1-7.
3. Insights items 8-19 (17 with a unit test first).
4. Item 22, then fix what it finds.
5. Web + PARITY rows, tokens sync.
6. Targeted tests while working. Once at the end: `flutter analyze
   --no-fatal-infos`, full `flutter test` (known date failures: `bs_ui_test`,
   `form_batch2_test` Remind date), `python scripts/sync_tokens.py --check`.
7. Docs: `PROJECT_CONTEXT.md`, `DESIGN_SYSTEM.md`, `CHANGELOG.md`.

Commit per step with explicit paths. No new dependencies. No push, merge or
release without the owner.

## One build, one phone test (Redmi Note 13, `com.dhadda.expense.dev`)

`flutter build apk --profile --target-platform android-arm64`, then
`adb -s <serial> install -r build\app\outputs\flutter-apk\app-profile.apk`.

1. History: pill order, sort accent after picking Highest, single-entry day
   without total, export file name.
2. Eye in History, Insights and Ledger headers: one tap masks History rows,
   day totals, money bar, event cards, Home sections, Transaction details;
   tap again shows them.
3. Insights: bordered cards, rolling Spent on a period change, 48dp legend
   rows, How you pay bar and row tap to History, Largest expenses rows,
   "To pay back", Recurring spends, No matches with Clear filters, Choose
   sections sheet without Cancel.
4. Font size max: History and Insights without clipping.
