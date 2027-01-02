# Unreachable code inventory (code-verified, 2026-11-30)

This lists code that is **not reachable from the live app** as of branch
`fix/post-cleanup-tests`. Nothing here was deleted — the owner will decide what
to archive. `archive/**` is reference only and is **not** counted as a live
reference. Evidence is grep/import-graph based; line numbers are from this
checkout.

Navigation in `lib/main.dart` is a fixed four-tab `IndexedStack` plus direct
`Navigator.push` calls (`:454-532`). There is **no** `pushNamed`,
`onGenerateRoute` or GoRouter path anywhere in `lib`, so a screen with no
importer/push site cannot be opened. Method channels found are only
`expense/brightness`, `expense/scroll_capture`, `expense/long_screenshot`,
`expense/widget_picker`, `expense/widget`, `expense/widget_actions`,
`expense/sms`, `expense/perm`, `expense/mdns`, `expense/host_service` — none
targets a screen below.

## 1. Whole files with no live entry point

### `lib/screens/category_entries_screen.dart` — `CategoryEntriesScreen` (:16) — **removed in Phase 6 (2026-12-10)**
- **Why unreachable:** its only importer and only push site are inside the dead
  History `_categoryCard` / `_categoriesBody` path (section 2).
- **Evidence:** case-sensitive grep repo-wide gives three hits — the class and
  constructor in the file itself, and `history_screen.dart:1538`
  (`Navigator.push(... CategoryEntriesScreen(category: category))`) inside
  `_categoryCard` (:1520-1600), which is called only by `_categoriesBody`
  (:1447-1518). No test references it (the old
  `test/category_drilldown_test.dart` was removed with owner approval).
- **Risk:** build-safe to remove together with the History import at
  `history_screen.dart:40`; `docs/history/SCAN_REPORT.md:113` still lists it as live and
  is stale.

### `lib/screens/web_access_screen.dart` — `WebAccessScreen` (:16)
- **Why unreachable:** no importer and no Settings row pushes it; cloud sync is
  shelved (`kEnableCloudSync = false`).
- **Evidence:** zero importers in the live import graph; grep finds only the
  class itself plus docs (`docs/history/SCAN_REPORT.md:121`,
  `docs/PROJECT_CONTEXT.md:177`, `docs/history/CLEANUP_PLAN.md:89`,
  `design/LAN_PLAN.md:186`). Settings → Data opens **Link to PC** only
  (`menu_screen.dart:405-413`).
- **Risk:** no test imports it; build-safe. Update the four docs above if
  removed.

### `lib/theme/category_palette.dart` — `CategoryPalette` (:22), `kCategoryColorKeys` (:11)
- **Why unreachable:** zero importers; only self-references.
- **Evidence:** case-sensitive grep for `CategoryPalette` matches only
  `category_palette.dart:22`; `kCategoryColorKeys` only `:11,52,84`. Do **not**
  confuse this with the live `AppColors.categoryPalette` in `lib/theme/palette.dart:94`
  (different symbol, lowercase `c`). The comment at `:45` ("Set by
  `AppTheme.build`") is stale — `app_theme.dart` never touches it.
- **Risk:** no tests; build-safe.

### `lib/widgets/glass.dart` — `GlassBox` (:7)
- **Why unreachable:** zero importers; only the class and its constructor exist.
- **Evidence:** case-sensitive grep finds `glass.dart:7,9`; all other mentions
  are historical docs/`archive/`.
- **Risk:** no tests; build-safe.

### `lib/sync/relay_client.dart` — `RelayClient` (:9)
- **Why unreachable:** no live caller; the two test imports are stale
  import-only references.
- **Evidence:** grep finds `relay_client.dart:9,11`, `test/relay_test.dart:2`
  and `test/sync_v2_e2e_test.dart:13`; neither test body uses the class.
  `archive/legacy-relay/` is reference only.
- **Risk:** removing the file requires deleting those two unused imports or
  `flutter test` will not compile.

### Legacy "Show on PC" host — `lib/sync/phone_host.dart`, `phone_host_io.dart`, `phone_host_stub.dart`
- **Why unreachable:** the conditional-export barrel has zero importers; no live
  screen starts the old host. The live host is `LanHostController` /
  `LanServer` (`main.dart:30,115` → `sync/lan_host.dart:14` →
  `use_on_computer_screen.dart`).
- **Evidence:** `phone_host.dart:4` is only
  `export 'phone_host_stub.dart' if (dart.library.io) 'phone_host_io.dart';`
  with no importers. `startPhoneHost`/`PhoneHostSession` appear only at their
  definitions (`phone_host_io.dart:16,20,146,380`, `phone_host_stub.dart:4,10`).
  The old call in `sync_screen.dart` described at `design/LAN_PLAN.md:147-149`
  is gone (current `sync_screen.dart:385-405` has no call).
  `docs/PROJECT_CONTEXT.md:269-271` still claims `phone_host_io.dart` serves
  `webapp/`; actual serving is `lan_server.dart:1029,1031`.
- **Risk:** **tests do use the IO implementation directly** —
  `test/log_privacy_test.dart:13,96-98` and
  `test/sync_v2_e2e_test.dart:12,147-149`. Removing all three breaks tests;
  it is a wider change than it looks.

### `lib/sync/cloud_sync.dart` — `kEnableCloudSync` (:20), `CloudSync` (:22)
- **Why unreachable at runtime:** compile-time disabled; its only UI driver is
  the unreachable `WebAccessScreen`.
- **Evidence:** `cloud_sync.dart:18-20` declares
  `const bool kEnableCloudSync = false;`; `main.dart:29` imports it but only
  constructs it under `if (kEnableCloudSync)` at `:160-168`, so later
  `_cloud?.dispose()` / `onResume()` / `stopForeground()` (`:330,348,354`) are
  null no-ops. `CloudSync.resolveWinner` is referenced only by
  `archive/legacy-sync/cloud_sync_test.dart` (archive, excluded).
- **Risk:** **tests instantiate it directly** — `test/pull_no_echo_test.dart:5,21`
  and `test/change_capture_test.dart:6,22` call `load()/attach()/startForeground()`.
  Removing it requires changing `main.dart:29` and those tests. Keep
  `ExpenseStore.cloudChangeHook` (`store.dart:71,881,...`): it is shared
  infrastructure used by `lan_store_adapter.dart:164`; note that no live code
  assigns the hook outside `cloud_sync.dart:77`, so its live invocations are
  currently null no-ops (UNVERIFIED whether intentional).

### `tool/build_embedded_web.dart`
- **Why obsolete:** it rebuilds/verifies `assets/webapp/`, which was archived to
  `archive/embedded-web-bundle/`; the phone host serves `webapp/` directly.
- **Evidence:** `tool/build_embedded_web.dart:28-34,110` targets
  `assets/webapp/`; `assets/` now holds only icons. `pubspec.yaml` declares
  `webapp/...` assets, **not** `assets/webapp/`. `lan_server.dart:1029,1031`
  loads `webapp/<name>`. `design/PARITY.md:66` calls the tool obsolete for this
  path. CI called it at `.github/workflows/build.yml:75,98` until Task 3.
- **Risk:** previously still invoked by CI; after Task 3 it has no caller.
  Removal is a tooling/docs change, not a runtime change (also check
  `docs/RELEASE.md:73,77-78,171-179`, `docs/REPRODUCIBILITY.md:58`,
  `fdroid/com.dhadda.expense.yml` — exact F-Droid lines UNVERIFIED).

### Legacy PWA files — `webapp/app.js`, `app.css`, `sync.js`, `config.js`, `tokens.css` — **archived to `archive/webapp-legacy/` (2026-12-11)** with `sw.js`, `boot.js`, `demo*.js`, `icons.svg`, `js/bs-date.test.html`; `_headers` rows removed
- **Why not loaded:** `webapp/index.html` loads only `lan-sync.js`, `js/*` and
  `css/*`; these legacy files are kept because `webapp/sw.js` precaches them and
  `webapp/_headers` names them (`webapp/README.md` says "Legacy files kept in
  place"). `boot.js`, `demo.js`, `demo-data.js` are not loaded and not in the
  `sw.js` precache (only `webapp/README.md` mentions them — UNVERIFIED for
  external tooling).
- **Risk:** removing them before updating `sw.js` / `_headers` breaks offline
  precache. `docs/history/CLEANUP_PLAN.md:84-87` recommends keeping and labelling them.

## 2. Dead members inside the live `lib/screens/history_screen.dart`

**Status: removed in Phase 6 (2026-12-10).** The whole table below plus
`_view` and the `_collapseT` guard was deleted, together with
`category_entries_screen.dart` and the now-unused imports. Kept as history.

**Root cause:** `_view` is declared and initialised to `'entries'` at `:165`
(`// entries | cats | projects (views kept, not shown)`) and the only other
assignment is `:292` (`_view = 'entries';`). Grep for `_view\s*=` returns only
those two assignments (plus reads at `:339,348,421,423,1680`). `'cats'` and
`'projects'` are never assigned, so the branch at `:421-425` never selects
them.

| Member | Lines | Why unreachable / evidence |
|---|---|---|
| `_categoriesBody` | 1447-1518 | Called only by the dead `_view == 'cats'` branch (`:424`). Calls `_addCategoryDialog` and `_categoryCard`. |
| `_categoryCard` | 1520-1600 | Called only by `_categoriesBody` (`:1506`); contains the only push of `CategoryEntriesScreen` (`:1536-1540`) and the only History use of `CategoryTile` (import `:25`). |
| `_projectsBody` | 1604-1650 | Called only by the dead `:425` branch. |
| `_eventCard` | 1652-1669 | Called only by `_projectsBody` (`:1644`). **Do not** remove `_customizeProject` (`:1720`) or `_confirmDeleteProject` (`:1726`) — those are live via `_eventGroup` (`:1382,1385`). |
| `_expandedTabEvents`, `_toggleTabEvent` | 183, 191-195 | Used only by dead `_eventCard` (`:1660-1661`). The live path uses `_collapsedDayEvents` / `_toggleDayEvent` (`:182,185-189,1379-1380`). |
| `_addProjectDialog` | 1717-1718 | Called only by `_projectsBody` (`:1613,1633`). |
| `_addCategoryDialog` | 1803-1829 | Called only by `_categoriesBody` (`:1457,1477`). |
| `_customizeCategory` | 1736-1769 | Called only by `_categoryCard` (`:1541`). |
| `_confirmDeleteCategory` | 1771-1801 | Called only by `_customizeCategory` (`:1759`). |
| `_pickDay` | 1700-1715 | Never called; explicitly suppressed with `// ignore: unused_element` at `:1699`. `showAppDatePicker` itself is live in other screens. |
| `_collapseT` guard | 339 | `if (_view != 'entries') return 0;` can never be true; the rest of `_collapseT` (`:340-341`) is live. |

**Structurally inert, not dead:** `_viewTransition` / `ValueKey(_view)`
(`:1673-1693`, called `:420`) is live, but the key is always `'entries'`, so its
"fade and rise when tabs change" animation can only fire on mount.

**Keep (not dead):** `_clearAll` (`:1101-1120`) is called from `_entriesEmpty`
(`:1286`).

No test asserts the dead History UI: grep of `test/**` for
`Categories & budgets`, `No events yet.`, `CategoryEntries`, `'cats'` and
`'projects'` gives no relevant hits. Removing the branch should be test-safe,
but re-run `flutter analyze --no-fatal-infos` for newly unused imports
(`SectionHeader` at `:39`, `CategoryTile` at `:25`, the
`category_entries_screen.dart` import at `:40`).

## 3. `SegmentedTabs` — live, not dead

`lib/widgets/segmented_tabs.dart` is **live**; it is used by `lent_screen.dart`
(`:30,357,751`), `add_screen.dart` (`:25,693`), `add_loan_screen.dart`
(`:20,197`), `split_bill_screen.dart` (`:15,338`),
`widgets/form/form_sections.dart` (`:11,353`), `account_switcher_sheet.dart`
(`:16,395`) and `account_avatar_sheet.dart` (`:21,204`), plus tests.

**History and Insights do not use it at all** — zero imports in either file.
Insights uses `AppFilterChip` and the live `HistoryMenuItem` / `showHistoryMenu`
from `lib/widgets/history_filter_bar.dart`.

`one_handed` wiring: `store.oneHanded` is read only by `lent_screen.dart`
(`:262,263,302`) and `menu_screen.dart` (`:311`). `history_screen.dart` has
**zero** `oneHanded` references, so one-handed mode has no effect on History.

## 4. Dead helpers in otherwise-live files

Each occurrence count below is 1 in `lib/** + test/** + tool/** +
integration_test/**` (declaration only):

- `appTrendMonthFull` — `lib/app_dates.dart:62` (`appMonthStr`, which it wraps, stays live).
- `appFiscalRange` — `lib/app_dates.dart:66-76`.
- `appFiscalSupported` — `lib/app_dates.dart:79`.
- `isValidRuleText` — `lib/category_rules.dart:71` (`normalizeRuleText` at `:68` is live).
- `confirmDeleteTxn` — `lib/widgets/delete.dart:8` (the live helper is `deleteWithUndo`; removing it may make the `format.dart` import at `:3` unused).
- `pageGutter` — `lib/widgets/page.dart:49-52` (`pageInsets` in the same file is live).

**Deliberate false positives:** `InsightPeriodInfo` (`lib/analytics.dart:84`),
`HomeSectionInfo` (`lib/home_layout.dart:19`) and the form widgets re-exported
by `lib/widgets/form/form.dart` are live through implicit member use or a
barrel. Generated `part` files (`app_db.g.dart`, `tokens.g.dart`) and
conditional platform imports (`*_io.dart` / `*_stub.dart`) also appear in naive
zero-importer scans but are live. `wifi_host.dart:3` **is** imported by
`sync_screen.dart:19` and `test/wifi_sync_e2e_test.dart:3`.

## 4b. Removed 2026-12-31, at the owner's word

- `lib/theme/category_palette.dart` and `lib/widgets/glass.dart` (no importer, no test).
- Members with no use in `lib`, tests or tools: `savingRate`, `previousBuckets`, `v2ready`, `accountsForPicker`,
  `resetSent`, `isLinked`, `markAnnounced`, `allPaid`, the unused popup, icon, radius and size constants, `yearTitle`.
- Packages: `fl_chart`, `wakelock_plus` (nothing imported them) and `flex_color_picker` (own `ColourPicker` now).
  `flutter_slidable` is a dev dependency: one test draws with it.
- Still here, reached only by tests: `phone_host*`, `wifi_host*`, `cloud_sync.dart`, `link_store.dart`,
  `lan_throttle.dart`, `http_limits.dart`, `session_pin.dart`, `mdns.dart`, `diagnostics.dart`,
  `repeat_suggestions.dart`. The release build leaves them out, so they cost the phone nothing.

## 5. Suggested order (owner decision only)

1. History dead methods + `category_entries_screen.dart` + its import.
2. `web_access_screen.dart`.
3. Small helpers in section 4.
4. `relay_client.dart` + its two stale test imports.
5. `cloud_sync.dart` **with** `main.dart` and the two tests.
6. `phone_host*` **with** the two tests and stale docs.
7. `build_embedded_web.dart` + docs as a deliberate tooling change.

Before any deletion: `flutter analyze --no-fatal-infos`, `flutter test`, then
`flutter build apk --debug`. Removing unreachable code is not a UI change, so
no token/web parity edit should be needed (UNVERIFIED by the owner).
