# Phase 4: Capture (plan)

Status: **draft, waiting for the owner's OK**. Nothing is built. Mock for release 4.1:
`build/mocks/capture_sms.html` (git-ignored; `mocks` entry in `.claude/launch.json`).

## Intent

Get entries in with less typing, without ever adding a wrong one: bank SMS that can be
trusted, fixing many entries at once in History, and bringing records in from a CSV file.
Offline as before: no new permission, no new dependency, nothing leaves the phone.

## What exists today (checked in `lib/`, 2026-12-25)

- **SMS import** (`sync/sms_parse.dart`, `sms_scan.dart`; `_runAutoSms` in `main.dart`):
  reads the latest inbox messages (100 by hand, 60 in Auto), one generic parser, an
  optional sender list, a dialog to tick entries. **Auto mode adds without asking.**
- **The parser is not reliable.** A probe with six made-up messages:

  | Message | Today |
  |---|---|
  | One-time code for a payment of NPR 500 | adds an expense of 500 |
  | "Payment of Rs. 750 failed" | adds an expense of 750 |
  | Balance 52,300 written before a debit of 1,200 | adds 52,300 |
  | "You have received a payment of Rs 2,000" | adds an expense, not income |
  | Offer: "Get NPR 100 cashback on your next payment" | adds an expense of 100 |
  | "debited by 500.00" with no currency sign | ignored |

  These are not real bank messages; real ones are needed before per-bank rules.
- **History:** one entry at a time. Long press opens the entry; swipe deletes.
- **CSV:** export only (`date,type,amount,category,mode,note,account`). `file_picker` is
  already used for backups.

## Releases

### 4.1 SMS you can trust

1. Leave out one-time codes, failed or declined payments and offers.
2. Never take a balance as the amount; money received is income; read "debited by 500".
3. A review sheet instead of the dialog, listing what was left out and why.
4. A message that matches an entry already recorded (same amount, same day) starts
   unticked.
5. Auto mode follows the same rules, skips the look-alikes and offers Undo.
6. Per-bank rules (test first) from the owner's sample messages, with account numbers and
   names replaced before they are saved in the repository.

### 4.2 Bulk select in History

Select several entries, then change category, account or payment, or delete with Undo.
To settle at its mock: how selecting starts, since long press opens the entry today.

### 4.3 CSV import

Dhadda's own CSV columns first: pick a file, preview, skip rows already there, match
unknown categories, then add, with Undo. Other apps' formats only if asked for.

## Left out

Reading SMS in the background, notification capture, receipt scanning, cloud or bank
links.

## Owner decisions needed

- **A** Order: SMS first (recommended: wrong entries can be added today), History, CSV.
- **B** Sample SMS from each bank and wallet in use, with numbers and names replaced.
- **C** Version and branch. Phase 3 (1.10.0) is on `feat/ledger-settings`, not merged.
