# Dhadda: Ledger tab (OpenCode prompt for hy4 flash free)

Design source of truth: the Claude canvas "Dhadda: Lent tab rework (Money hub)":
https://claude.ai/artifact/19zjqbovh5EBJ1V4mPNU3v

Run **Part 1 to Part 4 in order, each in a fresh OpenCode session**. Paste the **Shared rules** block at the top of every part. Do not start a part until the previous one is committed and builds.

---

## Shared rules (paste with every part)

You are working on Dhadda, a privacy-focused, local-first expense tracker (Flutter/Dart Android app). Read `PROJECT_CONTEXT.md` and `PROJECT_GUIDE.md` first and follow them.

1. **Do exactly what this prompt lists. Add nothing else.** No extra features, screens, settings, fields, filters, charts, animations or "improvements". If something is unclear or missing, do not invent it: skip it and list it under "Open questions" in your final report.
2. **Reuse the existing app.** Use the existing theme tokens, colors, text styles, spacing, popup-card style, collapsing top bar, icon set and navigation. The canvas colors are only a reference for the look; the app's own tokens win. Do not add packages unless unavoidable (if you must, name it and why).
3. **Do not break existing behaviour.** Existing Lent/Borrow logic, Events logic, Home, History, Insights, backups and sync must keep working exactly as they do now. Do not touch signing keys, app ids, the web app (`webapp/`) or the LAN sync code.
4. **Database changes** (only where a part says so): bump the schema version, write a safe migration that keeps all existing data, and confirm an upgrade from the current schema works. Never drop or rename existing tables or columns.
5. **Design rules:** minimal, Apple-level, symmetric spacing, same left/right page margins as other tabs, popup menus hug their content, selected items use the accent colour only (no tick marks), no emoji as icons, and amounts follow the existing hide-amounts setting.
6. **Git:** work on branch `ledger-tab` (create it from the current working branch in Part 1; reuse it afterwards). One commit per finished step with a clear message. Do not merge and do not push.
7. **Verify:** run `flutter analyze` and a debug build after each step. Fix every error you introduced. Do not install on a device unless the project guide says to.
8. **Final report** (short): what you changed (files), what you left out and why, open questions, and anything that looks wrong in the existing code that you did not touch.

---

## Part 1: Ledger shell, Loans and Events

### 1.0 Recon (no code changes yet)
Find and list: the current Lent tab screen, the bottom navigation, the add lent/borrow page, the existing Events feature (screens, data, how events are created and edited, and where it used to appear in History), and the existing three-dots menu and account avatar in the tab headers. Summarise in 10 lines, then continue.

### 1.1 Rename and re-icon the tab
- Rename the bottom-bar tab and the page title from **Lent** to **Ledger**.
- Tab icon: a **ledger book** (outlined open book with two short text lines, stroke style matching the other nav icons). Position and order in the bar stay the same.

### 1.2 Header
- Large collapsing title "Ledger" behaves exactly like the other tabs (same collapsing top bar, same position).
- Right side of the header, in this order: a **three-dots button** (round, same size as the avatar, thin border) and then the existing account avatar. The three-dots button opens the app's standard floating popup card with two items: **Budget** and **QR cards** (each with a small stroke icon). The popup hugs its content.
- **Budget:** only show this item if a Budget screen already exists in the app. If it does not, leave the item out and list it in Open questions. Do not build a Budget feature.
- **QR cards:** opens the screen from Part 3. Until Part 3 is done, the item can be hidden.

### 1.3 Section switcher
Replace the old "Lent | Borrowed" toggle with a **segmented control with three segments**: **Loans**, **Groups**, **Events**.
- Each segment shows a small stroke icon (16 px) before its label: **handshake** for Loans, **two people** for Groups, **calendar** for Events.
- Selected segment: soft accent-tinted fill and accent text. Unselected: muted text. Same card style as the old toggle (rounded, thin border).
- Switching segments swaps the content below; the header and the bottom bar stay. Remember the last selected segment while the app is open.

### 1.4 Loans segment (existing feature, new layout)
Keep all existing lent/borrow data and logic. Layout, top to bottom:
1. **Summary card** with two rows: **To receive** (up-arrow icon, positive colour) and **To return** (down-arrow icon, the app's negative colour). Same values as today. The old "Lent" and "Borrowed" pill buttons inside the card are removed.
2. **Filter chips:** Pending, Settled, All (unchanged behaviour).
3. **One list** inside a card, showing lent and borrowed entries together, newest first. Each row: person initials circle, name, a small muted line like `Lent · 12 Nov` or `Borrowed · 28 Oct`, and the amount on the right (positive colour for lent, negative colour for borrowed). Tapping a row opens the existing detail screen.
4. Empty state: keep the existing empty-state style, text "No loans here yet."
5. To keep the old Lent/Borrowed split available, tapping **To receive** or **To return** in the summary card filters the list to that type; tapping the same row again clears the filter. Show the active filter by tinting that row's icon background with the accent. (This replaces the removed toggle; do nothing more than this.)

### 1.5 Events segment (existing feature, moved here)
- Show the **existing events** as a plain list inside one card. **No filter chips, no summary card, no progress bars, no budget.**
- Each row: calendar icon tile, event name, a muted line `date range · N entries`, and the event total on the right.
- Tapping an event, creating one, editing one and deleting one use the **existing** screens and logic exactly as they work now. Do not change event data or add fields.
- Empty state: "No events yet."
- Do not re-add Events to History.

### 1.6 Context-aware floating + button
Keep the round + button where it is now (bottom right, beside the nav bar). Its action depends on the selected segment:

| Segment | Tap on + |
|---|---|
| Loans | Opens the existing add lent/borrow page (unchanged) |
| Groups | Opens "New group" (Part 2). Until Part 2 exists, hide the button on this segment |
| Events | Opens the existing "new event" flow |

Commit after 1.1-1.3, again after 1.4, and again after 1.5-1.6.

---

## Part 2: Groups and split bills

Run only after Part 1 is committed.

### 2.1 Data (migration required)
Add local tables, using the project's existing database layer and naming style:
- **groups**: id, name, created_at.
- **group_members**: id, group_id, name. Members are just names stored locally (no accounts, no sync of identities). One member is always "You" (the app owner).
- **group_expenses**: id, group_id, title, total_amount, paid_by_member_id, split_method (`equal` | `exact` | `percent`), created_at.
- **group_expense_shares**: id, expense_id, member_id, share_amount.
- **group_settlements**: id, group_id, from_member_id, to_member_id, amount, created_at.

Store money exactly like the rest of the app does (same type/unit). When splitting equally and the total does not divide evenly, give the extra smallest units to the payer first, so shares always add up to exactly the total.

### 2.2 Groups segment
Layout, top to bottom:
1. **Summary card:** **Owed to you** (positive colour) and **You owe** (negative colour), summed across all groups.
2. A **"Split a bill" card-button** (receipt icon, title "Split a bill", muted line "Divide an expense among members", chevron). Opens 2.4.
3. **Filter chips:** Active, Settled, All. A group is Settled when every balance in it is zero.
4. **Group list** in one card. Each row: people icon tile, group name, muted line `N members · ₹total total`, and on the right your net balance: `+₹2,700` (positive colour), `−₹1,200` (negative colour) or `Settled` (muted).
5. Empty state: "No groups yet."

### 2.3 New group and group detail
- **New group** (opened by the + button): name field and a members list where the user adds names. "You" is pre-added and cannot be removed. Save button.
- **Group detail** (tap a group), using the app's normal detail-page style:
  - Header: group name, back button.
  - A card with the balances: for each member, who owes whom, simplified to the fewest payments you can reasonably compute. Show only what the data supports.
  - A **Settle up** button that records a settlement (choose who pays whom and the amount, default the full suggested amount). Settlements reduce balances.
  - The list of the group's expenses (title, who paid, total, date). Tapping one opens it for edit/delete.
  - The + button on this page adds a group expense using the same form as 2.4 with the group preselected.
  - Editing the member list is allowed; deleting a member who has shares is not (show a short message).

### 2.4 Split a bill screen (see canvas board "Split a bill")
Top to bottom:
1. **Amount card:** the label "Amount", a large amount field, and a muted line showing `title · group · Paid by <name>`. The title is a small text field ("What was it for"), the group is chosen from existing groups, and "Paid by" defaults to You and can be changed to any member.
2. **Split between:** a row of member avatars (initials circles) the user can tap to include or exclude; included members get an accent ring and accent label. All members start included.
3. **Method control:** a three-way segmented control: **Equal | Exact | Percent**.
   - Equal: divide the amount among included members.
   - Exact: each included member gets an amount field; the screen shows what is still unassigned and blocks Save until it is exactly zero.
   - Percent: each included member gets a percent field; blocks Save until the total is exactly 100.
4. **Per-person list** in a card: initials tile, name, and the share on the right.
5. **Save split** button (accent filled, full width, pinned at the bottom with symmetric margins). Saving creates the group expense and its shares, and returns to the previous screen.

### 2.5 Boundaries
Group expenses and balances must **not** change Home, History or Insights totals in this round. Do not add group data to charts. If you think they should be linked, say so in Open questions.
Include the new group data in the app's existing backup export/import, following the same format rules as the other data, and keep old backups importable.

Commit after 2.1, after 2.2-2.3, and after 2.4.

---

## Part 3: QR cards and the Show QR shortcut

Run only after Part 2 is committed.

### 3.1 Data (migration required if you add a table)
A **QR card** has: id, label (for example "Savings · Nabil Bank"), holder name, an optional short masked reference text (for example `•••• 4521`), the QR **image**, `is_pinned`, created_at. The QR image is **picked from the phone gallery** (the user's saved bank/wallet QR screenshot) and stored in the app's private storage using the same method as existing receipt/avatar images. Do not generate or decode QR codes and do not store full account numbers.
Rules: at most one card is pinned. The first card added is pinned automatically. Deleting the pinned card pins the next one. Include QR cards in the existing backup export/import using the same approach as other images.

### 3.2 QR cards screen (opened from the three-dots menu; canvas board "QR cards")
- Title "QR cards" with a back button.
- **Pinned card** at the top in a large card: small label "Pinned" with a pin icon, the QR image large on a light rounded plate (so it scans well on dark theme), then the label and `holder · masked ref`.
- Below it a muted heading "Other cards" and a list in one card. Each row: QR icon tile, label, muted holder and reference, and a round **pin button** on the right. Tapping the pin button makes that card the pinned one (it moves to the top). Tapping a row opens it full screen.
- **Add QR card** button at the bottom (secondary style: soft accent tint, full width, same margins). The add flow: choose image, label, holder, optional masked reference, Save.
- Long-press a card for edit/delete using the app's standard popup card.
- Full-screen view: shows the QR large on a light plate, with the label and holder below it, and raises screen brightness while open (restore afterwards).
- Empty state: "No QR cards yet." with the Add button.

### 3.3 Show QR app shortcut
- **Add** a "Show QR" shortcut to the app's **existing** launcher long-press shortcuts. **Do not remove or replace any existing shortcut.** First look at how the current shortcuts are defined (static XML or dynamic) and use the same mechanism. If adding one would exceed the Android shortcut limit, do not remove another; list it in Open questions.
- Icon: a stroke QR icon in the style of the other shortcut icons.
- Action: opens the app straight into the **full-screen view of the pinned QR card**. If there are no QR cards yet, open the QR cards screen with the empty state.
- If the app lock is enabled, the shortcut must still go through the existing lock first.
- Do the same for the dev build (`com.dhadda.expense.dev`) following the existing pattern.

Commit after 3.1-3.2 and after 3.3.

---

## Part 4: Cleanup and documentation

1. Update `PROJECT_CONTEXT.md` with a short "Ledger tab" section: tab name and icon, the three segments and what each does, the + button table, the three-dots menu, Groups and split-bill data model and rules, QR cards and the shortcut, and the rule that group data does not affect Home/History/Insights totals.
2. Add a short "Design language" note for the Ledger tab: segmented control with icons, summary card, chip row, list-in-card, popup hugging content, accent only for selection.
3. Run the full test/analyze/build once more, and manually walk through these on a debug build or emulator if available: switch the three segments, add a loan, add an event, create a group with 3 members, split a bill equally and by exact amounts, settle up, add two QR cards, pin the second one, trigger the shortcut.
4. Give the final report with the branch name and the list of commits. Do not merge and do not push.
