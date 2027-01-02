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

- Historical `docs/history/ROUND3_PLAN.md` and `docs/history/DESIGN_STATUS.md` list UI polish
  ideas; treat their branch/version references as historical and verify against
  code before acting on any item.
- Items listed as "web pending" in `design/PARITY.md`.
- The PennyWise benchmark programme below, agreed with the owner.
- No other features are claimed: if something is not in the code or in those
  documents, it is not on the roadmap.

## PennyWise benchmark programme (agreed 2026-12-11)

Goal: match or beat PennyWise (`sarim2000/pennywiseai-tracker`, AGPL v3) on
smoothness, polish and features while keeping Dhadda's own design language,
offline model and feature set. Borrow ideas, never code or its Material 3
Expressive look. Scope is "minimal but complete".

**Motion rules.** Big things glide (no overshoot: page push/pop, sheets,
cards, collapsing bar). Selection pills glide like the release nav (300 ms ease-in-out, no overshoot);
other small controls (press, toggles) spring slightly (10–15%). Numbers never bounce: amounts roll,
meters fill once then ease. An earned moment gets a check and one haptic, no
confetti. A screen's sections stagger in once on first visit only. Reduced
motion means content simply appears.

**Smoothness gate** (profile `.bench` build on the Redmi Note 13, once per
phase): no change may make a scenario worse than the baseline below, and the
phase 1 targets must be met.

| Order | Phase | Content |
|---|---|---|
| 0 | Done | Benchmark vs PennyWise; review and fixes of the 23 commits (`1dd32c8`) |
| 1 | Motion foundation (app-wide) | Done 2026-12-12 on `feat/motion-foundation`: shared page transition, selection pill (release glide), rolling amounts, meter fill-once, saved check, Home entrance stagger, haptics vocabulary. Empty states and the loading placeholder done 2026-12-12. Speed fixes done 2026-12-12 (lazy time zones, first-frame tab and theme, tab-hop rebuild, History memo and per-row items; unmeasured on the phone). Bars flat while scrolling (title bar and pinned filters as one surface) and renderer policy v2 done 2026-12-12. Frame gate passed 2026-12-12 for History, pages and tabs (`docs/history/phase1-gate.md`). Still open: cold start on a release build (target ~550-600 ms), and the owner's final look on `.dev` |
| 2 | Screen passes, three releases (owner, 2026-12-13) | Home (+ onboarding) and Add → History and Insights → Ledger and Settings and pushed screens ("Coming soon" resolved, grouped rows) |
| 3 | Planning | Safe to spend, bills with reminders, BS-aware spending calendar, savings goals, period review |
| 4 | Capture | Four releases (owner, 2026-12-25): bank SMS (tested first; built 2026-12-26, 1.11.0, bank samples pending), payment app notifications, file import (eSewa statement, CSV; built 2026-12-27, 1.13.0, no real statement tried yet), bulk select in History (built 2026-12-27, 1.12.0). See `docs/history/PHASE4_CAPTURE_PLAN.md` |
| 5 | Engineering | Contrast and golden tests, migration test, Nepali localisation (needs owner OK for `flutter_localizations`) |
| after 2 | Web | One parity sweep of `webapp/`; rows stay "web pending" until then |

Every visible item gets a mock (HTML for layout, a `.dev` build for motion)
and the owner's approval before it is built. One branch and release per
phase. Out for good: on-device AI chat, paywall, webhooks, net worth and
balances, iOS, PennyWise's look.

### Benchmark baseline (2026-12-12)

Method: `dumpsys SurfaceFlinger --latency` on each app's layer, identical adb
swipes, 5 runs, 120 Hz throughout. Dhadda production 1.5.1 on Skia; PennyWise
2.27.0 with almost no data. Jank = a frame interval over 12.5 ms.

| Scenario | PennyWise jank | Dhadda jank |
|---|---|---|
| Home fling (down + up) | 9.7% | 4.3% |
| Tab switches (four hops) | 9.1%, 50–300 ms pauses | 3.0% |
| Add open | 18–21% (sheet + keyboard) | 3–5% |
| Entry details open / back | not measurable | ~2% |
| History fling (long list) | not comparable (empty list) | 8.0% |
| Cold start to first frame | ~420 ms (lock cover) | 755–790 ms (1,439 first run) |

PennyWise's smooth feel comes from motion design, not frame delivery. Phase 1
targets from Dhadda's own gaps: History fling under 3% jank (a frame is missed
each time new rows build), cold start under 500 ms, find the rare 42–67 ms
stalls, and a shorter shared page transition (now ~450 ms to settle) that keeps
jank under 3%. Keep what PennyWise lacks: tabs stay built (no switch hitch),
and never open a sheet and the keyboard in the same moment.

## Branches (see `docs/history/SCAN_REPORT.md` for the full map)

`master` was stale at `2afcd8f`; the current work line ran through
`ui-refine → round2 → web-parity → web-v2 → widgets-v2 → sync`, then
`design-refinement → ledger-tab`. `lan-sync` and `topbar-oneui` diverge from
`sync` with unique behaviour/UI commits. Do not delete any branch or worktree
without the owner's approval.
