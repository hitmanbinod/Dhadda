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
| 1 | Add expense | Add an expense | `ic_shortcut_add` (new white 24dp vector) |
| 2 | Link to PC | Pair a computer and show the QR | `ic_shortcut_link` (new white 24dp vector) |
| 3 | Lent | Add lent money | `wg_ic_swap` (existing widget glyph) |
| 4 | Widgets | Choose a Dhadda widget | `ic_shortcut_widgets` (new white 24dp vector) |

## Intent actions and extras

| Shortcut | Intent action | `dhadda_shortcut_id` extra | `dhadda_quick_action` extra | Dart route |
|---|---|---|---|---|
| Add expense | `com.dhadda.expense.shortcut.ADD_EXPENSE` | `add_expense` | `expense` | `AddScreen(initialIsExpense: true)` |
| Link to PC | `com.dhadda.expense.shortcut.LINK_TO_PC` | `link_to_pc` | `link_to_pc` | `UseOnComputerScreen(autoStart: true)` |
| Lent | `com.dhadda.expense.shortcut.LENT` | `lent` | `lent_add` | Lent tab + "Lent money to..." form (borrowed = false) |
| Widgets | `com.dhadda.expense.shortcut.WIDGETS` | `widgets` | `widgets` | `WidgetPickerScreen` (in-app widget list + pin) |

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
- **Lent:** switches to the Lent tab and opens the existing "Lent money to..."
  dialog with the lent direction preset. Nothing is saved automatically; use
  the dialog's Save button. (The app stores loans in the separate loan ledger;
  `AddScreen` only creates expense/income transactions.)
- **Widgets:** opens `WidgetPickerScreen`, listing every Dhadda AppWidget
  provider reported by Android (Today, Month, Lent, Quick add, Strip, Top spend,
  Recent, People, Week) with its description and size. Tapping a row calls
  `AppWidgetManager.requestPinAppWidget`; the launcher still asks the user to
  confirm placement, so nothing is added automatically. Android has no public
  API for an app to open the launcher's own widget picker, hence the in-app
  list. If the launcher does not support pinning, the screen shows the manual
  route: long-press home → Widgets → Dhadda. The list and pin calls come from
  `WidgetPickerBridge.kt` over `expense/widget_picker` and degrade to empty /
  false off Android.
- Widget actions `expense`, `income`, `lent` and `insights` keep their existing
  behaviour; `lent` still means "open the Lent tab" for widgets.

## Verification

Automated: run `flutter test test/app_shortcuts_test.dart` (route mapping and
one-shot loan request) and `flutter analyze --no-fatal-infos`.

Manual (both installed apps, launcher must support long-press shortcuts):

1. Force-stop the app (`adb shell am force-stop com.dhadda.expense[.dev]`),
   long-press its icon and tap each shortcut in order — verify a cold start
   lands on Add expense / "Use on computer" with QR / Lent dialog / Widgets list.
2. Repeat with the app already in the foreground (warm start) and in the
   background; verify the same destination and no duplicate dialogs.
3. With PIN enabled, tap a shortcut while locked: the destination must appear
   only after unlock.
4. For Link to PC, verify no computer appears in the trusted list until the
   user scans and approves; tapping Stop leaves no host running.
5. For Widgets, verify all nine widget names appear, that tapping one shows the
   launcher's placement confirmation (or the manual hint on unsupported
   launchers), and that no widget is added before confirmation.
6. Confirm the picker shows all four shortcuts for both the blue dev app and
   the production app, in the order above.
