/* One small toast for the whole page, as the phone's snack bar: a line of text
   and an optional action (Undo), at the bottom centre, gone after a few
   seconds. One at a time: showing another ends the one on screen first.
   show({text, action, duration, onAction, onDone}) calls onDone when the toast
   ends for any reason except its action being pressed. */
(function () {
  'use strict';

  var el = null, cur = null;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function end(acted) {
    var t = cur;
    if (!t) return;
    cur = null;
    clearTimeout(t.timer);
    if (el) { el.remove(); el = null; }
    if (acted) { if (t.onAction) t.onAction(); }
    else if (t.onDone) t.onDone();
  }

  function show(options) {
    end(false);
    cur = { onAction: options.onAction, onDone: options.onDone, timer: null };
    el = document.createElement('div');
    el.className = 'dh-toast';
    el.setAttribute('role', 'status');
    el.setAttribute('aria-live', 'polite');
    el.innerHTML = '<span>' + esc(options.text) + '</span>' +
      (options.action ? '<button type="button" class="dh-toast-act">' + esc(options.action) + '</button>' : '');
    var button = el.querySelector('.dh-toast-act');
    if (button) button.addEventListener('click', function () { end(true); });
    document.body.appendChild(el);
    cur.timer = setTimeout(function () { end(false); }, options.duration || 5000);
  }

  window.dhaddaToast = { show: show, flush: function () { end(false); }, isOpen: function () { return !!cur; } };
})();
