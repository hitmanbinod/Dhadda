# Glow audit: chip and active-state labels

Date: 2026-11-28
Scope: History filter chips (and every other chip / active-state label in the
app). This is a read-only audit of the paint path; no shared token,
`tokens.g.dart`, `tokens.css` or `AppSpacing` value was changed.

## What "glow" actually was

A label can look glowing or doubled only if it is painted more than once, is
blurred/shadowed, or is drawn with alpha. Each candidate was read line by line.

| # | Location | Widget | Finding | Action |
|---|----------|--------|---------|--------|
| 1 | History filter row; Insights filter row | `HistoryFilterPill` | No hidden second `Text`, no `Stack`/`Opacity`/`Visibility`, no `shadows`, no colour or weight animation. The active state used a 35%-alpha accent hairline and no flat fill, so the warm paper background showed through the antialiased teal glyph edges. | Hardened: one `Text` at full opacity with `shadows: <Shadow>[]`; active = accent + w600 + opaque accent border + flat 10% accent tint; inactive = `textPrimary` + w400. |
| 2 | Lent, Add loan | `AppChip` | Same as #1: one `Text`, no shadow/opacity, but the same translucent active border and no fill. | Same fix: opaque accent text/border, flat 10% tint, w600 active / w400 inactive, explicit empty shadows. |
| 3 | Add expense/income, Lent, Accounts, Account switcher | `SegmentedTabs` (`lightPill: true`) | **Real light-mode glow.** The selected label sat on a white pill with a 6dp `BoxShadow` (`lightShadow`, 35% black, 2dp down) painted directly behind it. On the warm paper background the blurred shadow reads as a halo around the selected label. This is the only label-level shadow in the app. | Removed the `boxShadow`. The white pill and the one-Text, full-opacity label stay; no other geometry changed. |
| 4 | Menu / Profile tabs | `PillSegments` | One `Text`, full-opacity accent/text colour, no shadow, no animation. Weight is w600 in both states on purpose (stable width). | Clean; no change. |
| 5 | Add/Edit form choices | `ChoiceTile` | One `Text`, opaque accent/`textPrimary`, constant w600, 1.5dp opaque border, no shadow. | Clean; no change. |
| 6 | Every popup / menu | `PopupMenuRow` | One `Text`, opaque colour, w600, no label shadow. Destructive rows pass an opaque error colour for icon + label. | Clean; no change. |
| 7 | Account switcher sheet | account rows | Selected label is w600 accent, unselected w400 `textPrimary`; both opaque, no shadow. | Clean; no change. |
| 8 | Floating bottom bar | nav labels | `AnimatedDefaultTextStyle` animates the colour only (no shadow, no opacity, no second glyph). It is navigation, not a chip. | Clean; no change. |

## Result

- History chips: label is painted once, at alpha 255, with no shadows; w600
  when active, w400 when inactive, in light and dark themes.
- The only literal blur/glow behind an active label (`SegmentedTabs`
  `lightPill`) is removed.
- No other chip or active-state label paints twice or uses a shadow.
