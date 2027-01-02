# Decisions

## Current decisions (verified 2026-11-29)

- **Cloud sync shelved.** `lib/sync/cloud_sync.dart` is behind
  `kEnableCloudSync = false`; the Worker/D1 code lives in
  `archive/cloudflare-sync/`. The live path is the phone-hosted LAN server.
- **Accounts vs Payments.** `Ledger` (with `ledgerId`) is whose books an entry
  belongs to; the legacy `Account` class plus `Txn.mode`/`accountId` is how it
  was paid. Code names were deliberately left unchanged to avoid migration risk.
- **Local-only data.** Groups, QR card images and receipts are not synced. They
  travel in local backups only where applicable, and group data never affects
  Home/History/Insights totals.
- **LAN pairing.** Six-digit numeric codes and a QR; trust is session-only or
  30 days. Web and Dart crypto are kept in sync via `design/test-vectors/lan.json`.
- **No fake bold.** Active chip/menu labels use w400 because the device has no
  real w600 Roboto face; selection is accent tint/label, never a tick or pill.
- **Blue debug icon.** The `.dev` debug build keeps the blue launcher overlay in
  `android/app/src/debug/res`; release never uses it.
- **Cleanup, not refactor.** Old experiments and stale docs were moved to
  `archive/` or `design/reference/`, not deleted, and no app behaviour changed.
  The old single-file `webapp/app.js` etc. first stayed in place because `sw.js`
  and `_headers` referenced them. Superseded Dec 2026 (owner asked to drop
  unused parts to cut app size): they, the never-registered `sw.js` and
  `config.js` moved to `archive/webapp-legacy/`, and `_headers` lost their rows.

## Historical session decisions (kept for context; verify against code)

## 2026-11-26 — Which web task to run

The session header was supplied without a `TASK:` line. Per rule 8 ("do not ask
questions; choose the simplest option"), I chose the first, read-only step of
`dhadda-design-pack/docs/OPENCODE_PROMPTS.md`: **W0 — Recon**. It creates only
`docs/history/WEB_RECON.md` (plus this decisions file), touches no app code, and
supplies the exact file/function names that W1–W6 require. Commit message:
`docs: web recon`.

No other ambiguity required a decision in this task.

## 2026-11-26 — W1 design foundation (smallest consistent choices)

- `money(n, {sign})`: a negative amount always renders a real `−`; `sign:true`
  additionally prefixes a `+` for positive amounts. `amountParts(n)` returns
  `{sign, symbol, number}` with `number` in `en-IN` grouping and no decimals
  (matching the app's `MoneyText`). `percent(n)` rounds to a whole number + `%`.
- `bs-date.js` is a classic script with globals plus CommonJS exports, so
  `bs-date.test.html` works when opened directly from `file://` (ES-module
  imports are blocked there). `weekdayShort()` uses the English short names
  produced by `DateFormat.E()` in `lib/app_dates.dart` (`Sun`…`Sat`).
- `todayBs` has no Dart counterpart; it is defined as `adToBs(new Date())`,
  the direct JS equivalent of the app's conversion path.
- All SVG paths were copied from `design/` HTML (`Main.dc.html`,
  `Edit.dc.html`, `LinkActive.dc.html`, `design/reference/dhadda-mock.html`
  icon map); category glyph names follow `defaultCategories()` in
  `lib/models.dart`. No icon path was invented.
- The 10 test dates are the published pairs in `test/bs_calendar_test.dart`
  plus the BS table's first date in `lib/calendar/bs_data.dart`; no expected
  value was guessed.

## 2026-11-26 — W2 app shell

- `webapp/index.html` no longer loads `app.js`, `lan-sync.js`, `demo.js` or the
  old root `tokens.css`/`app.css`: `app.js` overwrites `#app` on boot and would
  erase the new shell. Those files remain untouched on disk for later W-page
  work; the shell now owns `#app` and `webapp/css/*` supplies the tokens.
- `webapp/assets/logo.svg` does not exist, so the documented fallback (accent
  tile with "D") is used. No logo asset was invented.
- Stored accent (`expense_meta_v1`, numeric ARGB or `#RRGGBB`) is applied to
  `--accent`; `--on-accent` is `#1A0D11` for light accents (relative luminance
  ≥ 0.5) and `#F5F7F6` for dark ones. With no stored accent the W1 defaults
  stay in force.
- The dock pill uses the task's explicit 34px radius (the mock's CSS says
  28px); all other shell geometry follows `design/Main.dc.html`.
- Page modules register renderers via `dhaddaRouter.register(name, fn)`; the
  router passes the `#screen` element. Add and Search dispatch
  `dhadda:add` / `dhadda:search`; Search also focuses the first
  `#search, input[type=search], [data-search], #hist-q` on the page. Sync
  state is driven by `window.dhaddaShell.setSyncState('live'|'syncing'|'offline')`.

## 2026-11-26 — W3 home dashboard

- `webapp/js/stats.js` was added (the helper the task explicitly permits): it
  reads only the real `expense_*_v1` keys and mirrors `analytics()` /
  `loanPending()` from `app.js`; period ranges use `bs-date.js` month starts
  so the figures use the same BS month as the phone. No sample data.
- `webapp/index.html` gained only the loader tags for `home.css`, `format.js`,
  `bs-date.js`, `stats.js` and `pages/home.js` — required for "register it
  with the router"; no other part of the shell was changed.
- The web data model has no ledger table (see WEB_RECON), so the account
  popover lists distinct `ledgerId` values found in real transactions/loans
  plus an "All accounts" row; `ledger_personal`/`ledger_business` are named
  from `lib/models.dart`. "Add account", Recent rows, "Edit home" and
  "Settle" dispatch `dhadda:add-account`, `dhadda:entry-details`,
  `dhadda:edit-home` and `dhadda:settle-loan` for later tasks; they write no
  data.
- Empty-state one-liners are the existing strings from `app.js`
  ("No spending", "No expenses this month", "No entries yet.",
  "No loans here yet."). Skeletons render only when a stored key fails to
  parse, not for an empty store.

## 2026-11-26 — W4 entry drawer

- `webapp/index.html` gained only the `drawer.css` / `drawer.js` loader tags;
  the drawer subscribes to the existing `dhadda:add` and
  `dhadda:entry-details` events, so no shell/home code was changed.
- Saving/editing/deleting writes the real `expense_txns_v1` array with the
  same fields as `app.js` `addTxn`/`saveEntry`/`deleteTxn`, then refreshes
  Home via `dhaddaHome.render(...)` and dispatches `dhadda:data-changed`.
  New entries default to the Home-selected account or `ledger_personal`
  (the phone's default from `lib/models.dart`); Event and Receipt are
  carried through on edits but have no UI in this task.
- Amount input accepts digits only; the three BS selects come from
  `bs-date.js` table ranges. "Delete this entry?" is an inline confirm, not
  a browser dialog. Focus is trapped while open and returned to the opener
  on close.

## 2026-11-26 — W5 Edit home

- `webapp/js/home-layout.js` owns the `{id, span, hidden}[]` model under
  `dhadda.homeLayout.v1`; `getLayout()`/`setLayout()` normalize unknown ids,
  duplicate ids and out-of-range spans against the allowed sets, appending
  any missing card with its `design/Main.dc.html` default. `setLayout()`
  also emits `dhadda:layout-changed` for later sync work.
- `home.js` now renders the grid from that array with `grid-auto-flow: row
  dense`; card contents are unchanged. Edit mode shows title/grip/size/hide
  controls from `design/Edit.dc.html`, a "Drop here" slot, and a Hidden
  cards tray. Size buttons are labelled S/M/L and clicking any of them
  cycles to the next allowed span.
- Drag uses pointer events with nearest-card insertion; keyboard use is
  Space to lift, arrows to move, Space to drop, Esc to cancel. "Done" saves
  the draft; "Reset" uses a native confirm and restores the Main.dc.html
  defaults while staying in edit mode.
- `webapp/index.html` gained only the `home-edit.css` / `home-layout.js`
  loader tags. The earlier `dhadda:edit-home` dispatch was replaced by a
  direct call into Home so no other module has to be loaded.
- Verification note: the in-app browser clears `localStorage` for `file://`
  documents on reload, so persistence was verified over a temporary local
  HTTP origin (`127.0.0.1:8123`) with no app-code change.

## 2026-11-26 — W6 History / Insights / Lent

- The three pages are registered with the router from their own modules and
  use the same `.wrap`, `.head`, `.card`, `.g`, `.row`, `.tile`, `.seg` and
  `.chip` components as Home; `pages.css` adds only page-specific rules and
  uses tokens.css variables for every colour, size and radius.
- History reads the real `expense_txns_v1` / `expense_*_v1` keys via
  `DhaddaStats`; Entries group by BS day with a sticky header and net,
  Categories/Events are read-only summaries. Row clicks reuse the existing
  `dhadda:entry-details` drawer event.
- Insights uses the same four periods as Home and computes its summary,
  monthly trend, category breakdown and top days from `DhaddaStats.analytics`
  over BS month ranges; it has no separate sample data.
- Lent groups real loans by person with outstanding totals; Settle dispatches
  the existing `dhadda:settle-loan` event (no write), as the phone's settle
  data flow is outside this presentation task. No mockups existed for these
  three screens, so labels follow `design/UI_TABS_GUIDE.md`.

## 2026-11-26 — P1 Use on computer UI (Flutter)

- Only `lib/screens/use_on_computer_screen.dart` was restyled. All host,
  pairing, QR approval, code, clipboard/share, scan, forget/disconnect and
  Stop logic calls were kept verbatim; the page switched from a scrolling
  `ListView` to fixed `Column`/`Stack` layouts with a flexible illustration
  so both states fit 390×844 without scrolling.
- Every colour comes from `AppColors.of(context)` roles (with
  `withValues(alpha: …)`), typography from `AppType`, spacing from `Spacing`
  and radii from `Radii`. The only non-theme colour is `Colors.white` for the
  QR tile, which the mock requires for scanning contrast; it is a named
  Flutter constant, not a hard-coded hex value.
- The illustration is a private `CustomPainter` using the same theme roles;
  the mock's laptop/phone/dotted-link geometry is reproduced without an
  asset or extra dependency.
- "Connected computers" became "Connected devices" and empty text became
  "No devices connected" (UI copy only). The existing disconnect/forget and
  Forget all actions are preserved; the full removal flow remains P2.
- "New code" is now a single 46px circular button with a progress ring and
  a refresh icon (tooltip "Get a new code"), not a text link.

## 2026-11-26 — P2 connected devices with remove

- `LanTrustedDevice` keeps the old `{id, name, secret, created, expires}`
  fields for stored records and adds `label`, `pairedAt`, `trustedUntil` and
  `lastSeen`; `fromJson` back-fills the new fields from the old ones, so no
  trust record is orphaned. `label` is browser + OS from the pairing
  User-Agent (`Chrome on Windows`), falling back to the name sent by the
  computer when the header is missing.
- `lastSeen` advances on real encrypted traffic and WebSocket activity, not
  on every render, and is capped at one write per second.
- `GET /api/devices?sid=<sid>` and `DELETE /api/devices/<id>?sid=<sid>` reuse
  the existing live session id (the same one `/api/events` uses) and return
  401 `pair again` for an idle or forgotten session. DELETE calls the
  existing `forget()` path, which removes the trust record and closes the
  live session in one step; the next request from that browser is 401.
- Code-mode sessions are linked to the newly issued device id, so a device
  removed immediately after pairing is disconnected too.
- The trash button opens a themed bottom sheet ("Remove <name>?" / "It will
  need the pairing code again.") with coral Remove and Cancel; live sessions
  without a trust record are listed as "This session only" and disconnect
  through the same sheet.

## 2026-11-26 — L1 web pairing and live sync

- `webapp/js/pairing.js` reuses the existing `lan-sync.js` engine (no new
  crypto, storage or pairing logic). `shell.js` only calls
  `dhaddaPairing.start()`, exposes `setSyncState()` with the offline tooltip,
  and re-mounts on `dhadda:paired`; `index.html` carries the two loader tags
  (including the existing `lan-sync.js` module) needed for those calls.
- The task asks for 8 code cells, but the phone's LAN protocol uses a 6-digit
  code (`lanCodeLength`/`normalizeCode`). All 8 cells render as requested;
  the value sent to `connectCode()` is the first 6 digits so pairing works.
- A 401 from any `/api/` fetch clears trust through `DhaddaSync.forget()` and
  returns to the pairing screen. This is implemented as a thin wrapper around
  `window.fetch` because `lan-sync.js` deliberately swallows request errors
  in `pull()`; no request bodies or secrets are inspected.
- `window.dhaddaSync` is set to a force-pull function; the existing WebSocket
  in `lan-sync.js` drives sub-second live updates through `onData` → router
  re-render. No "Synced" status text was added anywhere.

## 2026-11-26 — L2 accent and Home layout follow the phone

- Only `lib/sync/lan_store_adapter.dart` changed on the phone: it adds three
  existing `settings` rows (`accent`, `homeLayout`, `accounts`) to the LAN
  snapshot and converts incoming web layout rows back to the phone's
  `{id, visible}` shape. No domain/store/sync-server code changed.
- The phone's Home sections map to the web cards `summary` (balance),
  `category` (categories) and `recent`; `pace`, `payment` and `lent` have no
  phone section, keep their web defaults and are not hidden by the phone.
  Spans are always the web defaults. **The phone does not support the web's
  card order or spans**, so a web reorder is kept only in the web's
  `dhadda.homeLayout.v1` copy; the phone applies only the visible/hidden
  flags for the three mapped cards. This is the "otherwise" branch of the
  acceptance criterion. The phone also forces Balance visible
  (`normalizeHomeLayout`), so hiding `summary` on the web does not hide it
  on the phone.
- Accent is one-way phone → web (`name`, `hex`, `onAccent`); the web uses the
  same luminance threshold as the phone adapter for `onAccent`. No receipts
  are sent in either direction.
- Web layout edits dispatch `dhadda:layout-changed`; `pairing.js` pushes the
  new array through `DhaddaSync.setLocal('settings','homeLayout',…)`. A
  remote-apply guard prevents an echo loop. Accounts are stored under
  `dhadda.accounts.v1` and read by `DhaddaStats.accounts()`.

## 2026-11-26 — Web app icon and clickable date (plus live-sync fix)

- Real icon: `assets/icon/app_icon.png` (the red "D" launcher source, also
  used for Android). Copied to `webapp/assets/logo.png`; the shell brand now
  renders that image instead of the fallback accent "D" tile. No blue debug
  icon was used.
- Home's month title is now a button that opens a small BS year/month/day
  picker (table-bounded by `bs-date.js`) with Go and Today. It changes the
  same `state.bs` used by the previous/next arrows and re-renders the figures.
- Live-sync bug found during device testing: `lan-sync.js` keeps rows in
  memory while the pages read `expense_*_v1` from `localStorage`. `pairing.js`
  now mirrors synced categories/transactions/loans/projects and scalar
  settings into those keys, so phone edits reach the pages without a manual
  refresh. This is why the web showed zeros until a reload before the fix.
