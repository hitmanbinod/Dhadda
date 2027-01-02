# Dhadda

A minimal, offline-first, single-user expense tracker. No accounts, no cloud,
no ads, no fees — financial data stays on your phone unless you explicitly
export it. Android is the primary app; a phone-hosted browser UI lets you use
the same data on any computer on the same Wi‑Fi.

## Features

- Expense/income entry: amount, category, merchant, note, date/time, receipt
  photo, **Account** (whose books) and **Payment** method (how it was paid).
- Four tabs: **Home** (month dashboard), **History** (search, filters, CSV),
  **Insights** (customisable cards and PNG/PDF report), **Ledger** (loans,
  split-bill groups, events).
- Payment methods, auto-category rules, budgets, per-book accounts, events.
- Nine Android home-screen widgets and four launcher shortcuts.
- Privacy: 4-digit PIN + biometric unlock, hide-balance mode, opt-in SMS import.
- Sync: record-level merge, link/relay codes, direct WiFi PIN sync, and a
  phone-hosted LAN server ("Use on computer") with 6-digit pairing and
  30-day/session-only computer trust.
- Backups: local rolling snapshots, plain JSON export, optional encrypted
  export, CSV export, restore/import.
- Appearance: light/dark/system, 15 accents, Material You, AD/BS calendars,
  one-handed mode, customisable Home and Insights.

See [`docs/PROJECT_CONTEXT.md`](docs/PROJECT_CONTEXT.md) for the complete,
code-verified feature list and rules.

## Repository map

| Path | Purpose |
|---|---|
| `android/` | Native Android app, nine widget providers, shortcuts, blue debug icon overlay. |
| `lib/` | Flutter/Dart app: screens, widgets, state, data layer, sync, theme. |
| `test/`, `integration_test/` | Widget/unit tests and device-only integration tests. |
| `assets/` | Launcher art, nav SVGs, embedded Flutter-web bundle. |
| `webapp/` | The active plain-JS web PWA served by the phone. See `webapp/README.md`. |
| `web/` | Flutter-web HTML shell source. |
| `design/` | Design contract, tokens, mocks, screenshots and HTML previews. |
| `docs/` | All current documentation. Start with `PROJECT_CONTEXT.md`. |
| `scripts/`, `tool/` | Deploy/sync helpers and Dart/Python generators. |
| `fastlane/`, `fdroid/` | Release metadata for F-Droid and GitHub releases. |
| `archive/` | Old experiments and superseded docs. Reference only. |

## Build and run the Android app

Requires Flutter 3.47.2 (`.fvmrc`), JDK 17 and the Android SDK.

```text
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
```

Install the dev build on a connected phone:

```text
adb devices
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```

The debug build has package id `com.dhadda.expense.dev` and a **blue** icon.
The release build (`com.dhadda.expense`, red icon) is built with
`flutter build apk --release` and installed from `app-release.apk`; see
[`docs/RELEASE.md`](docs/RELEASE.md) for signing. Never ship the blue icon.

## Run the web UI

`webapp/` is static, so any static server works, for example:

```text
python -m http.server 8099 --directory webapp
```

Then open `http://localhost:8099`. To use it with your real data, start
**Settings → Use on computer** on the phone and pair with the 6-digit code.

## Documentation

- [`docs/PROJECT_CONTEXT.md`](docs/PROJECT_CONTEXT.md) — master context and rules.
- [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md) — colours, type, spacing, components.
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — code and data flow.
- [`docs/WORKFLOW.md`](docs/WORKFLOW.md) — how to work safely on this repo.
- [`docs/ROADMAP.md`](docs/ROADMAP.md), [`docs/DECISIONS.md`](docs/DECISIONS.md).

License: Apache-2.0. Distribution: GitHub releases; F-Droid is planned (`docs/FDROID_SUBMIT.md`).
