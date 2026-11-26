# Dhadda home-screen widgets — complete catalogue

> **Paste this whole file into the other AI.** It is derived directly from the
> Android source in this repo (`res/layout/widget_*.xml`, `res/xml/widget_*_info.xml`,
> `res/values*/widget_colors.xml`, `res/values*/wg_colors.xml`, `res/drawable/*`,
> and the Kotlin providers). It lists all nine widgets, their exact sizes,
> structures, sample text and the full design language. Web/app parity rules do
> **not** apply to these widgets — they are native `RemoteViews` drawn by the
> launcher.
>
> Captured 2026-11-24 from the `widgets-v2` branch. If a layout changes, update
> this file in the same task.

---

## 1. At a glance

| # | Widget | Provider | Layout | Size (info XML) | Cells | Palette | Purpose |
|---|---|---|---|---|---|---|---|
| 1 | Today | `TodayWidget` | `widget_today` | 108 × 108 dp | 2 × 2 | `widget_*` | Date, spent today, add-expense CTA |
| 2 | Month | `MonthWidget` | `widget_month` | 220 × 110 dp | 4 × 2 | `widget_*` | Spent / income / balance bento tiles |
| 3 | Lent | `LentWidget` | `widget_lent` | 108 × 108 dp | 2 × 2 | `widget_*` | To receive / to return |
| 4 | Quick add | `QuickAddWidget` | `widget_quickadd` | 220 × 40 dp | 4 × 1 | `widget_*` | Three tappable action buttons |
| 5 | Strip | `StripWidget` | `widget_strip` | 220 × 40 dp | 4 × 1 | `widget_*` | Balance-first compact row + progress |
| 6 | Top spend | `TopSpendWidget` | `widget_topspend` | 108 × 108 dp | 2 × 2 | `widget_*` | Top 3 categories with progress bars |
| 7 | Recent | `RecentWidget` | `widget_recent` | 220 × 110 dp | 4 × 2 | `widget_*` | Last 3 entries with avatars |
| 8 | People | `PeopleWidgetProvider` | `widget_people` | 250 × 110 dp | 4 × 2 | `wg_*` | Net chip + 3 outstanding loans |
| 9 | Week | `WeekWidgetProvider` | `widget_week` | 250 × 110 dp | 4 × 2 | `wg_*` | Seven-day bar chart bitmap |

All use `updatePeriodMillis="1800000"`, `resizeMode="none"`,
`widgetCategory="home_screen"`, an `initialLayout` and a `previewLayout` equal to
the layout. The first four also declare a `previewImage` drawable. Launcher
labels are `Dhadda · Today`, `Dhadda · Month`, `Dhadda · Lent`,
`Dhadda · Quick add`, `Dhadda - Strip`, `Dhadda - Top spend`, `Dhadda - Recent`,
`Dhadda - People`, `Dhadda - Week`.

---

## 2. Design language

There are **two palettes**. The first seven widgets use `widget_*`; People and
Week use `wg_*`. Both exist in light ("porcelain") and dark ("graphite")
variants. Values below are `#AARRGGBB` (nearly all fully opaque).

### 2.1 Palette A — `widget_*` (Today, Month, Lent, Quick add, Strip, Top spend, Recent)

| Role | Token | Light | Dark |
|---|---|---|---|
| Card surface | `widget_card` | `#FFFAF9F5` | `#FF111715` |
| Card stroke | `widget_border` | `#FFE4E0D6` | `#FF28322E` |
| Primary text | `widget_text` | `#FF181C1B` | `#FFECF3F0` |
| Secondary text | `widget_muted` | `#FF6D726E` | `#FF8E9E99` |
| Accent | `widget_accent` | `#FFC43E30` | `#FFF2A092` |
| Inner tile | `widget_tile` | `#FFFFFFFF` | `#FF1A211E` |
| Tile stroke | `widget_tile_border` | `#FFEFEDE7` | `#FF28322E` |
| Tag / chip bg | `widget_tag_bg` | `#FFF0EEE8` | `#FF1A221F` |
| CTA / progress track bg | `widget_cta_bg` | `#FFF1EFE9` | `#FF1A221F` |
| Progress track | `widget_track` | `#FFE8EEEC` | `#FF25312F` |
| Spent dot | `widget_dot_spent` | `#FFC43E30` | `#FFF2A092` |
| Income dot | `widget_dot_income` | `#FF1D8A56` | `#FF8FD3A9` |
| Balance dot | `widget_dot_balance` | `#FF4A5D7A` | `#FFA9A6F0` |
| Coral soft bg / fg | `widget_tint_coral_bg` / `_fg` | `#FFFBE8E6` / `#FFC43E30` | `#FF3A2320` / `#FFF2A092` |
| Mint soft bg / fg | `widget_tint_mint_bg` / `_fg` | `#FFE0F2EC` / `#FF1D8A56` | `#FF1C332A` / `#FF8FD3A9` |
| Slate soft bg / fg | `widget_tint_slate_bg` / `_fg` | `#FFE3E6EC` / `#FF3E5A8A` | `#FF232A3A` / `#FFA9A6F0` |

**Semantic roles:** coral = expense / spent, mint = income / money owed to you,
slate = lent / balance-neutral. Labels and metadata always use `widget_muted`.

### 2.2 Palette B — `wg_*` (People, Week)

| Role | Token | Light | Dark |
|---|---|---|---|
| Card surface | `wg_surface` | `#F5F7F5F0` | `#F2161B19` |
| Card stroke | `wg_stroke` | `#FFE3DFD5` | `#FF2A3230` |
| Inner tile | `wg_tile` | `#FFFFFFFF` | `#FF1F2624` |
| Tile stroke | `wg_tile_stroke` | `#FFE8E4DB` | `#FF2E3633` |
| Neutral pill / bar | `wg_pill` | `#FFEFECE4` | `#FF262E2C` |
| Primary text | `wg_text` | `#FF1B1B1A` | `#FFF4F6F5` |
| Secondary text | `wg_text2` | `#FF7A766E` | `#FF8E9A95` |
| Expense | `wg_expense` | `#FFC8321F` | `#FFF28B78` |
| Income | `wg_income` | `#FF1C8A52` | `#FF4FD1A5` |
| Lent | `wg_lent` | `#FF3B4A8F` | `#FFA9B4F2` |
| Expense soft bg / line | `wg_expense_bg` / `wg_expense_line` | `#FFFDECEA` / `#40C8321F` | `#FF2D1F1E` / `#55F28B78` |
| Income soft bg / line | `wg_income_bg` / `wg_income_line` | `#FFE6F3EA` / `#401C8A52` | `#FF1B2B25` / `#554FD1A5` |
| Lent soft bg / line | `wg_lent_bg` / `wg_lent_line` | `#FFEAEDFB` / `#403B4A8F` | `#FF1E2238` / `#55A9B4F2` |
| Brand red | `wg_brand` | `#FFD4202B` | `#FFD4202B` |

The `*line` colours are translucent strokes (alpha `40`/`55`), i.e. about
25–33% opacity.

### 2.3 Shape language (exact drawables)

| Drawable | Shape |
|---|---|
| `widget_card` / `wg_bg_surface` | rectangle, solid surface, `24dp` corners, `1dp` stroke |
| `widget_tile` | rectangle, `15dp` corners, `1dp` `widget_tile_border` stroke |
| `widget_action_coral/mint/slate` | rectangle, `15dp` corners, `1dp` matching fg stroke, soft tint bg |
| `widget_mini_coral/mint/slate` | rectangle, `13dp` corners, `1dp` matching fg stroke, soft tint bg |
| `widget_badge_*` | oval, soft tint bg, `1dp` matching fg stroke |
| `widget_avatar_*` | oval, soft tint bg only |
| `widget_dot_coral/mint/balance` | oval 6dp dot, solid semantic colour |
| `widget_cta`, `widget_tag` | pill, `999dp` corners |
| `wg_bg_pill` | rectangle, `14dp` corners, solid `wg_pill` |
| `wg_bg_expense/income/lent` | rectangle, `14dp` corners, soft bg + `1dp` translucent line |
| `widget_chip_on/off` | rectangle, `10dp` corners |
| `widget_progress_expense` | 2dp-round bars: `widget_cta_bg` track + coral fg |

Vector icons (24dp viewport, white path, tinted in the layout): `wg_ic_plus`,
`wg_ic_minus`, `wg_ic_swap`, `wg_ic_chevron`, `widget_ic_lock`. Quick add and
Lent use the literal glyphs `−`, `+` and `⇄` inside TextViews instead.

### 2.4 Typography scale

| Size | Weight / style | Used for |
|---|---|---|
| 26sp | bold | Today hero amount |
| 23sp | bold | Strip balance |
| 15sp | bold | Today / Month / Lent titles; tile amounts |
| 14sp | bold | People title |
| 13sp | sans-serif-medium or bold | Section headers (Top spend, Recent, This week, total) |
| 12sp | bold | Row titles/amounts (Recent, People) |
| 11sp | regular / medium / bold | Labels, buttons, tag, meta |
| 10sp | regular / bold | Small meta, net pill, Lent labels |
| 9sp | regular | Strip micro labels (month, balance, spent, income) |

Fonts are only `sans-serif` (default) or `sans-serif-medium`. Every TextView is
single-line with ellipsis at the end.

### 2.5 Spacing and layout grammar

- Outer padding: **12dp** standard; **10dp** for Lent and Strip; **6dp** for Quick add.
- Gap between equal tiles/buttons: **8dp** tile gap, **6dp** action-button gap.
- Inner padding: 10dp (tiles), 8dp (mini tiles / CTA), 4dp (action buttons).
- Header → content: 6–12dp; row separators are 1dp `widget_tile_border` frames.
- Root is always a `LinearLayout` filling `match_parent`, with the card shape
  as background. Equal columns use `layout_weight="1"` and width/height `0dp`.
- Allowed tags only: `FrameLayout`, `LinearLayout`, `RelativeLayout`, `TextView`,
  `ImageView`, `ImageButton`, `Button`, `ProgressBar`. Never `<View>`/`<Space>`,
  never `?attr/`, `app:`, `@font/`, `tools:`, custom themes or androidx tags.
- Sample text lives directly in `android:text` with real values (shown in the
  picker preview), e.g. `रू 2,000`, `-रू 12,520`, `Add expense  ›`.

### 2.6 Preview tokens (copy/paste)

```css
/* Palette A */
--a-card:#FAF9F5; --a-card-dark:#111715; --a-stroke:#E4E0D6; --a-stroke-dark:#28322E;
--a-text:#181C1B; --a-text-dark:#ECF3F0; --a-muted:#6D726E; --a-muted-dark:#8E9E99;
--a-tile:#FFFFFF; --a-tile-dark:#1A211E; --a-tile-stroke:#EFEDE7;
--a-tag-bg:#F0EEE8; --a-cta-bg:#F1EFE9; --a-track:#E8EEEC;
--a-coral:#C43E30; --a-mint:#1D8A56; --a-slate:#4A5D7A;
--a-coral-bg:#FBE8E6; --a-mint-bg:#E0F2EC; --a-slate-bg:#E3E6EC;
/* Palette B */
--b-surface:#F7F5F0; --b-surface-dark:#161B19; --b-stroke:#E3DFD5; --b-stroke-dark:#2A3230;
--b-text:#1B1B1A; --b-text-dark:#F4F6F5; --b-text2:#7A766E; --b-text2-dark:#8E9A95;
--b-pill:#EFECE4; --b-pill-dark:#262E2C; --b-expense:#C8321F; --b-expense-dark:#F28B78;
--b-income:#1C8A52; --b-income-dark:#4FD1A5; --b-lent:#3B4A8F; --b-lent-dark:#A9B4F2;
/* Radii */
--r-card:24px; --r-tile:15px; --r-mini:13px; --r-wg-pill:14px; --r-pill:999px;
```

*(The CSS values drop the FF alpha byte; they are the same colours as the
`#AARRGGBB` values above.)*

---

## 3. Widget-by-widget specification

### 3.1 Today — 2×2, `widget_today`

- Root `widget_root`: `widget_card`, padding 12dp, vertical.
- Header row: `Today` 15sp bold `widget_text`; `widget_today_date` 11sp
  `widget_muted`, sample **"Sat, 5 Mangsir"**.
- `Spent today` label 11sp `widget_muted`, top margin 12dp.
- `widget_today_amount` 26sp bold `widget_text`, sample **"रू 2,000"**.
- Spacer `FrameLayout` (weight 1).
- CTA `widget_today_add`: `widget_cta` pill, padding 8dp, 6dp coral dot,
  `widget_today_note` 11sp bold coral, sample **"Add expense  ›"**.
- Data: `WidgetSnapshot.load()` → `todayLabel`, `todaySpend`; hidden (PIN or
  Hide balance) → note reads "Amounts hidden · open app to see".
- Clicks: root opens Home; `widget_today_add` opens Add expense (`expense`).

### 3.2 Month — 4×2, `widget_month`

- Root `widget_root`: `widget_card`, padding 12dp, vertical.
- Header: 20dp launcher icon; `widget_month_label` 15sp bold, sample
  **"This month"**; `Month` tag 10sp `widget_muted` on `widget_tag` pill.
- Three equal `widget_tile` cards (weight 1, 8dp gaps, padding 10dp). Each has a
  6dp dot + 11sp `widget_muted` label, then a vertically centred 15sp bold
  `widget_text` amount:
  - coral dot · `Spent` · `widget_month_spent` = **"रू 12,520"**
  - mint dot · `Income` · `widget_month_income` = **"रू 0"**
  - balance dot · `Balance` · `widget_month_balance` = **"-रू 12,520"**
- Data: `monthLabel`, `monthSpend`, `monthIncome`, balance = income − spend.
- Click: root opens Home.

### 3.3 Lent — 2×2, `widget_lent`

- Root `widget_root`: `widget_card`, padding 10dp, vertical.
- Header: `On loan` 15sp bold; 24dp mint oval badge containing `⇄` 12sp bold mint.
- Two stacked `widget_mini_*` cards (weight 1, top margins 8dp / 6dp, padding 8dp):
  - `widget_mini_mint`: mint dot + `To receive` 10sp muted,
    `widget_lent_receive_amount` 15sp bold, sample **"रू 1,000"**.
  - `widget_mini_coral`: coral dot + `To return` 10sp muted,
    `widget_lent_return_amount` 15sp bold, sample **"रू 1,000"**.
- Data: `toReceive`, `toReturn` from pending loans. Click: root opens Home.

### 3.4 Quick add — 4×1, `widget_quickadd`

- Root `widget_root`: `widget_card`, horizontal, padding 6dp.
- Three equal buttons (weight 1, 6dp gaps, `widget_action_*` bg, 15dp radius,
  1dp matching fg stroke, padding 4dp). Each is a 20dp oval badge with a glyph
  plus an 11sp bold label in the matching tint fg:
  - `widget_add_expense`: coral, `−`, `Expense`
  - `widget_add_income`: mint, `+`, `Income`
  - `widget_add_lent`: slate, `⇄`, `Lent`
- Clicks: expense → Add expense, income → Add income, lent → Lent tab.

### 3.5 Strip — 4×1, `widget_strip`

- Root `widget_root`: `widget_card`, padding 10dp, vertical.
- One weight-1 row, three zones:
  - Left: 18dp launcher icon above `widget_strip_month` 9sp muted, sample **"November"**.
  - Centre: `Balance` 9sp muted (+ optional 10dp lock `widget_strip_lock`),
    `widget_strip_balance` 23sp bold mint, sample **"रू 7,480"**.
  - Right: `Spent` / `Income` labels 9sp muted (36dp wide) with
    `widget_strip_spent` 10sp bold coral **"रू 12,520"** and
    `widget_strip_income` 10sp bold mint **"रू 20,000"**.
- `widget_strip_bar`: 3dp horizontal `ProgressBar`, max 100, sample progress 63,
  `widget_progress_expense` (track `widget_cta_bg`, coral fill, 2dp corners).
- Data: balance = income − spend (green when ≥ 0, coral when < 0, muted when
  empty); progress % = spend/income×100 (100 if spend only, 0 if hidden).
- Click: root opens Home.

### 3.6 Top spend — 2×2, `widget_topspend`

- Root `widget_root`: `widget_card`, padding 12dp, vertical.
- Header: `Top spend` 13sp sans-serif-medium; optional 13dp lock icon.
- Three weight-1 rows, each: name 11sp `widget_text` (weight 1), amount 12sp
  bold coral, then a 4dp wide progress bar (max 100, `widget_progress_expense`,
  3dp top margin).
  - `Food` / **"रू 4,200"** / 100
  - `Rent` / **"रू 2,000"** / 48
  - `Transport` / **"रू 800"** / 19
- IDs: `widget_topspend_row1..3`, `_name1..3`, `_amt1..3`, `_bar1..3`, `_lock`,
  `_empty` ("No entries yet", 11sp muted, hidden by default).
- Data: top 3 expense categories this month from SQLite; hidden → 0% and lock.
- Click: root opens Home.

### 3.7 Recent — 4×2, `widget_recent`

- Root `widget_root`: `widget_card`, padding 12dp, vertical.
- Header (8dp bottom margin): `Recent` 13sp sans-serif-medium (weight 1),
  optional 13dp lock, `See all ›` 10sp muted.
- Three weight-1 rows; each is a 24dp oval avatar (soft coral/mint/slate bg)
  with a centred 11sp bold letter, then a 12sp `widget_text` title and a 10sp
  muted meta line, then a 12sp bold amount in the semantic fg. Rows 1 and 2 end
  with a 1dp `widget_tile_border` divider frame.
  - coral `M` / `Momo` / `Food · Today` / **"-रू 450"**
  - mint `S` / `Salary` / `Income · Today` / **"+रू 5,000"**
  - slate `S` / `Sita` / `Lent · Yesterday` / **"रू 500"**
- IDs: `widget_recent_row1..3`, `_av1..3`, `_letter1..3`, `_title1..3`,
  `_meta1..3`, `_amt1..3`, `_lock`, `_empty` ("No entries yet", hidden).
- Data: 3 newest transactions/loans; hidden → titles/amounts become `••••` and
  letters `•`. Click: root opens Home.

### 3.8 People — 4×2, `widget_people` (palette B)

- Root `w_root`: `wg_bg_surface` (24dp radius, 1dp `wg_stroke`), padding 12dp,
  vertical.
- Header: `People` 14sp bold `wg_text` (weight 1) and a `w_net_pill`
  (`wg_bg_pill`, 14dp radius, 10dp side padding): `Net` 11sp `wg_text2` +
  `w_net_amount` 11sp bold, sample **"+ रू 1,200"** (green; red if negative).
- Three weight-1 rows: 28dp oval avatar (`widget_avatar_income` / `_expense`)
  with centred 11sp bold letter; name 12sp bold `wg_text` plus 10sp `wg_text2`
  subtitle (`owes you` / `you owe`, one shown at a time); amount 12sp bold
  `wg_income` / `wg_expense`.
  - mint `S` / `Sita` / `owes you` / **"रू 1,500"**
  - coral `R` / `Ram` / `you owe` / **"रू 800"**
  - mint `G` / `Gita` / `owes you` / **"रू 500"**
- Data: `WidgetData.people` = top 3 pending loans from SQLite, direction `in` =
  owes you, `out` = you owe; net chip = toReceive − toReturn; privacy hiding
  (PIN or Hide balance) masks names/amounts. Rows with no name are hidden.
- Click: `w_root` opens route `lent`.

### 3.9 Week — 4×2, `widget_week` (palette B)

- Root `w_root`: `wg_bg_surface`, padding 12dp, vertical.
- Header: `This week` 13sp sans-serif-medium `wg_text` (weight 1) and
  `w_total` 13sp bold `wg_text`, sample **"रू 5,430"**.
- One `w_chart` `ImageView`: `match_parent` width, height `0dp` with weight 1,
  `scaleType="fitXY"`, placeholder `src` = `wg_bg_pill`; replaced at runtime by a
  `Bitmap` via `setImageViewBitmap`.
- Chart rendering (`WeekChart.render`): fixed **480 × 160 px ARGB_8888** canvas,
  7 rounded bars in equal slots (`slot = 480/7`, bar width `slot − 16`, corner
  radius 8px). Bar colour `wg_pill`, the current day's bar `wg_expense`. Height
  = `max(18px, 114px × value/100)`, values clamped 0–100. Day letters drawn
  centred at baseline y=150 in `wg_text2`, 22px. Any exception → no bitmap is
  set.
- Data keys in `HomeWidgetPreferences`: `wg_week_total`, `wg_week_values`
  (seven 0–100 ints joined by commas), `wg_week_today` (`0`–`6`), `wg_week_labels`
  (seven day letters joined by commas). Written on `WidgetBridge.refresh()` from
  `WidgetData.load()` — Monday-first 7-day expense totals normalized against the
  peak day; total uses the app currency and respects privacy hiding (PIN or
  Hide balance).
- Click: `w_root` opens route `insights`.

---

## 4. Sample values for a mock preview

Use these exact strings so the preview matches the picker previews:

```
Today:   date "Sat, 5 Mangsir" · amount "रू 2,000" · cta "Add expense  ›"
Month:   "This month" · Spent "रू 12,520" · Income "रू 0" · Balance "-रू 12,520"
Lent:    "On loan" · To receive "रू 1,000" · To return "रू 1,000"
Quick:   "− Expense" · "+ Income" · "⇄ Lent"
Strip:   "November" · Balance "रू 7,480" · Spent "रू 12,520" · Income "रू 20,000" · bar 63%
Top:     Food "रू 4,200" (100%) · Rent "रू 2,000" (48%) · Transport "रू 800" (19%)
Recent:  M/Momo "Food · Today" "-रू 450" · S/Salary "Income · Today" "+रू 5,000" · S/Sita "Lent · Yesterday" "रू 500"
People:  Net "+ रू 1,200" · Sita "owes you" "रू 1,500" · Ram "you owe" "रू 800" · Gita "owes you" "रू 500"
Week:    "This week" · "रू 5,430" · 7 bars with letters M T W T F S S, today = Tuesday
```

The rupee sign is Devanagari **`रू`** (U+0930 U+0941), not `₹`. Amounts use comma
grouping and keep a leading minus before the symbol (e.g. `-रू 12,520`).

---

## 5. File index (source of truth)

| Concern | Path |
|---|---|
| Layouts | `android/app/src/main/res/layout/widget_*.xml` |
| Provider metadata | `android/app/src/main/res/xml/widget_*.xml` |
| Palette A | `android/app/src/main/res/values/widget_colors.xml` + `values-night/` |
| Palette B | `android/app/src/main/res/values/wg_colors.xml` + `values-night/` |
| Shapes / icons | `android/app/src/main/res/drawable/widget_*.xml`, `wg_*.xml` |
| Labels / descriptions | `android/app/src/main/res/values/strings.xml` |
| Widget rules | `docs/WIDGET_RULES.md` |
| Data model | `android/app/src/main/kotlin/com/dhadda/expense/WidgetData.kt` |
| Providers | `DhaddaWidgets.kt`, `PeopleWidgetProvider.kt`, `WeekWidgetProvider.kt`, `WeekChart.kt` |
| Manifest receivers | `android/app/src/main/AndroidManifest.xml` |
| Refresh bridge | `lib/widget_bridge.dart` → `MainActivity.kt` (`expense/widget`) |

**Preview guidance:** keep it flat and minimal — one card per widget, 24dp
rounded corners, 1dp hairline stroke, generous 12dp padding, no shadows or
gradients, semantic coral/mint/slate accents on soft tinted backgrounds, and
single-line ellipsised text. Render both light and dark variants from the token
tables above.
