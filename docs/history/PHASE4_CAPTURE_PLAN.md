# Phase 4: Capture (plan)

Status: **4.1 approved by the owner and built on 2026-12-26**, with exact rules for
Siddhartha Bank; other banks wait for sample messages. 4.4 is built (1.12.0); 4.2 is on trial and 4.3 is built with the screen changes under it (1.13.0, 2026-12-27; no real eSewa statement tried yet). Mock for release 4.1: `build/mocks/capture_sms.html`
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

**Approved by the owner on 2026-12-31**, as drawn in `build/mocks/notify/tracking_1.png` to
`tracking_4.png` (git-ignored; the older `payment_apps.html` is superseded). Rewritten on
2026-12-26: the owner wants it to work for any payment app in any country, not only eSewa.

**State, 2026-12-31:** built and tested on made-up messages: the reader, sorting, the Automatic
tracking page, its sheets and the review sheet's questions. **Not built: the Android listener**,
its storage, the manifest entry and the privacy text. It waits for the trial. The screens
that need it stay hidden until then.

**How it reads any app**
1. The user switches on the apps to read. The listener looks at the package name first and
   drops every other app unread.
2. One general reader takes the amount and currency, spent or received, and the shop or person.
   One-time codes, offers, requests, failed payments and balances are left out.
3. If the amount is clear but the direction is not (often another language), it goes to Check
   first and asks "Spent or received?". It never guesses.
4. Exact rules sit on top for apps whose wording is known: Google Wallet (title is the shop,
   text is "PKR 1,399 with Meezan Bank") and eSewa (table below). More are added the same way.
5. A payment in another currency than Dhadda's is left out, as with SMS today.

**Tried on 2026-12-26** with a throwaway script, not app code. The wording comes from tests of
public projects (`azannw/potli`, `vaggelismpomponis/spendlore`, `mohitcdry/hisab`,
`charitraa/Hisab`, `Aayush0966/kharcha`), read for the wording only. Some of it is written in an
app's style rather than captured.
- 36 samples used to choose the words: 34 right. The others: a payment in a foreign currency
  (the script has no home currency) and a ride paid in cash, from a taxi app.
- 15 samples not looked at before: no wrong amount or direction. Four were ready, one of them
  with the wrong shop name ("Google Pay" instead of the shop). Seven Greek payments, one refund
  and one from a shop's own app went to review. Two with the amount only in the title were
  missed, so the title has to be read too.
- Today's SMS reader understands only "Rs" and "NPR" here: 1 of 15 made-up samples from other
  countries.

**eSewa** (`com.f1soft.esewa`; no reference number in any of them):

| Title | Wording | Tells |
|---|---|---|
| Fonepay Payment | "Your transaction of Rs. 90.0 for Fonepay Payment has been successfully completed." | amount, **no shop** |
| Send Money | "You have successfully transferred Rs. 320.0 to NAME." | amount, person |
| Bank Withdraw | "Your transaction of Rs. 100.0 for Bank Withdraw has been ..." | own money |
| (sender's name) | "You have received NPR. 1000.0 from NAME in your eSewa account." | amount, sender |

**What is built**
1. The listener. It keeps title, text and time of the chosen apps in the app's private storage
   until the owner has checked them, then deletes them (one-time codes and what is no payment
   go at the next opening). The privacy text must say so before this ships.
2. The general reader and the exact rules, tests first.
3. The same records, duplicate checks, own-money pairing and review sheet as bank SMS. One
   payment can arrive three ways (bank SMS, bank app, Google Wallet): same amount close in time
   is asked, not added twice. Without a reference, a repeat is recognised by app, time and text.
4. Settings: the "SMS" section goes, and Data gets one row, "Automatic tracking". Its page holds
   bank SMS and app notifications, with a sheet of known payment apps found on the phone, each
   with a switch, and "Add another app".
5. The explanation comes first, then Android's own notification access page. The sheet and the
   row say when access is missing or the listener has stopped.
6. Review only at first. Auto takes an app only after its rules have passed on real payments.
7. In the review sheet, tapping a row's icon picks its category.

**Finding the apps without seeing every app.** Google Play treats the list of installed apps as
personal data and restricts `QUERY_ALL_PACKAGES`, so it is not used. Known payment apps are named
one by one in the manifest, which Android allows. "Add another app" lists every app that can be
opened (a `MAIN`/`LAUNCHER` intent in `<queries>`, no permission), those that sent a notification
first, with a search. Until 2027-01-01 it listed only apps that had sent one, so the first payment
of any other app was missed.

**Limits, to be said plainly**
- Only payments made after it is switched on, and only apps that notify them.
- Some notifications never name the shop (eSewa QR).
- If the phone stops the listener, a payment swiped away meanwhile is lost. What is still in the
  notification panel is picked up when it reconnects.
- Dhadda has ten currencies (NPR, INR, USD, EUR, GBP, AUD, CAD, AED, JPY, CNY). Someone in
  Pakistan, Bangladesh, Kenya or the Philippines cannot choose theirs. Adding more is a separate
  change to phone and web, not part of 4.2.

**Gate before building the rest:** a small trial on the owner's phone: real eSewa notifications,
the listener still connected on HyperOS after a night, and "Add another app" showing names.

**Trial, first night (checked over adb 2026-12-27 09:13, HyperOS 2, Android 15): it did not
survive.** Read from the system log; the captured notifications were not read.
- 22:08:32: Dhadda Dev was swiped away in the recent apps list. HyperOS ended the whole app
  ("SwipeUpClean"), and the listener with it.
- 22:08:42: Android tried to reconnect the listener. HyperOS refused ("AutoStartManagerService:
  Reject service"), because its own **Autostart** setting is off for Dhadda Dev, as it is for the
  main app. Eleven hours later the listener was still off, though access still showed as allowed.
- **With Autostart on it comes back** (one swipe, 2026-12-27 09:23): the same "SwipeUpClean" ended
  the app, and the listener was connected again within two seconds. Autostart was set over adb with
  the owner's OK, for Dhadda Dev only. Still to pass: a whole night, and real payments.
- Opening the app does not reconnect a stopped listener (two minutes open, still off). Switching
  notification access off and on does.
- So 4.2 also needs: a step that explains Autostart and opens it on phones that have it (HyperOS
  has a page for it; other makers not checked), the row in Settings going by whether the listener
  is really connected and not by whether access is allowed, and a reconnect each time Dhadda opens.
  How to reconnect from the app is not proven: `requestRebind` may do nothing here.

**Trial, second start (2026-12-31).** Access and the trial app were gone from the phone; put back at 18:45.
- **Android's restricted settings lock** refused the access switch, because the app was installed from a
  file. It was lifted over adb with the owner's yes, for Dhadda Dev only. Everyone who installs
  the APK from GitHub on a recent Android can meet it. So 4.2 also needs a step that notices access is
  still off after Android's page and explains "Allow restricted settings". Approved from a picture and
  built on the Dart side the same day (`build/mocks/notify/tracking_5.png`). The listener's channel has
  `openAppInfo` and `lockable` in `status` (false below Android 13 and for a copy a store installed).
  **To check on a phone before it ships:** that App info really has "Allow restricted settings" under the three
  dots on HyperOS. It was never seen there, because the lock was lifted over adb.
- Listening since about 19:25 with Autostart off. Autostart was turned on over adb with the owner's yes, and the trial's
  own explanation and four app switches were only on from 20:00:45, so the night counts from there.

**Trial passed (2027-01-01, 08:08).** Read over adb: times and counts, and with the owner's yes two eSewa messages.
- Still listening in the morning. Closed twice by the phone and back by itself: swiped away at 21:45 (2 seconds),
  "clear all" at 23:48 (22 seconds). Short drops in between reconnected within a second.
- eSewa: a real payment arrived in under a second. The other notice was a saved QR picture, which is no payment.
- Seen again after a reconnect, a notice was not stored twice. 17 app names noted, 16 from Android and 1 from the notification.
- **The reader was wrong on the real payment:** eSewa greets and signs its messages, so the exact rules did not match and
  it would have asked "Spent or received?". Fixed, with made-up samples in that shape.
- Not seen: Khalti, PrabhuPAY and BankSmart messages, money received, an eSewa QR payment.

**Built (2027-01-01):** the listener, its storage and channel; the trial code is gone.

**Measured against PennyWise (2027-01-01).** Its public source (main branch, 2026-12-31) was read, and the 483 made-up
messages of its own tests in the currencies Dhadda has were run through both readers. Its *general* reader is the fair
match: PennyWise uses it for every app but the eight banks it has rules for. It was copied roughly into a throwaway
script, and its name and noise checks are simplified there. Messages and script are not in the project (AGPL).

| Of 483 messages | PennyWise's general reader | Dhadda before | Dhadda now |
|---|---|---|---|
| Payment missed | 173 | 10 | 4 |
| Wrong amount | 1 | 7 | 0 |
| Wrong direction | 6 | 9 | 2 |
| Not a payment, but read as one | 2 | 1, and 5 asked about | 1, and 1 asked about |
| Direction asked, not guessed | never asks | 97 | 52 |
| Name missing or different | 139 | 169 | 167 |

- "Before" is after the crash below was fixed. "Now" flatters Dhadda: the rules were improved while looking at these
  messages. Most missing names are labels PennyWise's bank rules make up ("UPI Transaction"). For its eight banks
  PennyWise's own rules stay more exact about names.
- **Crash found and fixed, in bank SMS too:** a word such as "load" or "sent" in long remarks at the end of a message
  broke the reader, and with it the whole scan. 1.17.0 has this. One message can no longer stop the others.
- **Wrong amounts fixed:** "NPR 5,000.00 15/06/2026" was read as 500,000.15 in a notification. Bank SMS was not affected.

| Staying alive and keeping everything | PennyWise | Dhadda |
|---|---|---|
| Notices still on screen after the phone stopped it | not picked up | picked up |
| Asks Android to connect again | no | yes |
| Says so when the phone stopped it, with the way to fix it | no | yes |
| Kept until dealt with | retries for 3 days | 90 days |
| Payments of an app without its own rules | a suggestion, if it sees an account or a name | always shown |
| Direction not clear | takes the first word it knows | asks |
| Text in a list ("3 new messages") | yes | yes, new lines only |
| The same notice posted again at once | dropped | dropped (10 seconds) |
| Notice that stays up | apps the user picked | known payment apps |
| Tells you the moment a payment arrives | yes | **no**, needs the owner's word and a picture first |

| Any installed app can be picked | yes | yes, and apps without an icon once they sent a notification |

Read from code, not from running PennyWise. The same test notifications can't be sent to both apps from a computer: they
come from Android's "Shell", which has no icon, so PennyWise can't be told to read it.

**On the Redmi, 2027-01-01** (Dhadda Dev, 1.18.0 of `e7555d9`, made-up notifications): all 9 payments posted
singly were stored; the same words twice at once, stored once; shop, amount and direction right in the review sheet; a
declined payment left out and a one-time code deleted. How long storing takes was not measured. Swiped away with Autostart on, Android started the listener again at
once and the next three were stored. Found there: a list titled "3 new messages" lost its payments, because of the digit in
the title. Fixed the same day.

**Google Play:** no rule or form for notification access was found on the policy pages (read
2026-12-26); the general rules on explanation and consent apply. See `docs/PLAY_STORE.md`.

### 4.3 File import

**Approved by the owner on 2026-12-27**, CSV files from other banks included. Mock:
`build/mocks/file_import.html`. Version 1.13.0.

**What the eSewa statement looks like.** Not from a file of our own: read in the public code and
tests of `praharshaAdhikari/dhukuti` on 2026-12-27 (no licence: facts only, no code). Its sample
files are made up in eSewa's layout.
- An old Excel file (`.xls`), every cell stored as text.
- Lines at the top: From Date, To Date, Channel, Dr/Cr, Generated On.
- Columns: Reference Code, Date Time, Description, Dr. (out), Cr. (in), Status, Balance (NPR).
  Newest first. Only `COMPLETE` rows moved money.
- Descriptions such as "Paid for ...", "Money transferred from NABIL BANK LTD.", "Fund
  transferred to ...", "Bank transfer charges".

**Reading `.xls` needs no new package** (tried with a throwaway script, not app code): our own
reader, from Microsoft's published format, read files made with Excel. 5,000 rows, Devanagari
included, in 0.4 s on the PC with every balance adding up; 3,000 damaged copies never crashed or
hung. Not timed on the phone. A real eSewa file may still differ from Excel's.

**What is built**
1. A row "Import statement" in Settings, Backup, under Import backup. It opens the file picker.
2. Readers, tests first: eSewa `.xls`; Dhadda's own CSV; any CSV with clear headings (date,
   description, and debit and credit or one amount). What the file is, is decided from its content.
3. The rows go through the sorter, records, category guess, review sheet and Undo that bank SMS
   uses. Always reviewed; nothing is added by itself.
4. **Already added:** eSewa by Reference Code; Dhadda's CSV by date and time, type, amount and
   note; other CSVs by reference if there is one, otherwise by date, text and amount. They are
   counted at the top of the sheet. A typed entry that looks the same goes to Check first.
   Two rows that agree in everything but the balance are two payments, and both are offered.
5. **Own money:** loads from a bank are asked once per bank name and remembered, not once per row.
   The sorter remembers numbers only today, so this is an addition to it.
6. **All or nothing:** a row that can't be read, or balances that don't add up in an unfiltered
   eSewa file, refuses the whole file. A filtered file is fine.
7. A date that can be read day first or month first is settled by the rest of the file, or asked
   once. Dates in BS are not read in CSVs from banks.
8. A statement in another currency than Dhadda's is refused, with the reason.
9. The picker's copy of the file is deleted after reading.

**Not in it:** PDF and `.xlsx`; password-protected files; sharing a file to Dhadda from another
app; the web page (phone only, row in `design/PARITY.md`).

**With 4.2 later:** the same eSewa payment can come first as a notification, which has no reference.
Matching those one to one by time and amount belongs to 4.2, or a month's file would ask about each.

**Before release:** the owner imports one real eSewa statement in Dhadda Dev and says whether the
counts and a few rows are right. Nothing from it needs to be pasted.

**Screen changes asked for with it** (owner, 2026-12-27). Mock: `build/mocks/sms_details.html`,
**approved and built 2026-12-27**. Same version, 1.13.0.
1. **Transaction details** get a part "From SMS" when the entry came from one, after PennyWise's page:
   the bank and account ending, "What was this?" and "Original SMS", which opens in place.
   - The SMS is **looked up on the phone** by the record's id and time when the page opens, not saved, so
     decision 8 stands and it works for entries already added. No SMS found (deleted, no permission,
     another phone): that row is left out. One-time codes never make entries, so none can show.
   - "What was this?": Moved between my accounts (takes the entry out, marks its record as moved, with
     Undo) or Shared with someone (the Split sheet that exists).
   - Not taken from PennyWise: Exclude from analytics (would change every total), Classification (that is
     Account here).
2. **The account question** becomes "Between your own accounts?" with the weekday, time and the bank's own
   words, and Yes, No, Not sure. Not sure goes to Left out: not counted, not asked again, can be added.
   Without an account number an answer holds for that one transfer only.
3. **Select all** beside Ready in the review sheet, for SMS and files. It never ticks Check first.
4. **Home's money bar opens:** Spent and Income go to History for the month on show with that type; Lent out
   goes to Ledger, loans still owed to you. A long amount no longer glides when tapped.
5. **Half ring** is the default for By category. Phones on Bar switch once, like the Events default did
   (`home_events_v1`); a later choice is kept. Phone and web.

### 4.4 Bulk select in History

Built 2026-12-27 as 1.12.0. Mock: `build/mocks/bulk_select.html`, approved with bar B (names).

Style chosen by the owner on 2026-12-27 from PennyWise's screen, in Dhadda's own look.

- **Tap opens, hold selects** (owner). Hold no longer opens the entry. While selecting, a tap adds
  or removes. Inside an event, holding an entry selects it; holding the event's title opens its menu.
- **Selected rows** fill with the accent, the whole row; text and amount take `onAccent`.
- **Top bar while selecting:** close, the count in the middle, Select all. Nothing else.
- **Money card:** Spent, Income and Net of the selected entries only.
- **Bottom bar:** a floating bar replaces the tab bar and Add: Category, Account, Group, Event,
  Delete (Group instead of Payment: owner), icons with names (owner).
- **Group:** each entry is copied into the group as paid by You, split equally; it stays in History.
  Expenses only. The group record's id is made from the entry's id, so an entry can be in one group
  once, with no schema change. One already there, or already split with someone, is skipped and said.
- **Filters** keep working; an entry filtered out is unselected. Back leaves; swipe to delete is off.
- **Category** needs only expenses or only income, the rule the web page has.
- **Undo** for every change, putting back each entry's old value. Delete asks first; entries that
  were split ask whether to keep their loans, as today.
- **Web** has Category, Event and Delete already; and now Account. Groups are phone only.
- **Checked:** one save for the whole selection, all or nothing (a failed one of 500 left nothing
  behind). Scratch database of 5,000 entries on the PC: 50 changed in 36 ms, 500 in 0.2 s, 5,000
  in 2.2 s; 500 deleted in 0.4 s. Not timed on the phone.

## Left out

Receipt and screenshot reading (OCR), links to banks or wallets online, account balances,
SMS read in the background.

## Still needed from the owner

- **For 4.1:** bank names, and 3 or 4 SMS from each (money out, money in, wallet load,
  failed), with names, numbers and codes changed.
- **For 4.2:** the trial on the owner's phone: Autostart on, a night, a real payment.
- **For 4.3:** one real eSewa statement tried in Dhadda Dev.
