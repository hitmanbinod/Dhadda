/* Right slide-over drawer: Add / Edit / Details.
   Markup and values follow dhadda-web-home-v2.html (panel/add/save) and the
   phone's Add expense / entry details screens. Writes go to the real
   expense_txns_v1 key; no sample data is created. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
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
  function txns() { return S.load().txns; }
  function currentData() {
    return { txns: txns(), cats: S.load().cats, projects: S.load().projects, meta: S.load().meta };
  }
  function isToday(ms) {
    var now = new Date();
    var date = new Date(ms);
    return date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth() && date.getDate() === now.getDate();
  }
  function ledgerName(id) { return S.ledgerName(id); }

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

  /* The date menus follow the shared AD/BS calendar (calendar.js), like every
     other page; they stay hidden until Change is pressed. */
  function dateSelectsHtml(ms) {
    return window.dhaddaDateField.html('dw', ms, 'Date')
      .replace('class="dw-date-selects df"', 'class="dw-date-selects df" hidden');
  }
  function dayLabel(ms) { return window.DhaddaCal.shortDate(ms); }

  /* The phone's add screen lists only the chosen type's categories. */
  function catsOfType(cats, type) {
    return cats.filter(function (cat) { return (cat.type === 'income') === (type === 'income'); });
  }

  function addHtml(data) {
    var form = view.form;
    var chips = catsOfType(data.cats, form.type).map(function (cat) {
      var active = cat.id === form.catId;
      return '<button type="button" class="chip' + (active ? ' on' : '') + '" data-dw="cat" data-cat="' + esc(cat.id) +
        '" style="--c:' + S.colorOf('categories', cat.id, cat) + '">' +
        glyphTile('categories', cat.id, cat, 22) +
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
        '<label class="dw-amount ' + (form.type === 'income' ? 'income' : 'expense') + (Calc().hasOperator(form.amount) ? ' sum' : '') + '"><span class="cur">' + esc(window.currencySymbol()) + '</span>' +
          '<input id="dw-amount" inputmode="decimal" autocomplete="off" placeholder="0" aria-label="Amount" value="' + esc(form.amount) + '">' +
          '<span class="dw-answer" id="dw-answer" aria-live="polite"></span></label>' +
        calcKeysHtml() +
        '<div class="dw-when">' + (isToday(form.date) ? 'Today · ' : '') + dayLabel(form.date) +
          '<button type="button" class="dw-change" data-dw="date-toggle">Change</button></div>' +
        dateSelectsHtml(form.date) +
        '<div class="dw-label">Category</div><div class="dw-chips">' + chips + '</div>' +
        '<div class="dw-suggest" id="dw-suggest">' + suggestHtml() + '</div>' +
        '<div class="dw-label">Payment</div><div class="dw-seg">' + modes + '</div>' +
        '<input class="dw-note" id="dw-note" placeholder="Note" value="' + esc(form.note) + '">' +
        '<button type="button" class="dw-save" data-dw="save">' + label + '</button>' +
      '</div>';
  }

  function Calc() { return window.dhaddaCalc; }

  /* + − × ÷ = beside the amount, as the phone's keys above Save. A key never
     takes the focus from the amount box. */
  function calcKeysHtml() {
    var keys = Calc().OPERATORS.map(function (op, i) {
      return '<button type="button" class="dw-key" data-dw="calc" data-op="' + op + '" aria-label="' +
        ['Plus', 'Minus', 'Times', 'Divide'][i] + '">' + op + '</button>';
    }).join('');
    return '<div class="dw-calc" role="group" aria-label="Calculator">' + keys +
      '<button type="button" class="dw-key eq" data-dw="calc" data-op="=" aria-label="Equals">=</button></div>';
  }

  /* The live answer beside a sum (amount_field.dart): its text and tone. */
  function showAnswer() {
    var input = panel.querySelector('#dw-amount');
    var out = panel.querySelector('#dw-answer');
    if (!input || !out) return;
    var view = Calc().answerView(input.value, function (v) { return money(v); });
    out.textContent = view ? view.text : '';
    out.className = 'dw-answer' + (view ? ' ' + view.tone : '');
    var box = input.closest('.dw-amount');
    if (box) box.classList.toggle('sum', Calc().hasOperator(input.value));
  }

  /* Auto-category rules, as the phone's add screen (add_screen.dart
     _onNoteChanged): the first enabled rule that matches the note offers its
     category as a "Name?" chip; it never changes the choice itself, and it
     stops offering once a category was picked by hand (until the type is
     switched). */
  function noteChanged(value) {
    var form = view.form;
    var rule = form.chosen || !window.dhaddaRules ? null
      : window.dhaddaRules.match(value, form.type, S.load().cats);
    form.suggested = rule ? rule.categoryId : null;
  }
  function suggestHtml() {
    var id = view.form && view.form.suggested;
    if (!id) return '';
    var cat = S.catOf(id);
    return '<button type="button" class="chip dw-suggestion" data-dw="suggest" data-cat="' + esc(id) + '">' +
      icon('sparkle', 16) + esc(cat.name) + '?</button>';
  }
  function showSuggestion() {
    var box = panel.querySelector('#dw-suggest');
    if (box) box.innerHTML = suggestHtml();
  }
  function chooseCategory(id) {
    view.form.catId = id;
    view.form.chosen = true;
    view.form.suggested = null;
    Array.prototype.forEach.call(panel.querySelectorAll('.dw-chips .chip'), function (chip) {
      chip.classList.toggle('on', chip.getAttribute('data-cat') === id);
    });
    showSuggestion();
  }

  function detailsHtml(data, entry) {
    var cat = S.catOf(entry.categoryId);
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
        '<div class="dw-big">' + glyphTile('categories', cat.id, cat, 52) +
          '<div><small>' + (entry.type === 'income' ? 'Income' : 'Expense') + ' · ' + dayLabel(entry.date) + '</small>' +
          '<b class="n">' + (entry.type === 'income' ? money(entry.amount, { sign: true }) : money(-entry.amount)) + '</b></div></div>' +
        '<div class="dw-kv">' + rows + '</div>' +
        '<div class="dw-acts"><button type="button" class="btn" data-dw="edit">Edit</button>' +
          '<button type="button" class="btn" data-dw="duplicate">Duplicate</button>' +
          '<button type="button" class="btn del" data-dw="delete">Delete</button></div>' +
        '<div class="dw-confirm"' + (view.confirm ? '' : ' hidden') + '><span>Delete this entry?</span>' +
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

  function open(mode, id, opener, prefill) {
    ensureDom();
    view.mode = mode;
    view.id = id || null;
    view.opener = opener || document.activeElement;
    view.confirm = false;
    view.dup = null;
    if (mode === 'add') {
      var existing = id ? txns().find(function (t) { return t.id === id; }) : null;
      view.existing = existing || null;
      view.openedAt = Date.now();
      var cats = S.load().cats;
      // A duplicate opens a new entry filled in from the source, dated now
      // (like the phone's Repeat chips); only Save creates it.
      var from = prefill || existing;
      view.dup = prefill || null;
      view.form = {
        type: from ? from.type : 'expense',
        amount: from ? Calc().formatAmountExpression(cleanAmount(from.amount)) : '',
        catId: from ? from.categoryId : (catsOfType(cats, 'expense')[0] || cats[0] || {}).id,
        mode: from ? from.mode : 'cash',
        note: from ? from.note || '' : '',
        chosen: false,
        suggested: null,
        date: existing ? existing.date : Date.now()
      };
    }
    renderView();
    showAnswer();
    scrim.hidden = false;
    panel.classList.add('open');
    var first = panel.querySelector('#dw-amount') || panel.querySelector('.dw-back');
    if (first) first.focus();
  }

  function openAdd() { open('add', null); }
  function openDetails(id, options) {
    open('details', id);
    if (options && options.confirm) {
      view.confirm = true;
      renderView();
    }
  }
  /* A new entry filled in from entry `id`; nothing is written until Save. */
  function openDuplicate(id) {
    var source = txns().find(function (t) { return t.id === id; });
    if (source) open('add', null, null, source);
  }

  function close() {
    if (!panel || !panel.classList.contains('open')) return;
    panel.classList.remove('open');
    scrim.hidden = true;
    var opener = view.opener;
    view.mode = null;
    if (opener && typeof opener.focus === 'function') opener.focus();
  }

  function refresh() {
    if (window.dhaddaRouter) window.dhaddaRouter.render();
    window.dispatchEvent(new CustomEvent('dhadda:data-changed'));
  }

  function save() {
    var typed = document.getElementById('dw-amount').value;
    // An untouched edit keeps the stored number exactly, even off the paisa grid.
    // A sum saves its answer, rounded as the phone rounds it.
    var isSum = Calc().hasOperator(typed);
    var amount = view.existing && !isSum && cleanAmount(view.existing.amount) === cleanAmount(typed)
      ? view.existing.amount : (Calc().readAmount(typed) || 0);
    if (!amount) { document.getElementById('dw-amount').focus(); return; }
    var rows = txns().slice();
    var existing = view.existing;
    var date = withTimeOf(window.dhaddaDateField.read(panel, 'dw'),
      existing ? existing.date : view.openedAt);
    var changes = {
      type: view.form.type,
      amount: amount,
      categoryId: view.form.catId,
      date: date,
      note: document.getElementById('dw-note').value.trim(),
      mode: view.form.mode
    };
    var dup = view.dup;
    var entry = existing ? mergeEdit(existing, changes) : Object.assign({
      id: 'txn-' + Date.now() + '-' + Math.random().toString(36).slice(2, 6),
      projectId: dup ? dup.projectId || '' : null,
      accountId: dup ? dup.accountId || '' : undefined,
      ledgerId: dup ? dup.ledgerId : (window.dhaddaHome && window.dhaddaHome.state.account) || 'ledger_personal'
    }, changes);
    if (entry.accountId === undefined) delete entry.accountId;
    if (dup && changes.mode !== dup.mode) entry.accountId = '';
    if (existing) rows = rows.map(function (row) { return row.id === entry.id ? entry : row; });
    else rows.push(entry);
    S.setTxns(rows);
    pushSync('txn', entry.id, entry, 0);
    close();
    refresh();
  }

  function removeEntry(id) {
    S.setTxns(txns().filter(function (row) { return row.id !== id; }));
    pushSync('txn', id, {}, 1);
    refresh();
  }
  function remove() {
    removeEntry(view.id);
    close();
  }

  function onClick(event) {
    var target = event.target.closest('[data-dw]');
    if (!target || !panel.contains(target)) return;
    var action = target.getAttribute('data-dw');
    if (action === 'close') { close(); return; }
    if (action === 'back') { openDetails(view.id); return; }
    if (action === 'edit') { open('add', view.id, view.opener); return; }
    if (action === 'duplicate') { var source = view.id; close(); openDuplicate(source); return; }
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
      var form = view.form;
      var next = target.getAttribute('data-type');
      if (next === form.type) return;
      // Keep what was typed, then re-draw with the other type's categories.
      var amountEl = panel.querySelector('#dw-amount');
      var noteEl = panel.querySelector('#dw-note');
      if (amountEl) form.amount = amountEl.value;
      if (noteEl) form.note = noteEl.value;
      form.type = next;
      form.chosen = false;
      form.suggested = null;
      var ofType = catsOfType(S.load().cats, next);
      if (!ofType.some(function (cat) { return cat.id === form.catId; })) form.catId = ofType[0] && ofType[0].id;
      renderView();
      var focusEl = panel.querySelector('#dw-amount');
      if (focusEl) focusEl.focus();
      return;
    }
    if (action === 'cat') {
      chooseCategory(target.getAttribute('data-cat'));
      return;
    }
    if (action === 'suggest') { chooseCategory(target.getAttribute('data-cat')); return; }
    if (action === 'calc') {
      var box = panel.querySelector('#dw-amount');
      var op = target.getAttribute('data-op');
      setAmount(box, op === '=' ? Calc().equals(box.value) : Calc().press(box.value, op));
      box.focus();
      return;
    }
    if (action === 'pay') {
      view.form.mode = target.getAttribute('data-mode');
      Array.prototype.forEach.call(panel.querySelectorAll('.dw-seg button'), function (button) {
        button.classList.toggle('on', button.getAttribute('data-mode') === view.form.mode);
      });
    }
  }

  /* The box's rule (AmountExpressionFormatter): one number or a sum, grouped,
     the caret at the end; the answer beside it follows. */
  function setAmount(input, text) {
    input.value = text;
    view.form.amount = text;
    try { input.setSelectionRange(text.length, text.length); } catch (err) { /* not a text field */ }
    showAnswer();
  }
  function onInput(event) {
    if (event.target.id === 'dw-note') {
      view.form.note = event.target.value;
      noteChanged(event.target.value);
      showSuggestion();
      return;
    }
    if (event.target.id !== 'dw-amount') return;
    setAmount(event.target, Calc().formatEdit(view.form.amount || '', event.target.value));
  }

  function onChange(event) {
    if (!panel.contains(event.target) || !event.target.closest('.df')) return;
    view.form.date = window.dhaddaDateField.read(panel, 'dw');
    panel.querySelector('.dw-when').innerHTML = dayLabel(view.form.date) +
      '<button type="button" class="dw-change" data-dw="date-toggle">Change</button>';
  }

  function onKeydown(event) {
    if (event.target.id !== 'dw-amount') return;
    if (event.key === 'Enter') { event.preventDefault(); save(); }
    else if (event.key === '=' && !event.ctrlKey && !event.metaKey && !event.altKey) {
      event.preventDefault();
      setAmount(event.target, Calc().equals(event.target.value));
    }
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
    openEdit: function (id) { open('add', id); }, openDuplicate: openDuplicate, deleteEntry: removeEntry,
    isOpen: function () { return !!panel && panel.classList.contains('open'); },
    // Pure helpers, exposed for tests.
    cleanAmount: cleanAmount, parseAmount: parseAmount, withTimeOf: withTimeOf, mergeEdit: mergeEdit
  };
  window.addEventListener('dhadda:add', openAdd);
  window.addEventListener('dhadda:entry-details', function (event) {
    openDetails(event.detail && event.detail.id);
  });
})();
