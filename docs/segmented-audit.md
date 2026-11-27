# Segmented controls / tab switchers — audit

- Date: 2026-11-28. Branch: `widgets-v2`. Phase 1 was read-only; Phase 2 changes
  only the shared segmented widgets and their rule text.
- Scope: segmented controls and tab switchers. Popup/menu rows and cards are
  explicitly out of scope (their no-selected-pill rule stays as it is).
- Reference: the selected segment must be a rounded filled pill in a slightly
  different tone than the track, with a w600 opaque selected label and w400
  opaque secondary unselected labels, centred and evenly shared.

## Phase 1 — every segmented control found

| # | file | widget | control / labels | Selected state now (before fix) | Status |
|---|------|--------|------------------|----------------------------------|--------|
| 1 | `lib/widgets/segmented_tabs.dart` | `SegmentedTabs` (shared) | track for all five uses below | `colors.card` track (14dp radius, 3dp inset, 44dp high). **No selected box** by default. Labels left-aligned at 16dp, **all w600**, selected = accent/full-opacity, unselected = `textPrimary`/full-opacity; no animation. `lightPill: true` (Add only) draws a white shadowed pill in **light mode only**; dark mode is flat. | fixed |
| 2 | `lib/widgets/account_avatar_sheet.dart:200` | `SegmentedTabs` | Account/avatar editor: Initial / Character / Emoji / Photo | Row 1 default: selected is only a recoloured (accent) w600 label; no pill in either theme. | fixed |
| 3 | `lib/widgets/account_switcher_sheet.dart:395` | `SegmentedTabs` | Edit account sheet: Icons / Emoji | Row 1 default: selected is only an accent w600 label; no pill. | fixed |
| 4 | `lib/screens/add_screen.dart:259` | `SegmentedTabs` | Add/Edit form: Expense / Income | Selected label is the accent (light) or expense/income colour (dark), **all labels w600**; a white shadowed pill appears behind the selection **only in light mode**, so dark has no selected box. | fixed |
| 5 | `lib/screens/add_loan_screen.dart:197` | `SegmentedTabs` | Add loan form: Lent / Borrowed | Row 1 default: accent w600 label only, no pill. | fixed |
| 6 | `lib/screens/lent_screen.dart:219` | `SegmentedTabs` | Lent tab: Lent / Borrowed | Row 1 default: accent w600 label only, no pill. | fixed |
| 7 | `lib/widgets/settings_row.dart:278` | `PillSegments` (shared) | track for the three Settings uses below | `colors.surface2` pill track (999dp radius, 3dp inset, 36dp compact / 48dp normal). **No selected fill**; labels left-aligned, **all w600**, selected = accent, unselected = `textPrimary`, all full-opacity; no animation. | fixed |
| 8 | `lib/screens/menu_screen.dart:213` | `PillSegments` | Settings → Appearance: Light / Auto / Dark (full width) | Row 7 default: selected is only an accent w600 label; no pill. | fixed |
| 9 | `lib/screens/menu_screen.dart:283` | `PillSegments` | Settings → Calendar: AD / BS (compact) | Row 7 default: selected is only an accent w600 label; no pill; 36dp high. | fixed |
| 10 | `lib/screens/menu_screen.dart:584` | `PillSegments` | Settings → SMS: Manual / Auto (compact) | Row 7 default: selected is only an accent w600 label; no pill; 36dp high. | fixed |

## Searched and reviewed, no segmented control (no change)

- `SegmentedButton`, `TabBar` / `TabController` / `DefaultTabController`,
  `ToggleButtons`, `CupertinoSegmentedControl`: no uses in `lib/`.
- `lib/main.dart:695,736` `NavigationBar(selectedIndex:)` and
  `lib/widgets/floating_bottom_bar.dart`: bottom navigation, not a segmented
  control or in-page tab switcher; already has its own selected background.
- `lib/screens/history_screen.dart` and `lib/screens/insights_screen.dart`: the
  old period `SegmentedTabs` bars were removed. Their Date/Account/Type etc.
  controls are `HistoryFilterPill` buttons that open popup menus — popup/menu
  territory, out of scope. No segmented control remains on either screen.
- `lib/widgets/app_chip.dart` `AppChip` (Lent Pending/Settled/All, pairing
  chips), `lib/widgets/form/choice_tile.dart` `ChoiceTile` (category/payment
  tiles) and `lib/widgets/history_filter_bar.dart` `HistoryFilterPill`:
  chips and cards, out of scope by the task's "do not change popup menus or
  cards" rule.
- Web parity: Flutter web renders the same `SegmentedTabs` / `PillSegments`
  files. The standalone PWA keeps its own segmented CSS (`webapp/app.css`
  `.segmented`, `webapp/css/components.css` `.seg`,
  `webapp/css/pairing.css` `.pair-tabs`); it is presentation-only and is marked
  web pending in `design/PARITY.md`.

## Phase 2 — fix plan and tick-off

- [x] Shared `SegmentedTabs`: surface track + 3dp inset, 44dp segment tap
  targets, `colors.selectedFill` pill in both themes, centred equal-width
  labels, w600 selected / w400 unselected, full-opacity theme text, 180ms
  background fade only (no weight/colour animation), no order/label change.
- [x] Shared `PillSegments`: same anatomy; compact controls also get 44dp tap
  targets and evenly shared, centred labels.
- [x] `AGENTS.md`: the no-selected-pill / no-background rule is explicitly
  limited to popup/menu ROWS; segmented controls and tab switchers MUST show a
  rounded selected-segment pill.
- [x] Tests: `test/segmented_controls_test.dart` (fill, weights, alpha,
  tap target, animation, both themes, every control/config) and
  `test/segmented_screenshots_test.dart` (light + dark PNG for every option of
  every control) added.
- All ten controls are marked `fixed`: focused tests pass (light + dark,
  every option), 38 PNGs were captured in `build/visual_checks/segmented/`,
  `flutter analyze --no-fatal-infos` has no errors, the debug build installed
  on the phone. The release build is blocked by a pre-existing toolchain
  problem unrelated to this change: the generated
  `GeneratedPluginRegistrant.java` includes the dev-only `integration_test`
  plugin in release mode, so `:app:compileReleaseJavaWithJavac` cannot find
  that package. No release APK was produced or installed.
