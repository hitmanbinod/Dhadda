/* Applies the phone's look: themeMode (system | light | dark) and the accent
   it shows. Colours themselves live in css/tokens.css (generated from
   design/tokens.json); this only picks the theme and swaps the accent. */
(function () {
  'use strict';

  var root = document.documentElement;
  var media = window.matchMedia ? window.matchMedia('(prefers-color-scheme: light)') : null;

  function isLight() {
    var set = root.getAttribute('data-theme');
    if (set) return set === 'light';
    return !!(media && media.matches);
  }

  function themeColor() {
    var tag = document.querySelector('meta[name="theme-color"]');
    if (tag) tag.setAttribute('content', getComputedStyle(root).getPropertyValue('--bg').trim());
  }

  var HEX = /^#[0-9a-f]{6}$/i;
  var lastAccent = null;

  /* The phone computes its accent roles per brightness (Material tonal
     palette), so the web uses the set for the theme it is showing: primary
     for the Add button, selected nav, bars and links, onPrimary on top. Older
     phones send only hex/onAccent; those are used as is. */
  function paintAccent() {
    var accent = lastAccent;
    if (!accent || !HEX.test(accent.hex || '')) return;
    var roles = isLight() ? accent.light : accent.dark;
    var tuned = !!(roles && HEX.test(roles.primary || ''));
    var main = tuned ? roles.primary : accent.hex;
    var on = tuned && HEX.test(roles.onPrimary || '') ? roles.onPrimary : (accent.onAccent || '#F5F7F6');
    root.style.setProperty('--accent', main);
    root.style.setProperty('--on-accent', on);
    /* The phone draws links in the accent itself; only the fallback needs the
       stylesheet's lightened dark-theme link colour. */
    if (tuned) root.style.setProperty('--accent-fg', main);
    else root.style.removeProperty('--accent-fg');
    themeColor();
  }

  function apply(meta) {
    meta = meta || {};
    var mode = meta.themeMode;
    if (mode === 'light' || mode === 'dark') root.setAttribute('data-theme', mode);
    else root.removeAttribute('data-theme');
    if (meta.accent) lastAccent = meta.accent;
    paintAccent();
    themeColor();
  }

  if (media && media.addEventListener) media.addEventListener('change', paintAccent);
  window.dhaddaTheme = { apply: apply, isLight: isLight };
})();
