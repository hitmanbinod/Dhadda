# PART A: RULES FOR EVERY SESSION

## A0. Golden rules
1. ONE integration branch holds the truth: the branch checked out in the MAIN project folder (the first line of `git worktree list`). Today it is `widgets-v2`. All finished work must end up on it.
2. ONE session writes to the project at a time. If the user says another session is still running, STOP.
3. Find out where you are and what exists (A1) before changing anything. Never assume.
4. Prerequisites are YOUR job. If the task needs a file, resource or class that is missing, run the Missing-File Search (A3) yourself before saying anything to the user.
5. A task is finished only when ALL of these are true: checks pass, work is committed, the app is installed on the phone, the work is on the integration branch, the session log is updated (A4).
6. Small exact edits. Touch only the files the task names. Never "improve" anything else.
7. Never destroy anything (see A2 NEVER list).

## A1. Session start (do in order, report in at most 10 lines)
Run these one at a time (PowerShell 5.1: use `;` not `&&`, use `Select-String` not `grep`):
```
git rev-parse --show-toplevel
git branch --show-current
git worktree list
git status --short
git log --oneline -5
```
1. Decide: am I in the MAIN folder or in a worktree? I am in a worktree if my path contains `\worktree\` or differs from the first path of `git worktree list`.
2. INTEGRATION = the branch checked out in the main folder: `git -C "<main folder>" branch --show-current`.
3. If I am in a worktree:
   a. Check the main folder for uncommitted work: `git -C "<main folder>" status --short`. If it lists app files (android/, lib/, res/, docs/) that this task may need, STOP and tell the user: "Commit your pending work in the main folder first, then start a new session." Do not copy files around.
   b. Otherwise bring this worktree up to date: `git merge <INTEGRATION>`. If it reports conflicts, STOP and report.
4. Read `PROJECT_CONTEXT.md` and the last 5 entries of `docs/SESSION_LOG.md`, if they exist.
5. Prerequisite check: list every file, resource and class the task says must already exist. Verify each one exists. For each missing one, run A3 now.
6. Print: location, branch, INTEGRATION, base commit, prerequisites OK or what was found by A3. Then start the task.

## A2. During the session
- Do exactly the steps in the task. If you notice something else worth changing, list it in the final report. Do not do it.
- STOP and report only when: A3 found nothing anywhere, a build or check fails for a reason you cannot trace to your own edit, a merge has conflicts, or the task is ambiguous in a way the repo cannot answer.
- Do NOT stop for a missing prerequisite until A3 has run.
- Do not ask questions the repo can answer. Read the code first.
- Run one command at a time. A Flutter build can take 3 minutes: wait for it. Use `flutter build apk --debug`, never `flutter run`.
- Edit files only with your editor/patch tools. NEVER edit files with PowerShell `-replace`, `Set-Content` or `Out-File`: Windows PowerShell can corrupt Devanagari text such as the rupee sign.
- Stage files by explicit path only.
- Files that often show as modified but are not yours: `webapp/*`, `lib/sync/*`, `scripts/*`, `test/use_on_computer_test.dart`, `windows/flutter/generated_*`. Never stage them unless the task names them.

NEVER (without the user explicitly asking in this session):
- `git add -A`, `git add .`, `git reset --hard`, `git clean`, `git checkout .`, `git restore .`, `git stash drop`, `git push --force`, deleting branches or worktrees
- `adb uninstall`, `adb shell pm clear`, or anything that deletes app data
- editing files outside the task's file list
- switching branches in the MAIN folder

## A3. Missing-File Search (run before reporting anything missing)
For a file named NAME (or a class/resource), in this order:
1. In this checkout: `git ls-files | Select-String "NAME"`, then `Get-ChildItem -Recurse -Filter "NAME" -ErrorAction SilentlyContinue | Select-Object FullName` (search only `android\app\src`, `lib`, `docs`, `tool`, not `build` or `.dart_tool`).
2. For code: `Select-String -Path android\app\src\main\kotlin\* -Pattern "class NAME"`.
3. In every other checkout: for each path from `git worktree list`, repeat step 1 there.
4. In history: `git branch -a`, then `git log --all --oneline -- "path/of/NAME"`.
5. If found on a COMMITTED branch: bring it in with `git checkout <branch> -- <path>`.
6. If found only as an uncommitted file in another checkout of THIS repo: copy it with `Copy-Item` (never move or delete the source).
7. Whenever you copy or check out something this way, write one line in the final report and the session log: `BROUGHT IN: <path> FROM <where>`.
8. If not found anywhere: STOP and say exactly which file, and every place you searched.

## A4. Session end (in this order)
1. Gates for the task pass. For widgets: `dart run tool/check_widgets.dart widget_<name>` and `flutter build apk --debug`. Paste the last lines of each. If a gate fails, STOP (A2).
2. Update the log. Append to `docs/SESSION_LOG.md` (create it if missing) using the format in A5. If the task added or renamed something other sessions must know (a provider class, resource names, data fields, new files), add 1 to 3 lines under a `## Widgets` heading in `PROJECT_CONTEXT.md` (create the heading if missing).
3. Commit. Stage only the task's files plus the two docs above: `git add <explicit paths>`, then `git commit -m "<area>: <what>"` (example: `widgets: add Recent widget (S3)`). Run `git status --short` and confirm nothing of yours is left unstaged or uncommitted.
4. Install on the phone (this build must contain all merged work):
```
adb devices
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```
   - If exactly one device is listed as `device`, install on it. If several, use `adb -s <serial> install -r ...` on the one the user names. If none, skip and say so.
   - If install fails (for example INSTALL_FAILED_UPDATE_INCOMPATIBLE), STOP and report. Never uninstall.
5. Put the work on the integration branch.
   - In the MAIN folder: you are already on it. Done.
   - In a worktree: `git -C "<main folder>" merge --ff-only <this worktree's branch>`. This works because A1 merged INTEGRATION in first. If it refuses (the main folder moved or has conflicting local changes), STOP and report the exact message. Do not force.
6. Print the final report (A5).

## A5. Formats
SESSION_LOG.md entry:
```
## YYYY-MM-DD - <task name>
- Location: <path>; branch <name>; commit <short hash>
- Done: <1 to 3 lines>
- Brought in from elsewhere: <none, or the BROUGHT IN lines>
- Gates: check <pass/fail>, build <pass/fail>; installed: <yes (serial) / no (reason)>
- On integration branch: <yes (hash) / no (why)>
- Next: <1 line>
```
(Use `Get-Date -Format yyyy-MM-dd` for the date. Keep the newest entries at the bottom. When the file passes 30 entries, summarize the oldest 20 into one short paragraph.)

Final report to the user:
```
SESSION REPORT
Task: ...
Location / branch / integration branch: ...
Prerequisites: OK | brought in: ...
Commit: <hash> <message>
Gates: check ..., build ...
Installed on phone: yes (serial) | no (reason)
On integration branch: yes (hash) | no (why)
Files changed: <git diff --stat of the commit>
Left for later (not done): ...
Next step for the user: ...
```
