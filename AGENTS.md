# Dhadda: agent rules

OpenCode loads this file automatically at the start of every session. Follow it without being asked.

## 1. Where to work (read first)

- Work ONLY in the main project folder `C:\Users\obino\Desktop\Dhadda`, on the branch that is already checked out there. Do not create worktrees. Do not create or switch branches: the user switches branches himself. Today the branch is `widgets-v2`; other branches exist (`sync`, `web-v2`).
- If your working directory contains `\worktree\`, STOP before editing anything and tell the user: "This session is in a worktree. Please start it in C:\Users\obino\Desktop\Dhadda." Continue only if the user then says "continue in the worktree". In that case: first run `git merge <the main folder's branch>` inside the worktree (stop on conflicts); at the end run `git -C "C:\Users\obino\Desktop\Dhadda" merge --ff-only <this worktree's branch>` (stop if it refuses). Never copy files between checkouts as a substitute for merging.
- Only one session writes to the project at a time.

## 2. Start of every session

- Run `git status --short` and `git log --oneline -5`. Read the last 5 entries of `docs/SESSION_LOG.md` and `PROJECT_CONTEXT.md` if they exist.
- If the task says a file must already exist and it does not, SEARCH before stopping:
  1. `git ls-files | Select-String "<name>"`, then `Get-ChildItem -Recurse -Filter "<name>"` inside `android\app\src`, `lib`, `docs`, `tool`
  2. `git worktree list`, and look in every other path it lists
  3. `git branch -a`, then `git log --all --oneline -- <path>`
  4. If found on a committed branch: `git checkout <branch> -- <path>`. If found only as an uncommitted file elsewhere: `Copy-Item` it (never move or delete the source).
  5. Report each one as `BROUGHT IN: <path> FROM <where>`. Stop only if it is nowhere.

## 3. How to work

- Do only what the task says. List other ideas at the end of your report; do not do them.
- Run one command at a time. A Flutter build can take 3 minutes: wait for it.
- PowerShell 5.1: use `;` instead of `&&`. Edit files with your editor tools only. NEVER use PowerShell `-replace`, `Set-Content` or `Out-File` on source files: it corrupts Devanagari text such as the rupee sign.
- Stop and report only when: a needed file is missing everywhere (section 2), a build or check fails for a reason you cannot trace to your own edit, a merge has conflicts you cannot resolve by keeping both sides, or the task is ambiguous in a way the repo cannot answer.

## 4. End of every task (all steps, in this order)

1. Checks pass. Widget tasks: `dart run tool/check_widgets.dart widget_<name>`, then `flutter build apk --debug`.
2. Append an entry to `docs/SESSION_LOG.md` (format in section 9). If you added or renamed something other sessions need (classes, resources, files), add 1 to 3 lines under `## Widgets` in `PROJECT_CONTEXT.md`.
3. Commit with explicit paths: `git add <paths>` then `git commit -m "<area>: <what>"`. One commit per task. Stage only files your task changed.
4. Install on the phone. Run `adb devices` first.
   - Dev app (debug build): `flutter build apk --debug`, then `adb install -r build\app\outputs\flutter-apk\app-debug.apk`. Do this every task.
   - Production app (release build): `flutter build apk --release`, then `adb install -r build\app\outputs\flutter-apk\app-release.apk`. Do this when the task changes widgets, or when the user says "release".
   - If an install fails, STOP and report. Never uninstall.
5. Final report: task, commit hash, gates (last lines), installed on dev yes or no, installed on production yes or no, files changed, anything left for later.

## 5. NEVER (unless the user asks in this session)

- `git add -A`, `git add .`, `git reset --hard`, `git clean`, `git checkout .`, `git restore .`, `git push --force`, deleting branches or worktrees
- `adb uninstall`, `adb shell pm clear` (they delete the user's data)
- editing files outside the task's file list
- staging files your task did not change. These often show as modified from other work: `webapp/`, `lib/sync/`, `scripts/`, `test/use_on_computer_test.dart`, `windows/flutter/generated_*`

## 6. Project facts (keep short and true; update when they change)

- Flutter app with native Android home-screen widgets.
- Widget code: providers in `android/app/src/main/kotlin/com/dhadda/expense/DhaddaWidgets.kt`; data from `WidgetSnapshot.load()` in `WidgetData.kt`; layout rules in `docs/WIDGET_RULES.md` (allowed tags only: FrameLayout, LinearLayout, RelativeLayout, TextView, ImageView, ImageButton, Button, ProgressBar; never `<View>`).

## 7. Dev build icon (standing rule — maintain this)

- The dev/debug build (`com.dhadda.expense.dev`, the `.dev` `applicationIdSuffix`) MUST use the **blue** launcher icon. The production app keeps the normal (non-blue) icon. Never swap these, and never ship the blue icon in a release.
- The blue asset set lives in `android/app/src/debug/res/`: `mipmap-*/ic_launcher.png` and `drawable-*/ic_launcher_foreground.png`. Preserve it whenever launcher or branding assets are changed — if icons are regenerated, regenerate the blue debug set too and verify the installed dev app shows blue.
- These files must be COMMITTED to git, otherwise every checkout other than the main folder loses the blue icon. Check with `git ls-files android/app/src/debug/res`. If it lists nothing, or `git check-ignore -v android/app/src/debug/res` shows an ignore rule, tell the user. Never delete the debug resource overlay.

## 8. Widgets: dev and production apps (standing rule — maintain this)

- The production app (`com.dhadda.expense`, red icon) is the release build. The dev app (`com.dhadda.expense.dev`, blue icon) is the debug build. BOTH are built from the SAME checkout (the main folder), so they get the same widget list and design automatically. Never copy or mirror files between checkouts or worktrees to keep them in step.
- A widget task is finished only when it works in BOTH apps: build and install the debug AND release builds (section 4) and check the widget picker of each.
- Current widget set: Today, Month, Lent, Quick add, Strip, Top spend, Recent. Planned: People, Week.
- If a widget shows in one app's picker but not the other, the cause is a stale install or a build from a different checkout. Rebuild both from the main folder and reinstall both.
- Android home-screen widgets have no web equivalent: the web parity rules below do not apply to widget-only tasks.

## 9. Android <-> Web design parity (standing rules)

- Android leads, web follows. `design/PARITY.md` is the contract; `design/tokens.json` feeds the web tokens via `scripts/sync_tokens.py`.
- Any task that changes Android UI (layout, colours, text, spacing, a new screen, section or setting) must, in the SAME task, update the web UI, tokens.json (then run `python3 scripts/sync_tokens.py`) and `design/PARITY.md`. If the web part cannot be done now, set the row to "web pending" in PARITY.md with the reason.
- Never hard-code colours, radii or spacing in web components; use the CSS variables from `design/tokens.css` or the Flutter theme roles fed by `lib/theme/tokens.g.dart` (both generated from tokens.json).
- Do not add a feature to only one platform unless it is listed under "Intentional differences" in `design/PARITY.md`.
- The "no selected pill / no background" rule applies to popup/menu ROWS only. Segmented controls and tab switchers MUST show a rounded selected-segment pill.
- Web changes are presentation only. Never touch storage keys, schema, sync or import/export format.
- When the user says "sync web" (or "sync web with Android"): read "Last synced Android commit" in PARITY.md; run `git log --oneline <hash>..HEAD -- <Android UI paths>` and `git diff <hash>..HEAD -- <Android UI paths>`; apply every UI change to the web; update tokens and PARITY.md; set the new "Last synced" hash; summarise in 10 lines or fewer.

See `design/DESIGN_SYSTEM.md` for the token/layout/component reference and `design/reference/dhadda-mock.html` for the approved mock (read in slices).

## 10. Branch notes (apply only when that branch is checked out)

- **Branch `sync`:** Prompt 2 adds an end-to-end encrypted cloud sync contract. The phone is the source of a random 256-bit vault key; the key and bearer token travel only in the pairing-link fragment, never in requests. The Cloudflare Worker/D1 stores `{t,id,ua,d,iv,ct,seq}` ciphertext rows only. LWW is by `ua`, ties by larger `device_id`; server keeps tombstones 180 days. Sync code: `lib/sync/cloud_sync.dart`, `webapp/sync.js`, `sync-server/`. Never log tokens/keys or touch app data on a device. See `design/SYNC_PROTOCOL.md`.
- **Branch `web-v2`:** an experimental separate lightweight web app lives in `web-v2/` (plain JS/CSS, generated `tokens.css`). It is a presentation-only prototype: do not change Android, sync/packaging or the real store from it. See `design/WEB_V2_REPORT.md` and `design/FEATURE_MATRIX.md`.

## 11. SESSION_LOG.md entry format (newest at the bottom)

```
## YYYY-MM-DD - <task name>
- Commit: <short hash>
- Done: <1 to 3 lines>
- Brought in from elsewhere: <none, or the BROUGHT IN lines>
- Gates: check <pass/fail>, build <pass/fail>; installed dev: <yes/no (reason)>; installed production: <yes/no/not needed>
- Next: <1 line>
```
