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
- Commit: 389f63d
- Done: Wired the four wg_week_* keys. WidgetData.load() now computes Monday-first 7-day expense totals, normalizes each day to 0..100 against the peak day, and formats the total with the app currency (PIN-aware). MainActivity's `refresh` channel handler writes those values to HomeWidgetPreferences before broadcasting widget updates. Raised WeekChart's minimum bar height so the empty state still reads as a chart.
- Brought in from elsewhere: none
- Gates: check pass, build pass (debug and release); installed dev: yes (debug APK on 4750a3bc, prefs verified: today=1, labels M,T,W,T,F,S,S, total रू 0); installed production: yes (release APK on 4750a3bc)
- Next: The device's newest expense is 2026-11-16, so this week is genuinely empty; add a this-week expense to see bars. A pure-Dart normalizer ahead of the channel call is still pending.

## 2026-11-24 - Android launcher shortcuts (Add expense / Link to PC / Lent)
- Commit: 48cff53
- Done: Added three static shortcuts via res/xml/shortcuts.xml (+ .dev debug overlay) and AndroidManifest meta-data. AppShortcuts.kt maps unique actions/extras to quick actions; MainActivity handles cold/warm start through the existing widget channel. lib/app_shortcuts.dart routes them: Add expense -> AddScreen(expense), Link to PC -> UseOnComputerScreen(autoStart: true, QR only, no pairing), Lent -> Lent tab + "Lent money to..." dialog via one-shot LoanAddRequest. Unknown actions stay on Home. Docs: docs/SHORTCUTS.md; PARITY notes Android-only OS shortcuts.
- Brought in from elsewhere: none. The pre-existing staged top-bar work was deliberately NOT included in commit 48cff53 (partial index used); it remains staged/unstaged exactly as before.
- Gates: flutter test 402/402 pass (incl. test/app_shortcuts_test.dart), flutter analyze --no-fatal-infos pass (14 pre-existing infos only), debug build pass, release build pass; aapt2 confirms the shortcut meta-data and all three shortcuts with correct target packages in both APKs. Installed dev: no (adb devices empty; 192.168.1.64:5555 refused); installed production: no (same reason).
- Next: With a device attached, install both APKs and run the manual cold/warm/PIN/launcher-picker checks in docs/SHORTCUTS.md.

## 2026-11-24 - Widgets launcher shortcut (in-app widget picker)
- Commit: 43d3fd8
- Done: Added a fourth static shortcut "Widgets" (action `com.dhadda.expense.shortcut.WIDGETS`, extras `widgets`) routed through AppShortcuts.kt / app_shortcuts.dart to a new `WidgetPickerScreen`. It lists all nine AppWidget providers via `WidgetPickerBridge.kt` (`expense/widget_picker`) and calls `requestPinAppWidget` on tap; the launcher still confirms placement, and a manual long-press hint covers unsupported launchers. Updated res/xml shortcuts (both variants), strings, icon, docs/SHORTCUTS.md, PARITY (web pending) and tests. The unrelated staged top-bar work was again excluded from the commit.
- Brought in from elsewhere: none
- Gates: flutter test 404/404 pass (incl. new widget_picker_test.dart), flutter analyze --no-fatal-infos pass (14 pre-existing infos), debug + release builds pass; aapt2 shows all four shortcuts with correct target packages in both APKs; on-device `cmd shortcut get-shortcuts` confirms ranks 0..3 in both apps; cold-starting the Widgets intent in both installed apps showed the picker with all nine widgets. Installed dev: yes (4750a3bc, debug APK); installed production: yes (4750a3bc, release APK).
- Next: Manual launcher long-press / warm-start / PIN-gate checks and the pin-confirmation tap remain on-device; pin tap is covered by a mocked widget test but was not confirmed on the launcher to avoid placing a widget.

## 2026-11-24 - Widgets catalogue for AI previews
- Commit: bf61bf2
- Done: Added docs/WIDGETS_CATALOG.md — one paste-ready reference for all nine home-screen widgets: sizes/cells, exact layout trees and IDs, sample text, data sources, click routes, both colour palettes (light/dark hex), shape radii, type scale, spacing, copy/paste CSS tokens and a source-file index. Derived from the actual XML/Kotlin sources for the requesting AI to build a minimal preview.
- Brought in from elsewhere: none
- Gates: docs-only (widget check pass, debug build pass); installed dev: yes (debug APK on 4750a3bc); installed production: not needed (docs only)
- Next: Keep the catalogue in sync whenever a widget layout, palette or provider changes.

## 2026-11-24 - Shortcut polish: Settings widgets entry, matching icons, no Lent shortcut
- Commit: d0e6c86
- Done: Removed the Lent launcher shortcut (its action/extra/strings are gone; the widget `lent` quick action still opens the Lent tab). Shortcut glyphs now match the in-app icons: `add`, `laptop_mac_outlined` (Link to PC) and `widgets_outlined` (Widgets). Added Android-only Settings → Widgets → Home-screen widgets entry that opens the same WidgetPickerScreen. Documented that Android has no public API for choosing the home-screen page/cell of a pinned widget (launcher decides, here the last page); options are drag-after-place, launcher picker, or an in-app AppWidgetHost.
- Brought in from elsewhere: none. A concurrent docs session added bf61bf2/e186bef/91e0e3c while this work was in progress; those commits were left intact and the pending commit was made on top of them.
- Gates: flutter test 404/404 pass (one flaky lan_server lockout test failed once in a full run, passed in isolation and on rerun), flutter analyze --no-fatal-infos pass (14 pre-existing infos), debug + release builds pass; aapt2 and on-device `cmd shortcut get-shortcuts` confirm exactly three shortcuts with ranks 0..2 in both apps. Verified on device that Settings → Widgets opens the nine-widget picker. Installed dev: yes (4750a3bc, debug APK); installed production: yes (4750a3bc, release APK).
- Next: Manual launcher long-press icon check and a pin-confirmation tap remain (not automated to avoid placing a widget).

## 2026-11-24 - Settings captions removed, widgets in Preferences, 3 accents
- Commit: 03ddd07
- Done: Removed the topic-description captions from Settings rows; moved the Android-only Home-screen widgets row into Preferences after Edit Home (Widgets section gone); Theme row is now icon + three pills with no label; Allowed senders shows the inline field with "(eSewa, Nabil..)" placeholder and suffix +; passphrase note shortened to "Needs a separate passphrase"; added Copper/Coffee/Euca presets (15 accents). Web shares the same Flutter screen; PARITY and PROJECT_CONTEXT updated. Added the annotated mock docs/settings_refined_preview.html.
- Brought in from elsewhere: none. The pre-existing staged top-bar work was excluded from commit 03ddd07 (partial index).
- Gates: flutter test 404/404 pass, flutter analyze --no-fatal-infos pass (14 pre-existing infos), debug + release builds pass; installed dev and production on 4750a3bc.
- Next: If the user dislikes the change, `git revert 03ddd07` restores the old Settings without touching app data; the three new accent names would then read "Custom".

## 2026-11-25 - Settings backup card alignment and smoother scrolling
- Commit: 6b1606d
- Done: Renamed the backup card to Backup & Import with Export in a column above Import, and Encrypted export + Import on one aligned row (same button width, centred icon/label, note on the same inset). Cached the receipts usage Future in MenuScreen state (refreshed after Clear all) and set ListView cacheExtent to 600 so rebuilds and flings do not re-open receipts storage or hit a build spike. PARITY updated; preview mock brought in line.
- Brought in from elsewhere: none. The pre-existing staged top-bar work was excluded from commit 6b1606d (partial index).
- Gates: flutter test 404/404 pass, flutter analyze --no-fatal-infos pass (14 pre-existing infos), debug + release builds pass; installed dev and production on 4750a3bc.
- Next: On-device feel of the scroll change is subjective; check the Settings fling on the phone and adjust cacheExtent if needed.

## 2026-11-25 - Device-accurate Settings mock
- Commit: d031ca7
- Done: Added docs/settings_device_mock.html built with the app's real Roboto and Material Icons font files (copied into docs/fonts/) and colours sampled from the live device (#0B100F background, #121A18 card, #82D5C8 resolved teal accent, #003731 on-accent). It renders the shipped Settings layout with real Material icon codepoints, with the actual phone screenshot (docs/settings_device_dev.png, dev app, Teal/Auto/Binod) beside it for comparison. Docs only; no app code changed.
- Brought in from elsewhere: the screenshot was captured from the connected device (4750a3bc, dev app); fonts were copied from the installed Flutter SDK cache.
- Gates: docs-only — no build or install needed; previous app build/install from 6b1606d remains on both packages.
- Next: The branch was switched to design-refinement by the user during this task; the commit landed there. HTML can only approximate Flutter rasterisation — the right-hand frame is the literal 100% device view.

## 2026-11-25 - Prompt 1: tokens and shared widgets
- Commit: aba968c
- Done: Added the requested metric tokens to `design/tokens.json` and taught `scripts/sync_tokens.py` to emit them as CSS vars plus `DesignTokens.*` Dart doubles. `AppCard` now uses the 20dp card radius; `SegmentedTabs` is a full-width 44dp card track with a 3dp inset, 11dp selectedFill pill, cardBorder and 13.5/12.5sp labels (the Insights 420dp cap is gone, haptic kept). Added token-driven `AppChip` and `AppListRow`; only these already-used widgets changed, no screens restyled. PARITY, UI_TABS_GUIDE and PROJECT_CONTEXT updated.
- Brought in from elsewhere: none. Pre-existing staged top-bar work was stashed before creating branch `design-refinement` from `widgets-v2`.
- Gates: `python scripts/sync_tokens.py --check` pass (python3 alias unavailable on Windows, used `python`), flutter analyze pass with 14 pre-existing infos, flutter test (theme_shared, one_handed, widgets_smoke) 12/12 pass, debug build pass; installed dev: yes (4750a3bc, launched with no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 2 screens can adopt `AppChip` / `AppListRow`; verify the new tabs visually on device at 360/412dp.

## 2026-11-25 - Prompt 2: floating bottom bar (phone only)
- Commit: 4971ded
- Done: Replaced the phone NavigationBar and Home-only Add pill with one `FloatingBottomBar` overlaid by `RootShell` on all four tabs; the NavigationRail at >=900dp is untouched. Capsule, items, SVG glyphs (`assets/icons/nav_*.svg` + `flutter_svg`), Add circle, scrim, haptic and 250ms animations are token-driven; Added `shadow` role/metrics in tokens. Scroll/one-handed clearances now account for the overlaid bar; tests that used the old pill/bar were updated to shell stand-ins.
- Brought in from elsewhere: none.
- Gates: `flutter analyze --no-fatal-infos` pass (14 pre-existing infos), `flutter test` 397/397 pass, debug build pass; installed dev: yes (4750a3bc, launched and tab switching + bar verified on device); installed production: not needed (no widget change). A one-off startup ANR dialog appeared on the first cold launch after install; a clean force-stop/relaunch showed no ANR and the app stayed responsive.
- Next: Prompt 13 replaces the Lent Add action with the new-loan flow; keep the nav bar's `home-add` test key until the screen tests are reworked.

## 2026-11-25 - Prompt 3: top bar contents for History, Insights and Lent
- Commit: 58f79e0
- Done: Restored the shared collapsing top bar feature from `topbar-oneui` (it had been stashed before this branch was created) and left `CollapsingTopBar` / `TopBarTokens` untouched. History's bar now has only Export CSV (dim when empty) then the avatar — Sync and calendar are gone; Insights and Lent keep title + avatar. `SettingsAvatarButton` is a 40 dp circle at 14 % accent with a 48 dp effective tap target (56 dp unscaled in the top bar). Re-applied prompt 2's edits to the restored Home/Insights screens; updated the obsolete sticky-bar and Sync tests.
- Brought in from elsewhere: BROUGHT IN: lib/theme/top_bar_tokens.dart FROM topbar-oneui (237c79f); BROUGHT IN: lib/widgets/collapsing_top_bar.dart FROM topbar-oneui (237c79f); BROUGHT IN: lib/screens/{home,history,insights,lent}_screen.dart, lib/widgets/profile_avatar.dart, test/collapsing_top_bar_test.dart, test/history_collapse_test.dart, test/home_redesign_test.dart FROM topbar-oneui (237c79f).
- Gates: `flutter analyze --no-fatal-infos` pass (15 infos), `flutter test` 404/404 pass, debug build pass; installed dev: NO — `adb install -r` failed with "no devices/emulators found" after the build (device 4750a3bc disconnected; `adb devices` empty and `adb reconnect` did not recover); installed production: not needed. The installed dev build therefore still has prompt 2's UI, not this one.
- Next: When the phone is back, install the debug APK and check the History bar (Export + avatar only) and the 40 dp avatar on all tabs; prompt 6 moves the date picker into the search field.

## 2026-11-25 - Prompt 4: Home header and three-dots menu
- Commit: 2d3881c
- Done: Home's title is the tappable month plus a 22 dp chevron (swipe/tap unchanged). An account row in the expanded bar holds the 40 dp avatar/name/greeting, an inert icon-only Switch account button and the overflow button, fading out by 50% collapse; old profile row, bottom Edit Home button and bar Edit/Sync icons are gone. New 224 dp `HomeMoreMenu` has Edit home / Sync now / Scan messages / Link to PC / hairline / Settings; Scan reuses the shared `scanSmsNow` helper (extracted from Settings unchanged) and Link to PC uses the shell's existing auto-start sync handler. Added a fading `header` slot to `CollapsingTopBar` without changing its metrics.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 infos), `flutter test` 404/404 pass, debug build pass; installed dev: NO — `adb install -r` failed with `INSTALL_FAILED_USER_RESTRICTED: Install canceled by user` (device was connected again; the on-phone confirmation was declined/never accepted); installed production: not needed. The phone still has prompt 2's build.
- Next: Re-install the debug APK when the install prompt is accepted; verify the account row fade and overflow menu on device. Prompt 14 wires the account button.

## 2026-11-25 - Prompt 5: Home sections
- Commit: 36c85fa
- Done: Uniform 24 dp gaps between every Home section and 12 dp from each title to its card. Balance caption gains an expense-coloured " · Overspent" cue only when negative and visible (no cue while masked), with a plain 22 dp eye at 48 dp in the right gutter. Stats is one card with 14 dp vertical padding, 16 dp column insets and 1 dp hairlines. By category uses a 6 dp bar (3 dp gaps, radius 3, 6 dp floor, no glow/divider) and 44 dp rows with a selectedFill/12 dp highlight; Budgets share the compact row; Recent is one card of shared `AppListRow`s with an accent "See all". New `homeSections` metrics synced to CSS/Dart.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (4750a3bc, launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 6 moves the date picker into the History search field and restyles the shared event group.

## 2026-11-25 - Prompt 6: History and shared event group
- Commit: dc99c8c
- Done: History tabs sit 20 dp under the bar (one-handed position unchanged) with the search field 12 dp below; the field is a 44 dp card-fill surface with 14 dp padding, 18 dp search icon, 15 sp hint and the "Jump to date" calendar as a 48 dp trailing button (clear button joins it while typing), keeping the 300 ms debounce and scroll collapse. Filters are `AppChip`s, day groups use 22/8 dp header spacing with tabular net amounts and one clipped card of `AppListRow`s (receipt marker preserved via a new optional `trailing`). `EventBranchGroup` lost its tree connectors for 36 dp event tiles, 15 sp names, up/down chevrons and 32 dp hairline-separated indented rows; Categories/Events keep actions with accent "New" buttons. New `history` / `eventGroup` metrics synced to CSS/Dart.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (4750a3bc, launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 7 continues the numbered design refinement series.

## 2026-11-25 - Prompt 7: Insights
- Commit: b02f18e
- Done: Period tabs sit 20 dp under the bar, full width with equal 12.5 sp labels (new `dense` flag on `SegmentedTabs`); fiscal caption and one-handed bottom pinning are unchanged. Empty periods use a 168 dp minimum `AppCard` with a centred EmptyState. "Money on loan" has a 13 sp "Now" and one grouped card of 16 dp-padded, hairline-separated 15 sp/500 + 15 sp/600 tabular rows. Remaining sections keep charts/data/interactions, use 24 dp spacing, type roles and shared `AppListRow`s for largest expenses. New `insights` metrics synced to CSS/Dart.
- Brought in from elsewhere: none. Unrelated pre-existing edits in accounts/add/home screens were left alone (the user committed them as `a29afb1` during this task).
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (4750a3bc, launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 8 continues the numbered design refinement series.

## 2026-11-25 - Prompt 8: Lent tab styling
- Commit: a130fa3
- Done: Lent's summary is one grouped card with two identical 14 dp-padded rows — 40 dp/12 dp-radius accent tiles (nav `nav_lent.svg` handshake / `outbox_outlined`), 13 sp captions over 22 sp/600 amounts, and fixed 104Ã-34 dp radius-17 accent pills that still open the new-loan dialog. Direction tabs sit 20 dp under the card with left-aligned "Pending"/"Settled"/"All" `AppChip`s 12 dp below (both pinned in one-handed mode); status chips scroll horizontally so 360 dp and 1.3Ã- text fit. Loan cards keep behaviour with 40 dp avatars, 4 dp track bars and 12 dp gaps. Empty state is a ≥200 dp `AppCard` with the same SVG handshake. Added `pill.radius`, `lent` metrics and an optional `EmptyState.iconWidget`.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (4750a3bc, launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 9 continues the numbered design refinement series.

## 2026-11-25 - Prompt 9: shared form components
- Commit: 65f48a2
- Done: Added `lib/widgets/form/` (barrel `form.dart`) with `FormScaffold` (56 dp bar, 48 dp back target, 20 sp/600 title, fading hairline on scroll, 20 dp body padding, pinned save bar), `AmountField` (plain 96 dp card, 13 sp caption, 0.62Ã- currency symbol, 44 sp/700 tabular numeric input, no focus accent), `ChoiceTile` (constant 1.5 dp border, 150 ms cross-fade, accent/onAccent when selected, selection haptic, button semantics), `FormGroupCard`/`FormRow` (56 dp rows, 16 dp padding, plain 20 dp icon, 48 dp-inset hairlines) and `PinnedSaveBar` (56 dp accent button, radius 28, scrim, inset/keyboard aware, disabled field fill). Extended `form` metrics and added `AppCard.group.dividerIndent`. No screen uses these yet.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (4750a3bc, launched, no fatal logcat); installed production: not needed (nothing mounted yet).
- Next: Prompt 10 continues the numbered design refinement series.

## 2026-11-25 - Prompt 10: Add expense/income part 1
- Commit: c59f3f1
- Done: Rebuilt `lib/screens/add_screen.dart` with `FormScaffold`, `SegmentedTabs` (Expense/Income labels only, selected in expense/income colour), `AmountField`, a non-scrolling 3/2-column `ChoiceTile` category grid, four 72 dp payment `ChoiceTile`s and `PinnedSaveBar` labelled "Save expense"/"Save income". Spacing follows 12/16/24/12 dp; "Account" is now "Payment" in the UI only. Added `ChoiceTile` radius/padding/content/long-press overrides, `AmountField` formatter/focus params, `SegmentedTabs.selectedColor` and `FormScaffold.saveBarKey`; `PinnedSaveBar` now uses a `FilledButton` so its disabled look and semantics stay standard. All defaults, validation, category rules, date/time/event/note, receipt capture and save behaviour are unchanged; details/receipt styling is left for prompt 11.
- Brought in from elsewhere: none. The pre-existing uncommitted cash-icon remap in `add_screen.dart` was preserved (cash now uses `payments_outlined`). Unrelated `accounts_screen.dart` edits were left alone.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (4750a3bc, launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 11 restyles the Add details card and receipt.

## 2026-11-25 - Prompt 11: Add part 2 and Edit screen
- Commit: 7936ec4
- Done: Add details are now a `FormGroupCard` (24 dp below payments) with split date/time halves and a 1 dp vertical hairline, a chevron "Event" row replacing the underlined dropdown, and a borderless 1–4 line note field with accent cursor. Receipt header "Receipt optional" sits 24 dp below; `ReceiptField` is one card with a 56 dp top row ("Add receipt"/count, gallery and camera icon buttons, no plus) and 76 dp thumbnails with per-photo remove buttons and an inset hairline. `showEntryActions` now pushes the same `AddScreen` prefilled ("Edit expense"/"Edit income", "Save changes"); update, receipt planning, rule snackbar and capture cleanup are preserved, Delete/Cancel removed.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos), `flutter test` 404/404 pass, debug build pass; installed dev: yes (device connected over adb TLS, launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 12 moves Delete to the entry details page.

## 2026-11-25 - Accounts vs payment methods documentation
- Commit: d858d8f
- Done: Replaced the earlier "Accounts vs Payment methods" section verbatim in `PROJECT_CONTEXT.md` and `PROJECT_GUIDE.md` (Account = `Ledger` / Personal / Business, payment methods = legacy `Account` class). Rewrote `docs/ACCOUNT_VS_PAYMENT_AUDIT.md` as a full inventory of legacy `Account` files/classes, `Txn.mode`/`accountId`, prefs/SQLite/JSON columns, UI strings, schema versions and migrations, plus the backup/export functions.
- Brought in from elsewhere: none.
- Gates: documentation-only, no code changed; no build or install needed.
- Next: implement the `Ledger` split (no `Ledger`/`ledgerId`/Personal/Business exists in code yet).

## 2026-11-25 - Prompt 12: Expense/Income details page
- Commit: pending
- Done: New `EntryDetailsScreen` full-screen read-only page (56 dp back/edit/overflow bar, centred tinted hero, read-only `FormGroupCard`, receipt section). `showEntryActions` opens it on tap/long-press from Recent, History entries and event groups, Insights "Largest expenses" (and category entries); swipe-delete with Undo is untouched. Edit pushes the prompt 11 form; Delete closes the page then shows the existing Undo snackbar. Added shared `AppPopupMenu`/`AppPopupPanel` (Home-menu style, 232 dp) for overflow, receipt options and the Camera/Gallery chooser; receipt Add/Replace/Delete use `ReceiptStore`, multiple receipts page with 6 dp dots. New `details` metrics synced to CSS/Dart; PARITY, UI guide and context updated.
- Brought in from elsewhere: none. Unrelated in-progress Ledger/sync edits (`lib/store.dart`, `lib/data/*`, `lib/sync/sync_v2.dart`, `lib/models.dart`, untracked `dhadda-design-pack*`) were left alone and not staged.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos, 0 errors), `flutter test` 409/409 pass, debug build pass; installed dev: yes (launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 13 continues the numbered design refinement series.

## 2026-11-25 - Phone: accounts (ledgers) data model
- Commit: bff81cf
- Done: Added the real Account concept as `Ledger` (data layer only). Personal (default) and Business seeded on first run, during legacy prefs migration and in the SQLite v4 upgrade; built-ins cannot be deleted (no delete API), custom ledgers can be added/renamed. `ledgerId` on entries and loans, current-ledger setting and API (`ledgers()`, `currentLedger`, `setCurrentLedger`, `addLedger`, `renameLedger`), ledger-scoped summary/category/recent/history/insights/lent queries, v1/v2 backup and import support (old backups land in Personal). Pre-migration JSON backup plus a one-time pre-ledger DB file copy. No UI changes.
- Brought in from elsewhere: none.
- Gates: `dart analyze` pass (15 pre-existing infos, 0 errors/warnings), `flutter test` 409/409 pass (5 new ledger tests); installed dev: no (user asked not to build or install); installed production: no (not needed).
- Next: wire the account switcher and screens to the ledger API; this task intentionally left UI untouched.

## 2026-11-25 - Prompt 13: Add loan screen
- Commit: pending
- Done: Replaced the new-loan dialog with a full-screen `AddLoanScreen` built from the prompt 9 components. The Lent tab's shared Add button (current Lent/Borrowed toggle) and both summary pills push it with the right preset direction. Added the 40 dp accent-tinted name avatar with initials/person glyph, borderless `Autocomplete` with Home-menu-style suggestions, up to six recent-people `AppChip`s (newest first, unique), "Lent on"/"Borrowed on" and "Remind me" rows with a 13 sp subtitle, the two-halves reminder date/time (default tomorrow 9:00) with inline exact-alarm guidance only when needed, and the borderless note row. `PinnedSaveBar` "Save loan" shows "Need a name and a valid amount" as a 13 sp expense-coloured caption 8 dp above the button. Loan data, validation and the other loan dialogs are unchanged. `FormScaffold`/`PinnedSaveBar` gained an optional caption slot; `form.dividerWidth` was added and synced.
- Brought in from elsewhere: none. The concurrent ledger work was committed as `bff81cf` by its owner and was not staged here.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos, 0 errors), `flutter test` 410/410 pass, debug build pass; installed dev: yes (first install canceled on device, retry succeeded); installed production: not needed (no widget change).
- Next: Prompt 14 continues the numbered design refinement series.

## 2026-11-25 - Phone: account switcher sheet
- Commit: pending
- Done: The bank icon on Home now opens an Accounts sheet listing real Ledger books (Personal, Business and custom ones) with a bank icon, name and accent check on the active book. Its inline name field + Save calls `addLedger`; no payment methods are listed. Picking a book calls `setCurrentLedger`, pops the sheet and rebuilds Home from `store.ledgerTransactions` (balance, categories, recent). The greeting is now "Good afternoon · Personal" via `homeAccountGreeting`; the old UI-only `currentAccountId`/`onAccountChanged` wiring is gone. PARITY/context updated; no tokens changed.
- Brought in from elsewhere: none. Concurrent Add-loan edits in PROJECT_CONTEXT.md, PARITY.md, SESSION_LOG.md, tokens and the UI guide were left unstaged.
- Gates: `flutter analyze` pass (15 pre-existing infos, 0 errors/warnings), `flutter test` 410/410 pass; build: not run (user asked not to build/install); installed dev: no; installed production: no (not needed).
- Next: wire History, Insights and Lent to the active ledger; Home is the first switched screen.

## 2026-11-25 - Phone: account and payment labels
- Commit: 1ed080c
- Done: Add/Edit keeps the four Payment chips and gains an "Account" row (bank icon, active ledger name, chevron) whose tap opens the account sheet in pick mode — `AccountSwitcherSheet.pick` marks the chosen book and returns its id without calling `setCurrentLedger`. New entries save that ledgerId (default: active ledger); edits save their chosen book via new optional `ledgerId` args on `addTransaction`/`updateTransaction`. Entry details now shows both "Account" (bank icon, ledger name) and "Payment" rows; the Payment row and payment tiles use `paymentIconForType` (money/bank/card/wallet, cash fallback), reverting the a29afb1 bank-default so the bank glyph stays on Home's account button and account rows. Legacy payment labels now read "Payment" — Settings row/screen "Payment methods", its add/edit/merge/delete copy, History's filter chip and Insights' "Other payments"/"Unknown payment"; code classes/keys untouched. PARITY, context and UI guide updated; no tokens changed.
- Brought in from elsewhere: none.
- Gates: `flutter analyze --no-fatal-infos` pass (15 pre-existing infos, 0 errors/warnings), `flutter test` 410/410 pass; build: not run (user asked not to build/install); installed dev: no; installed production: no (not needed).
- Next: History, Insights and Lent still need to be wired to the active ledger for browsing (this task only scoped the entry form/details).

## 2026-11-25 - Prompt 14: Accounts (functional)
- Commit: pending
- Done: Accounts are now fully functional books. `Ledger` gained `icon` and a per-book `budgets` map; SQLite moved to v5 (`ledgers.icon`/`ledgers.budgets`) with a one-time Dart migration (`expense_ledger_accounts_migrated_v1`) that copies legacy `Category.budget` into Personal. Added `deleteLedger` (built-ins protected; entries, loans and budgets move to Personal), `ledgerOf`, `budgetFor`, per-book `setBudget`, optional `ledgerId` on addLoan/addBorrow, and ledger-filtered History/budget displays. The account sheet was restyled to spec (surface2, 58 % barrier, 36Ã-4 handle, 20/600 title, 64 dp rows, 40 dp tiles, 54 dp hairlines, dashed Add tile), gained a name+icon Add sheet and long-press rename/delete with confirmation, and Home uses `switch_account_outlined`. Add expense/income, Add loan and entry details expose the Account row (details after Payment). New `accountSheet` tokens synced; PARITY/UI guide/context updated. Integrated the concurrently committed account-label work (`a6f102c`, `070d3b0`, `1ed080c`) instead of duplicating it.
- Brought in from elsewhere: none. Concurrent phone-session commits were left as they landed.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze pass (15 pre-existing infos, 0 errors), `flutter test` 414/414 pass (4 new account tests), debug build pass; installed dev: yes (launched, no fatal logcat); installed production: not needed (no widget change).
- Next: Prompt 15 continues the numbered design refinement series.

## 2026-11-25 - Prompt 15: final QA
- Commit: pending
- Done: Audited all eight QA points and fixed only deviations. Raw `Card` widgets now use the 20 dp radius via `CardThemeData`, Edit Home reorder rows use `Radii.cardLarge`, the search field's 44 dp leading tap target uses `history.searchLeadingTap`, Add's jiggle uses `Motion.base`, and Category Entries uses expense/income/text theme roles instead of material colours. All remaining analyzer infos were cleared (braces, `ScrollCacheExtent`, CLI `print` ignore), so `flutter analyze` reports no issues. Added `test/final_qa_test.dart` for the 360/412 dp, light/dark, two-accent, 1.15x text, one-handed, hidden-balance, empty-app and >=900 dp matrix. PARITY, UI guide and context updated; no features added.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` pass, flutter analyze clean (No issues found), `flutter test` 416/416 pass, debug build pass; installed dev: yes (rebuilt/reinstalled, launched, no fatal logcat); installed production: yes (release build reinstalled on user request, launched, no fatal logcat).
- Next: numbered design refinement series complete.

## 2026-11-26 - Prompt 1: History pill row, menus and search bar
- Commit: pending
- Done: Removed the Entries/Categories/Events segmented bar from History (view code kept, not shown). Search field now 44/14 with 14/5 padding, 18 dp search icon and a 36 dp sort button (Newest/Oldest/Highest/Lowest) instead of the calendar. Added a full-bleed, 8 dp-gapped pill row with Date (always active, This month default), All, Category, Payment, Event and Account pills; new reusable `HistoryFilterPill` + `HistoryMenuCard` + `showHistoryMenu` in `lib/widgets/history_filter_bar.dart` provide the 200 dp popup, 60% scrim, selected check, 6-row scroll, auto-scroll to the opened pill and right-aligned Account menu. All filters AND with search; date ranges use `appCalendar` (Current FY helper) and Custom Range just closes for now. Insights' legacy payment-account request still works.
- Brought in from elsewhere: none.
- Gates: flutter analyze clean (No issues found), debug build pass; `flutter test` 406/416 (10 failures are stale UI assertions expecting the removed tab bar / pre-existing dates; tests untouched per task scope); installed dev: no (INSTALL_FAILED_USER_RESTRICTED, install canceled by user); installed production: not needed.
- Next: Prompt 2 can add the Custom Range picker; update the stale History tests when they are back in scope.

## 2026-11-26 - Account mode header icons
- Commit: pending (amended; see git log)
- Done: Added `lib/widgets/account_mode_icon.dart` — one CustomPainter family for Personal (head + shoulders), Business (briefcase + handle + clasp) and All Accounts (stacked layers + check), 1.8px round stroke on a 24dp box at 22dp display, painted with the theme's `textSecondary` role. `accountModeOf()` derives the mode from the store's existing `currentLedgerId`; Home's account button uses it for the two built-in books and keeps `switch_account_outlined` for custom books, so custom icons, filtering, switching, persistence and the overflow menu are untouched. No new state or dependency. Focused tests cover the mapping, all three glyphs in light/dark, immediate switching and the custom-account fallback; context/parity updated.
- Brought in from elsewhere: none.
- Gates: flutter analyze clean (No issues found); `flutter test test/account_mode_icon_test.dart` 4/4 pass; full `flutter test` 412/421 with 9 stale History UI failures from the concurrent History pill-row work (unrelated files); debug build pass, installed dev: yes; release build: FAIL — generated `GeneratedPluginRegistrant.java` references `dev.flutter.plugins.integration_test.IntegrationTestPlugin` from the concurrently added `integration_test` dev dependency, so no release APK and installed production: no.
- Next: The other session should reconcile the `integration_test` dev dependency with the generated Android plugin registrant before the next release build; the All Accounts glyph is ready for any future explicit all-accounts selection (the store has no such mode today).

## 2026-11-26 - Prompt 2: History custom range picker
- Commit: pending (amended; see git log)
- Done: Added `lib/widgets/range_picker_dialog.dart` with `showRangePickerDialog` / `DateRangeSelection`: a centred 60%-scrim dialog (popup #181E1C, muted #8A9390, 1px white 8%, 28 radius, 22/16/14 padding, 8dp inset rows), SELECT RANGE label, Nov 10 – Nov 25 headline, month arrows, 7-column/40dp day grid, accent@16% band with 20dp row-end rounding, 38dp accent endpoint circles with half-bands and #1A0D11 text, and a 40dp footer with inclusive day count plus Cancel/OK. No pencil (typing dates left out per spec). History now opens it from Custom Range, keeps the previous custom range as the initial selection (else 1st of month to today), applies on OK and keeps the old filter on Cancel; the applied pill shows "10 Nov – 25 Nov" with a 16dp calendar and a 14dp close instead of the chevron, label tap reopens the menu with no selected row, close resets to This month, and filtering covers 00:00 to 23:59:59. AD pill dates use day-first short form, BS uses `appDayShort`.
- Brought in from elsewhere: none. Concurrent `home_screen.dart` and `account_mode_icon.dart` work left untouched and unstaged.
- Gates: flutter analyze clean (No issues found), debug build pass; `flutter test` 411/420 pass (9 stale History/tab-bar UI failures from Prompt 1, tests untouched per scope); throwaway dialog behaviour test passed and was removed; installed dev: yes (verified range band, pill label/close and filtered list on device); installed production: not needed (no native widget change; the concurrent `integration_test` dependency currently breaks release builds).
- Next: Web parity for the History pill row and range picker is still pending; update `design/PARITY.md` when web is back in scope.

## 2026-11-26 - Prompt 3: History Spent / Income / Net bar
- Commit: pending (amended; see git log)
- Done: Added the summary bar between the filter pills and the first date group: one 20 dp card with 1 px border, 14 dp vertical padding, three equal centred columns and 1 px dividers, 13 sp muted labels 6 dp above 18 sp/700/−0.3 values, a 12 sp/600/85% currency symbol, and expense/income colours with a real minus for negative Net. Spent/Income/Net are summed from the already-filtered list (date, type, category, payment, event, account, search) on every rebuild; no matches show रू 0 in all three. No old single-line summary text existed in this checkout to remove. `history.summary*` tokens were added and synced to Dart/CSS; PARITY marks the standalone PWA History row web pending (pill filters still absent there).
- Brought in from elsewhere: none. Concurrent `lib/models.dart` / `lib/store.dart` work left untouched and unstaged.
- Gates: flutter analyze: no errors (3 pre-existing `_scopeKey` unused warnings in concurrent `lib/store.dart`), debug build pass; `python scripts/sync_tokens.py --check` pass; installed dev: no (INSTALL_FAILED_USER_RESTRICTED, install canceled by user); installed production: not needed (no native widget change).
- Next: Port the pill row and this bar to `webapp/app.js` when web is back in scope.

## 2026-11-26 - All Accounts selection mode
- Commit: pending (amended; see git log)
- Done: Added typed `AccountSelection` (`lib/models.dart`): `AccountSelection.all` has a null ledger id, individual selections keep a real id. `ExpenseStore` persists `all_accounts_v1` in `expense_meta_v1` beside `currentLedgerId` (which stays the last individual book and new-entry default); `selectAllAccounts()` / `setCurrentLedger()` are the only selection writers. `ledgerTransactions`, `ledgerLoans`, `budgetFor`, monthly/Insights analytics, loan totals, recent/month/project queries now aggregate every book in All mode with each record counted once and its original `ledgerId` unchanged. Home's header uses `accountModeOfSelection` (All glyph for combined view, custom books show their own icon) and greeting reads "· All accounts"; the account sheet gained a permanent checked `Key('account-all')` row (Home only — form pick still requires a real ledger id). No DB migration, schema, snapshot or sync-protocol change; custom ledger add/edit/delete/import behaviour untouched.
- Brought in from elsewhere: none. Earlier concurrent History/design work was committed before this task; its nine stale History UI assertions still fail and were left untouched.
- Gates: flutter analyze clean (No issues found); focused tests 20/20 pass (`all_accounts_test.dart`, `account_mode_icon_test.dart`, `ledgers_test.dart`); full `flutter test` 418/427 with the same nine stale History UI failures; debug build pass, installed dev: yes; release build pass, installed production: yes (both installs succeeded).
- Next: Budget edits made while All Accounts is active still write to the last individual book; consider a dedicated budget scope picker or making the aggregate read-only there. Lent's list and Category Entries still read raw unscoped lists (pre-existing behaviour, unchanged here).

## 2026-11-26 - History: fix range picker painting + group total alignment
- Commit: pending (amended; see git log)
- Done: `range_picker_dialog.dart` now opens inside a real `Dialog` (60% scrim unchanged, #181E1C surface, horizontal 16 inset, 28 radius, 8% white border), so its text has a Material ancestor; every Text uses `Theme.of(context).textTheme...copyWith(..., decoration: TextDecoration.none)` and the app font. The day grid's half bands are now positioned with `Positioned.fill` + `Align` (a bare `FractionallySizedBox.alignment` only aligned its own child, so the start band was painted on the LEFT half and left a square block behind the circle); start band is right-half only, end band left-half only, single day has no band, in-between bands round at Sunday/1st and Saturday/last-day. History's date-group header is a plain `Row(Text(label), Spacer, Text(total))`: label flush left, total flush right with tabular figures; styles unchanged.
- Brought in from elsewhere: none. Concurrent All Accounts work was already committed and left untouched.
- Gates: flutter analyze clean (No issues found), debug build pass; `flutter test` not rerun (code-only UI fix; nine pre-existing stale History UI assertions remain); installed dev: yes (verified no underlines, correct font, right-half start band with no square block, and flush-right group totals on device); installed production: yes (release build passed and APK reinstalled on user request).
- Next: None.

## 2026-11-26 - Home refinement: account glyphs, fixed rhythm, spacing audit
- Commit: pending (amended; see git log)
- Done: Home header is a fixed 44dp row (avatar + greeting-only name block ... bare 26dp accent account icon + 44dp dots) with a live trailing copy so the Accounts sheet opens at every scroll offset; "Overspent" is gone and Balance keeps only its 4dp label/amount pair. Shared `TopBarTokens` now give all four tabs a 20dp gutter, 8+44+24+48+8=132 expanded / 4+48+4=56 collapsed geometry; the first section starts 16dp below the bar (24dp below the title), remaining gaps stay 24dp, and five off-grid 2dp Home gaps became 4dp. One Material account glyph family (`AccountIcon`): filled bank = All Accounts (heavy), outlined person = Personal, trending-up in a 1.75dp rounded square = Business; named icons/emoji for custom books, same glyphs in the sheet, coral selected check, "All Accounts" label. Add/Edit account gained a live preview, name field, Icons/Emoji toggle, 5-column 56dp picker with accent border and a single-emoji field/picker; `Ledger` stores `iconType`/`iconValue` with prefs + Drift v6 migration defaults that keep old Personal/Business/custom icons. `SPACING_REPORT.md` audits Home, Accounts and Add account.
- Brought in from elsewhere: none. Concurrent webapp/docs edits from another session were left unstaged.
- Gates: flutter analyze clean (No issues found); debug build pass; focused tests (`account_mode_icon`, `all_accounts`, `home_refinement`, `home_redesign`, `collapsing_top_bar`, `ledgers`, `final_qa`) pass; full `flutter test` 423/433 with 10 pre-existing stale History/BS-layout/event-visual failures (bs_layout verified against HEAD); installed dev: yes (debug APK reinstalled); installed production: not needed (no native widget change).
- Next: Web parity for the standalone PWA is marked pending in `design/PARITY.md` (Android-only task); the stale History assertions and the BS 1.3x day-header overflow remain for a History-scoped task.

## 2026-11-26 - Install release build of the Home refinement
- Commit: docs only (see git log); app code is `8261a58`
- Done: Built `flutter build apk --release` (82.1MB) and reinstalled `build\app\outputs\flutter-apk\app-release.apk` with `adb install -r`; no source changes, so both apps now run the same Home/account-icon refinement from the main checkout.
- Brought in from elsewhere: none.
- Gates: release build pass; installed production: yes (Success); installed dev: yes (from the previous task); checks not rerun (no code change).
- Next: None.

## 2026-11-26 - Manage accounts after creation (edit / delete)
- Commit: see git log (`accounts: expose edit and delete for created accounts`)
- Done: Every Home switcher row now has a visible 44dp edit button (`Icons.edit_outlined`, key `account-edit-<ledgerId>`) that opens the existing edit sheet; long-press remains a shortcut. Built-in books get the same rename/icon editor but no Delete action; custom books keep the coral Delete with its confirmation, and deleting reassigns their entries/loans to Personal as before. Edit taps do not select the book or close the switcher, and entry-form pick mode still hides all editing controls. Added `test/account_edit_test.dart` for rename, delete and the built-in guard.
- Brought in from elsewhere: none. Concurrent widget/sync work was committed by another session; only task files were staged.
- Gates: flutter analyze clean (No issues found); debug build pass; focused tests (account_edit, all_accounts, home_refinement, account_mode_icon) 20/20 pass; full suite not rerun (last full run had 10 pre-existing stale History/BS failures); installed dev: yes (debug APK reinstalled); installed production: not needed (no native widget change).
- Next: None.

## 2026-11-26 - Widgets respect Hide balance
- Commit: pending (amended; see git log)
- Done: `WidgetSnapshot.load()` now masks widget amounts when `expense_meta_v1.hideBalance` is on (in addition to a PIN hash), so the Home eye / Settings "Hide balance on launch" hides Today, Month, Lent, Strip, Top spend, Recent, People and Week. `ExpenseStore.setHideBalance()` awaits the pref write and asks Android to repaint widgets; the channel call is fire-and-forget to avoid blocking the test binding. Today's hidden note now reads "Amounts hidden · open app to see"; widget docs and PROJECT_CONTEXT updated.
- Brought in from elsewhere: none. The concurrent `lib/screens/use_on_computer_screen.dart` edit and untracked design-pack files were left untouched and unstaged.
- Gates: `dart run tool/check_widgets.dart` pass; `flutter analyze --no-fatal-infos` clean; focused `home_customize_test.dart` + `final_qa_test.dart` 16/16 pass; full `flutter test` 426 pass / 10 known stale History/BS failures (no new failures); debug + release builds pass; installed dev: yes (`adb install -r`, all nine providers registered); installed production: yes (`adb install -r`, all nine providers registered). Note: a full run was stopped and generated Flutter temp files cleared after the C: drive filled up (environmental, not a code failure).
- Next: None.

## 2026-11-26 - Account picker popup + shared AppPopupMenu
- Commit: see git log (`accounts: shared popup picker, colour selection and long-press edit`)
- Done: Replaced the Home Accounts bottom sheet with a right-aligned anchored card using the same `AppPopupMenu` / `AppPopupPanel` component, scrim, animation and geometry as the 3-dots menu; `HomeMoreMenu` is now an adapter and entry-details/receipt popups inherit the shared tokens. `PopupItem` gained custom icon widgets, keys, selected styling and long-press; account rows show only the account's own icon/emoji, use accent colour + w600 for the selected row (no check/pencil), and long-press to edit. Header glyph now comes from the selected ledger's saved `iconType`/`iconValue`, so header and picker cannot disagree. Shared menu tokens changed to 232dp width, 8dp gap, 20dp row padding and 16dp icon gap (re-synced). `SPACING_REPORT.md` gained a "Popup consistency" section; History's specialised scrollable filter menu is documented as an intentional exception.
- Brought in from elsewhere: none. Concurrent web/docs work was left unstaged.
- Gates: flutter analyze clean (No issues found); focused account/popup tests 25/25 pass (`account_picker_menu`, `account_edit`, `all_accounts`, `home_refinement`, `account_mode_icon`) plus Home/receipt/QA subsets; full suite not rerun (10 known stale History/BS failures remain); debug build pass; installed dev: yes (phone reconnected, `adb install -r` Success); installed production: not needed.
- Next: Consider migrating the specialised History filter menu to the shared panel in a History-scoped task.

## 2026-11-26 - Install release build of the account picker refinement
- Commit: docs only (see git log); app code is `acc8981`
- Done: Built `flutter build apk --release` (82.1MB) and reinstalled `build\app\outputs\flutter-apk\app-release.apk` with `adb install -r`; no source changes, so both apps now run the shared popup account picker from the main checkout.
- Brought in from elsewhere: none.
- Gates: release build pass; installed production: yes (Success); installed dev: yes (from the previous task); checks not rerun (no code change).
- Next: None.

## 2026-11-26 - Home + Accounts + Avatar refinement (six sections)
- Commit: 7b11651, 702796b, 70902a8, 12fd837, 9d822dc, 6bc32c2 (one per section)
- Done: Home header lowered to 32+44+24+48+8=156, fixed 48dp title row on every tab, balance 16dp under the title, 4dp amount and 8dp month-to-date spend comparison with one wording constant; no Overspent. Account picker shares the 3-dots popup (8dp card padding, 35% scrim, edge-aligned), glyphs are neutral with new person/briefcase defaults and 30 icon pages. Add/Edit gained three icon pages, three searchable emoji pages, animated dots and a 64dp preview. Account & avatar is a bottom sheet with four styles, 8 code-drawn characters, emoji search, photo via the existing image_picker and six ring swatches; the Home header avatar renders from those fields. Backup schema bumped to v2 with all profile/account-icon fields, old backups default to Initial/coral, LAN/cloud payloads carry the same data. `SPACING_REPORT.md` and PARITY rows updated.
- Brought in from elsewhere: none. Untracked design-pack files and the concurrent `web` commit `18fc90d` were left untouched; no files were staged from them.
- Gates: `flutter analyze` clean; focused Home/account/popup/emoji/avatar/backup tests all pass (61/61); full suite not rerun (4 pre-existing stale `history_redesign_test` assertions remain). Debug build pass; release build pass (82.3MB); installed dev: yes (`adb install -r` Success); installed production: yes (`adb install -r` Success).
- Next: Port the PWA icon/avatar pickers and header comparison (PARITY rows marked web pending); History filter menu could migrate to `AppPopupPanel` in a History-scoped task.

## 2026-11-26 - History search bar icon overflow fix
- Commit: 195e5c7
- Done: The History search field's sort and clear IconButtons had `BoxConstraints()` with zero padding, so their 20dp glyphs sat against the field edge at narrow widths. Both now keep 44x44 tap targets; the suffix row has a 44dp minimum height and the field keeps an 8dp right inset. Added `test/history_search_test.dart` (360dp and 424dp) asserting both glyphs stay inside the field and both controls are >=44dp.
- Brought in from elsewhere: none.
- Gates: `flutter analyze` clean; `history_search_test` 2/2 pass; the 4 pre-existing stale `history_redesign_test` assertions are unchanged; debug build pass; release build pass (82.3MB); installed dev: yes (`adb install -r` Success); installed production: yes (first attempt was canceled by the user, then reinstalled successfully on request).
- Next: None.

## 2026-11-26 - History magnifier aligned with the date pill icon
- Commit: 7a859a0
- Done: The search decorator ignores `contentPadding.left` when a prefix icon exists, so the magnifier sat at 20dp while the "This month" calendar icon centred at 41dp. The prefix now uses 12dp horizontal padding (no minWidth), putting both icon centres at 41dp. Extended `history_search_test.dart` with the centre-alignment assertion at 360dp and 424dp.
- Brought in from elsewhere: none.
- Gates: `flutter analyze` clean; `history_search_test` 2/2 pass; 4 pre-existing stale `history_redesign_test` assertions unchanged; debug build pass; release build pass (82.3MB); installed dev: yes (Success); installed production: yes (Success).
- Next: None.

## 2026-11-26 - Bundle nested webapp folders for the phone-hosted web UI
- Commit: 7851302
- Done: Packaging/asset-path fix for "Link to PC". `pubspec.yaml` now declares every nested folder (`webapp/`, `webapp/css/`, `webapp/js/`, `webapp/js/pages/`, `webapp/assets/`, `webapp/vendor/`) because Flutter does not recurse into subdirectories; previously only the root-level plain-JS files (and vendor) were baked into the APK, so every JS/CSS request fell through the SPA fallback to `index.html`. `lib/sync/phone_host_io.dart` now loads `webapp/<name>` instead of the stale compiled-bundle prefix `assets/webapp/<name>` in both `asset()` and `_tryAsset()`, with a `_webappAssetKey()` normaliser that strips a leading `/`. The active port-8765 host (`lan_server.dart`) already used `webapp/<name>` and needs only the new pubspec entries. Old `assets/webapp/` Flutter-web bundle left on disk for history only; no copy into it. `design/PARITY.md` and `PROJECT_CONTEXT.md` updated to say the phone host serves `webapp/` directly. No pairing/session/server logic touched.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack.zip` / `dhadda-design-pack/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean; focused `lan_server` / `use_on_computer` / `lan_security` / `log_privacy` tests 27/27 pass; debug build pass; release build pass (82.6MB). Verified release `flutter_assets/webapp/` contains css/ (9), js/ (10), js/pages/ (4), assets/ (1), vendor/ (7) and that `assets/webapp/` is NOT bundled.
- Installed dev: yes (`adb install -r` Success); installed production: yes (`adb install -r` Success). Debug blue-icon overlay still committed (11 files) and not ignored.
- Next: Verify in the browser that the pairing screen renders with 8 code cells and the Network panel shows `webapp/css/*.css` and `webapp/js/*.js` as 200 with JS/CSS content types (not HTML).

## 2026-11-26 - Use-on-computer landing page and Wi-Fi address fix
- Commit: 810a76c
- Done: Three related fixes. (1) App: `LanHost._refreshNetwork()` now orders Wi-Fi interfaces before others (same rule as `LanServer._privateAddresses`), and `use_on_computer_screen.dart` refreshes the address every 5 s while hosting, so a host started on mobile data moves to Wi-Fi as soon as it appears instead of showing an unreachable `10.x` URL. (2) Web landing screen: `webapp/css/tokens.css` was missing the `--s1`..`--s7` spacing scale used by `pairing.css`, so all its margins/gaps silently collapsed to zero; the scale is now defined from `design/tokens.json`. Rebuilt the centred card (logo, title, status line, labelled code row, trust row, Connect, Wi-Fi footnote) with filled/focus cell states and a real favicon link. (3) `webapp/js/pairing.js` now derives `CODE_CELLS` from the phone's 6-digit `CODE_LENGTH`, so the web shows exactly six boxes instead of eight with two ignored. `design/PARITY.md` updated; no design tokens changed, no pairing/session/server protocol touched.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack.zip` / `dhadda-design-pack/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean; `node --check webapp/js/pairing.js` pass; focused `use_on_computer` / `lan_server` / `lan_security` tests 25/25 pass; debug build pass; release build pass (82.6MB); release flutter_assets verified to contain the new tokens/pairing files.
- Installed dev: yes (`adb install -r` Success); installed production: yes (`adb install -r` Success).
- Next: Open the address shown on the phone and confirm the new card with exactly six code cells, a real favicon, and that the URL switches to the Wi-Fi IP automatically when Wi-Fi comes up.

## 2026-11-26 - Dashboard-style landing and code dialog
- Commit: e165449
- Done: Reworked the phone-hosted "Use on computer" web flow into two screens inspired by a reference dashboard: a left-aligned landing hero (brand mark, "Your spending, on a bigger screen", plain-language description, a numbered three-step card, a full-width "Connect to my phone" CTA and a read-only footnote) and a pairing dialog (what access is granted, exactly six code cells, Trust toggle, Cancel/Connect). `webapp/js/pairing.js` now owns `showLanding()` / `showCode()` behind the existing `show()` API; no pairing/crypto/storage logic changed. `webapp/css/pairing.css` rewritten from tokens only. PARITY row updated; no design tokens changed.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack.zip` / `dhadda-design-pack/` left untouched and unstaged.
- Gates: `node --check webapp/js/pairing.js` pass; `flutter analyze --no-fatal-infos` clean; debug build pass; release build pass (82.6MB); release flutter_assets verified to contain the new landing/dialog CSS and JS.
- Installed dev: yes (`adb install -r` Success); installed production: yes (`adb install -r` Success). Phone host address shown as `http://192.168.1.64:8765` after Wi-Fi restart.
- Next: Confirm in the browser that the landing screen shows the numbered steps and CTA, and that the CTA opens the dialog with exactly six code cells and Cancel/Connect.

## 2026-11-26 - Web dashboard layout annotations
- Commit: 5feea77
- Done: Three browser-annotation fixes in the standalone PWA. (1) `webapp/css/pairing.css`: the landing page's `.brand` rule (with its 48px bottom margin) also matched the app-header brand, pushing the logo above the bar; scoped it to `.landing .brand` / `.brand-mark` / `.brand-name` so the header centres normally again. (2) `webapp/css/home.css`: the By category card lives in a narrow 4-column slot, so its rows now use compact 30px tiles, 8px gaps, 16px card padding, a truncating label (`min-width:0` + ellipsis) and a nowrap amount - numbers no longer float outside the card. (3) `webapp/css/home.css` + `webapp/js/pages/home.js`: the account popup sizes to its content (`width: max-content`, 140px min, 224px max) and drops the check mark; the active account is shown with accent colour + 600 weight, matching Android. PARITY account-picker row updated.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack.zip` / `dhadda-design-pack/` left untouched and unstaged.
- Gates: `node --check webapp/js/pages/home.js` pass; `flutter analyze --no-fatal-infos` clean; debug build pass; release build pass (82.6MB). Browser-verified on a local static server with injected data: header brand margin-bottom 0 and vertically centred, category rows fully inside the card, popup 140px wide with no `.acct-check` and the active row marked by class `on`.
- Installed dev: yes (`adb install -r` Success); installed production: yes (first attempt was canceled at the phone prompt with `INSTALL_FAILED_USER_RESTRICTED`; retried on user request and succeeded).
- Next: None.

## 2026-11-26 - Dhadda favicon for the hosted web UI
- Commit: ace6bff
- Done: `webapp/index.html` favicon now points at `assets/logo.png` (the branded Dhadda mark used by the landing page and app header) with `sizes="any"`, instead of the flat `icon-192.png` variant. The PWA manifest still uses `icon-192.png` / `icon-512.png` for installed-app icons.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack.zip` / `dhadda-design-pack/` left untouched and unstaged.
- Gates: debug build pass; release build pass (82.6MB).
- Installed dev: yes (`adb install -r` Success); installed production: yes (`adb install -r` Success).
- Next: Confirm the browser tab shows the Dhadda logo as its favicon after reloading the phone-hosted page.

## 2026-11-26 - Dashboard calendar, KPI, edit-mode, QR and web->phone sync
- Commit: ba77953
- Done: PWA dashboard now follows the phone's `calendarSystem` with an AD/BS toggle in the month picker (writes back via LAN sync); KPI values/captions align across all four columns; edit-mode cards no longer pop when dragged and a whole card is a drag handle; Reset is a pill beside Done (renamed from `btn g`, which collided with the home grid `.g`). Pairing dialog restyled to a device card + Pairing code / QR code tabs, with an editable computer name that is sent to the phone; QR rendering uses the bundled `vendor/qrcode-min.js` via `js/qr.js`. Web add/edit/delete now pushes `txn` rows with `setLocal` so edits reach the phone. Allow sheet now keys off `used` (set before PBKDF2) and is polled every 200 ms so it appears sooner.
- Brought in from elsewhere: none. Many unrelated files were modified concurrently by another session; none of them were staged. Untracked `dhadda-design-pack*` left untouched.
- Gates: `node --check` pass on all changed JS; focused `lan_server_test` + `use_on_computer_test` 10/10 pass. All web changes verified in the in-app browser against a local static server (screenshots captured). An earlier debug build failed on concurrent edits to `account_icon.dart` / `emoji_picker.dart`; once those were fixed by their owner, debug + release builds both passed (82.8 MB) and both APKs installed successfully.
- Next: Verify on the phone-hosted page (1) QR tab and device name, (2) web-added expense/income appearing on the phone, (3) faster Allow sheet.

## 2026-11-26 - Red default accent and pairing mock
- Commit: ba77953
- Done: `webapp/css/tokens.css` default accent changed from pink to the Dhadda icon red `#B8483C` with white `--on-accent`; `pairing.js` still overrides both at runtime from the phone's accent row, so the web follows the phone once paired. A pairing mock was drafted but the user rejected it, so it was removed; no mock remains in the tree. PARITY note updated.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack*` left untouched.
- Gates: mock reviewed in the in-app browser; accent override path verified in `pairing.js`.
- Installed dev/production: pending rebuild after the accent change.
- Next: Rebuild, install both, and confirm the red default accent (before pairing) and the phone accent (after pairing).

## 2026-11-26 - Avatar, popup and account-sheet follow-up
- Commit: 164ed69, c1baa67, d9481c7, 2ea5425, c1d1854 (plus a docs-only commit)
- Done: Five section commits. (0) Deleted the old hand-drawn `avatar_character.dart` and adopted the verbatim approved `character_avatar.dart` by decimal index (legacy `c1`..`c8` mapped on load) in the sheet, Settings tile and Home header. (1) `AppPopupPanel` / history menu now hug their content (min 160, max screen-32, 16dp row padding, 20dp icon, 12dp gap); ticks removed from account, history, currency, accent and SMS pickers; list pencil icons replaced with long-press edit. (2) 12 ring swatches in two rows of six with on-surface selection border; 80dp preview inside the chosen ring. (3) New `AvatarPhotoEditor` (240dp circular InteractiveViewer, 1-4x slider, hint, Change photo) exports a 512px PNG; original path + framing persist in prefs, Snapshot and LAN/cloud settings. (4) Four icon pages and four emoji pages, recents-first per type (max 10, persisted), 44dp emoji search over all 40. PARITY rows and PROJECT_CONTEXT updated with web-pending notes.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack*` left untouched; PARITY/webapp changes from a concurrent session were not staged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from 3 infos inherent to the verbatim canvas file; temporary 8-character preview captured at 64/80dp and visually checked, then removed; focused avatar/backup/account/menu tests pass; full `flutter test` 445 pass / 10 pre-existing stale History-tab failures (verified with a stashed baseline). Debug build pass + installed dev; release build pass (82.8MB) + installed production. The first release attempt failed on a stale generated `GeneratedPluginRegistrant.java` entry for the dev-only `integration_test` plugin; the ignored generated file was corrected locally and the rebuild passed — no tracked source was changed for it.
- Next: Phone-check both apps' avatar sheet photo tab and the 4x2 character grid; update the stale History tab tests on `design-refinement`.

## 2026-11-26 - Revert section 1 (popup/menu sizing) only
- Commit: 55251c8
- Done: Reverted commit `c1baa67` with `git revert --no-commit`, restoring the pre-section-1 popup/menu behaviour: fixed-width `AppPopupPanel`/history menu, 20dp row padding, 16dp icon gap, stretch/left-aligned labels, and the original account/history/currency/accent/SMS ticks and list pencils. Later work (sections 0, 2, 3, 4 and the concurrent web commits) was preserved: `git revert` auto-merged `account_switcher_sheet.dart`, which still has the 4-page recents ordering. PARITY's popup row restored to its pre-section-1 wording; generated tokens re-verified in sync.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack*` left untouched.
- Gates: `py -3 scripts/sync_tokens.py --check` pass; `flutter analyze --no-fatal-infos` clean apart from the 3 verbatim-canvas infos; focused account/menu/avatar/backup tests 23/23 pass. Debug build pass + installed dev; release build pass (82.9MB) + installed production (stale generated `integration_test` entry removed locally before the release build, as before).
- Next: Start a new session with the corrected section-1 prompt — shrink cards to the longest label while keeping text left-aligned.

## 2026-11-27 - Section 1: content-sized menus and tick-free selection
- Commit: 70efd52
- Done: `AppPopupPanel` and `HistoryMenuCard` now use ConstrainedBox(160, screen-32) > IntrinsicWidth > Column(stretch), with local 16dp row padding, 20dp icon, 12dp gap and 48dp rows; the fixed 232/200dp widths and `AppPopupMenu.width` are gone. Rows keep `Expanded(Text)`, one icon edge and one label edge; anchored popups stay 16dp from the right edge and 8dp below the header. Ticks removed from account/History/currency/accent/SMS selections; pencils replaced by long-press edit in account switcher, accounts, category rules and History category/event cards. Local geometry constants only: tokens.json/g.dart/css and AppSpacing untouched.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack*` left untouched; unrelated staged edits from a concurrent session (AppScreen/top-bar/PARITY and its tests) were not staged or changed by this task.
- Gates: `flutter analyze --no-fatal-infos` clean apart from the 3 verbatim-canvas infos; new `menu_card_geometry_test.dart` 9/9 pass (left edges, clamped width, no centred rows) and focused account/menu/rules tests 37/37 pass; full `flutter test` 453 pass / 11 pre-existing stale History-tab failures (10 known plus `home_refinement` collapsed-header tap, reproduced with the pre-task popup file). Debug build pass; release build pass (82.8MB) after a temporary no-op stub for the dev-only `integration_test` plugin in the ignored generated registrant path (stub removed). Four menu screenshots captured to `build/visual_checks/menu_*.png` and visually checked.
- Installed dev: no (`adb devices` lists no device); installed production: no (same reason).
- Next: When a device is attached, install both APKs and verify the four menus on the phone; web/PARITY update was intentionally skipped because this task's scope forbids files outside the listed widgets.

## 2026-11-27 - Fix over-scroll into blank space on the four main tabs
- Commit: ed64811
- Done: Added `lib/widgets/app_screen.dart` as the single scroll scaffold (pinned `CollapsingTopBar`, clamping physics, solid background, content-only extent, nav/FAB bottom clearance, optional bottom overlay). Refactored Home, Insights and Lent to sliver bodies and History to `AppScreen.nested`; removed the one-viewport `scrollSlack` from every tab and from `TopBarTokens`. Lent's empty state now uses `SliverFillRemaining(hasScrollBody: false)` instead of a 200dp fixed box; Insights' empty cards are content-sized. Shell still owns the one safe area and floating nav/FAB. Updated `UI_TABS_GUIDE.md`, `PARITY.md` (PWA row marked web pending) and the obsolete collapsed-header test; added `test/app_screen_test.dart`. No colours, tokens, data or logic changed.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack*` and the concurrent session's menu/test files were left untouched; only this task's hunks of `history_screen.dart` were staged (`git add -p`).
- Gates: `flutter analyze --no-fatal-infos` clean apart from the 3 verbatim-canvas infos; new/app-screen + focused Home/Insights/Lent/smoke tests pass; full `flutter test` 456 pass / 11 pre-existing stale History-tab + 1.3x day-header failures (unchanged by this task). Debug build pass; release build pass (82.8 MB).
- Installed dev: yes (`adb install -r app-debug.apk` Success after a device appeared); installed production: yes (`adb install -r app-release.apk` Success).
- Next: With a device attached, install both APKs and verify Home/History/Insights/Lent scroll extents, the pinned header and the centred Lent empty state; then re-check the stale History-tab tests.

## 2026-11-27 - One shared menu row, no selected pill or tick
- Commit: see git log (`menus: one shared row and no selected pill or tick`)
- Done: Added `PopupMenuRow` in `lib/widgets/popup_menu.dart` as the single row widget: ConstrainedBox(160, screen-32) cards still wrap IntrinsicWidth > stretch Column, each row is 16dp padding + reserved 20dp icon slot + 12dp gap + Expanded label on 48dp, selected = accent label at w600 with a neutral icon. `AppPopupPanel` and `HistoryMenuCard` now both use it; History's second `_Item` row and its accent@14% selected-row background are gone. Unselected weight stays w500 for popups / w400 for History via a row parameter; no tokens, tokens.g.dart, tokens.css or AppSpacing edits. `menu_card_geometry_test.dart` gained explicit 48dp row-height and no-selected-background assertions alongside the existing left-edge, clamped-width, no-tick and no-centred-row checks.
- Brought in from elsewhere: none. Concurrent avatar commits (`4d2fa46`, `d7f2534`) and their modified/untracked files, plus `dhadda-design-pack*`, `files/` and `lib/widgets/photo_menu_button.dart`, were left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from infos in the concurrent avatar/photo files; focused account/menu/history tests pass except 4 known stale `history_redesign_test.dart` assertions; full `flutter test` 458 pass / 10 pre-existing stale failures. Debug build pass; release build pass (82.9MB) after the usual local stub for the dev-only `integration_test` plugin in the ignored generated registrant (stub removed afterwards).
- Installed dev: yes (`adb install -r app-debug.apk` Success); installed production: yes (`adb install -r app-release.apk` Success).
- Next: Phone-check the Home 3-dots, account, History filter and sort menus in both apps; web already marks the active account with accent + 600 and no tick, so no PARITY change was needed within this menu-only scope.

## 2026-11-27 - Avatar sheet polish (four sections)
- Commit: `4d2fa46` name field; `d7f2534` 16 characters/paging; `362de40` photo menu + pinned footer; `242c311` emoji search removal (+ PARITY)
- Done: Copied the three provided Dart files verbatim into `lib/widgets/` and deleted the old 8-character painter. Name field is now `AvatarNameField` with a centred preview caption; characters are two 4x2 pages (64dp, 3dp padding, 2dp ring, 18/6dp animated dots) storing global indices 0–15 with new-profile default 5 and legacy `c1`..`c8` still mapped; Home/Settings previews render through `CharacterAvatar`. Photo tab has a 180dp ring preview, a right-aligned 40dp source menu (camera on demand with denial snackbar, gallery, remove restoring the persisted previous style), no "Change photo" button, and a pinned Cancel/Save footer under a scroll body capped at 92% screen height. Emoji search (state, keywords, tests) is gone from both editors; four paged grids remain. `Snapshot`/store carry `avatarPreviousStyle`; PARITY/PROJECT_CONTEXT updated. Web parity remains pending for the standalone PWA (presentation-only) as recorded in PARITY.md.
- Brought in from elsewhere: none. `files/` drafts were copied verbatim (hashes matched); `dhadda-design-pack/` and the concurrent menu commits/files were left untouched.
- Gates: `flutter analyze --no-fatal-infos` has no errors/warnings (14 infos, all in the verbatim supplied files in `files/` and their `lib/widgets/` copies); focused avatar/emoji/photo-layout tests pass; full `flutter test` 465 pass / 10 pre-existing stale failures (History-tab/1.3x day-header, unchanged by this task). Debug build pass, including the KGP warning from `flutter_timezone`. Temporary 16-character contact sheet rendered at 64/80/180dp: neck/V-collar is one connected shape, heads are centred and cap/brim and bucket brim are symmetric; no canvas image assets exist in the repo, so the check used the verbatim source paths. Preview deleted.
- Installed dev: yes (`adb install -r app-debug.apk` Success). Installed production: not needed (no native widget change).
- Next: Phone-check the photo menu/permission denial and both character pages in the dev app; if requested, port the avatar sheet to the standalone PWA.

## 2026-11-27 - History filter/sort menus share the home menu row
- Commit: see git log (`history: share the home menu row across filter and sort menus`)
- Done: `PopupMenuRow` gained `reserveIconSlot`: menus with any icon keep the 20dp + 12dp slot on every row, while icon-free menus (type, period without Custom Range, sort) start labels at the 16dp padding. `HistoryMenuCard` computes that from its items and uses the same 160..screen-32 card clamp as `AppPopupPanel` via a local `maxWidthOf`; anchor math is unchanged. All seven History menus (period, type, Category, Payment, Event, account filter, sort) now share one row: 48dp, 16dp pad, 20dp icon, 12dp gap, Expanded label, accent label + w600 selection with no pill or tick. `menu_card_geometry_test.dart` covers every menu for left edges, 48dp rows, clamped width, no selected background, no tick and no centred rows. Tokens/AppSpacing untouched.
- Brought in from elsewhere: none. The concurrent avatar hunks in `PROJECT_CONTEXT.md`/`docs/SESSION_LOG.md` and `test/avatar_preview_tmp_test.dart`, plus `dhadda-design-pack*` and `files/`, were left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from infos in concurrent avatar/photo files; `menu_card_geometry_test.dart` 13/13 pass; full `flutter test` 465 pass / 11 fail (10 pre-existing stale History-tab failures plus the concurrent untracked `avatar_preview_tmp_test.dart` load error). Debug build pass; release build pass (82.8MB) after the usual local stub for the dev-only `integration_test` entry in the ignored generated registrant (stub removed).
- Screenshots: all seven menus plus the home reference captured in `build/visual_checks/` and shown in `history_menus.html`; each is left-aligned, pill-free, tick-free and hugs its content.
- Installed dev: yes (`adb install -r app-debug.apk` Success); installed production: yes (`adb install -r app-release.apk` Success).
- Next: Phone-check each History menu in both apps against the home 3-dots menu; fix the 10 stale History-tab tests in a separate, explicitly scoped task.

## 2026-11-27 - Avatar sheet: unlabelled name pill and top-aligned photo menu
- Commit: see git log (`avatar: unlabelled name pill and top-aligned photo menu`)
- Done: Removed the "Your name" label from `AvatarNameField` and reduced its vertical padding 12→10dp (shorter pill, single text field); the 40dp three-dot menu now uses `Alignment.topRight` in both `AvatarPhotoEditor` and the empty-photo placeholder in `account_avatar_sheet.dart`, so its top edge lines up with the preview ring. Updated the avatar-sheet row in `design/PARITY.md` (standalone PWA remains web pending).
- Brought in from elsewhere: none. Concurrent insights-session files (`lib/insight_*`, `lib/screens/insights_screen.dart`, `lib/main.dart`, `lib/store.dart`, `pubspec.*`, related tests) and untracked `dhadda-design-pack/`, `files/` were left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from 13 known pre-existing infos; focused avatar tests 9/9 pass; full `flutter test` 465 pass / 10 pre-existing stale failures. Debug build pass; release build pass (83.7MB) after the usual temporary no-op stub for the dev-only `integration_test` plugin in the ignored generated registrant (stub removed). A stylised before/after preview (`build/visual_checks/avatar_preview.html`) was shown in the browser before building; in-app Flutter PNG capture hung in this environment and was abandoned.
- Installed dev: yes (`adb install -r app-debug.apk` Success); installed production: yes (`adb install -r app-release.apk` Success).
- Next: Phone-check the shorter name pill and the top-right photo menu in both apps; capture a real screenshot once the Flutter test rasterizer is available.


## 2026-11-27 - Insights tab revamp (filters, cards, hide amounts, export)
- Commit: see git log (`insights: pill filters, richer cards, masked share report (PNG/PDF)`)
- Done: Removed the period tab bar; the page now uses History's exact pill + floating menu widgets for Date (incl. Custom Range), Account, Type, Category and Payment, plus a Compare pill in the hero. One memoised pass (`computeInsightData`) feeds 11 default cards and 9 opt-in cards ordered/persisted like Edit Home. Money masking reuses `store.hideBalance` on the page, in the PNG and in the PDF. Share popup offers image / A4 multi-page PDF / remembered section choice; report widgets are dedicated light-theme Flutter widgets rasterised via RepaintBoundary (pixelRatio 3) and shared through share_plus. Category legend rows open History filtered through a new `HistoryDayRequest.openCategory`. `pdf` 3.13.1 added; no other new package.
- Brought in from elsewhere: none. Concurrent avatar edits (`lib/widgets/account_avatar_sheet.dart`, `avatar_name_field.dart`, `avatar_photo_editor.dart`), `dhadda-design-pack/` and `files/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from pre-existing infos; focused new/updated Insights tests pass; full `flutter test` 471 pass / 10 pre-existing stale History-tab failures (unchanged by this task). Debug build pass; installed dev: yes (`adb install -r` Success).
- Next: Phone-check each pill menu, the compare line, hide-amounts, the Customize editor and both exports; port the page to the standalone PWA in a separate web task (PARITY row marked web pending).

## 2026-11-27 - Avatar sheet: Gallery label and content-height card
- Commit: see git log (`avatar: Gallery label and content-height sheet`)
- Done: Photo source menu now reads "Gallery" instead of "Choose from gallery". The account sheet scroll body is `Flexible` instead of `Expanded`, so Initial/Character/Emoji cards hug their content with no dead space while the Photo tab still grows up to the 92% cap and Save stays pinned. Added a layout regression test for the gap and sheet growth; `design/PARITY.md` updated (standalone PWA stays web pending; no token changes).
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from 20 pre-existing infos; focused avatar tests pass; full `flutter test` 474 pass / 10 pre-existing stale failures. Debug build pass; installed dev: yes (`adb install -r` Success); installed production: not needed (no native widget change).
- Next: Phone-check the shorter sheet on Initial/Character/Emoji and the "Gallery" label in the dev app; port the sheet to the standalone PWA if requested.

## 2026-11-27 - Round tap highlight on the photo source menu
- Commit: see git log (`avatar: round the three-dot tap highlight`)
- Done: `PopupMenuButton` wraps a custom `child` in an `InkWell` whose default rectangular highlight drew a square around the round three-dot button. Set `borderRadius: BorderRadius.circular(20)` and `splashRadius: 20` so the pressed/hover ink follows the 40dp circle; added a regression assertion in the photo-menu layout test. `design/PARITY.md` avatar row updated (standalone PWA stays web pending; no token changes).
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` clean apart from 20 pre-existing infos; focused avatar layout/avatar tests pass. Debug build pass; installed dev: yes (`adb install -r` Success); release build pass (83.7MB); installed production: yes (`adb install -r` Success).
- Next: Phone-check the three-dot tap feedback in both apps; the "Photo options" tooltip is unchanged and still appears on long press.

## 2026-11-27 - Menu/popup/chip/tab audit and fix
- Commit: see git log (`menus: audit and fix popups, chips and tabs`)
- Done: Added `docs/menu-audit.md` (28 verified rows) and fixed every one: fade-only popup open, uniform w600 labels that reserve bold width, 16/20/12/48 shared rows, no selected pill/tick/pencil, full-opacity text, and consistent icon sets (no lone calendar icon, type/payment/category/account "All" rows get glyphs). Migrated the photo menu, event/currency/rule/payment/SMS/suggestion dialogs to `showPopupChoice` + `PopupMenuRow`; chips/segments/ChoiceTile lost their filled selected state and text animations. Added `test/menu_audit_geometry_test.dart` (36 pass, light + dark) and `test/menu_screenshots_test.dart` (36 PNGs). PARITY got a web-pending row; no tokens/CSS/AppSpacing changed.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched; no concurrent files staged.
- Gates: `flutter analyze --no-fatal-infos` has no errors (pre-existing infos only); focused menu suites 36/36 + 36/36 pass; full `flutter test` 474 pass / 10 pre-existing stale failures (unchanged). Debug build pass; release build pass.
- Installed dev: yes (`adb install -r app-debug.apk` Success); installed production: yes (`adb install -r app-release.apk` Success).
- Next: Phone-check each menu in both apps against the light/dark PNGs in `build/visual_checks/menus/`.

## 2026-11-27 - Add/Income/Details refinement pass
- Commit: see git log (`forms: safe areas, centred amount, paged categories, merchant and receipt polish`)
- Done: Top inset on form/details headers and bottom inset on the Save bar (including keyboard); "Payment Method" / "Received In" labels and a white soft-shadow selected pill only in light mode. Amount cards are shorter and centre a hanging-currency-symbol row in the expense/income colour; details reuse it without +/- signs. Categories are 4x2 pages of eight with dots, long-press edit with drag-to-reorder, 22dp red remove badges and Done/Back exit. Added optional trimmed merchant on expenses (Drift v7 nullable column + JSON/sync payload) plus an offline merchant-usage store (`expense_merchants_v1`) with recency pills and prefix-first suggestions with bold matches. Receipt empty state uses two Payment-style Gallery/Camera tiles (system photo picker + cached camera permission); attached state has 84dp cached off-main-thread thumbnails, red remove badges and a left-anchored ⋯ menu with replace-by-index. PARITY rows updated (standalone PWA web pending); no token/palette/font/icon changes.
- Brought in from elsewhere: none. A half-written concurrent `lib/screens/insights_screen.dart` was temporarily set aside for the builds and restored byte-for-byte; it is NOT staged/committed. Untracked `dhadda-design-pack/` and `files/` untouched.
- Gates: `flutter analyze --no-fatal-infos` no errors (pre-existing infos only, after removing one pre-existing invalid `const` in `test/menu_audit_geometry_test.dart`); focused `add_refinement_test.dart` 9/9 pass; full `flutter test` 555 pass / 10 pre-existing stale failures (unchanged). Debug build pass; release build pass (83.4MB).
- Installed dev: yes (`adb install -r app-debug.apk` Success); installed production: yes (`adb install -r app-release.apk` Success).
- Next: Phone-check both apps (light and dark) for safe areas, category drag/delete, merchant suggestions and receipt flows; resume/fix the other session's Insights file before the next full build.

## 2026-11-27 - Insights visual refinement (quiet Apple-level look)
- Commit: see git log (`insights: quiet visuals, pinned filters, Per day and neutral report`)
- Done: Rebuilt Insights around a pinned pill row and one 20dp spacing rhythm. Hero is a neutral Display total with a 26dp Compare chip, semantic delta, one concrete sparkle line and Income / Net / Per day (no Saved %). Cash flow and Monthly rhythm share muted 14dp rounded bars with guides and tap tooltips; Where it went uses a thin calm donut with top-category centre and five ranked rows; Spending trend is a cumulative neutral line with optional current-month forecast, hidden below five spend days; Category movers only render with Compare; Money on loan hides until a loan exists; Largest expenses use 36dp neutral tiles, two-line notes and See all into History (same filters, highest first). Removed the standalone Highlights and Month-end forecast cards; How you pay stays opt-in. Report widgets follow the same neutral/borderless design. PARITY Insights row marked web pending (Android-only by request).
- Brought in from elsewhere: none. The previous concurrent session's committed form work was left untouched; untracked `dhadda-design-pack/` and `files/` untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (23 pre-existing infos only); focused Insights + BS suites pass; full `flutter test` 557 pass / 10 pre-existing stale failures (unchanged). Debug build pass.
- Installed dev: no (`adb devices` empty; `adb install -r app-debug.apk` -> no devices/emulators found). Installed production: no (no native widget change and no device).
- Next: Connect the phone and install `build\app\outputs\flutter-apk\app-debug.apk`, then phone-check light/dark at 360 and 412dp, the pinned filters, Compare-only cards, hide-amounts and both exports.

## 2026-11-28 - Insights: close the remaining spec gaps
- Commit: see git log (`insights: mask mini stats, true 24dp gap, motion and report polish`)
- Done: Head already had the quiet Insights rebuild; a full spec audit found and fixed the remaining gaps. Income / Net / Per day now follow hide-amounts (`_miniStat` previously ignored `hidden`). The visual gap under the pinned pills is a true 24dp (16dp spacer + the 8dp the pinned-header sliver reserves), and all in-card 8dp gaps moved to the 12dp scale. Number cross-fades honour reduce-motion; the "Highest spend" caption hides when it cannot fit; custom ranges spanning months use monthly buckets. The report's Biggest-day amount is neutral, its loan-ageing card carries real data instead of placeholder copy, and empty no-spend cards are skipped. Added tests for hidden mini stats, 24dp geometry, reduced motion and bucket granularity.
- Brought in from elsewhere: none. Concurrent edits in `AGENTS.md`, `PROJECT_CONTEXT.md`, `design/PARITY.md`, `docs/menu-audit.md`, the Add/form/menu files and untracked `files/`, `dhadda-design-pack/`, `android/app/src/main/java/` were left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (27 pre-existing infos only; plain `flutter analyze` reports the same infos); focused Insights + BS suites 26/26 pass. Debug build pass after retrying a concurrent `mergeDebugAssets` collision.
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success; two adb transports to the same phone required an explicit serial); installed production: not needed (no widget/native change).
- Next: Phone-check hide-amounts on all three hero stats, the pill gap, and the exported report in both themes.

## 2026-11-28 - Revert the segmented-control pass
- Commit: see git log (`revert: restore the pre-segmented-control UI`)
- Done: User reported the UI broken and asked for the whole fix to be reverted. Reverted commits `13fceb1` and `d2a8565` with `git revert --no-commit` (one commit for this task): `SegmentedTabs`/`PillSegments` and Add's `lightPill` back to their pre-fix state, AGENTS.md/PARITY/menu-audit/PROJECT_CONTEXT notes undone, audit doc and two added test files removed. Concurrent Insights commit `04e4b72` was not touched.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` untouched.
- Gates: `flutter analyze --no-fatal-infos` exit 0; full `flutter test` 561 pass / 10 pre-existing stale failures (unchanged).
- Installed dev: yes (`adb install -r app-debug.apk` Success after debug rebuild); installed production: yes (`adb install -r app-release.apk` Success after release rebuild, 83.5MB).
- Next: Phone-check that the cards/UI are back to their pre-fix state in both apps.

## 2026-11-28 - History event cards, three-dot menu and chip glow audit
- Commit: see git log (`history: rebuild event cards, add three-dot menu, fix chip glow`)
- Done: Rebuilt the History event card on one 16dp grid (36dp tile column, 12dp gaps, 60dp rows, amount 16dp from card edge aligned with the header three-dot icon, no dividers/rails/chevron, 8dp tail); used in Entries and Events views, Home keeps its original group. Added a shared-popup three-dot menu (Edit/Share/Delete, red Delete) plus long-press, plain-text share helper and "Delete event?" dialog; deleting still untags and keeps entries. Chips are painted once at full opacity with a flat accent tint (active w600 accent, inactive w400 text); removed the only real light-mode label shadow behind `SegmentedTabs.lightPill`. Findings in `docs/glow-audit.md`; PARITY row marked web pending.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched.
- Gates: `flutter analyze --no-fatal-infos` has no warnings/errors (26 pre-existing infos); focused card/menu/chip suites pass (8/8 new card tests, 10/10 screenshots); full `flutter test` 571 pass / 10 pre-existing stale failures (unchanged). Debug build pass; release build pass (83.6MB).
- Installed dev: yes (`adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r app-debug.apk` Success after phone reconnected).
- Installed production: yes (`adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r app-release.apk` Success, 83.6MB).
- Next: Phone-check light/dark event cards, menu, dialog and chips against `build/visual_checks/history_events/`.

## 2026-11-28 - Add form pass: merchant, receipt, categories, amount and one sheet system
- Commit: see git log (`forms: one receipt heading, committing merchant and shared add sheets`)
- Done: ReceiptField now owns a single "Receipt optional" heading with the ⋯ button on the right of attached thumbnails; the duplicate Add-screen heading is gone. Merchant row is a 56dp FormRow (16/20/12) with icon centred on the input line, 30dp recents and 44dp suggestions with 1px dividers; Add/suggestion/Done reuse an existing name case-insensitively via `ExpenseStore.ensureMerchant` and save usage on Save. Category pages use four weight-1 columns with 72dp tiles and per-tile −7dp red badges; Add left-aligns the amount while Details keeps centred digits. New reusable `FormSheet` (Add account, New category, New event) and `PickerSheet` (Account/Event) replace Add's centred dialogs and Event dropdown; Save bar hides while any sheet is open and new categories/events are auto-selected. History's New category/New event add dialogs use the same FormSheet. Added form/sheet metrics to `design/tokens.json` (regenerated tokens, no icon/colour changes); PARITY rows updated, standalone PWA stays web pending.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos); focused add/sheet/account suites pass (8/8 new `add_pass_test.dart` gates); full `flutter test` 579 pass / 10 pre-existing stale failures (unchanged). Debug build pass; release build pass (83.7MB). `python scripts/sync_tokens.py --check` clean.
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success; phone reconnected after the first attempt found no device).
- Installed production: yes (`adb -s 4750a3bc install -r app-release.apk` Success, 83.7MB).
- Next: Phone-check receipt states, merchant commit/save, category badges, left-aligned amount and the new sheets in both apps.

## 2026-11-28 - Add form pass 3: per-type categories, drag reorder and plain amount
- Commit: see git log (`forms: per-type categories, one-gesture drag and plain amount`)
- Done: `Category.type` (expense|income) is persisted in JSON and a new SQLite v8 column; fresh installs get the eight income seeds (Salary…Bonus star…Other, existing glyph/colour tokens), old categories decode as expense and older installs gain income seeds on first Income visit. Add's tab swaps and resets the category set, new categories belong to the current type, and order is saved per type (`moveCategoryTo(type:)`). Edit mode uses the same 72dp weight-1 tile; a single long press starts the overlay drag (1.07 scale, shadow), animated slots and a saved nearest-slot drop, with page swiping off and the exact "Drag to reorder" hint. Merchant pills/suggestions now start at the 16dp card content edge; add rows use a plus icon only (no "+" in labels). FormSheet validates live trimmed names against existing case-insensitive names for categories/events/accounts; events are created, selected and listed oldest→newest. Amount is a plain non-wrapping Text (40→24sp, grouping, 12-digit cap, 6dp symbol gap) fed by an offscreen keyboard field with no spacer/clip/overlay. SMS auto-categorisation ignores income names. PARITY updated; standalone PWA stays web pending; no icons/colours changed.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched and unstaged.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos); focused add/sheet/account/sync/sms suites pass (14 new gates in `add_pass_test.dart`); full `flutter test` 585 pass / 10 pre-existing stale failures (unchanged). `python scripts/sync_tokens.py --check` clean; `dart run build_runner build` regenerated `app_db.g.dart`.
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success; phone reconnected after the first attempt found no device).
- Installed production: yes (`adb -s 4750a3bc install -r app-release.apk` Success, 83.7MB).
- Next: Phone-check Income categories, long-press drag on both tabs, merchant alignment, plus labels, event creation and long amounts in both apps.

## 2026-11-28 - Two Add-screen alignment fixes
- Commit: see git log (`forms: align Account/Event values and keep edit tiles full size`)
- Done: Account and Event rows now give their labels a shared 72dp slot so the value placeholders ("Personal" / "No event") start at the same x. In edit mode the tile's inner Stack uses `StackFit.expand`, so the card no longer shrinks to its intrinsic width when the delete badge appears; the badge moved inside the card (4dp inset), shrank to 24dp with a 12dp ✕. Added two gates: value-x alignment and tile-size/badge geometry. PARITY updated; web stays pending; no icon or colour changes.
- Brought in from elsewhere: none. Untracked `dhadda-design-pack/` and `files/` left untouched.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos); focused add suites pass (2 new gates); full `flutter test` 587 pass / 10 pre-existing stale failures; `sync_tokens.py --check` clean. Debug build pass; release build pass (83.7MB).
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success).
- Installed production: yes (`adb -s 4750a3bc install -r app-release.apk` Success, 83.7MB).
- Next: Phone-check the two alignments in both apps.

## 2026-11-28 - Ledger tab Part 1: shell, loans and events
- Commit: see git log (`ledger: rename Lent tab and add three-segment loans/events shell`)
- Done: Renamed the tab and page title to Ledger with a new open-book nav glyph; the header now has a round three-dots button before the existing avatar. Replaced the Lent/Borrowed toggle with Loans/Groups/Events segments. Loans shows summary rows (tap to filter by type), chips and one card of newest-first loans; Events is a plain list using the shared event create/edit/delete helpers. The + button follows the selected segment. Groups and the QR cards menu item are placeholders for Parts 2/3.
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched; the pre-existing uncommitted `popup_menu.dart` weight change was not staged.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos); `flutter build apk --debug` pass; full `flutter test` 586 pass / 11 failures (10 stale plus 1 from the unstaged `popup_menu.dart` weight change), no new failures.
- Installed dev: no (task says do not install unless the project guide requires it).
- Installed production: no.
- Next: Part 2 in a fresh session - Groups and split bills.

## 2026-11-29 - Root cause of the light-mode text glow
- Commit: see git log (`history: remove fake-bold glow from chips and menu labels`)
- Done: Verified on device with A/B builds that the glow was NOT a second Text, a shadow or alpha: the device has no real w600 Roboto face, so Flutter faked 600 by stroking the glyphs. w500 and w600 rendered pixel-identical; w400 produces an unstroked 3px stem instead of the 6px fake-bold stem. Set `HistoryFilterPill` / `AppChip` active labels and `PopupMenuRow` labels to w400 (selection stays opaque accent + border + flat tint), updated the stale weight assertions and `docs/glow-audit.md`. Verified in light mode on an emulator screenshot (`build/visual_checks/fixed_menu_light2.png`).
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched; other session's work untouched.
- Gates: focus suites 57/57 pass; debug build pass; release build pass (83.8MB).
- Installed dev: yes (`adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r app-debug.apk` Success). Installed production: yes (`adb -s ... install -r app-release.apk` Success).
- Next: Phone-check the light-mode chips and date menu; note that active labels are now w400 instead of w600 because w600 cannot render natively on this device.

## 2026-11-29 - Second root cause: doubled anchor pill
- Commit: see git log (`history: paint the open filter pill once`)
- Done: The remaining light-mode glow on the *open* chip was not the font: `showHistoryMenu` painted a bright copy of the pill above the 60% scrim while the dimmed original stayed painted underneath, so its glyph edges ghosted through the bright copy. `HistoryScreen._hideOpenAnchor` now takes the original out of paint (`Visibility(visible: false, maintainSize/Animation/State: true)`) while its menu is open; the bright overlay is the only painted copy, with the up chevron. Covers both the normal filter pills and the applied custom-range pill. Added a test that the open pill has an invisible Visibility ancestor.
- Brought in from elsewhere: none. Other session's Ledger work and untracked files untouched. Removed a stale `integration_test` line from the untracked generated `GeneratedPluginRegistrant.java` so release could compile; no tracked source changed for that.
- Gates: `flutter analyze --no-fatal-infos` clean; focused suites pass (9/9 card tests including the new one); debug build pass; release build pass (84.3MB).
- Installed dev: no (phone not connected when built; dev APK installed and verified on emulator instead). Installed production: yes (`adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r app-release.apk` Success; also installed and verified on emulator: `build/visual_checks/prod_no_ghost.png`).
- Next: Phone-check the open-chip label in light mode.

## 2026-11-29 - Ledger tab Part 3: QR cards and Show QR shortcut
- Commit: see git log (`qr cards: local data, v10 schema, cards screen and viewer`; `shortcuts: add Show QR for both apps`)
- Done: Added phone-local QR cards (v10 SQLite table plus prefs backend, `QrCard` model, backup export/import with old backups still readable). The cards screen shows a pinned card on a light plate, an "Other cards" list with pin buttons, a bottom Add button and long-press Edit/Delete; add/edit picks a gallery image into app-private storage, and the full-screen viewer raises brightness via a small native channel. Wired the Ledger three-dots "QR cards" item. Added a fourth static launcher shortcut "Show QR" (production + dev XML, Kotlin and Dart mapping) that opens the pinned card after the lock gate, or the empty cards screen.
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos); focused suites pass (QR, shortcut, navigation and QA tests); debug build pass. No install (task says do not install unless the project guide requires it).
- Next: Part 4 cleanup/docs; phone-check both QR screens and the new shortcut in the dev and production apps.

## 2026-11-29 - Ledger tab Part 4: cleanup and documentation
- Commit: see git log (`docs: document the Ledger tab, groups, QR cards and Show QR`)
- Done: Added a short "Ledger tab" section to `PROJECT_CONTEXT.md`: renamed tab/open-book icon, the Loans/Groups/Events segments, the context-aware + button table, the three-dots QR cards item (Budget omitted, no Budget screen), the groups/split-bill tables and rules, QR cards and the Show QR shortcut, the rule that group data never affects Home/History/Insights totals, and the Ledger design language. Corrected the stale shortcuts lines to include Show QR and to say the widget `lent` action opens the Ledger tab. No code or UI changed.
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched. A concurrent session modified `lib/widgets/history_event_card.dart` during this task; that file was not touched or staged.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos). `flutter test` 585 pass / 11 pre-existing stale UI failures (account picker, BS layout, category drilldown, event visuals, history collapse/redesign x4, one-handed x2) plus a did-not-complete cascade after the long migration-stress test. `flutter build apk --debug` FAILED: `history_event_card.dart:222` references `_EventGrid.menuRight`, removed by that concurrent uncommitted edit; no error traces to this task's docs-only change. No install (task says do not install unless the project guide requires it).
- Next: the other session must finish `history_event_card.dart` and re-run the debug build; then phone-check the three segments, loans/events, groups/split bills, both QR screens and the Show QR shortcut in dev and production apps.

## 2026-11-29 - History event card: one grid, inset entries, three-dot menu
- Commit: see git log (`history: rebuild event card grid, three-dot menu and tests`)
- Done: `HistoryEventCard` now uses local-only constants: 16dp card, 12/16/8 header padding, teal calendar tile, 17sp w700 title (-0.01em) over 13sp subtitle, and a 36dp round three-dot button with an `Event options` semantics label. Entries sit in a borderless 12dp inset panel (`surface2`, 8dp margins, 4dp vertical padding) with 56dp rows, 32dp category tiles and amounts aligned to the menu icon 16dp from the card edge. The menu keeps the shared popup row/order/Delete error colour, long-press opens it, tapping it never toggles expansion, Edit/Share/Delete reuse the existing flows, and deleting still untags (keeps) the entries. Added six focused tests (grid/geometry, typography, panel, semantics, menu rows, long-press, delete keeps entries); no other screens, tokens or shared widgets changed.
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos, no new warnings); focused event-card suite 15/15 pass; full `flutter test` 615 pass / 11 pre-existing stale UI failures (none in the event-card suite); debug build pass; release build pass (84.5MB). Light/dark expanded, collapsed, menu and delete screenshots regenerated in `build/visual_checks/history_events/`.
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success). Installed production: yes (`adb -s 4750a3bc install -r app-release.apk` Success).
- Next: web parity row remains untouched per this task's scope; phone-check the event card in both apps and decide whether to mark `design/PARITY.md` web pending separately.

## 2026-11-29 - History event header: three-dot dots on the amount grid
- Commit: see git log (`history: align three-dot dots with entry amounts`)
- Done: Header right padding is now 0dp (left 16dp, top/bottom 12dp unchanged); the 36dp round three-dot button is flush with the card edge, so the painted ~4dp dots centre at 18dp and their visual right edge lands 16dp in, exactly above the entry amounts. Button size, tile, title, inset panel and menu untouched. Added one focused test for the visual dot edge in expanded and collapsed cards and updated the old icon-box assertion to compare against the glyph edge.
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (26 pre-existing infos); focused card suite 16/16 pass; full `flutter test` 616 pass / 11 pre-existing stale UI failures (none in the event-card suite); debug build pass; release build pass (84.5MB). Light/dark expanded, collapsed and menu screenshots regenerated in `build/visual_checks/history_events/`.
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success). Installed production: yes (`adb -s 4750a3bc install -r app-release.apk` Success).
- Next: phone-check the dot/amount alignment in both apps; web parity still out of scope for this task.

## 2026-11-29 - Header avatar and three-dots consistency
- Commit: `d5c98ad`, `c8039a4`, `236164d` (plus docs log)
- Done: Audited Home/History/Insights/Ledger header actions. Added `AccountAvatarButton` in `profile_avatar.dart` (Home's 40dp ringed `ProfileAvatar.fromStore`, with the app's Settings semantics and tap target when given an `onTap`); Home, History, Ledger and Insights now all use it, so Insights' plain 34dp letter circle is gone. Ledger's bordered three-dots circle is replaced by `AppPopupMenu`'s plain default button (same look as Home, same QR-cards-only menu and shared content-hugging popup card).
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched. A concurrent session edited `lib/widgets/history_filter_bar.dart` and added `lib/widgets/app_filter_chip.dart` (plus matching edits in `insights_screen.dart`); those files/hunks were not staged or reverted. Only our own hunks of `insights_screen.dart` were staged with `git add -p`.
- Gates: `flutter analyze --no-fatal-infos` clean at the first commit (26 pre-existing infos); later runs and `flutter build apk --debug` fail only on the concurrent `HistoryFilterPill` / `anchorOverlay` / `AppFilterChip` edits and their callers — not on this task's files. No install (task Step 5 asked only for a debug build; build blocked).
- Next: after the other session finishes `history_filter_bar.dart`, rerun `flutter analyze` and `flutter build apk --debug`, then visually check light/dark avatars and dots on all four tabs; web parity / `DESIGN_STATUS.md` intentionally untouched per the task's "do exactly what is listed" scope.

## 2026-11-29 - Filter chips: one AppFilterChip, no glow hacks
- Commit: see git log (`chips: rebuild filter chips as one AppFilterChip`)
- Done: Deleted `AppChip`, `HistoryFilterPill`, Insights' `_compareChip`, the w400/glow patches, the hidden-anchor `Visibility` and the duplicate bright overlay chip. New `lib/widgets/app_filter_chip.dart` paints one opaque label Text (w600 active / w400 inactive), solid `Color.alphaBlend` accent-on-surface fill, 36dp height / 14dp padding / 18dp radius / 13sp label, no shadow, opacity or style animation; `showHistoryMenu` now uses a transparent barrier so the chip is painted once and never dims. All History/Insights/Lent chip call sites (and Add-loan's people chips) use it. Added structural tests and light goldens plus chip-row screenshots; updated only the stale chip geometry/weight assertions in existing tests.
- Brought in from elsewhere: none. Untracked `Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/` and `files/` left untouched.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (pre-existing infos only, no new warnings); focused chip/history/insights suites pass; full `flutter test` 624 pass / 11 pre-existing stale UI failures (unchanged); `flutter build apk --debug` pass; `flutter build apk --release` pass (84.5MB). Light/dark chip-row screenshots in `build/visual_checks/filter_chips/`; goldens in `test/goldens/`.
- Installed dev: yes (`adb -s 4750a3bc install -r app-debug.apk` Success). Installed production: yes (`adb -s 4750a3bc install -r app-release.apk` Success). On-device: dark (dev) and light (production) with "Expense" active and menu open — label crisp, no glow/doubling/fading; dev theme restored to Auto.
- Next: none in scope; web parity untouched as required by this task.

## 2026-11-29 - Repository cleanup: organise, archive, document
- Commit: `91db9db`, `ec750e8`, `23ed7b7`, plus the documentation commit on `cleanup/organize`
- Done: Phase 1 scan saved to `docs/SCAN_REPORT.md`; safety tag `backup-before-cleanup` at `1dfc6c4` and backup copy at `C:\Users\obino\Desktop\Dhadda_backup_20261129`; branch `cleanup/organize`. Professional `.gitignore`; ignored caches deleted; stale root docs, AI handoffs, shelved cloud/web-v2 experiments and design previews moved to `archive/` or `design/reference/` with path fixes; `package-lock.json` stub removed; `archive/`, `webapp/` and `design/reference/` READMEs added. Wrote the full documentation set listed in `docs/CHANGELOG.md`. Stash, second worktree and golden images untouched.
- Brought in from elsewhere: none.
- Gates: `flutter analyze --no-fatal-infos` 21 infos / 0 errors (baseline 28; reduction from excluding archived Dart snippets); `flutter build apk --debug` pass after every batch; PWA static server HTTP 200 for `index.html` and `css/tokens.css`. No install in this task.
- Installed dev: yes (`adb -s 4750a3bc install -r build\app\outputs\flutter-apk\app-debug.apk` Success; versionName 1.5.1 / versionCode 8). Installed production: no (no widget change; release not requested).
- Next: Phase 5 git consolidation and GitHub decisions; owner must check both installed apps and decide on the unmerged `lan-sync` / `topbar-oneui` branches.

## 2026-11-29 - History event card: panel tone and text weights
- Commit: see git log (`history: separate event entries panel and quiet text weights`)
- Done: Scope was colours and weights only. The 12dp entries panel now fills from the active `ColorScheme` instead of `surface2`: dark blends `surfaceContainerHighest` toward `surfaceVariant` (a >=0.03 relative-luminance step above the card); light blends 6% `surfaceVariant` into the white card (subtle, no grey block). No border, divider or shadow was added; radius, 8dp margins, layout, sizes, alignment and the three-dot menu are unchanged. Event title 17sp/600, entry title 14sp/400, amount 14sp/500; text stays opaque with no `Opacity` widgets. No token, CSS, `AppSpacing` or webapp edits.
- Brought in from elsewhere: none.
- Gates: focused `history_event_card_test.dart` 18/18 pass (new light/dark luminance, weight, opacity and no-divider/no-border assertions); screenshot suite regenerated expanded/collapsed light/dark PNGs in `build/visual_checks/history_events/` and visually checked (dark panel clearly separate, light quiet); `flutter analyze --no-fatal-infos` 21 infos / 0 errors (baseline, with `surfaceVariant` deprecation ignored where intentionally used); `flutter build apk --debug` pass. Full `flutter test`: 614 pass / 13 unrelated pre-existing failures (cloud-sync missing vector, lan-security timeout, stale UI assertions); no event-card failures.
- Installed dev: yes (`adb -s 4750a3bc install -r build\app\outputs\flutter-apk\app-debug.apk` Success). Installed production: yes (`adb -s 4750a3bc install -r build\app\outputs\flutter-apk\app-release.apk` Success, 84.5MB). Release build pass.
- Next: owner phone-check both themes; `design/PARITY.md` row marked web pending with the colour/weight-only reason.

## 2026-11-29 - Add expense: label-only merchant "Add" row
- Commit: see git log (`add: remove + icon from merchant Add row`)
- Done: Removed the leading `+` icon (and its 4dp gap) from the merchant "Add …" suggestion row in `lib/widgets/form/merchant_field.dart`. The accent label, 44dp row height, tap target/key, alignment and behaviour are unchanged; no token, colour or spacing changes. Updated `docs/PROJECT_CONTEXT.md`, `docs/DESIGN_SYSTEM.md`, `docs/CHANGELOG.md` and `design/PARITY.md` (the standalone PWA has no merchant row to mirror, so this row stays web pending).
- Brought in from elsewhere: `merchant_field.dart` also carried three unstaged string edits from another session (hint, tooltip and "Add …" label); only our icon-removal hunk was staged and their hunks were left untouched. Other pre-existing modified `lib/` files were left alone.
- Gates: `flutter pub get` ok; `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, no new warnings); `flutter build apk --debug` pass (only the pre-existing flutter_timezone KGP Gradle warning). No widget task. No webapp change, so no PWA serve check was needed.
- Installed dev: no — `adb devices` lists no connected device. When one is attached: `adb install -r build\app\outputs\flutter-apk\app-debug.apk`.
- Next: owner phone-check the Add expense merchant suggestion row; decide whether to mirror the label-only row in the standalone PWA.

## 2026-11-29 - Release install (merchant Add row)
- Commit: `d2d9661` (no new commit; install only)
- Done: Built a fresh release APK from the current checkout with `flutter build apk --release` (84.5MB) — the previous release APK was stale — and installed it on device `4750a3bc`: `adb -s 4750a3bc install -r build\app\outputs\flutter-apk\app-release.apk` → Success. `adb devices` listed two entries (physical serial plus the mDNS TLS endpoint), so the physical serial was used explicitly. No source changes.
- Gates: release build pass (only the pre-existing flutter_timezone KGP Gradle warning). The APK was built from the working tree, which also contains other sessions' uncommitted `lib/`, `test/` and `webapp/` edits; those are not part of commit `d2d9661`.
- Installed production: yes (red icon). Installed dev for this task: no.
- Next: owner phone-check the label-only "Add …" merchant row in the production app.

## 2026-11-29 - Minimal app copy
- Commits: 62144f3 (code + tests), 153931d (docs)
- Done: Trimmed user-facing copy across the Flutter app and standalone PWA. Sheet name fields are "Category name"/"Event name"/"Account name" with no examples; merchant placeholder is "Merchant" and its add row is "Add “text”"; note/QR/label/budget/amount/address placeholders lost "(optional)", "(e.g. …)" and other parenthetical hints; explanatory captions became short phrases; primary buttons are single verbs (Create, Save, Scan, Receive, Delete). The reorder helper is "Drag to reorder" (category edit mode; Edit Home/Insights shortened to the same words) and no new helper text was added. Web placeholders, pairing copy and save buttons were mirrored in `webapp/`. Updated five stale test assertions to the new copy. No icons, colours, spacing or layout changed.
- Brought in from elsewhere: none; working tree was clean at start (stash@{0} and the `topbar-oneui` worktree were left untouched).
- Gates: `flutter pub get` ok; `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, no errors/warnings); `flutter build apk --debug` pass (pre-existing flutter_timezone KGP warning only); focused tests pass (`sync_screen_paste_test.dart` 2/2; `add_pass_test.dart`, `add_refinement_test.dart`, `app_journey_test.dart`, `groups_ui_test.dart` 33/33); `node --check` on all five edited JS files pass; PWA serves from `webapp/` on :8099 (HTTP 200). No widget task.
- Installed dev: no — `adb devices` lists no connected device. When one is attached: `adb install -r build\app\outputs\flutter-apk\app-debug.apk`.
- Next: owner phone-check the shortened form/sheet copy in both themes and the standalone PWA; decide whether longer confirmation-dialog warnings should also be trimmed.

## 2026-11-29 - Category edit mode: cross-page drag and Edit category sheet (TEST)
- Commit: `4ed9843` — single isolated commit on current branch (`test: category edit and cross-page drag`). Revert with `git revert 4ed9843`; owner to keep or revert after phone test.
- Done: Categories are one flat ordered list per type, paged in eights. Long-press drag now pages on a 48dp edge hold of ~500ms with a soft accent gradient/chevron and live dots; a hold at the right edge of a full last page opens one temporary page and the drop appends the tile there; empty pages are cleared on exit. A global pointer-up route keeps drops reliable when the tile crosses pages; tile sizes stay 72dp. Tapping a tile body in edit mode opens the reused "Edit category" `FormSheet` with prefilled name, selected current icon (including income account glyphs), Icons|Emoji switch, 8 named 32dp palette-key swatches with a 2dp ring/3dp gap, live tinted preview, case-insensitive duplicate guard and Delete/Save footer. Save keeps the category id (past entries stay tagged); palette keys are stored in the settings blob so light and dark resolve their own shade while legacy hex colours are unchanged. Updated `docs/PROJECT_CONTEXT.md`, `docs/DESIGN_SYSTEM.md`, `docs/CHANGELOG.md` and `design/PARITY.md` (web pending: standalone PWA has no paged grid/edit sheet and palette keys are per-device).
- Brought in from elsewhere: none of this session's edits were staged. `docs/SESSION_LOG.md` carried another session's inserted release-install entry and `docs/form-audit.md` was untracked at start; both were left as-is, and this entry is appended unstaged so that session's hunk is not swept into the commit.
- Gates: `flutter pub get` ok; `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, 0 errors/warnings after this task's final edit); focused tests `category_edit_test.dart` 5/5, `add_pass_test.dart` + `add_refinement_test.dart` 25/25; `flutter build apk --debug` pass; `flutter build apk --release` passed before the final colour-guard edit. After that edit a concurrent session added untracked `lib/scroll_capture.dart` / `ScrollCaptureBridge.kt` and modified `lib/main.dart` / `MainActivity.kt`; those unfinished files break `compileFlutterBuildRelease` and `compileReleaseKotlin`, so a fresh release APK could not be built without touching their work. Full `flutter test` has 17 pre-existing/stale failures (cloud-sync vector, lan-security timeout, older copy/geometry assertions) and no failures in the new suite. No widget task; no webapp files changed.
- Installed dev: no. Installed production: yes, but from the earlier successful release build — it has all the feature work except the final "renaming does not recolour a legacy category" guard. `adb devices` listed the physical serial plus the mDNS TLS endpoint; install used `adb -s 4750a3bc install -r build\app\outputs\flutter-apk\app-release.apk` → Success. Do not re-run that install until the concurrent session's files compile.
- Next: owner phone-tests the installed release build; once the concurrent session's Dart/Kotlin files compile, rebuild `--release` and reinstall to pick up the colour guard. Then tell us to keep the test commit (`4ed9843`) or revert it.

## 2026-11-30 - Category edit drag refined (TEST)
- Commit: `5d44813` (`test: refine category edit drag`). Separate commit from `4ed9843`, so it can be reverted on its own with `git revert 5d44813`.
- Done: Removed the edge gradient/chevron entirely; the growing 18x8 target page dot and a light haptic are the only page cues. The dragged copy no longer shows a yellow underline: tile labels are wrapped in `SelectionContainer.disabled`, so long-press cannot select text; the overlay copy renders as a normal tile (same border/colour/content) at 1.06 scale with an 8dp shadow, clamped inside the screen. Replaced the per-tile gesture detectors with one long-press-then-drag `GestureDetector` above the pager, so a plain swipe still pages and only a long press followed by movement drags; pager scrolling is disabled only while a drag is active. State is the flat id list, dragged id, slot and finger position in root coordinates, with the per-frame offset read only by the overlay listener. Target slot is the nearest cell centre from remembered cell rects for the page currently shown; edge paging uses a 56dp zone, 400ms hold, one animated page per hold and a 600ms re-arm; a full last page gets one temporary page. Slot changes animate in ~200ms (`easeOutBack`) with a light haptic; drop animates the copy into its slot, then calls `moveCategoryTo` exactly once. Updated `docs/PROJECT_CONTEXT.md`, `docs/DESIGN_SYSTEM.md`, `docs/CHANGELOG.md` and `design/PARITY.md`. Icons and colours unchanged; no webapp files changed.
- Brought in from elsewhere: none of this session's edits were staged. `docs/SESSION_LOG.md` still carries another session's inserted release-install hunk and this session's earlier unstaged entry; the new entry is appended unstaged so those hunks are not swept into this commit.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (22 infos, 0 errors/warnings); focused tests `category_edit_test.dart` 10/10 and `add_pass_test.dart` + `add_refinement_test.dart` 25/25 (two stale `drag-*` key assertions updated to stable category keys); full `flutter test` 647 pass / 16 pre-existing stale failures, no new failures; `flutter build apk --debug` and `flutter build apk --release` both pass. No widget task.
- Installed dev: no. Installed production: yes, from this task's fresh release APK.
- Next: owner phone-tests drag within/across pages and back, plain swipes, badge/tap-to-edit, and confirms no glow/underline/clipping; then tells us to keep this test commit or revert it.

## 2026-11-30 - Edit category sheet: emoji, footer, centred tabs, underline
- Commits: `d8bcf72` (`fix: edit category emoji, footer and labels`) and `9757310` (`test: refresh form sheet goldens for edit footer`). Both isolated test commits, each revertible on its own.
- Done: Emoji choices in Edit category are now applied and persisted: the sheet opens on the category's current Icons/Emoji tab with its emoji selected, the preview shows it, Save stores an id->emoji key in the settings blob (`category_emoji_v1`) while keeping the icon code point as a fallback, and a new `CategoryIcon` widget renders it on the Add tiles, `CategoryTile`, category entries, rules entry, entry details and Insights. Edit sheets now use a single footer row with Delete on the left and Save on the right and no Cancel; creation sheets keep Cancel. The Icons/Emoji labels are centred in their segments via an opt-in `SegmentedTabs.centerLabels` flag (other segmented controls unchanged). Category labels set `TextDecoration.none` explicitly so the dragged copy no longer shows the double underline. Updated `docs/PROJECT_CONTEXT.md`, `docs/DESIGN_SYSTEM.md`, `docs/CHANGELOG.md` and `design/PARITY.md`. No icons, colours or tokens changed and no webapp files changed.
- Brought in from elsewhere: none of this session's edits were staged. `docs/SESSION_LOG.md` still carries another session's hunk plus this session's earlier entries, all left unstaged. A concurrent session is mid-refactor on event cards (`event_thread_card.dart`, deleted `history_event_card.dart` / `event_branch_group.dart`, modified `history_screen.dart` / `home_screen.dart` / `event_share.dart` and its tests); none of those files were touched here.
- Gates: focused tests `category_edit_test.dart` 12/12 (new emoji/footer/centring/underline assertions), `form_batch1_test.dart` (footer helper now skips Cancel for edit sheets), `add_pass_test.dart` + `add_refinement_test.dart` — 45/45 total pass; `flutter analyze --no-fatal-infos` exit 0 (22 pre-existing infos, no errors/warnings from this task); `flutter build apk --debug` and `--release` pass. The four edit-sheet PNG goldens were refreshed in `9757310`; full `flutter test` now 662 pass / 15 pre-existing stale failures (cloud sync, lan-security timeout, older copy/geometry assertions). A transient release-build failure caused by a concurrent session's plugin regeneration cleared after they finished.
- Installed dev: no. Installed production: yes, fresh release APK (84.6MB). `adb devices` listed only the mDNS TLS endpoint at install time, so the command was `adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r build\app\outputs\flutter-apk\app-release.apk` → Success. No uninstall or data clear.
- Next: owner phone-tests emoji selection in Edit category, the Delete/Save row, centred Icons/Emoji labels and the absence of the double underline; then tells us to keep or revert `d8bcf72` / `9757310`.

## 2026-11-30 - New category keeps the chosen emoji
- Commit: `806e679` (`fix: keep emoji when creating a category`). Isolated test commit, revertible on its own with `git revert 806e679`.
- Done: `_newCategory` in `lib/screens/add_screen.dart` and `_addCategoryDialog` in `lib/screens/history_screen.dart` now detect an emoji icon choice and call `store.setCategoryEmoji(id, value)` after `addCategory`, instead of letting the deterministic random icon stand. Non-emoji choices still update the icon code point; colour updates still apply in both paths. Added a focused test that creates a category with 🚀, pages to its tile, and checks the stored key and rendered emoji survive a reload. Updated `docs/CHANGELOG.md`. No colours, palette icons or tokens changed; no webapp files changed.
- Brought in from elsewhere: none of this session's edits were staged. `docs/SESSION_LOG.md` remains unstaged because it still carries another session's hunk; `docs/PROJECT_CONTEXT.md` and `test/failures/` were modified/created by others and left alone.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, no errors/warnings from this task); focused tests 46/46 pass (`category_edit_test.dart`, `add_pass_test.dart`, `add_refinement_test.dart`, `form_batch1_test.dart`); `flutter build apk --debug` and `--release` both pass.
- Installed dev: no. Installed production: yes, fresh release APK from this checkout.
- Next: owner phone-tests creating a category with an emoji from both Add and History, then tells us to keep or revert this commit.

## 2026-11-29 - Batch 1: one shared form sheet for events, categories, payments
- Done: Extended `FormSheet` (never a second sheet) with a shared filled field,
  footer (accent Cancel text + filled accent pill Create/Save, error-coloured
  Delete on edit), 6-column 48dp icon grid (12/page + dots), the app's 12
  colours in a 6x2 grid, a live 60dp preview tile and a shared Icons/Emoji
  segmented control. Edit/New event, New/Edit category and payment methods now
  use it; the legacy event/category/payment AlertDialogs are gone. Budget,
  validation, save and delete-confirmation behaviour is unchanged. Add/Edit
  account and Account & avatar share the new footer. Removed the earlier
  eight-key palette-key settings field: colours use the existing model fields.
  Added `test/form_batch1_test.dart` (9 tests) and light/dark screenshots +
  four goldens in `test/form_visuals_test.dart`. Updated `docs/form-audit.md`,
  `PROJECT_CONTEXT.md`, `DESIGN_SYSTEM.md`, `CHANGELOG.md` and `PARITY.md`
  (web pending: token/CSS changes forbidden by scope and the PWA has no
  equivalent sheets).
- Brought in from elsewhere: a concurrent session's uncommitted
  `lib/scroll_capture.dart`, `ScrollCaptureBridge.kt`,
  `MiuiLongScreenshotBridge.kt`, `lib/main.dart` and `MainActivity.kt` were
  left untouched and unstaged; `docs/SESSION_LOG.md` also carried that
  session's earlier release-install hunk, which is not part of this commit.
  The earlier palette-key work was committed as `4ed9843` and is superseded
  here because this batch forbids new data fields and requires 12 colours.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (24 infos, 0 errors/warnings);
  focused form suites pass (`form_batch1_test.dart` 9/9,
  `form_visuals_test.dart` 16/16, `add_pass_test.dart`, `category_edit_test.dart`,
  `accounts_screen_test.dart`, account/avatar suites); full `flutter test`
  641 pass / 16 pre-existing stale failures (cloud sync, lan-security timeout,
  old copy/tabs assertions) and no failures in any form suite;
  `flutter build apk --debug` pass; `flutter build apk --release` pass (84.6MB).
- Installed dev: yes (`adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r build\app\outputs\flutter-apk\app-debug.apk` → Success). Installed production: yes (`... app-release.apk` → Success). `adb devices` listed only the mDNS TLS endpoint, so the serial `4750a3bc` failed and the endpoint was used.
- Next: owner phone-checks all six forms in both themes; standalone PWA stays web pending until token/CSS changes are allowed.

## 2026-11-30 — Android scrolling screenshots

- Commit: `d1d3dec` (`android: support system scrolling screenshots (AOSP + HyperOS)`).
- Done: Flutter registers no Android scroll-capture target, so HyperOS's
  screenshot preview only produced a single page. Added a root `RepaintBoundary`
  and two bridges: an AOSP `ScrollCaptureCallback` (API 31+) that drives the
  largest visible vertical scrollable tile by tile and restores its offset, and
  an invisible native ScrollView proxy for HyperOS/MIUI that reports cached
  `canScrollVertically` state and forwards `scrollBy` to the same scrollable.
  No new dependencies, UI, tokens or data fields. Updated `PROJECT_CONTEXT.md`
  and `CHANGELOG.md`; added `test/scroll_capture_test.dart`.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (pre-existing infos only);
  focused `scroll_capture_test.dart` 1/1 pass; `flutter build apk --debug` pass;
  `flutter build apk --release` pass. On-device: owner verified the HyperOS
  "Scroll" preview is enabled, scrolls through distinct content and stops at
  the end of the list.
- Installed dev: yes (`adb install -r build\app\outputs\flutter-apk\app-debug.apk`).
  Installed production: yes (`adb install -r build\app\outputs\flutter-apk\app-release.apk`).
- Note: `docs/SESSION_LOG.md` also carries a concurrent session's uncommitted
  entry, so this log append was left unstaged to avoid staging that work.
- Next: owner phone-checks both apps; AOSP "Capture more" path is implemented
  but only the HyperOS path was verifiable on the connected Xiaomi device.

## 2026-11-30 — Event thread card on History and Home

- Commit: `b364c33` (`ui: share one event thread card between History and Home;
  restore PNG share`). Revertible on its own.
- Done: Added `lib/widgets/event_thread_card.dart` and replaced both the
  History event card and the Home Events card with it (same widget, two uses).
  Removed `history_event_card.dart` and `event_branch_group.dart`. The card
  keeps the plain `AppCard` surface; inside there are no inset panels, header
  bands, dividers, rails, chevrons or `Opacity` layers. Header is 64dp with a
  36dp tile in the event's saved icon/colour (calendar + accent fallback,
  solid 18%/25% tint); entry rows are 60dp with the category tile in the same
  column, a 12sp "Nov 14 · Category · Payment" subtitle and a right-aligned
  14/600 amount. A 2dp rounded thread is drawn only in the tile gaps (25%/35%
  tint), with no line below the last tile or when collapsed. History alone
  gets the three-dot Edit/Share/Delete menu and long-press; Home passes
  `showMenu: false`. Restored Canvas PNG share from `2afcd8f` (`shareEventReport`
  in `event_share.dart`) and removed the plain-text share helpers added by
  `2c62b75`. Added thread/menu/geometry/colour tests plus light+dark Home and
  share-image screenshots; updated only stale assertions in existing tests.
- Gates: focused event suites pass; full `flutter test` 658 pass / 19 failures,
  all pre-existing stale or unrelated (form goldens, old tabs/copy, cloud
  sync, lan-security timeout). `flutter analyze --no-fatal-infos` reports no
  errors or warnings from this task's files; two warnings remain in another
  session's untracked `test/_probe_test.dart`. No widget file changed, so no
  `check_widgets.dart` run. No token/`AppSpacing` change; PWA marked web
  pending in `design/PARITY.md`.
- Brought in from elsewhere: the working tree still contains another session's
  form/add/store/segmented edits and untracked `lib/theme/category_emoji.dart`
  and `test/_probe_test.dart`; none were staged. `docs/SESSION_LOG.md` also
  carries that session's uncommitted entries, so this append is left unstaged.
- Installed dev: yes (`adb -s adb-4750a3bc-ewPaNc._adb-tls-connect._tcp install -r build\app\outputs\flutter-apk\app-debug.apk` → Success). Installed production: yes (`... app-release.apk` → Success). `adb devices` listed only the mDNS TLS endpoint, so the serial was used explicitly.
- Next: owner phone-checks both themes on History and Home and verifies the
  shared image in the platform share sheet.

## 2026-11-30 — Post-cleanup test, version and CI triage

- Branch: `fix/post-cleanup-tests` (created after committing another session's
  uncommitted work in two separate commits: `cb89c8a` docs, `fa64550` golden
  failure PNGs). Nothing was pushed.
- Commits: `a584fe5` (move two tests into `archive/`), `03ad02d` (docs),
  `379b0a4` (version stamp), `39d8ca9` (archive stale embedded web bundle),
  `8ce6d4d` (test triage docs), plus a final docs commit for the CI finding.
- Done: `test/cloud_sync_test.dart` → `archive/legacy-sync/` and
  `test/lan_security_test.dart` → `archive/legacy-relay/`, beside the archived
  code they use; no live code imports them. `lib/version.dart` now matches
  `pubspec.yaml` (1.5.1 / `2026-11-30 (1.5.1+8)`). `assets/webapp/` was archived
  to `archive/embedded-web-bundle/` (45 files) after owner approval — it was
  never a declared asset and the phone host serves `webapp/` directly. Full
  `flutter test`: 649 pass / 13 fail (9 files); triage: 12 stale tests, one
  real narrow-width History overflow in `bs_layout_test.dart`. No goldens were
  refreshed and no tests were deleted. CI: `.github/workflows/build.yml` is the
  only workflow; the `web` job's `flutter test` step fails before Pages deploy,
  and the obsolete embedded-web check also fails; no workflow was edited.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, no
  errors/warnings); `flutter build apk --debug` pass; `flutter build web
  --release --no-tree-shake-icons --pwa-strategy none --base-href /Dhadda/` pass;
  `flutter pub get --enforce-lockfile` pass. A local `dart run build_runner
  build --delete-conflicting-outputs` regenerated `lib/data/app_db.g.dart` and
  removed `lib/theme/tokens.g.dart`; both were restored with `git restore` and
  the tree is clean.
- Installed dev: no (no install requested). No widget task; no UI/token change,
  so `design/PARITY.md` and `design/tokens.json` were untouched.
- Next: owner decides on the smallest CI fix and on updating/removing the 12
  stale tests and fixing the History day-header overflow; do not push until
  approved.

## 2026-11-30 — Install debug + release builds

- Commit: none (install only, from the current branch tip `a4d39b5`).
- Done: Built `flutter build apk --release` (84.6MB, signed with the local key
  material) and installed both APKs on `adb-4750a3bc-ewPaNc._adb-tls-connect._tcp`
  with `adb -s <serial> install -r ...app-debug.apk` and `...app-release.apk`
  → both Success. `dumpsys package` reports `versionName=1.5.1`, `versionCode=8`
  for both `com.dhadda.expense` and `com.dhadda.expense.dev`. No uninstall or
  data clear.
- Gates: release build pass (only the pre-existing flutter_timezone KGP
  warning and the expected icon tree-shake notice). No source changes.
- Next: owner phone-checks both installed builds; no push until approved.

## 2026-11-30 — Task 1: History day-header overflow (branch fix/post-cleanup-tests)
- Commit: this commit (Task 1)
- Done: Wrapped the History day-label `Text` in `Flexible` in
  `lib/screens/history_screen.dart` so its existing `maxLines: 1` /
  `overflow: ellipsis` applies when the row is tightly constrained. This fixes
  the ~100px `RenderFlex` overflow at 360dp / 1.3x text in BS mode reported by
  `test/bs_layout_test.dart`. No colours, spacing, typography or web assets
  changed; the test was not edited and now passes.
- Gates: `flutter test test/bs_layout_test.dart` 1/1 pass;
  `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, no
  errors/warnings); `flutter build apk --debug` pass. `adb devices` lists one
  device (`adb-4750a3bc-ewPaNc._adb-tls-connect._tcp`) but install was not
  requested for this task. No widget task (`check_widgets.dart` not applicable).
- Next: Task 2 (update 12 stale tests) and Task 3 (CI workflow), then full
  `flutter test`. Do not push until approved.

## 2026-11-30 — Task 2: stale tests vs current UI (branch fix/post-cleanup-tests)
- Commit: this commit (Task 2).
- Done: owner approved repurposing the 4 tests that asserted removed UI and
  deleting `test/category_drilldown_test.dart` (its screen is only reachable
  from dead History code). Updated 11 tests to current UI: w400 menu labels;
  "Local only" rules copy; shortened Use-on-computer and recovery copy;
  current-month entries so History's collapse geometry has a list; filter-pill
  menu interactions; Category-pill narrowing plus the event card's
  Edit/Share/Delete menu; History shows no `SegmentedTabs` in either
  one-handed mode and its pills never overlap the floating bar (real rect
  check). No app code or goldens changed and no dead code was removed.
  `docs/DEAD_CODE.md` records the unreachable items with evidence.
- Gates: `flutter test` 661 passed / 0 failed;
  `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos, no
  errors/warnings); `flutter build apk --debug` pass. No install requested.
- Next: Task 3 (CI). Do not push until approved.

## 2026-11-30 — Task 3: CI workflow (branch fix/post-cleanup-tests)
- Commit: this commit (Task 3 + `docs/DEAD_CODE.md`).
- Done: simulated CI in a clean `git archive` export of the branch at
  `C:\Users\obino\AppData\Local\Temp\opencode\Dhadda-ci-sim` (no worktree, not
  the working folder): `flutter pub get --enforce-lockfile`,
  `dart run build_runner build`, `flutter analyze --no-fatal-infos`,
  `flutter test` (661/0), `flutter build web --release --base-href /Dhadda/`
  — all passed after restoring tokens. `build_runner` deleted
  `lib/theme/tokens.g.dart` and rewrote `lib/data/app_db.g.dart` (line endings
  only, no textual diff), so `python scripts/sync_tokens.py` was added right
  after `build_runner` in both jobs. Edited only `.github/workflows/build.yml`:
  removed the `embedded-web` job and the `dart tool/build_embedded_web.dart`
  step in `apk`; `flutter test` stays blocking in `web`.
  `docs/DEAD_CODE.md` records all unreachable files/members with evidence;
  no dead code was deleted.
- Gates: `flutter analyze --no-fatal-infos` exit 0 (21 pre-existing infos),
  `flutter build apk --debug` pass, `flutter test` 661/0. No install requested.
- Next: report final counts, propose ff-only merge of
  `fix/post-cleanup-tests` into `master`; do NOT push until the owner approves.

## 2026-11-30 — Icon and emoji audit (docs only)
- Commit: `1dee312` (add `docs/icon-audit.md`). No source, UI, token or web
  asset was changed; the audit was read-only until the owner asked for the
  markdown file.
- Done: inventoried every Material icon, custom SVG, raster image, emoji
  literal and code-drawn glyph across `lib/`, `assets/icons/`, `webapp/` and
  Android widget layouts. Grouped by area (tabs, headers, Home, History,
  Insights, Lent, Add, Details, Settings, Other), with exact file:line,
  meaning, style, light/dark colour, size, and newer-designed vs older-generic
  judgement. Added summary lists of libraries/styles, colours, inconsistencies
  and defined-but-unused icons.
- Gates: docs-only — no `flutter analyze`, build, widget check or install.
  `git status --short` was clean before the audit and clean after the commit.
- Next: share the audit in pieces; no fixes were proposed and no code was
  touched.

## 2026-11-30 - Batch 1 form sheet unification
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency; commit: this entry's commit
- Done: Verified the earlier Batch 1 migration and closed the remaining gaps in
  the existing `FormSheet` (no second sheet widget): unified footer with accent
  w600 Cancel, secondary text actions beside it, filled pill Create/Save
  disabled until valid; shared field with trailing chevron for the Type picker;
  60dp/16dp live preview; 18%/28% blended icon selection; "Use default colour"
  label; Cancel added to Edit account and Account & avatar footers. Added
  footer/validation/preview tests and light/dark goldens and screenshots.
  Docs/form-audit.md, PROJECT_CONTEXT.md, DESIGN_SYSTEM.md, CHANGELOG.md and
  PARITY.md updated; no tokens.json, tokens.g.dart, tokens.css or AppSpacing
  edits.
- Brought in from elsewhere: none
- Gates: `flutter analyze --no-fatal-infos` pass (22 pre-existing infos, none
  added); `flutter test` 722 passed, 0 failed; debug and release builds pass.
- Next: install and eyeball the six screenshots in
  build/visual_checks/forms/; standalone PWA sheets remain web pending.

## 2026-12-01 - Batch 2 form migrations
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency;
  commit: this entry's commit
- Done: Migrated audit rows 7, 8, 17, 18, 19 and 20 to the existing `FormSheet`
  (no new sheet widget). Added optional subtitle/amount/switch/Date-Time/picker
  sections to `FormSheet` and a prefix-capable `FormSheetField`; kept the same
  fields, validation and save logic, currency prefix and keyboard type. Asked
  the owner about the top-up time field first; owner chose to keep using the
  existing epoch-millis timestamp (no model/schema/sync change). Added
  `form_batch2_test.dart` and `form_batch2_visuals_test.dart` with light/dark
  screenshots for all six forms and goldens for Lent more and New rule. Ticked
  the six audit rows and updated PROJECT_CONTEXT, DESIGN_SYSTEM, PARITY,
  CHANGELOG and form-audit. No token or `AppSpacing` edits.
- Brought in from elsewhere: none
- Gates: `flutter analyze --no-fatal-infos` pass (21 pre-existing infos, none
  added); all form suites pass; full `flutter test` 740 passed / 4 failed — the
  four failures reproduce at unmodified HEAD (`history_redesign_test.dart`
  date rollover) and are outside this scope. Debug and release builds pass.
- Next: fix the date-rollover History fixtures in a separate task; standalone
  PWA sheets remain web pending.

## 2026-12-03 - Phase 4b icon consistency (tiles and glyphs)
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency;
  commits 3e4de3b (tiles) and 92cd2aa (glyphs)
- Done: Applied the owner-approved Phase 4a table. Canonical tiles 32/r10,
  40/r12 and 64/r16 with 14% direct (small/medium) and 16% alpha-blend (large);
  routed picker-sheet, lent-summary, account-switcher, settings, event and
  insights tiles through AppIconTile; made both form previews large 64/r16;
  set the details-hero radius to 16 in design/tokens.json and re-synced
  tokens.g.dart/tokens.css; normalised circle-control visuals to 32/40 inside
  >=48dp hit areas; tokenised the remaining raw literals. All Accounts is
  layers_outlined at weight 400 (heavy special case and 2.5dp stroke removed);
  applied only the four approved collision fixes; listed the rest as
  "considered, not applied" in docs/icon-design-spec.md §13. Updated affected
  tests and the form light/dark goldens for the 64dp preview. No data/schema,
  stored-value, navigation, emoji-page or report-palette change.
- Brought in from elsewhere: none
- Gates: `flutter analyze --no-fatal-infos` pass (22 pre-existing infos, 0
  errors); full `flutter test` 747 passed; debug and release builds pass.
  Before/after screenshots in build/visual_checks/phase4b (before4b_* and
  after4b_*, light+dark, Home/History/Insights/Settings/Add/Details/event card/
  account switcher/account editor). Install: `adb devices` was empty (both the
  USB serial 4750a3bc and the wireless serial were unreachable), so the debug
  APK at `build\app\outputs\flutter-apk\app-debug.apk` is ready but not yet
  installed; run `adb install -r build\app\outputs\flutter-apk\app-debug.apk`
  once the phone is attached.
- Next: stop; Phase 5 colours was not requested. Standalone PWA tiles/glyphs
  remain web pending (out of scope); Android widgets untouched.


## 2026-12-03 — Merchant search and Top merchants insight

- Setup: this PC had no Flutter/Android SDK; installed Flutter 3.50.1, Android
  SDK 36 and Temurin JDK 17 under `C:\dev` (owner approved). Flutter 3.50.1
  wants AGP 9.1.1 (project has 9.1.0), so builds use
  `--android-skip-build-dependency-validation` until AGP is bumped.
- Done: History search also matches `Txn.merchant` (`history_screen.dart`,
  `webapp/app.js`). New `InsightCard.topMerchants` from
  `InsightData.byMerchant` (expenses only), on by default; newly introduced
  cards now join saved layouts with their default visibility. Report reuses
  the Top notes layout. PARITY rows updated (PWA has no Insights cards).
- Gates: `flutter analyze --no-fatal-infos` (no errors/warnings), `flutter
  test` (662 passed), `flutter build apk --debug` OK. Install over the phone's
  `.dev` app failed: signature mismatch (APK signed with this PC's new debug
  key); waiting on the owner before any uninstall.
- Follow-up: owner approved uninstalling the old `.dev` app; new build
  installed. It hung on the splash spinner: two overlapping Gradle builds had
  dropped `lib/arm64-v8a/libdartjni.so` from the APK, so plugin registration
  failed (`shared_preferences` channel error). `flutter clean` + a single
  rebuild fixed it; the app now opens to Home on the phone. Never run two
  builds at once.

## 2026-12-03 — UI revamp pass 1 (Home + shared pieces)

- Owner asked to revamp UI/UX with the apple-design, gemini-frontend-design
  and design-taste-frontend skills; chose "Home first", "refine current
  look", Android only (web pending). design-taste-frontend's gate/page plans
  target HTML marketing sites, so only its one-system rules were applied.
- Restore point: annotated tag `restore/pre-ui-revamp` on `b105c6b`, plus the
  last working APK at `C:\dev\restore\dhadda-dev-pre-ui-revamp.apk`.
- Done: `PressScale` spring press (cards, nav, Add); instant 6% row
  highlight replaces the invisible press; blurred translucent nav capsule
  with one sliding indicator (`nav.blur`, fill 0.72, scrim stop 0.95 in
  `tokens.json`, synced); top bar material replaces the hairline
  (`TopBarTokens.materialAlpha/materialBlur`, `dividerOf`/`hairlineWidth`
  removed); Home balance slides with the month and has a signed semantics
  label. Tests updated for the bar surface key and the "minus" label.
- Gates: analyze clean (no errors/warnings), `flutter test` 662 passed,
  debug APK built and installed (arm64 `libdartjni.so` present). Visual check
  on the phone pending: it was locked when installed.

## 2026-12-03 — Optimization pass (no feature or design change)

- Owner asked to optimize everywhere without trading any feature or design.
  Restore point: tag `restore/pre-optimization` (`091ec95`).
- Measured first with new on-demand benchmarks in `test_perf/` (10k
  synthetic entries). Root cause: every store notify rebuilds all four
  IndexedStack tabs plus MaterialApp.
- Fixes: History `_inDateWindow` recomputed `DateTime.now()` + the AD/BS
  period per entry -> one `_dateWindow()` predicate per pass;
  `computeInsightData` built two local DateTimes per entry -> per-day/month
  key cache (618 -> 70 ms); `AppTheme.build` (two `ColorScheme.fromSeed`
  per mode, 7.4 ms per notify) cached per (seed, brightness).
- Whole-app bench, before -> after (ms): store notify on Home 632 -> 73,
  open History 623 -> 86, History search keystroke 598 -> 41, open Insights
  658 -> 94. Before numbers re-run with the fixes stashed, nothing else
  running.
- Size: lossless PNG recompression (pixels verified identical with Pillow):
  `assets/icon/app_icon.png` 262 -> 78 KB, `app_icon_fg.png` 125 -> 64 KB,
  `webapp/assets/logo.png` 262 -> 78 KB, production launcher PNGs -14 KB.
  Release APK baseline 34.9 MB (arm64-only analysis build). Plugins
  (`flutter_zxing`, `jni`, camera util) ship x86_64 + armeabi-v7a libs too;
  `--split-per-abi` would drop them per download but changes the release
  process, so it is left for the owner.
- DB path checked: add/edit upsert one row; no change needed.
- Gates: analyze clean, `flutter test` 662 passed, debug APK built and
  installed, app launched on the phone with no errors in logcat.

## 2026-12-03 — Mock-up parts into the dev build: Insights, Ledger, tab bar

- Owner rejected the full revamp mock-up (`design/mockups/dhadda-revamp.html`,
  not committed) but picked parts: the Insights period control, the tab-bar
  slide animation and the Ledger page "as is". Also: audit Insights and
  remove or replace what is not useful.
- Insights: `SegmentedTabs` Month / 3 months / Year / FY pinned above the
  pills (`insights-period` key); the date pill became "Range" (Last month,
  Last 6 months, All time, Custom range) so no range was lost. Audit: removed
  the decorative `auto_awesome` sparkle; Monthly rhythm now hides for
  last6/year/fy/all, where Cash flow already draws the same monthly bars.
  Kept everything else (each card answers a distinct question).
- Ledger: tabs first; totals as two side-by-side cards (tap-to-filter kept,
  "To return" now "To pay back" per the mock-up); loan rows with reminder in
  the subtitle, repayment bar in the text column and "of total" under the
  amount; group rows show "you are owed / you owe". Split a bill, group
  summary, loan expansion and one-handed mode unchanged. Events keep their
  date range (no budget field exists, so no bar).
- Tab bar: pill slide 300ms `Cubic(0.77, 0, 0.175, 1)`, tab press 0.94.
- Tests updated for the period tabs (insights_redesign, bs_ui, one_handed).
  Gates: analyze clean, 662 tests passed, debug APK installed, Insights and
  Ledger checked on the phone.
- Follow-up: owner asked for Ledger totals to use income/expense colours
  (to receive = incoming, to pay back = outgoing) and for the three filter
  chips to sit symmetrically. "To receive" and lent loan amounts now use
  `income`; chips are equal-width `Expanded` cells. `AppFilterChip` gained
  `stretch` (label flexes with ellipsis only when the chip has a fixed share;
  chips in scrolling rows are unchanged) and centres its label row. A first
  attempt without `stretch` overflowed at 360 dp / 1.3x text in 14 tests;
  fixed. Gates: analyze clean, 662 passed, installed, checked on the phone.
- Follow-up: owner wants the Loans / Groups / Events tabs back in their old
  place, below the To receive / To pay back cards (and below the group
  totals and Split a bill card). Restored the original order and spacing;
  styling unchanged. Gates: analyze clean, 662 passed, installed, checked
  on the phone.
- Follow-up: spacing audit of Ledger. Gaps were 8 / 12 / 20 / 12 / 0 (the
  chips touched the list). Now 12dp between related items and 20dp between
  groups; lists and the empty card get the 20dp top gap (`_groupGap`).
  Horizontal edges were already consistent (hPad on every block).
- Owner asked for Events to be tappable like History with Edit / Share /
  Delete: the Events tab now renders `EventThreadCard` (showMenu, shared
  `showEditEventDialog` / `shareEventReport` / `confirmDeleteEvent`),
  collapsed by default, 12dp apart. The old Ledger-only event row and its
  long-press menu were removed. Gates: analyze clean, 662 passed,
  installed; Loans, Groups, Events, expand and the menu checked on the phone.
- Follow-up: owner reported selected segments were hard to see (light and
  dark), incl. Settings. Audit: SegmentedTabs with lightPill (white pill on
  white track) / darkPill (16% tint), plain SegmentedTabs and Settings'
  PillSegments (accent label only, no pill). Fix: one built-in selected pill
  (16% tone fill + 40% tone border, w600 tone label, muted others, centred
  labels); opt-in flags removed; PillSegments gets the same pill (Material
  above its track so Ink shows). Add's Expense/Income use their semantic
  colours in both themes. Kept the equal-weight rule (menu_audit test).
  Regenerated 4 form-sheet goldens; restored tracked test/failures images.
  Gates: analyze clean, 662 passed, installed; Insights, Ledger, Settings and
  Lend money checked on the phone (light).
- Groups redesign (owner: "broken and unprofessional", wants a split-app
  workflow). Found: Split a bill shown with no groups (unsaveable form), no
  Create group in the empty state, stray "·" summary line, unlabeled group /
  payer rows, invisible exact/percent fields, no "left" counter, detail page
  with only "A -> B" arrows, AlertDialog settle-up, no you-lent/borrowed per
  expense, payments never shown, stock FAB, and the detail page did not
  rebuild on store changes. No schema change.
- Done: SplitBillScreen ("Add expense") = Description, amount, labelled
  Group / Paid by, Split Equally/Exact/Percent with per-member check rows or
  filled रू/% fields and a live `split-summary` line. GroupDetailScreen =
  ListenableBuilder on the store, balance card + debt sentences, Add expense
  / Settle up buttons, merged Activity (expenses + payments), Members; new
  full-screen `_SettleUpScreen` with suggested transfers. Store:
  `deleteGroupSettlement`; groups.dart: `expenseEffectOnYou`. Ledger: Split a
  bill only with groups; empty state has Create group. Tests: 3 new UI tests
  + effect unit test; on-demand visual shots in
  `test_perf/groups_shots_test.dart`. Gates: analyze clean, 665 passed,
  installed (phone locked, visual check done via rendered shots).

## 2026-12-09 - Merge origin/master into feat/icon-consistency

- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency;
  merge of origin/master (e992e5d) into the Phase 4b icon branch.
- Done: Merged 13 master commits (icon revamp, perf pass, groups redesign,
  merchant search) under the Phase 4b tile/glyph layer. UI conflicts resolved
  by taking master's newer redesign and re-applying `AppIconTile`, `AppIcons`
  and `AppIcon` on top. Kept our Batch 2 `showFormSheet` dialogs in
  `lent_screen.dart` (master's file had reverted them to AlertDialogs). Adopted
  master's full-screen `_SettleUpScreen`; removed the obsolete Batch 2 sheet
  test because groups_ui_test covers the flow and `_SettleUpScreen._problem`
  enforces the same-person block. Docs ordered: SESSION_LOG oldest-first,
  CHANGELOG newest-first. Regenerated 6 form goldens from merged code.
- Brought in from elsewhere: all of origin/master.
- Gates: `flutter analyze --no-fatal-infos` (0 errors, 0 warnings, 22 infos),
  `flutter test` (750 passed).
- Next: release build and wireless install.

## 2026-12-09 - Phase 5 colours (feat/icon-consistency)
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency
- Done: Replaced raw `Colors.green/red/white/black` and hardcoded hexes in
  screens/widgets with existing roles — range dialog (#181E1C/#8A9390/#1A0D11/
  white@8%/black@60% -> card/textSecondary/onAccent/cardBorder/shadow), Sync
  link green -> income, Add delete badge #FFE5484D/white -> expense/onAccent,
  receipt and drag shadows -> shadow, web-access red -> expense, event-card
  glyph lerp -> textPrimary, and fixed white QR/scanner/report plates ->
  DesignTokens.lightSurface. No new role was needed; stored category/event/
  account colours were not migrated, remapped or read differently. Wrote the
  full light/dark contrast audit (`docs/colour-contrast-audit.md`): all 8
  palette glyph/tile pairs pass 3:1 in dark but fail (1.21-2.64) in light;
  12 stored swatches have failures in both themes; all text pairs pass 4.5:1.
  Proposed fixes listed, none applied. Updated DESIGN_SYSTEM, PARITY (web
  pending), PROJECT_CONTEXT, CHANGELOG.
- Brought in from elsewhere: none. Working tree was clean at start.
- Gates: `python scripts/sync_tokens.py --check` passes (no token edit);
  `flutter analyze --no-fatal-infos` 0 errors/0 warnings (22 pre-existing
  infos); `flutter test` 756 passed / 2 failed — both failures were the two
  event-card assertions that still expected the old white/black glyph lerp,
  updated to `textPrimary`, after which `event_thread_card_test.dart` 10/10
  passed. Before/after light+dark screenshots in `build/visual_checks/phase5`
  for range dialog, Sync, Add badge and event card; no goldens needed updating.
  `flutter build apk --debug --android-skip-build-dependency-validation` pass;
  `flutter build apk --release --android-skip-build-dependency-validation` pass
  (84.4MB); only the pre-existing `flutter_timezone` KGP warning.
- Installed dev: yes (`adb -s 192.168.1.140:5555 install -r app-debug.apk`
  Success; two adb transports to the same phone, explicit serial used).
  Installed production: yes (`adb -s 192.168.1.140:5555 install -r
  app-release.apk` Success). Exact command for the owner:
  `adb install -r build\app\outputs\flutter-apk\app-debug.apk`.
- Next: commit Phase 5, stop for owner approval before Phase 6.

## 2026-12-10 - Glyph contrast floor (separate commit)
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency
- Done: Owner approved Phase 5 (89eb72b) and rejected the fixed 60%/55% lerp.
  Added one pure helper `glyphColorOnTile(saved, tileBackground, brightness)`
  in `lib/theme/palette.dart`: returns the saved colour unchanged at >=3:1,
  else the smallest binary-searched lerp toward `textPrimary` that reaches 3.1;
  returns textPrimary if even that cannot reach 3.1. Added
  `AppIconTile.fillOf` so callers measure the actual painted fill. Wired it
  into CategoryTile, Add's category grid, Home's By-category slice tile,
  entry-details hero, FormIconGrid selected cell, FormPreviewTile (category/
  event/account), the event thread header and Insights' mover row. Tile fills,
  bars, charts, dots, swatches, avatars, borders, emoji and stored values are
  untouched.
- Brought in from elsewhere: none.
- Gates: `python scripts/sync_tokens.py --check` passes (no token edit);
  `flutter analyze --no-fatal-infos` 0 errors/0 warnings (22 pre-existing
  infos); `flutter test` 773 passed; 7 form goldens regenerated (glyph colour
  only: edit_event, edit_category, new_category, payment_method x light/dark
  except edit_category dark, which passes 3:1 and is unchanged) plus two
  event-card assertions updated; debug and release builds pass. Installed dev:
  yes (192.168.1.140:5555). Screenshots in `build/visual_checks/glyph_floor`
  (Home, Add, Edit category, Settings, event card, Insights, swatch strip;
  light+dark, before/after); per-colour table in
  `docs/colour-contrast-audit.md` §7.
- Next: stop for owner approval; Phase 6 (safe cleanup) not started.

## 2026-12-10 - Phase 6 safe cleanup
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency
- Done: Removed only audit-marked items re-verified with grep as zero
  references outside tests: `menuAddIcon` (only the menu audit test used it;
  test now uses `Icons.add`), `accountIconStrokeWidth()` (no lib/ caller; two
  test assertions removed), the unread `FormSheetValue.iconData` getter,
  History's dead categories/events views (`_categoriesBody`, `_categoryCard`,
  `_projectsBody`, `_eventCard`, `_view`, `_expandedTabEvents`/
  `_toggleTabEvent`, `_addProjectDialog`, `_addCategoryDialog`,
  `_customizeCategory`, `_confirmDeleteCategory`, unused `_pickDay`) plus
  `category_entries_screen.dart` (reachable only from `_categoryCard`) and
  three now-unused imports, three unreferenced logo assets and six unused
  AppIcons constants. No live glyph, colour, size or behaviour changed.
- Brought in from elsewhere: none. Working tree was clean at start.
- Gates: `python scripts/sync_tokens.py --check` passes (no token edit);
  `flutter analyze --no-fatal-infos` 0 errors/0 warnings (22 pre-existing
  infos); `flutter test` 773 passed; debug and release builds pass; installed
  dev: yes (192.168.1.140:5555). 40 regression screenshots (10 screens x
  light/dark x text 1.0/1.3 at 360dp) in `build/visual_checks/phase6`;
  backup round trip, old-backup restore, emoji categories/accounts and both
  avatar styles re-confirmed by their focused suites.
- Open: the desktop sidebar footer literal in `lib/main.dart` (audit line 589,
  now 578) is mojibake; raw bytes and candidate strings were reported and it
  waits for the owner's choice. No guess was committed.
- Next: owner approval; do not merge.

## 2026-12-10 - Final steps: footer text, mojibake scan, live-entry checks
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency
- Done: Owner chose "Dhadda <version> · offline". The wide-sidebar footer now
  interpolates `kAppVersion` (the same constant Settings About uses,
  `lib/version.dart`) with a real U+00B7 middle dot. Added
  `test/sidebar_footer_test.dart`: pumps `RootShell` at 1280dp in light and
  dark, asserts the footer text, and asserts every rune is printable ASCII or
  U+00B7; it also writes `build/visual_checks/sidebar_footer/wide_footer_
  {light,dark}.png`. Repo-wide mojibake scan of every tracked text file for the
  Gamma-box, acirc-euro, Atilde, Acirc and box-tee families: only
  `docs/icon-audit.md:41` and `docs/SESSION_LOG.md:144,151,214` (historical
  records); nothing in lib/, webapp/, android/ or test/ - all left unchanged.
  Added `test/live_entry_points_test.dart`: category create (Add > New),
  edit + delete (Add > long-press > tap tile > Delete removes it), event
  create (Add > Event row > New event) and event edit (History event card
  menu > Edit) are all still reachable after the Phase 6 removal.
- Brought in from elsewhere: none.
- Gates: `flutter analyze --no-fatal-infos` 0 errors / 0 warnings (22
  pre-existing infos); `flutter test` 782 passed; `flutter build apk --debug`
  and `--release` pass; installed dev: yes (192.168.1.140:5555).
- Next: pushed to origin/feat/icon-consistency at the owner's request; do not
  merge.

## 2026-12-10 - Icon consistency fixes A-E and keyboard A/B
- Location: C:\Users\obino\Desktop\Dhadda; branch feat/icon-consistency
  (base fcb7fc7, tip aa4b28f).
- Done (six commits): `60dbd3a` shared `resolveStoredIcon` across
  kIconChoices, kAccountIconChoices, kCategoryIconPages and legacy targets,
  used by Category/Project/Ledger, the sheet preview and the event card;
  single fallbacks `category_outlined` / `AppIcons.calendar`. `eb98b6a`
  emoji-aware `CategoryIcon` on Home slices, filter menus, details, rules and
  the report; AccountIcon on account filter rows; event sheet hides the
  Emoji tab; Emoji-tab preview keeps the current icon; screenshots under
  `build/visual_checks/icon_consistency`. `02cc621` neutral "No spending this
  time last month" row (hidden only with no current spend or on past months).
  `8fb6d8e` removed a wall-clock flake from the loan top-up test found by the
  gate. `2ee15d3` whole Amount card is an opaque tap target and re-shows the
  IME after a Back dismiss. `aa4b28f` bounded glyph-colour cache and one
  tile-luminance computation per call, with a cache-equality test.
- Gates per commit: `flutter analyze --no-fatal-infos` 0 errors / 0 warnings
  (22 pre-existing infos); full suite 893 (A), 899 (B), 903 (C), 904 (D), 905
  (E); debug and release APKs build; `sync_tokens.py --check` in sync; secret
  scan clean (no tracked keystore, key.properties, local.properties, .env or
  token/credential file).
- Keyboard A/B (release, same signing, temporary `.bench` package, cleared
  data, open Add expense then tap Amount, 5 runs each, 56 frames per run):
  branch mean 9.64% janky (median 8.93, p50 11-13ms, p90 15-21ms, p95 22-30ms,
  p99 28-61ms) vs master mean 10.71% (median 8.93, p50 12ms, p90 16-23ms, p95
  19-38ms, p99 30-48ms). Difference is within 10 points, so the lag is
  pre-existing, not from the icon work. Deferred, not scheduled:
  `resizeToAvoidBottomInset: false` with bottom scroll padding and
  ensure-visible for Merchant/Notes.
- Phone tap check after the D fix: 15/15 clean trials opened the keyboard both
  fresh and after a Back dismiss; the remaining 5 were interrupted by an
  incoming call and not counted. Debug and release builds installed with data
  preserved.
- Next: push to origin/feat/icon-consistency at the owner's request; do not
  merge.

## 2026-12-10 - CLAUDE.md
- Location: C:\Users\obino\Desktop\Dhadda; branch chore/claude-md (base 8eaa925).
- Done: added root `CLAUDE.md` that imports `@AGENTS.md`, plus short "Icon
  system" rules (render-time resolver, tokens source of truth, emoji-aware
  glyph path, no raw `Colors.*`/hex in screens) and "Working agreements".
  Every path it mentions was checked to exist; `sync_tokens.py --check` in sync.
- Gates: docs-only change; no Flutter build run.
- Next: owner review; not pushed, not merged.

## 2026-12-10 - App audit (consistency and optimisation)
- Location: C:\Users\obino\Desktop\Dhadda; branch chore/app-audit (base
  001ecb4 on chore/claude-md).
- Done: read-only audit of `lib/` and `webapp/`; report at
  `docs/audits/app-audit-2026-12.md` (4 high, 11 medium, 14 low, top 10
  summarised). Highest: web edit corrupts decimal amounts and drops merchant/
  accountId/time; LAN host re-serialises the whole dataset on every store
  change; History's Account pill also matches payment-method ids. No code
  changed.
- Gates: `flutter analyze --no-fatal-infos` 0 errors / 0 warnings / 22 infos;
  `flutter test` 898 passed / 7 failed (timeouts in `lan_server_test.dart` and
  `migration_test.dart`; migration passes alone, lan_server still times out 4x
  alone; no LAN code changed since 2026-11-26, see audit L14);
  `sync_tokens.py --check` in sync; `flutter build apk --debug` passes. Secret
  scan clean.
- Next: owner picks fixes from the report; not pushed, not merged.

## 2026-12-10 - Web edit fixes (audit H1, H2)
- Location: C:\Users\obino\Desktop\Dhadda; branch fix/web-edit-data (base
  c81c7d6 on chore/app-audit).
- Done: `webapp/js/drawer.js` edit now parses amounts with the phone rule
  (one dot, two decimals, 12 digits; `inputmode="decimal"`), so 12.5 no
  longer saves as 125. Edits copy the stored entry and replace only the shown
  fields, so merchant, accountId, ledgerId, projectId and unknown fields
  survive; the time of day is kept (exact when the day is unchanged). A
  changed Payment clears accountId so the phone derives it from mode. New
  entries get the current time instead of midnight.
- Tests: new `node test/web/drawer_edit.test.mjs` passes. Browser check on
  `python -m http.server 8099 --directory webapp` with a seeded entry: note
  edit kept 12.5, exact time, merchant and accountId; typed `4,5.759x` showed
  45.75, Cash cleared accountId, previous day kept 14:35:12.007. Test data
  removed after.
- Gates: `flutter analyze --no-fatal-infos` 0 errors / 0 warnings (22
  pre-existing infos); `flutter build apk --debug` passes. Full `flutter test`
  not re-run: no Dart change.
- Not done: no LAN round-trip test against a real phone.
- Next: owner review; not pushed, not merged.

## 2026-12-10 - Scroll smoothness, LAN broadcast cost, History Account filter
- Location: C:\Users\obino\Desktop\Dhadda; branch perf/scroll-smoothness
  (base 932ea51 on fix/web-edit-data).
- Measured first: new `integration_test/scroll_perf_test.dart` (profile mode,
  10k in-memory entries, flings + slow drag per tab, real FrameTimings) on a
  Redmi Note 13 at 120 Hz. Build time was fine; raster (GPU) was the limit.
  A/B in one install: two separate backdrop blurs 36-38 fps; grouped 46-53;
  grouped half sigma 48-54; no blur 79-92. Owner chose to keep the frosted
  look, so both blurs are now `BackdropFilter.grouped` under one
  `BackdropGroup` in RootShell (same pixels).
- Final vs baseline: Home 37->46 fps, History 36->51, Insights 38->52, Ledger
  59->58 (nav blur only). History build p90 12.4->2.3 ms, p99 26->17 ms.
- Other fixes: History rows read `ReceiptStore.entriesWithReceipts` (one disk
  scan, kept current by attach/removeOne/removeEntry/cleanOrphans/clearAll)
  instead of a disk check per row build; root `Consumer` -> `Selector` over
  the four theme settings; HyperOS long-screenshot state is sent only when
  its two flags change.
- Audit H3: LAN host skips all work with no live computer socket, coalesces
  bursts (150 ms), sends only rows whose encoded content changed (the web
  merges by revision, so results are identical), and keeps one adapter so
  settings revisions are stable.
- Audit H4: History's Account pill matches the ledger only. A payment-method
  id from `HistoryDayRequest.openAccount` now goes to a separate Payment
  filter shown on the Payment pill (existing behaviour kept; covered by
  `insights_cards_test.dart`). New `history_account_filter_test.dart` and
  `receipt_index_test.dart`.
- Build: profile builds now install as `com.dhadda.expense.bench` so
  benchmarks never touch .dev or production data. Bench app left installed
  on the phone.
- Gates: `flutter analyze --no-fatal-infos` 0 errors / 0 warnings (22
  pre-existing infos); `flutter test` 910 passed; debug and release APKs
  build; installed dev and production.
- Not done: still below 120 fps because of the kept blur; History day
  sections still build all rows of a day at once (p99 ~17 ms).
- Next: owner review; not pushed, not merged.

## 2026-12-10 - Scroll symmetry, renderer per device

- Branch `perf/scroll-smoothness` (on top of ab70749).
- Scroll probe (`test/scroll_consistency_test.dart`, now an assertion test):
  Home, History, Insights and Ledger matched in physics, collapse curve,
  snap and fling. Differences found: History's melting header left a ~30%
  strip that ignored taps; Insights alone pinned its pills; Insights used a
  smaller collapsed title.
- Owner chose "Pin like Insights" for History: History now uses `AppScreen`
  (one `CustomScrollView`), search + pills in a `PinnedHeaderSliver`, summary
  as a scrolling sliver, day groups in a lazy `SliverList`. Insights' title
  override removed. `history_collapse_test.dart` rewritten for the pinned
  layout.
- Renderer A/B on the Redmi Note 13, blur kept (fps Home/History/Insights/
  Ledger): Impeller Vulkan 46/52/51/56, Impeller GLES 46/52/49/58, Skia
  91/109/107/91. Raster ~19-22 ms vs ~7 ms. Screenshots of all tabs differ
  only in sub-pixel text edges.
- Owner chose Skia on weak phones, Impeller on strong ones. Added
  `lib/renderer_policy.dart` + `RendererPolicy.kt`: measure real frames,
  save Skia when Impeller p75 raster > 12 ms, confirm or revert after one
  Skia session, crash-safe fallback. Verified on the phone: launch 1
  Impeller (p75 18.55 ms) saved Skia; launch 2 started on Skia and kept it.
- 60 Hz lock tried via `preferredDisplayModeId`: HyperOS ignored it (display
  stayed 120 Hz), so it was removed rather than shipped.
- Gates: `flutter analyze --no-fatal-infos` 0 errors / 0 warnings (22
  pre-existing infos); `flutter test` 915 passed.
- Not done: app-size cleanup (dead web files, DEAD_CODE.md items), further
  raster cuts. Not pushed, not merged.

## 2026-12-11 - App size cleanup

- Branch `perf/scroll-smoothness`. Owner asked to remove unused parts to cut
  size while keeping every feature.
- Measured (arm64 release APK): 35.44 MB -> 33.02 MB; Dart `libapp.so`
  12.10 -> 10.25 MB; bundled web UI 192 -> 166 KB (compressed).
- Receipts: `_decodePhoto` tries JPEG/PNG/WebP/GIF/BMP instead of
  `img.decodeImage` (drops TIFF/PSD/EXR/PVR/TGA/ICO/PNM decoders, ~0.3 MB).
  New test covers all five formats and junk input.
- Web: the never-loaded legacy app (`app.js`, `app.css`, `boot.js`, `demo*.js`,
  root `tokens.css`, `sync.js`, `icons.svg`, unregistered `sw.js`,
  `config.js`, `js/bs-date.test.html`) moved to `archive/webapp-legacy/`;
  `_headers`, README, DECISIONS, DEAD_CODE and PARITY updated.
- Release builds use `--split-debug-info=build/symbols` (~1.5 MB); CI uploads
  the symbols artifact; RELEASE, WORKFLOW and AGENTS commands updated.
- Not changed, on purpose: timezone data (smaller sets drop ids such as
  `Asia/Katmandu`, which would mistime loan reminders); dead Dart files
  (release tree-shaking already removes them: 0 bytes).
- Gates: analyze 0 errors / 0 warnings; tokens in sync; web drawer test
  passes; `flutter test` 915 passed, 1 failed: `form_batch2_test.dart`
  "Lent more" picks day 15, which is a future date before the 15th. It fails
  the same way without these changes (date-dependent, pre-existing).
- Installed dev and release. Not pushed, not merged.

## 2026-12-11 - Time-of-day test fix

- `test/form_batch2_test.dart` "Lent more" failed between midnight and noon:
  `pickTime` typed 3:45 but kept the dialog's current AM/PM, saving 03:45.
  (The earlier note blamed the date; the failing check was the hour.) The
  helper now taps PM. All 5 tests in the file pass at 00:30.

## 2026-12-11 - History search fold, day totals, event card

- Branch `perf/scroll-smoothness`. Owner approved an HTML preview first, then
  asked to build: search folds into the bar, day totals aligned, event card
  with total + date span and no clipped menu. Filter pills stay pinned.
- History: search row is now a scrolling `SliverToBoxAdapter` (offset
  100..156 slides it under the collapsed bar); `_searchOrExport` swaps the
  Export CSV button for a search icon from the same scroll offset; own snap
  for half-hidden states; icon tap scrolls to top and focuses search.
- Day header: `Flexible` + `Spacer` split the free space, which put totals
  mid-row; now `Expanded` label + right total on `listPaddingH`, hidden for
  event-only days.
- `EventThreadCard`: subtitle `appDayRange · N entries`, total on the right,
  three-dot removed; long-press opens the menu anchored to the header.
- `AppPopupMenu` uses `PopupMenuPlacement`: below the anchor, flips above
  near the nav capsule, clamped so it is never cut off (all anchored menus).
- Web PWA Events list: date span + total. PARITY rows updated.
- Gates: analyze 0 errors / 0 warnings; tokens in sync; `flutter test` all
  passed (916 + 4 new); debug arm64 APK built. Not pushed, not merged.

## 2026-12-11 - Header consistency, shared money bar, search keyboard

- Branch `perf/scroll-smoothness`. Owner approved a mock (plain icons) and set
  a standing rule: consistent and symmetrical everywhere (now in AGENTS.md and
  DESIGN_SYSTEM.md "Consistency").
- `TopBarAction` replaces five different header buttons (glyphs 18-26dp,
  gaps 0/4/8, one filled circle). Avatar now ends on the 20dp card edge (was
  28dp) and the trailing slot no longer scales to 0.88 on collapse.
- `StatStrip` is used by Home and History; unused `history.summary*` tokens
  removed. Negative Net reads "−रू".
- Search icon: keyboard did not return when the field still had focus (now
  `requestKeyboard`), and the field was remounted when its fade wrappers were
  swapped in at the first scrolled pixel.
- Gates: tokens in sync; `flutter test` all passed. Not pushed, not merged.

## 2026-12-11 - Receipt preview, delete badge, form colours

- Branch `perf/scroll-smoothness`. Owner chose mock option A (sideways strip).
- `AmountField` with a `valueColor` is coloured at zero; selected category
  tiles keep the category colour.
- `receipt_preview.dart` (`ReceiptHeading`, `ReceiptSources`, `ReceiptStrip`)
  replaces the copies in `ReceiptField` and Entry details; `RemoveBadge` is
  shared with category edit mode. Previews decode at 1000px (was 168px).
- Edit used to start loading stored receipts before the store had opened, which
  could leave a placeholder; the strip now waits for it.
- Gates: analyze (infos only, none new); tokens in sync; the affected test
  files passed (screenshot suites not run); debug arm64 APK built. No device
  attached, web amount colour not checked in a browser. Not pushed or merged.

## 2026-12-11 - Undo for every delete, receipt menu

- Branch `perf/scroll-smoothness`. Owner approved a mock and chose "every
  delete".
- Cause of the missing prompt: the shell's floating nav bar is drawn over the
  scaffold, covering the snackbar; being an action snackbar it never timed out.
- `AppSnackBar.undo` + `SnackBarInset`; helpers in `widgets/delete.dart`; new
  `restore*` store methods; `ReceiptStore.discard`; `deleteQrCard(keepImage:)`.
- Fixed on the way: `Txn.copyWith` dropped `merchant`, so deleting an account
  erased merchant names on its entries.
- Deleting an account from the switcher now closes the sheet first, so the
  prompt is visible.
- `AppSnackBar.show` replaces what is showing, so a message answering a tap
  never waits behind the Undo prompt (found by the accounts test).
- Gates: analyze (infos only, none new); full suite 939 passed with that one
  failure, fixed and the affected files re-run (104 passed); debug arm64 APK
  built. Not checked on the phone. Not pushed or merged.

## 2026-12-11 - Income icons, currency glyph, keyboard

- Branch `perf/scroll-smoothness`. Owner approved a mock and chose the trophy
  for Bonus.
- Gift seeded `glyph('card_giftcard')` (the key is `gift`) and Bonus seeded
  `Icons.star`, which no set holds. Both are mapped at render time.
- `categoryGlyph` draws Salary in the display currency; the edit sheet shows
  the same and keeps the stored code point when saved untouched.
- `dropKeyboard()` before the receipt viewer, gallery and camera.
- Gates: analyze (infos only, none new), token sync, full suite 945 passed,
  debug arm64 APK built. Not checked on the phone. Not pushed or merged.

## 2026-12-11 - Keyboard lag and one spacing rule

- Branch `perf/scroll-smoothness`. Owner reported uneven gaps and a laggy
  keyboard, and approved the restated plan.
- Cause: the undo change (f878ae6) read `viewInsets` in `RootShell.build`, so
  the shell and all four tabs rebuilt on every keyboard frame.
- Fix: `KeyboardBuilder`; tabs keep full height under the scaffold; padding
  reads moved off `MediaQuery`; nav capsule offstage once covered.
- Redmi Note 13, 120 Hz, profile bench, 500 entries, Impeller, 5 cycles
  (build avg / p90 ms, raster avg ms):
  History search 17.2/37.0, 16.1 -> 1.6/3.1, 15.3;
  Add amount 15.7/30.5, 5.0 -> 1.3/3.2, 4.6.
  History raster (blur) is unchanged on Impeller. With the fix on Skia,
  which this phone runs (no before figure): History search 1.0/1.9, 4.8;
  Add amount 1.2/2.8, 2.9; raster p90 7.6 and 3.6 against an 8.3 ms frame.
- Scroll bench afterwards (10k entries, Skia), fps Home/History/Insights/
  Ledger 102/106/106/91; the earlier Skia run on this branch was 91/109/107/91.
- Spacing: 16 between blocks, 24 above section titles, on the four tabs and
  the widget picker, groups, split bill, new group, QR cards and Use on
  computer.
- Installed the debug (.dev) and the arm64 release build over the existing
  apps (data kept).
- Gates: analyze (infos only, none new), token sync, full suite (two tests
  held the old gaps; updated and rerun), debug and release arm64
  APKs built. Not pushed or merged.

## 2026-12-11 — Groups: second group failed to save

- Every group stored "You" as `member_you`, and `group_members.id` is unique,
  so saving a second group failed on SQLite. The row is now stored as
  `member_you@<groupId>` and read back as `member_you`; no schema change.
- Gates: analyze (22 infos), `test/groups_test.dart` (12 passed), debug arm64
  APK built. No phone attached, so not installed. Not pushed or merged.
- Next: group page redesign (balances, expense details, categories, shares),
  waiting for the owner's approval of the mock.

## 2026-12-11 — Groups redesign

- Built the approved mock: tabbed group page, expense details, rename/delete
  group, text summary, date and category on expenses, split by shares, date and
  note on payments, Show my QR. Schema v11 adds three defaulted columns.
- Left out: multiple payers per expense, sync/invites, currency conversion,
  receipt scanning, recurring bills.
- `dart run build_runner build` also deletes `lib/theme/tokens.g.dart`;
  restore it with `git restore` after regenerating the database code.
- Gates: analyze (22 infos), token sync, full suite 958 passed and 1 failed
  (`qr_cards_test` expected schema 10; updated and rerun, 5 passed), debug
  arm64 APK built. Not installed, pushed or merged.
- Later: installed the debug (.dev) build on the phone over the existing app.

## 2026-12-11 — Create group redesign

- The owner saw no change: Create group and the group list had not been
  touched. Added group types (schema v12), past-name chips, open-after-create,
  and list rows with type icon and member names.
- Fixed: `groupIsSettled` counted a group with no expenses as settled, so new
  groups vanished from Active; the draft member ✕ had an empty handler.
- Gates: analyze (22 infos), token sync, full suite 961 passed, debug arm64
  APK built. Not installed, pushed or merged.
- Later: installed this build on the phone over the existing .dev app.

## 2026-12-11 — Editable group types

- The owner found four fixed types too few. Types now work like categories,
  and the group expense picks its category from the same grid.
- Moved the category grid out of `add_screen.dart` into `ChoiceGrid` /
  `CategoryGrid`; test keys and behaviour unchanged.
- No schema change: types are a setting plus a `groupKinds` backup field.
- Gates: analyze (no errors or warnings), token sync, full suite 964 passed,
  debug arm64 APK built. Not installed, pushed or merged.
- Later: install of this build was refused by the phone (HyperOS prompt, INSTALL_FAILED_USER_RESTRICTED); the earlier .dev build is still on it.
- Retry at 22:05: installed on the phone over the existing .dev app.

## 2026-12-12 — Review fixes for the 23 merged commits

- Fixed: double tap on Save recorded two payments or expenses (`_saving`
  guard in Settle up and Split bill); orphan-receipt cleanup ran before the
  store loaded (now waits for `loaded`, skips on `databaseProblem`, and
  `cleanOrphans({})` deletes no entry folders); deleting a category or event
  dropped `accountId` (now `copyWith`); `deleteLedger` did not bump revisions
  of moved entries and loans; Undo of a ledger delete replaced Personal's
  budgets (now removes only the keys the delete merged); Skia reverted to
  Impeller after a single launch that never reached Dart (now two in a row,
  `skia_unconfirmed` is an int, a legacy boolean counts as 1).
- The Kotlin change has no unit test; the debug build compiles it.
- Gates: analyze (no errors or warnings, 22 infos), token sync, full suite
  972 passed 0 failed, debug arm64 APK built. Not installed, not pushed.

## 2026-12-12 — Motion lab (mock, branch `mock/motion-lab`)

- Throwaway mock of the seven motion ideas with Old/New switches (default New),
  reachable from Settings in debug and profile builds only. Files: `lib/motion_lab.dart`,
  `lib/screens/motion_lab_screen.dart`, `lib/theme/page_transition.dart`, and the
  rolling, meter, spring-pill and saved-check widgets.
- Built as profile arm64 and installed as `com.dhadda.expense.bench` only. Not pushed,
  not merged, no CHANGELOG or PROJECT_CONTEXT change.
- On-phone frame measurement was not done: a phone call was on screen.

## 2026-12-12 — Motion foundation (branch `feat/motion-foundation`)

- Built the seven approved motion items from the mock as the only behaviour:
  page transition, spring pill (nav + every segmented control), rolling
  amounts (Home hero, StatStrip), meter fill-once, saved check on Add, Home
  entrance (once per process), haptics vocabulary. The Motion lab screen,
  `MotionLabScope` and all Old/New switches are gone; constants are in
  `design/tokens.json` `motion` (synced to `tokens.g.dart`).
- Review fixes from the mock: `RollingAmount` is a `MoneyText` at rest and
  rolls with the same one-line `RichText` pieces (the mock used `Text`, which
  scaled with the system font and drew lower); spring tolerance 0.5 px (the
  default kept scheduling frames for ~350 ms); tanh soft limit instead of the
  0.04 clamp at the end tabs; count == 1 centres without NaN; predictive back
  noted as a later idea in DESIGN_SYSTEM. Also fixed a lazy-initialiser bug
  that made a first change not roll.
- Reduce motion honoured everywhere (see DESIGN_SYSTEM).
- Gates: analyze (0 errors/warnings, 22 infos as before), token sync, full
  suite 989 passed, debug arm64 APK built.
- Install and measurement (done later, on `d440082`): debug arm64 installed over
  `.dev` (lastUpdateTime 2026-12-12 12:58:05); profile arm64 installed as
  `.bench` (12:59:50). Production `com.dhadda.expense` untouched
  (lastUpdateTime 2026-12-11 13:10:44). `.bench` stayed on Skia
  (`Pipeline=Skia (OpenGL)`, `dhadda_renderer.xml` renderer=skia, decided=true).
- Method: `dumpsys SurfaceFlinger --latency` on the SurfaceView (BLAST) layer,
  cleared before each tap, first burst only; jank = interval over 12.5 ms at
  120 Hz; settle = first to last presented frame of the burst. Tab hop = Home
  and History, 5 pairs (10 hops). Push = Settings > Edit Home, pop = back.
  Push run 1 captured no frames, so an extra pair stands in for it.

| Run | Tab hop settle / jank | Push settle / jank | Pop settle / jank |
|---|---|---|---|
| 1 | 276 ms 0.0% / 284 ms 3.0% | 342 ms 0.0% (extra) | 301 ms 2.9% (extra) |
| 2 | 284 ms 0.0% / 292 ms 6.1% | 351 ms 5.0% | 301 ms 5.9% |
| 3 | 284 ms 0.0% / 284 ms 0.0% | 351 ms 5.0% | 301 ms 2.9% |
| 4 | 284 ms 0.0% / 284 ms 3.0% | 351 ms 2.5% | 301 ms 2.9% |
| 5 | 284 ms 3.0% / 284 ms 0.0% | 351 ms 2.4% | 301 ms 2.9% |

- Tab hop: settles 276-292 ms (mock Skia ~695 ms), mean jank 1.5% over 10 hops.
  Push 342-351 ms (mock 351), mean jank 3.0%. Pop 301 ms (mock 303), mean jank
  3.5%. Each jank is one 16.7 ms frame in about 35, so 1 frame = 2.9%: push and
  pop miss the 2% target by one dropped frame a run, against the mock's 1.9%
  and 1.1%. Not investigated further.

## 2026-12-12 — Selection pills use the release glide

- Owner change: every selection pill moves like the release build's bottom nav
  (AnimatedAlign slide, 300 ms, `Cubic(0.77, 0, 0.175, 1)`, no overshoot), not
  on the spring. `SpringPillTrack` became `PillTrack`
  (`lib/widgets/pill_track.dart`); both the nav and `SegmentedTabs` use it, and
  SegmentedTabs now glides where the release version jumped. The spring code and
  tokens are gone; `motion.pillSlide` and `motion.pillCurve*` are the new tokens.
  The other six motion items are unchanged. Tests, docs updated; profile build
  and measurements skipped (the release glide is the production baseline).

## 2026-12-12 — Empty states and loading placeholder

- One `EmptyState` in three kinds (first use, no matches, done) with an
  optional title; new `LoadingGate`/`LoadingBlock` placeholder (200 ms delay,
  1.4 s pulse to 0.55, 150 ms content fade only if it showed; none under
  reduce motion) used by Home. The lock-check spinner in `main.dart` is now
  the plain screen background. Timings are `motion.load*` tokens.
- History and Insights got an `onAdd` callback wired to the shell's `_openAdd`.
  Ledger loans gets "Add loan" through the existing `_openLoanForm`.
  The "All settled" card lost its chevron (the card still opens Ledger).
- Gates: see the final commit message and report; profile build not run.

## 2026-12-12 — One placement for empty states

- Owner rule: section empties keep the compact card; whole-list empties (History,
  Ledger loans/groups/events, QR cards) use no card and centre in the space
  above the bottom edge. Added `EmptyStateFill` / `SliverEmptyStateFill`;
  Ledger's stretched card, History's own centring and QR cards' top placement
  now use them. Rule in DESIGN_SYSTEM "Empty and loading states".

## 2026-12-12 — Phase 1 speed fixes

- Lazy time zone init and post-frame reminder refresh; first frame builds only
  the open tab (others one per frame); page widgets cached so hops rebuild no
  hidden tab; only the active theme built at start (one `ColorScheme` per pair).
- History: `ExpenseStore.revision` (bumped in `notifyListeners`) keys a cache of
  the filtered list and day groups; one sliver item per row via the new shared
  `AppCardSegment`. Goldens `history_rows_{light,dark}` were captured from the
  old per-day list first and pass unchanged.
- Perf harness: semantics off, `--dart-define=PERF_DENSE=true` seed.
- Not touched: blur, renderer policy. Nothing was run on the phone; frame
  numbers are for the reviewer.

## 2026-12-12 - Phase 1: flat glass while scrolling, renderer policy v2

- Part A: `ScrollActivityScope` + `GlassSurface` (nav capsule and collapsing top
  bar). Flat 0.9 fill while a vertical list moves, blur back after 100 ms grace
  with a 150 ms fade; tokens `glass.plainAlpha`, `motion.glassRestore/Grace`.
  `collapsing_top_bar_test` now waits for the glass to return after `jumpTo`
  and finds the blur under the bar's `GlassSurface`. New `glass_scroll_test`.
- Part B: `RendererPolicy` v2 in Dart (histogram, gestures, refresh-period
  thresholds, SDK re-open, `planMigration`); Kotlin only stores the new keys
  (`policy_v`, `sdk`, `hist`, `gestures`) and reports them. Crash fallback
  untouched.
- Not measured on the phone: the frame effect of A and the real-world feed of B
  (frame timestamps vs `Timeline.now` has a fallback if the clocks differ).

## 2026-12-12 - Pinned glass strip and event menu at the finger

- Fix 1: `PinnedGlassStrip` (`lib/widgets/pinned_glass_strip.dart`) replaces the
  opaque `ColoredBox` of History (`history-filter-bar`) and Insights
  (`insights-pill-row`). Wraps its child in `GlassSurface` with blur 0 and
  alpha 1 until the scroll controller reaches the pin offset (History
  `collapseRange + search extent`, Insights `collapseRange`), then the bar's
  `materialBlur` / `materialAlpha` / `glassPlainAlpha`. Setstate only on the
  flip. Hard clip to avoid a seam. Test: `pinned_glass_strip_test`.
- Fix 2: `AppPopupMenuController.open({globalPosition})`, `PopupMenuPlacement
  .centerOnAnchor`; the event card uses `onLongPressStart` (a semantics long
  press reports `Offset.zero` and falls back to the header anchor). Top limit
  uses `View.viewPadding`. `history_event_card_test` now asserts the finger
  anchor (it asserted the header anchor before). Tests:
  `event_menu_position_test`, `popup_menu_placement_test`.
- QR cards (`qr_cards_screen.dart`): long press opens a centred dialog
  (`showPopupChoice`), not an anchored menu, so it has no such fault; not changed.
- Not tried on the phone: the flat alpha 0.9 for rows passing under the strip.

## 2026-12-12 - Insights strip correction after phone review

- Measured with rendered rects (`pinned_glass_strip_test`): Insights' header is
  `floating` + `pinned`, so it keeps sliding to the viewport top. It is fully
  pinned at offset `collapseRange + collapsedHeight` (156); the tuck distance is
  `collapsedHeight` (56dp), where the period tabs sit behind the bar.
- `PinnedGlassStrip.tuckedExtent`: pinned glass is a layer starting that far
  down; unpinned is an opaque layer. The child sits in the same Stack slot in
  both states. New `TuckFade` (+ `tuckFadeOpacity/Scale`, shared with History's
  search row) fades and shrinks the tabs over the tuck, ignores taps and
  excludes semantics at opacity 0; only that wrapper rebuilds per scroll pixel.
- Insights can settle with the tabs half tucked: the shared bar snap acts only
  below `collapseRange` (offset 100), and Insights has no snap of its own, so
  any offset 100..156 is a resting state. History snaps its search row;
  Insights was left as is, as asked.
- `glass.plainAlpha` 0.9 to 0.94 (tokens.json, synced).
- Follow-up: Insights now snaps too. `TuckSnap` (pinned_glass_strip.dart) is the
  one implementation, extracted from History's `_settleSearch` and used by both
  (0.5 threshold, `snapDuration`/`snapCurve`, jump under reduce motion,
  post-frame deferral, `isScrollingNotifier` guard). It acts only strictly
  between 100 and the end, clamps the end to `maxScrollExtent` (a short list
  uses its reachable end and, once there, does nothing, so it cannot loop).
  Tests: released at 110 -> 100, at 140 -> 156, short list, reduce motion.

### 2026-12-12: Phase 1 frame gate and phone checks

- Phone checks on `.dev`: History and Insights bars read as one surface at rest
  and moving, Insights settles with its tabs fully hidden, and the event
  long-press menu opens at the finger in the middle, near the bottom and at the
  right edge.
- Frame gate on `.bench`: History 0.2% (dense) and 1.8% (sparse) late frames,
  page push 1.2%, pop 1.1%, tab hops 1.5%; all pass.
- Cold start is not proven: 1,025 ms compiled (was 1,089), 1,713 ms as installed
  (was 1,479, noisy). Check it on a release build. Details in
  `docs/perf/phase1-gate.md`.
- Production untouched (lastUpdateTime 2026-12-11 13:10:44). Nothing pushed.

### 2026-12-12: Filter menu placement, Ocean accent, plain-bar preview

- Filter menu (`showHistoryMenu`) now uses `PopupMenuPlacement`, so a card wider
  than 160dp no longer runs past the right edge. Tests: `history_menu_placement_test.dart`.
- Default accent `kDefaultAccent` = `0xFF28638A` ("Ocean"), first in the picker;
  stored accents untouched. Settings accent row shows the wallpaper colour and
  "Wallpaper" while Match wallpaper is on. Web pending (PARITY row added).
- Preview only (own commit, revert alone): `--dart-define=PLAIN_TOP_BAR=true`
  makes the top bar and pinned strip solid. Not a feature.
- Swiped rows are clipped to the card's inner rounded edge (`AppCard`,
  `AppCardSegment`); pixel test `swiped_row_corners_test.dart` at dpr 2.75.
- New shared `SwipeToDelete` (56dp icon-only panel, 26dp / 2x claim, 0.62x
  follow, rubber band, flick rules; tokens in `swipe`). Self-contained instead of
  driving `flutter_slidable`, whose drag handling cannot be configured this way;
  nothing in `lib/` uses the package now (left in pubspec).
- Icon hop on long press, shared in `AppListRow` (the screens only pass
  `onLongPress`). The app had no tick on this press, so one `Haptics.tap()` fires
  at 500ms. Existing theme highlight (6% press) stays; the 7% accent tint draws
  over it, after the 100ms quiet start.
- Details hero amount: `AmountDigits` centred form no longer hangs the symbol
  with an invisible copy on the right; symbol and number are one centred unit at
  the same size (it is the only user of the centred form, confirmed by grep).
- Money symbol: `MoneyText` / `RollingAmount` draw it like the digits; `StatStrip`
  sizes all cells from the widest target amount. `history_rows_golden_test`
  goldens contain the History strip and differ (test font is as wide as tall, so
  the strip scales); NOT regenerated, needs the owner's go-ahead.

## 2026-12-13 - Decimals, money bar glide, amount box and calculator, solid bars

Branch `feat/motion-foundation`, one session, separate commits:

- **Decimals.** `formatAmountInput` kept dropping a trailing dot; now one typing
  rule (`AmountInputFormatter`) feeds the amount box, the sheet amount and Budget
  and the split amount fields (percent fields keep a plain number filter because a
  percentage may need more than two decimals). `money`/`moneyNumber` follow one
  display rule (whole plain, else two decimals, decided at the paisa; never `-0`).
  New `lib/money_math.dart` (`moneyCents`, `roundMoney`, `sumMoney`, `splitMoney`,
  `plainMoney`) is used for loans (`Loan.pending/settled`), group balances,
  splits (`splitEqually` is now integer paisa, new `splitByPercent`), repaid and
  over-budget comparisons, CSV, event/group share text, the rolling amount (aligned
  on the decimal point) and the Android widgets (`WidgetData.kt`, untested on a
  device). Web `format.js` and `drawer.js` follow the rule.
- **Money bar glide**, tokens `motion.glide*`; `TickerMode` per shell tab so a hidden
  tab never plays.
- **Amount box + calculator** (`lib/calculator.dart`, `calculator_keys.dart`).
- **Details amount** uses `MoneyText` (normal space). The centring/ink bearing
  correction was NOT done: the app uses the device's system font (no bundled font,
  fontTools not installed), so the real side bearings cannot be measured here.
- **Top bar and pinned strip** are permanently solid; `PLAIN_TOP_BAR` switch removed,
  `PinnedGlassStrip` renamed `PinnedStrip`.
- **Pressed rows** paint no box (`AppListRow`, event card entries).
- Known failing goldens, not refreshed (owner approval needed): `history_rows_golden_test`
  (light, dark) and, because Budget now shows the currency symbol, `form_visuals_test`
  "edit category" (light, dark).
- **Opus review and phone test** (`.dev`, Redmi Note 13, wireless adb): decimals typed
  on the real keyboard, sums (455, 416.67, 24.50, 2,640.25, the keyboard's own minus),
  "Finish the sum", the solid bars, the pressed row and the edge tap all pass.
  Fixed in `2560f98`: the answer was centred instead of at the right edge (the
  `Flexible` took half the line), the gap after the symbol is now a normal space,
  `symbolOverhang` (0.045 em for रू, measured on the phone) puts the details amount
  0.4dp from centre and Home's balance ink on the 20dp edge, and the expression
  formatter no longer treats a re-pasted sum as a backspace.
- Goldens refreshed with the owner's approval (`73cb26f`). Not yet checked on the
  phone: saving a decimal entry, Lend/Settle/Split, the glide (needs large totals),
  home-screen widgets, the frame gate.

## 2026-12-13 - Release 1.6.0 (Phase 1)

- Owner approved the release. Secret scan clean (keystore and `key.properties`
  ignored, none tracked). Version `1.6.0+9`, fastlane changelog `9.txt`.
- analyze 0 errors / 0 warnings / 22 infos; tokens in sync; full `flutter test` passed
  after one float-tolerance fix (`e125d8c`).
- Signed release built locally (`--split-debug-info=build/symbols`, all ABIs, 83.7 MB),
  signer CN=Dhadda SHA-256 9759a356…d387. CI cannot sign (no Actions secrets) and has
  failed on master since 2026-12-03 (golden pixel differences on Linux), so the GitHub
  release was created by hand with `SHA256SUMS`.
- Pushed `master` (fast-forward to `e125d8c`), `feat/motion-foundation` and tag `v1.6.0`;
  release https://github.com/hitmanbinod/Dhadda/releases/tag/v1.6.0.
- Installed over production with `adb install -r` (data kept; signature accepted).
  Cold start on the release build not yet measured: the owner was on a call.
- Follow-ups: CI goldens on Linux, CI signing secrets, F-Droid metadata for 1.6.0.

## 2026-12-13 - Computer dashboard: shared look, layout and scale (web only)

- `tool/web_dev_server.dart` runs the real LanServer on loopback with fake data
  (`WEB_DEV_ENTRIES`, default 2000; 50 000 works) and serves `webapp/` from disk,
  so the web can be built and checked without a phone. `.claude/launch.json`
  entry `web-dev` (port 8791). Never point it at a real phone.
- `scripts/sync_tokens.py` now also writes `webapp/css/tokens.css` (dark, light,
  system). Web-only extras (fills, AA text-3, aliases) live in that script.
- Web reads everything from memory (`js/stats.js`); the localStorage mirror is gone.
  `lan-sync.js` fix: repayments and top-ups were never attached to loans.
- Not done here: multi-select, categories/events editing, loan actions, accounts
  edit, drill-down, CSV export (next batch).

## 2026-12-15 - Computer dashboard: writes (multi-select, editors, loans, export)

- Web now writes through `webapp/js/write.js` (`DhaddaSync.setLocalMany`: one
  request, sliced at 2000 rows, one redraw). Records match `lib/models.dart`.
- Phone side: `ExpenseStore.homeSpans` (`home_spans_v1`) persists Edit Home
  widths; adapter sends picker lists as `glyphs.pick` (from the phone consts)
  and accepts a `categoryEmoji` settings row. Tests: `lan_adapter_web_settings_test`,
  `lan_web_writes_test`.
- Harness: `WEB_DEV_LOG` records pushed rows; reads `.dart_tool/web_dev_pick.json`
  (written by the adapter test).
- Fixed on the way: Home's click handler ran on other pages (Insights periods),
  History kept a stale page after visiting Ledger, hidden tabs never redrew.
- Not done: Groups on the web (phone-local), payment-method merge, Edit Insights.
- Bulk of 1,000 entries at 50,000: about 450 ms to the phone, no freeze.

## 2026-12-15 - Computer dashboard: review fixes and phone test (.dev)

- Review fixes (Opus): currency symbol from the phone (`currencySymbol`),
  add-entry categories by type, Home balance colour and comparison line with
  the phone's arrow/info glyphs (`glyphs.ui`). Full `flutter test`: 1231 passed.
- Phone test on `.dev` 1.6.0 (owner chose test data), Redmi Note 13 over
  wireless adb, browser pane through a local proxy that rewrites Host and
  tunnels the WebSocket (scratchpad, not in the repo):
  - computer to phone: add entry, bulk category change, delete, add loan all
    appeared on the phone at once;
  - phone to computer: theme switch arrived live in about 1.8 s both ways
    (includes the adb tap);
  - trusted reconnect worked without a code; `.dev` serving stopped after the
    test and its wake lock released.
- Left in `.dev` test data: a loan "Web Test रू 500" (the web cannot delete loans).
- Found, not fixed (PARITY rows added): the web Ledger layout differs from the
  phone (cards, Loans/Groups/Events tabs); no loan delete on the web; every
  History checkbox is labelled only "Select entry".
- Phone frame timing during sync was not measured on the device (Android's
  gfxinfo does not see Flutter frames); the 50 000-entry numbers come from
  tests on the PC.

## 2026-12-15 - Computer dashboard: six phone features (sort, Customize insights, Merge, rules, calculator, reminder)

- Web: History sort menu; Customize insights panel; Payment methods + Merge and
  Auto-category rules panels (profile menu); add-entry calculator
  (`js/calc.js`, node test) and rule suggestion chip; Remind me panel on a
  loan. Shared `js/listedit.js` (switch, drag and move buttons) and a switch
  style in `components.css`.
- Dart: `insightLayout` and `categoryRules` settings rows (out, accepted in,
  validated) in `lan_store_adapter.dart`, `Store.setCategoryRules`,
  `sanitizeCategoryRules`, two UI glyphs (sparkle, restart); tests in
  `lan_adapter_web_settings_test.dart` and `lan_web_writes_test.dart` (merge equals
  `mergeAccount`; a synced `remindAt` fires `onLoansChanged`). No APK built.
- Harness (`tool/web_dev_server.dart` now seeds payment methods, insight layout
  and rules): every item checked at 1440 dark, 1440 light/1024 for Insights and
  the drawer; WEB_DEV_LOG showed the exact records.

## 2026-12-15 - Computer dashboard: Ledger as on the phone

- `webapp/js/pages/ledger.js` rewritten: four totals (Home's KPI card), tabs
  Loans / Groups / Events, one toolbar row, loan table with sticky details panel
  (slide-over under 1000 px), Delete with Undo (`js/toast.js`, a small shared
  toast). One row per loan, as the phone (it does not group by person).
- Events moved from History to Ledger; `manage.js` keeps the event editor and
  exposes it (`attachEvents`, `editEvent`); History keeps Entries and Categories.
- Harness checks (1440 and 1024, dark and light): Undo sent nothing, the toast
  ending sent exactly `{"t":"loan","id":...,"d":1,"data":{}}`, page-hide sends
  a pending delete, Repayment, Top up and Settle still write their records.
- No Dart changed; no APK built.
- Review fixes: progress bars use the income colour and hide once settled, as
  on the phone; the repeated "Lent · date" line no longer shows at full width.
- Phone test on `.dev` (Redmi Note 13, trusted reconnect): web Repayment of
  रू 100 showed on the phone (रू 400 of रू 500); Delete then Undo left the phone
  untouched; Delete without Undo removed the loan on the phone ("No loans yet",
  also clearing the earlier "Web Test" loan); Events tab matched the phone's
  events, dates and totals. `.dev` sharing stopped and the port forward removed.
- Noted, not changed: web dates read day-first ("12 – 14 Nov") where the phone
  reads "Nov 12 – 14"; Home's Lent out card said "1 people" (fixed: "1 person").
- Web dates now read as on the phone (`calendar.js` mirrors `app_dates.dart`:
  `dayShort`, `shortDate`, `longDate`, `dayHead`, `dayRange`); event spans and
  Insights top days use them. Checked on the harness in AD and BS.

## 2026-12-15 - Computer dashboard: category and payment tiles, payment methods management

- Web only plus two glyph keys in the phone's `glyphs` setting. Shared tile (`tiles.js`)
  in the Add drawer and History > Categories; payment tiles in the drawer; Payment
  methods panel rebuilt as the phone's list with Add / Edit / Delete / Archive /
  Unarchive / re-order / Merge; filter row fits at 1000-1239px.
- Harness (1440 dark and light, 1024, 820; 50,000 entries): drawer opens in ~8 ms,
  Categories tab ~12 ms cold and ~3 ms warm, payment list ~12 ms. `WEB_DEV_LOG` showed the
  exact `cat` / `acct` / `txn` records for create, re-order, add, edit, archive, unarchive,
  delete (after the Undo toast) and an entry saved on Bank (`accountId` acct_bank, mode bank).
- Tests: `node test/web/*.mjs` (new `tiles.test.mjs`), `lan_*_test.dart`, `accounts_test.dart`
  (new payment-method write test and a glyphs assertion). `sync_tokens.py --check` passes.
- Not built: no APK. Not pushed.

## 2026-12-15 - Computer Add drawer matches the phone's Add screen; + follows the page

- Web: Details card (Date | Time, Merchant, Account, Event, Note) in the drawer, Time and
  Merchant in entry details, top-bar + routed per page (`shell.js` `addTarget`). Phone: five
  more `glyphs.ui` keys (time, merchant, ledger, event, note). No wire-format change.
- Tests: `node test/web/*.mjs` (new `drawer_details.test.mjs`), `lan_adapter_web_settings_test.dart`,
  new entry-write test in `lan_web_writes_test.dart`. Not built, not pushed, not seen in a browser.

## 2026-12-15 - Link to PC rename, page redesign and scanner overlay

- Text rename "Use on computer" -> "Link to PC" (menu, screen, Android notification channel, web pairing, docs, PARITY). No class, file, route or id renamed.
- `use_on_computer_screen.dart` rebuilt on SettingsCard/SettingsRow, pinned 56dp Stop linking bar, `linkNetworkLabel` (Wi-Fi / Hotspot). New shared `widgets/tonal_pill_button.dart`.
- `scan_screen.dart`: own overlay (scrim + 240dp accent frame), title/hint/subHint params, Enter code sheet, wrong-QR message. Own Light button not possible without importing `package:camera` (not a direct dependency); built-in torch kept top right.
- Tests: `use_on_computer_test.dart` (label function, Linked PCs reachable), `menu_card_geometry_test.dart`, `node test/web/*.mjs`, `flutter analyze --no-fatal-infos` (22 infos, none new). Not built, not pushed, not seen on a device; `sync_tokens.py --check` not run (no python on PATH).

## 2026-12-15 - All Accounts icon

- New own-drawn `assets/icons/account_all.svg` (tray + two lines) replaces `layers_outlined` for `kAccountIconAll`: `AccountAllGlyph` in `account_icon.dart` (used by `AccountIcon`, the form icon grid and the switcher grid). Key and stored data unchanged; `accountIconDataForKey` still returns the old IconData for IconData-only callers (form preview fallback, `code:` handling).
- Web: `glyphs.ui.accountAll` is now `/icons/account_all.svg` (lan_server allow-list, web_dev_server map); `icons.js` masks string glyphs like nav icons; `glyphs.accounts[id].svg` for a ledger whose key is `all`; `pickers.js` draws the `all` choice as the SVG. `bank` icon alias is only the Home fallback for All Accounts, so it moved too.
- Tests: `account_mode_icon_test.dart` (SVG asserted), `lan_adapter_web_settings_test.dart`, `node test/web/*.mjs`. No Android widget uses an all-accounts drawable. Not built, not pushed, not seen on a device.

## 2026-12-15 - Link to PC: refined original layout

- `use_on_computer_screen.dart` back to the compact original layout, refined: AppBar title, quiet "Ready on Wi-Fi" line, address card (no http://, copy/share icons, 132dp QR), pairing code card with ring and "New code in m:ss", one 56dp scan row, "Linked PCs" with bare icons, "Trusted · until <date>" (`appDayShort`), grey delete, Forget all PCs.
- Pairing code auto-renews once when the countdown hits 0 while the page is open (`_renewExpiredCode`).
- New shared `widgets/floating_glass_pill.dart` (pill + scrim) extracted from `FloatingBottomBar` (look unchanged); Stop linking is a floating pill using it. `tonal_pill_button.dart` kept (scan_screen).
- Tests: `use_on_computer_test.dart` (incl. auto-renew), final_qa, glass_scroll, navigation_redesign, one_handed, solid_top_bar, keyboard_rebuild; `flutter analyze --no-fatal-infos` 22 infos (none new). Not built, not seen on a device.

## 2026-12-15 - Release 1.7.0 (computer dashboard, Link to PC)

- Owner tested on .dev (phone and PC) and approved the release. Secret scan clean (only
  design-token file names and a zero-filled test key matched). Version `1.7.0+10`,
  fastlane changelog `10.txt`.
- analyze 22 pre-existing infos; tokens in sync; full `flutter test` 1245 passed; web
  node tests pass.
- Signed release built locally (`--split-debug-info=build/symbols`, all ABIs, 80.1 MB),
  signer CN=Dhadda SHA-256 9759a356…d387 (same key as 1.6.0).
- Installed over production with `adb install -r` (data kept): versionName 1.7.0.
- Pushed `master` (fast-forward to `c57852b`), `feat/motion-foundation` and tag `v1.7.0`;
  release https://github.com/hitmanbinod/Dhadda/releases/tag/v1.7.0 created by hand with
  `SHA256SUMS`. CI on master was still running when this was written.
- In this release, besides the dashboard work: Link to PC rename and refined page
  (floating glass Stop linking pill shared with the tab bar via `FloatingGlassPill`),
  new scanner, All Accounts tray icon, category drag fix (`93ccd08`).
- Next: Phase 2 release 1 (Home + Add) mock for approval.

## 2026-12-16 - Phase 2 release 1 (Home + Add), implementation

- Branch `feat/home-add-pass` from `de07f79`; commits per item (Add + Share, new-ledger Home,
  Welcome + What's new, accessibility, web + parity). Version left at 1.7.0; `kBuildStamp`
  refreshed to `2026-12-15 (1.7.0+10)`.
- First run: `onboarded` and `lastSeenVersion` in the meta blob (per device); an install with
  entries is marked onboarded on load. Gate in `RootShell` after the lock screen. Test hook
  `ExpenseStore.firstRunInTests` and `appVersionOverride`; by default a test run counts as
  onboarded so the existing pumped-app tests are unchanged.
- Shared changes: `PinnedSaveBar.below`, `SectionHeader.minHeight`, `SegmentedTabs` 48dp (token
  `segmented.height` 44 to 48, segments span the track, auto-legible selected label),
  `categoryRowHeight` 44 to 48, `pickCurrency` shared by Settings and Welcome, new
  `AppIcons.offline`.
- Found by `home_add_a11y_test.dart`: 36/30/22dp targets on Add and Welcome, unnamed amount and
  category-grid gesture nodes, category row overflow at 2.0x, grid title and receipt tile
  overflow, Expense label contrast 4.09 on its pill. Not fixed: the 44dp Home header controls
  (documented compact size); the test exempts only those.
- Plan said `1,24,50,000`; the app groups western style, so the test uses `12,450,000`.
- Not run here: `flutter build`, the full `flutter test` suite (reviewer). Known failing in
  targeted runs, not from this work: `bs_ui_test` pager (date-dependent), `form_batch2_test`
  loan Remind date (date-dependent).
- Review (Opus): full suite 1262 pass, 6 fail before the golden update: the two
  date-dependent tests above and four category-sheet goldens (only the Icons/Emoji
  switch moved). Owner said "do whatever is the best": the 48dp segmented control
  stays app-wide and the goldens are updated (`ce6d3eb`); the 44dp header row stays
  (Apple's 44pt minimum; 48dp would move every tab's header and collapse metrics).
  arm64 .dev APK built; not installed (phone not reachable over adb).

## 2026-12-16 - Remove Sync page, Entry details header, "Transaction" wording

- Owner-approved: delete `sync_screen.dart` and its three entry points; shared
  `importBackupFile` (`widgets/backup_import.dart`) now serves Settings' Import and
  Welcome's Restore a backup. `WelcomeScreen` and `UseOnComputerScreen` lost their
  unused `engine` parameter. Kept: sync engine, LAN server, the engine's automatic
  backup before a sync (only its UI is gone). `MenuScreen.engine` is now unused but kept.
- Entry details header uses `TopBarAction`; `FormScaffold.actions` gets the 16dp trailing
  gap (Group expense drops its own 8dp). Not fixed, reported: `group_detail_screen.dart`
  header ends its three-dots with an 8dp gap, so its circle sits 12dp from the edge.
- "Add transaction" / "Transaction details" / "Delete transaction"; string resource names
  unchanged; web Home first-use card.
- Deleted tests: `sync_screen_paste_test.dart`, `integration_test/sync_two_device_test.dart`;
  updated settings/step5/use_on_computer/widgets_smoke/phase5 tests.
- Checks: analyze (22 infos, no errors or warnings), targeted tests, `check_widgets`.
  No build run.

## 2026-12-16 - Split with (Round 2)

- Owner-approved "full amount" rule. Schema v12 -> v13: nullable `loans.splitOf` with a guarded
  migration; carried in `Loan` JSON (backups/snapshots), sync v2 loan records, drift store
  and the web payload; the web reminder write keeps it.
- Store: `splitsOf`, `splitTransaction` (create/update/remove, refuses removal with
  repayments unless confirmed), `deleteTransactionWithSplits` / `restoreSplitDeletion`.
  `lib/split_math.dart` (`equalSplit`, `yourPart`, `splitIsValid`).
- UI: `FormSheetShell` extracted from `FormSheet`; `SplitSheet`, `SplitWithSection`,
  `SectionHeaderAction` (Home's See all now uses it); delete choice in `deleteWithUndo`;
  Ledger opens a loan via `LoanAddRequest.current`. Web drawer lists Split with read-only.
- Tests: `split_with_test.dart`, `split_with_ui_test.dart`; `groups_test` schema constant 13.
  Known date-dependent failures unchanged: `bs_ui_test`, `form_batch2_test` Remind date.

## 2026-12-16 - Add amount rhythm and keyboard check

- Add/Edit: tabs -> box 16 -> 24dp; box -> "Category" capitals ~41 -> 24dp (`FormSectionTitle.inkInset`
  reads the title's real baseline; the 48dp header row was the extra space). `test/add_amount_spacing_test.dart`
  (expense, income, edit, 1.3x text): 24.0 / 24.0.
- `PinnedSaveBar.keyboardRow`; `CalculatorKeys(operators:)` + round check (`calc-done`, "Done");
  `CalculatorHost.done()`. All seven `FormScaffold` screens get it; Welcome's Start and `FormSheet`
  sheets do not.
- Reported, not changed: Payment Method / Received In use a plain `FormSectionTitle` under a 24dp spacer
  (about 29dp to the capitals), Category about 41 before; the shared title or header row would have to
  change for one rhythm everywhere.
- Tests: add_amount_spacing, amount_box, add_pass, add_extras, add_refinement, decimals_screens,
  keyboard_rebuild all pass. No build run.


## 2026-12-16 (Opus, later): tap freeze, startup, fast .dev

- Tap freeze after scrolling (owner report, Ledger and History): the shared collapse
  snap aimed at 100dp on lists that could scroll only 45-100dp, stopped at the end and
  re-snapped every frame, so the list never went idle. Reproduced on production 1.7.0 and
  .dev on the Redmi, fixed in `collapsing_top_bar.dart` (`615b60f`), regression test in
  `test/app_screen_test.dart` (times out on the old code). Production rebuilt from
  `615b60f` and installed over the owner's app (still 1.7.0+10).
- Startup (`4ec4f8b`): held first frame until real content, parallel database open, one
  documents-folder lookup; `Dhadda startup ms:` logcat line. Measurements in CHANGELOG.
  Before `main()` (~0.5-0.6 s) is Android process + Flutter engine (snapshot read ~156
  ms, font manager ~131 ms in a profile trace) and not ours to change.
- Fast .dev (`172a8b7`): profile build type installs as `.dev` with the blue icon unless
  `-P bench=true`. Owner test builds: `flutter build apk --profile --target-platform
  android-arm64`, install `app-profile.apk`.
- Full suite before the startup work: 1292 pass; 2 date-dependent fails (`bs_ui_test`,
  `form_batch2_test` Remind date); the QR cards upgrade test was fixed for schema v13.
- Open: Home's first build after data (~55-80 ms) could be split (top sections first);
  master CI still fails the web compile on the 64-bit FNV literals in
  `lib/sync/lan_server.dart`.

## 2026-12-16 (Opus, side session): cold start, round 2 (`perf/cold-start-2`)

- Branch `perf/cold-start-2` from master `390f0fb`; `webapp/index.html` (owner's
  line-ending-only change) carried over uncommitted.
- Before (production 1.8.0, Skia, 7 runs): TotalTime 686-769 settled, median 739;
  Dart home 157-242. `cmd package compile -m speed`: no gain (restored speed-profile).
- Temporary marks found: each one-time safety-copy check in `DriftDomainStore.open`
  cost ~35 ms (two async `exists()`), and the saved theme rebuilt `MaterialApp` (both
  themes + a 200 ms theme fade) in the first visible frame.
- Changes: `existsSync` in `db_recovery_io.dart`; `lib/app_paths.dart` (MainActivity
  passes `getDir("flutter")` as `--dhadda-docs=` entrypoint arg; db, receipts, QR
  cards, avatar share one lookup, path_provider fallback); `_ThemedApp` builds the
  second theme after the first frame that is shown and does not animate the launch's
  theme change; `Dhadda first frame ms:` line. Test: `test/app_paths_test.dart`.
- After (same phone, release, 10 settled runs): Dart home 78-108, dbOpen 22-29, first
  frame build 26-51 / raster 74-108; TotalTime 736-819 (median ~768), no change. The
  critical path is now the Android surface + first raster (Skia).
- Gates: analyze no errors/warnings (pre-existing infos); targeted tests 26/26 (theme
  lazy/shared, receipts, QR cards, avatar, app_paths); release arm64 build passed.
  Installed production: yes (`install -r`, owner approved), lastUpdateTime 19:34:31.
- Next: a Perfetto trace of the native side (onStart ~110-180 ms, surface, first
  raster) is the only remaining lever; three launches right after install got no
  `Displayed` within 3 s (not seen in 10 later runs).

## Icon and emoji picker expansion

- `kCategoryIconPages` +4 pages x 12 (outlined; no name substitutions, every
  `*_outlined` exists), `kAccountIconPages` +1 page of 10 named keys,
  `kEmojiPages` +4 pages x 10. Web needs no change: `pick` in the `glyphs`
  setting is computed from these consts and the glyph font comes from the phone.
- New icons are `Icons.*` constants, so the release tree-shake keeps them.
- Tests: new `test/icon_picker_expansion_test.dart`; page counts updated in
  `account_picker_pages_test` and `account_mode_icon_test`. Six goldens in
  `form_visuals_test` (new/edit category, edit event, light/dark) change only
  because the picker has more pages and dots; not regenerated, owner to approve.
- The original category pages are 10 each (not 12); the form grid re-pages the
  flat list 12 at a time, so grid pages mix old and new icons.

## 2026-12-16 (Opus): release 1.8.0

- Owner approved "Yes, release 1.8.0". Added finance icons (48 category, 10 account) and
  40 emoji (`a8d9df6`, `21a8d30`, goldens `0ba3955`), fixed the master CI web compile
  (`afe8b8a`, SHA-1 ETag instead of 64-bit FNV literals; `flutter build web` passes
  locally). Full suite 1345 pass, 2 known date-dependent fails.
- `390f0fb` release: 1.8.0+11 (pubspec, version.dart, What's New rows: Split with, More
  icons and emoji, Share an entry; CHANGELOG heading; fastlane changelog 11). Secret scan
  clean. Signed arm64 release installed on the Redmi (versionCode 11).
- Pushed `feat/home-add-pass` to `origin/master` (fast-forward, no checkout) and tag
  `v1.8.0`; CI runs 49765836576 (master) and 49765849360 (tag) were in progress at
  hand-over. `docs/RELEASE.md` §3.1 still names `dart tool/build_embedded_web.dart
  --check`, but `assets/webapp/` no longer exists and CI has no such job: stale doc.
- Next: Phase 2 release 2 (History + Insights) in a fresh session from master.

## 2026-12-16 (Opus + Sonnet worker): Phase 2 release 2, History + Insights

- Branch `feat/history-insights` from master `390f0fb` + the 1.8.0 log commit.
- Mocks are now a private claude.ai Design canvas (owner's choice, comments on
  elements): https://claude.ai/artifact/WP9F4WkGxRMxEbqYQSmGAQ, generated from
  `build/mocks/history_insights.html` (not in git); `test_mock/screens_now_test.dart`
  renders today's screens for positions. One comment round: filter order kept
  (Account before Event; Insights the same), rolling Insights numbers, no total
  on single-entry days, no Cancel on Choose sections, hide amounts everywhere,
  header eye on History, Insights and Ledger (Home keeps its own).
- Plan `docs/PHASE2_HISTORY_INSIGHTS_PLAN.md` (`ee6b9f4`); Sonnet worker commits
  `3b4b9bb`..`530c0c6`, Opus review fix `52acc76`. Full suite 1367 pass, 2 known
  date fails; tokens in sync; analyze clean apart from infos.
- Worker choices to check on the phone: History search row is a 48dp transparent
  field over the painted 44dp one (pinned pills 2dp closer to the bar); Compare
  chip in a 48dp tap node; Choose sections keeps the shared 26/w700 sheet title.
- Profile build passed; the phone was not connected at install time.
- Still shows while hidden (out of scope): home-screen widgets, Split sheet
  inputs, Share text, the "Lent X more" snack bar.
- Phone test (Redmi): fixed the History search hint (centred) and Insights value rows
  (amount on the right edge) in `bd0d431`. Owner follow-ups in `6fc2a38`: `MoneyLabel`
  tightens the hidden dots (-0.12em); the header eye shows only while hidden, first in
  the row; Home's comparison line is masked. Group screens' subtitles and the Split rows
  still use the old dot spacing. Release cold-start work moved to its own session
  (branch `perf/cold-start-2` from master).

## 2026-12-16 (Opus): release 1.9.0 (Phase 2 release 2: History + Insights)

- Owner approved "Merge and release". Merged `feat/home-add-pass` (log commit),
  `feat/history-insights` and `perf/cold-start-2` into master (log and changelog
  conflicts kept both sides).
- Full suite on the merge: 1367 pass, 3 fail. Two are the known date-dependent tests
  (`bs_ui_test` BS pager, `form_batch2_test` Remind me). The third,
  `receipt_keyboard_test`, came from `appDocumentsDir()` caching a failed lookup;
  fixed in `b3e16bb` (a failure is not kept). Analyze: one warning in
  `test_mock/screens_now_test.dart` (setMockInitialValues), infos otherwise.
- `267bf59` release 1.9.0+12: pubspec, version.dart, What's New (Hide amounts
  everywhere, Clearer Insights, Tidier History), CHANGELOG heading, fastlane 12.
- Release APK 79.7 MB, signer CN=Dhadda `9759a356…d387`, sha256 `f87dfbfc…890a`.
  Not installed: the red app was open on the phone. Secret scan clean. Pushed
  master and tag `v1.9.0`; GitHub release with APK and SHA256SUMS.

## 2026-12-17 (Opus): release 3 follow-ups on `feat/ledger-settings`

- `dad579b` Insights switching: lazy card list, per-period data computed while idle,
  glass flat during a switch; "6 months" leaves the Range pill reading "Range". Phone
  (Redmi, 120 Hz, profile): 0 frames over 12.5 ms per switch (worst 8.4 ms); before,
  5-19 slow frames per run.
- `6df1ae2` One-handed mode removed (setting, Settings row, Ledger overlay, test);
  old backups with the key still import.
- Tab header polish (owner canvas "Dhadda – Tab header polish", approved with
  comments): `a0aaeac`, `924b6ba`, `8281357`. Actions rise to the title's cap-height
  centre (measured 0.5 dp at rest, 0.4 dp scrolled; were 1.5 and 2.7); Home's scrolled
  bar ends on the avatar, which opens the more menu; QR cards replace Sync now in that
  menu; a missing photo shows the initial; History search, sort and clear glyphs 22 dp.
- Full suite: 1454 pass, 1 fail (known `bs_ui_test` BS pager). Debug and arm64 profile
  builds pass; profile installed on the Dhadda Dev phone and checked there.
- Phone test slip: a mistaken tap opened Add expense (nothing saved). An earlier tap
  landed in the owner's Meet call; those screenshots were deleted.
- Not pushed.

## 2026-12-18 (Opus + Sonnet workers): History filters and pinned day card

- From the owner's approved working mock `build/mocks/history_live.html` ("card morphs",
  That day).
- `6133536` Clear · N chip leads the pills on History and Insights; Category menu follows
  Type (grouped Expense/Income headers at All types; a mismatched category resets).
  `e053298` History golden updated (it opens on All time, so the chip shows).
- `7011076` History's totals card pins under the pills and morphs to [date | Spent |
  Income] for the day in view (BS dates in BS mode); date flips, figures roll; that
  day's header hides its total; tap goes to the top. New tokens motion.morphDuration,
  flipDuration, dayTotalFade.
- `cb4ad57` the strip's overflow glide is held while pinned: it replayed on every day
  change and kept History animating ~5 s after a fling (scroll_consistency_test).
- Full suite before the fix: 1466 pass, 2 fail (bs_ui_test known; scroll_consistency,
  fixed). Affected files pass after. Phone (Redmi, 120 Hz, arm64 profile): pinned
  scrolls 6 runs, 1 frame over 12.5 ms; pin moment 0. Clear, Type → Category checked on
  both screens. Web pending (PARITY rows).
- Not pushed.

## 2026-12-22 (Opus): Phase 3 Planning, plan approved and mocks completed

- Plan `docs/PHASE3_PLANNING_PLAN.md` approved by the owner (decisions A-F as proposed;
  G, the branch, is open). Docs and mocks only, no app code.
- Mocks `build/mocks/planning.html` (not in git), grouped by release: added the Plan menu
  row, Today and over-plan states, bill menu, Edit bill, all paid, All accounts budgets,
  this month's calendar, New goal, Insights Review link and the Settings switch.
- Plan changes found while mocking: the daily figure is fixed each morning so it equals the
  Today card; a different amount is paid from the long-press menu, not the Undo prompt.
- Next: owner's OK on the release 1 mocks and the branch, then build release 1 (1.10.0).
- Not pushed.

## 2026-12-22 (Opus + Sonnet workers): Phase 3 release 1 (1.10.0) built

- `9b5baa4` bills data, sync, backup and safe-to-spend maths (schema v14). `b57ebba` bill
  reminders, boot receiver, and the notification receiver that was missing from the
  manifest: scheduled loan reminders could never appear before this.
- `407de8d` sheets: Delete beside the title or dropped where a tile X does it; "Tap to
  edit · Drag to reorder". `38e157f` Plan page, bill sheet, Safe to spend on Home.
- Review fixes in `38e157f`: a suggested bill starts at its next due day, a finished
  one-off bill no longer holds its payment method, another account's bill opened from a
  reminder is left out of the total.
- `97a9794` scroll test no longer depends on the time of day.
- Full suite: 1560 pass, 1 fail (`bs_ui_test` BS pager, hard-coded to Mangsir 2083).
- Goals and the calendar are release 2; the Goals tab is not shown yet.
- What's new card shows Safe to spend and Bills (owner's choice; rule: it always shows
  what is new). Debug arm64 build passes.
- Open: phone test (loan and bill
  reminders, both after a restart, reminder tap, exact-alarm Allow). Not pushed.

## 2026-12-22 (Opus + Sonnet workers): Plan round 2 (1.10.0)

- Spec `docs/PLAN_ROUND2_SPEC.md` (owner: "Build it"). `f6319b8` data for goals, richer
  bills and monthly limits (schema v15). `cd5796a` Plan's own account switch, monthly
  limit, budget sheet, one category picker, choosers as bottom sheets. `712254b` bill
  page, paying from a wallet or bank app, "Did you pay?", e-wallet texts no longer filed
  under Cash. `8b0fd9f` goals.
- Finish: What's new card and hero show Safe to spend, Pay bills and Goals;
  docs, PARITY rows and the F-Droid note.
- Checks for this step: `whats_new_card_test`, `first_run_test`, `home_add_a11y_test` pass
  (24); analyze of `lib` has no errors or warnings. No full suite, no APK build.
- Not yet verified on a phone: opening eSewa and Khalti (and "Another app…"), the
  notification's Copy buttons, matching against real payment texts, reminders after a
  HyperOS restart, smoothness.
- Known follow-ups:
  - `_snapshotDomain` omits payment methods.
  - `loadRecordMeta` never reads payment method revisions.
  - Budgets merged into Personal on account deletion are invisible.
  - `FormSheetField` has a 20dp tap target.
  - Safe to spend's empty card still speaks only of category budgets ("Add budget"), not
    of the monthly limit.
- Not pushed.

- 2026-12-22 build check: full `flutter test` 1601 pass, 1 fail (`bs_ui_test` "BS pager swipes", depends on today's date; known). `sync_tokens --check` in sync. arm64 profile APK built (58 MB) and installed on Dhadda Dev at 14:29; not yet checked on the phone.
- 2026-12-22 phone check (Redmi Note 13, Dhadda Dev): budgets, budget sheet, category picker, bills list and pages, goals incl. reached state, eSewa opening, "Did you pay?" on return and the details notification all worked; 406 of 419 frames at 120 Hz, none dropped; no crash. Fault: the notification's copy actions did nothing while eSewa was in front (HyperOS ignores background clipboard writes). Fixed with a see-through activity; also hid "0 in bills" on the Safe to spend card and let detail values use the free width. Fixed build not installed or re-checked yet. Not tried on the phone: a real payment text, the question after a restart, Khalti.

## 2026-12-25 (Sonnet, with a Sonnet worker): slimmer bills

- Owner: remove the water/electricity part and the payment integration, keep bills clean
  and minimal; approved `build/mocks/bills_v3.html` boards 1 to 3 ("Build it").
- Removed: bill kinds, customer details, `varies`, payment apps, the details notification,
  "Did you pay?" and payment-text matching. Schema stays v15 (never released); a Dev
  database that still has the four old columns keeps working.
- Refined: one "To pay" list; bill page with amount, Pay, Skip and fewer facts; New bill
  with "More options". Paying a different amount now becomes the bill's amount (Undo
  restores it).
- Checks: full `flutter test` passes except `bs_ui_test` "BS pager swipes" (date-dependent,
  known); analyze of `lib` has no errors or warnings; tokens in sync; arm64 profile APK
  built. Not installed or checked on the phone.
- Then (owner: "Add the icons", board 4): each bill can have its own icon or emoji,
  beside Name in the sheet; default is the category icon. Schema v16 adds the two columns.
  Full `flutter test` 1605 pass, 1 fail (the same known one); arm64 profile APK built.
  After installing v16, Dhadda Dev cannot go back to an older build without clearing data.
- Not pushed.
- Phone check of fef9eb2 (Redmi Note 13, Dhadda Dev, after the v16 upgrade): existing bills
  loaded; list, Water page, edit sheet, More options, emoji pick, paying a different
  amount (100 to 150), Undo of an early payment and deleting all worked; no crash. A
  temporary "Test" bill and its payment were removed. Fixed after: the icon grid left one
  icon alone on its last row and the two tabs differed, so both are now 6 by 3 (cloud
  icon dropped, its emoji stays). That fix is not on the phone yet.
- 2026-12-25 12:39: build 79227b5 (the grid fix) installed on Dhadda Dev.
- Fixed: with the keyboard up, a tall sheet's Cancel and Create sat half behind it. The
  shared `FormSheetShell` now holds the footer and scrolls only the body, so every form
  sheet behaves the same. `test/form_sheet_footer_test.dart`; full suite 1607 pass, 1 known
  date-dependent failure. Not yet checked on the phone.
- 13:00: build 5ca6036 installed on Dhadda Dev. New bill with the keyboard up: Cancel and
  Create stay above it, and the body scrolls to More options; no crash. The amount field's
  calculator keys were not rechecked (the phone was in use). The New bill sheet may still
  be open with nothing saved.
## 2026-12-25 - Spending calendar on Insights
- Built the approved `build/mocks/calendar.html`: `InsightCard.calendar` after Cash flow,
  `widgets/spending_calendar.dart`, `calendarMonthCells`, History on the tapped day.
- History now reads every book for a named account or Insights' "All accounts", and a
  custom range runs to midnight.
- Differs from the mock: light theme uses primary ink on the strongest tint and AD day
  numbers on tints use the number's ink (contrast).
- Fixed after review: in BS mode Insights' months, comparisons and monthly bars now follow BS
  months (`test/insight_bs_months_test.dart`). AD figures are unchanged. The web already did.
- Open (older, AD and BS): a month counts as one day longer than it is (`_window`), and the AD
  "last month" comparison starts a day early when the month before is shorter.
- Reviewed; History now shows an "All accounts" chip with Clear when Insights asked for it.
  Full suite 1638 pass, 1 known date-dependent failure (before that last change, whose own
  tests pass). arm64 profile APK built; not installed or checked on the phone.
- Full suite after the BS fix: 1641 pass; 3 fail: the known `bs_ui_test`, and two 30s timeouts
  while the PC was slow (LAN lockout, sync 1k/5k timing), which pass when given longer.
- 2026-12-25 15:19: build 151a883 installed on Dhadda Dev; not opened or checked on the phone.
- 2026-12-25 phone check of the calendar (AD mode): grid, day tap, spending line to History, bill
  line to the bill and Back work; no crash. BS mode not checked on the phone.
- Open: History's date chip reads "This month" after a calendar day line (only that day is listed);
  `_customLabel` is null for Insights requests. An overdue bill's line says "Due this day".
- Fixed: that date chip now names the day or range (`history_screen.dart`, checked in
  `test/spending_calendar_test.dart`).
- 2026-12-25 19:41: build 9ed1228 installed on Dhadda Dev; the chip not checked on the phone (asleep).
- Owner confirmed the date chip on the phone.
- Fixed the four slips: period length (one day too long), the AD "last month" comparison, "Due
  this day" on a late bill, and "Spent in This month". The web already did all but the bill
  wording, and has no calendar.
- Open (from reading code): "No-spend days" and the streak count days still to come in an
  open period; "same month last year" on a custom range starts at the 1st.
- Full suite: 1645 pass, 1 fail (the known `bs_ui_test` pager).
- 2026-12-25 20:01: build df9f5af installed on Dhadda Dev; the four fixes not checked on the phone.
- Owner approved the mock `build/mocks/calendar_motion.html`: bill dot under the number, no
  travel of the selection, lines fading with a quick height ease. Not timed on the phone.

## 2026-12-25 Insights redesign (mock `build/mocks/insights_v2.html`)

- Phone: half ring and share rows in Where it went and How you pay, summary `StatStrip`,
  new cash flow and trend charts, three-row lists with "Show all"; What's new updated
  (Bills and Goals share a row to make room for "New Insights").
- Web: Where it went and the summary cells; dead `.ins-row` CSS removed.
- `test/insights_design_test.dart`, `test/web/insights.test.mjs`; targeted tests 286 pass,
  1 fail (the known `bs_ui_test` pager). No APK built; not checked on a phone or in a browser.
- Open: the shared report still draws the donut, stacked payment bar and five-row lists.
- Open: at 320dp and 2x text the spending calendar's legend overflows, and Category movers
  overflows on a very large percentage change.
- Review fixes: the calendar legend shrinks with very large text; the trend value sits left of its dot.
  Full suite: 1659 pass, 1 fail (the known `bs_ui_test` pager). Web `.mjs` tests pass.
- 2026-12-25 20:55: build 0f6935b installed on Dhadda Dev; not opened or checked on the phone.
- 2026-12-25: Monthly rhythm and Weekday pattern moved onto the Cash flow chart (phone); web rhythm
  uses the accent for Spent. The owner had noticed rhythm still had the old look.
- 2026-12-25: Home "By category" can draw the half ring (owner chose the switch in Edit home);
  web Home too. The web ring was checked by test only, not in a browser.
- 2026-12-25 21:28: build 41c3fb4 installed on Dhadda Dev; not opened or checked on the phone.

## 2026-12-25 Period review, release 3.3 (mock `build/mocks/review.html`)

- Phone: review page and shared PNG, Home card (days 1 to 7), a row in Insights for Last
  month, a 9:00 reminder switched on in Settings (off by default), in 1.10.0. Web pending.
- Full suite: 1687 pass, 1 fail (the known `bs_ui_test` pager); targeted tests pass after the
  review fixes. No new analyzer warnings, tokens in sync.
- Not checked on a phone: the card (only on days 1 to 7), BS mode, the shared picture, the
  reminder arriving on HyperOS, and the biggest day opening History.
- Open: in BS mode, month names fail past the end of the date table (April 2030), app-wide.
- Fixed after 3.3: Home's month-to-date line compared AD months in BS mode (phone and web).
  Targeted tests and the web `.mjs` tests pass; not checked on a phone.
- 2026-12-25 22:58: build 29d7425 installed on Dhadda Dev; not opened or checked on the phone.

## 2026-12-25 Phase 4 planning

- Drafted `docs/PHASE4_CAPTURE_PLAN.md` and the 4.1 mock `build/mocks/capture_sms.html`. Nothing built.
- The SMS parser got five of six made-up messages wrong (one-time code, failed payment,
  balance as amount, money received, offer). Auto mode adds such results without asking.
- Owner settled the decisions in three rounds: any payment app that sends no SMS is read by
  notification, own-money moves are not spending, Auto adds only clear messages. Order is now
  bank SMS, notifications, file import, bulk select. Plan and mock redrawn; approval pending.
- Not known: whether eSewa notifies payments you make. No real bank messages seen yet.

## 2026-12-26 Bank SMS, release 4.1 (mock `build/mocks/capture_sms.html`)

- Owner approved the plan and mock. Built: message reader, repeat and own-money sorting, the
  `captures` table (schema v17), review sheet, My accounts, counts, rules on the merchant,
  version 1.11.0, What's new card. Web: phone only, except the merchant rules (pending).
- Auto adds nothing yet: `kTrustedSmsBanks` is empty until the owner sends sample messages. All
  message shapes so far are made up.
- Full suite: 1824 pass, 7 fail. Two were tests pinning old behaviour (schema 16; an account's
  delete not reaching the cloud outbox), updated and passing since. Left: the known
  `bs_ui_test` pager, and four that fail the same way on d2e0bd7: `form_batch2_test` Remind me,
  `lan_server_test` lockout, `scroll_consistency_test`, `sync_v2_store_test` 1k/5k timing.
- Analyzer: no new warnings (one old warning in `test_mock/screens_now_test.dart`). Tokens in
  sync. Debug arm64 build passes.
- Not checked on a phone: reading the inbox, the permission step, scan time on 90 days of
  messages, the v16 to v17 upgrade on real data, the sheet's feel.
- 2026-12-26 09:31: build 3155c9f installed on Dhadda Dev; not opened or checked on the phone.
- 2026-12-26, owner's first try on the phone: eSewa to bank counted as income, most entries in
  Other, scan about 2 s. Cause: the bank's wording was unlike the made-up samples, and each scan
  rebuilt every pattern in a new isolate. With the owner's OK the bank and wallet messages were
  read once over adb, masked; tests hold only made-up names and numbers.
- Fixed with a table for Siddhartha Bank, category guessing and in-place reading. 234 targeted
  tests pass; the full suite was not rerun.
- 2026-12-26 10:20: build 5087829 plus a one-time step (not committed) installed on Dhadda Dev. The
  step took the 36 SMS entries of the first try back for review; 25 others untouched. A copy of
  the data from before is on the phone in the app's `files/pre_redo_backup`.
- Checked on the phone, sheet looked at and cancelled: shops, remarks and categories read well, six
  eSewa and Khalti transfers under Moved. First scan after opening the app 0.67 s (302 messages,
  debug build), later ones under 0.1 s.
- Found there and fixed: Nepal Telecom (1415, NT) phone balance was read as income.
- 2026-12-26: build 4f204ed (no one-time step) installed on Dhadda Dev and started without errors;
  a scan with it was not checked, as the screen was off.
- 2026-12-26 11:00: tested 4f204ed on the phone with the owner's messages, on a copy put back
  afterwards: Add 19, Undo, scan again and Auto (7 added) all right, nothing twice. Found: Add froze
  about 3 s, a failed read looked like nothing new, Auto could be on without permission, unticked
  messages were gone for good.
- Built the refined review sheet and those fixes (mock `build/mocks/sms_sheet_v2.html`). Full
  suite: 1908 pass, 5 fail: three old titles (updated), and the known `bs_ui_test` pager and
  `form_batch2_test` Remind me. Not yet tried on the phone.
- The owner plans to publish on Google Play later: `docs/PLAY_STORE.md`.
- Owner said "Add them": the SMS explanation before Android's question, the Privacy page and
  `PRIVACY.md` (same text, held by a test). "Erase all data" now removes safety copies, profile
  pictures and cache files too, and compacts the database.
- Full suite: 1929 pass, 2 fail (the same two known ones). Analyzer: no errors; one old warning in
  `test_mock/screens_now_test.dart`. Not yet tried on the phone. Nothing pushed.
- 2026-12-26 12:15: installed bd886bb on Dhadda Dev and tested it on a copy put back afterwards.
  Add: 135 ms for 18 entries (was about 3 s). Left out way back, Undo, one question at a time,
  Moved, the SMS explanation (Not now, refused, refused for good, allowed), Open settings and the
  Privacy page all right; the sheet and Privacy page looked at in light and dark. Not tried on the
  phone: Erase all data, "Try again" after a failed read, Auto's version of the explanation.
- Found, not fixed: `scroll_capture.dart` `_isPainted` casts a hit-test target to RenderObject and
  throws on a TextSpan (long screenshots); a payment without a name is titled "SBL_Alert".
- Fixed both: `senderTitle` names the bank, and `_isPainted` skips hit targets that are not render
  objects. Full suite: 1931 pass, 2 fail (the same two known ones). Built, not installed. Nothing pushed.
- d93e5d9 installed on Dhadda Dev. Release 1.11.0 (14) built from it, signed with the same key as the
  installed 1.9.0 (12); not installed yet. The whole 13 to 17 database jump was tested with the real
  1.9.0 schema and made-up rows: nothing lost, same tables as a fresh database. A first release
  build failed while a test ran beside it (cause not confirmed); alone it passed.
- 12:43: release 1.11.0 (14) installed over 1.9.0 on the owner's phone, after their backup. Not opened by us.
- Owner confirmed the main app's entries after the 1.11.0 update. Planned 4.2 (eSewa
  notifications): four real wordings found in public projects, tried on today's reader, mock
  `build/mocks/esewa.html`. Draft, waiting for the owner. Not seen on the owner's phone yet.
- Owner wants 4.2 to work for any payment app worldwide, not only eSewa. Plan rewritten, a
  general reader tried in a throwaway script, new mock `build/mocks/payment_apps.html`. Still a
  draft, waiting for the owner.
- The owner's friend reported that release 1.11.0 crashes. The shared file was built for arm64 only
  and lacked the engine for 32-bit phones, which could still install it. Not confirmed as the
  friend's cause: phone model not known yet. Rebuilt for all phone types (same code, 1.11.0 (14), same
  key); Gradle now limits a build to the types it was made for (checked on an arm64 debug build).
- Owner approved the 4.2 trial. `android/app/src/debug` has a throwaway "Dhadda Trial" page and
  notification listener, in debug builds only (checked: not in the release). It reads only apps
  switched on, and can copy what it saw with names and numbers covered. Not installed yet. A profile
  build over it removes it. Delete it when 4.2 is built.
- Correction: the friend's phone is a OnePlus Nord CE3 (64-bit), so the missing 32-bit engine was not
  their crash. The same file works on a Samsung S24. Suspected, not proven: Impeller. New installs
  start on it, Dhadda Dev on the owner's phone runs Skia, and Flutter has reports of Impeller crashes
  on Adreno phones (flutter/flutter#176211, #193818). `RendererPolicy.kt` now moves to Skia after a
  native crash on Impeller (Android 11+). Compiles; not yet tested on a phone.
- Dhadda Trial and that change installed over Dhadda Dev at 18:15; data files unchanged, main app not
  touched. Trial not opened yet.
- 2026-12-26 18:40: the move to Skia tested on the owner's phone (Dhadda Dev): a killed app stays on
  Impeller, a native crash moves the next start to Skia, a second one does not switch again. Setting
  put back, database unchanged. Release 1.11.0 (14) from 71d1773 for all phone types is ready for the
  friend; whether it fixes their crash is not known.
- 2026-12-27 09:13: the trial's listener did not survive the night. Swiping Dhadda Dev away at 22:08
  ended it, and HyperOS refused to restart it because Autostart is off for the app. Next: the same
  test with Autostart on. Details in `docs/PHASE4_CAPTURE_PLAN.md`, 4.2. Nothing on the phone changed.
- 2026-12-27 09:23, with the owner's OK, over adb: Autostart on for Dhadda Dev and its notification
  access switched off and on. Swiped away once: the listener was back within two seconds. Main app and
  other apps' access unchanged. Next: a whole night and real payments, then decide on 4.2.
- 2026-12-27: 4.4 bulk select planned and mocked (`build/mocks/bulk_select.html`), waiting for the owner.
  Nothing built.
- 2026-12-27: bulk select mock redrawn after the owner's PennyWise screenshot (hold selects, tap opens,
  filled rows, floating bar, Group instead of Payment). Waiting for the owner. Nothing built.
- 2026-12-27: owner chose bar B (icons with names). 4.4 built as 1.12.0 (15): hold selects in History,
  a selecting bar with Category, Account, Group, Event, Delete, each one write with Undo; "Change
  account" on the web; What's new card. A quick tap no longer leaves the press tint on a row.
  Two existing tests fail because of today's date, not this work: `bs_ui_test` expects Mangsir 2083
  (it is Poush now) and `form_batch2_test` picks the 15th for a reminder, which is past.
  Not checked: TalkBack, and the web button in a browser.
- 2026-12-27 10:24, at the owner's word: 1.12.0 (15) from e072b7e installed over both Dhadda Dev and the
  main app (arm64). Dev's database file unchanged and the trial's listener reconnected, but Autostart for
  Dhadda Dev reads "ignore" again, so a swipe would end the trial. Nothing opened or tapped by us.
- 2026-12-27: the S24 "crash" is Android removing the app ("rapid activity launch"), read from the
  phone's own log: refused notification permission was asked for again on every resume, 204 times in
  14 s. In the code since 1.3.1. Fixed in 1.12.1 (16): asked at the start and when a reminder is set or
  turned on, never on resume. Regression test `notification_ask_test` fails before (25, its stop), passes
  after. Also, from reading the code and without a phone test: renderer goes back to Impeller after a
  native crash on Skia; Link to PC stops at Android 15's 6-hour limit.
  Full suite: 1965 pass, 5 fail. Two are the date failures above. Three are time limits on a PC running
  at about 30% speed: `lan_seal_test` (stall under 100 ms; 193 ms alone), `lan_server_test` lockout and
  `sync_v2_store_test` 1k/5k (30 s limit). LAN and sync-engine code unchanged.
  With a 180 s limit the last two pass; `lan_seal_test` still needs a retry at normal speed.
  Analyzer: no errors, the one old warning. Debug and split release (arm64, armv7) builds pass; same
  signer, code 16. 1.12.0 symbols kept in `build/symbols-1.12.0`. Coverage: `docs/TESTING.md` section 13.
  `dart tool/build_embedded_web.dart --check` in `docs/RELEASE.md` fails: that bundle was archived.
  Not done: 1.12.1 on any phone but the S24.
- 2026-12-27 15:56, at the owner's word: 1.12.1 (16) installed over 1.12.0 on the S24 and opened by us. With
  notifications refused for good (Android answers in about 30 ms) it asked once per start, not again on
  7 returns from the home screen, and stayed open; no crash and no "rapid activity launch" in the log.
  The entries were not looked at.
- 2026-12-27, later: the two date failures are fixed in the tests only (`bs_ui_test`, `form_batch2_test`): the
  expected BS month follows today, and late in the month the reminder day is picked from next month. Both
  files pass (9/9). `lan_seal_test` passes at normal PC speed (62 ms stall, limit 100). Full suite not rerun.
  Before the 1.12.1 work, Autostart for Dhadda Dev on the Redmi was turned on again at the owner's word (it
  read "ignore" after the 1.12.0 install); the trial listener was connected. Not rechecked: phone not connected.
- 2026-12-27, evening: 4.3 (file import) planned and mocked, not approved, no app code. The eSewa layout was
  found in a public project, so no sample is needed to start; `.xls` read without a new package (throwaway
  script). Plan in `docs/PHASE4_CAPTURE_PLAN.md`, mock `build/mocks/file_import.html`.
- 2026-12-27, 22:15: the owner approved 4.3 and asked for SMS and Home changes; mocked together in
  `build/mocks/sms_details.html`, not approved, no app code. Trial, read over adb at 22:01: listener
  connected, but Autostart for Dhadda Dev read "ignore" again though it was set to allow over adb in the
  morning. Cause not known; left as it is, and the owner was asked to switch it on in the phone's Settings.
- 2026-12-27, night: GitHub builds had failed since 1.9.0 on one analyzer warning in
  `test_mock/screens_now_test.dart` (warnings fail CI), so tests and signing never ran. Now ignored on that
  line, with the reason. On an exported copy of 2440b75 with the fix: analyze exits 0, 1970 tests pass
  (Windows; not yet run on GitHub). Still needed for a tagged release: the four signing secrets, none set
  (RELEASE.md 3.3); v1.7.0 stopped only there. Nothing pushed.
- 2026-12-27, night: 1.13.0 (17) built on `feat/capture` at the owner's word ("Build it all"): file import
  (4.3), From SMS on Transaction details, the new account question with "Not sure", Select all beside Ready,
  the money bar opens History and Ledger, half ring by default. Two Sonnet workers built it, Opus reviewed.
  Fixed in review: rows of one statement could pair up as a move between own accounts; "Exam fee" was read
  as a bank charge; the "already added" count also showed for SMS.
  Full suite: 2040 pass, 1 fail (`lan_seal_test`, a time limit, 243 ms under load; alone it passes, 30 ms).
  Debug and release builds (arm64) pass; analyzer: no errors or warnings. Not installed anywhere.
  Web tests pass. Details, "What was this?" and the question sheet were rendered and match the mock.
  5,000-row eSewa-shaped file: read in 0.8 s, sorted in 0.3 to 0.7 s, on the PC.
  Not done: nothing tried on a phone (file picker, `readAt`, long files); no real eSewa statement; the web's
  money figures open nothing (web pending). The Ledger list shows loans of every account while "To receive"
  and Home's Lent out count the current one: older than this release, left as it is.
- 2026-12-27 23:15, at the owner's word: 1.13.0 (17) installed over 1.12.0 on the Redmi, both apps; first-install
  dates unchanged, so data was kept. Not opened by us. The trial listener is still allowed; Autostart for
  Dhadda Dev reads "ignore".
- 2026-12-27, late: the owner reported What's new lagging on open and close. Cause by reading the code: a
  full-screen blur redrawn every frame, plus fades inside a fade. Blur removed (scrim only, like the sheets);
  the entrance is 250 ms. The bottom bar's glass is now flat while any route covers it. 2043 tests pass,
  arm64 profile build passes. NOT measured on a phone: the owner was using it. Ready to run:
  `integration_test/popup_perf_test.dart`. Nothing pushed.
- In-app updates (GitHub Releases, for friends testing builds): mock `build/mocks/update_popup.html`, second
  round, not approved, no app code. The update shows on the What's new card and downloads there; Settings has
  only a dot on the "Dhadda 1.x" row; the off switch sits in Privacy. The four signing secrets are on GitHub.
- In-app updates, third mock round (same file), at the owner's word: BitChord's size, seen on the Redmi and in
  its public code (270dp card; ideas only, its code is GPL). Both cards shrink. After "Download now" the card
  closes and a ring in the header shows progress on every tab; "Update ready · Install" when done. Not
  approved, no app code. To check when building: the ring beside long month titles on Home.
- Watched BitChord download on the Redmi: its header ring (26dp) shows the percentage inside and its card stays
  open. The mock's ring now shows the percentage too; Dhadda's card still closes by itself, as the owner asked.
- 2026-12-28, at the owner's word ("Build it"): in-app updates built, 1.14.0 (18): small notice card for What's new
  and Software update, header ring, About dot, Privacy switch, download with resume and checks, release workflow.
  Tried end to end on the PC's emulator (Android 15) with a local stand-in for GitHub: card, download with
  the line dropped half way (resumed), permission, Android's installer, 18 to 19 over the old copy, setup kept.
  A file Android would refuse was refused. Scrolling History on the emulator: 13.4 fps idle, 13.7 during a
  download (software drawing: only the comparison means anything).
  Found while trying: a release whose `lib/version.dart` was not raised would offer itself forever;
  `tool/update_manifest.dart` now stops such a release.
  Not done: nothing on the Redmi (`integration_test/update_perf_test.dart` and `popup_perf_test.dart` are ready
  to run there); HyperOS's installer untried; the changed GitHub workflow has never run.
  Checks: 2081 tests pass, debug build passes and has no updater; signed arm64 release (31 MB) has the
  updater, version code 18 and the release certificate. Nothing pushed.
- 2026-12-28, at the owner's word ("Implement the carry on back animation", "Build all of it"), 1.15.0 (19):
  taps that open History or Ledger are carried and Back returns (`TabCarry`); Today, Daily rhythm and
  Forecast redesigned; Coming up, Goals and To settle added; "Stack small cards"; the forecast rule fixed on
  Home and in Insights. Mocks approved first: `build/mocks/history_motion.html`, `build/mocks/home_stack.html`.
  Ideas for the new cards came from looking at PennyWise on the owner's phone; none of its code or look is used.
  After trying it the owner had every glow removed from the carry, both ways. What's new still lagged when
  opened from Settings: the card now moves as one picture drawn on its first frame, and its mini phones are
  still. The fly was not smooth in dark mode: the screen went empty (black) between the pages, History's
  slow first frame fell inside the motion, and texts were laid out on every frame. Now the new page is there
  from the start, the old one fades off it as one picture, texts fly as pictures, totals do not roll.
  Full suite 2105 pass.
  Not done: nothing measured on the Redmi yet (`carry_perf_test.dart` now covers the carry, the stack and
  What's new; the owner has to tap Install for the bench app).
- 2026-12-28, later, at the owner's word ("As in the mock for now", `build/mocks/stack_clean.html`): the stack is
  one flat card with dots that fade, a hold opens Edit stack, and Edit home has one "Card stack" row in place of
  the switch. Which cards are in it is saved per card; the old switch is carried over. Also at the owner's word,
  the totals roll again during the fly, now drawing only the digits that change.
  `scroll_consistency_test.dart` failed soon after midnight, on the commit before too: with few rows "today" its
  finger landed on a date heading. It now gives today enough rows at any hour. Nothing was wrong with scrolling.
  Checks: 2112 tests pass, debug and profile builds pass, 1.15.0 installed on Dhadda Dev.
- 2026-12-28, measured on the Redmi Note 13 (120 Hz, `carry_perf_test.dart`, made-up entries, Skia, which is
  what Dhadda uses on that phone). Frames a second / raster average / raster p90: Home to History and back
  106 / 5.6 / 7.0 ms, the same in dark mode 110 / 5.0 / 6.1, stack swipe 111 / 8.3 / 10.1, What's new 117 / 4.4 /
  6.5, Insights to History 112 / 5.0 / 5.9. The longest frames (30 to 45 ms) are mostly where a trip starts,
  while the carry's clock waits; inside a motion late frames are mostly 12 to 25 ms. Nothing changed after it.
  On Impeller the same trip is 45 to 49 fps (20 to 22 ms raster): what a first launch on such a phone gets until
  `RendererPolicy` has measured enough. There is no measurement from before the rework to compare with.
  Force the renderer with `am start ... --ez enable-impeller false`.
- 2026-12-28, at the owner's word ("install and do the github thing"), for 1.14.0: the signed arm64 release was
  installed on the Redmi over 1.13.0 (data kept), and `feat/capture` was pushed up to 95f4504 after the secret
  scan. GitHub's trial build passed (tests, picture checks, web, Android):
  https://github.com/hitmanbinod/Dhadda/actions/runs/52154708093.
  Still never run: the workflow's signing, split-file and release steps, which only run on a `v*` tag. Nothing is
  published; GitHub's latest release is still 1.9.0. The 1.15.0 commits are not pushed.
- 2026-12-28, at the owner's word ("Speed test first"), 1.15.0 on the Redmi Note 13 (120 Hz, Skia, made-up entries),
  frames a second / raster average / raster p90. Flinging History (`update_perf_test.dart`): idle 108 / 5.0 / 5.9 ms,
  while an update downloads 110 / 5.0 / 5.8, so a download costs nothing you can see. `carry_perf_test.dart` again,
  a second run that agrees with the one above: 108, dark 108, stack 111, What's new 116, Insights 112.
  The same on Impeller (first launch on a new install): History 50 idle and 50 downloading; carry 57, dark 67,
  stack 46, What's new 58, Insights 70. Still slowest on Skia: single frames of 30 to 98 ms, mostly at the start of a trip.
  No app code changed. `com.dhadda.expense.bench` is left installed on the phone.
- 2026-12-28, at the owner's word ("Publish 1.15.0"): `feat/capture` fast-forwarded into `master` (08d3bc1), tagged
  v1.15.0, published: https://github.com/hitmanbinod/Dhadda/releases/tag/v1.15.0. First run of the signing, split-file
  and release steps: all passed (27 minutes or less). All four APKs carry the release certificate; GitHub's digests
  match SHA256SUMS. 1.15.0 also brings everything since 1.9.0.
  Found: `api.github.com` answers 60 anonymous questions an hour per internet address, and the owner's was used up,
  so a check there gets a 403 until the hour is over. The app stays quiet and asks again at the next opening. People
  behind one shared address could miss updates for a while. `github.com/.../releases/latest/download/update.json`
  and `SHA256SUMS` are plain downloads and answered at the same moment; the app does not use them yet.
  A copy that already checked today asks again after a day, or at once after switching Updates off and on in
  Settings > Private by design. On the Redmi, 1.14.0 showed no card
  while that limit was used up (updater present, switch on). At the owner's word 1.15.0 was then installed by hand,
  the published file, data kept. Still untested: an in-app update on a real phone; it needs a version above 1.15.0.
- 2026-12-28, at the owner's word ("Fix it"): the update check reads the latest release's `update.json` as a plain
  download instead of asking `api.github.com`; `tool/update_manifest.dart` now lists each APK's name, size and
  SHA-256 in it. The app builds the link itself, so the file cannot point elsewhere. Tried against GitHub while the
  API had 0 of 60 questions left: `update.json` 200, a resumed APK request 206. The published 1.15.0 `update.json`
  has no file list, so the new check says "nothing newer" there; the next release is the first it can find.
  Checks: 2114 tests pass, debug build passes and has no updater. Not tried in the app on a phone or emulator;
  the workflow's new `update.json` runs first on the next tag. Version not raised, nothing pushed.
- 2026-12-28, at the owner's word ("Publish 1.15.1"): version raised to 1.15.1 (20), What's new leads with the
  update fix. Release result: see the next entry.
- 2026-12-28, at the owner's word ("Build it"), from the approved mock: Home's Spending calendar card, version
  1.16.0 (21). New `lib/month_dots.dart`, `lib/widgets/home_calendar.dart`, `test/home_calendar_test.dart`;
  `GlanceData.whole` and an openable `CardStack` for it. Beside the mock: at the owner's word the
  month has 60% of the closed card, the words 40%; the figure uses the app's own rolling
  digits, date ranges the app's "Nov 1 – 7", an empty week says "Nothing spent yet", and the line in Edit stack
  is the week's total like the other cards. "N entries" counts everything History lists that day, income too.
  Found by its own test: following the opening with `jumpTo` made Home's top bar snap back; it is one scroll now.
  Checks: 2138 tests pass, analyze clean, debug build passes. Not pushed.
- 2026-12-28, 1.15.1 published (https://github.com/hitmanbinod/Dhadda/releases/tag/v1.15.1; `master` and the tag are
  936bc8f): four APKs with the release certificate, checksums match, and the app's new check, run against the live
  release, picks the right file for each phone type. **First in-app update on a real phone:** the Redmi went from
  1.15.0 to 1.15.1 from its own card through HyperOS's installer, entries kept. The card had not come up by itself:
  that day's one check was made before 1.15.1 was out.
- 2026-12-28, at the owner's word ("Add both"), for 1.16.0: the update check runs at most every four hours (was a
  day; the Privacy page says so) and the update card gives the full version. What's new keeps its three calendar rows.
  Checks: update and privacy tests pass, debug build passes; the full suite ran just before, on b0ea4ef. Not pushed.
  Owner's rule from today: a release build that goes out to users is approved by them first, and updates are not
  pushed time and again.
- 2026-12-28, redesign of Home and the app's look: plan and mock only, no app code changed. The owner finds Home
  "vibecoded" and wants the app to look made by professional designers, with no change to how it works. Research,
  measurements (25 text sizes, 17 corner sizes, expense red in 52 places) and the proposal are in
  `build/mocks/home_redesign.html` (git-ignored; the owner has it as a private page too).
  Waiting for the owner: Spent as the main figure, a solid bottom bar, quiet icon colours in lists, Google Sans
  built in, less motion. The solid bar and the motion reverse earlier approvals, so build neither without a yes.
  Found on the way, not fixed: the drawing helper `test_mock/screens_now_test.dart` fails on "Insights now" because it
  looks for "Customize insights"; that row has said "Edit insights" since 51ca075.
- 2026-12-28, at the owner's word ("Build it"), from the approved mock (`build/mocks/spend_calendar_inplace.html`):
  the Spending calendar opens at the same height with two months side by side, in place of a month that grew
  taller. Gone with it: the page scrolling along, the close arrow and the stack's growing frame. Owner's words on
  the look: dates inside the circles and faint, today's ring subtle, small dates, more space between days.
  Checks: 2132 tests pass, analyze clean, debug build passes. Not pushed.
- 2026-12-28, at the owner's word ("push and release"): 1.16.0 (21) published
  (https://github.com/hitmanbinod/Dhadda/releases/tag/v1.16.0; `master` and the tag are 9ecae05). Secret scan clean, CI
  green, checksums match, all four APKs carry the release certificate. Installed over 1.15.1 on the Redmi by adb,
  at the owner's word; first install date unchanged. Not opened there by hand yet.
- 2026-12-29, full visual redesign, design only (no app code touched): the owner asked for a completely new look with
  the same features, using nothing from the current system. Doop canvas "Dhadda redesign"
  (https://doop.design/c/VGi2TEaT4V). Page "Current system (reference only)" records today's design. Page "New
  directions (pick one)" has Home in three looks, each light, dark and a parts sheet: A Cover (red account-book cover,
  Anek), B Marigold (yellow, soft tiles, Baloo 2 and Mukta), C Grid (black and white, IBM Plex Sans). Set aside
  by the owner the same day (next entry), so build none of them.
- 2026-12-29, refine instead of replace, design only (no app code touched): the owner prefers the current design and
  wants it fine-tuned on professional design principles. Same Doop canvas, first page "Home, now and refined": today's
  Home beside the refined one, dark and light, the reasons, and the rules (six text sizes 12/14/16/20/28/64, weights
  400/500/700, corners 12/20/round, gaps 4/8/12/16/20/32, red only when something needs attention, one row style).
  The owner then picked "Go further", so a bolder Home now sits beside today's: larger balance, Safe to spend as the one
  accent-tinted card, no card outlines or row dividers, and the whole half ring visible on the first screen. The first
  refinement is kept below it. Owner's changes, all drawn: the half ring stays at today's size (radius 154, 50 thick);
  soft tinted icons, not solid tiles; the date smaller (20); the money bar centred and coloured as today (Spent red,
  Income green); रू at the same size as the balance; the greeting above the name. Waiting for the owner's word on this
  version. Then the same rules go to History, Insights, Ledger, Add, Settings and the computer page; the other tabs'
  titles need to match Home's smaller date. Build nothing before the owner approves the final design.
- 2026-12-29, Home round two, design only (no app code touched). This replaces the date size and money bar colours in the
  entry above. Money bar: every amount in the main text colour, at the owner's word. New page "Home, every card": all
  the small cards, the opened calendar, the review card, By category as a bar and with a slice tapped, an opened event,
  Safe to spend over plan and with no plan, and first use, each now beside refined, dark and light. Card figures 28,
  details 14, red only for over budget, below zero, late and delete. New page "Header while scrolling": one header for
  Home, History, Insights and Ledger, title 28 at rest and 20 scrolled (today 38 and 21), rising 56 over 56 of scroll,
  buttons still, Home's greeting fading first; a moving demo and light stills. The other three tabs are sketches there.
  Waiting for the owner's word on Home. Still to check: the accent picker's other colours on these rules.
- 2026-12-29, Home round three, design only (no app code touched). The owner found the last version still plain and
  unpolished, and asked for Spent and Income in colour again (red, green; Lent out in the main text colour), cards
  redesigned after looking at other finance apps (Dribbble, Copilot Money), and a canvas holding only today's design and
  the new one. This replaces the all-white money bar and the card look in the entry above; the shared scrolling header
  stays. New look: one deep green card for the balance and money bar; titles inside the cards; corners 24, padding 20;
  small cards all 240 high; and each card with its own picture: Safe to spend a tick gauge, Today a ring, Daily rhythm
  bars with the average line, Forecast a line against the plan, Coming up a 14-day strip, Goals a slab that fills, To
  settle two tiles and the people's initials, the calendar shaded squares, Budgets a ring round each icon. The half ring
  stays at today's size.
  The Doop canvas (https://doop.design/c/VGi2TEaT4V) now has "Current", "New design" and "Components" only. Deleted at
  the owner's word: the three set-aside directions, the earlier refinements, the header page, the old reference page,
  the notes, and 33 unused components. The pages named in the entries above are therefore gone.
  Waiting for the owner's word on Home. Still to check: the other accent colours, above all on the balance card.
- 2026-12-29, Home round four, design only (no app code touched). At the owner's word: Budgets goes back to today's layout
  (tile, name, share, full-width bar in the category's colour; the rings are gone), and Google Sans is the default font.
  Both are in the Doop "New design" page; the "Current" frames keep Roboto. The owner also plans to revamp Appearance:
  a choice of fonts, and themes that change the whole look. Not drawn yet.
  Found while checking: the dark surfaces are always green-tinted, whatever the accent, and a fresh install's accent is
  Ocean (blue); page to card is only 1.08:1; `text3` (#5F6E6A) is 3.3:1 on a card, under the 4.5:1 for small text.
  Google Sans is under the open font licence, has the Devanagari रू and even-width figures; about 730 KB compressed for
  each weight, before trimming. The mock is drawn in teal, not Ocean.
- 2026-12-29, themes, design only (no app code touched). At the owner's word, a "Themes" page in the same Doop canvas shows Home
  and a new Appearance page in four themes, dark and light: Ledger (default, today's look with clearer cards and stronger
  money colours), Midnight (black or white, outlines), Paper (warm, rounder), Graphite (neutral, small corners). Ledger is
  also drawn in Ocean, today's default accent (approximate Material tones, not taken from the app).
  Appearance holds Theme, Light/Auto/Dark, Accent colour (new "From theme" value), Match wallpaper and Font: Google Sans,
  the phone's own font, Nunito, Source Serif 4. All four samples keep even-width figures and show रू (the last two through
  a Noto Devanagari fallback, which would have to be bundled too).
  Text on cards, buttons and the balance card was checked at 4.5:1 or more in every theme.
  Not drawn yet: the optional Home cards in Midnight, Paper and Graphite, the other tabs, widgets and the computer page.
  To settle before code: an accent the user already chose must be kept when themes arrive; corner sizes are constants today.
- 2026-12-29, four more themes and pure black, design only (no app code touched). At the owner's word Ledger, Midnight, Paper
  and Graphite all stay, and four themes from 2027 trend colours join them, toned down: Tide (blue-green, Pantone's Aqua
  Splash), Indigo (WGSN Luminous Blue; corners 16, outlines), Moss (WGSN Meadowland Green; flat), Plum (WGSN Peaceful
  Lilac; corners 28). Russet and clay were left out: too close to the red used for warnings.
  Pure black is one switch under Light / Auto / Dark, off by default, dark mode only, for every theme: page #000, cards at
  58% of the theme's card colour with a faint outline, balance card and accent unchanged. Midnight is already pure black,
  so its switch shows on and dimmed. Make no battery claim in the app: no solid source was found.
  The Doop "Themes" page now has Home for all eight in dark, pure black and light, and Appearance for all eight in dark and
  light. Text checked at 4.5:1 or more in the new themes. Doop allows eight token themes, all used, so the four new
  palettes live in the frames and in the "App Appearance" component, not in the tokens.
  Not drawn yet: the other tabs, widgets, the computer page, and the optional Home cards outside Ledger.
  Before code: the app's theme cache is keyed on accent and brightness, so it must also take the theme and the black switch.
- 2026-12-29, the new look, built (branch feat/capture; not released, not pushed). From the Doop pages "New design" and
  "Themes": Home with its optional cards, eight themes with a Pure black option, and Appearance as a page of its own.
  - Themes live in `design/tokens.json` (`themes`) and are generated into `lib/theme/looks.g.dart`. `AppColors` has the
    colours, `AppShape` the corners; both are theme extensions, so other tabs follow without knowing the theme.
    `AppTheme.build` caches on accent, brightness, theme, pure black and font.
  - Accent on update: a stored accent other than Ocean, or Match wallpaper, is kept as the user's own. Ocean was the
    untouched default and cannot be told apart from a picked Ocean, so it becomes "From theme".
  - A picked accent or a wallpaper colour is nudged until every text on it, on its tint and on the balance card reaches
    4.5:1. `test/looks_contrast_test.dart` checks all themes, modes, presets and a wheel of wallpaper colours. It found
    the balance card's red at 3.7:1 with green and yellow accents, and dates on the calendar's deepest squares at 3.6:1
    in Graphite; both fixed. Insights' calendar had the same flaw on one tint; fixed too.
  - Fonts: Google Sans, Nunito, Source Serif 4 as local files with their licences. They take 0.88 MB in the APK. Debug arm64
    166,763,698 to 166,865,447 bytes; a release was not built, expect about 0.9 MB more there.
  - Tests: `test/appearance_test.dart` (settings, upgrade, backup), `test/home_looks_test.dart` (every theme and mode at
    1.6x text on 360dp, other screens in three themes; `--dart-define=SHOTS=<folder>` writes pictures). Older tests that
    held the old sizes were updated and the 16 golden pictures redrawn after a look at each.
  - Seen on test pictures, not on a phone. Not done: History, Insights, Ledger, Add and Plan keep their layout until
    they are drawn; home-screen widgets and the computer page keep the old look (`design/PARITY.md`, web pending).
  - Left alone: `lent_screen.dart` has an `AnimatedSize` that gets a zero duration under reduced motion; the same pattern
    threw in the event card while testing.
- 2026-12-29, Ledger from green to Ocean blue, at the owner's word ("stop using the green as default color"). Only Ledger's
  own colours changed in `design/tokens.json`; its id, corners and place as the default stay. The older `colors` block (the
  computer page and the exported report), the home-screen widgets' greys and the page's browser bar colour lost their green
  tint too. Income green, saved category, event and account colours, and the launcher icons are as they were.
  15 golden pictures redrawn; the differences are the greys.
- 2026-12-29, Ledger: opening a loan no longer runs a zero-length size animation when animations are turned off
  (`lent_screen.dart`, test in `test/ledger_states_test.dart`). Only that test file and the analyzer on both files were run;
  no build, not on the phone.
- Other tabs mocked in Doop (History, Insights, Ledger, Add), default theme changed from green to Ocean blue, Bars calendar
  chosen, Insights summary card pale in light. (From the session that drew them.)
- 2026-12-30, History, Insights and Ledger built from that page. Looks only: no feature, setting or saved value changed.
  - Shared: `HeroCard.bar` with one new colour per theme (`barTint`), `PairBar`, `AppCard.rows`, `TitledCard.link`,
    `StatStrip.onBar`; segmented tabs, filter chips, empty states, tonal buttons, share rows and charts restyled in place, so
    group pages, QR cards, Plan and the month in review follow.
  - **Add expense and Add income keep their layout**, at the owner's word ("like current build for now. we need to tune and
    refine it later on"). Measured against the last commit at 360 and 393dp and at 1.6x text: nothing moved but the inside of
    the Expense/Income switch, by about 1dp. The mock's new Add layout waits.
  - Differs from the drawing: menus keep "no tick, no pill"; lines the app already had stay (the change under a category,
    "Highest spend", a loan's year); the selecting bar keeps its height; an event-only day has no title.
  - Tests: `test/tabs_looks_test.dart` (the three tabs in every theme, light, dark and black, and at 1.6x text). Older tests that
    held the old sizes were updated, 8 golden pictures redrawn after a look at each.
  - Not done: Plan has no drawing yet; the computer page keeps the old look (`design/PARITY.md`).
- 2026-12-30, after the owner tried that build on the phone, and approved from pictures:
  - Today skipped spending in a category without a budget (plan of category budgets) and bills. It now counts everything
    spent today; the plan only sets the ring's words. Tests in `test/home_glance_test.dart`.
  - Menus follow the drawing after all: one `MenuSurface`, chosen row tinted and ticked, 20dp from the edges.
  - Income green, spending plain, red only for a warning (rule and reason in `docs/DESIGN_SYSTEM.md`). Loans follow it.
    Add keeps its layout; only the red of its amount and switch went.
  - Insights: summary card without the money bar, Income and Net under Cash flow, How you pay as one bar and rows.
  - Not done: the computer page keeps its colours and menus (`design/PARITY.md`).
- 2026-12-30, colours, first Home, Welcome (approved by the owner on a Doop canvas, "Dhadda: colours, first Home, Welcome"):
  - One red and one green for all eight themes; then, on the owner's board "Less red and green", most uses went: amounts,
    money bars, comparisons, lists and charts are ink or the theme's own colour (rule in `docs/DESIGN_SYSTEM.md`).
  - New installs start with a clean Home; Welcome redrawn; Today's list keeps one text size.
  - Same rule applied where the board showed nothing: groups, bills, goals, plan bar, scanned messages, the shared report.
  - Not done: Add keeps its green for Income (its redesign waits); category colours stay as the user chose them; the
    computer page keeps its colours.
- 2026-12-30, receipts in backups (at the owner's word, from a picture of another app's "Include receipts" switch):
  - Settings > Backup > Include receipts, on by default. Photos travel as a `receipts` list in the same JSON, so no new
    dependency and older versions still read the file. Encrypting and reading run off the UI thread.
  - A photo that cannot be read stops the export and says so, instead of leaving it out. Dhadda has no PDF receipts, so
    the row speaks of photos only.
  - Tests: `test/backup_receipts_test.dart`, one more in `test/settings_regroup_test.dart`; the backup, receipt, sync and
    Settings tests were run. No build and not on the phone here: left to the session that builds the new look.
- 2026-12-30, Export backup saves to a folder: Android's Save screen through `BackupBridge.kt` (own code, as file_picker
  does not empty a file it overwrites). Also: the old Events migration no longer touches a new install's Home.
  Next: auto backup, picture first.
- 2026-12-30, Auto backup, as in the approved picture: the switch and Backup folder row in Settings, `auto_backup.dart`,
  `BackupFolder.kt`, `test/auto_backup_test.dart`. Checked on the owner's phone
  at their request: folder screen, first save, nothing saved without a change, today's file replaced, newest 7 kept, a
  file not on the list left alone, missing folder told and recovered, Export backup on the Save screen. Not tried on a
  phone: receipts in the file, a full phone, importing an auto backup.
- 2026-12-30, Money bars: Spent red and Income green again (Home, History, period review, groups), at the owner's word.
- 2026-12-31, Add page, version E of the owner's Doop board: order changed (Note and Merchant after Category, receipt last),
  `PaymentBar` replaces the payment tiles (Add and the bill sheet), `DetailGrid`, `ChoiceGrid` five by two at 64dp
  (Add, group expense, New / Edit group, category picker), recent merchants listed once Merchant is tapped (the owner's correction of the pills on its line), last payment method
  remembered per type on the phone. Tests: `test/add_page_test.dart`; the two History goldens follow the money bar colours of 30 Dec. Not done: the computer page.
- 2026-12-31, new icon set, chosen by the owner from mocks and a pick-your-own page (their swaps: droplets, e-bike, film slate,
  basketball, and a modern phone drawn for Dhadda; "tiles keep each theme's own corners"):
  - MingCute drawings (Apache 2.0, in Settings > Licences) in our own 80 KB font, `scripts/build_icon_font.py` from `design/icons`.
    No new package. Things solid, actions thin lines, the open tab solid. Rules in `docs/DESIGN_SYSTEM.md` under "Icons".
  - Saved icons, emoji and colours are untouched: only the drawing changes, at the last moment. Guards in `test/app_icons_test.dart`.
  - Icons that show another picture than before: farming (leaf), plumbing (shower), cooking gas (flame), elderly care (heart in
    hand), property (building), pharmacy (prescription). "All Accounts" is the same tray, now solid.
  - Dark themes lift a deep icon colour to 4.5:1 (was 3:1). A 40dp tile holds a 22dp icon, a 32dp tile 20dp.
  - The computer page draws from the same font. The five `nav_*.svg` files are gone. 14 test pictures redrawn after a look.
  - Not changed: the launcher icon, the home-screen widgets (letters and charts), the long-press shortcuts.
- 2026-12-31, the owner's own release app updated to the new design (asked by the owner; their phone only, nothing pushed,
  tagged or published):
  - Checkpoint first: the installed APK, byte for byte the published v1.16.0 arm64 file (9ecae05), is in
    `Desktop\Dhadda-checkpoints\1.16.0-2026-12-31` with its hash and restore command. The owner confirmed a data export.
  - Built from 3eff8b7, version left at 1.16.0 (21) so the checkpoint installs back over it. Database version is 17 in both;
    new settings are additions the old build ignores. Same certificate and permissions, red icon.
  - Icon trimming in the release build checked: all 319 Dhadda drawings kept, and every `Icons.*` that `lib` names.
  - Installed with `adb install -r`: first install date unchanged. Not yet opened by the owner when this was written.
  - Two different builds now carry 1.16.0 (21). The updater offers only a higher version, and What's new stays quiet, so
    the next published version needs a new number and new notes. Analyzer: one warning, an unused import in
    `test/theme_shared_test.dart`, from before this session.
- 2026-12-31, from the owner's notes on the new look (picture approved with "Build it"), version 1.17.0 (22):
  - Backup on its own page; Home's balance card keeps the theme's colour with any accent; balance, the comparison line,
    entries and History's Net red and green as in 1.16.0; no day total for a day with one entry; the accent choices
    on the Appearance page with an own colour picker (the old package failed without its translations). Insights and
    Ledger rows stay ink. On the computer page only the comparison is coloured: the rest is "web pending" in PARITY.
  - Removed: `fl_chart`, `flex_color_picker`, `wakelock_plus`, `glass.dart`, `accent_sheet.dart`, `category_palette.dart` and
    unused members. Parked code only tests reach was left (`docs/DEAD_CODE.md` 4b).
  - Speed, on the Redmi, profile builds, Skia, the same dense data and script as v1.16.0 (slow = over 8.3 ms): Home
    21% to 7%, tabs worst 40 to 13 ms, Insights 67-103 to 47-60 slow frames, Add, Settings and Ledger level or better. History:
    less drawing per frame (5.0 to 4.3 ms) and as many slow frames, but 0-8 over 16.7 ms against 0-2, in one slow
    drag of some runs, with the frame waiting for the screen. Not solved.
    What did it: `CardShadow` (a mesh, no live blur), layers for Home's cards, the top bar, `PinnedStrip` and the pinned
    figures, remembered text widths, and no fade for Insights cards that a scroll brings in.
  - Opening: about 690 ms before (release build, process dropped by Android). In the .dev build 1,042 to about 880 ms, first
    raster 110 to 40 ms. Home was laid out once before Android had made the window, on the thread that makes it; the
    bar's blur was in the first picture; the hidden tabs and the widgets' repaint ran during Home's entrance. Also
    `baseline-prof.txt` for our own startup code. Release builds side by side, empty Home, 9 starts each, median: 1.16.0
    685 ms, 1.17.0 540 ms. Measure with `am kill`, not `am force-stop`: that makes
    Android repaint every home-screen widget during the start.
  - "Restore a backup" on Welcome and "Got it" on What's new were in monospace since the new look: `inFont` was called
    above the page's Scaffold, where Flutter's fallback style is. `inFont` now takes the theme's font there.
  - Found, not changed: Tide's own light accent on a tonal button reads 4.20 on the page (4.5 wanted). The runbook's
    `build_embedded_web.dart --check` fails since that bundle was archived (39d8ca9); no release needs it.
- 2026-12-31, the owner's UI notes before 1.17.0 goes out (mock on Doop, approved with "no capsule, slightly smaller avatar"):
  - Header: `CollapsingTopBar` lost `restEnd`/`end` (Home's dots hung 8dp past the edge and turned into the avatar). Without a
    `header` it is one 56dp row. History's search row and Insights' tabs now tuck from offset 0, and they alone settle
    there (`AppScreen.settles: false`), so two snaps never pull at once.
  - QR: `qr_brightness.dart` and its channel are gone. Reopening had two causes: the viewer stayed on the stack, and a
    relaunch from Recents replayed the SHOW_QR intent.
  - `ChoiceFace` gives the name two lines of room, so the glyphs in a row stay level.
  - Categories migrate in `_ensureDefaultCategories`, once, with a rev bump so linked devices follow.
  - Someone who had made their own "Entertainment" or "Education" category keeps getting it from the guesser, ahead of the new
    default (`_later` in `category_guess.dart`).
  - Computer page: a category name takes two lines (`tiles.css`), seen in the dev server with "Food & Drinks".
  - Profile photo: the sheet's scroll and drag-to-close beat `InteractiveViewer` for the touch, the image was cropped
    before it could be moved, and the slider zoomed around the corner. `AvatarPhotoFrame` + `_PhotoGesture` replace it;
    a saved framing from an older version still opens as it was. A photo whose original Android has cleared from the
    picker's cache goes on from the saved circle.
  - Category pager: pages touched mid swipe and left 20dp early. The pager is now screen wide.
  - `TopBarAction`'s circle was drawn at 48dp, not 40dp (tight constraints); seen on the QR page's round buttons.
  - Checked on the Redmi (profile build, dark and light): the four headers at rest and scrolled, QR cards, copy, no
    brightness change, reopening from the icon and from Recents after the process was killed, shortcut icons, photo
    editor, category swipe. Test cards and pictures removed again.
  - Checks: analyze no errors or warnings, full suite and debug arm64 build pass, tokens in sync.
- 2026-12-31, 1.17.0 released from `91e3460` (tag `v1.17.0`), after the owner's phone test:
  - GitHub's checks passed on master and on the tag, 2267 tests on Linux included, so the icon font fix in `3ed6d9d` holds there.
  - Checked on the published files: checksums, release certificate and version code 22 on all four APKs; `v1.17.0` is latest.
  - The owner's red app was updated in place over USB from 1.16.0 (21) with the published arm64 APK and opens without errors.
- 2026-12-31, payment notifications (4.2), everything but the Android listener. Not pushed, version still 1.17.0:
  - Reader in `3832b5c`, 88 made-up samples. Review caught a wrong rule: any wallet message with "your ... bank" was own
    money, so "paid to X from your HDFC Bank" would have gone missing as spending. Fixed, with samples.
  - Automatic tracking page, its sheets, the "Spent or received?" question, a category from a row's icon. Compared
    with the approved pictures by drawing the real screens in a test.
  - Weak: most messages that are not in English are asked, without a shop; only eSewa's and Google Wallet's wordings are
    known, the rest is made up.
  - The trial code in `android/app/src/debug` stays until the real listener replaces it.
  - Still to do: listener and storage, the step for Android's restricted settings, privacy text, What's new, version.
  - Checks: full suite 2328 passed, analyze no errors or warnings, arm64 debug build passes, tokens in sync. Not tried on a phone.
- 2026-12-31, main tab headers move as in 1.16.0 again (owner's request). Not pushed, version still 1.17.0:
  - `CollapsingTopBar`: every tab is 112dp at rest and 56dp scrolled, title 28 to 20sp over 56dp. `inlineTitleRange`,
    `AppScreen.settles` and `rangeOf` from `bccbe0d` are gone. History's search row and Insights' tabs tuck from
    `collapseRange`, where the bar's own snap ends.
  - Home's dots and avatar (`restEnd`, `scrolledEnd`) share one place 52dp wide, so the account switch stands still,
    in the other tabs' column. It is 4dp further from the dots than in 1.17.0.
  - The bar's height is now the sliver's own sum. Worked out from the progress it could be a rounding error short, and
    Flutter's layout check failed in debug at some offsets (found by the half-scroll test on a snap frame).
  - Loading placeholders use `LoadingTitle`; Home's cards sat 4dp too high in its placeholder.
  - New `test/header_collapse_test.dart`; five tests got their header parts from before `bccbe0d` back; the History
    goldens are redrawn (page 56dp lower).
  - Checks: full suite run once in two halves, three failures: the two goldens above, and `auto_backup_test` "Settings: the
    switch, the folder and a problem", which passed three times on its own right after (timing under load). Analyze no errors or
    warnings, arm64 debug build passes, tokens in sync. All four headers looked at in pictures drawn by a test.
  - Still to do: not tried on a phone. Feel (56dp against 1.16.0's 100dp) and smoothness need a profile build.
- 2026-12-31, the step for Android's locked notification access (4.2), Dart side. Not pushed, version still 1.17.0:
  - `showAccessBlockedSheet`, shown only when access is still off after Android's page. The built sheet is the same as the
    approved picture, pixel for pixel, drawn in a test.
  - Found while checking: with a PIN the lock closes the page on the way out, so the step would never have shown. It now
    comes when the page is next opened (`payApps.givingAccess`).
  - Still to do: listener and storage with `openAppInfo` and `lockable`, privacy text, What's new, version. The
    place of "Allow restricted settings" on HyperOS is not confirmed.
  - Checks: full suite 2337 passed, 1 skipped; analyze no errors or warnings; arm64 debug build passes; tokens in sync.
    Not installed: Dhadda Dev is running the trial. At 22:10 its listener was running, restarted by Android at about 22:05.
- 2026-12-31, the header of `427da19` tried on the Redmi in Dhadda Bench (profile build, its own sample data):
  - All four tabs, dark and light, slow and fast, both ways: a half scroll always settles to one end, a held finger is
    followed evenly, the avatar opens the same menu as the dots.
  - Smoothness: 115.8 to 118.8 of 120 frames a second on Skia, few slow frames. A new install starts on Impeller,
    about 50 to 68 there, so measure Skia.
  - The owner wanted 1.16.0's layout too, not only its movement: see the next entry.
- 2026-12-31, header laid out as in 1.16.0, cropping a QR card, editing a loan, menu text. Not pushed, version still 1.17.0:
  - Header: 164dp at rest over a 108dp range. Titles are 38sp with the actions on their line; Home's month stays 28sp, at
    the owner's word, under the greeting's row. Approved from a mock drawn with the real app.
  - Home's month ran under the buttons on narrow phones or with large text; it now shrinks to the room there is.
  - Yellow underline ("Expense" in the Category menu): menus open outside any `Material`. `MenuSurface` has its own now.
  - `PhotoCrop` is taken out of the profile photo's editor and shared with the QR card editor. QR crops are cut from the
    original pixels. A changed picture gets a new file name, because pictures are cached by path.
  - `ExpenseStore.updateLoan` and `AddLoanScreen(loan:)`, opened from an open loan. Web: pending, see PARITY.
  - Found, not fixed: Android's Back leaves the app while Home's menu is open (`AppPopupMenu` has no Back handling).
  - Checks: full suite run once, half by half; every failure was the old layout or row count in a test, updated and rerun,
    and `auto_backup_test` "Settings: the switch, the folder and a problem", which passes alone (timing under load).
    Analyze no errors or warnings, tokens in sync. All screens looked at in light and dark, drawn by a test.
  - Arm64 release and debug builds pass. At the owner's word the release build of `062c706` went onto the red app on the
    Redmi, as an update (same version, data kept); it opens without errors. Dhadda Dev was not touched. The new
    header's smoothness and cropping a real QR are not measured on the phone yet.
- 2026-12-31, corrections to that header, several pinned QR cards, crops that can be changed. Not pushed, version still 1.17.0:
  - Header: 136dp at rest over an 80dp range. Titles and Home's month are centred at 104dp, 20dp higher, so the month has
    22dp above and below it. Shown to the owner in pictures drawn by the app before the build.
  - Both sides of every top bar end on the 20dp edge (`TopBarTokens.iconEdge`, `titleOutdent`) and glyphs are 24dp apart.
    Pushed pages had back at 16dp and the last icon at 32dp. Entry details had its own copy of the bar; it uses
    `PageTopBar` now. Home's dots stand 8dp nearer the edge than in Dhadda Dev, to match.
  - Android's Back closes an open menu: `AppPopupMenu` is a `PopupRoute` instead of an overlay entry.
  - Home's menu says "Scan messages" again, at the owner's word. How SMS is read is unchanged.
  - QR: pinning one card no longer unpins the rest, and an open card swipes to the next. The original picture and the
    framing are kept beside a cropped one; cards cropped before this have no original.
  - Checks: full suite run once in two halves. Three failures, all the old header positions (the Plan columns and the two
    History pictures), updated and rerun. Analyze no errors or warnings, tokens in sync.
  - At the owner's word the arm64 release of `c14d2c2` went onto the red app on the Redmi as an update (23:40, same
    version, data kept); it opens without errors. Dhadda Dev was not touched. The owner is trying it; the header's
    smoothness and a real QR's crop are still not measured on the phone.
- 2027-01-01, payment notifications on the phone (4.2, 1.18.0+23). Not pushed, not installed:
  - The one-night trial passed; its code is replaced by `PaymentListener`, `PaymentStore` and `PaymentAppsBridge`. Privacy
    text, What's new, PARITY and PLAY_STORE updated.
  - eSewa's real message (greeting and sign-off) is read exactly. Nothing of the real messages is in the project.
  - Measured against PennyWise, see PHASE4_CAPTURE_PLAN 4.2. That found a crash in the reader which also affects bank SMS in
    1.17.0 (words in long remarks); fixed.
  - Eleven tests failed only because it was the 1st of January (entries "yesterday", fixed 2027 dates). Changed in the tests.
  - Checks: full suite in two halves, 2360 passed, 1 skipped; `photo_crop_test` "a saved card can be cropped" failed once under load
    (Windows still held the old file) and passes alone. Analyze no errors or warnings, tokens in sync, arm64 debug build passes.
  - Not checked: the new listener has not run on a phone; lists, repeats and ongoing notices are untested there, as is the
    Autostart reading and where HyperOS has "Allow restricted settings".
- 2027-01-01, groups and bill splitting redrawn (1.18.0). Not pushed, not installed:
  - Approved from a mock: group page without tabs, one-screen group expense form, split sheet (a blank shares the rest),
    settle sheet, Balances page, people in Edit group, + on Ledger > Groups. `group_settle_screen.dart` is gone. Stored data
    is unchanged.
  - The owner turned down a split option on the normal Add page. Ledger > Loans does not show group balances yet: decide
    after the new screens have been used. Spent still counts the full amount of a split bill.
  - What's new: "Easier groups" took the place of "Better QR cards" (three rows at most).
  - Checks: full suite 2377 passed, 1 skipped, 1 failed. The failure, `photo_crop_test` "a saved card can be cropped", is a
    fixed 0.3 s wait for a file: alone it passed 3 of 4 runs here and 4 of 4 on the previous commit. Analyze no errors or
    warnings, tokens in sync, arm64 debug build passes. Screens compared with the mock in light and dark, drawn by tests.
  - Not checked: the new screens on a phone, with its real keyboard.
- 2027-01-01, "Add another app" lists every app, and lists in notifications (4.2, 1.18.0):
  - The owner asked why an app that is missing can't be added. The sheet now lists every app that can be opened, with a search.
    Switching an app on also reads what it still shows. Privacy text and PLAY_STORE updated.
  - Made-up notifications on the Redmi (details in PHASE4_CAPTURE_PLAN 4.2): caught, also after the app was swiped away. A list
    titled "3 new messages" lost its payments; fixed.
  - History's search field is now the shared `SearchField`.
  - `photo_crop_test` and `auto_backup_test` waited a fixed time for a file and failed on a busy computer; they wait for the file.
  - Checks: full suite in two halves, 2379 passed, 1 skipped; those two failed there and pass since. Analyze no errors or warnings,
    tokens in sync.
  - On the Redmi (Dhadda Dev, `e3e1e3c`): the new list, lists in notifications, an app switched on while it shows a payment, and a
    group from creating to settling all work. Test entries removed.
  - GitHub's first run failed two tests: at 4 in the morning of the 1st their made-up entries left January almost empty.
    `synthetic` in `test_perf/ui_bench_test.dart` now always gives the current month at least 40 entries.
- 2027-01-01, group screens tested on the Redmi (Dhadda Dev), four fixes, for 1.18.0 at the owner's word. Not pushed:
  - Tested with a made-up group of four, since deleted: every way to split with the keyboard open, amounts that don't add
    up, a changed total, part payments, settling everyone, owing money, Edit group, deleting. Totals right, no crash.
  - Fixed: `simplifyDebts` matched the largest debtor to the largest creditor, so a part payment reshuffled who pays whom.
    It matches in member order now: a payment lowers its own transfer only. Totals were always right.
  - Fixed: the name box slid behind the keyboard after each added person; "Anish paid You"; a shorter "You" row.
  - Left as is: Balances says "Paid 0" for someone who only paid people back, since it counts expenses. Back drops an
    unsaved form without asking, like every form in the app.
  - Checks: full suite 2383 passed, 1 skipped; analyze no errors or warnings; arm64 debug build passes; the new tests fail on
    the old code; all four fixes seen on the phone.
- 2027-01-01, QR pages checked in dark and light at the owner's word, for 1.18.0:
  - Fixed: the empty "Choose image" box on Add QR card was fixed white; it is the theme's `field` now. The other QR pages
    are right, and every other fixed white in the app is behind a QR code, over the camera or on the shared report.
- 2027-01-01, What's new card on the bottom bar's glass, from a mock the owner chose ("B, firmer in light"), for 1.18.0. Not pushed:
  - `NoticeCard` uses `GlassSurface`, so Software update and "One thing first" match. New tokens `notice.scrimAlpha` 0.3 and
    `notice.lightFillAlpha` 0.85. `GlassSurface.hold` keeps it solid while it opens and closes.
  - Every Software update state drawn in dark and light: the download bar's track vanished on light glass, so it is the text
    colour at the new `notice.trackAlpha` 0.14.
  - Mock and its throwaway test: `build/mocks/whats_new` (not in git).
  - Made lighter at the owner's word: the blur no longer changes strength as it fades in, and the content is built once.
    Redmi, Skia, 120 Hz, three runs of five open/close before and after: 38 to 23 dropped frames, slowest 1% of frames
    13.5 to 9.6 ms raster, 115 to 117 fps. A plain sheet, unchanged: 9 dropped.
  - Checks: full suite 2389 passed, 1 skipped; analyze no errors or warnings; tokens in sync; arm64 debug build passes.
- 2027-01-01, faster releases at the owner's word, from 1.18.0 on:
  - Before: the push ran tests, then the build (17 min), and the tag ran both again (20 min). Now one push to master tests and
    builds side by side and leaves the signed files in a draft release. After the owner's yes it is published in seconds.
  - Same tests, signer and version checks as before. `v*` tags are no longer pushed by hand; publishing makes them.
- 2027-01-01 11:11, 1.18.0 (build 23) published at the owner's word, tag `v1.18.0` on `ba84c6f`:
  - First release the new way: pushed 10:57, out 14 minutes later. GitHub answered 500 once while making the draft; rerunning
    that step alone fixed it.
  - Checked: every GitHub job passed, all 4 APKs match `SHA256SUMS` and `update.json`, the arm64 file has the release signer and
    version code 23, and `releases/latest/download/update.json` names 1.18.0. The update itself not yet seen on a phone.
- 2027-01-01, adding people to a group (1.18.1, build 24), from the owner's report and a mock they approved on Doop:
  - Found on an emulator as a new user: + with an empty name did nothing, the row's edges did not open the keyboard, the
    round check dropped the typed name, people could only be added later under three dots > Edit group, a name could not be
    corrected, and a repeated name vanished without a word.
  - Now one `GroupPeopleCard` (`lib/widgets/group_people.dart`) in New group and in the People sheet of the group page; tap a
    person to rename (`renameGroupMember`) or remove them. Edit group is name and type. `TapToType` opens the keyboard from a
    whole form row, in every form.
  - Icons, at the owner's word: "Other" group type draws the category Other's icon; `user-add` drawn from our own `user-3` and
    `add` for the font (321 drawings); the name row's tile is round like the avatars.
  - Checks: full suite 2394 passed, 1 failed (it counted one header button on the group page; now two), then the touched files
    106 passed; analyze no errors or warnings; debug build passes; the whole flow tried on the emulator, no crash.
- 2027-01-01, split a bill without a group (also 1.18.1, build 24), from a mock the owner approved on Doop:
  - It existed since 1.8.0 but only under an expense's three dots, and only when you paid. Now Ledger > Groups > + has
    "Split a bill" (`quick_split_screen.dart`), and an expense's page has "Split with someone".
  - The owner chose: when someone else paid, only what you owe is kept (a borrowed loan), not as spending.
  - Both use the group forms' parts: `GroupPeopleCard` (with parts and a cross) and `GroupSplit`. `lib/split_math.dart` is gone.
  - Save never stores amounts that were not shown: a name still in the box is added first, and the next tap saves.
  - The name box had a 22dp TalkBack target, in groups too; now 48dp.
  - Checks: full suite 2361 passed, 1 skipped; one test ran on code edited meanwhile, and `sms_review_sheet_test` stood still
    until stopped. Both files and the split tests then passed on the final code (136). Analyze no errors or warnings.
  - The 1.18.1 draft of `07525ae` was held back at the owner's word, so both changes go out as one update.
- 2027-01-01 22:34, 1.18.1 (build 24) published at the owner's word, tag `v1.18.1` on `61b6f2e`:
  - Tried on the emulator before: a bill you paid, one someone else paid (Spent unchanged), undoing and redoing a split. Found and
    fixed there: choosing the payer, date or group brought the keyboard back, also in the group expense form.
  - Checked: every GitHub job passed, all files match `SHA256SUMS`, same signer as 1.18.0, version code 24, and
    `releases/latest/download/update.json` names 1.18.1. The update itself not yet seen on a phone.
- 2027-01-01, data safety, at the owner's word ("Save warnings, pre-upgrade copies and restore on the error screen. No
  encryption"). Not in 1.18.1, not pushed:
  - A change that cannot be saved is told and undone whole; forms stay open, deletes show no Undo, the computer keeps its
    change. The writes of one change are one transaction now. Before, a delete cut short could leave a tombstone.
  - The database is copied before each schema upgrade (newest two). "Your data could not be opened" has "Restore a backup":
    those copies, the rolling backups, or a file. A failed restore puts everything back.
  - Found on the way: after "Start with an empty tracker" all receipt photos were cleaned away (fixed); Settings > Import backup
    does not bring back groups or QR cards (not fixed, asked); the error page's sides are 16dp, not 20 (not changed).
  - Checks: full suite 2415 passed, 1 skipped; one guard was added after it, and its test file passes (12). Analyze no errors or
    warnings; tokens in sync; arm64 debug build passes. Not tried on a phone.
  - Next: a password for auto backup files, asked for by the owner. Picture made with the app's own widgets, waiting for a yes:
    `build/mocks/auto_backup_password` (not in git). The next release needs its version and What's new rows.

## 2027-01-01 - Backups that hold everything, and a password for auto backups (1.19.0)
- Branch: feat/capture
- Done: Import backup now brings back groups and QR cards, in the same write as the entries. Backup files carry the pictures of QR cards and the profile photo beside the receipts. Settings, Backup has "Encrypt auto backups": the phone keeps the key made from the password, never the password, and today's file is written again encrypted at once. Version 1.19.0+25 and its What's new card, which also covers the safer saving of 8b805d7.
- Found: `photo_crop_test` counted files before the deletion or the save had ended and failed in a busy full run; its waits now depend on what they wait for.
- Gates: full suite in two halves passed except that one test, which passes since (also three runs at once); 117 affected tests passed on the final code; analyze no errors or warnings; tokens in sync. Debug build on an emulator: updated over old data, encrypted auto backup written, wrong password refused, app emptied and restored from the file with groups, QR card, profile photo and entries. Receipts in backups: by tests only.
- Limits: files made before 1.19.0 have no QR or profile pictures. A forgotten backup password cannot be recovered.

## 2027-01-02 - A lighter app and smaller updates (1.19.0, same version)
- Branch: perf/lighter-app, from 5d78604
- Done: per-phone APKs are also published gzipped and the updater downloads those, with the plain APK behind it; the scanner library is built for QR codes only; release builds use `--obfuscate`; the All Accounts icon is painted without `flutter_svg`; the page's logo is packed once. Kept on purpose: `image`, the full time zone list, the translations (older phones show some of them for the app lock).
- Sizes (arm64): app file 32.5 to 30.2 MB, update download 32.5 to 14.7 MB. Only updates after 1.19.0 use the small file.
- Found: `home_customize_test` failed on the 2nd to the 4th of a month, because it looked for the word "Today". It looks for the card now. Not fixed: on an emulator the scan page's torch button sits over the back arrow, in 1.18.1 too.
- Speed on the test phone (battery saver on, 60 Hz): cold start median 1.53 s before, 1.46 s after (20 each); scrolling 54.2 and 54.3 fps.
- Gates: full suite in two halves passed except that test, which passes since; analyze no errors or warnings; tokens in sync; arm64 debug build passes. Scanner old and new on the phone: 662 pictures, no difference. Emulator, signed release builds: 1.18.1 to 1.19.0 over data; an update through the small file, interrupted and resumed; the plain file when the small one is missing; QR pairing code; encrypted backup, erase, restore; monthly reminder; the page's logo and icons.
- Limits: 1.18.1's own updater was tried by its code only, not against the published release.
- Released: 1.19.0 published 2027-01-02 from 0b0b72b with the owner's yes. CI passed; 9 files, checksums, signer and the gzipped copies checked; the signed x86_64 file installed over 1.18.1 on an emulator with its data kept; `releases/latest/download/update.json` is 1.19.0's.

## 2027-01-02 - The scan page's torch button
- Branch: perf/lighter-app (not pushed)
- Done: `flutter_zxing` lays its buttons in a row as wide as the screen, so `actionButtonsAlignment` has no effect and the torch lay under Back. The padding now leaves it only its own width at the right edge, level with Back. `test/scan_screen_test.dart` fails on the old layout at four sizes.
- Found, not changed: the frame is drawn at 40% of the height, but the package reads a square in the middle (half the short side of the picture), about 90dp lower on a 914dp screen. A code that fills the frame is cut off at the top and not read until the phone moves. `verticalCropOffset` could move the square, but which way depends on how the camera is mounted.
- Gates: the 8 test files that read this code or `lib/` pass (89 tests); analyze no errors or warnings; tokens in sync; debug build passes. Not seen on a device: the emulator was no longer on the PC and the phone was locked.

## 2027-01-02 - Ready for F-Droid
- Branch: perf/lighter-app (not pushed). The owner chose F-Droid first, then Google Play. Report: claude.ai doc "Dhadda: F-Droid and the road to production".
- Done: every release gets an extra `dhadda-vX.Y.Z-fdroid.apk` (CI job `fdroid`): no updater, SQLite compiled from the official source (`scripts/fdroid_prepare.py`), our signature. F-Droid can publish it if its own build is identical, so nobody has to reinstall to switch. New recipe for the next version; `scan_sim.js` reads it. APKs no longer carry the library list encrypted for Google. Store texts for 1.18.0 to 1.19.0; the description names payment notifications.
- Found: the `sqlite3` package downloads a ready-made library from GitHub at build time; the docs said it compiles it. The old recipe was for 1.4.0 and would have failed.
- Checks: the recipe's steps followed in a separate copy on Windows (arm64, with F-Droid's own signing cleanup applied): builds, no updater permission, no signing block, 16 KB aligned. SQLite has the same source ID, 330 functions and options as the ready-made one; only the compiler differs. `libapp.so` holds the project's path, so the recipe builds under GitHub's path. Scan check OK; analyze no errors or warnings; tokens in sync; arm64 debug build passes. No Dart code changed, so no tests were run.
- Not done: the new CI job has not run (needs a push); nothing built on Linux or in F-Droid's container; that build was not opened on a phone. Nothing can be submitted before about 2027-03-08, and it needs a release after 1.19.0 and the owner's GitLab account (`docs/FDROID_SUBMIT.md`).

## 2027-01-02 - The scan box is where the camera reads
- Branch: perf/lighter-app (not pushed), with the owner's yes
- Done: the frame moved from 40% of the height to the middle, which is the part of the picture `flutter_zxing` reads. `cropPercent` is now worked out from the screen so the whole 240dp frame is read (the fixed 50% was 160 to 180dp wide on small phones with a 16:9 picture). The frame is at most half the screen's height, so the panel does not cover it with the phone on its side.
- Tests: six sizes in `test/scan_screen_test.dart`, all six fail on the old layout. At large text on small screens the panel can still cover part of the frame, as before.
- Gates: the test files that read this code or `lib/` pass (95 tests); analyze no errors or warnings; tokens in sync; arm64 debug build passes. Not yet tried with a real camera: no phone was connected and the emulator is no longer on the PC.

## 2027-01-02 - The F-Droid build on GitHub
- Branch: perf/lighter-app, pushed at d8ce0cd with the owner's yes (91a6f75 and later are not pushed). Build started by hand; no release, master unchanged.
- Result: run 53267602841 passed: web, test (2451 passed, 1 skipped), goldens, apk and the new `fdroid` job (Linux, about 8 minutes, 89 MB for all phone types, no updater permission). `draft` was skipped, as it should be outside master.
- Not done: the signing step runs only for a new version on master, so it has not run. The libraries inside that APK have not been inspected, and identical files on two computers are still not shown.

## 2027-01-02 - Pink Health, and utility payments no longer land in it
- Branch: perf/lighter-app (not pushed)
- Done: Health is `#EE9DB9` from the palette (the owner named pink; the shade was our pick from a mock, because the deep pink is Shopping's). Installs that hold the old green draw it pink; nothing stored changes.
- Found: a bank SMS for an eSewa payment gives "eSewa" as the merchant, and one earlier use of a merchant was enough to set the category. So one eSewa payment under Health sent every later one there. Payment apps no longer teach, nor does "utility", so entries filed wrongly before do not repeat it. The new test gives Health on the old code. Not checked against the owner's own entries.
- Gates: 14 test files that read this code pass (245 tests), and the 8 web tests; analyze no errors or warnings; tokens in sync; arm64 debug build passes. Not seen on the phone or in a browser.
- Limits: entries already under Health stay there. An eSewa payment without a remark now gets Other unless a rule says otherwise.

## 2027-01-02 - The QR scanner looks again sooner
- Branch: perf/lighter-app (not pushed), with the owner's yes
- Done: `scanDelay` is 100 ms instead of 300 ms. The owner had tried the centred box and the torch on the phone in the debug build: both work, scanning felt slightly slow.
- Found: debug and profile builds carry the same scanner library, compiled without optimisation (1.67 MB; the release one is 0.94 MB). Do not judge scan speed in them. For the trial, the library from the published 1.19.0 was put into a profile build of the Dhadda Bench app, signed again with the debug key.
- Gates: `test/scan_screen_test.dart` passes; analyze clean on the two scan files; the bench build opens on the phone. Scan speed was not measured; the owner is trying it.

## 2027-01-02 - The F-Droid file, looked into
- Branch: perf/lighter-app (not pushed).
- Checked the unsigned `dhadda-v1.19.0-fdroid.apk` of run 53267602841: unsigned, no updater permission, 16 KB aligned, all three phone types, no build IDs in our own libraries. SQLite has the same source, 330 functions and options as the ready-made one in every type.
- Found and fixed: GitHub compiled SQLite with its own older NDK (clang 18.0.4), F-Droid would use the recipe's r28c (clang 19.0.1), so the files could never have been identical. The job now sets the NDK and stops if SQLite was compiled with another.
- Not done: the changed job has not run (needs a push). Identical files on two computers are still not shown.

## 2027-01-02 - The corrected F-Droid build passed
- Branch: perf/lighter-app, pushed at 706e768 with the owner's yes. No release, master unchanged.
- Result: run 53274676652 passed: web, test (2460 passed, 1 skipped), goldens, apk, fdroid; `draft` skipped. The fdroid job's own check confirms SQLite was compiled with NDK 28.2.13676358 for all three phone types.
- Not done: signing that file (first at the next release), opening it on a phone, and the comparison with F-Droid's own build (needs the owner's GitLab account).

## 2027-01-02 - Ask right away, Groceries, Bills & Utilities, a plus for Health
- Branch: perf/lighter-app (not pushed). The notification was built as the owner approved it from five pictures; the category changes are the owner's request of the same day.
- Done: a notification after each payment (bank SMS and switched-on payment apps) with one-tap categories, More, Undo; off by default. Groceries in the place of Fun, Bills is Bills & Utilities, Health is a crimson plus (replaces the pink of earlier today, which was never released). Details in PROJECT_CONTEXT.
- Review fixes: pressing the same answer twice kept the entry out of Undo's reach; whoever uses only payment apps is no longer asked for SMS permission.
- Gates: full suite 2502 passed, 1 skipped; `sms_sbl_test.dart` run again after its last edit; analyze no errors or warnings; tokens in sync; arm64 debug build passes.
- NOT tried on a phone (it refused the connection): the notification with the app closed, the hand-over when the app opens meanwhile, SMS arriving, the sheet over other apps with PIN and fingerprint, the buttons on a locked phone, Autostart and battery rules on HyperOS. Do this before any release.
- F-Droid (from another session): the first submission (merge request 52264, October 2026) was closed because F-Droid's form was not used, and its builds never ran because GitLab had not verified the account; docs/FDROID_SUBMIT.md now covers both (484f006).

## 2027-01-02 - Stop on the Link to PC notification
- Branch: perf/lighter-app (not pushed)
- Found: the button sent a broadcast that named the service itself. A service receives no broadcasts, and the receiver waiting for it never got one, so Stop has done nothing since it was added. It now starts the service with the stop action, which `onStartCommand` already handled; the receiver is gone.
- Gates: arm64 debug build passes and is installed in the blue test app on the Redmi Note 13, where it opens and the new Health plus shows. No Dart code changed, so no tests were run.
- Tried on the Redmi Note 13 in the blue test app: Stop ends the link, its server and the notification, with the app open and with it in the background. Not tried with a PC connected at that moment. The published app keeps the fault until the next release.

## 2027-01-02 - Ask right away, tried on the phone
- Redmi Note 13, blue test app, with made-up payments posted through adb (the phone's Shell switched on as a payment app). Entries, switches and the SMS permission were put back afterwards.
- Works: the question within about 2 seconds, with the app in the background and after its process was killed (Android started the listener again by itself, with Autostart off); one-tap answer; "More" over the home screen and over the app; Not an expense; Undo; "Saved" gone after 10 seconds; opening the app while a payment was being handled (nothing lost, the question still came). A real Khalti advert gave no question. Groceries took Fun's place in this install's categories.
- Seen: HyperOS closes the notification panel after a button is pressed and folds the "Saved" notice, so Undo needs the panel opened and the notice unfolded within the 10 seconds. That is tight.
- NOT tried: a real bank SMS arriving, the locked phone (the notification does carry its "New payment" version without an amount), the PIN and fingerprint before the sheet, the app swiped away from recents with Autostart off.

## 2027-01-02 - Undo on "Saved" stays 30 seconds
- The owner chose 30 seconds instead of 10 after the phone test. The headless engine now lingers 35 seconds instead of 15: with a second payment in between, Undo of an app payment needs what that engine remembers. A test holds the two times together.
- Gates: `payment_ask_test.dart` passes (22); analyze clean on the two Dart files. The debug build with this change was still to run, because another build was using the PC.

## 2027-01-02 - The F-Droid build on the phone
- Built c27d26c as F-Droid does (arm64, SQLite from source with NDK r28c, no updater) in a copy outside the checkout, with its own id `com.dhadda.expense.fdroid` and name "F-Droid test", signed with the debug key. Installed on the Redmi Note 13 with the owner's yes; the other Dhadda apps were not changed.
- Result: the owner tried it and reports that everything works. The steps given were: import a backup of the normal app and compare, add and edit an entry and reopen, search, scan a QR code.
- Not done: installing the signed release file over the GitHub version (possible from the next release on), and the comparison with F-Droid's own build.

## 2027-01-02 - 1.20.0 prepared
- Branch: perf/lighter-app (not pushed; nothing published). Version 1.20.0+26, What's new card and picture, changelog, F-Droid note `26.txt`.
- Gates: full suite in two halves: 2501 passed, 1 skipped, 1 failed (`settings_regroup_test` expects the build date; updated, its file passes). Analyze no errors or warnings; tokens in sync; F-Droid scan check OK; arm64 debug build passes, with the 30-second Undo in it.
- Before publishing: "Ask right away" with a real bank SMS, on a locked phone, with PIN or fingerprint on, and after the app is swiped away. New since 1.19.0: the permission `RECEIVE_SMS`, used only while that switch is on.
- After publishing: fill the release's commit into `fdroid/com.dhadda.expense.yml` (docs/FDROID_SUBMIT.md, step 2).

## 2027-01-02 - Cards of Automatic tracking and their siblings, for 1.20.0
- Branch: perf/lighter-app. The owner approved pictures of eight fixes (`build/mocks/sheets/`, not in git) and then asked to push and release 1.20.0 once it was verified.
- Done: Allowed senders and My accounts use one `AddRow` (shared with a group's people), a cross per row, Undo in the row's place and a reason when a value is refused; a button alone in a sheet reaches both edges; Edit account uses `showFormSheet` and its own copy of the form is gone; one title size in every sheet; small text on the 20dp edge; "All banks" / "None" instead of 0. 22 sheets were compared.
- Found: the "Ask right away" card promised that a locked phone shows no amount. Android shows it unless the phone hides notification content on the lock screen. The card, the changelog and PROJECT_CONTEXT say so now.
- "Ask right away" on the Redmi Note 13 (blue test app, a made-up payment through adb): locked and with its process killed, the question came in about 4 seconds; its buttons ask to unlock. Not seen: how the lock screen draws it. Not tried: a real bank SMS, the PIN on the phone (the widget test passes), swiped away from recents.
- Gates: full suite in two halves, 2504 passed, 1 skipped (one half stuck at its start and was run again); analyze no errors or warnings; tokens in sync; arm64 debug build passes.
- Released: pushed to master, GitHub run 53289728949 passed, v1.20.0 published 2027-01-02 11:35 UTC on f815a60, the first release with a file for F-Droid. Its commit is in `fdroid/com.dhadda.expense.yml`. Not compared with F-Droid's own build yet.

## 2027-01-02 - Security, About, the PIN keypad and a lighter Settings
- Branch: perf/lighter-app (not pushed; the owner pushes it with the export work of another session). The owner approved pictures (`build/mocks/about_security.html`, not in git).
- Why updates stayed unseen: checks ran at most every four hours, closing the card hid it for three days, and the card was dropped when another page was open at that moment. Now 15 minutes, one day, and it waits for the way back to the tabs.
- Built: About page (Check for updates, Check automatically, What's new, Email, Report a problem), Security page (Lock after, Hide in widgets, Shake to hide), a keypad that acts on touch and has no gaps, a fingerprint key. PIN checks run beside the UI thread.
- Settings, measured in `test/settings_open_speed_test.dart`: 17 rows were built again while the page slid in and 17 when the store changed; both are 0 now. Android is asked after the slide, and no longer for the payment apps' icons. Pitfall: in the first frame a route is measured off screen and its animation says "completed", so ask in a post-frame callback.
- Gates: full suite 2548 passed, 1 skipped, 2 failed in the export files that were being edited at that moment; both pass when run again. Analyze no errors in these files; tokens in sync; arm64 debug build passes.
- NOT tried on a phone: shake (how hard it must be), the mail app with the report, the fingerprint question after "Lock after" ran out, widgets with "Hide in widgets" off, the feel of the keypad. While "Lock after" runs, the list of recent apps can show the last page.

## 2027-01-02 - Shared events, groups and Insights redrawn, with Save
- Branch: perf/lighter-app (not pushed). The owner approved pictures (`build/mocks/exports/`, not in git) and asked for Save next to Share, no slowdown and no larger app.
- Built: `lib/report/` (one page, three reports, a renderer outside the screen's tree, a small PDF writer) and one share card with preview, Save and Share, also for the month review. Groups can be an image or PDF; events can be a PDF. The `pdf` package and the three old export files are gone.
- Faults found on the way: old Insights PDF left out the total, took ring colours by position, called every week "Dec" and printed internal ids; the review picture lost its file name on Android.
- Measured on the PC in tests: picture about 0.6 to 1.2 s, a one-page PDF about 0.5 s, 1000 entries (39 pages, 12.7 MB) about 10 s. arm64 release file 30,293,035 bytes, against 30,354,815 for the published 1.20.0.
- Gates: full suite 2550 passed, 1 skipped; analyze no errors or warnings; tokens in sync; arm64 debug and release builds pass; the PDF opens in PyMuPDF without repair.
- NOT tried on a phone: Save and Share with a real image and PDF (tests answer for Android's screens), and the time it takes there.
- Calendars: one date has Android's stock dialog in AD and another one in BS (Monday first, arrows move a year, chosen day not marked, days outside the limits can be picked); the range picker shows AD months in BS. Pictures of one shared calendar are in `build/mocks/calendar/`, waiting for the owner.

## 2027-01-02 - Gestures, hold + with glass drops, one calendar
- Branch: perf/lighter-app (not pushed). The owner approved pictures of the calendar, shake, hold the eye, face down and hold + (`build/mocks/`, not in git). The Gestures page was asked for later; its picture (`build/mocks/gestures_page.png`) was drawn from the built page and the owner had not answered yet.
- Built: `CalendarDialog` in place of four date dialogs; `HoldToAdd`, `DropRoute`, `HoldToPeek`, `Gestures` and its page; shake and face down in `MotionDetectors.kt`. Shake and face down moved from Security to Gestures.
- Found on the way: Home's month title used the day picker and took the AD month of a BS day, so Kartik could open as Ashwin. It lists the months now. The Gestures row first waited for the PIN data and was built again while Settings slid in (`settings_open_speed_test` caught it).
- Pitfall: a route pushed while a finger is down cancels that finger. The drops are an `OverlayPortal` for that reason. Overlapping see-through shapes drawn in two passes leave a seam; page and tint go down in one paint with a colour filter.
- PennyWise is AGPL-3.0 and Dhadda Apache-2.0: its shake was read for how it behaves, no code was taken.
- Size: arm64 release 30,161,635 bytes, 30,293,035 before. No new package.
- Gates: full suite 2572 passed, 1 skipped, 2 failed (the two above); fixed, and the Home, Settings, calendar and gesture tests pass after it (329). Analyze no errors or warnings; tokens in sync; arm64 debug and release builds pass. The detectors pass on made-up readings (walking, running, knocks, table, bed).
- NOT tried on a phone: how hard a shake must be, face down, the buzz, and how smoothly the drops move on a slow phone.

## 2027-01-02 - Home's calendar: the switch is back, and smooth on the phone
- Branch: perf/lighter-app (not pushed). The owner found Home's calendar janky and without AD | BS. The switch and OK had been left out of the list of months, unlike the approved picture; they are back.
- Measured on the Redmi Note 13 (profile build, Impeller, 120 Hz, drawing time per frame): opening 15 to 27 ms, now 2 to 5; the arrows 15 to 17, now 3 to 8; the drops of the + 13 to 21, now about 3. One frame of about 30 ms remains as the calendar opens, before anything moves: the picture of the page is taken in it.
- Cause: the page behind (11 ms by itself) was drawn again for every frame, and a fade needs a layer of its own. `showStillDialog` and a `SnapshotWidget` in the shell hold the page as one picture. The blue pill also lagged behind the month's name, because its ink lay outside what moved.
- Pitfall: `toImageSync` rounds the size up; draw it at its own size, not fitted to the screen.

## 2027-01-02 - A cleaner repository page
- Branch: perf/lighter-app (not pushed). The owner asked for a professional, clean repository on GitHub without unneeded branches.
- Done: new README with pictures of the real tabs (drawn by a test, sample data), CONTRIBUTING, SECURITY, issue forms, a pull request template and `docs/README.md` as an index. 21 finished plans, audits and reports moved to `docs/history/`; paths to them updated everywhere except in this log.
- Found: all 17 extra branches on `origin` hold nothing that is missing from `master` (`lan-sync` has 4 commits that are in `master` under other ids). Local `topbar-oneui` and `mock/motion-lab` each have one commit that is not in `master`.
- Found: `docs/WORKFLOW.md` says to keep the repository private, but it is public. The store pictures in `fastlane/` still show the October design.
- Gates: every relative link in the Markdown files resolves; analyze passes. No app code changed, so no build.
- With the owner's yes: `archive/embedded-web-bundle` (45 generated files, 46 MB) removed, the commits pushed to `master`, 17 merged branches deleted on `origin`, the page's description and topics set, and the empty release notes of 1.15.0 to 1.20.0 filled from the changelog. Local branches and the `private` remote are as they were.

## 2027-01-02 - AD | BS on Home switches the whole app
- Branch: perf/lighter-app (not pushed). The owner wants to compare a month in both calendars from Home; the switch may be dropped for the global version.
- A month picked in Home's list, or OK, sets `calendarSystem`; Cancel changes nothing. Other date cards still switch only themselves. This month stays this month in the other calendar, and another month comes back to itself.
- Pitfall: Home jumps to today's month when the calendar changes; the pick has to mark the new calendar as seen first.
- Checked on the Redmi Note 13: BS reached Home, History, Insights and Ledger, and AD came back. The computer page already did this; not tried again with it.

## 2027-01-02 - Hold + uses the app's own icons
- Branch: perf/lighter-app (not pushed). The owner saw that Add expense had an icon of its own. Of the nine drops, Add expense and Add income differed; both now have the icons of the Type menu in History and Insights.

## 2027-01-02 - 1.21.0 prepared
- Branch: perf/lighter-app. Version 1.21.0+27, What's new card and picture, changelog, F-Droid note `27.txt`. The owner asked to push it out if every check was clean.
- Gates: full suite 2577 passed, 1 skipped; analyze no errors or warnings; tokens in sync; secret scan clean. On the Redmi Note 13: no crash or error logged, and memory stays at about 245 MB over 12 calendar openings and 9 of Hold +.
- Not tried on a phone: shake, face down, and hold the eye.
- `dart tool/build_embedded_web.dart --check` in docs/RELEASE.md fails since the old bundle was archived (39d8ca9); CI does not run it any more.
