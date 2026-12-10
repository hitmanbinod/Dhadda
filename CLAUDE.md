@AGENTS.md

## Icon system

References: `docs/icon-design-spec.md`, `docs/icon-audit.md`,
`docs/colour-contrast-audit.md`, `design/tokens.json`.

- Never rewrite stored category/event/account icon code points, emoji strings
  or colours. Icons are resolved at render time via the shared resolver
  (`resolveStoredIcon` in `lib/models.dart`).
- `design/tokens.json` is the source of truth;
  `python scripts/sync_tokens.py --check` must pass.
- Every category/event/account glyph goes through the shared emoji-aware path
  (`lib/widgets/category_icon.dart`, `lib/widgets/account_icon.dart`).
- Never add raw `Colors.*` or hard-coded hex in screens.

## Working agreements

- Update `docs/SESSION_LOG.md` at the end of each session.
- Run the secret scan before every push (no tracked keystores, `key.properties`,
  `local.properties`, `.env`, tokens or credential files).
- Never merge or push without the owner's explicit approval.
- Do not use git worktrees.
- Commit before handing the repo to another tool.
