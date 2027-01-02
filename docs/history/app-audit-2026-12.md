# Dhadda app audit: consistency and optimisation (2026-12-10)

Scope: Flutter/Android app (`lib/`) and the standalone LAN web UI (`webapp/`).
Base: `chore/claude-md` @ `001ecb4` (master `8eaa925` + `CLAUDE.md`).
Method: four gates run one at a time, then a read-only code review with grep
evidence. **No code was changed.** Every finding has a file:line, severity,
category, evidence and a suggested fix. Fixes wait for the owner's pick.

Severity: **high** = data loss/corruption, a broken domain rule, or a large
cost on a hot path. **medium** = visible inconsistency, a parity gap or a
measurable waste. **low** = hygiene, docs, small waste.

---

## Top 10 (ranked)

1. **H1 Web edit corrupts decimal amounts.** `webapp/js/drawer.js:224` strips
   every non-digit, so `12.50` saves as `1250`. Editing any decimal entry on
   the web saves it 10x or 100x too large, even if the amount is untouched,
   and the bad value syncs back to the phone.
2. **H2 Web edit drops fields on the phone.** `drawer.js:229-243` rebuilds the
   entry from seven fields. Merchant, `accountId` and the time of day are lost.
   The phone takes the higher-revision record whole, so the loss lands there.
3. **H3 LAN host re-serialises the whole database on every store change.**
   `lan_host.dart:140-145` → `lan_store_adapter.dart:103` runs
   `exportSnapshotV2()`, `jsonDecode`, rebuild, `jsonEncode` and encrypt on
   each `notifyListeners`. It runs even with no computer connected, and a web
   push broadcasts twice.
4. **H4 History's "Account" pill mixes Account and Payment.**
   `history_screen.dart:1154-1162` keeps an entry when its ledger id **or** its
   payment-method id equals the pill value. That breaks the Account ≠ Payment
   rule.
5. **M1 Payment filters and reports ignore user payment methods.** History,
   Insights, the PDF report and the event card group by `Txn.mode` with four
   hard-coded labels. Custom methods merge and renamed methods show the old
   name. The label map is copied in 7 places.
6. **M2 Every store notify rebuilds `MaterialApp` and all four tabs.** Home and
   History redo their full passes each time. Only Insights memoises.
7. **M3 Settings revision resets on every broadcast.** A new
   `ExpenseLanDataStore` per change means settings rows get `ua = now` every
   time. The web re-applies settings and re-renders on every push.
8. **M4 Dead web files ship in the APK and are served.** About 92 KB:
   `app.js`, `sync.js`, `sw.js` (never registered, precaches the dead shell),
   `config.js` (placeholder Worker URL), demo files, a test page and more.
   `PARITY.md` still names `webapp/app.js` as the live web file.
9. **M5 Web tokens and theme drift from Android.** The web is dark-only with
   different hex values, a 24 px card radius vs 20, and a teal manifest/
   theme-color against a red default accent. There is no light mode, although
   Android syncs `themeMode`.
10. **M6 Web currency is hard-coded to रू.** The phone syncs `currency`, but
    `format.js:4` and the drawer always show रू.

---

## 1. Gates

| Gate | Result |
|---|---|
| `flutter analyze --no-fatal-infos` | **Pass.** 0 errors, 0 warnings, 22 infos (same count as the last session log). Infos: 4× deprecated `withOpacity` (`avatar_name_field.dart:17,30`, `character_avatar.dart:91,92`), 3× `use_build_context_synchronously` (`insights_screen.dart:1793`, `insight_export.dart:48,107`), unnecessary imports, null-aware suggestions, 2× `avoid_print` in tests. |
| `flutter test` | **Fail: 898 passed, 7 failed.** 6 are 30 s timeouts: `lan_server_test.dart` (lockout, trusted reconnect, LWW) and `migration_test.dart` (fresh install, bulk/unicode, 1k/5k replaceAll). The 7th, `migration_test.dart` "failed txn add reverts", is an assertion failure (length 8) that ran right after those timeouts. Re-running the two files alone: `migration_test.dart` all pass; `lan_server_test.dart` still fails 4 (timeouts). Neither file nor `lib/sync/lan_*` changed since 2026-11-26, and the last session log had 905 passing, so this looks load-dependent (see L14), not a regression from recent work. |
| `python scripts/sync_tokens.py --check` | **Pass.** "tokens in sync". |
| `flutter build apk --debug` | **Pass.** `build\app\outputs\flutter-apk\app-debug.apk` (Gradle 109 s; only Kotlin-plugin migration notices). |
| Secret scan (tracked files) | Clean: no `*.jks`, `*.keystore`, `key.properties`, `local.properties` or `.env` tracked. |

---

## 2. Findings

### High

#### H1. Web edit multiplies decimal amounts
- **File:** `webapp/js/drawer.js:224` (also `:125`, `:192`)
- **Category:** data integrity / parity
- **Evidence:** `parseInt((value).replace(/\D/g, ''), 10)` deletes the decimal
  point. The edit form pre-fills `String(existing.amount)`, so an entry of
  `12.5` reopens as `12.5` and saves as `125`. Android allows two decimals
  (`lib/widgets/form/amount_field.dart:11`, `decimal: true` at `:305`). The
  input is `inputmode="numeric"`, which hides the dot on mobile browsers but
  not on desktop keyboards.
- **Fix:** parse with the same rule as `amount_field.dart` (one dot, max two
  decimals), use `inputmode="decimal"`, and refuse to save when the parsed
  value differs from the stored one for an untouched field. Add a unit test
  for `12.5` round-trip.

#### H2. Web edit drops merchant, payment id and time of day
- **File:** `webapp/js/drawer.js:229-243`; phone side `lib/sync/lan_store_adapter.dart:154-189` → `lib/store.dart:4454` (`ingestPeerSnapshot` → `importSnapshotV2`)
- **Category:** data integrity / sync
- **Evidence:** the saved `entry` is a fresh object with `id, type, amount,
  categoryId, date, note, mode, projectId, ledgerId` only. `merchant`,
  `accountId` and any other Txn field are not copied from `existing`. `date`
  comes from a BS year/month/day (`:228`), so the time resets to midnight.
  The row goes out with a new `ua`. The phone's v2 merge adopts the
  higher-revision record whole (`lib/sync/sync_v2.dart`), so the phone loses
  those fields as well.
- **Fix:** start from `{...existing}` and overwrite only the edited fields.
  Keep the original time unless the date changed. Add a LAN round-trip test:
  edit the note on the web, then check that merchant, accountId and time
  survive on the phone.

#### H3. LAN host serialises, encrypts and pushes the full dataset on every store change
- **File:** `lib/sync/lan_host.dart:112,122,140-145`; `lib/sync/lan_store_adapter.dart:102-147`; `lib/sync/lan_server.dart:393-406, 917-929`
- **Category:** performance
- **Evidence:** `store.addListener(_onStoreChanged)` calls
  `ExpenseLanDataStore(store!).rows()` on **every** `notifyListeners` (65
  call sites in `store.dart`). That includes UI-only changes. `rows()` does
  `jsonDecode(store.exportSnapshotV2())`, rebuilds every record, then
  `notifyRowsChanged` `jsonEncode`s and seals the whole list per session.
  The rows are computed before the session loop, so the cost is paid with
  **zero** sessions. On `/api/push` the server also calls `data.rows()` for
  `_resolve` and broadcasts the accepted rows. The store listener then
  broadcasts the full snapshot again.
- **Fix:** return early when `server.sessions.isEmpty`. Debounce (about
  250 ms) and send only changed records (diff by `rev`), or send a "changed"
  ping and let the client pull. Skip the listener broadcast for changes
  that came from that push. Benchmark with `test_perf/` at 10k entries.

#### H4. History "Account" pill also matches payment-method ids
- **File:** `lib/screens/history_screen.dart:1154-1162` (label fallback `:775`; source `:241`)
- **Category:** domain rule (Account vs Payment)
- **Evidence:** `if (ledgerId != _account && _accountIdOf(store, t) != _account) return false;`
  The comment says Insights "still sends a legacy payment-account id through
  `HistoryDayRequest`". One pill holds either kind of id, and the label falls
  back to `store.accountName()` (a Payment name) under the Account heading.
- **Fix:** split the request. A Payment id from Insights sets `_payment`
  (or a new payment-id filter), and `_account` accepts only ledger ids. Remove
  the dual match and the label fallback. Add a test where a ledger id and a
  payment id would collide.

### Medium

#### M1. Payment grouping uses `mode`, not the user's payment methods; labels copied 7 times
- **Files:** `lib/insight_data.dart:511,534`; `lib/screens/history_screen.dart:592-597,1152`; `lib/screens/insights_screen.dart:435-440,1204-1209`; `lib/widgets/event_thread_card.dart:482-487`; `lib/widgets/insight_report.dart:1141-1146`; `webapp/js/stats.js:32`; `webapp/js/drawer.js:11-12`
- **Category:** domain rule / duplication
- **Evidence:** users can add payment methods
  (`store.addAccount(name, type)`, `store.dart:1991`), and entries carry
  `accountId`. Filters and reports switch on `t.mode` (`cash|bank|card|
  ewallet`) with fixed English labels. Two "card" methods merge, and a
  renamed method still shows "Card". Unknown modes show "Other" in Insights
  but "Cash" on the web.
- **Fix:** add one `paymentLabel(store, txn)` / `paymentOptions(store)`
  helper backed by `store.activeAccounts` and `effectiveAccountId`. Use it in
  all five Dart sites and mirror it in `stats.js`. Keep `mode` only for the
  icon.

#### M2. Root `Consumer` rebuilds `MaterialApp` and every tab; Home/History are not memoised
- **Files:** `lib/main.dart:81-100, 806`; `lib/screens/home_screen.dart:160,184-199`; `lib/screens/history_screen.dart:335-337,1146`
- **Category:** performance
- **Evidence:** `Consumer<ExpenseStore>` wraps `MaterialApp`, and the four
  tabs stay mounted in an `IndexedStack`, each `context.watch`ing the store.
  Every notify runs Home's `computeMonthlyAnalytics` plus
  `monthToDateComparison` over all entries, and History's full `_filtered`
  pass plus day grouping, even when those tabs are offscreen. Insights
  already caches on `store.updatedAt` (`insights_screen.dart:134-151`).
  `PROJECT_CONTEXT.md` records this as known.
- **Fix:** replace the root `Consumer` with a `Selector` over `(accent,
  materialYou, dynamicSeedArgb, themeMode)`. Memoise Home analytics and
  History `_filtered` on `(store.updatedAt, ledger, month/filters)` like
  Insights. Optionally wrap offscreen tabs in `TickerMode(enabled: false)`
  and skip their work.

#### M3. LAN settings revision is not stable
- **Files:** `lib/sync/lan_host.dart:143`; `lib/sync/lan_store_adapter.dart:15-19,134-139`; web `webapp/js/pairing.js:97-101`
- **Category:** performance / sync correctness
- **Evidence:** the adapter's comment says the settings `ua` "must be stable
  across reads or every snapshot looks changed and the web client pulls
  forever". But `_onStoreChanged` builds a **new** adapter each time, so
  `_settingsFingerprint` starts empty and `_settingsUa = now` on every
  broadcast. The web `onData` then re-applies settings and re-renders the
  whole route.
- **Fix:** reuse one adapter instance (the one handed to `LanServer`), or
  derive `ua` from a hash of the fingerprint.

#### M4. Unreferenced web files are bundled and served; PARITY names the dead entry point
- **Files:** `pubspec.yaml` assets (`webapp/`, `webapp/js/`, …); `webapp/{app.js, app.css, sync.js, tokens.css, demo.js, demo-data.js, boot.js, config.js, sw.js, icons.svg, README.md, package.json, _headers}`, `webapp/js/bs-date.test.html`; `design/PARITY.md:57-61`
- **Category:** dead code / bundle size / docs
- **Evidence:** `webapp/index.html` loads none of these. `sw.js` is never
  registered and precaches `/app.js`, `/sync.js` and `/config.js`.
  `config.js` holds a placeholder `dhadda-sync.YOUR-SUBDOMAIN.workers.dev`.
  `boot.js` (theme before first paint) is not loaded either. Together they
  are about 92 KB, against about 324 KB for the live set. `PARITY.md` rows
  for the account sheet, avatar, payload and History still list
  `webapp/app.js` as the web file.
- **Fix:** move the dead files to `archive/` and list only live files in the
  `pubspec.yaml` assets. Either load `boot.js` (it fits the CSP) or delete it.
  Update the PARITY rows to `js/pages/*.js` / `js/drawer.js`.

#### M5. Web token and theme drift
- **Files:** `webapp/css/tokens.css:3-19`; `webapp/index.html:6,8`; `webapp/manifest.webmanifest:9-10`; `design/tokens.css`; `docs/DESIGN_SYSTEM.md` colour table
- **Category:** design consistency / parity
- **Evidence:** the web defines `--bg #0A0E0D` (Android `#0B100F`),
  `--surface #101514` (`#121A18`), `--text #F5F7F6` (`#ECF3F0`),
  `--spent #FF8A75` (`#F2A092`), `--income #6FD6A0` (`#8FD3A9`) and
  `--r-card 24px` (`AppCard` 20dp). There is only one `:root` (dark), but
  `index.html` declares `color-scheme: light dark`. `theme-color` and the
  manifest use `#006A60` while the web default accent is `#B8483C`. A
  third, generated `design/tokens.css` exists with different values again.
  This is already flagged in `PROJECT_CONTEXT.md` §9 but unresolved.
- **Fix:** generate `webapp/css/tokens.css` from `design/tokens.json` in
  `sync_tokens.py`, including light and dark blocks keyed on `data-theme`.
  Apply the synced `themeMode`, and set `theme-color`/manifest from the
  default accent.

#### M6. Web currency is fixed to रू
- **Files:** `webapp/js/format.js:4`; `webapp/js/drawer.js:124`; phone `lib/sync/lan_store_adapter.dart:126`
- **Category:** parity
- **Evidence:** the phone sends a `currency` settings row; the web ignores it.
- **Fix:** read `meta.currency` (same symbol map as `lib/format.dart`) in
  `money()` and the drawer prefix.

#### M7. Web "Add account" does nothing
- **File:** `webapp/js/pages/home.js:148-149, 510-513`
- **Category:** dead UI
- **Evidence:** it dispatches `dhadda:add-account`, and no script listens for
  it (`grep -rn "dhadda:add-account" webapp` → one hit).
- **Fix:** hide the row (web is read-mostly for books) or wire it to a sheet
  that writes a `ledgers` row.

#### M8. Add screen Account picker bypasses the emoji-aware account glyph path
- **Files:** `lib/screens/add_screen.dart:1120-1126`; `lib/widgets/form/picker_sheet.dart:15-25`
- **Category:** icon consistency (CLAUDE.md icon rules)
- **Evidence:** `PickerItem` accepts only `IconData`, and Add passes
  `ledger.iconData`. An emoji account shows its fallback glyph here, but its
  emoji in the switcher (`AccountIcon`).
- **Fix:** give `PickerItem` an optional `Widget leading` and pass
  `AccountIcon(ledger)`. Do the same for the event picker
  (`add_screen.dart:1354`).

#### M9. LAN static files are re-gzipped per request and never cached
- **Files:** `lib/sync/lan_server.dart:475-486, 1026-1060`; `webapp/index.html:10-35`
- **Category:** performance (web)
- **Evidence:** static responses set no `Cache-Control`, `ETag` or
  `Last-Modified`, and each one runs `gzip.encode(bytes)` on the phone.
  `index.html` makes 27 blocking requests from `<head>` (9 CSS, 18 JS
  without `defer`).
- **Fix:** cache gzipped bytes in memory per asset and add
  `Cache-Control: no-cache` + `ETag` (304 on match). Add `defer` to classic
  scripts.

#### M10. Stale design and context docs
- **Files:** `docs/DESIGN_SYSTEM.md` ("Category palette" paragraph); `docs/PROJECT_CONTEXT.md` §9; `design/PARITY.md:12`; `docs/history/ACCOUNT_VS_PAYMENT_AUDIT.md`
- **Category:** docs vs code
- **Evidence:** DESIGN_SYSTEM describes eight named colour keys from
  `lib/theme/category_palette.dart` as live. `docs/history/DEAD_CODE.md` and grep
  show zero importers, and PROJECT_CONTEXT says the sheet uses "the app's 12
  values in a 6x2 grid". PROJECT_CONTEXT §9 still quotes "740 passed, 4
  failed" (the session log is at 905). PARITY's "Last synced Android
  commit" is `62144f3` (2026-11-29). The old Account-vs-Payment audit is
  still in `docs/`.
- **Fix:** correct the palette paragraph and refresh the §9 test numbers
  and the PARITY sync commit. Move `ACCOUNT_VS_PAYMENT_AUDIT.md` to
  `archive/legacy-docs/`.

#### M11. Silent failure on Erase all and broadly elsewhere
- **Files:** `lib/store.dart:1654-1659` (plus 52 empty `catch (_) {}` across `lib/`)
- **Category:** error handling / privacy
- **Evidence:** if receipt or QR-card file deletion throws, Erase all still
  reports success and photos stay on disk. Other empty catches hide parse
  and IO failures without a `debugPrint`.
- **Fix:** collect failures in `eraseAll` and show "Some files could not be
  removed". Elsewhere add at least a `debugPrint` with the runtime type, as
  `eraseAll` already does for sync meta.

### Low

#### L1. Analyzer infos worth fixing
- **Files:** `lib/widgets/avatar_name_field.dart:17,30`; `lib/widgets/character_avatar.dart:91,92,114`; `lib/screens/insights_screen.dart:1793,2294`; `lib/widgets/insight_export.dart:48,107`; `lib/insight_data.dart:12`; `lib/screens/history_screen.dart:238`; `lib/widgets/app_filter_chip.dart:174`
- **Category:** code hygiene
- **Evidence:** deprecated `withOpacity`; `BuildContext` used after `await`
  behind an unrelated `mounted` check (possible use of a disposed context).
- **Fix:** `withValues(alpha:)`; guard with `context.mounted` on the same
  context.

#### L2. Hard-coded colours outside the token system
- **Files:** `lib/screens/insights_screen.dart:1114-1120` and `lib/widgets/insight_report.dart:1133-1139` (same 5-colour payment palette, duplicated); `lib/widgets/event_share.dart:151-155,249`; `lib/widgets/character_avatar.dart:13-28,98-151`; web `webapp/js/shell.js:61`, `pairing.js:79`, `stats.js:56`
- **Category:** design consistency
- **Evidence:** the payment palette is not in `design/tokens.json` and
  ignores `Account.color`. The share card and avatar art use their own
  palettes. Those are defensible as illustration/export, but
  `DESIGN_SYSTEM.md` names no such exception.
- **Fix:** move the payment palette into tokens and prefer `Account.color`
  when set. Document the share-card and avatar palettes as named exceptions.

#### L3. Literal spacing and type sizes outside tokens
- **Files:** `lib/screens/sync_screen.dart` (35 literal `EdgeInsets`/`SizedBox`), `lib/screens/lent_screen.dart` (13), `lib/screens/insights_screen.dart` (12, e.g. `SizedBox(width: 3)`, `width: 10`, vertical `6` at `:1143,1170,1159`); `lib/widgets/insight_report.dart` (55 `fontSize:` literals), `insights_screen.dart` (16), `home_screen.dart` (12)
- **Category:** design consistency
- **Evidence:** off-grid values (3, 6, 10) against the 4dp `Spacing` scale;
  ad-hoc `AppType.x.copyWith(fontSize: n)`.
- **Fix:** map to `Spacing`/`AppSpacing` and `AppType` roles; add the
  missing roles to `tokens.json` only if the owner approves.

#### L4. Copy inconsistencies
- **Files:** `lib/screens/history_screen.dart:607` and `insights_screen.dart:316` ("Custom Range") vs `insight_data.dart:106` ("Custom range"); `history_screen.dart:1276` ("Nothing found."), `home_screen.dart:457` ("No entries yet."), `insight_report.dart:1054`; web `history.js:65` ("No entries found.")
- **Category:** copy
- **Fix:** sentence case "Custom range"; one empty-state string set without
  trailing periods, shared with the web.

#### L5. Web data layer re-parses storage
- **Files:** `webapp/js/stats.js:42-52`; `webapp/js/pages/history.js:141`; `webapp/js/drawer.js:39`
- **Category:** performance (web) / bug
- **Evidence:** `load()` parses `expense_txns_v1` twice, and
  `loaded: rawTxns !== undefined` is always true because `read()` returns
  `null`. History search re-parses all of localStorage on each keystroke, and
  `currentData()` calls `S.load()` twice.
- **Fix:** parse once, cache by a data version bumped on `onData`/save, and
  debounce search (about 120 ms).

#### L6. Linear lookups on hot paths
- **Files:** `lib/store.dart:1695` (`categoryOf`), `:1933` (`accountOf`), `:2980` (`projectOf`), `:2153` (`ledgerTransactions` copies the list per call)
- **Category:** performance
- **Evidence:** History search calls `categoryOf` and `accountName` per
  entry per keystroke, which is O(entries × categories).
- **Fix:** keep id→object maps rebuilt on mutation, and cache
  `ledgerTransactions` per `(updatedAt, ledger)`.

#### L7. Sync directory scans on the UI isolate
- **File:** `lib/receipts.dart:93,125,132,152`
- **Category:** performance
- **Evidence:** `listSync()` (recursive in `usage()`) inside async methods
  still blocks the UI isolate while it walks the folder.
- **Fix:** use `dir.list()` streams.

#### L8. Duplicated asset paths
- **Files:** `lib/widgets/floating_bottom_bar.dart:19-22`; `lib/screens/lent_screen.dart:718`; constants in `lib/theme/app_icons.dart:97-101`
- **Category:** duplication
- **Fix:** use `AppIcons.navHome` etc.

#### L9. Oversized web logo
- **File:** `webapp/assets/logo.png` (80 KB, 512×512)
- **Category:** web bundle size
- **Evidence:** used as the favicon and a 32 px brand mark
  (`pairing.js:210`, `shell.js:128`).
- **Fix:** a 64 px/128 px PNG or SVG for the brand mark, and `icon-192.png`
  as the favicon.

#### L10. Known dead Dart code still present
- **Files:** `lib/screens/web_access_screen.dart`, `lib/theme/category_palette.dart`, `lib/widgets/glass.dart`, `lib/sync/phone_host*.dart`, `lib/sync/cloud_sync.dart` (inventoried in `docs/history/DEAD_CODE.md`)
- **Category:** dead code
- **Fix:** archive per `DEAD_CODE.md`, adjusting the tests it lists.

#### L11. Naming drift between mode and type
- **Files:** `lib/models.dart:234` (`Account.type`: `wallet`) vs `Txn.mode` `ewallet`; `lib/widgets/event_thread_card.dart:486` handles both
- **Category:** naming
- **Fix:** route through the M1 helper so no caller has to know both
  spellings.

#### L12. Large files
- **Files:** `lib/store.dart` (4,481 lines), `lib/screens/insights_screen.dart` (2,722), `lib/screens/home_screen.dart` (1,881)
- **Category:** maintainability
- **Fix:** when they are next touched, split `store.dart` by concern
  (settings, ledgers/accounts, sync, receipts) behind the same
  `ExpenseStore` facade, and move Insights cards into one file each.

#### L13. "Coming soon" placeholders
- **File:** `lib/screens/entry_details_screen.dart:92`
- **Category:** UI consistency
- **Fix:** hide Share/Split until built (the docs already call them
  placeholders).

#### L14. LAN and migration tests time out under load
- **Files:** `test/lan_server_test.dart` (lockout, trusted reconnect, LWW, code mode); `test/migration_test.dart` (timing-heavy fixtures); `lib/sync/lan_crypto.dart:40-41,84-89` (pure-Dart PBKDF2, `lanKdfIterations`)
- **Category:** test reliability
- **Evidence:** this run had 7 failures (6 at the 30 s default timeout). In
  isolation, `lan_server_test.dart` still timed out 4 times and
  `migration_test.dart` passed. Each pairing runs a full-strength PBKDF2 in
  Dart on the test isolate, so slow or busy machines cross 30 s. The
  previous session had 905 passing on the same code.
- **Fix:** inject a low iteration count for tests (keep the production
  constant), or add `timeout: Timeout(Duration(minutes: 2))` to these
  groups. Tag the 1k/5k timing test so it is excluded from the default run.

---

## 3. Checked and fine

- No raw `Colors.*` (except `transparent`) or hex in `lib/screens/`. The only
  ones in `lib/widgets/` are the avatar painter and the export palettes
  (L2).
- No `IconData(` construction outside `models.dart`/`theme/`. Category
  glyphs go through `CategoryIcon`/`renderIcon(resolveStoredIcon…)`.
- History's entry list is a `ListView.builder` per day group, and Ledger
  uses `SliverList.separated`.
- Receipt thumbnails are decoded and downsized on an isolate
  (`receipts.dart:257`) and cached, and pickers cap images at 1600 px.
- Insights memoises its full computation per (store revision, filters, day).
- `sync_tokens.py --check` passes, and no secrets are tracked.

## 4. Suggested fix order

1. H1 + H2 together (one web drawer change plus a LAN round-trip test).
2. H4 (History filter split) and M1 (one payment helper).
3. H3 + M3 (LAN broadcast: early return, single adapter, diff/debounce).
4. M2 (root `Selector`, Home/History memo), measured with `test_perf/`.
5. M4 + M9 (web bundle and serving), then M5/M6 (web tokens, currency,
   theme).
6. Docs (M10) and the low items as time allows.
