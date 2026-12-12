/* Right slide-over drawer: Add / Edit / Details.
   Markup and values follow dhadda-web-home-v2.html (panel/add/save) and the
   phone's Add expense / entry details screens. Writes go to the real
   expense_txns_v1 key; no sample data is created. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
  var KEYS = S.KEYS;
  var MODES = ['Cash', 'Bank', 'Card', 'E-wallet'];
  var MODE_ID = { Cash: 'cash', Bank: 'bank', Card: 'card', 'E-wallet': 'ewallet' };
  var view = { mode: null, id: null, opener: null, form: null, existing: null, openedAt: 0 };
  var scrim, panel;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function read(key) {
    try { return JSON.parse(localStorage.getItem(key) || 'null'); }
    catch (err) { return null; }
  }
  function write(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); }
    catch (err) { /* storage is optional in demo/preview */ }
  }
  /** Mirror a local edit to the phone over LAN sync (no-op when unpaired). */
  function pushSync(type, id, data, deleted) {
    var sync = window.DhaddaSync;
    if (sync && typeof sync.setLocal === 'function') {
      sync.setLocal(type, id, data || {}, deleted ? 1 : 0);
    }
  }
  /** Same rule as the phone's formatAmountInput (amount_field.dart): digits,
      one decimal point, at most two decimals and 12 whole digits. */
  function cleanAmount(raw) {
    var match = String(raw == null ? '' : raw).replace(/[^\d.]/g, '').match(/^(\d*)(?:\.(\d*))?/);
    var whole = match[1].slice(0, 12);
    var hasDot = match[2] !== undefined;
    var fraction = (match[2] || '').slice(0, 2);
    return hasDot ? whole + '.' + fraction : whole;
  }
  function parseAmount(raw) {
    var value = parseFloat(cleanAmount(raw));
    return isFinite(value) && value > 0 ? Math.round(value * 100) / 100 : 0;
  }
  /** Date from the BS picker, with the time of day of `timeSource`. An
      unchanged day keeps `timeSource` exactly. */
  function withTimeOf(dayMs, timeSource) {
    var day = new Date(dayMs);
    var time = new Date(timeSource);
    if (day.getFullYear() === time.getFullYear() && day.getMonth() === time.getMonth() &&
        day.getDate() === time.getDate()) return timeSource;
    day.setHours(time.getHours(), time.getMinutes(), time.getSeconds(), time.getMilliseconds());
    return day.getTime();
  }
  /** Copy of `existing` with only the edited fields replaced, so merchant,
      accountId and any field the web does not know about survive the edit.
      A changed Payment clears accountId, so the phone derives it from mode. */
  function mergeEdit(existing, changes) {
    var entry = {};
    Object.keys(existing).forEach(function (key) { entry[key] = existing[key]; });
    Object.keys(changes).forEach(function (key) { entry[key] = changes[key]; });
    if (changes.mode !== existing.mode) entry.accountId = '';
    return entry;
  }
  function txns() { var rows = read(KEYS.txns); return Array.isArray(rows) ? rows : []; }
  function currentData() {
    return { txns: txns(), cats: S.load().cats, projects: read(KEYS.projects) || [], meta: S.load().meta };
  }
  function isToday(ms) {
    var now = new Date();
    var date = new Date(ms);
    return date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth() && date.getDate() === now.getDate();
  }
  function ledgerName(id) {
    var list = S.accounts({ txns: txns(), loans: read(KEYS.loans) || [] });
    var found = list.find(function (acc) { return acc.id === id; });
    return found ? found.name : (id || 'All accounts');
  }

  function ensureDom() {
    if (panel) return;
    scrim = document.createElement('div');
    scrim.className = 'dw-scrim';
    scrim.id = 'dw-scrim';
    scrim.hidden = true;
    panel = document.createElement('aside');
    panel.className = 'dw-panel';
    panel.id = 'dw-panel';
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-modal', 'true');
    panel.setAttribute('aria-label', 'Entry drawer');
    document.body.appendChild(scrim);
    document.body.appendChild(panel);

    scrim.addEventListener('click', close);
    panel.addEventListener('click', onClick);
    panel.addEventListener('input', onInput);
    panel.addEventListener('change', onChange);
    panel.addEventListener('keydown', onKeydown);
    document.addEventListener('keydown', onDocumentKeydown);
  }

  function headerHtml(title, back) {
    return '<div class="dw-head">' +
      (back ? '<button type="button" class="dw-back" data-dw="back">' + icon('chevron-left', 18) + 'Recent</button>' : '') +
      '<span class="dw-title">' + esc(title) + '</span>' +
      '<button type="button" class="dw-close" data-dw="close" aria-label="Close">' + icon('close', 18) + '</button>' +
    '</div>';
  }

  function dateSelectsHtml(bs) {
    var years = '';
    for (var year = B.BS_FIRST_YEAR; year <= B.BS_LAST_YEAR; year++) {
      years += '<option value="' + year + '"' + (year === bs.year ? ' selected' : '') + '>' + year + '</option>';
    }
    var months = '';
    for (var month = 1; month <= 12; month++) {
      months += '<option value="' + month + '"' + (month === bs.month ? ' selected' : '') + '>' + B.monthName(month) + '</option>';
    }
    var days = '';
    for (var day = 1; day <= B.daysInBsMonth(bs.year, bs.month); day++) {
      days += '<option value="' + day + '"' + (day === bs.day ? ' selected' : '') + '>' + day + '</option>';
    }
    return '<div class="dw-date-selects" hidden>' +
      '<select id="dw-year" aria-label="Year">' + years + '</select>' +
      '<select id="dw-month" aria-label="Month">' + months + '</select>' +
      '<select id="dw-day" aria-label="Day">' + days + '</select></div>';
  }

  function addHtml(data) {
    var form = view.form;
    var bs = B.adToBs(new Date(form.date));
    var chips = data.cats.map(function (cat) {
      var active = cat.id === form.catId;
      return '<button type="button" class="chip' + (active ? ' on' : '') + '" data-dw="cat" data-cat="' + esc(cat.id) +
        '" style="--c:' + S.colorOf(cat) + '">' +
        '<span class="tile" style="--c:' + S.colorOf(cat) + '">' + icon(S.iconOf(cat), 13) + '</span>' +
        esc(cat.name) + '</button>';
    }).join('');
    var modes = MODES.map(function (label) {
      var id = MODE_ID[label];
      return '<button type="button" data-dw="pay" data-mode="' + id + '"' +
        (form.mode === id ? ' class="on"' : '') + '>' + label + '</button>';
    }).join('');
    var label = 'Save';
    return headerHtml(view.id ? 'Edit entry' : 'New entry') +
      '<div class="dw-body">' +
        '<div class="dw-type seg">' +
          '<button type="button" data-dw="type" data-type="expense"' + (form.type === 'expense' ? ' class="on expense"' : '') + '>Expense</button>' +
          '<button type="button" data-dw="type" data-type="income"' + (form.type === 'income' ? ' class="on income"' : '') + '>Income</button>' +
        '</div>' +
        '<label class="dw-amount ' + (form.type === 'income' ? 'income' : 'expense') + '"><span class="cur">रू</span>' +
          '<input id="dw-amount" inputmode="decimal" autocomplete="off" placeholder="0" value="' + esc(form.amount) + '"></label>' +
        '<div class="dw-when">' + (isToday(form.date) ? 'Today · ' : '') + S.formatBsDay(form.date) +
          '<button type="button" class="dw-change" data-dw="date-toggle">Change</button></div>' +
        dateSelectsHtml(bs) +
        '<div class="dw-label">Category</div><div class="dw-chips">' + chips + '</div>' +
        '<div class="dw-label">Payment</div><div class="dw-seg">' + modes + '</div>' +
        '<input class="dw-note" id="dw-note" placeholder="Note" value="' + esc(form.note) + '">' +
        '<button type="button" class="dw-save" data-dw="save">' + label + '</button>' +
      '</div>';
  }

  function detailsHtml(data, entry) {
    var cat = S.catOf(data.cats, entry.categoryId);
    var event = data.projects.find(function (p) { return p.id === entry.projectId; });
    var rows = [
      ['Category', cat.name],
      ['Payment', S.MODE_LABEL[entry.mode] || 'Cash'],
      ['Account', ledgerName(entry.ledgerId)],
      ['Event', event ? event.name : 'No event'],
      ['Note', entry.note || 'No note'],
      ['Receipt', 'None']
    ].map(function (row) {
      return '<div><span>' + row[0] + '</span>' + esc(row[1]) + '</div>';
    }).join('');
    return headerHtml('Details', true) +
      '<div class="dw-body">' +
        '<div class="dw-big"><span class="tile" style="--c:' + S.colorOf(cat) + '">' + icon(S.iconOf(cat), 28) + '</span>' +
          '<div><small>' + (entry.type === 'income' ? 'Income' : 'Expense') + ' · ' + S.formatBsDay(entry.date) + '</small>' +
          '<b class="n">' + (entry.type === 'income' ? money(entry.amount, { sign: true }) : money(-entry.amount)) + '</b></div></div>' +
        '<div class="dw-kv">' + rows + '</div>' +
        '<div class="dw-acts"><button type="button" class="btn" data-dw="edit">Edit</button>' +
          '<button type="button" class="btn del" data-dw="delete">Delete</button></div>' +
        '<div class="dw-confirm" hidden><span>Delete this entry?</span>' +
          '<button type="button" class="btn del" data-dw="delete-yes">Delete</button>' +
          '<button type="button" class="btn" data-dw="delete-no">Cancel</button></div>' +
      '</div>';
  }

  function renderView() {
    var data = currentData();
    if (view.mode === 'details') {
      var entry = data.txns.find(function (t) { return t.id === view.id; });
      if (!entry) { close(); return; }
      panel.innerHTML = detailsHtml(data, entry);
    } else {
      panel.innerHTML = addHtml(data);
    }
  }

  function focusables() {
    return Array.prototype.filter.call(
      panel.querySelectorAll('button:not([disabled]), input, select, [tabindex]:not([tabindex="-1"])'),
      function (el) { return !el.hidden && el.offsetParent !== null; }
    );
  }

  function open(mode, id, opener) {
    ensureDom();
    view.mode = mode;
    view.id = id || null;
    view.opener = opener || document.activeElement;
    if (mode === 'add') {
      var existing = id ? txns().find(function (t) { return t.id === id; }) : null;
      view.existing = existing || null;
      view.openedAt = Date.now();
      var cats = S.load().cats;
      view.form = {
        type: existing ? existing.type : 'expense',
        amount: existing ? cleanAmount(existing.amount) : '',
        catId: existing ? existing.categoryId : (cats[0] && cats[0].id),
        mode: existing ? existing.mode : 'cash',
        note: existing ? existing.note || '' : '',
        date: existing ? existing.date : Date.now()
      };
    }
    renderView();
    scrim.hidden = false;
    panel.classList.add('open');
    var first = panel.querySelector('#dw-amount') || panel.querySelector('.dw-back');
    if (first) first.focus();
  }

  function openAdd() { open('add', null); }
  function openDetails(id) { open('details', id); }

  function close() {
    if (!panel || !panel.classList.contains('open')) return;
    panel.classList.remove('open');
    scrim.hidden = true;
    var opener = view.opener;
    view.mode = null;
    if (opener && typeof opener.focus === 'function') opener.focus();
  }

  function refresh() {
    if (window.dhaddaHome) window.dhaddaHome.render(document.getElementById('screen'));
    window.dispatchEvent(new CustomEvent('dhadda:data-changed'));
  }

  function save() {
    var typed = document.getElementById('dw-amount').value;
    // An untouched edit keeps the stored number exactly, even off the paisa grid.
    var amount = view.existing && cleanAmount(view.existing.amount) === cleanAmount(typed)
      ? view.existing.amount : parseAmount(typed);
    if (!amount) { document.getElementById('dw-amount').focus(); return; }
    var year = Number(document.getElementById('dw-year').value);
    var month = Number(document.getElementById('dw-month').value);
    var day = Number(document.getElementById('dw-day').value);
    var rows = txns();
    var existing = view.existing;
    var date = withTimeOf(B.bsToAd({ year: year, month: month, day: day }).getTime(),
      existing ? existing.date : view.openedAt);
    var changes = {
      type: view.form.type,
      amount: amount,
      categoryId: view.form.catId,
      date: date,
      note: document.getElementById('dw-note').value.trim(),
      mode: view.form.mode
    };
    var entry = existing ? mergeEdit(existing, changes) : Object.assign({
      id: 'txn-' + Date.now() + '-' + Math.random().toString(36).slice(2, 6),
      projectId: null,
      ledgerId: (window.dhaddaHome && window.dhaddaHome.state.account) || 'ledger_personal'
    }, changes);
    if (existing) rows = rows.map(function (row) { return row.id === entry.id ? entry : row; });
    else rows.push(entry);
    write(KEYS.txns, rows);
    pushSync('txn', entry.id, entry, 0);
    close();
    refresh();
  }

  function remove() {
    write(KEYS.txns, txns().filter(function (row) { return row.id !== view.id; }));
    pushSync('txn', view.id, {}, 1);
    close();
    refresh();
  }

  function onClick(event) {
    var target = event.target.closest('[data-dw]');
    if (!target || !panel.contains(target)) return;
    var action = target.getAttribute('data-dw');
    if (action === 'close') { close(); return; }
    if (action === 'back') { openDetails(view.id); return; }
    if (action === 'edit') { open('add', view.id, view.opener); return; }
    if (action === 'delete') { panel.querySelector('.dw-confirm').hidden = false; return; }
    if (action === 'delete-no') { panel.querySelector('.dw-confirm').hidden = true; return; }
    if (action === 'delete-yes') { remove(); return; }
    if (action === 'date-toggle') {
      var selects = panel.querySelector('.dw-date-selects');
      selects.hidden = !selects.hidden;
      return;
    }
    if (action === 'save') { save(); return; }
    if (action === 'type') {
      view.form.type = target.getAttribute('data-type');
      Array.prototype.forEach.call(panel.querySelectorAll('.dw-type button'), function (button) {
        button.className = button.getAttribute('data-type') === view.form.type ? 'on ' + view.form.type : '';
      });
      panel.querySelector('.dw-save').textContent = view.id ? 'Save changes' :
        (view.form.type === 'income' ? 'Save income' : 'Save expense');
      return;
    }
    if (action === 'cat') {
      view.form.catId = target.getAttribute('data-cat');
      Array.prototype.forEach.call(panel.querySelectorAll('.dw-chips .chip'), function (chip) {
        chip.classList.toggle('on', chip.getAttribute('data-cat') === view.form.catId);
      });
      return;
    }
    if (action === 'pay') {
      view.form.mode = target.getAttribute('data-mode');
      Array.prototype.forEach.call(panel.querySelectorAll('.dw-seg button'), function (button) {
        button.classList.toggle('on', button.getAttribute('data-mode') === view.form.mode);
      });
    }
  }

  function onInput(event) {
    if (event.target.id !== 'dw-amount') return;
    var cleaned = cleanAmount(event.target.value);
    if (cleaned !== event.target.value) event.target.value = cleaned;
    view.form.amount = cleaned;
  }

  function onChange(event) {
    if (!panel.contains(event.target)) return;
    var year = Number(document.getElementById('dw-year').value);
    var month = Number(document.getElementById('dw-month').value);
    var daySelect = document.getElementById('dw-day');
    var days = B.daysInBsMonth(year, month);
    if (daySelect.options.length !== days) {
      var options = '';
      for (var day = 1; day <= days; day++) options += '<option value="' + day + '">' + day + '</option>';
      daySelect.innerHTML = options;
    }
    if (Number(daySelect.value) > days) daySelect.value = String(days);
    var bs = { year: year, month: month, day: Number(daySelect.value) };
    view.form.date = B.bsToAd(bs).getTime();
    panel.querySelector('.dw-when').innerHTML = S.formatBsDay(view.form.date) +
      '<button type="button" class="dw-change" data-dw="date-toggle">Change</button>';
  }

  function onKeydown(event) {
    if (event.key === 'Enter' && event.target.id === 'dw-amount') { event.preventDefault(); save(); }
  }

  function onDocumentKeydown(event) {
    if (!panel || !panel.classList.contains('open')) return;
    if (event.key === 'Escape') { event.preventDefault(); close(); return; }
    if (event.key !== 'Tab') return;
    var items = focusables();
    if (!items.length) return;
    var first = items[0], last = items[items.length - 1];
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  }

  window.dhaddaDrawer = {
    openAdd: openAdd, openDetails: openDetails, close: close,
    // Pure helpers, exposed for tests.
    cleanAmount: cleanAmount, parseAmount: parseAmount, withTimeOf: withTimeOf, mergeEdit: mergeEdit
  };
  window.addEventListener('dhadda:add', openAdd);
  window.addEventListener('dhadda:entry-details', function (event) {
    openDetails(event.detail && event.detail.id);
  });
})();
