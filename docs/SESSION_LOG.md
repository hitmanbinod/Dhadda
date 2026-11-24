## 2026-11-24 - Consolidation of widget work (R, S1 to S3)
- Location: C:\Users\obino\Desktop\Dhadda; branch widgets-v2; commit cef6fd5
- Done: Committed uncommitted widget resources from quick-sailor (14e3064) and Strip/Top spend widget work from crisp-circuit (32b84e5); merged quick-sailor, crisp-circuit and mighty-engine (c97630f) into widgets-v2 in order (3b12b0d, 6924c27, cef6fd5). Conflicts in DhaddaWidgets.kt, WidgetData.kt, AndroidManifest.xml and strings.xml resolved under PART B rules; all seven providers, receivers, registrations, fields and strings verified once each.
- Brought in from elsewhere: none (no A3 copy/checkout; work integrated via branch commits and merges)
- Gates: check pass, build pass; installed: yes (192.168.1.64:5555)
- On integration branch: yes (cef6fd5)
- Next: Commit the pending top-bar work in the main folder in its own session; start every later session with "Read docs/WORKFLOW_RULES.md and follow PART A." then the task prompt.

## 2026-11-24 - People home-screen widget
- Commit: 3d0d5c7
- Done: Added widget_people (4x2, 250x110dp) with header/swap icon and three person rows with in/out chips; PeopleWidgetProvider reads wg_p{1..3}_name/_amount/_dir, hides the row on empty name, colours the amount by direction, and opens route "lent". Registered receiver/manifest/strings/refresh list and added the wg_* colours and drawables the layout needs.
- Brought in from elsewhere: none
- Gates: check pass, build pass; installed dev: yes (debug APK on 4750a3bc, PeopleWidgetProvider receiver present); installed production: yes (release APK on 4750a3bc, receiver present)
- Next: Add a writer for the wg_p{1..3}_* keys (nothing populates them yet, so rows stay hidden at runtime).

## 2026-11-24 - Paste-ready UI guide for the four tabs
- Commit: 4dc1f0b
- Done: Added design/UI_TABS_GUIDE.md — a compact, paste-ready MD reference for Home/History/Insights/Lent built from current source (including the staged collapsing-top-bar work): shell, tokens, shared bar, per-tab layout, interactions, empty states and redecoration rules.
- Brought in from elsewhere: none
- Gates: docs-only (no widget check applicable); build pass; installed dev: yes (4750a3bc, debug APK); installed production: not needed
- Next: Paste the guide into Claude alongside the four tab screenshots; commit the staged top-bar work separately.

## 2026-11-24 - People widget: real data and net-chip design
- Commit: ae12144
- Done: PeopleWidgetProvider now reads the top 3 outstanding loans from WidgetSnapshot (WidgetData.people, direction in = owes you / out = you owe) instead of empty prefs keys. Redesigned widget_people to match the supplied mock: Net chip (toReceive - toReturn) with signed amount, letter avatars, name + owes-you/you-owe subtitle and coloured amounts. Added WidgetData.netAmount() and the wg_bg_pill drawable; PIN hiding is respected.
- Brought in from elsewhere: none
- Gates: check pass, build pass; installed dev: yes (debug APK on 4750a3bc, new layout visible on home screen); installed production: yes (release APK on 4750a3bc)
- Next: The device's loans table is empty (verified read-only: 0 loans), so the widget correctly shows only its header and Net ₹0 until loans are added in the Lent tab.

## 2026-11-24 - Week home-screen widget (seven-day chart)
- Commit: 867d70e
- Done: Added widget_week (4x2, 250x110dp): "This week" header + w_total and a single w_chart ImageView. WeekWidgetProvider reads wg_week_total/values/today/labels from HomeWidgetPreferences and sets the bitmap from WeekChart; WeekChart draws a fixed 480x160 ARGB_8888 canvas with 7 rounded bars (wg_pill, today's wg_expense) and day letters in wg_text2, returning null on any error. Registered receiver/strings/refresh list; w_root opens route "insights".
- Brought in from elsewhere: none
- Gates: check pass, build pass (debug and release); installed dev: yes (debug APK on 4750a3bc, WeekWidgetProvider receiver present); installed production: yes (release APK on 4750a3bc, receiver present)
- Next: No Dart writer populates wg_week_* yet, so the widget shows its sample total and blank day letters until a Dart task normalizes and writes the four keys.

## 2026-11-24 - Week widget: live data instead of sample values
- Commit: pending
- Done: Wired the four wg_week_* keys. WidgetData.load() now computes Monday-first 7-day expense totals, normalizes each day to 0..100 against the peak day, and formats the total with the app currency (PIN-aware). MainActivity's `refresh` channel handler writes those values to HomeWidgetPreferences before broadcasting widget updates. Raised WeekChart's minimum bar height so the empty state still reads as a chart.
- Brought in from elsewhere: none
- Gates: check pass, build pass (debug and release); installed dev: yes (debug APK on 4750a3bc, prefs verified: today=1, labels M,T,W,T,F,S,S, total रू 0); installed production: yes (release APK on 4750a3bc)
- Next: The device's newest expense is 2026-11-16, so this week is genuinely empty; add a this-week expense to see bars. A pure-Dart normalizer ahead of the channel call is still pending.
