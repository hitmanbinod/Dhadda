# webapp — the phone-hosted web UI

Plain HTML/CSS/JavaScript PWA. `index.html` is the entry point; the phone's LAN
server (`lib/sync/lan_server.dart`) and Cloudflare Pages serve these files as-is.
Do not rename this folder: `pubspec.yaml` declares its subfolders as assets and
both servers resolve paths such as `webapp/css/home.css`.

## Live files

- `index.html`, `manifest.webmanifest`, `icon-192.png`, `icon-512.png`,
  `_headers` (Cloudflare Pages headers for the shelved cloud deploy).
- `css/` (includes the hand-written `css/tokens.css` that this UI actually uses).
- `js/`, `js/pages/`, `lan-crypto.js`, `lan-sync.js`, `js/qr.js`, `vendor/`.
- `package.json` only sets `"type": "module"` so Node scripts can import
  `lan-crypto.js`.

## Archived legacy files

The old single-file "web-v2" app (`app.js`, `app.css`, `boot.js`, `demo.js`,
`demo-data.js`, root `tokens.css`, `sync.js`, `icons.svg`), its never-registered
`sw.js`, `config.js` and `js/bs-date.test.html` moved to
`archive/webapp-legacy/` in Dec 2026 (nothing loaded them; they were bundled
into every APK). `scripts/deploy-web` still writes a `config.js` for the
shelved cloud deploy; nothing in `index.html` reads it.

Note: there are three token files in the repository — generated
`design/tokens.css` (from `design/tokens.json`), hand-written
`webapp/css/tokens.css` (used here), and `archive/web-v2-prototype/tokens.css`.
Do not assume they have identical values; see `docs/DESIGN_SYSTEM.md`.
