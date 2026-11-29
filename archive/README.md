# Archive — reference only

Nothing in this folder is part of the app, its build, or its sync server.
Files are kept so past decisions and experiments can be inspected; do not
import them from `lib/`, `webapp/`, or `pubspec.yaml`, and do not deploy them.

| Folder | What it is | Why it is here |
|---|---|---|
| `chatgpt-handoffs/` | Three large AI handoff documents from the initial reconstruction. | Historical context; their facts are superseded by `docs/PROJECT_CONTEXT.md` and the code. |
| `legacy-docs/` | `PROJECT_CONTEXT_2026-09.md`, `PROJECT_GUIDE.md`, `PROJECT_STATUS.md`. | Old "live" docs from before the Drift/SQLite rewrite. Useful for history, not current behaviour. |
| `prompts/` | `ledger-tab-prompt.md`. | Completed task prompt for the Ledger tab work. |
| `design-pack/` | `OPENCODE_PROMPTS.md`. | Process notes from the shelved design-pack experiment. The HTML mocks themselves were kept as visual references in `design/reference/design-pack/`. |
| `handoff-snippets/` | Three paste-ready Dart snippets (avatar field, canvas character, photo menu). | Already adopted into `lib/widgets/`; kept as a record of the approved source. Excluded from `flutter analyze` via `analysis_options.yaml`. |
| `web-v2-prototype/` | Plain JS/CSS presentation-only prototype (7 files). | Experiment on the old `web-v2` branch. `tool/gen_web_tokens.py` still generates its `tokens.css`, but the shipped PWA is `webapp/`. |
| `cloudflare-sync/` | Cloudflare Worker source, D1 schema and `wrangler.toml`. | Cloud sync is **shelved** (`kEnableCloudSync = false`); the live path is the phone-hosted LAN server in `lib/sync/`. `scripts/deploy-sync` points here if it is ever revived. |
| `legacy-relay/` | `serve-expense.cjs`. | Old PC mailbox relay; `design/LAN_PLAN.md` says "do not reuse" for LAN. |
| `legacy-sync/` | `test-web.mjs`, `test-vectors.json`. | Test harness for the shelved cloud path. |
