/* One small pop-up menu for the whole page: the account menu's look, opened
   under any button. items: [{id, label, danger, html, on}]. */
(function () {
  'use strict';

  var el = null, anchorEl = null, pick = null;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function close() {
    if (!el) return;
    el.remove();
    el = null;
    if (anchorEl && anchorEl.setAttribute) anchorEl.setAttribute('aria-expanded', 'false');
    anchorEl = null;
    pick = null;
    document.removeEventListener('pointerdown', onOutside, true);
    document.removeEventListener('keydown', onKey, true);
    window.removeEventListener('resize', close);
  }
  function onOutside(event) {
    if (el && !el.contains(event.target) && !(anchorEl && anchorEl.contains(event.target))) close();
  }
  function onKey(event) {
    if (event.key === 'Escape') { event.stopPropagation(); close(); }
  }

  function open(anchor, items, onPick, options) {
    var again = anchorEl === anchor;
    close();
    if (again) return; // a second click on the same button closes it
    options = options || {};
    anchorEl = anchor;
    pick = onPick;
    el = document.createElement('div');
    el.className = 'acct-pop dh-menu';
    el.setAttribute('role', 'menu');
    el.innerHTML = items.map(function (item) {
      if (item.divider) return '<div class="dh-sep" role="separator"></div>';
      return '<button type="button" role="menuitem" class="acct-row' + (item.danger ? ' danger' : '') +
        (item.on ? ' on' : '') + '"' + (item.disabled ? ' disabled' : '') + ' data-mi="' + esc(item.id) + '">' +
        (item.html || '') + '<span>' + esc(item.label) + '</span></button>';
    }).join('');
    document.body.appendChild(el);
    var rect = anchor.getBoundingClientRect();
    var width = el.offsetWidth, height = el.offsetHeight;
    var left = Math.max(8, Math.min(window.innerWidth - width - 8, options.alignLeft ? rect.left : rect.right - width));
    var top = rect.bottom + 6;
    if (top + height > window.innerHeight - 8) top = Math.max(8, rect.top - height - 6);
    el.style.left = left + 'px';
    el.style.top = top + 'px';
    anchor.setAttribute('aria-expanded', 'true');
    el.addEventListener('click', function (event) {
      var button = event.target.closest('[data-mi]');
      if (!button) return;
      var id = button.getAttribute('data-mi');
      var cb = pick;
      close();
      if (cb) cb(id);
    });
    document.addEventListener('pointerdown', onOutside, true);
    document.addEventListener('keydown', onKey, true);
    window.addEventListener('resize', close);
    var first = el.querySelector('[data-mi]');
    if (first) first.focus();
  }

  window.dhaddaMenu = { open: open, close: close, isOpen: function () { return !!el; } };
})();
