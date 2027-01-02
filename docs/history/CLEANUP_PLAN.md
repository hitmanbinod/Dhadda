# Phase 2 — proposed cleanup plan

> Paths in the "From" column are the pre-cleanup locations; see the repository
> tree for current locations.

Branch: `cleanup/organize` (created from `ledger-tab` @ `1dfc6c4`). No files have
been moved, deleted or archived in Phase 2.

## Safety already completed

- `git status`: no modified tracked files; only 4 untracked paths
  (`Dhadda_Ledger_Tab_Prompt.md`, `dhadda-design-pack/`, `files/`,
  `docs/history/SCAN_REPORT.md`). Worktree `topbar-oneui` is clean. Stash preserved.
- Tag `backup-before-cleanup` created at `1dfc6c4`.
- Full folder copy at `C:\Users\obino\Desktop\Dhadda_backup_20261129`
  (1,339 files / 78 MB), including `.git`, every untracked file and local
  secrets; only ignored caches were excluded.
- Branch `cleanup/organize` created. The extra worktree was not touched.

---

## 1. Target folder structure (adapted to what exists)

```
/
  README.md  AGENTS.md  .gitignore  analysis_options.yaml
  pubspec.yaml  pubspec.lock  .fvmrc  .metadata  LICENSE
  android/  lib/  test/  integration_test/  assets/  benchmark/
  webapp/          active plain-JS PWA (paths MUST stay unchanged)
  web/             Flutter-web shell source
  design/          tokens, parity contract, mocks, screenshots, HTML previews, fonts
  docs/            all current Markdown documentation
  scripts/         deploy/sync/token helpers
  tool/            build + generator tools
  fastlane/  fdroid/  windows/
  archive/         old experiments and superseded docs + archive/README.md
```

`lib/`, `android/`, `webapp/`, `pubspec.yaml`, Gradle files, app ids and the blue
debug icon overlay stay exactly where they are. No refactors, no renames of
build-critical paths.

## 2. DELETE — ignored/untracked, regenerable (from disk only)

Nothing in git is deleted by this list.

- `build/` (~4.84 GB)
- `.dart_tool/` (~1.98 GB)
- `android/.gradle/`, `android/.kotlin/` (includes the 0-byte error log)
- `.wrangler/`, `sync-server/.wrangler/`, `windows/flutter/ephemeral/`
- `server/serve-expense.crash.log`
- Empty directories `backup/`, `qr_cards/`, `shots/`, `receipts/incoming/`

### Tracked deletion (needs your explicit approval — separate yes/no)

- `package-lock.json` (92-byte stub; there is no root `package.json`).

I propose **keeping** `assets/webapp/flutter_service_worker.js` (0 bytes but part
of the generated bundle) and all 92 untracked `test/goldens/` files (another
session's work).

## 3. MOVE (all tracked moves with `git mv`; untracked with a plain move)

| From | To | Why / follow-up |
|---|---|---|
| `PROJECT_CONTEXT.md` | `archive/legacy-docs/PROJECT_CONTEXT_2026-09.md` | 86 KB stale snapshot; Phase 4 writes a fresh `docs/PROJECT_CONTEXT.md`. Update AGENTS.md §2/§4 references. |
| `PROJECT_GUIDE.md` | `archive/legacy-docs/PROJECT_GUIDE.md` | historical guide; update references. |
| `PROJECT_STATUS.md` | `archive/legacy-docs/PROJECT_STATUS.md` | historical status. |
| `SPACING_REPORT.md` | `design/SPACING_REPORT.md` | design reference, not app docs. |
| `Chatgpt/` (3 files) | `archive/chatgpt-handoffs/` | large old handoffs incl. duplicate context doc. |
| `Dhadda_Ledger_Tab_Prompt.md` (untracked) | `archive/prompts/ledger-tab-prompt.md` | completed task prompt. |
| `dhadda-design-pack/design/*.html` (5, untracked) | `design/reference/design-pack/` | its own doc says these belong under `design/`. |
| `dhadda-design-pack/docs/OPENCODE_PROMPTS.md` (untracked) | `archive/design-pack/OPENCODE_PROMPTS.md` | process notes, not a design reference. |
| `files/*.dart` (3, untracked) | `archive/handoff-snippets/` | paste-ready snippets already adopted into `lib/widgets/`; add `archive/**` to `analysis_options.yaml` excludes so they stop polluting `flutter analyze`. |
| `web-v2/` (7 files) | `archive/web-v2-prototype/` | tracked presentation-only experiment. Update `tool/gen_web_tokens.py` output path + 4 doc references. |
| `sync-server/` (3 tracked files + ignored state) | `archive/cloudflare-sync/` | shelved cloud path. Update `scripts/deploy-sync` `--config` path + doc references. |
| `server/serve-expense.cjs` | `archive/legacy-relay/serve-expense.cjs` | old PC relay, marked "do not reuse" in `design/LAN_PLAN.md`; update doc references only. |
| `sync/test-web.mjs`, `sync/test-vectors.json` | `archive/legacy-sync/` | cloud-era test harness; update doc references only. |
| `docs/dhadda_oneui_preview.html`, `docs/settings_device_mock.html`, `docs/settings_refined_preview.html`, `docs/settings_device_dev.png`, `docs/fonts/` | `design/reference/html-previews/` (keep `fonts/` as a child so relative `@font-face` URLs keep working) | design previews, not documentation. |
| `preview_shots/` (4 PNGs) | `design/reference/widget-previews/` | design screenshots, not a source folder. |

## 4. KEEP BUT DOCUMENT (no move — moving would break a build/runtime path)

- `webapp/app.js`, `app.css`, `boot.js`, `demo.js`, `demo-data.js`, root
  `webapp/tokens.css`, `webapp/config.js`, `webapp/sync.js`: still referenced by
  `webapp/sw.js` precache and `webapp/_headers`; add `webapp/README.md` marking
  them legacy instead of moving them.
- `assets/webapp/` (embedded Flutter-web bundle): generated asset, keep.
- `lib/screens/web_access_screen.dart` (unreachable) and History's dead views:
  leave source untouched; document as known issues. Removing source is a code
  change and is outside this cleanup.
- `integration_test/`, `fdroid/`, `fastlane/`, `windows/`, `benchmark/`,
  `test/goldens/`: keep.
- `docs/SESSION_LOG.md`, `docs/DECISIONS.md`, other active docs: keep in `docs/`.

## 5. ARCHIVE README

`archive/README.md` will state, for each folder, what it is, when it was last
useful, and that it is **not** part of the app or build. No archived file will be
imported by Dart/JS or declared in `pubspec.yaml`.

## 6. Git consolidation (proposal only — nothing merged in this phase)

- Fast-forward `master` to the current work: `git checkout master` then
  `git merge --ff-only cleanup/organize`. `master` is 248 commits behind
  `ledger-tab` but they share the same base, so this is a pointer move with
  **zero content change** (no conflicts expected). Do this only after Phase 3
  checks pass.
- **Do not merge** `lan-sync` (5 unique commits: 6-digit pairing, Wi-Fi-first
  URLs, trusted-hello/CSP changes) or `topbar-oneui` (1 unique commit `237c79f`
  that restructures four screens' top bars). Both change app behaviour/UI and
  are outside "clean up without changing the app".
- All other branches (`ui-refine`, `round2`, `web-parity`, `web-v2`,
  `widgets-v2`, `sync`, `design-refinement`) are ancestors of `ledger-tab`;
  merging them is a no-op. Keep them, do not delete.
- The extra worktree and branch `topbar-oneui` stay untouched. No branch or
  worktree deletion in this task.
- Remotes: `origin/master` is stale at `2afcd8f`. Pushing in Phase 5 will fast-
  forward it to current work; needs your approval, after a secrets scan. No
  force push. Tag `v-clean-<date>` only after that.

## 7. Risks / points to confirm

1. Moving `sync-server/` and `web-v2/` changes paths used by deploy scripts and
   docs. These scripts are not part of normal builds; I will fix the paths and
   re-run checks, but say now if you would rather leave both folders at the root.
2. Adding `archive/**` to `analysis_options.yaml` will *lower* the analyzer info
   count (the three `files/*.dart` snippets currently contribute 6 infos). It
   cannot increase it. This is a config-only change, not app behaviour.
3. I will not touch `test/goldens/`, the stash, or the second worktree.
4. If you want any item from the DELETE or MOVE lists kept, say so before
   approval; I will drop it from the plan.

**Awaiting approval of this plan before Phase 3 execution.**
