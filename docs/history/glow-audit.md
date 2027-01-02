# Glow audit: chip and active-state labels

Date: 2026-11-28
Scope: History filter chips (and every other chip / active-state label in the
app). This is a read-only audit of the paint path; no shared token,
`tokens.g.dart`, `tokens.css` or `AppSpacing` value was changed.

## What "glow" actually was

A label can look glowing or doubled only if it is painted more than once, is
blurred/shadowed, is drawn with alpha, or if a fake-bold stroke is synthesized
because the requested weight is not in the device's font. Each candidate was
read line by line, then checked on a real device with A/B builds.

**Root cause of the remaining light-mode glow:** the chip and menu labels used
`FontWeight.w600`. The device only has a regular/400 Roboto face, so Flutter
synthesised 600 by stroking each glyph. That stroke is the dark halo around
the letters; it is far more visible on dark-on-light text than on white-on-dark
text, hence "light mode only". A/B device captures with w500 vs w600 were
pixel-identical (both synthesize); w400 renders a clean, unstroked glyph. The
fix is w400 for those labels, with selection carried by colour, border and a
flat tint instead of weight.

**Second cause (chip glow while its menu is open):** `showHistoryMenu` draws a
bright copy of the anchor pill above the 60% scrim, but left the original pill
painted underneath it. The dimmed copy bled through the bright one's
semi-transparent tint and antialiased glyph edges, reading as a doubled/glowing
label. Fixed by hiding the original from paint (layout and GlobalKey retained)
while its menu is open, so only one copy is drawn.

| # | Location | Widget | Finding | Action |
|---|----------|--------|---------|--------|
| 1 | History filter row; Insights filter row | `HistoryFilterPill` | One `Text`, no shadow/opacity, but w600 triggered a fake-bold stroke on the device; and `showHistoryMenu` repainted the pill above the scrim while the dimmed original stayed painted underneath, ghosting the label when its menu was open. | Flat 10% tint + opaque accent border/label; **w400** label (no synthetic stroke), `shadows: <Shadow>[]`. The original pill is now taken out of paint (`Visibility(visible: false, maintainSize/Animation/State: true)`) while its menu is open, so only the bright overlay is drawn. |
| 2 | Lent, Add loan | `AppChip` | Same as #1: w600 triggered the same synthesised stroke. | Same fix: opaque accent text/border, flat 10% tint, **w400** label, empty shadows. |
| 3 | Add expense/income, Lent, Accounts, Account switcher | `SegmentedTabs` (`lightPill: true`) | A white selected pill with a 6dp `BoxShadow` behind the selected label, plus w600 fake-bold. | Removed the `boxShadow`; label weights unchanged here (this task only touched chips and menu rows). |
| 4 | Menu / Profile tabs | `PillSegments` | One `Text`, full-opacity accent/text colour, no shadow, no animation. Weight is w600 in both states on purpose (stable width). | Clean; no change. |
| 5 | Add/Edit form choices | `ChoiceTile` | One `Text`, opaque accent/`textPrimary`, constant w600, 1.5dp opaque border, no shadow. | Clean; no change. |
| 6 | Every popup / menu, including History's date/type/Event menus | `PopupMenuRow` | w600 triggered the same fake-bold stroke; this is what the user's screenshot showed on "Last month" / "Current FY" / "All time" / "Custom Range". | Label weight is now **w400**; one `Text`, opaque colour, no shadow. |
| 7 | Account switcher sheet | account rows | Selected label is w600 accent, unselected w400 `textPrimary`; both opaque, no shadow. | Clean; no change. |
| 8 | Floating bottom bar | nav labels | `AnimatedDefaultTextStyle` animates the colour only (no shadow, no opacity, no second glyph). It is navigation, not a chip. | Clean; no change. |

## Result

- History chips and menu rows: label is painted once, at alpha 255, with no
  shadows and no fake-bold stroke; w400 in light and dark themes. The active
  chip is distinguished by the opaque accent colour, accent border and flat
  accent tint.
- The blurred shadow behind `SegmentedTabs.lightPill`'s selected label is
  removed. No other chip or active-state label paints twice or uses a shadow.
