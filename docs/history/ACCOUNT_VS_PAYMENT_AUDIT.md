# Accounts vs Payment methods — code audit

Read-only audit of the working tree on branch `design-refinement` (HEAD
`91a67e8`). No app code was changed. This document is the code-level inventory
of the **legacy `Account` concept**, which today is always a **PAYMENT METHOD**.

## 0. Scope and the one fact that matters

Today the "Accounts" list in the Home bottom sheet (`AccountSwitcherSheet`), the
Settings → Accounts screen (`AccountsScreen`) and the Add-entry picker
(`AddScreen._paymentRow`) is **Cash, Bank, Card, E-wallet**. Those are payment
methods. The app has **no Personal/Business account concept yet**.

| Concept | UI word | Code today | Status |
|---|---|---|---|
| Whose books an entry belongs to (Personal / Business / custom) | "Account" | intended code class `Ledger`, entry field `ledgerId` | **Not implemented.** No `Ledger` class, no `ledgerId`/`ledger_id`, no Personal/Business seed, no separate column. Only the canonical doc sections (`docs/PROJECT_CONTEXT.md`, `archive/legacy-docs/PROJECT_GUIDE.md`) and early UI affordances exist. |
| How an entry was paid or received | "Payment" | **legacy `Account` class**, `Txn.mode` | **Implemented**, but misnamed: `Account` *is* the payment-method record. Do not rename yet. |

The new concept's UI is partial: `lib/widgets/account_switcher_sheet.dart`
(opened by the bank icon on Home, `home_screen.dart:644-657`), Home's
`currentAccountId` scoping (`home_screen.dart:76,171-177`), and the
Insights → History account filter (`main.dart:398-400,609-623`,
`insights_screen.dart:36-38`). All of them still read `store.activeAccounts`,
i.e. the payment methods listed above. Do not read them as evidence that the
ledger split is done.

---

## 1. Files and classes where the legacy `Account` (= payment method) appears

### 1a. Domain / persistence core

| File | Classes / identifiers |
|---|---|
| `lib/models.dart` | `class Account` (`:167-229`) with `id, name, type, color, sortOrder, archived`; `toJson` (`:184-191`), `fromJson` (`:193-200`), `copyWith` (`:202-215`), `==`/`hashCode` (`:217-228`). `type` is payment vocabulary: `cash \| bank \| card \| wallet \| other` (`:170`). `accountIdForMode` (`:232-237`), `modeForAccountType` (`:239-244`), `defaultAccounts()` (`:246-256`) seeds `acct_cash/Cash/cash`, `acct_bank/Bank/bank`, `acct_card/Card/card`, `acct_ewallet/E-wallet/wallet`. `Txn` (`:258-315`); `Snapshot.accounts` (`:523`, written `:548`, decoded `:567`). |
| `lib/data/app_db.dart` | Comment "Round 3: user-made payment accounts" (`:15`); `class Accounts extends Table` (`@DataClassName('AccountRow')`, `:16-28`); `Transactions` (`:60-82`) with index `idx_transactions_account` (`:66`), `accountId` nullable (`:73`), `mode` (`:76`); `AppDb.dbSchemaVersion` (`:207`). |
| `lib/data/app_db.g.dart` | Generated mapping: `$AccountsTable` / `AccountRow` / `AccountsCompanion`; `transactions.account_id` and `mode` columns, verification, JSON names and filters (`:1427-1640`, `:4327`, `:5276`, `:5359`). |
| `lib/data/domain_store.dart` | `DomainData.accounts` (`:16`, default `:23`), `saveAccounts` (`:154`), `decodeLegacyDomain(accts:)` seeds defaults (`:212-226`). |
| `lib/data/prefs_domain_store.dart` | `kAccts = 'expense_accounts_v1'` (`:14`), load (`:42-48`), `replaceAll` (`:56-59`), `saveAccounts` (`:83-85`). |
| `lib/data/drift_domain_store.dart` | `SyncType.acct → 'accounts'` (`:18-26`), `_toAccount` (`:80-87`), `_accountCompanion` (`:89-103`), `_txnCompanion` writes `accountId`/`mode` (`:105-118`), `_toTxn` reads them (`:120-130`), load/save accounts (`:265`, `:324`). |
| `lib/store.dart` | `accounts = defaultAccounts()` (`:80`), load/restore (`:243`, `:452`), legacy prefs read `'expense_accounts_v1'` (`:669-673`), migration payload (`:416-422`). Account helper block `:1225-1427`: `activeAccounts` (`:1227`), `accountOf` (`:1233`), `accountName` (`:1244`), `accountEntryCount` (`:1248`), `accountsForPicker` (`:1254`), `accountIdForModeOrDefault` (`:1265`), `_writeAccounts` (`:1273`), `addAccount` (`:1288`), `updateAccount` (`:1311`), `reorderAccounts` (`:1321`), `archiveAccount` (`:1338`), `deleteAccount` (`:1345`), `mergeAccount` (`:1364`), `setEntryAccount` (`:1402`). Transaction writes `mode`/`accountId` (`:1110-1165`, `:1380`, `:1414`); `toSnapshot()` includes accounts (`:2063-2074`); import seeding (`:2188-2190`); `_acctContent` (`:2416-2419`); v1→v2 accounts (`:2558-2568`); merge seeding (`:2674-2710`); v2 txn fields (`:2801-2808`). |

### 1b. Flutter UI

| File | Identifiers / locations |
|---|---|
| `lib/screens/add_screen.dart` | `_accountIcon(String type)` (`:21-28`: cash→`money_outlined`, bank→`account_balance_outlined`, card→`credit_card_outlined`, wallet→`account_balance_wallet_outlined`); `_mode` (`:63`), `_accountId` (`:64`), prefill from `txn.mode`/`accountIdForMode` (`:94-99`); "Payment" header (`:214`); `_paymentRow` (`:384-393`) iterates `store.activeAccounts`; `_paymentTile(Account a, …)` (`:396-…`), tile keys `add-account-<id>` (`:403`), tap sets `_accountId` **and** `_mode = modeForAccountType(a.type)` (`:412-415`); save writes both fields (`:802-803`, `:836-837`). |
| `lib/widgets/entry_actions.dart` | `_modes = ['cash','bank','card','ewallet']` (`:13`); mode/accountId init (`:45-48`); `updateTransaction(mode:, accountId:)` (`:76-77`); edit-dialog dropdown labelled **"Account"** (not "Payment") (`:161-177`) whose `onChanged` sets `mode = modeForAccountType(...)` (`:175`). |
| `lib/screens/accounts_screen.dart` | `_types = ['cash','bank','card','wallet','other']` (`:11`), `_iconFor` (`:13-19`), `accountTint(AppColors, Account)` (`:22-23`), `class AccountsScreen` (`:27`); list/actions (`:35-225`), delete/edit/merge dialogs (`:240-445`) with raw **Type** choices `cash/bank/card/wallet/other` (`:312-333`). |
| `lib/widgets/account_switcher_sheet.dart` | `class AccountSwitcherSheet` (`:11`) — new-concept UI, but its rows come from `store.activeAccounts` (`:45`, `:75-82`); "Add account" row (`:83-96`); default glyph `Icons.account_balance_outlined` (`:108`). |
| `lib/screens/home_screen.dart` | `currentAccountId` (`:76,79,91-92`), scoping of Home data (`:171-177`), `_accountRow` (`:589-…`), "Switch account" semantics (`:644`), key `home-account-switch` (`:649`), opens the switcher (`:652-657`), account caption on recent rows (`:1719`). |
| `lib/main.dart` | `_currentAccountId` (`:104`); legacy ingest `accountId: store.accountIdForModeOrDefault(c.mode)` (`:268`); `_openHistoryAccount` (`:398-400`); wiring (`:609-610`, `:623`). |
| `lib/screens/history_screen.dart` | `_accountId` (`:55-56`), `openAccount()` (`:64-67`), filter (`:138,166,631-642`), captions (`:597,654,843`), search hint "modes" (`:399`), CSV `accountName` callback (`:1606`). |
| `lib/insights.dart` | `kOtherAccountsId` (`:10`), `class PaymentSlice` (`:13-28`), `class HowYouPay` (`:31-39`), `computeHowYouPay` (`:48-99`) groups by **account** (i.e. payment method), labels `'Unknown account'` (`:81`), `'Other accounts'` (`:90`). |
| `lib/screens/insights_screen.dart` | `onOpenAccount` (`:36-38`), `SectionHeader('How you pay')` (`:141`), semantics (`:346`), legend tap (`:395-404`). |
| `lib/repeat_suggestions.dart` | `RepeatSuggestion.mode` (`:8`), `.accountId` (`:9`), copied from `Txn` (`:61-62,73,92-93`). |
| `lib/sync/sms_parse.dart` | `ParsedSms.mode` (`:14,24`), `_modeFor(String sender)` (`:75-83`) infers `ewallet`/`bank`. |
| `lib/sync/sms_scan.dart` | `accountId: store.accountIdForModeOrDefault(c.mode)` (`:59`). |
| `lib/widgets/event_branch_group.dart`, `lib/screens/category_entries_screen.dart` | Account caption `store.accountName(t.effectiveAccountId)` (`:172`, `:94`). |
| `lib/screens/menu_screen.dart` | Settings row "Accounts" (`:363-370`); "Account & avatar" sheet (`:705`). |

### 1c. Web surfaces

- `webapp/app.js` — settings row "Accounts" → Manage (`data-act="accounts"`, `:350`), card titled "Account" (`:357`), modal "Account & avatar" (`:404-406`). No Cash/Bank/Card/E-wallet or Payment UI exists in the shipped JS web app (parity gap).
- `webapp/sync.js:20` — v2 key map `accounts:'accounts'`; `:167` clears the five legacy prefs keys.
- `archive/web-v2-prototype/app.js:341,344,391` and `archive/web-v2-prototype/sync.js:167` — same in the experimental prototype.
- `assets/webapp/main.dart.js` — embedded compiled Flutter bundle: seeded `acct_cash/"Cash"`, `acct_bank/"Bank"`, `acct_card/"Card"`, `acct_ewallet/"E-wallet"` (`:153879-153882`), mode list (`:153915`), `accountIdForMode` switch (`:10200-10206`), `effectiveAccountId` (`:59077`), Accounts screen (`:65140`), "How you pay" (`:156441`).
- `design/tokens.json:260,283-285` / `design/tokens.css:193,216-218` / `webapp/tokens.css` — `--form-payment-*` metrics.

### 1d. Native Android

No legacy Account/payment-method concept in Kotlin. Grep hits in `android/` are
incidental (`launchMode`, `resizeMode`, "Dark Mode" comments);
`WidgetData.kt:69-70` reads only PIN/meta prefs and widget SQL touches amounts,
not mode/account. `res/values/strings.xml` has no Account/Payment strings.

### 1e. Tests, docs and design references

- Tests: `test/accounts_test.dart`, `accounts_screen_test.dart`, `insights_pay_test.dart`, `insights_cards_test.dart`, `round3_compat_test.dart`, `migration_test.dart`, `migration_stress_test.dart`, `change_capture_test.dart`, `add_extras_test.dart`, `sms_parse_test.dart`, `fixtures_test.dart`, `settings_restyle_test.dart`, `home_customize_test.dart`, plus widget tests constructing `Txn(mode: …)` (`home_redesign_test.dart`, `history_redesign_test.dart`, `insights_redesign_test.dart`, `bs_ui_test.dart`, `event_visuals_test.dart`, `sync_v2_store_test.dart`, `pull_no_echo_test.dart`, …).
- Docs/design: `docs/history/ROUND3_PLAN.md:29-37,44-48,56,58,61,82`; `archive/legacy-docs/PROJECT_STATUS.md:44-49,71,74,83-88,115-116`; `design/PARITY.md:130-131`; `design/UI_TABS_GUIDE.md:99,196,203,224,296,305-309`; `design/FEATURE_MATRIX.md:74,106,117`; `design/SYNC_PLAN.md:63,78-89`; `design/SYNC_PROTOCOL.md:18,41`; `docs/PERSISTENCE.md:13-16,56-112`; `docs/BACKUP_POLICY.md:8-9`.
- Mockups: `design/reference/dhadda-mock.html:798` (MODES Cash/Bank/Card/eWallet), `:856-864` (`ACCMAP_OLD`), `:908,911,1153,1170,1303`; `design/reference/html-previews/dhadda_oneui_preview.html:149-152`, `design/reference/html-previews/settings_device_mock.html:182`, `design/reference/html-previews/settings_refined_preview.html:219`.
- New-concept-only mockups (untracked `dhadda-design-pack/`): `design/Main.dc.html:116,127,175-179`, `design/dhadda-web-home-v2.html:151,233,242,283`, `design/Edit.dc.html:95`, `docs/OPENCODE_PROMPTS.md:78-79,97-98,112-113`.

---

## 2. Entry fields (all in `lib/models.dart`, `class Txn` `:258-315`)

| Field | Type | JSON key | Default | Purpose today |
|---|---|---|---|---|
| `mode` | `String` | `'mode'` (`:296`, `:311`) | `'cash'` (`:276`) | **Legacy payment method**: `cash \| bank \| card \| ewallet` (`:265`). Written by Add/Edit, SMS ingest, sync merge; read by `effectiveAccountId`, History filter, Insights. |
| `accountId` | `String` | `'accountId'` (`:297`, `:312`) | `''` (`:277`) | Added later as a bridge; `''` means derive from `mode` (`:283-284`). Written alongside `mode`; read for filtering/captions. |

Container fields:
- `Account`: `id, name, type, color, sortOrder, archived` (`:168-173`) — `type` holds payment vocabulary; there is **no** `icon` field and no `ledgerId`.
- `Snapshot.accounts`: `List<Account>` (`:523`), JSON `'accounts'` (`:548`, `:567`).
- Sync v2: `SyncType.acct = 'acct'` (`lib/sync/sync_v2.dart:22`); account record data = `Account.toJson()` + `sortOrder` (`store.dart:2416-2419`); txn v2 `data` carries `'mode'` and `'accountId'` (`store.dart:2801-2808`).
- CSV: `FileSync.buildCsv(..., accountName:)` appends an `account` column (`file_sync.dart:85-103`); `mode` is the 5th column.

**There is no `ledgerId` anywhere in code**, and no `Personal`/`Business` value in any seed or picker.

---

## 3. Storage columns / keys / JSON keys holding this data

### SharedPreferences
| Key | Declared | Holds |
|---|---|---|
| `expense_accounts_v1` | `lib/data/prefs_domain_store.dart:14`; inline `store.dart:669` | JSON list of `Account` objects (payment methods). Seeded with `defaultAccounts()` when absent/empty. |
| `expense_txns_v1` | `store.dart:30`, `prefs_domain_store.dart:15` | JSON txns incl. per-txn `'mode'` and `'accountId'`. |
| `expense_cats_v1`, `expense_loans_v1`, `expense_projects_v1` | `store.dart:29,31,32` | Other domain keys (migration gate only). |
| `expense_meta_v1` | `store.dart:33` | Settings/meta; inner keys include `avatar_style_v1`, `one_handed_choice_v1`, `category_rules_v1`, `home_layout_v1`, `home_events_v1`. |
| `expense_backups_v1` | `store.dart:34` | Up to 5 full v1 snapshot JSON strings. |
| `expense_db_migrated_v1` | `store.dart:38` | `1` = legacy prefs verified in SQLite; never deleted. |
| `expense_sync_v2_v1` | `store.dart:42` | `1` = per-record rev init done. |
| `expense_sync_revs_v1`, `expense_sync_tombs_v1` | `prefs_domain_store.dart:21-22` | Web/fallback v2 revision + tombstone maps. |
| Cloud/LAN keys | `lib/sync/cloud_sync.dart:62-67,181`; `lib/sync/lan_persistence.dart:9` | `expense_cloud_prebackup_v1` stores `store.exportJson()` (full snapshot incl. accounts). |

### SQLite / Drift (`lib/data/app_db.dart`)
- `accounts`: `id, name, type, color, sort_order, archived, rev, rev_by` (`:17-28`, PK `id`).
- `transactions`: `id, type, amount, category_id, **account_id** (nullable), date, note, **mode**, project_id, rev, rev_by` (`:67-82`); index `idx_transactions_account` (`:66`).
- `tombstones` (`:144-152`) — includes `acct/<id>` tombstones from `deleteAccount`/`mergeAccount`.
- Generated DDL/mappers in `app_db.g.dart`: JSON names `'accountId'` (`:1733,1752`), index DDL (`:4327`).

### JSON payload keys
- v1 `Snapshot`: `version, updatedAt, deviceId, deviceName, userName, categories, **accounts**, transactions[].**mode/accountId**, loans, projects` (`models.dart:541-552`).
- v2 envelope: `{format: 2, deviceId, deviceName, exportedAt, records:[{t,id,rev,by,d,parent,data}]}` (`sync_v2.dart:105-111`); account records use `t='acct'`, txn `data` uses `'mode'`/`'accountId'`.

---

## 4. User-visible UI strings (verbatim)

Flutter:
- `lib/models.dart:247-253` — `'Cash'`, `'Bank'`, `'Card'`, `'E-wallet'` (seed labels).
- `lib/screens/add_screen.dart:214` — `'Payment'`; `:403` tile keys `add-account-<id>`; tile labels are `a.name`; `:383` comment "Four equal payment tiles, so E-wallet never lands alone".
- `lib/widgets/entry_actions.dart:165` — `'Account'` (edit-dialog dropdown; mislabels a payment method).
- `lib/screens/accounts_screen.dart` — `'Accounts'` (`:61`), `'Accounts label how you pay. They hold no balance.'` (`:75`), `'No active accounts. Add one below.'` (`:81,85`), `'${a.name}, ${a.type}, $entries entries'` (`:105`), `'$a.type · $entries entries'` (`:135`), tooltips `'Edit','Delete','Archive','Merge into another'` (`:142-164`), `'Keep at least one active account.'` (`:158`), `'Add account'` (`:177`), `'An account with entries cannot be hard-deleted — archive or merge it instead. The last active account is kept.'` (`:181-182`), `'Archived'` (`:190`), `'... entries · hidden from pickers'` (`:205`), `'Unarchive'` (`:215`), `'Merge'` (`:219,438`), `'Has N entries: archive it or merge it into another account.'` (`:249-250`), `'The last active account cannot be deleted.'` (`:255`), `'Delete <name>?'` (`:261`), `'This account has no entries. It will be removed.'` (`:262`), `'Add account'/'Edit account'` (`:297`), `'Name'` (`:307`), `'Type'` (`:316`) with raw `cash/bank/card/wallet/other` (`:327`), `'Colour (optional)'` (`:338`), `'Use default'` (`:371`), `'There is no other active account to merge into.'` (`:409`), `'Merge <name> into…'` (`:417`), `'Target account'` (`:422`).
- `lib/widgets/account_switcher_sheet.dart:72` — `'Accounts'`; `:85` — `'Add account'`.
- `lib/screens/home_screen.dart:644` — `'Switch account'` (Semantics label).
- `lib/screens/menu_screen.dart:366` — `'Accounts'`; `:705` — `'Account & avatar'`.
- `lib/screens/insights_screen.dart:141` — `'How you pay'`; `:346` — `'How you pay. …'`.
- `lib/insights.dart:81,90` — `'Unknown account'`, `'Other accounts'`.
- `lib/screens/history_screen.dart:399` — `'Search notes, categories, modes'`; account-name filter pill/captions (`:597,654,843`).
- `lib/widgets/event_branch_group.dart:172`, `lib/screens/category_entries_screen.dart:94` — account captions via `store.accountName(...)`.
- `lib/screens/add_screen.dart:27,37` (`file_sync.dart`): `'Expense backup'`, `'Copy backup JSON'` (backup UI, no payment word).

Web:
- `webapp/app.js:350` — `'Accounts'` + `'Manage'`; `:357` — `'Account'`; `:404` — `'Account &amp; avatar'`; `:405-406` — `'Name'`, `'Save'`. Same in `archive/web-v2-prototype/app.js:341,344,391`.
- `assets/webapp/main.dart.js` (embedded compiled bundle) — `'Accounts'` (`:65140`), `'Accounts label how you pay. They hold no balance.'` (`:65143`), `'Account'` (`:65413`), `'Name the ways you pay'`/`'Accounts'` (`:68099`), `'How you pay'` (`:156441`), `'Account & avatar'` (`:157170`), seeded Cash/Bank/Card/E-wallet (`:153879-153882`).
- Design mocks (reference only): `design/reference/dhadda-mock.html:798` `'Cash','Bank','Card','eWallet'`; `:1153` `'Any mode'`, `'Mode'`; `design/reference/html-previews/dhadda_oneui_preview.html:149-152` `'Cash','Bank transfer','E-wallet'`.

---

## 5. Schema versions and migrations

| Version constant | Value | Location |
|---|---|---|
| `kSnapshotVersion` | `1` | `lib/models.dart:9` (used `store.dart:2064`; `Snapshot.fromJson` falls back to `1` at `models.dart:561`) |
| `kSnapshotV2Format` | `2` | `lib/sync/sync_v2.dart:15`; envelope `'format'` (`:106`), `detectFormat()` (`:147-159`) |
| `AppDb.dbSchemaVersion` | `3` | `lib/data/app_db.dart:207` (v1 = Phase 2 baseline, v2 = rev/revBy + tombstones, v3 = accounts + receipts) |
| `BackupCrypto.version` | `1` | `lib/sync/backup_crypto.dart:29` (encrypted-backup envelope; plaintext v1 export unchanged) |
| `SyncType.known` | `{txn,cat,acct,proj,loan,topup,repay}` | `lib/sync/sync_v2.dart:19-28` |
| `-v1` prefs suffix | convention | `store.dart:29-42`, `prefs_domain_store.dart:13-22`, `security.dart:15-16,110-111`, `sms.dart:11` |

Mechanisms:
1. **Legacy prefs → SQLite, one time** — `ExpenseStore.load()` (`store.dart:180-217`): marker `expense_db_migrated_v1`; readability check `_legacyDomainReadable` (`:377-381`) and duplicate-ID check `_domainIdsUnique` (`:387-407`); `_migrateLegacyToDb` (`:415-436`) copies all domain data **including accounts**, verifies, then sets the marker. On failure it falls back to `PrefsDomainStore`. Legacy keys are never deleted.
2. **Native schema upgrade** — `AppDb.migration.onUpgrade` (`app_db.dart:212-282`): `< 2` adds `rev`/`revBy`, `tombstones`, indexes; `< 3` creates `accounts`/`receipts`, adds nullable `transactions.account_id`, seeds four deterministic default accounts (`:263-270`), and backfills `account_id` from `mode` via `CASE mode … ELSE 'acct_cash' WHERE account_id IS NULL` (`:273-279`). **`mode` is never rewritten.** A safety copy is taken first by `backupDatabaseBeforeMigration()` (`lib/data/db_recovery_io.dart:14`; web stub `db_recovery_stub.dart:4`).
3. **Ad-hoc legacy handling in `_readLegacyDomain`** (`store.dart:667-693`): account defaults (`:669-673`), empty-category reseed (`:677-681`), one-time Fuel-before-Other insert (`:682-692`).
4. **Meta migrations** in `_readMeta` (`store.dart:596-662`): `avatar_style_v1` (`:616`), `one_handed_choice_v1` gate (`:618-622`), `category_rules_v1` (`:625-629`), `home_layout_v1` (`:630-634`), `home_events_v1` defaults-on (`:635-648`), SMS mode/senders (`:649-658`).
5. **Loan reminder migration** — `_legacyRemindAt()` (`models.dart:373-382`) maps old `remindFreq` values to one-time tomorrow-09:00 (`Loan.fromJson` `:445-447`).
6. **Account-id derivation** — `accountIdForMode` (`models.dart:232-237`), `Txn.effectiveAccountId` (`:283-284`), `accountOf` (`store.dart:1233-1242`), `accountIdForModeOrDefault` (`:1265-1271`).
7. **Snapshot v1 import** — `importSnapshotString` (`store.dart:2162-2319`) seeds `defaultAccounts()` for snapshots with no accounts (`:2188-2190`); `userName` optional (`:2309-2313`). `importFilePayload` (`:2334-2339`) routes to `_importV1File` (`:2383-2407`) / `_importV2File` (`:2368-2381`) / `_importMerged` (`:2346-2366`).
8. **v2 merge compatibility** — `store.dart:2674-2710` adds defaults when a peer has none; `:2780-2808` drops unknown `accountId` to `''` so legacy derivation applies and passes `mode` through.
9. **Sync-v2 init** — `_ensureV2Init` (`store.dart:317-329`); rev-0 baseline means "unknown history".
10. Tests covering this: `test/migration_test.dart`, `migration_stress_test.dart`, `round3_compat_test.dart`, `fixtures_test.dart`; fixture `test/fixtures/phase0/snapshot_legacy.json`.

---

## 6. Functions that create a backup / export

Canonical v1 backup producer:
- `Snapshot toSnapshot()` — `lib/store.dart:2063-2074` (builds `Snapshot(version: kSnapshotVersion, …)` including `accounts`).
- **`String exportJson() => toSnapshot().encode();` — `lib/store.dart:2152`.** This is the function that creates a backup/export string.
- `void _pushBackup(String snapshotJson)` — `lib/store.dart:762-771` (prepends to `expense_backups_v1`, caps at 5). Called from `importSnapshotString` (`:2180`) and `_importMerged` (`:2355`).
- `List<String> get backups` — `lib/store.dart:773-774`; `Future<String> restoreBackup(int index)` — `:2321-2325`.
- `String exportSnapshotV2()` — `lib/store.dart:2527-2540` (v2 record envelope, incl. `acct` records + tombstones).

File / UI entry points:
- `FileSync.fileNameFor(DateTime when)` — `lib/sync/file_sync.dart:11-15` (`expense-YYYY-MM-DD.json`).
- `FileSync.exportJson(BuildContext context, String json, String filename)` — `lib/sync/file_sync.dart:19-57` (share sheet, "Copy backup JSON" fallback).
- `FileSync.buildCsv(String Function(String) categoryName, List<dynamic> txns, {String Function(dynamic)? accountName})` — `lib/sync/file_sync.dart:85-103` (CSV export; `mode` column 5, `account` column 7 when supplied).
- Callers: `_exportBackup` (`lib/screens/menu_screen.dart:93`), `_exportEncrypted` (`:113`, via `BackupCrypto.encrypt(store.exportJson(), …)`), `_exportFile` (`lib/screens/sync_screen.dart:381`), `_exportCsv` (`lib/screens/history_screen.dart:1598-1609`).
- Other backup producers: `createLink()` (`lib/sync/cloud_sync.dart:178-181`) stores `expense_cloud_prebackup_v1 = store.exportJson()`; `backupDatabaseBeforeMigration()` (`lib/data/db_recovery_io.dart:14`) makes the one-time SQLite safety copy.

---

## 7. Conflation points to fix when the ledger split is implemented

These are the places that currently couple payment selection and account identity;
they are documented here, **not changed** by this documentation-only task:

- `lib/screens/add_screen.dart:412-415` — tapping a payment tile sets both `_accountId` and `_mode`.
- `lib/widgets/entry_actions.dart:173-176` — the "Account" dropdown also rewrites `mode`.
- `lib/store.dart:1380,1414` — `mergeAccount` / `setEntryAccount` derive `mode` from `Account.type`.
- `lib/screens/accounts_screen.dart:11,312-333` — account dialog's "Type" choices are payment methods.
- `lib/insights.dart:48-99` — "How you pay" groups by account id, not by `mode`.
- `lib/widgets/entry_actions.dart:165` — the edit-dialog dropdown is labelled "Account" although it selects a payment method; Add already says "Payment" (`add_screen.dart:214`).
