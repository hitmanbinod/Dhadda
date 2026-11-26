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
  var qrTimer = null;
  var qrPayload = null;

  function stopQrPoll() {
    if (qrTimer) {
      clearInterval(qrTimer);
      qrTimer = null;
    }
  }

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function deviceInfo() {
    var ua = navigator.userAgent || '';
    var browser = /Edg\//.test(ua) ? 'Edge' : /Firefox\//.test(ua) ? 'Firefox' :
      /Chrome\//.test(ua) ? 'Chrome' : /Safari\//.test(ua) ? 'Safari' : 'Browser';
    var os = /Windows/.test(ua) ? 'Windows' : /iPhone|iPad/.test(ua) ? 'iOS' :
      /Android/.test(ua) ? 'Android' : /Mac OS X/.test(ua) ? 'macOS' :
      /Linux/.test(ua) ? 'Linux' : 'this computer';
    var saved = '';
    try { saved = localStorage.getItem('dhadda.deviceName') || ''; } catch (err) {}
    return { browser: browser, os: os, name: saved || (browser + ' on ' + os) };
  }
  function deviceName() { return deviceInfo().name; }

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

  function toneFor(state) {
    if (state === 'success') return 'pair-ok';
    if (state === 'rejected' || state === 'expired' || state === 'unreachable') return 'pair-error';
    return '';
  }

  function phoneIcon() {
    return '<svg class="cta-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
      'stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
      '<rect x="7" y="2.5" width="10" height="19" rx="2"/><path d="M11 18.5h2"/></svg>';
  }

  function codeCells() {
    var cells = '';
    for (var i = 0; i < CODE_CELLS; i++) {
      cells += '<input class="pair-cell" type="text" inputmode="numeric" autocomplete="off" ' +
        'maxlength="1" aria-label="Code digit ' + (i + 1) + '">';
    }
    return cells;
  }

  /** Shared dialog frame: identity card + Pairing code / QR code tabs. */
  function pairShell(tab, inner) {
    var d = deviceInfo();
    return '<div class="pairing"><section class="code-modal" role="dialog" ' +
      'aria-modal="true" aria-labelledby="code-title">' +
      '<h1 id="code-title" class="code-title">Connect Dhadda dashboard to Dhadda</h1>' +
      '<div class="pair-device">' +
        '<span class="pair-device-icon"><svg viewBox="0 0 24 24" fill="none" ' +
          'stroke="currentColor" stroke-width="1.7" stroke-linecap="round" ' +
          'stroke-linejoin="round" aria-hidden="true">' +
          '<rect x="3" y="4" width="18" height="13" rx="2"/>' +
          '<path d="M8 21h8M12 17v4"/></svg></span>' +
        '<div class="pair-device-text">' +
          '<input id="pair-device-name" maxlength="40" aria-label="Computer name" ' +
            'value="' + esc(d.name) + '">' +
          '<div class="pair-device-sub">' + esc(d.browser + ' · ' + d.os +
            ' · requesting access') + '</div>' +
        '</div></div>' +
      '<div class="pair-tabs" role="tablist">' +
        '<button type="button" role="tab" data-pair="tab-code" class="' +
          (tab === 'code' ? 'on' : '') + '">Pairing code</button>' +
        '<button type="button" role="tab" data-pair="tab-qr" class="' +
          (tab === 'qr' ? 'on' : '') + '">QR code</button>' +
      '</div>' + inner + '</section></div>';
  }

  /** First screen: what the dashboard is and how to pair it. */
  function showLanding(state, detail) {
    stopQrPoll();
    var app = document.getElementById('app');
    if (!app) return;
    var note = (state === 'unreachable' || detail) ? (detail || MESSAGES[state] || '') : '';
    var noteHtml = note
      ? '<p class="landing-note ' + toneFor(state) + '" role="status" aria-live="polite">' +
        esc(note) + '</p>'
      : '';
    app.innerHTML = '<div class="landing"><div class="landing-col">' +
      '<header class="brand"><img class="brand-mark" src="assets/logo.png" alt="">' +
      '<span class="brand-name">Dhadda</span></header>' +
      '<h1 class="landing-title">Your spending, on a bigger screen</h1>' +
      '<p class="landing-lead">Detailed analytics and your full transaction history, read live ' +
      'from your phone. Nothing is stored on Dhadda’s servers.</p>' +
      noteHtml +
      '<section class="landing-steps"><ol>' +
      '<li><span class="step-num">1</span><span>On your phone, open ' +
      '<strong>Dhadda → Settings → Use on computer</strong>.</span></li>' +
      '<li><span class="step-num">2</span><span>Tap <strong>Start</strong>, then ' +
      '<strong>Get a new code</strong>.</span></li>' +
      '<li><span class="step-num">3</span><span>Connect below and enter the six-digit ' +
      'pairing code.</span></li>' +
      '</ol>' +
      '<button type="button" class="landing-cta" data-pair="open">' + phoneIcon() +
      '<span>Connect to my phone</span></button></section>' +
      '<p class="landing-foot">This browser appears as <strong>Dhadda dashboard</strong> in your ' +
      'phone’s connected apps, where you can disconnect it at any time. Read-only.</p>' +
      '</div></div>';
    bind();
  }

  /** Second screen: the pairing-code dialog. */
  function showCode(state, detail) {
    if (state !== 'success') stopQrPoll();
    var app = document.getElementById('app');
    if (!app) return;
    var note = detail || MESSAGES[state] || '';
    var busy = state === 'waiting';
    app.innerHTML = pairShell('code',
      '<p class="code-copy">On your phone, open <strong>Settings → Use on computer</strong>, ' +
      'tap <strong>Get a new code</strong> and enter the six digits here.</p>' +
      '<p class="code-message ' + toneFor(state) + '" role="status" aria-live="polite">' +
      esc(note) + '</p>' +
      '<div class="code-field"><div class="pair-cells">' + codeCells() + '</div></div>' +
      '<label class="pair-toggle"><input type="checkbox" id="pair-trust"' +
      (trust ? ' checked' : '') + '><span>Trust this computer for 30 days</span></label>' +
      '<div class="code-actions">' +
      '<button type="button" class="code-cancel" data-pair="cancel"' +
      (busy ? ' disabled' : '') + '>Cancel</button>' +
      '<button type="button" class="code-connect" data-pair="connect"' +
      (busy ? ' disabled' : '') + '>' + (busy ? 'Connecting…' : 'Connect') + '</button>' +
      '</div>');
    bind();
    var first = app.querySelector('.pair-cell');
    if (first) first.focus();
  }

  function qrImageHtml(text) {
    var QR = window.DhaddaQR;
    if (!QR || !text) return '<div class="qr-missing">QR unavailable</div>';
    try {
      var qr = QR(0, 'M');
      qr.addData(text, 'Byte');
      qr.make();
      return '<img src="' + qr.createDataURL(5, 4) + '" alt="Pairing QR code">';
    } catch (err) {
      return '<div class="qr-missing">Could not build QR</div>';
    }
  }

  function showQr(text, detail) {
    var app = document.getElementById('app');
    if (!app) return;
    var note = detail || 'On your phone, tap Scan the computer’s QR and point it at this code.';
    app.innerHTML = pairShell('qr',
      '<p class="code-copy">Keep Dhadda open on your phone, then choose <strong>Settings → ' +
      'Use on computer → Scan the computer’s QR</strong>.</p>' +
      '<div class="qr-image">' + qrImageHtml(text) + '</div>' +
      '<p class="code-message" role="status" aria-live="polite">' + esc(note) + '</p>' +
      '<div class="code-actions">' +
      '<button type="button" class="code-cancel" data-pair="cancel">Cancel</button>' +
      '</div>');
    bind();
  }

  function startQr() {
    if (!sync) { showLanding('unreachable'); return; }
    sync.beginQr(trust, deviceName()).then(function (result) {
      qrPayload = result.qr;
      showQr(qrPayload);
      stopQrPoll();
      qrTimer = setInterval(function () {
        sync.pollQr().then(function (done) {
          if (!done) return;
          stopQrPoll();
          qrPayload = null;
          window.dhaddaSync = forceSync;
          showCode('success');
          setState('live');
          window.dispatchEvent(new CustomEvent('dhadda:paired'));
        }).catch(function (error) {
          stopQrPoll();
          var msg = String((error && error.message) || '');
          showQr(qrPayload, /expired/i.test(msg)
            ? 'That QR expired. Open the code screen and try again.'
            : 'Phone not reachable. Check both devices are on the same Wi-Fi.');
        });
      }, 1200);
    }).catch(function () {
      showCode('unreachable', 'Could not start QR pairing on the phone.');
    });
  }

  /** Kept for callers that only know show(state, detail). */
  function show(state, detail) {
    if (state === 'waiting' || state === 'rejected' || state === 'expired' || state === 'success') {
      return showCode(state, detail);
    }
    return showLanding(state, detail);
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
    if (!sync) { showLanding('unreachable'); return; }
    var code = codeValue();
    if (code.length < CODE_LENGTH) {
      showCode('idle', 'Enter the full six-digit code.');
      return;
    }
    showCode('waiting');
    var toggle = document.getElementById('pair-trust');
    if (toggle) trust = toggle.checked;
    sync.connectCode(code, trust, deviceName()).then(function () {
      window.dhaddaSync = forceSync;
      showCode('success');
      setState('live');
      window.dispatchEvent(new CustomEvent('dhadda:paired'));
    }).catch(function (error) {
      var status = error && error.status;
      var message = String((error && error.message) || '');
      if (status === 410 || /expired/i.test(message)) showCode('expired');
      else if (status === 403 || /denied/i.test(message)) showCode('rejected');
      else showCode('unreachable');
    });
  }

  function bind() {
    var app = document.getElementById('app');
    var open = app.querySelector('[data-pair="open"]');
    if (open) open.addEventListener('click', function () { showCode('idle'); });
    var cancel = app.querySelector('[data-pair="cancel"]');
    if (cancel) cancel.addEventListener('click', function () { showLanding(); });
    var tabCode = app.querySelector('[data-pair="tab-code"]');
    if (tabCode) tabCode.addEventListener('click', function () {
      stopQrPoll();
      qrPayload = null;
      showCode('idle');
    });
    var tabQr = app.querySelector('[data-pair="tab-qr"]');
    if (tabQr) tabQr.addEventListener('click', startQr);
    var nameInput = app.querySelector('#pair-device-name');
    if (nameInput) nameInput.addEventListener('change', function () {
      var value = nameInput.value.trim();
      if (value) {
        try { localStorage.setItem('dhadda.deviceName', value); } catch (err) {}
      }
    });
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
