# webapp — the phone-hosted web UI

Plain HTML/CSS/JavaScript PWA. `index.html` is the entry point; the phone's LAN
server (`lib/sync/lan_server.dart`) and Cloudflare Pages serve these files as-is.
Do not rename this folder: `pubspec.yaml` declares its subfolders as assets and
both servers resolve paths such as `webapp/css/home.css`.

## Live files

- `index.html`, `sw.js`, `manifest.webmanifest`, `_headers`.
- `css/` (includes the hand-written `css/tokens.css` that this UI actually uses).
- `js/`, `js/pages/`, `lan-crypto.js`, `lan-sync.js`, `js/qr.js`, `vendor/`.
- `config.js` is rewritten by `scripts/deploy-web` at deploy time.

## Legacy files kept in place

`app.js`, `app.css`, `boot.js`, `demo.js`, `demo-data.js`, root `tokens.css` and
`sync.js` are the old single-file "web-v2" app. `index.html` no longer loads
them, but `sw.js` still precaches `app.css`, `app.js`, `sync.js`, `config.js` and
`tokens.css`, and `_headers` lists them. They are kept so the service worker and
deploy script stay valid. See `docs/DECISIONS.md` for the decision.

Note: there are three token files in the repository — generated
`design/tokens.css` (from `design/tokens.json`), hand-written
`webapp/css/tokens.css` (used here), and `archive/web-v2-prototype/tokens.css`.
Do not assume they have identical values; see `docs/DESIGN_SYSTEM.md`.
