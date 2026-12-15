/* App shell: top bar, hash-driven tabs and global shortcuts.
   Geometry/copy come from design/Main.dc.html; greeting hours from
   lib/format.dart (daypartFor); accent from expense_meta_v1. */
(function () {
  'use strict';

  var ROUTES = [
    { id: 'home', label: 'Home', icon: 'home' },
    { id: 'history', label: 'History', icon: 'history' },
    { id: 'insights', label: 'Insights', icon: 'insights' },
    { id: 'ledger', label: 'Ledger', icon: 'ledger' }
  ];
  var AVATAR = '<svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">' +
    '<circle cx="12" cy="8" r="4"/><path d="M4.5 21c0-4 3.4-6.5 7.5-6.5s7.5 2.5 7.5 6.5z"/></svg>';
  var PLUS = '<svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
    'stroke-width="2.2" stroke-linecap="round" aria-hidden="true"><path d="M12 5v14M5 12h14"/></svg>';

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function meta() { return window.DhaddaStats.load().meta || {}; }

  /* daypartFor() in lib/format.dart: night 21-04, morning 05-11,
     afternoon 12-16, evening 17-20. "Binod" is the app's default name. */
  function greeting() {
    var hour = new Date().getHours();
    var part = hour >= 21 || hour < 5 ? 'night' :
      hour < 12 ? 'morning' : hour < 17 ? 'afternoon' : 'evening';
    return 'Good ' + part + ', ' + (meta().userName || 'Binod');
  }

  function tabsHtml() {
    return ROUTES.map(function (route) {
      return '<button type="button" data-route="' + route.id + '" aria-label="' + route.label + '">' +
        navIcon(route.icon, 22) + '<span>' + route.label + '</span></button>';
    }).join('');
  }

  function setSyncState(state) {
    var btn = document.getElementById('sync-btn');
    if (!btn) return;
    btn.classList.remove('syncing', 'offline');
    if (state === 'syncing' || state === 'offline') btn.classList.add(state);
    btn.title = state === 'offline' ? 'Phone not reachable' : 'Up to date · sync now';
  }

  function focusSearch() {
    var selectors = ['#search', 'input[type="search"]', '[data-search]', '#hist-q'];
    for (var i = 0; i < selectors.length; i++) {
      var field = document.querySelector(selectors[i]);
      if (field && typeof field.focus === 'function') { field.focus(); return true; }
    }
    window.dispatchEvent(new CustomEvent('dhadda:search'));
    return false;
  }

  /* What the top-bar + does on each page, as the phone's + (main.dart _openAdd,
     lent_screen.dart _applySectionAdd): a new entry everywhere except Ledger,
     where it follows the selected tab. Groups live only on the phone, so that
     tab answers with a note instead of a form. */
  function addTarget(route, tab) {
    if (route === 'ledger') {
      if (tab === 'events') return { action: 'event', label: 'New event' };
      if (tab === 'groups') return { action: 'groups', label: 'New group' };
      return { action: 'loan', label: 'Add loan' };
    }
    return { action: 'entry', label: 'Add' };
  }
  function currentAddTarget() {
    var route = (window.dhaddaRouter && window.dhaddaRouter.current()) || 'home';
    var tab = window.dhaddaLedger && window.dhaddaLedger.tab();
    return addTarget(route, tab);
  }
  function openAdd() {
    var target = currentAddTarget();
    if (target.action === 'loan') window.dispatchEvent(new CustomEvent('dhadda:add-loan', { detail: { kind: 'lent' } }));
    else if (target.action === 'event') window.dhaddaManage.newEvent();
    else if (target.action === 'groups') window.dhaddaToast.show({ text: 'Groups are added on your phone' });
    else window.dispatchEvent(new CustomEvent('dhadda:add'));
  }
  function updateAddLabel() {
    var button = document.getElementById('add-btn');
    if (!button) return;
    var label = currentAddTarget().label;
    button.setAttribute('aria-label', label);
    button.title = label;
  }

  function updateActive(route) {
    var name = route || (window.dhaddaRouter && window.dhaddaRouter.current()) || 'home';
    var buttons = document.querySelectorAll('.tabs button[data-route]');
    Array.prototype.forEach.call(buttons, function (button) {
      var active = button.getAttribute('data-route') === name;
      button.classList.toggle('on', active);
      if (active) button.setAttribute('aria-current', 'page');
      else button.removeAttribute('aria-current');
    });
    updateAddLabel();
  }

  async function mount(skipPair) {
    var app = document.getElementById('app');
    if (!app) return;
    if (!mount.__wired) {
      document.addEventListener('keydown', function (event) {
        var target = event.target;
        if (target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA' || target.isContentEditable)) return;
        if (event.key === '/') { event.preventDefault(); focusSearch(); }
        else if (event.key.toLowerCase() === 'n' && !event.ctrlKey && !event.metaKey && !event.altKey) {
          event.preventDefault(); openAdd();
        }
      });
      window.addEventListener('dhadda:route', function (event) {
        updateActive(event.detail && event.detail.route);
      });
      window.addEventListener('dhadda:ledger-tab', updateAddLabel);
      window.addEventListener('dhadda:paired', function () { mount(true); });
      mount.__wired = true;
    }
    if (!skipPair && window.dhaddaPairing) {
      var paired = await window.dhaddaPairing.start();
      if (!paired) return; // the pairing screen owns #app until success
    }

    app.innerHTML =
      '<header class="bar">' +
        '<div class="brand"><span class="logo"><img src="assets/logo.png" alt="" aria-hidden="true"></span>' +
          '<span>Dhadda</span><span class="hello" id="greeting">' + esc(greeting()) + '</span></div>' +
        '<div class="dock"><nav class="tabs" aria-label="Main">' + tabsHtml() + '</nav>' +
          '<button type="button" class="fab" id="add-btn" aria-label="Add">' + PLUS + '</button></div>' +
        '<div class="end">' +
          '<button type="button" class="ib sy" id="sync-btn" aria-label="Sync now" ' +
            'title="Up to date · sync now">' + icon('sync', 20) + '<i class="dot" aria-hidden="true"></i></button>' +
          '<button type="button" class="ib" id="search-btn" aria-label="Search">' + icon('search', 20) + '</button>' +
          '<button type="button" class="acct" id="account-btn" aria-label="Account: ' +
            esc(meta().userName || 'Binod') + '"><span class="ava">' + AVATAR + '</span></button>' +
        '</div>' +
      '</header>' +
      '<main class="wrap" id="screen"></main>';

    document.getElementById('add-btn').addEventListener('click', openAdd);
    document.getElementById('search-btn').addEventListener('click', focusSearch);
    document.getElementById('sync-btn').addEventListener('click', function () {
      var sync = window.dhaddaSync;
      if (typeof sync === 'function') sync();
    });
    document.querySelector('.tabs').addEventListener('click', function (event) {
      var button = event.target.closest('button[data-route]');
      if (button) window.dhaddaRouter.navigate(button.getAttribute('data-route'));
    });

    if (!mount.__routerStarted) {
      window.dhaddaRouter.start();
      mount.__routerStarted = true;
    }
    updateActive();
  }

  /* Glyphs, name and tabs arrive with the phone's data; redraw the bar's
     parts that depend on them. */
  function refreshChrome() {
    var tabs = document.querySelector('.tabs');
    if (!tabs) return;
    tabs.innerHTML = tabsHtml();
    updateActive();
    var sync = document.getElementById('sync-btn');
    if (sync) sync.innerHTML = icon('sync', 20) + '<i class="dot" aria-hidden="true"></i>';
    var search = document.getElementById('search-btn');
    if (search) search.innerHTML = icon('search', 20);
    var hello = document.getElementById('greeting');
    if (hello) hello.textContent = greeting();
  }

  window.dhaddaShell = {
    refreshChrome: refreshChrome,
    setSyncState: setSyncState,
    focusSearch: focusSearch,
    addTarget: addTarget,
    greeting: greeting
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', function () { mount(); });
  } else mount();
})();
