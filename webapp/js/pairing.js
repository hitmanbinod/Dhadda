/* Pairing screen and live-sync bridge for the phone-hosted LAN server.
   Uses the existing window.DhaddaSync module (lan-sync.js); no new crypto,
   storage or network code lives here. */
(function () {
  'use strict';

  // The phone shows a six-digit code (lib/sync/lan_host.dart), so the web
  // shows exactly six boxes — no extra cells and no hidden truncation.
  var CODE_LENGTH = 6;
  var CODE_CELLS = CODE_LENGTH;
  var trust = true;
  var sync = null;
  var handling401 = false;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function deviceName() {
    var ua = navigator.userAgent || '';
    var browser = /Edg\//.test(ua) ? 'Edge' : /Firefox\//.test(ua) ? 'Firefox' :
      /Chrome\//.test(ua) ? 'Chrome' : /Safari\//.test(ua) ? 'Safari' : 'Browser';
    var os = /Windows/.test(ua) ? 'Windows' : /iPhone|iPad/.test(ua) ? 'iOS' :
      /Android/.test(ua) ? 'Android' : /Mac OS X/.test(ua) ? 'macOS' :
      /Linux/.test(ua) ? 'Linux' : 'this computer';
    return browser + ' on ' + os;
  }

  function setState(state) {
    if (!window.dhaddaShell) return;
    window.dhaddaShell.setSyncState(state);
  }

  function readMeta() {
    try { return JSON.parse(localStorage.getItem('expense_meta_v1') || '{}') || {}; }
    catch (err) { return {}; }
  }

  function applySettings() {
    if (!sync) return Promise.resolve();
    window.__dhaddaApplyingRemote = true;
    return sync.getAll().then(function (data) {
      // Pages read the real expense_*_v1 keys; lan-sync keeps rows in memory.
      // Mirror the phone snapshot there so every page sees live changes.
      var groups = {
        expense_cats_v1: data.categories,
        expense_txns_v1: data.transactions,
        expense_loans_v1: data.loans,
        expense_projects_v1: data.projects,
      };
      Object.keys(groups).forEach(function (key) {
        if (Array.isArray(groups[key])) {
          try { localStorage.setItem(key, JSON.stringify(groups[key])); } catch (err) {}
        }
      });
      var meta = readMeta();
      (data.settings || []).forEach(function (row) {
        if (row.value !== null && typeof row.value !== 'object') meta[row.id] = row.value;
      });
      try { localStorage.setItem('expense_meta_v1', JSON.stringify(meta)); } catch (err) {}
      (data.settings || []).forEach(function (row) {
        var value = row.value;
        if (row.id === 'accent' && value && /^#[0-9a-f]{6}$/i.test(value.hex || '')) {
          document.documentElement.style.setProperty('--accent', value.hex);
          document.documentElement.style.setProperty('--on-accent', value.onAccent || '#1A0D11');
          var meta = readMeta();
          meta.accent = value.hex;
          meta.onAccent = value.onAccent;
          meta.accentName = value.name;
          try { localStorage.setItem('expense_meta_v1', JSON.stringify(meta)); } catch (err) {}
        } else if (row.id === 'homeLayout' && window.dhaddaHomeLayout) {
          var layout = typeof value === 'string' ? JSON.parse(value) : value;
          window.dhaddaHomeLayout.setLayout(layout);
        } else if (row.id === 'accounts') {
          try { localStorage.setItem('dhadda.accounts.v1', JSON.stringify(value || [])); } catch (err) {}
        }
      });
    }).catch(function () {}).then(function () {
      window.__dhaddaApplyingRemote = false;
    });
  }

  function onData() {
    applySettings().then(function () {
      if (window.dhaddaRouter) window.dhaddaRouter.render();
    });
  }

  function onStatus(text) {
    var status = String(text || '');
    if (/syncing|waiting/i.test(status)) setState('syncing');
    else if (/not reachable|reconnect|disconnected|expired/i.test(status)) setState('offline');
    else setState('live');
  }

  function forceSync() {
    if (!sync) return Promise.resolve(false);
    setState('syncing');
    return sync.pull().then(function () {
      onStatus(sync.status());
      return true;
    }).catch(function () {
      setState('offline');
      return false;
    });
  }

  function onUnauthorized() {
    if (handling401) return;
    handling401 = true;
    if (sync) sync.forget();
    show('idle', 'This computer was removed. Pair again.');
    handling401 = false;
  }

  function watchUnauthorized() {
    var original = window.fetch;
    if (typeof original !== 'function' || original.__dhaddaWatch) return;
    var wrapped = function (input, init) {
      return original.call(window, input, init).then(function (response) {
        if (response.status === 401 && String(input).indexOf('/api/') >= 0) onUnauthorized();
        return response;
      });
    };
    wrapped.__dhaddaWatch = true;
    window.fetch = wrapped;
  }

  var MESSAGES = {
    idle: 'Enter the six-digit code shown in Dhadda on your phone.',
    waiting: 'Waiting for approval on your phone…',
    success: 'Connected. Your expenses are now live here.',
    rejected: 'Rejected on your phone. Try again with a new code.',
    expired: 'That code expired. Get a new one on your phone.',
    unreachable: 'Phone not reachable. Check that both devices are on the same Wi-Fi.'
  };

  function show(state, detail) {
    var app = document.getElementById('app');
    if (!app) return;
    var cells = '';
    for (var i = 0; i < CODE_CELLS; i++) {
      cells += '<input class="pair-cell" type="text" inputmode="numeric" autocomplete="off" ' +
        'maxlength="1" aria-label="Code digit ' + (i + 1) + '">';
    }
    var note = detail || MESSAGES[state] || '';
    var tone = state === 'success' ? 'pair-ok' :
      (state === 'rejected' || state === 'expired' || state === 'unreachable') ? 'pair-error' : '';
    var busy = state === 'waiting';
    app.innerHTML = '<div class="pairing"><main class="pair-card">' +
      '<img class="pair-mark" src="assets/logo.png" alt="" aria-hidden="true">' +
      '<h1 class="pair-title">Use on computer</h1>' +
      '<p class="pair-sub">A quiet ledger, on the bigger screen.</p>' +
      '<p class="pair-message ' + tone + '" role="status" aria-live="polite">' + esc(note) + '</p>' +
      '<div class="pair-label">Pairing code</div>' +
      '<div class="pair-cells">' + cells + '</div>' +
      '<label class="pair-toggle"><input type="checkbox" id="pair-trust"' +
        (trust ? ' checked' : '') + '><span>Trust this computer for 30 days</span></label>' +
      '<button type="button" class="pair-btn" data-pair="connect"' + (busy ? ' disabled' : '') + '>' +
        (busy ? 'Connecting…' : 'Connect') + '</button>' +
      '<div class="pair-foot"><strong>Same Wi-Fi.</strong> Keep Dhadda open on your phone; ' +
        'nothing is stored in the cloud.</div>' +
      '</main></div>';
    bind();
    var first = app.querySelector('.pair-cell');
    if (first) first.focus();
  }

  function codeValue() {
    var cells = document.querySelectorAll('.pair-cell');
    var digits = '';
    Array.prototype.forEach.call(cells, function (cell) {
      digits += (cell.value || '').replace(/\D/g, '');
    });
    return digits.slice(0, CODE_LENGTH);
  }

  function connect() {
    if (!sync) { show('unreachable'); return; }
    var code = codeValue();
    if (code.length < CODE_LENGTH) {
      show('idle', 'Enter the full code.');
      return;
    }
    show('waiting');
    trust = document.getElementById('pair-trust').checked;
    sync.connectCode(code, trust, deviceName()).then(function () {
      window.dhaddaSync = forceSync;
      show('success');
      setState('live');
      window.dispatchEvent(new CustomEvent('dhadda:paired'));
    }).catch(function (error) {
      var status = error && error.status;
      var message = String((error && error.message) || '');
      if (status === 410 || /expired/i.test(message)) show('expired');
      else if (status === 403 || /denied/i.test(message)) show('rejected');
      else show('unreachable');
    });
  }

  function bind() {
    var app = document.getElementById('app');
    var cells = Array.prototype.slice.call(app.querySelectorAll('.pair-cell'));
    function mark() {
      cells.forEach(function (c) {
        if (c.value) c.classList.add('is-filled');
        else c.classList.remove('is-filled');
      });
    }
    cells.forEach(function (cell, index) {
      cell.addEventListener('input', function () {
        cell.value = cell.value.replace(/\D/g, '').slice(-1);
        mark();
        if (cell.value && index < cells.length - 1) cells[index + 1].focus();
      });
      cell.addEventListener('keydown', function (event) {
        if (event.key === 'Backspace' && !cell.value && index > 0) {
          event.preventDefault();
          cells[index - 1].value = '';
          mark();
          cells[index - 1].focus();
        } else if (event.key === 'Enter') {
          event.preventDefault();
          connect();
        }
      });
      cell.addEventListener('paste', function (event) {
        var text = (event.clipboardData || window.clipboardData).getData('text') || '';
        var digits = text.replace(/\D/g, '');
        if (!digits) return;
        event.preventDefault();
        for (var i = 0; i < cells.length && i < digits.length; i++) cells[i].value = digits[i];
        mark();
        cells[Math.min(cells.length - 1, digits.length)].focus();
      });
    });
    var button = app.querySelector('[data-pair="connect"]');
    if (button) button.addEventListener('click', connect);
  }

  function start() {
    sync = window.DhaddaSync;
    watchUnauthorized();
    if (!sync) { show('unreachable'); return Promise.resolve(false); }
    return sync.init({
      onData: onData,
      onStatus: onStatus,
      onBackupAvailable: function () {},
    }).then(function (ok) {
      if (!ok) { show('idle'); return false; }
      window.dhaddaSync = forceSync;
      return applySettings().then(function () {
        onStatus(sync.status());
        return true;
      });
    }).catch(function () {
      show('unreachable');
      return false;
    });
  }

  window.addEventListener('dhadda:layout-changed', function (event) {
    if (window.__dhaddaApplyingRemote || !sync || !sync.isPaired()) return;
    sync.setLocal('settings', 'homeLayout', {
      value: JSON.stringify(event.detail.layout),
    });
  });

  window.dhaddaPairing = { start: start, show: show, forceSync: forceSync };
})();
