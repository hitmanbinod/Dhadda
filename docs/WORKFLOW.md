# Workflow — how to work on Dhadda safely

## Before starting every task

1. Read `AGENTS.md`, `docs/PROJECT_CONTEXT.md` and `docs/DESIGN_SYSTEM.md`.
2. Work only in `C:\Users\obino\Desktop\Dhadda`, on one task branch. The owner
   switches branches; do not create extra worktrees or switch branches yourself.
   If the folder contains `\worktree\`, stop and tell the owner.
3. Run `git status --short` and `git log --oneline -5`. If someone else has
   uncommitted or untracked work, leave it alone and mention it in your report.
4. Check `git stash list` and `git worktree list` before any git cleanup.

## During the task

- Do only what the task says. List other ideas at the end; do not do them.
- Keep the app minimal. No new dependencies without asking. Follow the design
  system: no new colours, icons or spacing.
- Edit with editor tools, never PowerShell `-replace`, `Set-Content` or
  `Out-File` on source files — they corrupt Devanagari text. PowerShell 5.1
  uses `;` instead of `&&`.
- Run one long command at a time. A Flutter build can take 3 minutes; wait.
- Small, logical commits with explicit paths. Never `git add -A`, `git add .`,
  force push, `reset --hard`, `clean`, uninstall, or delete branches/worktrees.
- Stage only the files your task changed. Other sessions' files often show as
  modified; do not stage them.

## Before finishing (every task)

```text
flutter pub get
flutter analyze --no-fatal-infos
flutter build apk --debug
```

Both checks must pass and the analyzer error/warning count must not increase.
Widget tasks also run `dart run tool/check_widgets.dart widget_<name>`.
If the web UI changed, verify it still serves (`python -m http.server 8099
--directory webapp`). Then:

1. Commit with a clear message, e.g. `history: align filter chip spacing`.
2. Update `docs/PROJECT_CONTEXT.md` and `docs/CHANGELOG.md`; if UI changed,
   also `docs/DESIGN_SYSTEM.md` and `design/PARITY.md` (or mark the row
   "web pending" with a reason).
3. Append a `docs/SESSION_LOG.md` entry with commit, done, gates and next step.
4. Check `adb devices`, then install and tell the owner the exact command:

```text
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```

Use `flutter build apk --release --obfuscate --split-debug-info=build/symbols` and
`app-release.apk` when widgets change or
when the owner asks for a release. Never uninstall or clear app data.

## Adding a feature — checklist

- [ ] Read the three "READ FIRST" docs and confirm the feature is not already there.
- [ ] Confirm the domain rule: Account (whose books) vs Payment (how paid).
- [ ] Reuse existing tokens/components; no new colours or spacing constants.
- [ ] Keep local-first behaviour; any sync addition must use record-level v2 and
      must not sync groups, receipts or QR card images.
- [ ] Android leads; update the web and PARITY.md in the same task or mark web pending.
- [ ] Add focused tests; run analyze + debug build; update docs and changelog.

## Working with git and GitHub

- `master` is the integration branch; merge a task branch only after its checks
  pass, and prefer `--ff-only` when possible. Never force push.
- `origin` is `https://github.com/hitmanbinod/Dhadda.git`. Keep the repo private:
  it contains personal context. Do not invent a remote URL.
- Before any push, scan tracked files for `*.jks`, `*.keystore`, `key.properties`,
  `local.properties`, `.env`, tokens and passwords. Show the result to the owner.
- The local branches `lan-sync` and `topbar-oneui` (no longer on `origin`) contain behaviour/UI changes.
  Do not merge them as part of housekeeping; keep them until explicitly adopted.
- `archive/` is reference only; never import from it into the app.
