# Roadmap (based on code and existing notes — no invented features)

## Done

- Core app: expense/income entry, categories, budgets, events, payment methods,
  auto-category rules, Home/History/Insights/Ledger tabs, PIN + biometric.
- Persistence: SharedPreferences → Drift/SQLite migrations v1–v10; account
  books (`Ledger`) and payment methods (`Account`) kept separate; snapshot v2.
- Sync: record-level v2 merge, link relay, direct WiFi PIN sync, phone-hosted
  LAN "Use on computer" with 6-digit codes and trusted devices.
- Widgets: Today, Month, Lent, Quick add, Strip, Top spend, Recent, People,
  Week; in-app widget picker and four launcher shortcuts.
- Ledger tab: loans, groups/split bills, events; QR cards and Show QR shortcut.
- Web: plain-JS PWA in `webapp/`, phone-hosted over LAN; `web-v2` prototype
  was an experiment (now in `archive/`).
- Docs/tooling: F-Droid metadata, release/security/backup docs, token sync
  generator, widget checker, LAN vectors.
- Cleanup (2026-11-29): archived old experiments/docs, reorganised design
  references, rewrote the documentation set; no app behaviour changes.

## In progress / needs a decision

- **Web parity:** `design/PARITY.md` marks several standalone-PWA rows
  "web pending" (History chips/events, Insights, Add/Edit, avatars, menus).
  Flutter-web already shares the Android widgets. UNVERIFIED: which of these
  the owner wants ported.
- **`lan-sync` branch:** five commits beyond current work (Wi‑Fi-first URLs,
  6-digit pairing, trust/CSP/poll fixes). They change pairing behaviour and are
  **not merged**. Decide whether to adopt or keep as reference.
- **`topbar-oneui` branch/worktree:** one commit (`237c79f`) that puts a shared
  One UI collapsing top bar on four screens. It changes UI structure and is
  **not merged**. Decide whether to adopt or keep as reference.
- **Embedded `assets/webapp/` bundle:** its freshness against version
  `1.5.1+8` is UNVERIFIED (`dart tool/build_embedded_web.dart --check`).
- **Phone checks:** both dev and production widgets/pairing need a final manual
  check on the device after the cleanup; the owner does this.

## Planned (recorded in existing docs, not started here)

- Historical `docs/ROUND3_PLAN.md` and `docs/DESIGN_STATUS.md` list UI polish
  ideas; treat their branch/version references as historical and verify against
  code before acting on any item.
- Items listed as "web pending" in `design/PARITY.md`.
- No other features are claimed: if something is not in the code or in those
  documents, it is not on the roadmap.

## Branches (see `docs/SCAN_REPORT.md` for the full map)

`master` was stale at `2afcd8f`; the current work line ran through
`ui-refine → round2 → web-parity → web-v2 → widgets-v2 → sync`, then
`design-refinement → ledger-tab`. `lan-sync` and `topbar-oneui` diverge from
`sync` with unique behaviour/UI commits. Do not delete any branch or worktree
without the owner's approval.
