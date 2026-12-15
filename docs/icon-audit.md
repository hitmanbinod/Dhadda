# Dhadda icon / emoji inventory (audit only)

**Audit date:** 2026-11-30. **Scope:** live Flutter app (`lib/`), declared custom SVG assets (`assets/icons/`), the standalone LAN PWA (`webapp/`), and native Android widget iconography. `archive/`, `build/`, `.dart_tool/` and test files are excluded except where a test verifies that a definition is unused. Emoji literals were found only in `lib/widgets/emoji_picker.dart`; other emoji are runtime user data from settings.

**Verified:** `git status --short` was empty before and after the audit. No source files were edited.

## Abbreviations used in every table

- Colours are **dark Ink / light Paper** (`lib/theme/tokens.g.dart:6-34`):
  - `A` accent `#7BDCC0 / #0E8C76` — **actual value is seed-derived** via `AppColors.resolve` (`palette.dart:98-108`); these are the static fallbacks.
  - `OA` onAccent `#04201A / #FFFFFF`; `TP` textPrimary `#ECF3F0 / #14201D`; `TS` textSecondary `#8E9E99 / #5C6B67`.
  - `BG` `#0B100F / #F5F3EE`; `Card` `#121A18 / #FFFFFF`; `S2` `#18221F / #EFEDE7`; `Border` `#0FFFFFFF / #1414201D`.
  - `Exp` `#F2A092 / #B84B3C`; `Inc` `#8FD3A9 / #23784A`; `Warn` `#E9C27A / #8A6411`; `Lent` `#A9A6F0 / #5B57C9`.
  - `Field` `#12FFFFFF / #0D000000`; `Sel` `#24FFFFFF / #1414201D`; `Track` `#1AFFFFFF / #14000000`; `Shadow` `#59000000` both.
  - `OS` = theme `colorScheme.onSurface` (seed-derived, no app token).
- **Era:** **N** = newer/designed (custom SVG, tokenised container, curated set, code-drawn bespoke art, or Batch-1 restyle). **O** = older/generic (bare Material `Icons.*`, raw `Colors.*`, stock widget/default size). **O/N** = stock glyph inside a designed container.
- “Default” size means no explicit dp is set; library/theme default applies.

## 1. Bottom tabs

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `lib/main.dart:133-134`; wide `NavigationRail` (`main.dart:779-793`) | Home tab, idle / selected | Library `Icons.home_outlined` / `Icons.home` | Outlined / filled stock Material | `TS` / `A` | 22 (`Sizes.navIcon`) | O — bare stock pair |
| `main.dart:138-139` | History tab | `Icons.receipt_long_outlined` / `Icons.receipt_long` | Outlined / filled | `TS` / `A` | 22 | O |
| `main.dart:143-144` | Insights tab | `Icons.bar_chart_outlined` / `Icons.bar_chart` | Outlined / filled | `TS` / `A` | 22 | O |
| `main.dart:148-149` | Ledger tab | `Icons.menu_book_outlined` / `Icons.menu_book` | Outlined / filled | `TS` / `A` | 22 | O |
| `assets/icons/nav_home.svg:1` → `lib/widgets/floating_bottom_bar.dart:14,149-157`; phone nav | Home tab | Custom SVG path (house + door) | `fill=none`, `stroke="#000"` overridden by `ColorFilter.srcIn`, stroke 1.8, round cap/join, 24×24 grid | `TS` → `A` animated | 22 (`DesignTokens.navIcon`) | N — bespoke uniform-stroke path |
| `assets/icons/nav_history.svg:1` → `floating_bottom_bar.dart:15` | History tab | Custom SVG (receipt/bookmark + 2 rules) | Same 1.8 outline style | Same | 22 | N |
| `assets/icons/nav_insights.svg:1` → `floating_bottom_bar.dart:16` | Insights tab | Custom SVG (3 bars) | Same 1.8 outline style | Same | 22 | N |
| `assets/icons/nav_ledger.svg:1` → `floating_bottom_bar.dart:17` | Ledger tab | Custom SVG (open book + spine + 2 rules) | Same 1.8 outline style | Same | 22 | N |
| `floating_bottom_bar.dart:211-215` | Add-entry FAB | Library `Icons.add` | Filled glyph in circle | `OA` on `A`; `Shadow` blur 18/y6 | glyph 28, circle 64 | O/N — tokenised circle, stock glyph |
| `floating_bottom_bar.dart:37-59` | Nav scrim | Code-drawn `LinearGradient` | Full-width rect, stop 0→0.7 | `BG` alpha 0 → `BG` opaque | 120 high | N |
| `floating_bottom_bar.dart:133-141` | Selected tab fill | Code-drawn `AnimatedContainer` pill | Radius 26 | `Sel` → transparent | item 52 | N |
| `floating_bottom_bar.dart:84-90` | Capsule chrome | Code-drawn bordered container | Radius 32, 1dp border | `S2`@0.94; border `Border` light / hairline@0.08 dark | bar 64 | N |

## 2. Headers / top bars / app chrome

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `lib/main.dart:546-562` | Desktop sidebar brand | Image `assets/icon/app_icon.png` | Image in `ClipRRect` radius 10 on radius-18 tile | Tile `A`; asset colours not inspected | 32 | N container / image |
| `main.dart:589` | Sidebar footer text | Literal text glyphs `Γö¼Γòû` (mojibake) | Text, not an icon | `TS` | 13sp | O / broken literal; intended glyph unrecoverable from source |
| `main.dart:623` | Wide-layout search field | `Icons.search` | Outlined | inherited `OS` (no local token) | 18 | O |
| `main.dart:638` | Theme toggle | `Icons.brightness_6_outlined` | Outlined | inherited theme icon colour | 20 | O |
| `main.dart:651` | Wide-layout Add | `Icons.add` | Filled, in stadium button | `OA` on `A` | 18 | O/N |
| `main.dart:678`; `lib/widgets/app_screen.dart:99-101`; `insights_screen.dart:1745-1764`; `sync_screen.dart:673-677` | Loading / refresh spinners | Code-drawn `CircularProgressIndicator` / `RefreshIndicator` | Material spinner, stroke 2 where set | `A` on `Track`; `scan_screen.dart:86` is `Colors.white` | 16/18/20/default | O — stock widget |
| `lib/widgets/collapsing_top_bar.dart:149-158` | Collapsing-bar hairline | Code-drawn `BorderSide` | 1dp, opacity = collapse factor | `#1E2623` dark / `#DCE5E1` light (`top_bar_tokens.dart:84-87`) | 1dp | N — bespoke token pair |
| `lib/widgets/app_card.dart:65-70`; `popup_menu.dart:246-256` | Row separators | Code-drawn `Divider` | 1dp hairline | `Border` | 1dp | N |
| Home `home_screen.dart:598`; History `history_screen.dart:364`; Insights `insights_screen.dart:190`; Lent `lent_screen.dart:231` | Header avatar → Settings | `ProfileAvatar`: letter (`D`/first rune), emoji, photo, or 16 code-drawn characters | 40dp circle, 2dp ring, ring fill @18% | Ring from 12 store swatches (default coral `#F4A091`); letter `TP` | 40 (56-64 tap) | N — designed avatar system |
| Home `home_screen.dart:660-687`; `account_picker_menu.dart:50-61` | Account switcher glyph | `AccountIcon.all` = custom `account_all.svg` (was `Icons.account_balance` weight 700 when audited); other books = stored key or single emoji | Bare glyph, no tile | `TS` (never accent) | 26 (44 tap) | N family / O glyph |
| Home `home_screen.dart:671-687`; `widgets/home_more_menu.dart:39-65` | Home overflow menu | Trigger `Icons.more_vert`; items `dashboard_customize_outlined`, `sync`, `document_scanner_outlined`, `computer_outlined`, `tune` | Filled dots in `Sel` circle when open; items 20dp in 48dp rows | `TS` | 24 trigger / 20 items | N menu / O glyphs |
| History `history_screen.dart:358,438-461` | Export CSV | `Icons.file_download_outlined` | Outlined, 56dp tap | `TS`, or `TS`@35% disabled | 20 | O/N |
| History `history_screen.dart:520-524,552-556,567-571` | Search / sort / clear search | `Icons.search`, `Icons.swap_vert`, `Icons.close` | Filled, bare | `TS` | 18 / 20 / 18 | O |
| Insights `insights_screen.dart:1602-1625`; Lent `lent_screen.dart:322-341` | Share / overflow triggers | `Icons.ios_share`, `Icons.more_vert`, `Icons.qr_code_outlined` | 18dp in 34dp circle (`S2`→`Sel`), dots 24dp | `TP`→`A` / `TS` | 18/24/20 | N control / O glyph |
| `lib/widgets/empty_state.dart:37-46` | Generic empty-state container | Code-drawn circle | 44dp circle | `A`@8% | 44 | N |

## 3. Home

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `home_screen.dart:96,199-216,204,992` | By-category slices; last slice “Others” | `category.iconData` (dynamic Material); `Icons.more_horiz` for Others | Filled stock glyph in 32dp tile, radius 10 | Saved category colour; `TS` for Others | glyph 16 (36dp tile → 20) | N tile / O glyph |
| `:446` | Recent empty state | `Icons.receipt_long_outlined` | Outlined in 44dp `A`@8% circle | `TS` | 20 | N system |
| `:540-544` | Month-title dropdown | `Icons.keyboard_arrow_down` | Filled, plain | `TS` | 22 (`homeTitleChevron`) | O |
| `:840-846` | Hide / show balance | `Icons.visibility_outlined` / `visibility_off_outlined` | Outlined pair, 48×48 transparent tap | `TS` | 22 (`homeSectionsEyeIcon`) | N — consistent outlined pair |
| `:945` | By-category empty state | `Icons.pie_chart_outline` | Outlined in empty-state circle | `TS` | 20 | N system |
| `:1213` | Today card, past month | `Icons.today_outlined` | Outlined, bare row leading | `TS` | 22 | O |
| `:1258-1263,1788-1816` | Today ring | Code-drawn `_RingPainter`: track circle + arc, round caps | 64×64, stroke 6, arc from −π/2 | `Track`; arc `A`, or `Exp` over budget | 64 box / 6 stroke | N — purpose-built token badge |
| `:1276-1280` | Today ring centre, no budget | `Icons.today_outlined` | Outlined, centred in ring | `TS` | 20 | N placement / O glyph |
| `:1604-1607`; `widgets/category_tile.dart:24-32` | Budget row category | `CategoryIcon`: user emoji or `category.iconData` | 32dp tile radius 10, glyph 17 | Category colour @14% tile, glyph category colour | tile 32 / glyph 17 | N |
| `:1695` | Recent-row swipe delete | `Icons.delete_outline` | `SlidableAction` default (~24) | `OA` on `Exp` pane | default | O |
| `widgets/spend_comparison.dart:101-105` (used `home_screen.dart:808`) | Spend trend | `Icons.arrow_upward` / `arrow_downward` | Filled, inline | `Exp` higher, `Inc` lower, `TS` unchanged | 14 | N — semantic colours |

## 4. History

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `history_screen.dart:358` | Export | `Icons.file_download_outlined` | Outlined | `TS` / disabled `TS`@35% | 20 | O/N |
| `:520,552,567` | Search / sort / clear | `Icons.search`, `Icons.swap_vert`, `Icons.close` | Filled, bare | `TS` | 18/20/18 | O |
| `:633-677` | Filter menus: category, payment, event, account | `menuAllIcon`=`grid_view_outlined`, `c.iconData`, `menuPaymentIcon()`=`money_outlined`/`account_balance_outlined`/`credit_card_outlined`/`account_balance_wallet_outlined`, `menuBankAllIcon`=`account_balance`, `p.iconData`, `l.iconData` | Outlined/filled, 20dp in 48dp rows, no tick | Category/event rows saved colour; others `TS` | 20 | N menu / O glyphs |
| `:707-723` | Type menu | `menuReceiptIcon`=`receipt_long_outlined`, `menuExpenseIcon`=`trending_down`, `menuIncomeIcon`=`trending_up` | 20dp rows | `TS` | 20 | N menu / O glyphs |
| `:935,960,989-999`; `app_filter_chip.dart:84-95,120-157` | Pills: date leading / chevron / applied-filter close | `calendar_month_outlined`, `keyboard_arrow_up/down`, `close` | 16 / 14 / 14 in 36dp pill radius 18 | Active `A`, inactive `OS`; accent label only | 16/14/14 | N chip / O glyph |
| `:1276-1280` | Empty entries | `Icons.receipt_long_outlined` | Outlined in empty-state circle | `TS` | 20 | N |
| `:1282-1288` | Filtered-empty | `Icons.search_off` | Filled in empty-state circle | `TS` | 20 | N system / O glyph |
| `:1400-1404` | Receipt marker on entry row | `Icons.attach_file` | Filled, bare micro-glyph | `TS` | 14 | O |
| `:1415-1424` | Swipe delete | `Icons.delete_outline` | `SlidableAction` default | `OA` on `Exp` | default | O |
| `widgets/event_thread_card.dart:21-38,89-120,174-226` | Event header tile and thread line | Saved `p.iconData` else `calendar_month_outlined`; code-drawn 2dp thread | Tile 36dp radius 10; thread only in gaps, round caps | Tile tint saved colour or `A` @18/25%, glyph lerped white (dark) / black (light); thread `Color.alphaBlend(tint@35% dark / 25% light, Card)` | glyph 20 / tile 36 / line 2 | N |
| `event_thread_card.dart:322-375` | Event edit/share/delete menu | `more_vert`, `edit_outlined`, `share`, `delete_outline` | 20dp in 36dp round trigger / 48dp rows | `TS`; delete `Exp` | 20 | N menu / O glyphs |
| `widgets/history_filter_bar.dart:12-25,62-105` | Menu row holder | `IconData?` from callers | 20dp slot, no tick; selected = accent label only | `iconColor ?? TS` | 20 | N |
| `:1447-1650` (**dead code**: `_categoriesBody` / `_projectsBody`, `_view` is always `'entries'`) | New / empty categories / drag / empty events | `add`, `category_outlined`, `drag_handle`, `event_outlined` | 18/20dp | `A` / `TS` | 18/20 | Not visible in running app |

## 5. Insights

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `insights_screen.dart:281-364` | Account / type / category / payment pills | `menuBankAllIcon`, `l.iconData`, `menuReceiptIcon`, `menuExpenseIcon`, `menuIncomeIcon`, `menuAllIcon`, `c.iconData`, `menuPaymentIcon()` | 20dp popup rows, no tick | Category rows saved colour; others `TS` | 20 | N menu / O glyphs |
| `:255,450-452` | Date pill | `calendar_month_outlined`, `keyboard_arrow_up/down` | 16 / 14 in pill | Active `A`, else `OS` | 16/14 | N chip |
| `:610-614`; `insight_data.dart:138-153,405-418` | Movers category | `CategoryIcon`; fallback `Icons.category` code point | 20dp plain | Saved raw `Color(m.color)`, fallback `#607D8B` | 20 | N glyph / O fallback |
| `:624-630`; `insight_report.dart:659-667` | Change direction | Unicode `↓` / `↑` text | `AppType.amount` | `Inc` down, `Exp` up | 15 / 18sp | O — text arrow, not an icon |
| `:747-751`; `insight_report.dart:362-370` | Sparkle highlight | `Icons.auto_awesome` | Filled, bare | `TS` / fixed light `#5C6B67` | 14 / 17 | O |
| `:803-807` | Compare pill | `Icons.compare_arrows` | Filled chip-leading | `A` active, else `OS` | 16 | N chip / O glyph |
| `:1039-1043,1256-1260,1578-1586` | Chevron navigation | `Icons.chevron_right`, `Icons.tune` | Filled, bare | `TS` | 16/18/20 | O |
| `:1329-1342` | Expense row tile | `CategoryIcon` in 36dp container radius 11 | 18dp glyph | `S2` fill, `TS` glyph | 18 / tile 36 | N |
| `:1602-1625` | Export/share menu | `ios_share`, `image_outlined`, `picture_as_pdf_outlined`, `checklist_outlined` | 18dp in custom 34dp circle; menu rows 20dp | `TP`→`A` circle; items `TS` | 18/20 | N control / O glyphs |
| `:1745-1764` | Busy overlay | `CircularProgressIndicator` stroke 2 in `S2` radius-18 box | 20dp | `A` | 20 | N token overlay / O glyph |
| `widgets/insight_report.dart:230-247` | Report logomark | Code-drawn letter `D` | 52×52 rounded square radius 16, 30sp/700 white | Fill `LAccent #0E8C76` fixed light-only | 52 | N — report-only mark |
| `insight_report.dart:638-651,833-850` | Movers / largest-expense tiles | `c?.iconData ?? Icons.category` | 20dp; 40dp tile radius 12 in largest-expense | `LT2 #5C6B67` on `LSurf2 #EFEDE7` | 20 | N tile / O fallback |
| `qr_image.dart:27-43` | Missing/web QR fallback | `Icons.qr_code_2_outlined` | Outlined | `TS` | `width ?? 24` | O |

Chart painters (`insights_screen.dart:1870-2329`, `insight_report.dart:1280-1559`) are data charts, not icons; excluded here.

## 6. Lent (Ledger tab)

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `lent_screen.dart:269-270,692-699` | Empty loans | Custom SVG `assets/icons/nav_lent.svg` (handshake; 1.8 stroke, round cap/join); fallback `Icons.handshake_outlined` not used in that path | 20dp SVG in 44dp `A`@8% circle | `ColorFilter.mode(A, srcIn)` | 20 | N — bespoke brand glyph |
| `:279,288,294` | Empty events / groups | `Icons.event_outlined`, `Icons.people_outline` ×2 | Outlined in empty-state circle | `TS` | 20 | N system / O glyph |
| `:322-341` | Ledger overflow | `Icons.more_vert`, `Icons.qr_code_outlined` | Dots 24dp, item 20dp | `TS` | 24/20 | N menu / O glyphs |
| `:357-363`; `segmented_tabs.dart:201-207` | Segments | `handshake_outlined`, `people_outline`, `event_outlined` | Outlined, 16dp before label; selected pill radius 11 @12% | `A` selected / `TS` idle | 16 | N control / O glyphs |
| `:432-445,450-470,705-763` | Summary arrows (owed / owe) | `Icons.arrow_upward` / `arrow_downward` | Filled 20dp in 40dp tile radius 12, tone @12% | `Inc` / `Exp` | 20 | N |
| `:506-556,611-626,873-888` | Split bill / group / event tiles | `receipt_long_outlined`, `people_outline`, `calendar_today_outlined`, `chevron_right` | 20dp in 40dp tile radius 12 (`A`@12%) | Tile glyph `A`; chevrons `TS` | 20 | N tile / O glyph |
| `:932-950` | Event menu | `edit_outlined`, `delete_outline` | 20dp rows | `TS`; delete `Exp` | 20 | N menu / O glyph |
| `:995-999` | Loan avatar | `ProfileAvatar` initial style | 40dp circle, 2dp ring | Ring swatch, letter `TP` | 40 | N |
| `:1090-1128` | Timeline: borrowed / lent / repayment / top-up / reminder | `arrow_downward`, `arrow_upward`, `replay`, `add_circle_outline`, `notifications_outlined` | Filled/outlined leading in dense `ListTile` | `TS` | 18 | O |
| `:1142-1168` | Lend more / repayment / delete buttons | `add`, `replay`, `delete_outline` | `TextButton.icon`, inherited size | theme default; delete `Exp` | default | O |
| `:1261-1273` | Top-up dialog date button | `Icons.calendar_today` (filled variant) | `OutlinedButton.icon`, default | theme default | default | O |

## 7. Add expense / income

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `add_screen.dart:310` | Delete-category badge | `Icons.close` | White glyph in `#FFE5484D` circle, 1.5dp `BG` border | `#FFFFFF` / red badge / `BG` border | glyph 12, badge 24 | N |
| `:837-840` | New / Done reorder toggle | `Icons.add` / `Icons.check` | `TextButton.icon` | accent inherited | 18 (`formNewIconSize`) | N |
| `:964` | Auto-category suggestion | `Icons.auto_awesome_outlined` | ActionChip | theme chip | 16 | N chip / O glyph |
| `:990-1028` | Payment tiles, incl. “Received In” | `paymentIconForType()` → `money_outlined`, `account_balance_outlined`, `credit_card_outlined`, `account_balance_wallet_outlined` | Outlined, 72dp tile radius 16, 1.5dp border | `A` selected else `TP`; border `A`/`Border` | 24 | N |
| `:1090,1312-1316` | Account/event picker rows | `ledger.iconData`, `p.iconData`, `menuAllIcon`=`grid_view_outlined` | 20dp in tinted picker tile | `TS` | 20 | N |
| `:1137,1160` | Date / time rows | `calendar_today_outlined`, `schedule` | Outlined FormRow glyph | `TS` | 20 | O |
| `:1179`; `form/merchant_field.dart:117-121` | Merchant | `storefront_outlined` | Outlined | `A` confirmed else `TS` | 20 | N field / O glyph |
| `:1188,1228,1271` | Account / event / note rows | `account_balance_outlined`, `event_outlined`, `notes_outlined` | Outlined FormRow glyph | `TS` | 20 | O |
| `:1219-1222,1261-1265` | Dropdown affordances | `Icons.keyboard_arrow_down` | Filled | `TS` | 20 | O |
| `:238-242` | Category tile / drag copy | `CategoryIcon` (emoji or `iconData`) | Emoji text or outlined/filled glyph; drag tile radius 16, shadow @8, scale 1.06 | Selected `A`; “other” `TS`; else category colour | 24 / tile 72 | N |
| `:939-953` | Category pager dots | Code-drawn `AnimatedContainer` | Active pill 18×8, inactive circle 6×6 | Active `A`; inactive `TS`@35% | 18×8 / 6×6 | N |
| `form/form_sections.dart:190-195` | Icon grid cells | 24 `kIconChoices` or 40 account keys | 48dp cell radius 14; `kAccountIconAll` draws `account_all.svg`, else weight 400 | Selected fill `alphaBlend(tint@22%, surfaceContainerHighest)`, icon `tint`; else `TS` | 26 | N |
| `form/form_sections.dart:237,257-280` | Colour swatches | Code-drawn circles from `kColorChoices` | 36dp circle in 48dp target, selected 2dp ring | Swatch hex; ring `TP` | 36/48 | N |
| `form/form_sections.dart:315-327` | Live preview tile | `Icon` / `AccountIcon` / emoji | 60dp tile radius 16 | Fill `alphaBlend(tint@16%, surfaceContainerHighest)`, icon `tint` | ≈41.6 | N |
| `form/form_sheet.dart:469,487,498` | Payment-type picker | `menuPaymentIcon()` + `keyboard_arrow_down` | Outlined / filled | Popup `TS`, field tint, chevron tint | 20 / 18 | O/N |
| `form/picker_sheet.dart:150-175,208-212` | Picker rows | `item.icon`, `Icons.check`, `Icons.add` | 40dp tile radius 12, check/add 20 | Tile `A`@12%, icon `TS`; check/add `A` | 20 | N |
| `form/form_scaffold.dart:86-90`; `accounts_screen.dart:51`; `settings_screen.dart:44`; etc. | App-bar back | `Icons.arrow_back` | Filled | `TP` | 22 or default | O |
| `widgets/emoji_picker.dart:9-14,76-90` | Curated emoji grid (4 pages × 10) | Emoji literals (see §10.1) | Text in 56dp cell radius 10; selected 1.75dp `A` border | `A` border, emoji native colours | 26sp | N |
| `widgets/receipt_field.dart:135-157,248-288,389,413` | Receipt source / options / remove | `photo_camera_outlined`, `image_outlined`, `more_horiz`, `add_a_photo_outlined`, `swap_horiz`, `delete_outline`, `close` | Menu rows 20dp; dots 24dp; remove badge circle 18dp | `TS`; delete/remove `Exp`; tile thumbnails `TP` | 20/24/18 | N menu / O glyphs |
| `widgets/bs_date_picker.dart:56,71` | BS date dialog month nav | `chevron_left`, `chevron_right` | Filled, `IconButton` default | Theme default | default | O |
| `widgets/picker_pager.dart:72-90` | Shared pager dots | Code-drawn `AnimatedContainer` | Active 16×4 pill radius 2, inactive 4×4 | Active `A`, inactive `TS`@35% | 16×4 / 4×4 | N |
| `form/sheet_style.dart:22-33` | Sheet handle | Code-drawn rounded bar | 40×4 | `TS`@30% | 40×4 | N |

## 8. Expense details

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `entry_details_screen.dart:257,275` | Back / Edit | `arrow_back`, `edit_outlined` | Filled / outlined | `TP` | 24 (`detailsAppBarIcon`) | O |
| `:284,289,295` | Share / Split (“Soon” tag) / Delete | `share`, `call_split`, `delete_outline` | 20dp popup rows; tag radius 8 | `TS`; delete `Exp`; tag `Field` bg + `TS` | 20 | N menu / O glyphs |
| `:381-385` | Hero category | `CategoryIcon` | 28dp in 64dp tile radius 20 @14% tint | Category colour | 28 | N |
| `:439-470` | Details rows | `category.iconData`, `storefront_outlined`, `paymentIconForType()`, `account_balance_outlined`, `event_outlined`, `notes_outlined` | Outlined FormRow glyphs | `TS` | 20 | N card / O glyphs |
| `:108,113,521,529,534,550,608,618,734,755` | Receipt UI | `photo_camera_outlined`, `image_outlined`, `add_a_photo_outlined`, `swap_horiz`, `delete_outline`, `more_horiz`, `close` | Menu 20dp; dots 22dp; remove badge 18dp | `TS`; delete/remove `Exp`; remove badge black@0.6 dark / `Card`@0.95 light | 20/22/18 | N menu / O glyphs |
| `:711` | Thumb loading | `CircularProgressIndicator` stroke 2 | Code-drawn | theme progress tint | 18 | O |
| `widgets/photo_menu_button.dart:40,50,55,61` | Photo menu trigger/items | `more_vert_rounded`, `photo_camera_outlined`, `photo_library_outlined`, `delete_outline_rounded` | Bespoke 40dp circle, 1dp `Border`; fill `Sel` open else `S2` | `TS`; delete `Exp` | 20 | N trigger / O/Rounded glyphs |
| `widgets/receipt_viewer.dart:100,129-139` | Close / page dots | `Icons.close`, code-drawn circles | 8×8 dots | `TS`; active dot `A`, inactive `TS`@40% | default / 8 | N dots / O close |

## 9. Settings / menus

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `menu_screen.dart:201` | Edit name/avatar | `Icons.edit_outlined` | Outlined | `A` | 20 | N |
| `menu_screen.dart:212,228,264,277,302,309,316,327,344,364,373,390,399,412,429,477` | Settings rows | `brightness_6_outlined`, `palette_outlined`, `wallpaper_outlined`, `calendar_month_outlined`, `visibility_off_outlined`, `front_hand_outlined`, `dashboard_customize_outlined`, `widgets_outlined`, `currency_exchange_outlined`, `account_balance_wallet_outlined`, `auto_awesome_outlined`, `lock_outlined`, `fingerprint`, `laptop_mac_outlined`, `receipt_long_outlined`, `backup_outlined` | Outlined (fingerprint filled) in 36dp badge radius 10 | `A` tint, fill tint@14%; sync-linked row uses `Inc` | 19 | N chrome / O glyphs |
| `menu_screen.dart:256,357,638,679`; `settings_row.dart:268-272` | Chevron | `Icons.chevron_right` | Filled | `TS`; destructive `Exp` | 20 | N component / O glyph |
| `menu_screen.dart:496,511,524` | Export / encrypted export / import | `upload_outlined`, `lock_outline`, `download_outlined` | Outlined buttons | Button theme | default | N |
| `menu_screen.dart:559` | Linked / not linked | `link` / `link_off` | Outlined | Linked `Inc`, else `A` | 19 | N |
| `menu_screen.dart:582,593,610,626,636` | SMS import / blocked senders / add / chip remove / scan | `sms_outlined`, `block_outlined`, `add`, `close`, `download_outlined` | Outlined/filled | Badge `A`; inline theme | 19 / 18 | N |
| `menu_screen.dart:650,655,676` | About / developer / erase | `info_outlined`, `person_outline`, `delete_forever_outlined` | Outlined | `A`; erase `Exp` | 19 | N |
| `menu_screen.dart:726,783,791` | Accent / PIN dialogs | `palette_outlined`, `edit_outlined`, `lock_open_outlined` | Outlined | Text/OutlinedButton theme | default | N |
| `menu_screen.dart:974-1008,1017` | Accent swatches + custom picker | Code-drawn circles radius 19, 2dp ring, no tick; `flex_color_picker` wheel | 38dp circles | Ring `primary` / `outline`@0.6; swatch `Color(accent)` | 38 | N / third-party wheel |
| `accounts_screen.dart:107-116,121-127,144-171,197,342-370` | Payment-method list | `drag_handle`, code-drawn 8dp tint dot, `delete_outline`, `archive_outlined`, `merge_type`, `add`, `menuPaymentIcon()`, `keyboard_arrow_down` | 48dp drag target; 8dp circle; outlined rows | `TS`; dot `Color(a.color)` or `A`; add `OA` on `A` | default / 8 / 20 / 18 | N list / O glyphs |
| `category_rules_screen.dart:112-121,156,173,284,305,323,334` | Rules | `drag_handle`, `delete_outline`, `add`, `c.iconData`, `keyboard_arrow_down`, `menuTypeIcon()` | 48dp target; 20dp rows | `TS`; delete `Exp`; add `OA` | 18/20/default | N list / O glyphs |
| `edit_home_screen.dart:40,116,174,190`; `edit_insights_screen.dart:40,130,205` | Edit screens | `arrow_back`, `restart_alt`, `lock_outline`, `drag_handle` | 20/22dp; drag proxy radius 18 shadow black@30% | `TP`/`TS`/theme | 20/22 | N screen / O glyphs |
| `widgets/account_avatar_sheet.dart:130-182,226-280,290-294,458-513` | Avatar editor | Code-drawn handle 64×4, 92dp ring, `ProfileAvatar`, `EmojiPicker`, `photo_outlined` in 188dp circle, ring swatches, pager dots | 2dp rings/circles | `TS`@30% handle; ring `Color(avatarRingColors[...])` default coral `#F4A091`; accent ring/dots | 64/92/80/40/188 | N |
| `widgets/avatar_photo_editor.dart:123-187` | Crop editor | Code-drawn 188dp circular frame 2dp, `zoom_out`, Slider, `zoom_in` | Circle + Material controls | `A` frame/slider; `TS` zoom icons | 188 / default | N frame / O glyphs |
| `widgets/profile_avatar.dart:58-114` | Avatar fallback styles | Letter text (default `D`), emoji text, photo image, `CharacterAvatar` | Circle, fill ring@18%, 2dp ring | Ring swatch, letter `TP` | `size` (44/40/etc.) | N |
| `widgets/character_avatar.dart:12-154` | 16 code-drawn characters | `CustomPaint` paths/circles, round-cap strokes 1–2.2dp on 64-unit canvas | Filled shapes; per-character `bg/skin/hair/shirt` hexes at lines 13-28 | Fixed art, identical light/dark; accents e.g. cap `#E8604C`, beanie `#FFD27D`, bucket `#CBD7F2`, shades `#2A2321` | 64 default | N — bespoke approved art |

## 10. Other

### 10.1 Constants / config lists

| Where defined | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `lib/models.dart:19-44` (`kIconChoices`) | 24 category/event icons: `restaurant` Food, `directions_bus` Travel, `local_gas_station` Fuel, `home` Rent, `shopping_bag` Shopping, `receipt_long` Bills, `favorite` Health, `category` Other, `flight`, `hotel`, `coffee`, `shopping_cart`, `directions_car`, `train`, `local_hospital`, `school`, `sports_soccer`, `movie`, `music_note`, `pets`, `fitness_center`, `work`, `savings`, `celebration` | Library Material Icons (filled) | Stored as code points; rendered by `CategoryIcon` / icon grid | Saved `kColorChoices` colour or caller colour (`TS` in menus) | 17–28 depending on tile | O glyphs / N tiles |
| `models.dart:363-412` (`kAccountIconPages`, 4 pages ×10) | 40 account glyph keys: `wallet`=`account_balance_wallet_outlined`, `card`=`credit_card`, `toll`=`toll_outlined`, `receipt`=`receipt_long_outlined`, `rupee`=`currency_rupee`, `bar_chart`, `trending_up`, `payments_outlined`, `percent`, `calculate_outlined`; `cart_outlined`, `coffee_outlined`, `restaurant_outlined`, `directions_car_outlined`, `flight_outlined`, `school_outlined`, `card_giftcard_outlined`, `confirmation_number_outlined`, `bolt_outlined`, `monitor_heart_outlined`; `phone_android_outlined`, `wifi`, `shield_outlined`, `menu_book_outlined`, `directions_bus_outlined`, `build_outlined`, `key_outlined`, `music_note_outlined`, `fitness_center_outlined`, `beach_access_outlined`; `all`=`account_balance` (weight 700), `personal`=`person_outline_rounded`, `business`=`work_outline_rounded`, `home_outlined`, `favorite_border`, `star_border`, `track_changes`, `schedule`, `eco_outlined`, `auto_awesome_outlined` | Library Material Icons | Mostly outlined; `IconThemeData(weight: 700)` only for `all`, else 400 | `TS`, never accent | 26 header / 20 rows / 26 grid | N family rule / O glyphs |
| `models.dart:46-59` (`kColorChoices`) | 12 code-drawn swatches: `#EF6C00 #1565C0 #6A1B9A #C2185B #2E7D32 #009688 #C62828 #FFA000 #795548 #3949AB #827717 #607D8B` | Code-drawn circles | 36dp circle in 48dp target, selected 2dp ring | As listed; ring `TP` | 36/48 | N |
| `widgets/emoji_picker.dart:9-14` (`kEmojiPages`) | 🚀 💎 🌟 🎯 💰 🏆 💼 🏦 💳 🏠 / 🦊 🐼 🐧 🦉 🐢 🐨 🐰 🐻 🦁 🐬 / 🛒 ✈️ 🚗 ☕ 🎁 🎓 🏥 🎬 📚 🛍️ / 🌴 🎨 🎮 🧾 🪙 📈 🏢 🌈 🍀 ⚡ | Emoji literals | Text, 5 columns, selected 1.75dp `A` border radius 10 | Native emoji colours; border `A` | 26sp in 56dp cell | N — curated set |
| `models.dart:137-249` | Default categories & income | `restaurant`, `directions_bus`, `local_gas_station`, `home`, `shopping_bag`, `receipt_long`, `favorite`, `category`; income uses glyph keys `rupee`, `bar_chart`, `calculate_outlined` (via `glyph('calculate')`), `card_giftcard_outlined`, `payments_outlined`, `trending_up`, `star`, `category` | Library Material Icons | Stored code points | `kColorChoices` colours | caller | O glyphs |
| `theme/category_emoji.dart:1-8` | Runtime map only — no literal glyphs | Emoji from `kEmojiPages` | Rendered by `CategoryIcon` (`category_icon.dart:21-41`) as `Text(fontSize: size, height:1, decoration:none)` | Caller colour does **not** tint emoji | caller | N |

### 10.2 Remaining Flutter screens

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / basis |
|---|---|---|---|---|---|---|
| `add_loan_screen.dart:262-263,409,443,471,481,519,560,573` | Loan form | `person_rounded`, `calendar_today_outlined` ×2, `account_balance_outlined`, `keyboard_arrow_down`, `notifications_none_outlined`, `notes_outlined`, `schedule` | 20dp, person in 40dp `A`@12% circle | `A` / `TS` | 20 | N tile / O glyphs |
| `new_group_screen.dart` | — | **No icons in this file** | — | — | — | — |
| `split_bill_screen.dart:204,227,282,301,311,385-420` | Group/payer/note rows | `groups_outlined`, `person_outline`, `edit_outlined`, code-drawn 2dp accent ring on 40dp avatar | 20dp popup/FormRow glyphs | `TS`; ring `A` | 20 | N |
| `group_detail_screen.dart:61,67,119,227,242,386` | Group detail | `edit_outlined`, `delete_outline`, `person_outline`, FAB `add`, `arrow_back`; literal `→` in transfer text | 20/22/24dp | `TS`; delete `Exp`; `TP` back | 20/22/24 | N menu / O FAB |
| `qr_cards_screen.dart:165,209,313,228,282` | QR cards | `qr_code_2_outlined`, `push_pin_outlined` ×2, `QrImage` file image | 20dp; QR 200dp on 220dp white plate / 20dp thumb | `TS`/`A`; plate `#FFFFFF` | 20/200/20 | N tile / O glyph |
| `qr_card_editor_screen.dart:127-139`; `qr_card_viewer_screen.dart:59,80` | QR editor/viewer | `add_photo_alternate_outlined` 28dp `A`, `arrow_back` 22dp `TP`, `QrImage` | Outlined / image | as noted | 28/22 | N |
| `sync_screen.dart:557,588,604,611,673-677,693-705,731,743,763,771,804,833,843,876,909` | Sync screen | `link`, `sync` ×3, `qr_code`, `qr_code_scanner` ×2, spinner, `qr_flutter` QR, `stop` ×2, `web`/`smartphone`, `upload`/`download`, `wifi`, `history` | Mostly stock default sizes | `Colors.green #4CAF50` for linked `Icons.link`; otherwise theme defaults; QR white bg / black modules | default / 16 spinner / 200-240 QR | O — raw colour + stock widgets |
| `use_on_computer_screen.dart:268-801` | LAN pairing | `laptop_mac_outlined` ×2, `wifi`, `chevron_right` ×2, `stop_circle_outlined`, `copy_all_outlined`, `ios_share_outlined`, `refresh`, `qr_code_scanner_outlined`, `delete_outline`; code-drawn 7dp status dot, `QrImageView`, `_LinkArtPainter` laptop+phone+check+dotted link | 16-20dp; art 280×190 with strokes 1.5/1.8/2.4 | `A`, `TS`, `Exp`; dot `Inc`; art `Border`/`Field`/`Track`/`A`@22% | 16-20 / 124 QR / 280×190 | N (except library QR) |
| `lock_screen.dart:99-124,163,175` | PIN gate | `Icons.lock` 32dp `scheme.primary`; 4 `AnimatedContainer` dots 18dp; `backspace_outlined`; spinner | Filled / outlined / code-drawn | `primaryContainer`@50%, `surfaceContainerHighest`, `onSurface` | 32/18/default/20 | O — scheme colours |
| `database_problem_screen.dart:39-43` | DB failure | `warning_amber_rounded` 48dp | Material rounded | `colorScheme.error` | 48 | O |
| `scan_screen.dart:71-104` | QR scanner | `flutter_zxing` `ReaderWidget` overlay + flashlight; spinner | Library-owned | library-owned / `Colors.white` spinner | library | O |
| `web_access_screen.dart:79-157` (**unreachable**: `kEnableCloudSync=false`) | Cloud/sync | `sync`, `download_outlined`, `link` ×2; red text label | Stock | theme defaults; `#F44336` text | default | O |
| `widget_picker_screen.dart:29-40,112-125` | 9 widget providers | `today_outlined`, `calendar_month_outlined`, `add_circle_outline`, `handshake_outlined`, `view_week_outlined`, `bar_chart_outlined`, `history`, `people_outline`, `show_chart`; fallback `widgets_outlined` | 19dp in 40dp `CircleAvatar` | `A` on `A`@14% | 19 | N tile / O glyphs |
| `category_entries_screen.dart:34-38,88` (**reachable only from dead History code**) | Category header / delete | `CategoryIcon` 22dp, `Icons.delete` swipe action | Code point / emoji; slidable default | Category colour; `OA` on `Exp` | 22/default | N |
| `account_picker_menu.dart:50-125`; `account_switcher_sheet.dart:171-465,682-727` | Account pickers | `AccountIcon.all`/`forLedger` (Material glyph or emoji), `add`, `Icons.account_balance_wallet_outlined` fallback, code-drawn dashed 1.5dp tile (4dp dash/3dp gap, radius 12), dots | 26 header / 20 rows / 26 grid | `TS`; selected 1.75dp `A` ring; dashed `A` | 26/20 | N |
| `range_picker_dialog.dart:29-37,190-198,260-272` | Date range dialog | `keyboard_arrow_down`, `chevron_left`, `chevron_right`; code-drawn scrim/surface | 14 / 20dp | Hardcoded `#8A9390`; scrim black@60%, surface `#181E1C`, border white@8% | 14/20 | O — dark-only hardcoded dialog |
| `main.dart:131-152` | Wide-rail tab icons (dup of §1) | `home(_outlined)`, `receipt_long(_outlined)`, `bar_chart(_outlined)`, `menu_book(_outlined)` | Material | `A`/`TS` | 22 | O |

`lib/security.dart`, `app_shortcuts.dart`, `app_snack_bar.dart`, `backup_password.dart`, `delete.dart`, `merchants.dart`, `category_rules.dart` (data), `amount_field.dart`, `pinned_save_bar.dart`, `entry_actions.dart`, `avatar_name_field.dart` contain **no icons or emoji**.

### 10.3 Web UI (`webapp/`) — loaded by `index.html:22-34` unless noted

| Where used | Represents | Source / exact glyph | Shape / style | Colours | Size | Era / status |
|---|---|---|---|---|---|---|
| `js/icons.js:5-45` | Live icon set: `home,history,insights,lent,plus,search,sync,bank,eye,grid,chevron-left/right/down,close,trash,laptop,copy,share,check,grip,minus` + `food,travel,fuel,rent,shopping,bills,health,other` | Inline SVG paths, `currentColor`, `stroke-width=1.8`, round caps; `grip` uses filled dot grid | Default 20dp; fallback `other` | `currentColor` | 13-28 at call sites | N — live |
| `js/shell.js:7-16,64-69,134-135` | Tabs, avatar, FAB, sync, search | `icon(home/history/insights/lent)` 22dp; filled person avatar; `PLUS` stroke 2.2; `sync` + 7dp status dot; `search` | Inline SVG / CSS | `TS-web #8A9390` idle, `--accent #B8483C` active; dot `--ok #2DD4BF`; FAB `onAccent` on accent | 16-26 | N |
| `js/drawer.js:77-151` | Back / close / category chips / big category | `icon('chevron-left',18)`, `icon('close',18)`, `icon(S.iconOf(cat),13/28)` | 22dp tile r7 / 52dp tile r16 | `TS-web`; category `--c` + 14% tint | 13/18/28 | N |
| `js/pages/home.js:147-375`; `history.js:56-105`; `insights.js:92`; `lent.js:73`; `stats.js:26-63` | Account, pager, edit-home, categories, grip, minus/plus, expand | `bank`, `chevron-left/right`, `grid`, `icon(S.iconOf(cat))`, `grip`, `minus`, `plus`, `chevron-down` | 14-22dp in 36dp tiles | `--text-2 #A3ABA8`, `--text-3 #8A9390`, `--accent`, category `--c` | 14-22 | N |
| `js/pairing.js:158-267` | Phone/laptop markers, QR | Inline phone SVG stroke 1.8, laptop SVG stroke 1.7, vendor QR PNG | 18-20dp; QR 232dp white plate | `onAccent` on accent; accent on accent@8%; black QR / `#FFFFFF` | 18/20/232 | N |
| `css/components.css:23-73`; `css/tokens.css:3-50` | Icon buttons / tiles / palette | Code-drawn 40dp circle, 36dp tile radius 11 | CSS vars, tints 8/14/30/35% | Dark-only: `#0A0E0D #101514 #F5F7F6 #A3ABA8 #8A9390 #B8483C #2DD4BF #FF8A75 #6FD6A0` | 36/40 | N, dark-only |
| `icons.svg:2-28`; `app.js:10,118-417` | 27 legacy symbols `i-home,i-history,i-insights,i-lent,i-settings,i-search,i-add,i-sync,i-custom,i-eye,i-eye-off,i-left,i-right,i-close,i-edit,i-copy,i-trash,i-calendar,i-note,i-event,i-wallet,i-up,i-down,i-check,i-more,i-pie,i-receipt` | SVG sprite, `currentColor`, stroke 1.7-2, round caps; `i-more` filled circles | Referenced by `ic()` in legacy `app.js` | `currentColor` | 18-24 per legacy CSS | **Legacy**: `index.html` does not load `app.js`; only precached in `sw.js:6` |
| `index.html:9,10`; `manifest.webmanifest:12-13`; `js/shell.js:128`; `js/pairing.js:210` | Favicon / PWA icons / brand marks | Images `assets/logo.png`, `icon-192.png`, `icon-512.png` | Raster images | theme-color `#006A60` | 16-512 | Images |
| Android launcher/shortcut vectors and launcher PNGs | Launcher / shortcuts | `android/app/src/main/res/drawable/ic_shortcut_{add,link,qr,widgets}.xml`, `mipmap-*/ic_launcher.png`, debug blue variant in `src/debug/res` | Vector/raster images | Separate Android palette | 48dp etc. | Images |

### 10.4 Android home-screen widgets (text-as-icon glyphs)

`android/app/src/main/res/layout/widget_quickadd.xml:31,71,111` uses `−`, `+`, `⇄` at 12-13sp in coloured badge backgrounds; `widget_lent.xml:36` uses `⇄` 12sp; `widget_recent.xml:44` uses `›`; `widget_people.xml:91,185,279` and `widget_recent.xml:83,170,257` use letter avatars (`S`, `R`, `G`, `M`) at 11sp; `widget_strip.xml:73`, `widget_topspend.xml:32`, `widget_recent.xml:35` use `@drawable/widget_ic_lock` (image drawable). Colours come from `values/widget_colors.xml:4-28` (`#C43E30`, `#1D8A56`, `#3E5A8A`, `#FAF9F5`, etc.), a separate palette from the Flutter app. These are native widget previews/surfaces, not Flutter widgets.

---

## a) Distinct icon libraries / styles in use

1. **Flutter Material Icons** (`package:flutter/material.dart`, `Icons.*`) — 189 distinct names found in `lib/`. Mixed filled / `_outlined` / `_rounded` variants. Account glyph family uses variable-font weight 400/700 via `IconThemeData` rather than explicit stroke width.
2. **`flutter_svg` custom SVGs** (`^2.5.0`) — 5 assets: `assets/icons/nav_{home,history,insights,ledger,lent}.svg`. All 24×24, `fill=none`, literal `stroke="#000"` overridden at runtime by `ColorFilter.mode(..., srcIn)`, stroke-width 1.8, round cap/join.
3. **Emoji text** — 40 curated literals in `kEmojiPages`; runtime emoji for accounts, avatars and categories rendered as `Text`, not vector icons.
4. **Code-drawn Flutter glyphs** — `CustomPaint` painters (Today ring, event thread line, `_LinkArtPainter`, 16 character avatars), `Container`/`AnimatedContainer` dots/pills/rings/dashes, `Divider`, `CircularProgressIndicator`, gradient scrims, letter avatars, Unicode arrows (`↓`, `↑`, `→`, `⇄`, `−`, `+`, `›`).
5. **Raster images** — `assets/icon/app_icon.png`, app-private receipt/avatar/QR photos, `webapp/assets/logo.png`, `icon-192/512.png`, Android launcher/mipmap assets.
6. **External widgets with glyphs** — `qr_flutter` (`QrImageView`), `flutter_zxing` scanner overlay/flashlight, `flex_color_picker` colour wheel.
7. **Web live style** — `webapp/js/icons.js` inline stroke SVG (`stroke-width=1.8`, `currentColor`), plus inline SVG in `shell.js`, `drawer.js`, `pairing.js`, and CSS-drawn dots/pills; dark-only token palette.
8. **Web legacy style** — `webapp/icons.svg` sprite (stroke 1.7-2.0, `currentColor`) used only by the unloaded `app.js`.
9. **Android widget style** — text glyphs and native drawables with a separate palette (`widget_colors.xml`).

## b) Distinct colours used for icons

- **App semantic roles** (dark / light): accent `#7BDCC0 / #0E8C76` (seed-overridden), onAccent `#04201A / #FFFFFF`, textPrimary `#ECF3F0 / #14201D`, textSecondary `#8E9E99 / #5C6B67`, expense `#F2A092 / #B84B3C`, income `#8FD3A9 / #23784A`, warn `#E9C27A / #8A6411`, lent `#A9A6F0 / #5B57C9`, surface2 `#18221F / #EFEDE7`, card `#121A18 / #FFFFFF`, background `#0B100F / #F5F3EE`, hairline/cardBorder `#0FFFFFFF / #1414201D`, field `#12FFFFFF / #0D000000`, selectedFill `#24FFFFFF / #1414201D`, track `#1AFFFFFF / #14000000`, shadow `#59000000`.
- **Bespoke token pairs / raw values:** collapsing divider `#1E2623` dark / `#DCE5E1` light; delete-category badge `#FFE5484D`; QR white plates `#FFFFFF`; QR modules library black; raw `Colors.green #4CAF50` (`sync_screen.dart:557`); raw `Colors.red #F44336` (unreachable web-access text); raw `Colors.white`, `Colors.black`@0.6/0.3; range-dialog `#8A9390`, `#181E1C`, white@8%.
- **Category / swatch sets:** 8 palette colours `#7BDCC0 #E7BC73 #8EA7F2 #BE9CEB #F2A092 #7FCBEA #EE9DB9 #A8CF7F`; 12 `kColorChoices` `#EF6C00 #1565C0 #6A1B9A #C2185B #2E7D32 #009688 #C62828 #FFA000 #795548 #3949AB #827717 #607D8B`; legacy defaults `#607D8B` and `#009688`; avatar ring default coral `#F4A091`.
- **Character avatar art:** fixed per-character hexes at `character_avatar.dart:13-28`, e.g. `#F6B5A8` bg, `#3A2A22` hair, `#2F4858` shirt; accessories `#E8604C`, `#FFD27D`, `#CBD7F2`, `#2A2321`, `#F4A091`; blush `#EF8A80`@35%, nose `#784628`@55%.
- **Report-only fixed light palette:** `#111827`, `#6B7280`, `#E5E7EB`, `#B91C1C`, `#047857`, `#0E8C76`, `#EFEDE7`, `#5C6B67`.
- **Web dark-only:** `#0A0E0D`, `#101514`, `#F5F7F6`, `#A3ABA8`, `#8A9390`, `#B8483C`, `#FFFFFF`, `#2DD4BF`, `#FF8A75`, `#6FD6A0`, category hexes in `css/tokens.css`; theme-color `#006A60`.
- **Android widgets:** `#FAF9F5`, `#E4E0D6`, `#181C1B`, `#6D726E`, `#C43E30`, `#1D8A56`, `#4A5D7A`, `#FBE8E6`, `#E0F2EC`, `#E3E6EC`, `#3E5A8A`, etc. (`widget_colors.xml`).

## c) Inconsistencies observed

- **Two nav systems for the same four tabs:** phone uses custom 1.8-stroke SVGs; wide layout uses stock Material filled/outlined glyphs at weight 400/700.
- **Stroke/weight contradictions:** `Sizes.accountIconStroke = 1.75` and `accountIconStrokeWidth()` (1.75, bank 2.5) are documented but *not* used by `AccountIcon`, which uses `IconThemeData(weight: 700/400)`. SVG assets use 1.8; web `icons.js` uses 1.8; web legacy sprite uses 1.7-2.0.
- **Mixed outline/filled for the same concepts:** Home is `home_outlined`/`home` on wide rail but a custom outline SVG on phone; `qr_code`, `qr_code_2_outlined`, `qr_code_outlined`, `qr_code_scanner`, `qr_code_scanner_outlined` coexist; `close` vs `close_outlined`; `more_horiz` vs `more_vert` vs `more_vert_rounded`; `calendar_today_outlined` vs `calendar_today` (filled) vs `calendar_month_outlined`; `ios_share` vs `ios_share_outlined`; `lock_outline` vs `lock_outlined`.
- **Duplicate payment glyph families:** `paymentIconForType()` and `menuPaymentIcon()` both map cash/bank/card/wallet/other; only the latter handles `ewallet`/`wallet` aliases. Bank glyph `account_balance_outlined` denotes *payment* in one place and `account_balance` denotes *All Accounts* in another.
- **Enum/asset duplication:** `assets/icons/nav_lent.svg` exists but is not in `FloatingBottomBar._assets`; it is reused as a loan empty-state glyph.
- **Size spread:** glyphs appear at 12, 14, 16, 17, 18, 19, 20, 22, 24, 26, 28, 32, 48dp, plus many “default” sizes in `IconButton`/`TextButton`/`SlidableAction`. Tokens exist (`Sizes.iconGlyph=19`, `navIcon=22`, `accountIcon=26`, `formRowIcon=20`) but are not uniformly applied.
- **Container shapes differ:** empty-state 44dp circle @8% accent; settings badge 36dp radius 10; summary tiles 40dp radius 12; category tiles 32/36dp radius 10 with 14% tint; payment tiles 72dp radius 16; FAB 64dp circle; share trigger 34dp circle; picker tile 40dp radius 12; live preview 60dp radius 16; chips/pills radius 18/999. Account glyphs deliberately have **no** container.
- **Emoji next to vector icons:** category tiles and account/ledger icons can switch between emoji text and Material glyphs; avatars switch between letter, emoji, photo and code-drawn character. Selection rings/borders differ (1.75dp accent in emoji picker, 2dp accent rings on avatars/swatches).
- **Raw colours beside tokens:** `Colors.green` in Sync, `Colors.red` in unreachable web access, `Colors.white`/`Colors.black` badges, hardcoded `#8A9390`/`#181E1C` in the dark-only range dialog, fixed light-only report palette, dark-only web palette, separate Android widget palette, seed-derived accent that changes all `A` glyphs at runtime.
- **Theme asymmetry:** report/share card icons are always light-mode colours; the PWA has no light theme; `CategoryTile` uses the stored raw `0xFF...` colour in both themes even though `CategoryPalette` exists.
- **Unreachable / dead glyphs:** History dead views (`add`, `category_outlined`, `drag_handle`, `event_outlined`), unreachable `web_access_screen.dart` (`sync`, `link`, `download_outlined`), legacy `webapp/app.js` + `icons.svg` not loaded by `index.html`, mojibake string at `main.dart:589`.
- **Token drift:** `AppFilterChip` uses 36dp/18 radius while `DesignTokens.chipHeight=32`/`chipRadius=16`; `Sizes.segmentedHeight=48` vs `DesignTokens.segmentedHeight=44`; several `DesignTokens.menu*`/`list*` values are unused locally.

## d) Icons defined but unused (verified in code)

- `lib/widgets/menu_icons.dart:10` — `menuAddIcon = Icons.add`; no use in `lib/` (only tests).
- `lib/models.dart:460` — `accountIconStrokeWidth()` never called.
- `lib/widgets/form/form_sheet.dart:51-64` — whole `FormSheetValue.iconData` getter is never read; its `Icons.emoji_emotions_outlined` (`:52`), wallet fallback (`:63`) and icon lookups are effectively unused.
- `lib/widgets/form/form_sheet.dart:537,562` — `Icons.category` and `Icons.account_balance_wallet_outlined` grid fallbacks appear unreachable (not runtime-proven).
- `lib/screens/widget_picker_screen.dart:39` — `Icons.widgets_outlined` fallback unreachable: all nine registered providers match cases at `:30-38`.
- `assets/icon/dhadda-logo.svg`, `dhadda-logo-fg.svg`, `dhadda-logo.xml` — not declared in `pubspec.yaml` assets and not referenced in Android/Dart/web code; only `assets/icon/app_icon.png` and `app_icon_fg.png` are used by the launcher-icon config (`pubspec.yaml:115-125`).
- `webapp/js/icons.js:21,23,24` — `laptop`, `share`, `check` are defined but no `icon(...)` call uses them in the live UI. `copy` and `trash` (`:17,:20`) are used only by the unloaded legacy `app.js`.
- `webapp/icons.svg` symbols not used by `app.js`: `i-search`, `i-up`, `i-check`, `i-note`, `i-event` (and the whole sprite is legacy/unloaded).
- `lib/theme/category_palette.dart` and `AppColors.categoryPalette` (`palette.dart:94`) are defined but not referenced by any widget in `lib/`.

**Uncertain / not asserted:** the exact intent of `main.dart:589`'s mojibake glyphs; live accent hex (seed-dependent); sizes marked “default”; the reachability of the two `form_sheet.dart` fallbacks (static inspection only); and asset colours inside `assets/icon/app_icon.png`.
