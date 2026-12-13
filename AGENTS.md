# Dhadda: agent rules

Dhadda is a privacy-first, offline expense tracker: a Flutter/Android app with a
phone-hosted LAN web UI. The phone is the host and source of truth — no cloud,
no accounts, no ads. Product data stays on the device unless the user exports it.

## READ FIRST (before any feature or UI work)

- `docs/PROJECT_CONTEXT.md` — features, data model, sync, domain rules.
- `docs/DESIGN_SYSTEM.md` — colours, typography, spacing, components.
- `docs/WORKFLOW.md` — safe working procedure.

## Where to work

- Work only in `C:\Users\obino\Desktop\Dhadda`, on the single task branch. The
  user switches branches. Do **not** create extra git worktrees.
- If the session directory contains `\worktree\`, STOP and say: "This session is
  in a worktree. Please start it in C:\Users\obino\Desktop\Dhadda."
- Only one session writes to the project at a time. Start with
  `git status --short` and `git log --oneline -5`; leave other sessions' work
  and untracked files alone.
- Commit only files your task changed, with explicit paths. Never use
  `git add -A`, `git add .`, force push, `reset --hard`, `clean`, `uninstall`,
  or delete branches/worktrees without approval.

## How to work

- Do exactly the requested task. Keep the app minimal: no unrequested features
  and no new dependencies without asking first.
- Follow the design system — never invent colours, icons or spacing.
  **Account** = whose ledger an entry belongs to (Personal/Business/custom);
  **Payment** = how it was paid (Cash/Bank/Card/E-wallet). Never conflate them.
- Edit files with editor tools. Never use PowerShell `-replace`, `Set-Content`
  or `Out-File` on source files: it corrupts Devanagari text. PowerShell 5.1
  uses `;`, not `&&`.
- Run one long command at a time; a Flutter build can take 3+ minutes. Wait for it.
- Before finishing: `flutter analyze --no-fatal-infos` and
  `flutter build apk --debug` must pass; commit; update `docs/PROJECT_CONTEXT.md`
  (and `docs/DESIGN_SYSTEM.md` if UI changed) plus `docs/CHANGELOG.md`; append
  `docs/SESSION_LOG.md`.
- Tell the owner the exact install command after checking `adb devices`:
  `adb install -r build\app\outputs\flutter-apk\app-debug.apk`.
  For widget changes or when asked, also build `--release` and install
  `app-release.apk`.

## Consistency and symmetry (owner's standing rule)

The app must read as one system, to an Apple level of care. This applies to
every screen and every change, not only the one being asked about.

- The same kind of control has one shared widget, size, spacing and position
  everywhere, in every state (at rest, scrolled, pressed, disabled, empty).
  Header actions use `TopBarAction`; money bars use `StatStrip`.
- Never copy or restyle a shared control inside a screen. If it does not fit,
  change the shared widget so every screen moves together.
- Keep it symmetrical: both sides of a screen end on the same 20dp edges, and
  equal items get equal sizes and gaps.
- Before finishing UI work, compare the changed element with its siblings on
  the other screens and report any mismatch you find. Details and numbers are
  in `docs/DESIGN_SYSTEM.md` under "Consistency".

## Do not touch / standing rules

- `android/`, `lib/`, `pubspec.yaml`, Gradle files and the app ids
  `com.dhadda.expense` / `com.dhadda.expense.dev` are build-critical. Verify a
  build after any change there.
- The `.dev` debug build must keep the blue launcher icon in
  `android/app/src/debug/res`; never ship it in a release. Production is red.
  Both apps are built from this same checkout.
- Never commit keystores (`*.jks`, `*.keystore`), `key.properties`,
  `local.properties`, `.env`, tokens, or build outputs. If any are tracked,
  tell the owner and untrack with `git rm --cached`.
- `archive/` is reference only — never import from it. Do not rename
  `webapp/` paths: they are packaged as assets and served over LAN.
- Widget tasks: run `dart run tool/check_widgets.dart widget_<name>` before the build.
- Android leads, web follows: an Android UI change must also update the web UI,
  `design/tokens.json` (then `python3 scripts/sync_tokens.py`) and
  `design/PARITY.md` in the same task, or mark the row "web pending" with a reason.
- Every phone feature that could be used on the computer gets a row in the
  "Feature parity" table of `design/PARITY.md` in the same task. The web must
  always stay consistent with the app.

## Quick commands

```text
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --debug
flutter build apk --release --split-debug-info=build/symbols
adb devices
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```
