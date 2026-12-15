/* The slide-over panel the entry drawer uses, for every other form (loans,
   accounts, export, a category's entries). Same scrim, panel, header and
   buttons as drawer.js; one panel at a time. */
(function () {
  'use strict';

  var scrim, panel, cfg = null, opener = null;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function ensure() {
    if (panel) return;
    scrim = document.createElement('div');
    scrim.className = 'dw-scrim';
    scrim.hidden = true;
    panel = document.createElement('aside');
    panel.className = 'dw-panel';
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-modal', 'true');
    document.body.appendChild(scrim);
    document.body.appendChild(panel);
    scrim.addEventListener('click', close);
    panel.addEventListener('click', function (event) {
      var target = event.target.closest('[data-pn]');
      if (!target || !panel.contains(target) || !cfg) return;
      var act = target.getAttribute('data-pn');
      if (act === 'close') { close(); return; }
      if (cfg.onAction) cfg.onAction(act, target, event);
    });
    panel.addEventListener('input', function (event) { if (cfg && cfg.onInput) cfg.onInput(event); });
    panel.addEventListener('change', function (event) { if (cfg && cfg.onChange) cfg.onChange(event); });
    panel.addEventListener('keydown', function (event) {
      if (cfg && cfg.onKey) cfg.onKey(event);
    });
    document.addEventListener('keydown', function (event) {
      if (!panel.classList.contains('open')) return;
      if (event.key === 'Escape') { event.preventDefault(); close(); return; }
      if (event.key !== 'Tab') return;
      var items = Array.prototype.filter.call(
        panel.querySelectorAll('button:not([disabled]), input, select, textarea'),
        function (el) { return !el.hidden && el.offsetParent !== null; });
      if (!items.length) return;
      var first = items[0], last = items[items.length - 1];
      if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
      else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    });
  }

  function head(title) {
    return '<div class="dw-head"><span class="dw-title">' + esc(title) + '</span>' +
      '<button type="button" class="dw-close" data-pn="close" aria-label="Close">' + window.icon('close', 18) + '</button></div>';
  }

  /* config: {title, html, onAction(name, el, event), onInput, onChange, onKey,
     onClose, focus: selector}. The body is drawn inside .dw-body. */
  function open(config) {
    ensure();
    if (window.dhaddaDrawer && window.dhaddaDrawer.close) window.dhaddaDrawer.close();
    var reopen = panel.classList.contains('open');
    if (!reopen) opener = document.activeElement;
    cfg = config;
    panel.setAttribute('aria-label', config.title);
    panel.innerHTML = head(config.title) + '<div class="dw-body">' + config.html + '</div>';
    scrim.hidden = false;
    panel.classList.add('open');
    var field = config.focus && panel.querySelector(config.focus);
    if (field) field.focus();
  }

  function setBody(htmlText) {
    var body = panel && panel.querySelector('.dw-body');
    if (body) body.innerHTML = htmlText;
  }

  function close() {
    if (!panel || !panel.classList.contains('open')) return;
    panel.classList.remove('open');
    scrim.hidden = true;
    var done = cfg && cfg.onClose;
    cfg = null;
    if (opener && typeof opener.focus === 'function' && document.contains(opener)) opener.focus();
    opener = null;
    if (done) done();
  }

  window.dhaddaPanel = {
    open: open, close: close, setBody: setBody, el: function () { return panel; },
    isOpen: function () { return !!panel && panel.classList.contains('open'); }
  };
})();
