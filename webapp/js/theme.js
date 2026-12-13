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

  function apply(meta) {
    meta = meta || {};
    var mode = meta.themeMode;
    if (mode === 'light' || mode === 'dark') root.setAttribute('data-theme', mode);
    else root.removeAttribute('data-theme');
    var accent = meta.accent;
    if (accent && /^#[0-9a-f]{6}$/i.test(accent.hex || '')) {
      root.style.setProperty('--accent', accent.hex);
      root.style.setProperty('--on-accent', accent.onAccent || '#F5F7F6');
    }
    themeColor();
  }

  if (media && media.addEventListener) media.addEventListener('change', themeColor);
  window.dhaddaTheme = { apply: apply, isLight: isLight };
})();
