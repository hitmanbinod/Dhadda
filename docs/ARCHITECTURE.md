# Architecture

## `lib/` folder by folder

- **Root modules** — `main.dart` (app, `RootShell`, PIN gate, shortcuts),
  `store.dart` (the single global `ExpenseStore`, 4k lines: domain lists,
  settings, CRUD, revisions, import/export), `models.dart` (`Category`,
  `Account` = payment method, `Ledger` = account book, `Txn`, `Loan`, `Project`,
  `Snapshot`), `groups.dart`, `qr_cards.dart`, `receipts.dart`, `analytics.dart`,
  `insights.dart` / `insight_data.dart` / `insight_layout.dart`,
  `home_layout.dart`, `category_rules.dart`, `merchants.dart`,
  `repeat_suggestions.dart`, `app_dates.dart`, `format.dart`, `security.dart`,
  `app_shortcuts.dart`, `widget_bridge.dart`, `widget_picker_bridge.dart`,
  `qr_brightness.dart`, `version.dart`.
- **`calendar/`** — AD/BS date conversion for years 2070–2086; BS data after
  2084 is flagged estimated.
- **`data/`** — `domain_store.dart` (persistence boundary), `app_db.dart` +
  generated mapper (Drift schema v10), `drift_domain_store.dart` (SQLite,
  revisions/tombstones, atomic v2 apply), `prefs_domain_store.dart` (web/test
  fallback), `db_connection.dart`, `db_recovery.dart`, `test_env.dart`
  (each with `_io`/`_stub` variants).
- **`screens/`** — 32 screens: four tabs plus pushed routes and gates.
- **`sync/`** — 30 modules: v2 protocol, link/relay, LAN host + crypto + trust,
  direct WiFi, phone-host web server, mDNS, file/backup export-import, SMS,
  reminders, diagnostics, and the shelved cloud client.
- **`theme/`** — palette, typography, spacing/metrics, generated tokens,
  top-bar tokens, `app_theme.dart`, haptics.
- **`widgets/`** — shared components: chrome, cards, controls, avatars,
  account/payment glyphs, entry/event widgets, receipts, reports, and `form/`.

## Where state lives

One `ChangeNotifier` (`ExpenseStore`) is created in `main.dart` and provided to
the whole tree; screens use `context.watch/read`. `RootShell` owns short-lived
notifiers for cross-tab one-shot requests (`HistoryDayRequest`,
`HistorySearchRequest`, `LoanAddRequest`, `HomeMonthRequest`). `lanHost` is a
process-wide `ChangeNotifier` singleton. Navigation is imperative
`Navigator` + `IndexedStack` (no GoRouter).

## Data flow

```text
UI screen  ->  ExpenseStore (CRUD + settings + analytics)
           ->  DomainStore interface
                 |- DriftDomainStore -> app_flutter/dhadda.sqlite (phone)
                 '- PrefsDomainStore -> expense_*_v1 JSON (web/tests)
           ->  revisions/tombstones -> sync clients -> peer device / LAN browser
```

Analytics (`computeMonthlyAnalytics`, `computeInsightData`) are pure functions of
the store's lists and are cached by the store. The Android widgets do **not**
call Dart: `WidgetBridge.refresh()` writes snapshot labels into Flutter
SharedPreferences and week values into `HomeWidgetPreferences`; Kotlin
`WidgetData.kt` then reads the SQLite file read-only with raw SQL.

## Native Android (`android/app/src/main/kotlin/com/dhadda/expense/`)

`MainActivity.kt` (channels, week keys, quick actions), `DhaddaWidgets.kt` +
`WidgetData.kt` + `WeekChart.kt` (nine providers and data), `WidgetPickerBridge.kt`,
`AppShortcuts.kt`, `DhaddaHostService.kt` (LAN foreground service), `MdnsHelper.kt`,
`MediaBridge.kt`, `SmsBridge.kt`. Layouts are XML under `res/layout`; only the
tags allowed by `docs/WIDGET_RULES.md` may be used. The blue debug icon overlay
is in `src/debug/res`.

## Sync flow

1. A local change increments a record revision and writes the record plus a
   tombstone (for deletes) through `applyV2`.
2. `LinkEngine` / direct WiFi / LAN host serialise only records the peer is
   allowed to see.
3. The peer merges by `(rev, deviceId)`; clocks are never used to decide.
4. LAN "Use on computer" adds a pairing step: 6-digit code + QR, approval,
   then session-only or 30-day trust. Web crypto (`webapp/lan-crypto.js`)
   mirrors `lib/sync/lan_crypto.dart` and is tested with
   `design/test-vectors/lan.json`.

Shelved cloud code (`lib/sync/cloud_sync.dart`, `archive/cloudflare-sync/`)
is disabled by `kEnableCloudSync = false`.

## `webapp/` flow

`index.html` loads classic scripts plus ES modules; `js/router.js` dispatches
hash routes to `js/pages/{home,history,insights,lent}.js`; `js/shell.js` owns the
shell and events; `lan-sync.js` + `lan-crypto.js` talk to the phone. The PWA
reads the same `expense_*_v1` keys when used locally and writes through LAN when
paired. It is served by `lib/sync/lan_server.dart` from the APK assets declared
in `pubspec.yaml` — **do not rename these paths**. Legacy single-file scripts
remain for the service worker; see `webapp/README.md`.
