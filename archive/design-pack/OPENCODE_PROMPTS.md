# Dhadda – OpenCode prompt pack (small-model friendly)

One session = one prompt. Start a fresh OpenCode session for each, paste the **HEADER**, then the prompt. Commit after every session. If a model stalls, split the step instead of re-explaining.

## Before you start

1. Copy these files into the repo under `design/` (they are plain HTML; read them as source for CSS values and markup, ignore `<x-dc>`, `{{accent}}`, `support.js`):
   - `Main.dc.html` – Home dashboard
   - `Edit.dc.html` – Edit home (drag, resize, hide)
   - `LinkIdle.dc.html`, `LinkActive.dc.html` – phone "Use on computer"
   - `dhadda-web-home-v2.html` – working JS reference for the add/details panel behaviour
2. Put the real app icon at `webapp/assets/logo.svg` (or `.png`). The design only has a "D" placeholder.
3. No new branches. Work on the branch you are on now (it should be the one that has the phone's Link to PC screen, probably `lan-sync`; check with `git branch --show-current`). Commit your pending mobile work first. Web sessions only touch `webapp/`, `docs/`, `design/`, so they can run at the same time as mobile sessions that touch `lib/`; just never run two sessions that edit the same folder.
4. Decisions already made: nav dock stays at the **top** (web convention, near the cursor); accounts switch from a **bank icon** popover (supports many accounts); balance shows a **real minus**; "Edit home" is a **header button**; receipts stay **local-only** for now.

## HEADER (paste at the top of every session)

```
You are working on the Dhadda expense app. Rules for this session:
1. First read PROJECT_CONTEXT.md, docs/WEB_RECON.md (if it exists), docs/DECISIONS.md (if it exists) and the files in design/.
2. Run `git status` and `git branch --show-current` first. Stay on the current branch: never create, switch, merge or delete branches. Another session may be editing other folders at the same time, so stage and commit ONLY the files you created or changed (`git add <those paths>`, never `git add -A`), with the message given.
3. Web = plain HTML/CSS/JS in webapp/. No framework, no npm packages, no build step, no CDN, no network calls.
4. Only edit or create the files named in the task. Do not refactor, rename or reformat anything else.
5. Do not invent data, labels or colours. Copy them from design/ and from lib/ (the Dart app).
6. Money: "रू" prefix, tabular numerals, real minus sign "−", Indian digit grouping (1,00,000). Dates: Bikram Sambat only (Mangsir 2083, "Sun 6 Mangsir").
7. CSS: write resets with :where() so component classes always win (a reset like `.root button{background:none}` once hid the accent circle on the add button).
8. When done, report: files changed, how to test, what you could not do. Do not ask questions; choose the simplest option and write it in docs/DECISIONS.md.
```

---

## W0 – Recon (read-only)

```
TASK: Change no code. Read webapp/ and lib/ and write docs/WEB_RECON.md with these numbered answers, each short, exact file names and function names, or the word MISSING:
1. File map of webapp/ (one line per file).
2. How data reaches the UI: where expenses, categories, loans, accounts live and the functions that read/write them.
3. How pages are rendered and routed today.
4. Where the Bikram Sambat conversion is in lib/ (file + functions) and how month names are produced.
5. The category list with colour and icon of each, from lib/.
6. The accent colour presets in lib/ (name + hex) and where the chosen accent is stored.
7. The Home greeting rule (which hours give morning/afternoon/evening/night) from lib/.
8. Where the Edit home layout is stored in lib/ and its JSON shape.
COMMIT MESSAGE: "docs: web recon"
```

## W1 – Foundation

```
TASK: Create the design foundation. Create ONLY these files:
webapp/css/tokens.css, webapp/css/base.css, webapp/css/components.css,
webapp/js/icons.js, webapp/js/format.js, webapp/js/bs-date.js, webapp/js/bs-date.test.html

1. tokens.css – :root variables, exactly:
--bg:#0A0E0D; --surface:#101514; --surface-2:#1B2321; --float:rgba(24,30,28,.94);
--line:rgba(255,255,255,.07); --text:#F5F7F6; --text-2:#A3ABA8; --text-3:#8A9390;
--accent:#F6A5B7; --on-accent:#1A0D11; --spent:#FF8A75; --income:#6FD6A0; --ok:#2DD4BF;
radii: --r-card:24px; --r-tile:11px; --r-pill:999px. Font: Inter, "Noto Sans Devanagari", "Nirmala UI", -apple-system, sans-serif.
Category colours: take them from lib/ (see docs/WEB_RECON.md) as --cat-<name>.
--accent and --on-accent will be changed at runtime; derive tints with color-mix(in srgb, var(--accent) N%, transparent).
2. base.css – reset (with :where), body background var(--bg) plus a faint accent glow at the top, focus ring 2px var(--accent), tabular numerals helper .n, thin dark scrollbar, prefers-reduced-motion.
3. components.css – .btn (primary: accent pill 46px; ghost: 1px outline), .icon-btn (40px circle, muted, hover tint), .seg + .seg button.on (segmented control, 34px high), .card (surface, 1px --line border, --r-card), .tile (36px, radius 11, colour via --c at 14%), .row (58px, hairline bottom), .chip, .skeleton, .sheet (for the drawer later).
4. icons.js – function icon(name, size=20) returning an inline stroke-SVG string (stroke-width 1.8, round caps). Names: home, history, insights, lent, plus, search, sync, bank, eye, grid, chevron-left, chevron-right, chevron-down, close, trash, laptop, copy, share, check, grip, minus, plus the category icons from lib/. Copy the SVG paths from design/*.html where they exist.
5. format.js – money(n, {sign}) -> "−रू 2,200" (en-IN grouping), amountParts(n) for splitting currency and number, percent(n).
6. bs-date.js – port the app's Dart BS conversion (see WEB_RECON.md): adToBs, bsToAd, todayBs, daysInBsMonth, monthName, weekdayShort. Add bs-date.test.html that checks 10 dates against known values from the app and prints PASS or FAIL for each.
ACCEPTANCE: opening bs-date.test.html shows 10 PASS.
COMMIT MESSAGE: "web: design foundation"
```

## W2 – App shell

```
TASK: Build the app shell. Edit only webapp/index.html, webapp/css/shell.css (new), webapp/js/shell.js (new), webapp/js/router.js (new). Match design/Main.dc.html exactly.

Top bar (84px, max-width 1360, padding 0 40px, same container as page content so left edges line up; 3 columns: brand | dock | tools):
- Brand: logo 34px (webapp/assets/logo.svg; if missing show the accent tile with "D") + "Dhadda" 18px/600, letter-spacing -.025em, vertically centred. To the right of "Dhadda": a 1px divider (rgba(255,255,255,.12)), 16px gap, then the greeting "Good night, Binod" in 13px regular, colour var(--text-3). Greeting words by time of day using the rule in WEB_RECON.md.
- Dock: floating pill (--float, 1px border, radius 34px, padding 5px) holding Home, History, Insights, Lent. Each item 46px high, icon 22px ABOVE a 10.5px label; active item: background rgba(255,255,255,.09), colour var(--accent). Right next to it (gap 10px) the Add button: 58px circle, solid var(--accent), icon plus 26px stroke 2.2, colour var(--on-accent). It must show the filled circle.
- Tools, right aligned: (a) sync icon button with a 7px green dot (no text anywhere that says "Synced…"), tooltip "Up to date · sync now", aria-label "Sync now"; states: live=green dot, syncing=spinning icon, offline=grey dot. Clicking calls window.dhaddaSync?.() if it exists, otherwise does nothing. (b) search icon button. (c) account avatar only: a 44px circle with a 1px border and the user avatar inside (accent-tinted background); no name or text beside it; aria-label "Account: <name>".
- Account switcher is NOT in the top bar. It is a bank icon button in the page header row (built in W3).
Routing: hash routes #/home #/history #/insights #/lent; active tab follows the hash; unknown hash goes to #/home. Each route calls a render function registered by a page module. Keyboard: N opens Add (event "dhadda:add"), "/" focuses search.
Accent: on startup read the stored accent, set --accent and --on-accent on :root. Dark text (#1A0D11-style) on light accents.
ACCEPTANCE: tabs switch pages without reload; add button is a filled accent circle; no "Synced" text; the title/cards will align with the brand's left edge.
COMMIT MESSAGE: "web: app shell"
```

## W3 – Home dashboard

```
TASK: Build the Home page. Create webapp/js/pages/home.js and webapp/css/home.css; register it with the router. Match design/Main.dc.html. Use the real data functions listed in docs/WEB_RECON.md, never sample data.

Page: max-width 1360, padding 8px 40px 48px.
Header row: left = month title "Mangsir 2083" (40px/44px, 700, letter-spacing -1.4px; the year in --text-3) with two 32px circle buttons for previous/next month. Right = [bank icon button (accounts popover: list of accounts with a check on the current one, then "Add account"), 40px circle] [segmented Month | 3 months | 6 months | Year] [pill button "Edit home" with grid icon].
Cards on a 12-column grid, gap 20px, in this order and default spans:
1. Summary (12): one card, columns 1.5fr 1fr 1fr 1fr with hairline dividers. Balance 52px/700 (coral + "· Overspent" label and a real "−" when negative; white otherwise); Spent (coral); Income (green); Lent out (white). Sub-lines: "Income रू X − Spent रू Y"; "N entries · avg रू X a day"; "None yet this month" or "N entries"; "N people · to receive".
2. Spending pace (8): SVG line/area of cumulative spend per day in the period; faint gridlines with 3 y labels; a dot and small tooltip for today; dashed projection = spent so far / days elapsed x days in month, shown ONLY for the current month, with caption "At this pace ≈ रू X by the end of <month>". For 3 months/6 months/Year draw monthly bars instead and no projection.
3. By category (4): 8px split bar, then up to 6 rows: category tile, name, percent, amount. Hovering a row dims the others.
4. Recent (5): last 5 entries with tile, category, "Sat 5 Mangsir · Cash", amount with "−" or "+". Click opens the drawer (W4). "See all" goes to #/history.
5. Payment (3): Bank, Cash, Card, E-wallet with 8px bars and totals.
6. Lent out (4): each person with outstanding amount and reminder, a "Settle" ghost button, "Open" link to #/lent.
Empty states: a calm one-line message per card, no placeholder numbers. Loading: skeletons.
Summary figures must be computed from the same functions the phone logic uses; if a function is missing, add a small helper in webapp/js/stats.js and note it in docs/DECISIONS.md.
ACCEPTANCE: numbers match the phone for the same month; period switch works; account switch reloads the figures.
COMMIT MESSAGE: "web: home dashboard"
```

## W4 – Add / Edit / Details drawer

```
TASK: Build the right slide-over drawer. Create webapp/js/drawer.js and webapp/css/drawer.css only. Reference behaviour: design/dhadda-web-home-v2.html (functions panel/add/save) and the phone's Add expense and details screens.
- Width 420px, slides in from the right over a scrim (rgba(0,0,0,.4)); radius 28px on the left corners; surface background.
- Opens on: the Add button, key N, a Recent row (details), "Edit" in details. Closes on Esc, scrim click, ✕. Trap focus inside; return focus to the opener.
- Add/Edit view: Expense | Income segmented; big centred amount input (64px, "रू" prefix, autofocus, Enter saves, digits only); date line "Today · <BS date>" with a small change control (three selects: year, month, day is acceptable); category chips (tile + name, selected chip tinted with the category colour); Payment segmented Cash | Bank | Card | E-wallet; note input; full-width accent Save button. Event and receipt stay out for now.
- Details view: back link, category tile, big signed amount, date, then rows Category / Payment / Account / Event / Note / Receipt, and Edit + Delete buttons. Delete asks "Delete this entry?" inline before removing.
- Saving writes through the existing data function, then closes and refreshes Home.
ACCEPTANCE: add, edit, delete all work and update the cards at once.
COMMIT MESSAGE: "web: entry drawer"
```

## W5 – Edit home (drag and drop)

```
TASK: Make Home customizable like the phone's Edit home. Edit webapp/js/pages/home.js, create webapp/js/home-layout.js and webapp/css/home-edit.css. Match design/Edit.dc.html.
Layout model: array of {id, span, hidden}. Ids: summary, pace, category, recent, payment, lent. Allowed spans per card: summary [12]; pace [8,12]; category [4,6]; recent [4,5,6]; payment [3,4,6]; lent [3,4,6]. Default = order and spans from design/Main.dc.html. Save as JSON under localStorage key "dhadda.homeLayout.v1" and expose getLayout()/setLayout() so sync can replace it later. Render the grid from this array with grid-auto-flow: row dense.
Edit mode ("Edit home" button, header changes to "Edit home" + Reset + Done):
- Each card becomes a dashed accent outline showing its title, a grip handle, a size toggle that cycles its allowed spans, and a round red minus badge (top-right) to hide it.
- Drag: pointerdown on the grip, the card lifts (rotate 1.4deg, scale 1.03, shadow), the grid shows an accent dashed "Drop here" slot at the nearest position, release drops and reorders. Esc cancels the drag.
- Keyboard: Tab to a grip, Space lifts, arrow keys move it, Space drops, Esc cancels.
- Hidden cards appear in a "Hidden cards" tray below the grid; the + button restores a card to the end.
- Done saves and leaves edit mode; Reset restores the default after a confirm.
ACCEPTANCE: layout persists after reload; Reset works; keyboard-only reordering works.
COMMIT MESSAGE: "web: edit home"
```

## W6 – History, Insights, Lent (first pass)

```
TASK: Build the three pages with the same components as Home. Create webapp/js/pages/history.js, insights.js, lent.js and webapp/css/pages.css. These have no mockups yet, so follow Home's patterns and the phone app's screens in design/ (History: Entries/Categories/Events tabs; Insights: period chips; Lent: people and loans).
- Same page container, header row (title left, filters right), cards on the grid, drawer for details.
- History: grouped by day with sticky day headers, search field, category filter chips, click row opens the drawer.
- Insights: period segmented (Month, 3 months, 6 months, Year), category breakdown, trend chart, top days.
- Lent: people list with outstanding amounts; click a person to see loans and a Settle action.
Keep every colour, size and radius from tokens.css.
ACCEPTANCE: all four tabs work and match Home's look.
COMMIT MESSAGE: "web: history, insights, lent"
```

Send me screenshots of Home and Edit home after W3 and W5 before continuing; those are the two sessions where small models drift.

---

## No merge step

Everything happens on one branch, so there is nothing to merge. Run P1 to L2 after W0 to W6 (or interleave them if you like; they touch different folders).

## P1 – Phone: Use on computer screens (Flutter, UI only)

```
TASK: Restyle the existing "Use on computer" screens in the Flutter app to match design/LinkIdle.dc.html and design/LinkActive.dc.html. Change UI code only; do not touch server, pairing or sync logic. Use the app's theme/tokens, never hard-coded hex values.
IDLE: back arrow + title "Use on computer"; a line illustration (laptop + phone with a dotted link, accent colour); title "Dhadda on your computer" 30/34 bold; body "See and manage your expenses on a bigger screen. Your data stays on this phone."; full-width 58px pill Start button (accent, laptop icon); Wi-Fi line "Keep this phone and the computer on the same Wi-Fi"; one card row "More ways to sync / Phone to phone, or a backup file" with chevron.
ACTIVE: status chip "Ready · Wi-Fi" (green tint); card 1: label "Open this on your computer", address large (e.g. 192.168.1.64:8765) with copy and share icon buttons, QR 148px on a white rounded tile; card 2: label "Pairing code" with "Expires in m:ss" on the right, the code in 36px bold with letter-spacing, and on the right ONE circular button: a progress ring around a refresh icon that gets a new code (no text link); row "Scan the computer's QR" with scan icon and chevron; section "Connected devices" (see P2); Stop as a full-width outlined coral pill pinned to the bottom over a fade.
ACCEPTANCE: both screens fit 390x844 without scrolling; all existing actions still work.
COMMIT MESSAGE: "phone: refine Use on computer UI"
```

## P2 – Phone: Connected devices with remove

```
TASK: Replace "Connected computers / No computers yet" with "Connected devices" and let the user remove devices. Read LAN_PLAN.md first and follow its storage and API style.
1. Persist trusted devices on the phone: id, label (browser + OS from the User-Agent, e.g. "Chrome on Windows"), pairedAt, trustedUntil (30 days if "Trust this computer" was chosen), lastSeen.
2. List them on the phone: icon tile, name, "Chrome · Trusted for 30 days" (or "This session only"), trailing trash button (44px target, coral).
3. Trash opens a bottom sheet "Remove <name>?" / "It will need the pairing code again." with Remove (coral) and Cancel. Remove deletes the trust record and closes that device's live connection at once.
4. Add to the phone host: GET /api/devices (needs a valid session) and DELETE /api/devices/<id>. A removed device gets 401 on its next request.
5. Empty state: one quiet line "No devices connected".
ACCEPTANCE: pair a computer, see it listed, remove it, and the browser returns to the pairing screen within a second.
COMMIT MESSAGE: "phone: connected devices with remove"
```

## L1 – Web: pairing screen and live sync

```
TASK: Add the web side of pairing and live sync. Follow LAN_PLAN.md. Create webapp/js/pairing.js and webapp/css/pairing.css; edit shell.js only to call it.
- If the browser has no valid trust, show a centred pairing screen instead of the app: 8 separate code cells (auto-advance, backspace goes back, paste fills all), a "Trust this computer for 30 days" toggle (default on), then states: "Approve on your phone" (waiting), success, rejected, expired code, phone not reachable. No modal, no banner text about syncing.
- The top-bar sync icon from W2 becomes real: live (green dot), syncing (spinner), offline (grey dot, tooltip "Phone not reachable"). Click = force a full sync by calling the sync function and set window.dhaddaSync to it. Live updates must appear in under 1 second.
- On 401, clear local trust and return to the pairing screen.
ACCEPTANCE: pair once, change an entry on the phone and see it in the browser within a second; click the sync icon forces a refresh.
COMMIT MESSAGE: "web: pairing and live sync"
```

## L2 – Accent and Home layout follow the phone

```
TASK: Make the web follow the phone's settings. Edit the sync payload on both sides as little as possible.
1. Include the phone's chosen accent (name + hex + on-accent) in the sync data; the web sets --accent and --on-accent when it changes.
2. Include the Home layout JSON ({id, span, hidden}[]) and the account list. Web getLayout()/setLayout() read and write it; whichever side saved last wins.
3. Do not sync receipts yet.
ACCEPTANCE: change the accent on the phone and the web updates within a second; reorder cards on the web and the phone shows the same order if it supports it, otherwise the web keeps its own copy and docs/DECISIONS.md says so.
COMMIT MESSAGE: "sync: accent and home layout"
```

---

## If the small model struggles

- Re-run only the failing step; paste the HEADER again.
- Tell it the exact file and line to fix; don't describe the whole screen again.
- For visual bugs, send me a screenshot and I'll give a one-paragraph fix.
