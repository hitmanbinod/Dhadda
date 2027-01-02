# Phase 1 — Read-only repository scan

> Paths in this report describe the repository **before** the Phase 3 cleanup.
> Current locations are listed in `docs/history/CLEANUP_PLAN.md` and `archive/README.md`.

Date: 2026-11-29. Branch during scan: `ledger-tab` (HEAD moved from `ab4b5fc` to
`1dfc6c4` while the scan was running — another session committed
`1dfc6c4 chips: rebuild filter chips as one AppFilterChip`). Working tree at the
end of the scan: clean except three untracked items listed in section 5.

This file is the only file created in Phase 1. No source, UI, config or git state
was changed by the scan itself (only analysis/build caches were written).

## Safety observations before any cleanup

- `git status` at the start showed 14 modified tracked files, 1 staged deletion
  (`lib/widgets/app_chip.dart`), 1 stash and 9 untracked paths. A concurrent
  session committed that work as `1dfc6c4` during the scan. **Do not assume the
  tree stays still between phases.**
- `git stash list` → `stash@{0}: On widgets-v2: wip: top-bar redesign before
  design-refinement` (12 files, ~1,427 insertions / 852 deletions, includes
  `lib/main.dart`, four screens, `collapsing_top_bar.dart`, `top_bar_tokens.dart`,
  `webapp/config.js`). It is not lost and must not be dropped.
- A second worktree exists at
  `C:\Users\obino\.local\share\opencode\worktree\cbe975\sunny-meadow` on branch
  `topbar-oneui` (clean). Its single commit `237c79f` is **not** in `ledger-tab`
  and changes UI structure (~1,410 insertions / 844 deletions across four
  screens and the top bar). Merging it would change behaviour/UI — out of scope
  for this cleanup unless explicitly approved.
- Secrets check on tracked files: no keystore, `key.properties`,
  `local.properties`, `.env`, API token or credential is tracked. Local-only
  `android/key.properties`, `android/local.properties` and
  `android/dhadda-release.jks` exist but are ignored by `android/.gitignore`.
- Disk: `build/` ≈ 4.84 GB (20,617 files), `.dart_tool/` ≈ 1.98 GB (1,408
  files). A byte-for-byte backup of the whole folder is ~6.8 GB; a practical
  backup should exclude ignored caches but include `.git` and every untracked
  path.

Baseline checks (measured on current HEAD `1dfc6c4`):
`flutter analyze --no-fatal-infos` → **28 infos, 0 errors, 0 warnings**;
`flutter build apk --debug` → **pass** (`build\app\outputs\flutter-apk\app-debug.apk`).
No install was performed. These are the numbers Phase 3 must not regress.

---

## a) Tech stack and structure

- **Android/Flutter app:** Flutter + Dart, Material 3, `provider` (`ChangeNotifier`),
  Drift/SQLite on device (`lib/data/app_db.dart`, schema v10) with a
  SharedPreferences fallback for web/tests, plus a plain SharedPreferences blob
  (`expense_meta_v1`) for settings. Native Kotlin layer in `android/` supplies
  home-screen widgets, LAN foreground service, mDNS, SMS, brightness and
  shortcuts. Package names: `com.dhadda.expense` (release) and
  `com.dhadda.expense.dev` (debug, blue icon). Version `1.5.1+8`.
- **Plain JS/CSS web app (`webapp/`):** offline-first PWA, hash router, four
  pages, LAN pairing with the phone, vendored crypto/QR libraries, service
  worker. This is the UI the phone hosts over LAN. It is independent of the
  Flutter-web shell.
- **Flutter-web shell (`web/`, `assets/webapp/`):** `flutter build web` output
  bundled in the APK and served by an older phone-host path; `assets/webapp/version.json`
  exists, freshness UNVERIFIED. `tool/build_embedded_web.dart` regenerates it.
- **Experimental web (`web-v2/`):** presentation-only prototype, tracked.
- **Server code:** `sync-server/` is a shelved Cloudflare Worker + D1 schema
  (ciphertext vault, 180-day tombstones); `server/serve-expense.cjs` is an older
  PC relay; `sync/` holds legacy sync test vectors/harness; `scripts/lan-*.mjs`
  are live cross-language LAN crypto checks.
- **Assets/scripts:** `assets/icon`, `assets/icons` (nav SVGs), `assets/webapp`,
  `design/screenshots`, `preview_shots`, six `scripts/*`, six `tool/*`.

## b) Folder tree (top level, 2–3 levels where useful)

| Path | What it is |
|---|---|
| `android/` | Native Android project: `app/src/main/kotlin/...` (widgets, hosts, bridges), `app/src/main/res` (layouts, drawables, `xml/shortcuts.xml`), `app/src/debug/res` (blue dev icon + shortcut overlay). Contains ignored `.gradle`/`.kotlin` caches. |
| `assets/` | `icon/` launcher art, `icons/` nav SVGs, `webapp/` embedded Flutter-web bundle (~45 files). |
| `backup/`, `qr_cards/`, `shots/`, `receipts/incoming/` | Empty local runtime folders (untracked). |
| `benchmark/` | One Dart performance harness (`store_bench_test.dart`). |
| `build/` | Ignored Flutter/Gradle build output (~4.84 GB). |
| `.dart_tool/` | Ignored Dart package/build cache (~1.98 GB). |
| `Chatgpt/` | Three large tracked handoff documents, including a duplicate `PROJECT_CONTEXT.md`. |
| `design/` | Design contract and references: `tokens.json`, `tokens.css`, `PARITY.md`, `DESIGN_SYSTEM.md`, LAN/cloud protocol docs, `reference/dhadda-mock.html`, `screenshots/`, `test-vectors/lan.json`. |
| `dhadda-design-pack/` | **Untracked** shelved HTML design mocks and an OpenCode prompt pack. |
| `docs/` | 26 tracked Markdown docs + `fonts/` (four font files). No `docs/PROJECT_CONTEXT.md` (master context is at the root). |
| `fastlane/`, `fdroid/` | Store metadata/changelogs and F-Droid config/scan simulator. |
| `files/` | **Untracked** three paste-ready Dart snippets (avatar field/character/photo menu). |
| `integration_test/`, `test/` | Integration tests; 111 unit/widget test files + `fixtures/phase0/` and untracked `goldens/`. |
| `lib/` | Dart app: root modules, `calendar/`, `data/`, `screens/` (32), `sync/` (30), `theme/`, `widgets/` (~60 + `form/`). |
| `preview_shots/` | Four tracked widget preview PNGs. |
| `scripts/` | `deploy-sync`, `deploy-web`, `lan-simulate.mjs`, `lan-vectors.mjs`, `sync-simulate`, `sync_tokens.py`. |
| `server/`, `sync/`, `sync-server/` | Legacy PC relay; legacy sync tests; shelved Cloudflare Worker/D1. |
| `web/` | Flutter-web HTML shell and icons used to generate `assets/webapp/`. |
| `web-v2/` | Tracked experimental lightweight web prototype. |
| `webapp/` | Active plain-JS PWA: `css/`, `js/`, `js/pages/`, `vendor/`, `index.html`, `sw.js`, pairing/LAN crypto files. |
| `windows/` | Flutter Windows desktop scaffold (not shipped). |
| Root files | `AGENTS.md` (session rules), `README.md`, `PROJECT_CONTEXT.md` (master, 86 KB), `PROJECT_GUIDE.md`, `PROJECT_STATUS.md`, `SPACING_REPORT.md`, `Dhadda_Ledger_Tab_Prompt.md` (untracked task prompt), `pubspec.yaml`/`.lock`, `analysis_options.yaml`, `.gitignore`, `.fvmrc`, `.metadata`, `LICENSE`, `package-lock.json` (92 B). |

## c) Features that actually exist in code today

Navigation is four tabs in `lib/main.dart` (`RootShell`): **Home, History,
Insights, Ledger**. Settings is a pushed route; Add is a pushed route.

| Screen / feature | Source | What it really does |
|---|---|---|
| Home | `lib/screens/home_screen.dart` | Month pager (AD/BS), hide-balance eye, Stats, By-category breakdown, Budgets, Events, Recent, Today ring, Daily rhythm, Forecast; order/visibility from `lib/home_layout.dart`. Header: avatar → Settings, bank glyph → account switcher, three-dots → Home menu. |
| History | `lib/screens/history_screen.dart` | Search, pill filters (date/type/category/payment/event/account/sort), custom range dialog, collapsing header, per-day grouping, CSV export, drill-down, tap → entry details. Dead code: `_categoriesBody`/`_projectsBody` unreachable; `_pickDay` ignored. |
| Insights | `lib/screens/insights_screen.dart`, `lib/insight_data.dart`, `lib/insight_layout.dart` | Pinned filter pills, 18 switchable cards, Customize screen, chart painters, masked PNG/A4 PDF share report. |
| Ledger (formerly Lent) | `lib/screens/lent_screen.dart` | Three segments: Loans (lent/borrowed, pending/settled/all, reminders, top-ups/repayments), Groups (split bills, settle up), Events (`Project` pots). Three-dots → QR cards; + follows segment. |
| Add / edit expense | `lib/screens/add_screen.dart` | Expense/Income, amount, category grid (drag reorder), merchant suggestions, note, date/time, receipt photos, **Account (ledger) picker** and **Payment tiles**, auto-category suggestion, pinned Save. |
| Entry details | `lib/screens/entry_details_screen.dart` | Read-only detail, Edit/Delete+Undo, receipt viewer; "Share" and "Split expense" are placeholders ("Coming soon"). |
| Settings | `lib/screens/settings_screen.dart` → `menu_screen.dart` | Avatar/name, theme/accent/Material You, AD/BS calendar, hide balance, one-handed mode, Edit Home, widgets picker, currency, payment methods, auto-category rules, PIN/biometric, Use on computer, receipts usage, backups/import/export, sync, SMS import, About, Erase all. |
| Payment methods | `lib/screens/accounts_screen.dart` | Cash/Bank/Card/E-wallet + custom, reorder, archive, merge, guarded delete; hold no balance. |
| Auto-category rules | `lib/screens/category_rules_screen.dart` | Ordered note→category rules with live test field; phone-local. |
| Edit Home / Edit Insights | `edit_home_screen.dart`, `edit_insights_screen.dart` | Drag reorder + visibility, reset defaults. |
| Category entries | `lib/screens/category_entries_screen.dart` | All entries in one category, stats, tap/swipe actions. |
| Add loan / Groups / Split bill / Group detail | `add_loan_screen.dart`, `new_group_screen.dart`, `split_bill_screen.dart`, `group_detail_screen.dart` | Loan form with reminders; group members and equal/exact/percent splits; simplified settle-up. Groups are local-only and never affect Home/History/Insights totals or sync. |
| QR cards | `qr_cards_screen.dart`, `qr_card_editor_screen.dart`, `qr_card_viewer_screen.dart` | Phone-local QR images, one pinned, gallery pick, brightness boost in viewer, "Show QR" launcher shortcut. Images stay app-private; only paths are backed up. |
| Sync | `lib/screens/sync_screen.dart` | Record-level v2 merge (LWW by revision, device id tie-break), link/relay codes, direct WiFi PIN sync, 5 rolling local backups, file export/import (optional encrypted). |
| Use on computer | `lib/screens/use_on_computer_screen.dart` | Phone-hosted LAN server, 6-digit pairing code + QR, approve pending computer, session-only or 30-day trust, trusted-device list. |
| Widgets | `lib/screens/widget_picker_screen.dart` + nine Android providers | In-app pin request and four launcher shortcuts (Add expense, Link to PC, Widgets, Show QR). |
| Lock / DB recovery | `lock_screen.dart`, `database_problem_screen.dart` | PIN pad with throttle + biometric fast path; SQLite failure quarantine with retry or fresh start. |
| Unreachable | `lib/screens/web_access_screen.dart` | Cloud-vault pairing UI; `CloudSync` is behind `kEnableCloudSync = false`. No Settings row opens it. |

**Domain rule (implemented, not pending):** `Ledger` (`lib/models.dart`) =
whose books an entry belongs to (Personal/Business/custom; `Txn.ledgerId`,
`Loan.ledgerId`). `Account` (legacy class name) = payment method
(`cash|bank|card|ewallet`; `Txn.mode` + `Txn.accountId`). They must never be
conflated; code classes are deliberately not renamed yet.

## d) Design system actually used

- **Generated tokens:** `design/tokens.json` → `scripts/sync_tokens.py` →
  `lib/theme/tokens.g.dart` (`DesignTokens`) + `design/tokens.css`. Semantic
  roles in `lib/theme/palette.dart` (`AppColors extends ThemeExtension`).
  Dark: bg `#0B100F`, surface `#121A18`, accent `#7BDCC0`, expense `#F2A092`,
  income `#8FD3A9`, warn `#E9C27A`, lent `#A9A6F0`. Light: bg `#F5F3EE`,
  surface `#FFFFFF`, accent `#0E8C76`, expense `#B84B3C`, income `#23784A`,
  warn `#8A6411`, lent `#5B57C9`. Eight fixed category colours.
- **Hand-written metrics:** `lib/theme/app_spacing.dart` (page 20, section 24,
  header-to-title 24, popup row 48, etc.) and `lib/theme/tokens.dart`
  (`Spacing` 4/8/12/16/24/40, `Radii` 10/18/20/24, `Sizes` min tap 48).
  `lib/theme/top_bar_tokens.dart` sets the collapsing bar (expanded 156,
  collapsed 56). Local `_Metrics` exist in Insights and some widgets.
- **Typography:** `lib/theme/typography.dart` (`AppType`): largeTitle 34/700,
  heroAmount 56/700, sectionTitle 20/600, title 17/600, body 16/400,
  amount 15/600 tabular, caption 13/400, navLabel 11/600. Active filter labels
  are w400 because this device has no real w600 Roboto face (fake-bold halo).
- **Icons:** `kIconChoices` and 40 named account glyphs in `lib/models.dart`,
  outlined at 1.75dp; `lib/widgets/payment_icon.dart` for payment methods;
  `lib/widgets/menu_icons.dart` for menu rows; nav SVGs in `assets/icons/`.
  Account icons must not use the accent colour (neutral glyph + accent-only
  selection tint/label).
- **Components:** `AppCard` (20dp radius, no elevation), `AppPopupMenu`/
  `AppPopupPanel`/`PopupMenuRow` (content-hugging card, 48dp rows, no tick on
  selected item — accent label/tint marks selection), `AppFilterChip` (36dp,
  radius 18, 8dp gap, flat tint, no shadow), `SegmentedTabs`, `AccountAvatarButton`,
  `FloatingBottomBar` (capsule + round Add), `AppScreen`/`CollapsingTopBar`
  (One UI style, fades trailing header at 50% collapse), `FormScaffold` +
  pinned save bar.
- **Light/dark:** `themeMode` persisted in `expense_meta_v1`; `AppTheme.build`
  supplies both themes from one seed; dynamic Material You seed on Android 12+.
- **Web mirroring:** documented in `design/PARITY.md`, but the active PWA loads
  hand-written `webapp/css/tokens.css`, which differs from generated
  `design/tokens.css`; `web-v2/tokens.css` is a third variant. Several rows are
  marked "web pending". Visual references: `design/reference/dhadda-mock.html`,
  `design/screenshots/`, `preview_shots/`, `docs/*preview.html`.

## e) Clutter inventory

**Group 1 — DEFINITELY junk (all ignored/untracked; nothing tracked to delete):**
`build/` (4.84 GB), `.dart_tool/` (1.98 GB), `android/.gradle/`,
`android/.kotlin/errors/*.log` (0-byte), `.wrangler/`, `sync-server/.wrangler/`,
`windows/flutter/ephemeral/`, `server/serve-expense.crash.log` (ignored),
empty `backup/`, `qr_cards/`, `shots/`, `receipts/incoming/`.
`assets/webapp/flutter_service_worker.js` is a 0-byte *tracked* file — do not
delete without approval because it is part of the generated bundle.

**Group 2 — PROBABLY unused (tracked unless noted):**
`webapp/app.js` + `app.css` (old single-file app, not loaded by `index.html`,
still precached by `sw.js`), `webapp/boot.js`, `demo.js`, `demo-data.js`,
root `webapp/tokens.css` (generator header stale), `webapp/config.js`
(placeholder URL, rewritten at deploy), `web-v2/`, `sync-server/` (shelved
cloud), `server/serve-expense.cjs`, `sync/test-web.mjs` + `test-vectors.json`,
`Chatgpt/` (duplicate context doc), `design/screenshots/`, `preview_shots/`,
`docs/fonts/`, `lib/screens/web_access_screen.dart` (unreachable), dead History
views, entry-details "Coming soon" actions, `Dhadda_Ledger_Tab_Prompt.md`
(untracked), `dhadda-design-pack/` (untracked), `files/` (untracked),
untracked `test/goldens/*.png`.

**Group 3 — KEEP BUT MISPLACED:**
`dhadda-design-pack/design/*.html` + `docs/OPENCODE_PROMPTS.md` (its own doc
says these belong under `design/`); `files/*.dart` (paste-ready snippets);
`Chatgpt/PROJECT_CONTEXT.md` (duplicate of root master doc);
`Dhadda_Ledger_Tab_Prompt.md` (task prompt → `docs/`); `docs/fonts/` (binary
fonts in docs); four root `.md` context/guide/status docs that belong in
`docs/` (moves must update AGENTS.md §2 references).

**Group 4 — UNSURE:**
Whether `webapp/app.js` is deliberately kept for later work (docs/DECISIONS.md
says yes) or abandoned; whether `sync-server/` is live future work or shelved;
whether `assets/webapp/` matches app version `1.5.1+8`; purpose of the 92-byte
root `package-lock.json`; whether to keep the `topbar-oneui` UI commit and LAN
sync commits unmerged (they change behaviour).

## f) Git state

- Remote exists: `origin https://github.com/hitmanbinod/Dhadda.git`.
  `origin/master` is **stale at `2afcd8f` (2026-11-13)**, same as local `master`.
- No branch is merged into `master`; all local feature branches are ahead of it
  on the same base. Oldest→newest containment chain:
  `master (2afcd8f) → ui-refine (14 commits) → round2 (36) → web-parity (56) →
  web-v2 (61) → widgets-v2 (119) → sync (70) → lan-sync (84)`, and
  `sync → design-refinement (233) → ledger-tab (248, current)`.
  `topbar-oneui (87)` branches from `sync`, not from `ledger-tab`.
- Unique work **not** in `ledger-tab`:
  - `lan-sync` (5 commits: `ff9255c` accept LAN addresses/prefer Wi‑Fi,
    `a3b9c2e` receiver export flag, `7e88e2e` CSP/revisions/trusted hello/poll,
    `d10bab6` web pairing input/QR size, `e60b1f8` 6-digit numeric codes).
    Changes pairing behaviour and web/Dart crypto — **behaviour change**.
  - `topbar-oneui` (1 commit `237c79f`, shared One UI collapsing top bar on
    four screens) — **UI change**, and it lives in a second worktree.
  - Everything else is an ancestor of `ledger-tab` (no unique commits), though
    file contents differ because later commits replaced them.
- `web-parity`, `web-v2`, `widgets-v2`, `sync`, `round2`, `ui-refine` add no
  commits beyond `ledger-tab`; merging them into `ledger-tab` would be a no-op.
- Branch tips that differ from their remote counterpart: `origin/topbar-oneui`
  is `78890dd` (local is `237c79f`), `origin/widgets-v2` is `af0a92f` (local is
  `743583e`), `origin/lan-sync` is `d10bab6` (local `e60b1f8`). Other local
  branches have no upstream configured. No local branch is currently tracking
  `master`.
- Worktrees: main folder (`ledger-tab`) and
  `C:\Users\obino\.local\share\opencode\worktree\cbe975\sunny-meadow`
  (`topbar-oneui`, clean).
- Tag: `v1.4.0` only. No `backup-before-cleanup` tag yet.
- Eight widget preview files exist on `lan-sync`, `sync`, `topbar-oneui`,
  `web-parity`, `web-v2` but not on `ledger-tab` (removed on a later branch).

## g) Documentation present and what is outdated

Present: root `AGENTS.md`, `README.md`, `PROJECT_CONTEXT.md`,
`PROJECT_GUIDE.md`, `PROJECT_STATUS.md`, `SPACING_REPORT.md`; 26 docs in `docs/`
(including `SESSION_LOG.md`, `DESIGN_STATUS.md`, `ACCOUNT_VS_PAYMENT_AUDIT.md`,
`WIDGETS_CATALOG.md`, `WIDGET_RULES.md`, `PARITY`-adjacent notes); 14 docs in
`design/`; 3 in `Chatgpt/`.

Specific drift to fix during the documentation phase:

| File | Stale statement | Reality |
|---|---|---|
| `AGENTS.md:7` | "Today the branch is `widgets-v2`" | `ledger-tab` |
| `AGENTS.md` §8 | People/Week widgets "planned" | both implemented and registered |
| `AGENTS.md` §9 | tokens feed web via `scripts/sync_tokens.py` | script writes `design/tokens.css` + Dart; PWA loads `webapp/css/tokens.css` |
| `PROJECT_STATUS.md:10` | "Branch: `round2` … nothing pushed" | `ledger-tab`; `origin` exists |
| `PROJECT_CONTEXT.md` (root, 86 KB) | generated 2026-09-06; version `1.3.1+2`; SharedPreferences-only persistence; 49 tests; 4 tabs Home/History/Lent/Menu | current `1.5.1+8`, Drift v10, 4 tabs Home/History/Insights/Ledger, 111 tests, groups/QR/LAN sync |
| `docs/history/DESIGN_STATUS.md:9` | last updated 2026-11-21, HEAD `dcf20b4`, branch `web-parity` | HEAD `1dfc6c4`, branch `ledger-tab` |
| `docs/history/ACCOUNT_VS_PAYMENT_AUDIT.md` | "no `Ledger` class … Not implemented", snapshot v1, DB v3 | `Ledger`/`ledgerId` implemented, snapshot v2, DB v10 |
| `design/PARITY.md:12` | last synced `9d822dc` (2026-11-26) | later UI commits exist; several rows "web pending" |
| `design/PARITY.md:14` | "Prompt 3 (branch `lan-sync`, in progress)" | `ledger-tab`; LAN mode is implemented |
| `design/WEB_RECON.md:9` | `index.html` loads `app.css`, `boot.js`, `demo.js`, root `tokens.css` | loads `css/*` and modular `js/*` |
| `docs/DECISIONS.md:36` | "no longer loads `lan-sync.js`" | `index.html` does load it as a module |
| `design/UI_TABS_GUIDE.md:5` | "current source … on branch `widgets-v2`" | `ledger-tab` |
| `docs/BASELINE.md`, `design/LAN_PLAN.md` | baseline `1.3.1+2` / `1.5.0+4` | `1.5.1+8` (historical snapshots — label them as such) |
| `design/WEB_V2_PHASE0.md` | "no plain-JS/CSS web implementation in the repository" | `webapp/` has 50 plain-JS files (true only at Phase 0) |

No `docs/PROJECT_CONTEXT.md` exists; the master context is the root file.

---

## Next step

Awaiting the owner's `approved` before Phase 2 (plan). No files have been moved,
deleted or archived; no safety tag, backup copy or branch has been created yet.
Per the standing project rules, all git mutations (safety commit, tag, backup,
`cleanup/organize` branch) are deferred to the start of Phase 2.
