# Phase 4: Capture (plan)

Status: **4.1 approved by the owner and built on 2026-12-26**, with exact rules for
Siddhartha Bank; other banks wait for sample messages. 4.2 to 4.4 are not started. Mock for release 4.1: `build/mocks/capture_sms.html`
(git-ignored; `mocks` entry in `.claude/launch.json`).

## Intent

Get entries in with less typing, without ever adding a wrong one or the same one twice.
The bar is PennyWise's SMS import. It must work for everyday use in Nepal, including apps
such as eSewa that send no SMS. Everything stays on the phone.

## What exists today (checked in `lib/`, 2026-12-25)

- **SMS import** (`sync/sms_parse.dart`, `sms_scan.dart`; `_runAutoSms` in `main.dart`):
  reads the latest inbox messages (100 by hand, 60 in Auto, at most 90 days old), one
  generic parser, an optional sender list, a dialog to tick entries.
- **The parser is not reliable.** A probe with six made-up messages:

  | Message | Today |
  |---|---|
  | One-time code for a payment of NPR 500 | adds an expense of 500 |
  | "Payment of Rs. 750 failed" | adds an expense of 750 |
  | Balance 52,300 written before a debit of 1,200 | adds 52,300 |
  | "You have received a payment of Rs 2,000" | adds an expense, not income |
  | Offer: "Get NPR 100 cashback on your next payment" | adds an expense of 100 |
  | "debited by 500.00" with no currency sign | ignored |

- **Also wrong, read from the code:**
  - Switching Auto on adds every match among the last 60 messages without asking.
  - Money received is filed under an expense category (`categorizeSms`).
  - Loading a wallet from a bank counts as spending.
  - The shop goes into the note, never into Merchant.
  - Read messages are remembered only in `expense_sms_ids_v1`, by the phone's own message
    number. A new phone or a restored backup does not have that list.
- **CSV:** export only. `file_picker` is already used for backups.

## Research (2026-12-25)

- **PennyWise** (AGPL: borrow ideas, never code): a fingerprint of sender, amount and
  text, plus the bank's reference; deleted entries are remembered. Parsers for 13 Nepali
  banks and finance companies; none for eSewa, Khalti, NIC Asia or Global IME.
- **Kharcha** (`Aayush0966/kharcha`, MIT): reads eSewa's "You have received NPR ..."
  notification, treats a load to your own number as a transfer, and pairs the two sides.
- **eSewa:** Excel statement download inside the app (its blog, 2019).
  That it notifies payments you make was found on 2026-12-26 (see 4.2).
- **Notification access:** an app installed outside a store may first need "Allow
  restricted settings". HyperOS can stop the listener, and what arrives then is lost.

## Decisions (owner, 2026-12-25)

1. **Sources:** bank SMS, notifications from payment apps that send no SMS, and files.
   Notification access is allowed. It replaces the first draft's "no notification capture".
2. **Which apps:** only payment apps the owner switches on. Everything else is ignored and
   never saved.
3. **Own money:** moving it (bank to eSewa, eSewa to bank, bank to bank, cash from an ATM)
   is neither spending nor income. It counts as own money when both sides show up, or the
   message shows an account or number saved as yours. Otherwise Dhadda asks once and
   remembers. It never decides from the amount alone.
4. **Moved money** stays out of History and totals. It is listed in the review sheet, and
   can be added from there.
5. **Charges:** a charge stated in the message is added as an expense, even on own money.
6. **Auto** adds only clear messages and holds doubtful ones for review. A bank or app is
   added automatically only after its rules pass on real messages; all others go to review.
7. **Duplicates:** the same reference is added once; different references are both kept.
   With no reference, the same amount close in time (or matching a typed entry) is asked.
   Deleted entries never come back.
8. **Merchant and note:** the cleaned shop or person goes to Merchant, the bank's remarks
   to Note. An unreadable name is left empty. The full message is not saved. Merchant
   exists only on expenses, so a person who sent money goes into the note.
9. **Refunds and reversals** always go to review.
10. **When:** SMS is read when Dhadda opens. Notifications are kept on the phone as they
    arrive and handled on the next open. No new SMS permission.
11. **First scan:** the last 90 days, always to review. Auto takes only messages that
    arrive after it is switched on.
12. **Learning:** changing an imported entry's category offers "Always put ... in ...?",
    the prompt and rules the Add screen already has, now also matching Merchant.
13. **Backups:** references and fingerprints are kept with the entries and go into
    backups, as codes and not as message text.
14. **Version and branch:** 4.1 is 1.11.0 on `feat/capture`, created by the owner from
    `feat/ledger-settings`. Releasing 1.10.0 is a separate decision.

## Releases

### 4.1 Bank SMS (1.11.0)

1. **Parser**, tests first: leave out one-time codes, failed payments, offers and payment
   requests; amount never the balance; income by direction; merchant, remarks, reference
   and charge read separately; income gets an income category.
2. **Duplicate store:** a database step for references and fingerprints, including those
   of deleted entries, in backup and restore. Tests: upgrade from schema v16, restore on
   an empty phone, rescan, delete then rescan, two payments of the same amount.
3. **Own money:** pairing, saved accounts and numbers, and the "Is this yours?" question.
4. **Review sheet** in place of the dialog: one "Is this account yours?" at a time, Check
   first, Ready, then Moved between your accounts and Left out, folded. Messages left unticked
   can be added from Left out.
5. **Auto:** the same rules, from switch-on only, with one Undo for the batch. "Scan
   messages" and Settings show how many wait for review.
6. **Per-bank rules** from sample messages, anonymised before they enter the repository.
   Without samples a bank stays review-only.

### 4.2 Payment app notifications

Draft, **not approved**. Mock: `build/mocks/esewa.html`. Starts with eSewa alone; Khalti,
IME Pay and others follow once a real notification from each has been seen.

**What eSewa posts** (package `com.f1soft.esewa`; test data of the public repositories
`mohitcdry/hisab`, `charitraa/Hisab` and `Aayush0966/kharcha`, read 2026-12-26 for the wording
only, no code taken; not yet seen on the owner's phone):

| Title | Wording | Tells | 4.1's reader (tried) |
|---|---|---|---|
| Fonepay Payment | "Your transaction of Rs. 90.0 for Fonepay Payment has been successfully completed." | amount, **no shop** | spending, right |
| Send Money | "You have successfully transferred Rs. 320.0 to NAME." | amount, person | misses it |
| Bank Withdraw | "Your transaction of Rs. 100.0 for Bank Withdraw has been ..." | own money | spending, **wrong** |
| (sender's name) | "You have received NPR. 1000.0 from NAME in your eSewa account." | amount, sender | income, name lost |

No reference number in any of them. Top-ups, bills, refunds and failures: wording not known.

**What is built**
1. A listener that looks at the package name first and drops every other app unread. For
   eSewa it keeps title, text and time in the app's private storage until Dhadda next opens,
   then deletes them. The privacy text must say so before this ships.
2. Exact rules for the four wordings, tests first. Any other wording that states an amount goes
   to Check first.
3. The same records, duplicate checks, own-money pairing and review sheet as bank SMS. With no
   reference, a repeat is recognised by app, time and text; two equal payments are two entries.
   Bank to eSewa pairs with the bank's SMS.
4. Settings: the "SMS" section becomes "Payments", with one row and switch per app. An
   explanation comes first, then Android's own notification access page. The row says when
   access is missing or the listener has stopped.
5. Review only at first. Auto for eSewa waits until its rules have passed on real payments.
6. A payment without a shop is called "eSewa payment". In the review sheet, tapping a row's
   icon picks its category, since nothing in the message can suggest one.

**Limits, to be said plainly**
- Only payments made after it is switched on. Older ones need the statement (4.3).
- QR payments never name the shop.
- If HyperOS stops the listener, a payment swiped away meanwhile is lost. What is still in the
  notification panel is picked up when it reconnects.

**Gate before building:** one real notification of each kind on the owner's phone, and a
trial that the listener stays connected on HyperOS overnight.

**Google Play:** no rule or form for notification access was found on the policy pages (read
2026-12-26); the general rules on explanation and consent apply. See `docs/PLAY_STORE.md`.

### 4.3 File import

The eSewa statement and Dhadda's own CSV: pick a file, preview, skip what is already there,
add, with Undo. Reading Excel must not add a package without the owner's OK.

### 4.4 Bulk select in History

Select several entries, then change category, account or payment, or delete with Undo.
To settle at its mock: how selecting starts, since long press opens the entry today.

## Left out

Receipt and screenshot reading (OCR), links to banks or wallets online, account balances,
SMS read in the background.

## Still needed from the owner

- **For 4.1:** bank names, and 3 or 4 SMS from each (money out, money in, wallet load,
  failed), with names, numbers and codes changed.
- **For 4.2:** approval of the plan and mock, and real eSewa notifications to check against.
- **For 4.3:** the column headings and two or three rows of an eSewa statement.
