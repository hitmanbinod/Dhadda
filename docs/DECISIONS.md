# Decisions

## 2026-11-26 — Which web task to run

The session header was supplied without a `TASK:` line. Per rule 8 ("do not ask
questions; choose the simplest option"), I chose the first, read-only step of
`dhadda-design-pack/docs/OPENCODE_PROMPTS.md`: **W0 — Recon**. It creates only
`docs/WEB_RECON.md` (plus this decisions file), touches no app code, and
supplies the exact file/function names that W1–W6 require. Commit message:
`docs: web recon`.

No other ambiguity required a decision in this task.

## 2026-11-26 — W1 design foundation (smallest consistent choices)

- `money(n, {sign})`: a negative amount always renders a real `−`; `sign:true`
  additionally prefixes a `+` for positive amounts. `amountParts(n)` returns
  `{sign, symbol, number}` with `number` in `en-IN` grouping and no decimals
  (matching the app's `MoneyText`). `percent(n)` rounds to a whole number + `%`.
- `bs-date.js` is a classic script with globals plus CommonJS exports, so
  `bs-date.test.html` works when opened directly from `file://` (ES-module
  imports are blocked there). `weekdayShort()` uses the English short names
  produced by `DateFormat.E()` in `lib/app_dates.dart` (`Sun`…`Sat`).
- `todayBs` has no Dart counterpart; it is defined as `adToBs(new Date())`,
  the direct JS equivalent of the app's conversion path.
- All SVG paths were copied from `design/` HTML (`Main.dc.html`,
  `Edit.dc.html`, `LinkActive.dc.html`, `design/reference/dhadda-mock.html`
  icon map); category glyph names follow `defaultCategories()` in
  `lib/models.dart`. No icon path was invented.
- The 10 test dates are the published pairs in `test/bs_calendar_test.dart`
  plus the BS table's first date in `lib/calendar/bs_data.dart`; no expected
  value was guessed.
