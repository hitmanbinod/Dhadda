# Android app shortcuts

Dhadda publishes four **static** launcher shortcuts from
`android/app/src/main/AndroidManifest.xml`
(`<meta-data android:name="android.app.shortcuts" android:resource="@xml/shortcuts" />`).
The resource is `res/xml/shortcuts.xml`; the debug app (`com.dhadda.expense.dev`)
overrides it with `android/app/src/debug/res/xml/shortcuts.xml` so the explicit
`targetPackage` matches that variant. Both use the same `targetClass`
`com.dhadda.expense.MainActivity`.

Android-only: there is no web/iOS launcher-shortcut equivalent. No pairing or
data-flow logic is duplicated for the shortcuts — they reuse the existing
`expense/widget_actions` quick-action channel and the app's existing screens.

## Labels and order (launcher rank = document order)

| # | Short label | Long label | Icon |
|---|---|---|---|
| 1 | Add expense | Add an expense | `ic_shortcut_add` — Material `add`, the in-app plus glyph |
| 2 | Link to PC | Pair a computer and show the QR | `ic_shortcut_link` — Material `laptop_mac_outlined`, the Settings icon |
| 3 | Widgets | Choose a Dhadda widget | `ic_shortcut_widgets` — Material `widgets_outlined`, the Settings icon |
| 4 | Show QR | Show your pinned QR card | `ic_shortcut_qr` — Material `qr_code_2`, the in-app QR glyph |

The Lent shortcut was removed. Its former quick action (`lent_add`) is still
handled by the Dart router for any pinned shortcut from an older version, but
no shortcut publishes it any more. The **widget** `lent` quick action is
unaffected and still opens the Lent tab.

## Intent actions and extras

| Shortcut | Intent action | `dhadda_shortcut_id` extra | `dhadda_quick_action` extra | Dart route |
|---|---|---|---|---|
| Add expense | `com.dhadda.expense.shortcut.ADD_EXPENSE` | `add_expense` | `expense` | `AddScreen(initialIsExpense: true)` |
| Link to PC | `com.dhadda.expense.shortcut.LINK_TO_PC` | `link_to_pc` | `link_to_pc` | `UseOnComputerScreen(autoStart: true)` |
| Widgets | `com.dhadda.expense.shortcut.WIDGETS` | `widgets` | `widgets` | `WidgetPickerScreen` (in-app widget list + pin) |
| Show QR | `com.dhadda.expense.shortcut.SHOW_QR` | `show_qr` | `show_qr` | `QrCardViewerScreen` for the pinned card, or `QrCardsScreen` when empty |

Actions and extras are defined in
`android/app/src/main/kotlin/com/dhadda/expense/AppShortcuts.kt`; the Dart
mapping is `lib/app_shortcuts.dart`. Both sides must stay in sync. Unknown
actions and missing extras are ignored, so the app stays on Home rather than
opening an unrelated screen.

## Behaviour

- **Cold start:** `MainActivity.configureFlutterEngine` stores the action in
  `pendingQuickAction`; `WidgetBridge.takeQuickAction()` consumes it after the
  shell is built.
- **Warm start:** `MainActivity.onNewIntent` stores it and invokes
  `expense/widget_actions` → `action`; `WidgetBridge.listen` receives it.
- **PIN gate:** a shortcut is held until the user unlocks (same rule as widget
  taps), so the pairing QR is never visible behind the lock screen.
- **Add expense:** opens the existing Add screen with Expense preselected.
- **Link to PC:** opens "Use on computer" and starts the existing QR host so
  the URL, 6-digit code and QR are visible. It does **not** scan, approve or
  connect a computer — pairing still needs the user's scan and Allow action.
  If there is no Wi-Fi address, the screen falls back to its normal Start
  button.
- **Widgets:** opens `WidgetPickerScreen`, which lists every Dhadda AppWidget
  provider reported by Android (Today, Month, Lent, Quick add, Strip, Top spend,
  Recent, People, Week) with its description and size. The same screen is also
  reachable from **Settings → Widgets → Home-screen widgets** on Android.
  Tapping a row calls `AppWidgetManager.requestPinAppWidget`; the launcher still
  asks the user to confirm placement, so nothing is added automatically. Android
  has no public API for an app to open the launcher's own widget picker, hence
  the in-app list. If the launcher does not support pinning, the screen shows the
  manual route: long-press home → Widgets → Dhadda. The list and pin calls come
  from `WidgetPickerBridge.kt` over `expense/widget_picker` and degrade to empty
  / false off Android.
- **Show QR:** opens the pinned QR card full screen; with no cards yet it
  opens the QR cards screen's empty state. It waits for the first store load
  and, like every shortcut, for the PIN gate to unlock.
- Widget actions `expense`, `income`, `lent` and `insights` keep their existing
  behaviour; `lent` still means "open the Lent tab" for widgets.

## Where a pinned widget lands

`requestPinAppWidget` asks the launcher to add the widget; it carries no page,
cell or coordinate parameter. The launcher alone decides where to put it — on
this device (MIUI) that is the last home-screen page. There is no public Android
API for an app to place a widget at an exact spot on the launcher's home screen,
and `EXTRA_APPWIDGET_PREVIEW` only changes the preview, not the destination.
Practical options:

1. Let the launcher place it, then drag it to the desired page/spot (normal
   launcher gesture).
2. Ask the user to long-press home → Widgets → Dhadda and drag from there.
3. Build an in-app `AppWidgetHost` surface where the app controls positions —
   but that is a screen inside Dhadda, not the launcher's home screen.

We do **not** attempt launcher-private/OEM APIs: they are not public, break
across launchers, and cannot be verified.

## Verification

Automated: run `flutter test test/app_shortcuts_test.dart test/widget_picker_test.dart`
and `flutter analyze --no-fatal-infos`.

Manual (both installed apps, launcher must support long-press shortcuts):

1. Force-stop the app (`adb shell am force-stop com.dhadda.expense[.dev]`),
   long-press its icon and tap each shortcut in order — verify a cold start
   lands on Add expense / "Use on computer" with QR / Widgets list, and that no
   Lent shortcut appears.
2. Repeat with the app already in the foreground (warm start) and in the
   background; verify the same destination.
3. With PIN enabled, tap a shortcut while locked: the destination must appear
   only after unlock.
4. For Link to PC, verify no computer appears in the trusted list until the
   user scans and approves; tapping Stop leaves no host running.
5. For Widgets (from the shortcut and from Settings → Widgets), verify all nine
   widget names appear, that tapping one shows the launcher's placement
   confirmation (or the manual hint on unsupported launchers), and that no
   widget is added before confirmation.
6. Confirm the picker shows exactly four shortcuts for both the blue dev app
   and the production app, in the order above. Show QR must open the pinned
   card, or the cards screen when none is saved.
