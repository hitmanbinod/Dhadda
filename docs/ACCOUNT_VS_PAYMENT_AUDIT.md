# Accounts vs Payment methods — code audit

Read-only audit of the current working tree on branch `design-refinement`.
No app code was changed for this document.

## a. Models and fields

**`Account` — `lib/models.dart:167-229`**

| Field | Type | Notes |
|---|---|---|
| `id` | `String` | stable local id; e.g. seeded `acct_cash`, `acct_bank`, `acct_card`, `acct_ewallet` |
| `name` | `String` | display label (user-editable) |
| `type` | `String` | comment says `cash \| bank \| card \| wallet \| other` — **this is payment vocabulary stored on the account** |
| `color` | `int` | ARGB; `0` means use accent/default |
| `sortOrder` | `int` | list ordering |
| `archived` | `bool` | soft-delete |

There is **no** `icon` field and no `iconData` getter on `Account` (contrast `Category.iconData` in `lib/models.dart:93` and `Project.iconData` at `:482`). `toJson`/`fromJson`/`copyWith` carry only the six fields above. Accounts are persisted in `Snapshot.accounts` (`lib/models.dart:523`) and in the Drift `Accounts` table (`lib/data/app_db.dart:15-28`).

**`Txn` — `lib/models.dart:258-315`**

| Field | Type | Notes |
|---|---|---|
| `id` | `String` | local uuid |
| `type` | `String` | `'expense' \| 'income'` |
| `amount` | `double` | |
| `categoryId` | `String` | |
| `date` | `int` | epoch milliseconds |
| `note` | `String` | |
| `mode` | `String` | `cash \| bank \| card \| ewallet` — the **payment method** |
| `accountId` | `String` | the **account**; `''` = derive from mode (legacy data) |
| `projectId` | `String` | event id, `''` = none |

`Txn.effectiveAccountId` (`lib/models.dart:283-284`) returns `accountId`, or `accountIdForMode(mode)` when `accountId` is empty. So an entry carries **both** concepts, and legacy entries can derive one from the other.

Answer to the question: yes, `Txn` has an account id (`String accountId`) and a payment method (`String mode`). `Account` itself has no payment-type field by name, but its `type` field uses payment-method values.

## b. Places where the two concepts are mixed

1. **`lib/models.dart`**
   - `Account.type` (`:170`) — payment-method vocabulary on an account.
   - `accountIdForMode(String mode)` (`:232-237`) — payment mode → account id.
   - `modeForAccountType(String type)` (`:239-244`) — account type → payment mode.
   - `defaultAccounts()` (`:246-256`) — seeds `Cash`, `Bank`, `Card`, `E-wallet` as **accounts**, so the seeded account list is a list of payment methods.
   - `Txn.effectiveAccountId` (`:283`) — derives account from payment mode.
2. **`lib/screens/accounts_screen.dart`** — `class AccountsScreen` (`:29`).
   - `_types = ['cash','bank','card','wallet','other']` (`:11`) and `_iconFor(String type)` (`:13-21`) are the Add/Edit account dialog's **Type** choices and glyphs (`:319-330`); add defaults to `type = 'cash'` (`:293`, `:334`). The account screen is therefore choosing a payment method as the account's "type".
   - `accountTint(AppColors, Account)` (`:21-23`) uses the account colour only; the account list rows show a colour dot, not the glyph.
3. **`lib/screens/add_screen.dart`** — `class AddScreen`.
   - `_accountIcon(String type)` (`:18-26`) draws account tiles with payment-method glyphs.
   - `_accountSection`/`_accountTile` (`:433-499`): tapping an account tile sets `_mode = modeForAccountType(a.type)` (`:467`) — selecting an ACCOUNT also overwrites the PAYMENT METHOD.
   - Save writes both `accountId: _accountId` and `mode: _mode` (`:867`).
4. **`lib/widgets/entry_actions.dart`** — `showEntryActions` / `_showEditDialog`.
   - `_modes = ['cash','bank','card','ewallet']` (`:13`) are payment methods.
   - Edit dialog derives `accountId` from `txn.mode` when absent (`:45-48`).
   - The **Account** dropdown's `onChanged` sets `mode = modeForAccountType(store.accountOf(accountId).type)` (`:173-176`) — again coupling the two. This dialog has no separate labelled "Payment" control.
5. **`lib/insights.dart`** — `class PaymentSlice` (`:13`) and `class HowYouPay` (`:31`); `computeHowYouPay` (`:48-99`) groups expense by **effective account id** (`accountIdFor`), labels slices with account names and colours, and calls the tail `Other accounts`. The class/feature is named as a payment breakdown but is an account breakdown.
   - `lib/screens/insights_screen.dart`: `SectionHeader('How you pay')` (`:141`) and semantics label (`:346`).
   - `lib/main.dart:393` and `lib/screens/history_screen.dart:49` describe the same legend as filtering History **by account** (`HistoryDayRequest.openAccount`).
6. **`lib/store.dart`**
   - `accountIdForModeOrDefault(String mode)` (`:1265-1267`) maps a payment mode to an account.
   - `:1369` and `:1414` derive `mode` from `Account.type` when creating/renaming accounts.
   - `:1924` memoizes the account split for the "How you pay" card.
7. **Ingest paths** — `lib/main.dart:264` and `lib/sync/sms_scan.dart:59` set entry `accountId` from `accountIdForModeOrDefault(c.mode)`; `lib/sync/sms_parse.dart:75` `_modeFor(String sender)` infers a payment mode from an SMS sender.
8. **`lib/screens/history_screen.dart:632`** defaults the account filter from `store.accountIdForModeOrDefault(t.mode)`.
9. **`lib/screens/menu_screen.dart:363-370`** — the **Accounts** Settings row uses `Icons.account_balance_wallet_outlined` (a payment-wallet glyph) for account management.
10. **`lib/data/app_db.dart:15`** comment calls accounts "user-made payment accounts"; the `Accounts` table columns are `id, name, type, color, sortOrder, archived, rev, revBy` — no payment id and no icon.

## c. What commit `a29afb1` changed

`a29afb1` (`phone: bank icon as default account icon`) touched three files:

- `lib/screens/home_screen.dart:633` — `Icons.switch_account_outlined` → `Icons.account_balance_outlined` on the Home account button, same 22 dp size, `textSecondary` colour and 48 dp tap target. **Concept: ACCOUNT** (the account switcher affordance).
- `lib/screens/add_screen.dart:18-26` — private `_accountIcon(String type)`: added explicit `'cash' => Icons.money_outlined` and changed the fallback from `Icons.money_outlined` to `Icons.account_balance_outlined`. Called by `_accountTile` in the Add-entry **Account** section. **Concept: ACCOUNT presentation**, but the switch key is `Account.type`, i.e. PAYMENT-METHOD vocabulary.
- `lib/screens/accounts_screen.dart:13-21` — private `_iconFor(String type)`: same explicit-cash addition and bank fallback. Called by the Add/Edit account dialog's **Type** dropdown. **Concept: ACCOUNT presentation keyed by PAYMENT vocabulary.**

The commit changed no model, storage, `mode`, `accountId`, names or data. It only changed which glyph is drawn when an account's `type` is blank/unknown.

## d. What the Home bank button does now; reusable account UI

- In `lib/screens/home_screen.dart`, `_accountRow(...)` (`:564`) renders a `Semantics(button: true, label: 'Switch account')` → `SizedBox(48x48)` → `IconButton(onPressed: () {}, ...)` (`:620-640`). The glyph is `Icons.account_balance_outlined`. **Tapping it currently does nothing** — there is no sheet, no navigation, no callback.
- Reusable pieces that already exist:
  - `AccountsScreen` — `class AccountsScreen extends StatelessWidget` in `lib/screens/accounts_screen.dart:29`; opened from `menu_screen.dart:363-370` (`Key('settings-accounts')`, title `Accounts`) via `Navigator.push(MaterialPageRoute(...))`.
  - Its add/edit sheet: `_accountDialog` (title `Add account` / `Edit account`, `:299`) with a **Type** dropdown (`:312-333`), name field and colour swatches; FAB `Add account` at `:179`.
  - `Store` helpers: `activeAccounts`, `accountsForPicker`, `accountOf` (`lib/store.dart:1227-1271`).
- There is **no** existing account-switch bottom sheet with a checkmark and an "Add account" row. Implementing the documented behaviour would require new UI; this audit did not add it.

## e. Multiple accounts in data

Structurally **yes**: `Account` is a first-class record with a stable `id`, arbitrary `name`, `color`, `sortOrder` and `archived`; lists are persisted in `Snapshot.accounts` and in the Drift `Accounts` table, and `Txn.accountId` selects one account per entry. The user can create any number through `AccountsScreen`'s `Add account` dialog.

In practice the seeds are `defaultAccounts()` (`lib/models.dart:246-256`): `Cash`, `Bank`, `Card`, `E-wallet` — payment methods modelled as accounts. There is **no** built-in `Personal` or `Business` account anywhere in `lib/` (grep for those names returns no account code), and no account-switcher UI on Home. So the data model supports more than one ledger, but the shipped defaults and UI still conflate the two concepts.
