# Changelog

All notable user-facing changes. Dhadda is distributed via GitHub
Releases + F-Droid only.

## 1.21.0 — 2027-01-02 (Gestures, one calendar, Security and About)

- Settings > Security is a page of its own, with new choices: Lock after (at once, 30 seconds, 1, 5 or 15 minutes), and
  Hide in widgets.
- Hold the + and let go on a choice: drops of glass come out of it, and your finger flows into the one you want. Three at
  the start (Add expense, Add loan, Split a bill); pick up to four of nine. A tap on + is the same as before.
- Hold the eye to see hidden amounts until you let go. A tap still shows them for good.
- Shake to hide: a shake hides or shows amounts. Face down to lock: lay the phone on its screen and Dhadda locks, or hides
  amounts when you have no PIN. Both are off at first.
- Settings > Gestures is the page for all of these.
- One calendar everywhere, in the middle of the screen and smaller than before, with an AD | BS switch in its corner. It is
  the same for a day and for a range, and the range can be picked in BS now.
- A tap on the month at Home lists the months; one more tap opens that month. AD | BS there switches the whole app, to compare a month in both calendars.
- The calendar and the drops of the + move smoothly on slower phones too.
- Entering your PIN is quicker and surer: a key answers on touch, there are no gaps between keys, and quick or sliding
  fingers count. The lock screen has a fingerprint key, and asks for your fingerprint each time it locks.
- New About page, behind the version in Settings: Check for updates, the switch for automatic checks, What's new, and who
  makes Dhadda. Email opens your mail app; Report a problem fills in your app and phone version.
- Fixed: a new version could stay unseen for hours. Dhadda looks when you open it, at most every 15 minutes (it was four
  hours), and the card is not lost when another page was open. Closing it puts it off one day, not three.
- Settings opens more smoothly.
- Shared events and Insights have a new, cleaner look, and group expenses can now be sent as an image or PDF too, with who
  pays whom, each balance and every expense.
- Sharing these, or a month's review, opens one card with a preview. Share sends the file; Save puts it in a folder you choose on your phone.
- An event can be a PDF with all its entries in a table. The Insights PDF opens with the totals it used to leave out.
- Fixed in the Insights report: colours that did not match their category, weeks that were all called "Dec", and events
  and accounts shown by an internal code instead of their name.

## 1.20.0 — 2027-01-02 (Ask right away)

- Fixed: on the scan page the torch button lay under the back arrow, so it could not be tapped. It is at the right now,
  level with the arrow.
- Fixed: a QR code that filled the box on the scan page was not read until the phone moved. The box is in the middle of
  the screen now, and all of it is read.
- The QR scanner looks again sooner after a picture without a code: 0.1 seconds instead of 0.3.
- Fixed: Stop on the "Dhadda is linked to your PC" notification did nothing. It ends the link now.
- "Ask right away" (Settings > Automatic tracking, off at first): a notification after each payment from a bank SMS or a
  payment app you switched on. Tap a category to save it, or More to choose another, make a new one, or say it was moved
  money or not an expense. "Saved" has an Undo for 30 seconds. With Auto on, clear payments are added and only shown.
  On a locked phone the buttons ask you to unlock, and the amount is hidden if your phone hides what notifications say.
- Allowed senders and My accounts are easier to use: one Add in the row you type in, a cross on each row, Undo where the
  row was, and a word when a name or number is refused. Automatic tracking says "All banks" or "None" instead of 0.
- Cards look more alike: Done on its own reaches both edges, Edit account is the same form as Add account, and the lists
  of accounts, events and backups have the same title as the rest.
- Groceries is a category of its own, in the place of Fun. If you used Fun or changed it, it stays and Groceries is added.
- Bills is now called Bills & Utilities, unless you renamed it. Your entries, icons, colours and budgets stay.
- Health is a crimson plus instead of a green heart, on the phone and the computer page. An icon or colour you chose
  yourself stays.
- Fixed: a utility payment through eSewa could be filed under Health. One eSewa payment set the category of all later ones.
  Payment apps (eSewa, Khalti, PayPal and others) no longer count as the shop. Entries already saved stay as they are.
- The app file no longer carries a list of libraries that only Google can read. Releases get an extra file for F-Droid.

## 1.19.0 — 2027-01-01 (Backups that hold everything)

- If a change cannot be saved, for example because the phone is full, Dhadda says so and nothing is changed. Forms stay
  open to try again, and "Deleted" shows only when it is. Before, this could pass without a word.
- Before an app update changes the database, a copy of it is kept on the phone (the newest two).
- If your data cannot be opened, the page that says so has "Restore a backup": a copy Dhadda kept by itself, or a backup
  file, with or without a password. If a restore fails, everything is as it was.
- A change made on the computer that the phone could not save is sent again later, not lost.
- Fixed: after starting with an empty tracker because the data could not be opened, receipt photos were cleaned away.
  They stay now, so a later restore has them.
- Fixed: Import backup left out groups and QR cards. Both come back now, with your group types. What is already on the
  phone stays as it is; only what is missing is added.
- Backups now hold the pictures of your QR cards and your profile photo, next to the receipts. Files made by older
  versions do not have them.
- Auto backup can have a password: Settings > Backup > Encrypt auto backups. Without the password nobody can open those
  files, so keep it safe. Files from before stay readable until newer ones replace them.
- The app is about 2 MB smaller. Nothing is taken out: the QR scanner now carries only the part that reads QR codes, and
  the app icon is stored once.
- Updates after this one are about half the download. If the smaller file is missing or damaged, the full one comes.

## 1.18.1 — 2027-01-01 (Split a bill with anyone)

- Split a bill without a group: Ledger > Groups, the + button, Split a bill. Enter the amount, tap people you know or type
  a name, and save. It starts as paid by you and split equally; amounts, percent and shares work too.
- Before you save, a line says who will owe whom. If you paid, the bill is saved as your expense and each part goes to
  Ledger > Loans. If someone else paid, only what you owe them goes there, and it does not count as spending.
- An expense's page has "Split with someone", no longer hidden in the three dots. Take everyone off to undo a split.
- Groups: a button at the top of a group opens People. Type a name and tap Add, or the keyboard's check, and go on with
  the next. Names from your other groups are one tap away.
- Groups: tap a person to correct the name. It changes in every expense of the group; no amount does.
- Groups: someone without expenses or payments can be removed there. Otherwise the page says why not.
- New group: people are added the same way. The round check adds the name you typed before it closes the keyboard, and
  "Create group" says when the name is missing. Edit group is the name and type only.
- Fixed: a name that was already in the group disappeared without a word. It now says so.
- Fixed: the + beside an empty name did nothing. Add opens the keyboard.
- Forms: tapping anywhere in a text row opens the keyboard, not only on the text.
- The "Other" group type has the same icon as the "Other" category.

## 1.18.0 — 2027-01-01 (Payments from your apps)

- The top of Home, History, Insights and Ledger is laid out as in 1.16.0 again: large headings with room above, and
  the buttons and your profile picture on the heading's line. As you scroll they glide up into the bar and the heading
  gets smaller, following your finger.
- The top of every page is even: the left and right sides end on the same line as the cards, icons are equally spaced,
  and Home's month has the same room above and below it.
- Ledger: edit money you lent or borrowed. Open it and tap Edit to change the person, amount, date, account or note;
  repayments and the reminder stay.
- Groups: a group opens with who owes you or whom you owe, each with a Settle button, and its expenses right below.
  "All balances" shows everyone.
- Groups: adding an expense fits on one screen, ready to save as paid by you and split equally. It shows your share and
  what others owe you before you save.
- Groups: when you split by amount or percent, type only the parts you know. Anyone left blank shares the rest equally.
- Groups: Settle opens one small sheet, already filled in.
- Groups: when someone pays back a part, only their own amount goes down. Before, the app could also change what the
  others owe and to whom. The totals were right either way.
- Groups: the + button in Ledger > Groups adds a group expense or a new group. People are added and removed in Edit group.
- QR cards: crop the picture. Zoom in and drag so that only the code shows, on a new card or one you already have. The
  whole picture is kept, so you can change the crop later.
- QR cards: pin more than one, and swipe between them full screen. Your first card shows first.
- The What's new and Software update cards are frosted glass like the bottom bar, and the screen behind them is dimmed less.
- Fixed: the "Choose image" box on Add QR card was white in every theme. It is dark in dark mode now, and shows in light mode.
- Fixed: Android's Back left the app while a menu was open. It now closes the menu.
- Fixed: "Expense" and "Income" in the Category menu had a yellow underline.
- Fixed: on narrow phones or with large text, Home's month could run under the buttons once scrolled.
- Home: scrolling up swaps the three dots for your profile picture, which opens the same menu.
- Settings: "Automatic tracking" is one page for everything that finds payments by itself. SMS import, Allowed
  senders and My accounts moved there, and "Scan messages" is "Check payments" there. Home's menu keeps "Scan messages".
- Checking payments: tap a row's icon to choose its category before adding it.
- New: payments from your apps' notifications, for apps that send no SMS, such as eSewa or Google Wallet. Off until you
  switch it on in Settings > Automatic tracking, and only for the apps you choose. Nothing is added before you check it.
  Any app on your phone can be added, with a search.
- Fixed: a bank message with certain words in its remarks, such as "Load eSewa", could stop the whole message scan.
- If a message doesn't say whether money went out or came in, Dhadda asks.
- If your phone stops the reading, Automatic tracking says so. "Keep it working" shows what your phone needs.
- If Android keeps notification access locked, Dhadda shows the two steps that unlock it.

## 1.17.0 — 2026-12-31 (New look)

- Opens faster: about 0.15 s sooner than 1.16.0 in our tests (typically 0.54 s against 0.69 s).
- Smoother: Home scrolls with a third of the slow frames it had in 1.16.0, and changing tabs and opening Add or
  Settings are quicker too. Cards in Insights no longer fade in again while you scroll.
- New icons everywhere, picked one by one: solid, even in size, and from one family. Buttons use thin lines, and the
  open tab is filled in. On the phone and on the computer page. Your categories, colours and emoji stay as they are.
- Eight themes in Settings > Appearance: Ledger (the default), Midnight, Paper, Graphite, Tide, Indigo, Moss and
  Plum, each in light and dark. A theme changes colours, corners, outlines and shadows everywhere in the app.
- Ledger is Ocean blue. Green is no longer a default colour anywhere in the app; it is still an accent you can pick,
  and the Moss theme.
- Pure black, for any theme in dark mode. Off until switched on. Midnight is always black.
- Accent colour has a new first choice, "From theme". An accent you picked, or Match wallpaper, stays.
- Font: Google Sans (new default), your phone's font, Nunito or Source Serif. All are in the app.
- Appearance is a page of its own in Settings, with a picture of each theme.
- Home, redrawn: the balance and the money bar are one card, every card carries its own title, larger figures, a
  tick bar for Safe to spend, bigger pictures on the small cards, and the Spending calendar in squares.
- Home, Recent: a day under each amount and how it was paid. The account is named when All accounts is shown.
- History, Insights and Ledger, redrawn to match Home: titles inside the cards, one coloured bar for the totals
  (pale in light, deep in dark), rounder tabs and filters, fewer lines and calmer spacing.
- History: a day is one card with its total beside the date. A day with one entry shows no total.
- Insights: the Calendar shows each day's spending as a bar, and names the day a bill is due. Where it went
  opens on your largest category. Money on loan, No-spend days and the lists of parts are easier to compare.
- Ledger: To receive and To pay back share one bar under the tabs. An event has a visible menu (three dots).
- Selecting entries: "3 selected" stands on the left, next to the close button.
- Add expense and Add income, rearranged: Note and Merchant come right after the category, payment is one slim line,
  and date, time, account and event share one small card. Ten categories fit on a page, in rows of five.
- Add opens on the payment method you used last, separately for expenses and income.
- Tap Merchant to see the ones you used last, in a list under it.
- Paying a bill uses the same slim payment line; new groups and group expenses use the same rows of five.
- Home, Today: counts everything you spent today. Before, spending in a category without a budget, and bills, were
  left out when you had a plan.
- Home: the balance is green when more came in and red when more went out. "10% less than this time last month" is
  green for less and red for more.
- Entries are red for an expense and green for income in History, in Recent and inside events. Insights and Ledger keep
  colour for limits, late items and Ledger's two totals.
- Home's balance card always wears the theme's own colour. Your accent is for buttons, links and marks.
- Accent colour: every choice is on the Appearance page. The custom colour works again, with a new picker, a preview in
  light and dark and a colour code. Your colour is used as you picked it. Picking one switches Match wallpaper off.
- Settings: Backup has a page of its own, with export, auto backup, import and receipts together.
- One clear red and one green, the same in all eight themes. The balance card is a little deeper so they read well.
- Home starts clean on a new install: balance, money bar, Recent and By category. Add the rest in Edit home. Your
  own Home stays as it is.
- Home: the eye is open while amounts show and crossed out while they are hidden, as in the other headers. The hidden
  comparison line keeps its place on the left.
- Auto backup, a switch in Settings > Backup. You choose a folder once; when you leave the app after a change, a
  backup is saved there. One file a day, the newest 7. Off until switched on. The files have no password.
- Export backup and Export encrypted backup let you choose the folder to save in, instead of opening the share menu.
- The Welcome page is redrawn to match Home.
- Home, Today: the amounts in the list keep one readable size; very large ones are shortened together.
- Ledger: each loan says "to receive" or "to pay back" next to its date.
- Menus: the choice in use is tinted and ticked, in every filter and three-dot menu.
- Insights: a calmer first card with what you spent, how it compares and the amount per day. Income and Net moved
  to Cash flow. How you pay is one bar with a row for each method. Very large amounts are shortened on charts.
- The header is lower and calmer: its buttons no longer move while you scroll, and both sides end in line with the
  cards. History, Insights and Ledger have the title beside the buttons, which leaves more room for the list. Home
  keeps its three dots when scrolled. The avatar is a little smaller.
- QR cards, redrawn: swipe through your cards, with the account name and number of the one in front under them. Tap
  either to copy it. Both are optional; a card shows only the last four digits.
- Opening a QR card no longer turns the screen to full brightness, and Dhadda no longer reopens on a card you showed
  earlier.
- The shortcuts on Dhadda's launcher icon have new icons that are clear on a light and a dark menu.
- Food is now Food & Drinks, and Education and Fun join the first categories, ten in all. Your entries, icons and
  colours stay; a category you renamed keeps its name.
- Profile photo: drag it any way you like, also a tall or wide photo that isn't zoomed in. Zooming keeps the middle in
  place, the photo always fills the circle, and the small picture on top follows. Tap the empty circle to add one.
- Add expense: swiping between pages of categories keeps a gap between them, and no tile pops in or out at the edge.
- Backup: Include receipts, a switch in Settings. Receipt photos go in the backup file, encrypted or not, and come
  back when you import it. On by default; the backup is larger with it.

## 1.16.0 — 2026-12-28 (Spending calendar)

- Home, new small card: Spending calendar. The left side says what you spent this week and how that compares
  with last week by the same day; the right side is the month, a dot for each day that grows with what was
  spent. A past month names its biggest week instead.
- Tap it and the same card shows two months side by side, last month and this one, each with its total. A deeper
  shade is a bigger day. The card stays as tall as it was and nothing on Home moves.
- Tap a day in either month and the card turns back with that day's total; the line under it opens its entries
  in History. Pick the same day again to go back to the week.
- Off until switched on in Edit home. It can join the card stack; a swipe there closes it.
- A new version is noticed the same day: opening Dhadda looks for one if the last look was four hours ago or
  more. Before, it looked once a day.
- The update card gives the full version, "Dhadda 1.16.0". Before, 1.15.1 was shown as "1.15".

## 1.15.1 — 2026-12-28 (Updates found reliably)

- Updates are found even when GitHub's hourly limit for your internet connection is used up. Before, Dhadda
  then missed a new version without saying so.

## 1.15.0 — 2026-12-28 (Home cards)

The first public release since 1.9.0: it also brings everything under 1.10.0 to 1.14.0 below.

- Tapping something that opens History now shows where it leads: the page glides over, the name you tapped
  moves to the filter it set. Back glides to the same spot, with nothing marked there.
  The bottom bar still switches at once.
- Home, redesigned small cards: Today shows what the money went on; Daily rhythm has dates under its bars;
  Forecast draws the month against your plan.
- Home, new small cards, off until switched on in Edit home: Coming up (bills due in 14 days), Goals (the
  one nearest its date) and To settle (loans both ways). A card with nothing to show stays away.
- Home, card stack: small cards can share one place. Swipe between them; hold to edit. The same editor is
  under Edit home > Card stack: add, take out, reorder, see each card. Off until you add cards.
- Forecast, on Home and in Insights, counts each bill once and carries on only everyday spending. Before,
  rent paid on the 1st was multiplied over the month.
- Today follows a monthly limit too, not only category budgets.
- What's new and Software update open more lightly: the card is drawn once and that picture moves.
- The totals in History roll to their new values while the tapped name flies, and settle as it lands.
- The glide to History no longer passes through an empty (in dark mode, black) screen.
- Fixed: with the BS calendar, a Daily rhythm bar opened the wrong day.
- Today is no longer shown for past months, like Safe to spend.

## 1.14.0 (Updates in the app, released with 1.15.0)

- New: copies from GitHub can update themselves. When there is a newer version, a small card shows what is
  new and its size. Nothing is downloaded or installed without a tap.
- After "Download now" the card closes and Dhadda stays usable. A ring at the top of every tab shows the
  percentage; a dropped download carries on where it stopped. "Update ready" offers Install when it is done.
- The file must match GitHub's checksum and be a newer Dhadda signed with the same key, or it is thrown away.
- Settings > About: one row, "Dhadda 1.14.0", with a dot while an update is waiting. It opens the update, or
  What's new when there is none; the separate What's new row is gone.
- Settings > Private by design: "Updates" says what the check does, with a switch to turn it off.
- What's new is a smaller card.

## 1.13.0 (Import a statement, released with 1.15.0)

- New: Settings > Backup > Import statement. Reads eSewa's `.xls` statement, a CSV file from a bank,
  or Dhadda's own CSV. You look everything over before it is added, and Undo takes it all back.
- Payments already in Dhadda are not added again. One you typed yourself that looks the same waits
  under "Check first".
- If a row can't be read or the balances don't add up, nothing is added.
- Transaction details: an entry made from an SMS shows its bank and the original SMS, read from the
  phone's messages and not saved.
- "What was this?" on such an entry marks it as moved between your own accounts, or opens Split.
- From SMS: the account question now shows the weekday, the time and the bank's own words, and has
  "Not sure", which leaves the transfer out without asking again.
- From SMS: Select all beside Ready.
- Home: tap Spent, Income or Lent out to open what is behind it.
- Home's By category shows the half ring by default. Phones on the bar switch once; the bar is still in
  Edit home.
- What's new opens and closes without blurring the screen, and the bottom bar stops redrawing its
  glass while a sheet, menu, dialog or page is over it. Less work for the phone in every popup.

## 1.12.1 (Stays open, released with 1.15.0)

- Fixed: on Android 13 and later, Dhadda closed itself soon after opening once notifications had
  been refused. It asked again every time it came to the front, over and over, until Android
  removed it. It now asks once when it starts, and when you set a reminder.
- Fixed: a loan without a reminder no longer brings up the notification question.
- Link to PC no longer closes the app on Android 15 and later when it has run for 6 hours in a day.
- If the older drawing engine crashes on a phone, Dhadda goes back to the newer one from the next
  start (Android 11 and later).

## 1.12.0 (Select several entries, released with 1.15.0)

- History: hold an entry to select it, then tap the others, or Select all for everything the
  filters show. A tap still opens an entry; a hold no longer does.
- While selecting, Spent, Income and Net count only what is selected, and a bar changes the
  category, account or event of all of them, adds them to a group, or deletes them. Every
  change is saved in one go and has Undo.
- Group copies the selected expenses into a group as paid by you and split equally. The entries
  stay in History. One already in a group, or already split with someone, is skipped.
- On the computer: "Change account" for the selected entries.
- A row no longer keeps its pressed tint after a very quick tap.

## 1.11.0 (Bank SMS, released with 1.15.0)

- A payment that names nobody is called by its bank ("Siddhartha Bank"), not the sender's code.
- Scrolling screenshots no longer fail when words sit at the centre of the page.
- Before Android asks for your messages, Dhadda says what it reads and keeps. Only "Continue"
  goes on to Android's question.
- New: a Privacy page, under Settings > About > "Private by design".
- "Erase all data" now also removes the database safety copies, files set aside as unreadable,
  profile pictures, exported and picked files left in the cache, and bill groups that stayed on
  screen until a restart.
- The review sheet asks "Is this account yours?" one at a time, rows are one height with the date
  under the amount, amounts are signed and coloured as in History, and moved and left-out
  messages fold to one line each.
- A message you left unticked can be ticked and added later, under "Left out".
- A failed read now says so, with "Try again". Auto asks for the SMS permission, and Settings
  says when it is missing. Adding many messages no longer pauses the app.
- "Scan messages" has one name and the message icon in the Home menu and Settings.
- Scan messages opens a review sheet. Clear payments are ticked; possible repeats, refunds and
  unclear amounts wait under "Check first"; nothing is added until you tap Add. One Undo takes
  the whole batch back.
- Messages are read much more carefully: the shop, person or remark, the bank's charge and
  money received are picked up. One-time codes, failed payments, offers, payment requests and
  foreign currency amounts are left out, and listed with the reason.
- The same message is not added twice, even after you delete its entry, restore a backup or
  move to a new phone.
- Moving money between your own accounts, loading a wallet and taking cash from an ATM are not
  counted as spending. New in Settings: My accounts. A number the app does not know is asked
  about once.
- Siddhartha Bank's messages are read exactly: the shop or person and what you typed. Money from
  eSewa or Khalti to the bank counts as moved, not as income.
- Entries get a sensible category from your rules, from what you chose before for the same shop or
  words, or from the remark ("chicken", "chiya", "recharge"), in English and Nepali.
- Auto adds clear messages from Siddhartha Bank by itself; other banks wait for review. The count
  shows on Home's menu and in Settings. It never adds messages from before you switched it on.
- Category rules also look at the merchant, and changing an entry's category offers a rule for
  its merchant.
- Fixed: sheets now cut scrolled content off at their rounded top, and an allowed sender can be
  swiped away from anywhere on its row.
- Fixed: a release built for one phone type could be installed on other phones and crashed when
  opened. It now refuses to install there, and shared releases are built for all phone types.
- If the newer drawing engine crashes on a phone, Dhadda uses the older one from the next start
  (Android 11 and later).

## 1.10.0 (Planning, released with 1.15.0)

- New: a review of each finished month: what you spent, earned and kept, how it went against
  your plan, your top categories, bills, goals and days. Open it from Home in the first week
  of a month, from Insights under Last month, or from a reminder you can turn on in Settings.
  Share it as a picture.
- Fixed: in BS mode Home's "than this time last month" compared AD months. It now compares BS
  months, on the phone and the computer.
- Insights, redrawn: "Where it went" is a half ring with the total and dates inside; tap a
  slice to see that category. Its rows show each category's change from last time and a share
  line, and past six categories the small ones fold into one row. Income, Net and Per day sit
  in three equal columns. Cash flow has a scale and day ranges, Spending trend leads with what
  the month is heading for, How you pay lists each method with its entries, and the long
  lists show three rows with "Show all". The web's "Where it went", and its summary figures,
  match.
- Monthly rhythm and Weekday pattern now look like Cash flow, with the same scale and bars.
- Home's "By category" can show the half ring instead of the bar. Choose it in Edit home, on
  the phone or the computer.
- New Plan page (Home menu, or "See all" on Budgets) with Budgets, Bills and Goals. It has
  its own account button, so looking at another account there leaves Home as it is.
- Budgets: set a monthly limit for an account, or budget single categories. Editing a
  budget opens a small sheet with this month's and last month's spending.
- Bills: add rent, internet and other payments with a due day in BS or AD and a reminder,
  repeating every few weeks or months and ending on a date or after a number of payments.
  Each bill has its own page with a history. Pay, skip or delete, with Undo. Pay starts
  from what you paid last time. A bill reminder opens straight to its bill.
- Sheets: Cancel and Save stay above the keyboard while you type.
- Bills: give a bill its own icon or emoji (power, water, internet, TV, rent and more).
  Without one it shows its category's icon.
- Goals: set a target, add or take out money and see what a month needs to reach it on
  time. Money in a goal is set aside, not spent.
- Insights: a new Calendar card after Cash flow, shown when the period is one month (Month,
  Last month or a range inside one month, in your AD or BS calendar). Each day is shaded by
  what you spent and a dot marks a bill still to pay. Tap a day for its total and bills; tap
  the total to see that day in History, or a bill to open it. It follows the filters and can
  be moved or turned off in Edit insights.
- Fixed: in BS mode Insights' Month, Last month, 3 months and 6 months, their comparisons,
  the monthly bars and the cash flow day numbers now follow BS months, like History.
- Fixed: History's date chip said "This month" when opened from a calendar day or from
  Insights' "See all"; it now names the day or range shown.
- Fixed: Insights counted every period one day long (December as 32 days), which skewed
  "per day", "on pace for" and no-spend days; in English dates a month is now compared with the
  whole month before; a calendar bill past its day says how many days late it is; and the
  headline reads "Spent this month".
- Changed: on the calendar the bill dot sits under the day number; the selection appears on the
  tapped day at once; the lines below fade in and the card eases to their height.
- Fixed: History showed nothing when filtered to an account other than the current one, "See
  all" under "All accounts" listed only the current one, and a custom range could miss an entry
  made in the last second of its last day.
- Home: a "Safe to spend" card after the totals shows what you can spend per day. With a
  monthly limit all spending counts; with category budgets only those categories count.
  Turn it off or move it in Edit home.
- Today's allowance now matches Safe to spend, so bill payments no longer count against
  the day.
- Short lists (account, payment, currency and others) now open as a sheet from the bottom.
- A payment method that a bill still to come uses cannot be deleted until the bill is changed.
- Name fields grow with very large text instead of clipping.
- Fixed: imported e-wallet texts were filed under Cash.
- Fixed: a long message at the bottom of the screen was drawn as an oval.

## 1.10.0 (Ledger + Settings, released with 1.15.0)

- Edit sheets: the bottom row is now just Cancel on the left and Save on the right. Delete is
  a trash icon beside the title (edit rule, edit account); Edit category and Edit type no
  longer repeat it, since the X on each tile deletes. "Use default" moved to the Colour
  heading, and an open loan's delete is a round button in line with Lend more and Repayment.
- Holding a category or group type now says "Tap to edit · Drag to reorder".
- What's new is now a centred card over a softly blurred screen, with a picture of the
  release's new screens, up to three highlights and a Got it button.
- History and Insights: scrolled, the filter pills sit 8dp under the bar (were 14 and
  16dp), like Home's first section; Insights keeps a clean band under the pills like
  History, so cards no longer peek out under them.

- History: the Spent / Income / Net card now pins under the filter pills as you scroll and
  morphs into [date | Spent | Income] for the day in view: cells slide one slot right over
  420 ms, Net slips out, the date flips and the figures roll when the day changes, and that
  day's header total hides while the card shows it. Tap the card to jump back to the top.
- History and Insights: a dark "Clear · N" chip leads the filter pills once N pills differ
  from the opening ones (search is not counted); it grows in and out on the 300 ms pill glide
  and one tap resets them. The Category menu follows Type: Expense or Income lists only that
  kind; All types groups both under Expense and Income headers. Changing Type to the other
  kind resets a mismatched category silently.
- Tab headers: the icons sit on the title's line (in the scrolled bar they were 4dp high);
  scrolling Home swaps the three dots for your avatar, which opens the same menu, so every
  tab's bar ends on the avatar; an avatar whose photo is missing shows your initial instead
  of an empty circle.
- Home's more menu: "Sync now" is replaced by "QR cards" (pull down on Home to sync).
- History search: the search, sort and clear icons share one 22dp size.
- Insights: tapping a period no longer stalls (the other periods are worked out while
  idle), and "6 months" leaves the Range pill reading "Range".
- Insights periods: the top bar is Month, 3 months, 6 months and Year; the Range pill holds
  Last month, Fiscal year, All time and Custom range. Only one of the two is active at a time:
  picking a Range period clears the tabs (the tab pill fades out) and the pill shows its
  name; picking a tab puts the pill back to "Range". Year follows your calendar (January to
  December in AD, Baisakh to Chaitra in BS). Fiscal year is 1 Shrawan to the end of Asar in
  both, and the caption reads "Spent in Fiscal year 2083/84". Saved choices keep working.
- Insights switching is smooth: the summary card and any card whose content changes height
  glide to the new height, bars, the ring, the trend line and the payment bar move to the new
  values over 300 ms, small figures roll like the big ones, and a card that a period does not
  use (forecast, Monthly rhythm) fades and glides instead of popping. Reduced motion: it
  jumps.
- Accessibility: filter chips, payment-method rows, the Add loan name field and Settings'
  segmented controls are 48dp targets with names; at the largest text size Settings'
  AD/BS and SMS controls move under their title and pushed page titles stop growing at 1.5x.
- Web: the entries CSV export is named `dhadda-YYYY-MM.csv` (was `expense-`).
- Removed: One-handed mode (the Settings row, the bottom-pinned Ledger tabs and chips, and the
  setting itself). Old backups that still carry its keys import fine; the keys are ignored.

## 1.9.0 — 2026-12-16 (Phase 2 release 2: History + Insights)

- Hide amounts works everywhere: History (rows, day totals, money bar), event cards
  (History, Home, Ledger), Home (By category, Today, Forecast, Recent), Transaction
  details (amount, Split with, Your part), loan lines and Home's month comparison line.
  Home's eye beside Balance turns it on; History, Insights and Ledger then show a
  "Show amounts" eye first in their header, which turns it off and goes away. The dots sit
  a little closer together.
- History: filters read This month, Type, Category, Payment, Account, Event ("Type" while
  inactive; "All types", "All accounts" ...; "Custom range"). A day with one entry shows no
  day total. The sort icon turns accent while the order is not newest first. Sort and clear
  are 48dp. Day headers read "Today, minus रू 750" to screen readers. The CSV is named after
  the period shown (`dhadda-2026-12.csv`). A quiet placeholder shows while loading.
- Insights: cards have the shared 1dp border; Spent, Income, Net and Per day roll; legend
  rows are 48dp; the How you pay bar shows (it had zero height) and its rows open History on
  that payment mode; Largest expenses are list rows; the loan card says "To pay back";
  Recurring spends lists what repeats in 3 of the last 6 months; "No matches" with Clear
  filters when the pills match nothing; Choose sections uses the shared sheet (swipe down to
  close). Compare is a 48dp target.
- Web: Insights loan card says "To pay back"; History filters start with Period.
- Startup: the theme you picked is in place on the first frame instead of fading in
  from the default colour. The database no longer waits on two file checks or on
  Android's folder lookup at launch. Redmi Note 13, release, cold: Home with data
  78-108 ms after `main()` (was 157-242); the database is ready with the settings
  (22-29 ms, was 68-140). The whole launch (`am start` TotalTime) is unchanged at
  about 0.75 s: the wait is now Android's window and the first frame's drawing,
  outside the app's own code.
- The `flutter` logcat now also prints `Dhadda first frame ms: build= raster=`.

## 1.8.0 — 2026-12-16 (Phase 2 release 1: Home + Add)

- Icons: the category and event icon picker has 48 more outlined icons (money and banking,
  bills and home, food and shopping, life and travel), the account picker has 10 more
  (bank, savings, shop, family, office, property, exchange, farm, shares, lending) and the
  emoji picker has 4 more pages (40 emoji). Saved icons are unchanged; the computer editors
  list the same choices.

- Startup: no empty screen on launch. The launch screen stays until Home can show your
  numbers (or the lock screen, Welcome or the database problem screen; released after
  1.5 s at most). The database opens while settings load. Redmi Note 13, release, cold:
  Home with data 209-249 ms after `main()` before, 140-219 ms after.
- Scrolling: a tab whose list was a little taller than the screen could freeze half
  collapsed after a scroll and turn every tap into a scroll (Ledger, History). Fixed for
  all tabs.
- The launcher shortcut reads "Add transaction" on one line.
- Dhadda Dev (blue) test builds are now profile builds: about 1.6 s to open instead of
  about 7 s. Benchmarks use `--android-project-arg bench=true` for their own app.
- Add/Edit: the amount box has 24dp above it and 24dp below it (to the top of the "Category"
  letters), both measured by a test.
- While the keyboard is up, a round check replaces the Save button on every form screen
  (Add/Edit, Lend/Borrow, Settle up, Split bill, group expense, new group, QR card). With
  the amount box focused it follows the + − × ÷ = keys; on other fields it sits alone on the
  right. It applies a valid sum and closes the keyboard; it never saves. Save is back
  when the keyboard closes.
- Split with: Entry details > Split divides an expense with people (equally or by
  amount); each part is added to Ledger as a lent-out loan and the transaction keeps its
  full amount. A "Split with" section shows who paid back; deleting the transaction asks
  whether to keep or delete those loans (Undo restores both). The web shows the list
  read-only. Database schema v13 (nullable `loans.splitOf`).
- Removed the old Sync page: Settings' Sync section, Welcome's and Link to PC's links
  to it, and its phone-to-phone, Direct WiFi and Local backups (n/5) screens. Restore a
  backup on Welcome now opens the file picker and runs the same import as Settings.
  Link to PC is unchanged.
- Entry details: the pencil and three-dots use the shared header button, so the pressed
  circle ends on the 20dp edge like the tabs; Group expense matches.
- "Add transaction" (empty states, launcher shortcut, widget, web Home), "Transaction
  details" and "Delete transaction" where the type does not matter.

- First run: a one-page Welcome (currency, AD or BS, Start, Restore a backup) on a
  new install; installs that already have entries never see it.
- What's new: a short sheet once after an update, never on a new install.
- Home on a new account shows one "No entries yet" card under the money bar instead
  of a wall of empty cards.
- Entry details: Share sends the entry as plain text; the "Coming soon" items are gone.
- Add: the category suggestion is the shared chip; "Saved" uses the app's snack bar.
- Accessibility: 48dp targets on Home and Add (segmented controls, See all, category
  rows, Date and Time, Merchant), names on tappable controls, and no overflow at
  200% text on Home, Add, Welcome and What's new.
- Computer web: Home shows the same first-use card; the suggestion chip is 36px; a
  "Saved" toast after saving an entry.
- Fixed the stale build stamp in Settings (About). Version stays 1.7.0 until release.

## 1.7.0 — 2026-12-15 (computer dashboard, Link to PC)

- Category drag (Add screen): after the form had scrolled, a long press could pick up
  the tile next to the one under the finger and drop it in the wrong place; tile
  positions are now read from the grid at the moment of use. The dropped order also
  stays on screen until it is saved, so tiles no longer flick back for a frame.
- All Accounts has a new icon, an open tray under two stacked lines, in the account
  switcher, Home header, account pickers and icon grids, and on the PC. Stored account
  icons are unchanged.
- Link to PC (was "Use on computer"): the menu row, screen, notification and web
  pairing page now say PC. The page keeps its compact header: a quiet "Ready on Wi-Fi"
  line, an address card (no "http://", copy and share, a small QR), a pairing code card
  with a countdown ring that fetches a new code by itself when it reaches 0:00, one
  scan row, and "Linked PCs" (bare icons, "Trusted · until <date>", quiet delete,
  Forget all PCs). Stop linking is a floating frosted pill at the tab bar's position,
  built from the shared `FloatingGlassPill`. The scanner is full screen with a
  framed square, a hint panel, "That’s not a Dhadda code" for a wrong QR, and Enter
  code in a sheet (sync scans only). The network reads Wi-Fi or Hotspot, never wlan0.
  No own Light button: the camera package's torch button stays, top right.

- Computer web: the Add drawer matches the phone's Add screen. After the amount,
  category and payment tiles there is one Details card: Date | Time (12-hour, saved
  with the entry), Merchant (expenses; recent and matching names), Account, Event (with
  New event) and Note, plus "Receipt photos are added on your phone". Entry details
  show Time and Merchant. The top-bar + now follows the page like the phone's +: a new
  entry on Home, History and Insights, Add loan or New event on Ledger, and a note on
  Groups ("Groups are added on your phone"). The phone sends five more icon glyphs.
- Computer web: categories and payment methods now look like the phone. The Add
  drawer shows the phone's category tiles (all of the chosen type, "+ New", Edit /
  Delete menu, drag to re-order) and four equal payment tiles titled "Payment
  Method" / "Received In". History > Categories shows the same tiles with counts and
  totals. Payment methods (profile menu) is the phone's list with Add, Edit, Delete,
  Archive, Unarchive and drag re-order. History's five filters fit one row at 1024px.
  The phone now also sends the payment-method and archive/merge/drag glyphs.
- Computer dashboard gets six more phone features: History sort (Newest, Oldest,
  Highest, Lowest amount); Customize insights (re-order and show or hide cards,
  Reset to default; the phone now sends and takes this list); Payment methods
  with Merge (top-bar profile menu); Auto-category rules (add, edit, switch,
  re-order, delete with Undo, test a note; the phone now sends and takes the list)
  and the add-entry "Category?" suggestion they drive; an amount calculator
  (+ − × ÷ = and keyboard, live answer, the phone's rounding); and Change on a
  loan's reminder (Remind me panel). A reminder set on the computer rings on the
  phone.

- Computer dashboard dates read as on the phone: AD month-first ("Tue, Dec 15",
  "Dec 15, 2026", event spans "Nov 12 – 14"), BS day-first; History day
  headers say Today and Yesterday. Home's lent card says "1 person".

- Computer dashboard Ledger now matches the phone: totals for To receive, To pay
  back, Net and Reminders; tabs Loans, Groups and Events; Pending, Settled and
  All; a Lent/Borrowed menu and a people search; each loan with its progress and a
  side panel with its history and Repayment, Top up, Settle and Delete. Deleting a
  loan shows an Undo toast first, as on the phone. Events moved from History to
  Ledger.
- Computer dashboard matches the phone more closely: the phone's currency
  symbol everywhere (it was always रू), "रू 0" with the phone's space in the
  amount fields, add-entry lists only the chosen type's categories (one
  "Other"), the Home balance has no minus sign (colour carries it, green when
  positive), and the phone's "N% less than this time last month" line.
- Computer dashboard writes: select several entries (change category, move to
  event, delete), row menu with Edit, Duplicate, Delete, Categories and Events
  editors with drag re-order, Add loan, Repayment, Top up and Settle, Add and
  Edit account, a category drill-down in Insights, Export CSV, and an entry date
  that follows the AD/BS calendar. Edit Home card widths now survive an app
  restart on the phone.
- Computer dashboard: connecting no longer freezes the phone with a large ledger (snapshots and big updates are built in slices and sealed on a background thread), the web uses the phone's exact accent colours for light and dark, Edit Home sizes persist, and the web files are re-checked after every app update.
- Computer dashboard: the web now draws the phone's own icons and emoji (font
  and glyph codes served by the phone), follows its theme (light, dark,
  system), accent and AD/BS calendar on every page, and uses colours generated
  from `design/tokens.json`. The Lent tab is named Ledger.
- Computer dashboard layout: Home rows of 2/3 + 1/3 with lists that fill their
  card, History with compact filters and a side panel (totals, entry details),
  Insights always shows the last 6 months, a proper empty Ledger.
- Computer dashboard speed: History draws 200 rows at a time, stats are
  computed once per data change, live changes render once per frame, and a
  50 000-entry ledger stays smooth. Loan repayments and top-ups now count on
  the web (they were dropped before).

## 1.6.0 — 2026-12-13 (Phase 1: motion and speed)

Everything below down to "Review fixes" ships in this release: decimals
everywhere, a calculator in the amount box, smoother scrolling (History long
lists 7.8% → under 0.5% late frames), solid top bars, the new swipe-to-delete
and long-press, empty and loading states, and app-wide motion.

## Decimals, calculator, glide

- Amounts keep their decimals everywhere: type 99.50 and it stays 99.50
  (the dot is kept, two decimals, `0.` for a leading dot). Whole amounts show
  without decimals (`रू 900`), others with two (`रू 99.50`), in every list,
  chart, export, shared image and home-screen widget. A comma is a grouping
  mark, not a decimal point.
- Totals, loans, group balances and splits are exact to the paisa:
  33.33 + 33.33 + 33.34 settles a 100 loan; equal and percentage splits always
  add up to the total.
- The amount box is one line, left aligned, on all four amount screens, and
  takes a sum (`250 + 120 × 2`) with + − × ÷ = keys above Save and a live
  answer; Save uses the answer.
- The money bar (Home, History, a group) glides a number that is too long to
  fit, once, instead of shrinking it too far.
- The top bar and the pinned strip are solid; only the bottom bar is glass.
- A pressed expense row no longer shows a boxed fill.
- The amount on the details page has a normal space after the symbol and sits
  on the centre line; Home's balance starts on the page edge (the रू headline
  overhang is allowed for).
- A sum's answer sits at the box's right edge; pasting the same sum again no
  longer drops its last digit.

## Unreleased — Pinned strip and event menu

- The currency symbol on Home and History (balance, Spent, Income, Net) is now
  as big and as dark as the number; the three figures of a bar shrink together
  when one is long.
- The amount on an entry's details page is exactly centred, with the currency
  symbol at full size beside the number.
- Long-pressing an expense row in History or Home plays a short icon hop (the
  category icon dips, then hops) before the details page opens.
- Swipe-to-delete is narrower (56dp, trash icon only) and more resistant: a
  slanted scroll no longer slides a row, and a swipe follows the finger at
  about 60%. Same on History and Home.
- Swiped rows keep smooth, fully bordered card corners.
- Filter menus in History and Insights are no longer cut off at the right edge
  when an event name is long; the card shifts left to stay inside the screen.
- New default accent "Ocean" (the wallpaper colour), first in the accent list.
  Saved accents are unchanged. With Match wallpaper on, Settings shows the
  wallpaper colour.
- History and Insights: the pinned filter strip under the collapsed top bar
  now shares the bar's frosted material, so title bar and strip read as one
  surface (opaque and unblurred until it pins).
- Long-pressing an event card's entry opens the Edit / Share / Delete menu at
  your finger instead of at the event header, and it no longer reaches under
  the status bar.
- Insights: the pinned strip's glass covers only the part below the title
  bar, the period tabs fade out as they slide under it (and take no taps
  while hidden). Passing content behind the flat bars is quieter:
  `glass.plainAlpha` 0.9 to 0.94. A drag that ends with the tabs half under
  the bar now settles fully shown or fully hidden, like History's search row.

## Unreleased — Speed (bars and renderer)

- The frosted nav capsule and top bar draw a flat fill (same tint, 90%
  opaque) while a list is scrolling and fade the blur back 100 ms after it
  stops (150 ms fade, none under reduce motion). Tokens `glass.plainAlpha`,
  `motion.glassRestore`, `motion.glassGrace`.
- Renderer choice (Android) now looks only at frames of scrolling and page
  motion, gathered over several launches (600 frames, 3 gestures), against
  the screen's refresh period instead of a fixed 12 ms; it is re-checked only
  when Android itself is updated. A phone already settled on Skia stays on Skia.

## Unreleased — Speed (Phase 1 fixes)

No visible change; the app does less work.

- The time zone data loads only when a loan reminder needs it, and reminders
  refresh after the first frame.
- Only the open tab is built on the first frame; the other three follow one per
  frame. A tab opened early builds at once. Tab hops no longer rebuild hidden tabs.
- Only the theme in use is built at start-up.
- History caches its filtered list and day groups, and builds one list item per
  row instead of one per day, so a busy day no longer builds in a single frame.

## Unreleased — Empty and loading states

- Empty screens share one design: an icon, a short title, one line on what
  will appear here, and the action that fills it.
- History says "No matches" with Clear filters when filters hide everything,
  and offers Add expense when there are no entries at all.
- Insights shows a proper empty card, and "All settled" gets a check.
- Home shows quiet placeholder blocks instead of a spinner, only if loading
  takes more than a moment.

## Unreleased — Motion

- Pages open and close with a smooth rise and fade; the page behind only dims.
- The tab bar and every segmented control share one pill that glides to the
  new choice with the same smooth glide, no bounce.
- Home amounts roll to their new value instead of jumping, and meters fill
  once the first time you see them.
- Saving an entry shows a check on the chosen category, with a short buzz.
  Deleting buzzes differently. Filter chips tick.
- Home's sections fade in once when the app opens.
- With Android's "Remove animations" on, all of this is instant (the buzz
  stays).

## Unreleased — Groups

- The group page has three tabs: Expenses (by month), Balances (totals, each
  person's position, suggested payments) and Members.
- Tap an expense to see everyone's share, then edit or delete it.
- Expenses have a date and a category, and can be split by shares (2:1:1).
- Edit or delete a group (with Undo), and share its summary as text.
- Payments have a date and a note, with "Show my QR" when you are being paid.
- Create group has a type, one-tap names from other groups, and opens the new
  group when done.
- Group types work like categories: eight to start, add your own with an icon
  or emoji and a colour, hold a tile to edit, delete or reorder.
- A group expense picks its category from the same grid as Add expense, with
  New to add one.
- Fix: a new group was filed as Settled and hidden from Active.
- Fix: the ✕ beside a name did nothing while creating a group.
- Fix: a second group could not be saved.

## Unreleased — Review fixes

- Fix: a quick double tap on Save recorded a group payment or group expense
  twice.
- Fix: the receipt cleanup at start-up could run before entries had loaded and
  delete every receipt folder. It now waits for the load, and never deletes
  entry folders when it is given no entries.
- Fix: deleting a category or event dropped each entry's payment method, and
  Undo could not bring it back.
- Fix: deleting an account (book) did not mark its moved entries and loans as
  changed for sync.
- Fix: Undo of a deleted account replaced all of Personal's budgets; it now
  removes only the budgets the delete had added.
- A Skia launch that never reaches the app (swiped away, or killed during
  start-up) no longer reverts the phone to Impeller by itself; two in a row do.

## Unreleased — Smooth keyboard, even spacing

- The keyboard rises far more smoothly: the app no longer redraws every tab
  on each frame of its movement.
- One spacing rule on every screen: 16dp between controls, cards and days,
  24dp above a section title. History's summary bar now has equal space above
  and below.

## Unreleased — Income icons and keyboard

- Gift shows a gift box and Bonus a trophy; both drew the Other shapes.
- The Salary icon follows the display currency. An icon or emoji you chose
  yourself stays.
- Closing a receipt, or coming back from the gallery or camera, no longer
  raises the keyboard.

## Unreleased — Undo for every delete

- Deleting now shows a small Undo prompt above the navigation bar. It leaves
  after 5 seconds, or swipe it away. (It was there before for entries, but
  hidden behind the bar.)
- Undo works for entries, categories, events, accounts, payment methods,
  loans, group expenses, payments and members, QR cards, category rules, SMS
  senders and receipt photos.
- Deleting an account no longer drops the merchant name from its entries.
- A new receipt appears once, at its final size.
- The receipt menu goes straight to Gallery or Camera.

## Unreleased — Receipts and form colours

- Receipts now show the whole photo, sharp and uncropped, in a row you can
  swipe through. Tap one to zoom.
- Deleting a receipt uses the same red cross as editing categories.
- The amount is red for an expense and green for income as soon as the form
  opens.
- A selected category keeps its own icon colour; only its name and outline
  take the accent colour.

## Unreleased — One header on every tab

- The buttons at the top of Home, History, Insights and Ledger are now the same
  size, evenly spaced and lined up with the edge of the cards. They no longer
  shrink when you scroll.
- History's Spent / Income / Net bar is now the same as Home's, and a negative
  net reads "−रू" like the rest of the app.
- Tapping the search icon in History opens the keyboard, even if you had
  closed it before.

## Unreleased — Cleaner History

- Scrolling down History tucks the search bar under the top bar, where it
  becomes a search icon in place of the export button. It follows your finger
  and settles fully open or closed; tap the icon to search again. The filter
  pills stay pinned, like on Insights.
- Each day's total now lines up on the right with the entry amounts. Days
  that only hold an event no longer show "+रू 0".
- Event cards show the event's total on the right and its date span in the
  subtitle ("Nov 14 – 16 · 4 entries"). The three-dot button is gone: press
  and hold an event for Edit, Share and Delete.
- Menus near the bottom of the screen open upward instead of hiding under
  the navigation bar.
- Web: the Events list shows the same date span and total.

## Unreleased — Smaller app

The release app is about 2.4 MB smaller (35.4 to 33.0 MB for one phone type)
with every feature kept. Release builds now keep debug symbol names outside
the app, receipt photos are read with only the decoders a camera or gallery
can produce (JPEG, PNG, WebP, GIF, BMP), and an old unused copy of the web app
is no longer packed inside.

## Unreleased — Faster drawing on budget phones, one scroll everywhere

On phones whose graphics chip is too slow for the frosted bars, the app now
switches itself to a faster drawing engine after a few seconds of normal use.
On the Redmi Note 13 this takes scrolling from about 50 to about 105 frames
per second, with the same look. Fast phones keep the default engine.

History now scrolls exactly like Home, Insights and Ledger. Its search field
and filter pills stay pinned under the top bar, like the Insights pills, and
the Spent / Income / Net summary scrolls away with the list. This removes a
faded strip that used to stay at the top and ignore taps. Long months scroll
more smoothly because History builds day groups only as they come on screen.
Insights' collapsed title is now the same size as on the other tabs.

## Unreleased — Smoother scrolling

Scrolling Home, History and Insights is about 25-40% smoother on mid-range
phones (measured on a 120 Hz Redmi Note 13: Home 37 to 46 fps, History 36 to
51, Insights 38 to 52). The frosted top bar and navigation capsule look exactly
the same; their blurs now share one read of the screen. History no longer checks
the disk for receipts while it scrolls, and saving or editing an entry no
longer rebuilds the app's theme.

History's Account filter now matches only whose ledger an entry belongs to,
never its payment method. With "Use on computer" running but no computer
connected, the phone no longer re-packs all data after every change, and with a
computer connected it sends only what changed.

## Unreleased — Web edits no longer change amounts or drop details

Editing an entry on the computer (Use on computer) now keeps decimal amounts:
12.50 stays 12.50 instead of becoming 1250. The amount field accepts one
decimal point and two decimals, like the phone. A web edit also keeps the
entry's merchant, payment-method id, Account, event and time of day, so
these are no longer lost on the phone after sync.

## Unreleased — One glyph per category, event and account

Stored icons now resolve through one render-time resolver that covers the
original category/event set, the named account set, the four-page picker and
legacy upgrades. A category's chosen emoji is shown everywhere (Home's
By-category slice, filter menus, entry details, rules and the share report),
events use their own saved glyph, and account filter rows show the account's
real icon or emoji. The stored code point, emoji string and colour are never
rewritten; only what reaches the canvas changes. Unknown values fall back to
`category_outlined` for categories and the calendar glyph for events.

The event sheet no longer offers the Emoji tab, which could be picked and then
silently dropped on save. On the Emoji tab, before an emoji is picked, the live
preview keeps showing the currently selected icon instead of a wallet.

Home's month-to-date line now reads "No spending this time last month" in the
neutral text colour when last month's same span has no spending, instead of
disappearing. The whole Amount card is now a tap target, and tapping it again
after dismissing the keyboard with Back reopens the keyboard. Glyph-contrast
results are cached with identical output. A five-run keyboard A/B against
master measured 9.64% mean janky frames on this branch versus 10.71% on master,
so the remaining keyboard-opening lag is pre-existing rather than caused by the
icon work.

## Unreleased — Sidebar footer text fixed

The footer at the bottom of the wide-layout sidebar now reads
"Dhadda 1.5.1 · offline" with a real middle dot, using the same version
constant as Settings → About, instead of a garbled string. A test keeps the
footer to plain text plus the middle dot. No other behaviour changed.

## Unreleased — Safe cleanup of unreachable code

No visible change. Removed code nothing could reach: History's old
Categories/Events views (the tab bar for them was already gone), the
category-entries screen only those views could open, a leftover stroke-width
helper, an unused form getter, six unused icon constants and three unused logo
files. Every item was re-checked to have zero references outside tests first.
The app still builds and the full test suite passes. Backup export/import,
old-backup restore, emoji categories and accounts, and both avatar styles were
re-checked. One broken literal in the desktop sidebar footer is left untouched
pending an owner decision.

## Unreleased — Readable category icons on every tile

A category, event or account icon now stays readable on its own tinted tile.
The tile keeps the exact colour you saved; only the icon itself nudges toward
the text colour, and only as much as needed (never below 3:1 contrast). Colours
that were already readable are drawn exactly as saved, and nothing stored is
changed. In practice 10 of the 20 saved colours are adjusted in dark mode and
13 in light. The same rule covers the category grid, Home's category rows, the
event card, the entry details hero, the form previews (category, event and
account) and Insights' mover row. Emoji, charts, dots and swatches are
untouched. Numbers per colour: `docs/colour-contrast-audit.md` §7.

## Unreleased — Phase 5 colours follow the theme

The custom date-range dialog is now light and dark aware: before it was a hard
coded dark box, so in light mode its headline was nearly invisible. The Sync
link icon now uses the app's income green instead of raw Android green, and the
Add-screen category delete badge uses the theme's expense colour with its
on-accent glyph. Receipt/drag shadows, QR plates and the scanner copy use
existing roles and tokens with no pixel change. No new colour role was needed;
`design/tokens.json` stays the source of truth and `sync_tokens.py --check`
passes. Saved category, event and account colours are untouched — nothing was
migrated or remapped. A full light/dark contrast audit found that all eight
palette glyph-on-tinted-tile pairs fall below 3:1 in light mode (and some saved
swatches in dark); text pairs all pass 4.5:1. Fixes are proposed, not applied,
in `docs/colour-contrast-audit.md`. Before/after screenshots are in
`build/visual_checks/phase5`; no goldens needed updating.

## Unreleased — Group expenses that work like a split app

Groups now follow the familiar split-app flow. A group page opens with your
overall balance ("You are owed रू 2,500") and who owes whom in plain
sentences, then Add expense and Settle up, then one Activity list where each
expense says "you lent" or "you borrowed" and recorded payments appear (tap
one to delete it). Add expense asks for a description, the amount and who
paid, then lists everyone with their share: tick people for an equal split,
or type exact amounts or percentages with a live "रू X left" line. Settle up
is a full screen with suggested payments you can pick in one tap. With no
groups yet, the Groups tab offers Create group instead of a form that could
not be saved. The group page also updates straight away after changes.

## Unreleased — Clear selection in every tab bar

Every segmented control now shows its choice plainly in light and dark: a
tinted pill with a bold label. This covers Insights periods, Ledger tabs,
Add (Expense / Income), Lend / Borrow, Split a bill, avatar and icon pickers,
form sheets and Settings (Theme, Calendar, SMS).

## Unreleased — Ledger spacing and event cards

Ledger's blocks now follow one rhythm (12 dp between related items, 20 dp
between groups), so the filter chips no longer touch the list below. Events
use the same card as History: tap to see the event's entries, and use the
three dots to Edit, Share or Delete.

## Unreleased — Ledger colours and even filter chips

"To receive" and amounts owed to you are green like income; "To pay back" is
red like expense. The Pending / Settled / All chips (and Active / Settled /
All in Groups) now fill the row in equal widths.

## Unreleased — Insights period tabs and a cleaner Ledger

Insights: pick Month, 3 months, Year or FY with one tap. Last month, Last 6
months, All time and Custom range are in the Range pill. The decorative
sparkle is gone, and Monthly rhythm hides for periods of six months or more,
where Cash flow already shows the same months. Ledger: the Loans / Groups /
Events tabs come first, then "To receive" and "To pay back" side by side (tap
one to filter). Loan rows show the date, any reminder, a repayment bar and the
amount still due. The tab bar's sliding highlight uses a smoother curve.

## Unreleased — Faster with large ledgers

No visible change. With 10,000 entries, saving or editing anything used to
freeze every tab for about 0.6 s; it now takes under 0.1 s. Opening History or
Insights and typing in History search are 7-15x faster. App logos and launcher
icons are smaller files with identical pixels (about 450 KB saved). Restore
point: git tag `restore/pre-optimization`.

## Unreleased — UI revamp, pass 1 (Home and shared pieces)

Taps now answer the moment your finger lands: cards, tabs and the Add button
press in with a spring and bounce back, and list rows highlight instantly. The
bottom bar is a frosted, see-through layer and its selected tab slides across
instead of blinking. The top bar turns frosted as you scroll instead of drawing
a line. On Home, the balance slides with the month when you swipe, and screen
readers say "minus" for a negative balance. Restore point: git tag
`restore/pre-ui-revamp`.

## Unreleased — Merchant search and Top merchants insight

History search (Android and the LAN web app) now matches merchant names.
Insights has a new "Top merchants" card listing the five merchants with the
most spending in the selected range; it is on by default, including for
existing saved layouts, and appears in the shared report.

## Unreleased — Phase 4b icon consistency (tiles and glyphs)

Every icon-bearing tile now follows one geometry: small 32/r10, medium 40/r12
and large 64/r16, with a 14% direct tint for small/medium and the FormPreviewTile
16% alpha-blend for large. Picker-sheet, lent-summary, account-switcher, settings
and event tiles use the canonical tint; the form and account-editor previews are
the same large tile; the details hero radius is 16dp. The add-account tile is 40dp.
Round controls stay circles (popup trigger 40, event menu and Insights share 32,
photo menu 40) inside >=48dp tap areas. "All Accounts" is now `layers_outlined`
at weight 400 in the header, switcher and pickers; the bank payment tile keeps
`account_balance_outlined`. Widget-picker Insights uses `insert_chart_outlined`
and the scheduled loan reminder uses `alarm_outlined`. No data, schema, stored
values, navigation or emoji pages changed. Updated the affected tests and the
form light/dark goldens for the 64dp preview. Full `flutter test` 747 passed;
analyze, debug and release builds pass. Details in `docs/icon-design-spec.md` §13.

## Unreleased — Batch 2 forms moved to the shared sheet

Lent more / Borrowed more, Repayment, Remind me, Settle up, auto-category rules
and Merge now use the existing `FormSheet` instead of centred AlertDialogs. The
shared sheet gained optional subtitle, amount, switch, side-by-side Date/Time
and picker-row sections; all existing fields, validation and save logic are
unchanged, including the currency prefix and numeric keyboard on amount fields.
Top-up Date and Time write into the existing timestamp — no model, database or
sync change and no token/`AppSpacing` change. Added footer/validation/date-time
tests and light/dark goldens and screenshots for all six forms. Batch 2 suites
pass; the full suite has four pre-existing `history_redesign_test.dart` date-
rollover failures that also occur at the pre-Batch-2 HEAD.

## Unreleased — Batch 1 form sheet unified

Every `FormSheet` (and Account & avatar) now shares one footer: accent w600
Cancel on the left, secondary text actions beside it (error-coloured Delete on
edit, "Use default colour" for payment methods), and a filled accent pill
Create/Save on the right that stays disabled until the form is valid. The
shared field supports an optional trailing chevron, so the payment Type picker
uses it; the live preview tile is now 60dp/16dp and the icon grid blends the
selected colour at 18% in light and 28% in dark. Event, category and payment
method forms keep their existing fields, validation and save logic; no data
model, token or `AppSpacing` changed. Added footer/validation/preview tests
and light/dark goldens and screenshots for all six forms. Full `flutter test`:
722 passed, 0 failed.

## Unreleased — CI workflow repaired

Removed the obsolete `embedded-web` job and the `build_embedded_web.dart` step
from the APK job; the archived bundle is no longer rebuilt or checked in CI.
`flutter test` stays blocking in the web job. A clean branch export passed the
full CI step sequence locally; because `build_runner` deletes
`lib/theme/tokens.g.dart`, `python scripts/sync_tokens.py` now runs right after
`build_runner` in both jobs. No app behaviour changed.

## Unreleased — Stale tests aligned with current UI

Eleven tests now assert the current UI: w400 menu labels, shortened rules /
LAN / recovery copy, current-month entries for the collapse geometry, filter
pill menu interactions, the event card's Edit/Share/Delete menu, and real rect
non-overlap in one-handed mode. `test/category_drilldown_test.dart` was removed
with owner approval (its screen is reachable only from dead History code); the
dead code itself was not touched and is listed in `docs/history/DEAD_CODE.md`. No
goldens were updated and no app behaviour changed. Full `flutter test`:
661 passed, 0 failed.

## Unreleased — History day-header overflow fixed

At 360dp with 1.3x text the History day header's label could push the net amount
into a `RenderFlex` overflow. The label is now wrapped in `Flexible`, so its
existing single-line ellipsis actually applies when space is tight. No colours,
spacing, typography or web assets changed (`bs_layout_test.dart` now passes
unmodified).

## Unreleased — CI finding (no workflow change)

Documented why the push build is red: `flutter test` fails before the Pages
demo can be built or deployed, and the obsolete embedded-bundle check still
runs in CI. No workflow was edited.

## Unreleased — Test triage (no app change)

Triaged the 13 remaining `flutter test` failures: 12 are stale UI assertions
and one (`bs_layout_test.dart`) points at a real narrow-width History overflow.
No tests, goldens or app behaviour were changed by the triage itself.

## Unreleased — Stale embedded web bundle archived

The old compiled Flutter-web bundle (`assets/webapp/`, 45 files, version
`1.5.0+4`) moved to `archive/embedded-web-bundle/`. It was never bundled in the
APK nor served by the phone host — the live UI is the plain-JS `webapp/` bundle.
No app behaviour changed; CI/tool references to the old path are a separate
follow-up.

## Unreleased — Version stamp aligned

The Settings > About build stamp now matches `pubspec.yaml`: version `1.5.1`,
stamp `2026-11-30 (1.5.1+8)`. No UI or behaviour changed.

## Unreleased — Retire two archived-feature tests

The cloud-sync conformance test and the live LAN security test depended on data
and a Node relay that were moved into `archive/` by the cleanup. Both test files
now live next to that archived code (`archive/legacy-sync/` and
`archive/legacy-relay/`), so `flutter test` no longer runs them. No app code or
behaviour changed.

## Unreleased — New category keeps its emoji

Creating a category from the Add screen or History with an emoji chosen in the
sheet now stores that emoji, so the new tile shows it instead of the randomly
assigned icon. A deterministic icon code point is still kept as a fallback for
screens that need an icon widget. No colours, icons in the palette or layout
changed.

## Unreleased — Event thread card on History and Home

History event cards and the Home Events card are now one shared widget: the
event is a post with its entries as replies, joined by a thin solid line in the
gaps between tiles. The header shows the event's own saved icon and colour
(calendar + accent fallback); the old inset panel, header band, divider lines,
rails and chevron are gone. History keeps its Edit/Share/Delete three-dot menu
and long-press; Home has no menu at all. Share again sends the event's canvas
report PNG through the platform share sheet, as it did before the event-card
rebuild. The standalone PWA stays web pending; no tokens were changed.

## Unreleased — Edit category sheet fixes

The Edit category sheet now applies an emoji choice: the Icons|Emoji tabs open
on the category's current choice, the selected emoji appears in the preview and
on its tiles, and the choice survives a restart (stored as a key in settings,
with the icon code point kept as a fallback). Its footer has only Delete on the
left and Save on the right — Cancel is gone from edit sheets. The Icons/Emoji
labels are centred inside their segments. Category labels explicitly use no
text decoration, so the dragged copy no longer shows the double underline.
Existing icons and colours are unchanged; standalone PWA stays web pending.

## Unreleased — Category edit drag refined

Category edit mode now uses one long-press-then-drag gesture layer above the
pager, so a plain horizontal swipe still changes pages. The edge gradient and
chevron are gone: the target page dot grows and a light haptic marks pick-up,
slot changes and page switches. A 56dp edge hold for 400ms pages once and
re-arms after 600ms. The dragged copy is a normal tile in a root overlay at
1.06 scale with an 8dp shadow, kept on screen; tile labels are non-selectable
so long-press shows no underline. Cells are hit-tested by nearest centre on the
page currently shown, slots animate in ~200ms, and the drop animates into the
slot before a single storage write. Icons and colours are unchanged. This is a
test-only refinement; the standalone PWA stays web pending.

## Unreleased — Android scrolling screenshots

System long screenshots now work on Dhadda's scrollable screens. AOSP devices
(Android 12+) get a `ScrollCaptureCallback` that drives Flutter's visible list
tile by tile and restores the original scroll position afterwards. Xiaomi
HyperOS/MIUI gets an invisible native scroll proxy that forwards the system's
scroll commands to the same Flutter list, so its "Scroll" preview extends the
image through the real records instead of repeating one page. No new UI,
dependencies or data fields. Focused test: `test/scroll_capture_test.dart`.

## Unreleased — Batch 1 shared form sheet

All Batch 1 forms now use one `FormSheet` with the same footer: accent Cancel
text on the left and a filled accent pill ("Create" for add, "Save" for edit)
on the right; Delete stays a text action in the error colour on the left for
edit flows. Fields are filled 60dp / 14dp-radius surface-variant inputs with a
12sp label above a 16sp value; the sheet keeps its 28dp top corners, 40x4dp
handle, scrolling, keyboard awareness and 92% max height.

New/Edit event and New/Edit category share Name, Note (events), Budget (edit
category), a 6-column 48dp icon grid with 12 icons per page, the app's 12
colours in a 6x2 grid, and a live 60dp preview tile beside the name. Payment
methods use the same sheet with a Type picker row and "Use default". Add/Edit
account and Account & avatar share the new footer. Icon and colour values are
saved in the existing model fields; no new data fields were added, and the
earlier palette-key settings field was removed. Screenshots for all six forms
in light and dark are in `build/visual_checks/forms/`; Edit event and Edit
category also have committed goldens. Standalone PWA is web pending: this task
forbids token/CSS changes and the PWA has no equivalent sheets.

## Unreleased — Category edit and cross-page drag

Category edit mode now treats each type as one flat list paged in eights. A
long drag held near either edge for about 500ms pages the pager with a soft
accent-gradient/chevron hint and live dots; a hold at the end of a full last
page opens one temporary page, and empty pages disappear on exit. Tiles keep
their 72dp size and the flat order is persisted on drop. Tapping a tile body in
edit mode opens a reused "Edit category" `FormSheet` with the name, current
icon, an Icons|Emoji switch and eight palette-key colour swatches; Delete and
Save sit in the footer. Save keeps the category id (past entries stay tagged)
and stores a palette key so light and dark use their own shade. This is a
test-only build on the current commit for owner review; all existing icons and
untouched category colours are unchanged. Standalone PWA is web pending.

## Unreleased — Minimal copy

All UI copy is trimmed to short labels and single-verb buttons. Sheet name
fields read "Category name", "Event name" and "Account name"; the merchant
placeholder is "Merchant" and its add row reads "Add “text”". Examples and
parenthetical hints are gone ("Note", "Label", "Reference", "Budget", "Amount"),
and long explanatory sentences were shortened to short phrases. "Drag to
reorder" is the reorder helper; no other helper text was added. Icons, colours,
spacing and layout are unchanged. The standalone PWA's placeholders, pairing
copy and save buttons were shortened in the same task.

## Unreleased — Merchant "Add" row is label-only

The `+` icon before the "Add …" merchant suggestion on the Add expense screen
has been removed. The row keeps its tappable accent label, row height and
alignment. No colour, token or spacing changes; the standalone web PWA has no
merchant row and stays web pending.

## Unreleased — History event card tone and text weights

The entries panel now lifts clearly above the card in dark mode (a theme
surface-container step blended toward `surfaceVariant`) and stays a whisper
darker than the white card in light mode; still no border, divider or shadow,
with the same 12dp radius and 8dp margins. Event title is 17sp/600, entry
title 14sp/400 and amount 14sp/500, all fully opaque. Added luminance, weight
and no-divider/no-border tests; layout, menu, tokens and CSS are unchanged.

## Unreleased — repository cleanup (no app behaviour change)

Archived old experiments and stale docs, reorganised design references, updated
.gitignore, and wrote a complete documentation set (`README.md`, `AGENTS.md`,
`docs/PROJECT_CONTEXT.md`, `DESIGN_SYSTEM.md`, `ARCHITECTURE.md`, `WORKFLOW.md`,
`ROADMAP.md`, `DECISIONS.md`). No UI, data or sync behaviour changed.

## 1.5.0 (versionCode 4)

Rounds 1-3: redesigned UI, Insights and customizable Home; Nepali (BS)
calendar option and fiscal-year chip; ordered auto-category rules;
user-made accounts and phone-only receipt photos. Existing data is
preserved by additive, guarded migrations; AD mode is unchanged.

Note on Android version codes: split APKs add `1000 x ABI` to the
pubspec build number (arm64 = +2000), so `+4` installs as **2004** on
arm64, **1004** on armeabi-v7a and **3004** on x86_64. This is expected
and documented in `docs/PROJECT_CONTEXT.md`.

## 1.4.0 (versionCode 3)

First public open-source release line (Apache-2.0).

- **Storage:** financial records moved from SharedPreferences JSON to
  a transactional SQLite database (Drift), with automatic,
  verification-gated migration that preserves existing data. Old
  backup files still import.
- **Sync:** record-level merge with per-record revisions and deletion
  records — two devices adding different transactions offline now
  converge instead of one side winning. Legacy Snapshot v1 peers still
  import.
- **Backups:** optional encrypted backup format (modern passphrase KDF
  + authenticated encryption) alongside labeled plaintext export.
- **App lock:** PIN attempts are rate-limited with progressive delays;
  the PIN remains a privacy gate, not encryption. Android cloud backup
  of app data is explicitly disabled; in-app export/import is the
  backup mechanism.
- **LAN sync:** session credentials are cryptographically random;
  wrong-PIN attempts throttled; request sizes bounded. Local HTTP
  remains trusted-LAN only — see `docs/SECURITY_LAN.md`.
- **Reminders:** exact alarms where the OS grants access, inexact
  fallback otherwise; delivery is best-effort on restrictive OEM skins.
- **Performance:** dashboard aggregates memoized (large histories stay
  responsive); deterministic 1k–50k benchmark harness (`docs/PERF.md`).
- **Builds:** pinned Flutter 3.47.2 toolchain, fail-closed release
  signing, reproducible embedded-web bundle, SHA256SUMS on releases.

What this release does **not** claim: database encryption at rest,
confidentiality against hostile networks, cloud sync, automatic
cross-device sync, or guaranteed reminder delivery on every OEM.

## 1.3.1 (versionCode 2)

Pre-roadmap baseline (see `docs/BASELINE.md` — historical record):
working beta with SharedPreferences storage, whole-snapshot sync,
PIN/biometric lock, SMS import, and phone-hosted web UI.
