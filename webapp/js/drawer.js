/* Right slide-over drawer: Add / Edit / Details.
   Markup and values follow dhadda-web-home-v2.html (panel/add/save) and the
   phone's Add transaction / entry details screens. Writes go to the real
   expense_txns_v1 key; no sample data is created. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
  // Used only when the phone has not sent its payment methods yet.
  var DEFAULT_METHODS = [
    { id: 'acct_cash', name: 'Cash', type: 'cash' }, { id: 'acct_bank', name: 'Bank', type: 'bank' },
    { id: 'acct_card', name: 'Card', type: 'card' }, { id: 'acct_ewallet', name: 'E-wallet', type: 'wallet' }
  ];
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
  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  /** "8:40 PM": the phone's 12-hour clock (TimeOfDay.format). */
  function formatTime12(hour, minute) {
    var h = hour % 12 === 0 ? 12 : hour % 12;
    return h + ':' + pad2(minute) + ' ' + (hour < 12 ? 'AM' : 'PM');
  }
  /** The entry's timestamp, as the phone saves it (add_screen.dart: the day
      plus the picked hour and minute, seconds zero). An edit whose day and
      time were not changed keeps `original` exactly. */
  function combineDateTime(dayMs, hour, minute, original) {
    var day = new Date(dayMs);
    if (original != null) {
      var was = new Date(original);
      if (was.getFullYear() === day.getFullYear() && was.getMonth() === day.getMonth() &&
          was.getDate() === day.getDate() && was.getHours() === hour && was.getMinutes() === minute) return original;
    }
    return new Date(day.getFullYear(), day.getMonth(), day.getDate(), hour, minute).getTime();
  }
  /** Merchants the entries already use, most recent first (ties: more uses,
      then name), de-duplicated case-insensitively with the newest spelling, as
      the phone's merchant list (lib/merchants.dart). Income has none. */
  function merchantList(rows) {
    var byKey = {};
    (rows || []).forEach(function (t) {
      var name = typeof t.merchant === 'string' ? t.merchant.trim() : '';
      if (!name) return;
      var key = name.toLowerCase(), old = byKey[key], used = t.date || 0;
      byKey[key] = {
        name: !old || used >= old.lastUsedAt ? name : old.name,
        key: key, lastUsedAt: Math.max(used, old ? old.lastUsedAt : 0), useCount: (old ? old.useCount : 0) + 1
      };
    });
    return Object.keys(byKey).map(function (key) { return byKey[key]; }).sort(function (a, b) {
      return (b.lastUsedAt - a.lastUsedAt) || (b.useCount - a.useCount) || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0);
    });
  }
  /** Up to four names: prefix matches first, then the rest that contain the
      text (MerchantStore.suggestions). With nothing typed: the eight latest. */
  function merchantSuggestions(list, query) {
    var q = String(query || '').trim().toLowerCase();
    if (!q) return list.slice(0, 8);
    var prefix = [], inside = [];
    for (var i = 0; i < list.length && prefix.length + inside.length < 4; i++) {
      if (list[i].key.indexOf(q) === 0) prefix.push(list[i]);
      else if (list[i].key.indexOf(q) >= 0) inside.push(list[i]);
    }
    return prefix.concat(inside).slice(0, 4);
  }
  /** What is saved for typed text: trimmed, and an existing name (any case)
      is reused as it is spelled (ExpenseStore.ensureMerchant). */
  function canonicalMerchant(typed, list) {
    var name = String(typed || '').trim();
    if (!name) return '';
    var key = name.toLowerCase();
    for (var i = 0; i < list.length; i++) if (list[i].key === key) return list[i].name;
    return name;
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
    return { txns: txns(), cats: S.load().cats, projects: S.load().projects, loans: S.load().loans || [], meta: S.load().meta };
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
    // The phone changed a category or payment method while the drawer is open.
    window.addEventListener('dhadda:data-changed', function () {
      if (!panel.classList.contains('open') || view.mode !== 'add') return;
      paintCats();
      paintPays();
    });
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
      .replace('class="dw-date-selects df"', 'class="dw-date-selects dw-edit df" id="dw-date-edit" hidden');
  }
  function dayLabel(ms) { return window.DhaddaCal.shortDate(ms); }

  /* ---------- the Details card: Date | Time, Merchant, Account, Event, Note ---------- */

  function row(iconName, label, body, extra) {
    return '<div class="dw-row' + (extra ? ' ' + extra : '') + '">' + icon(iconName, 24) +
      (label ? '<span class="dw-lbl">' + label + '</span>' : '') + body + '</div>';
  }
  function timeSelectsHtml(form) {
    var h12 = form.hour % 12 === 0 ? 12 : form.hour % 12, html = '';
    html += '<select id="dw-hh" aria-label="Hour">';
    for (var h = 1; h <= 12; h++) html += '<option value="' + h + '"' + (h === h12 ? ' selected' : '') + '>' + h + '</option>';
    html += '</select><span aria-hidden="true">:</span><select id="dw-mm" aria-label="Minute">';
    for (var m = 0; m < 60; m++) html += '<option value="' + m + '"' + (m === form.minute ? ' selected' : '') + '>' + pad2(m) + '</option>';
    html += '</select><select id="dw-ap" aria-label="AM or PM"><option value="AM"' + (form.hour < 12 ? ' selected' : '') +
      '>AM</option><option value="PM"' + (form.hour >= 12 ? ' selected' : '') + '>PM</option></select>';
    return html;
  }
  function ledgerChoices() {
    var list = S.load().ledgers.slice().sort(function (a, b) { return (a.sortOrder || 0) - (b.sortOrder || 0); });
    var cur = view.form.ledgerId;
    if (cur && !list.some(function (l) { return l.id === cur; })) list.push({ id: cur, name: ledgerName(cur) });
    return list;
  }
  function eventChoices() {
    var list = S.load().projects.slice().sort(function (a, b) { return (a.created || 0) - (b.created || 0); });
    var cur = view.form.projectId;
    // An event just created reaches the list with the phone's next snapshot.
    if (cur && !list.some(function (p) { return p.id === cur; })) list.push({ id: cur, name: 'New event' });
    return list;
  }
  function selectRow(iconName, label, id, options, current, muted) {
    return row(iconName, label, '<label class="dw-pick' + (muted ? ' muted' : '') + '"><select id="' + id + '" aria-label="' + label + '">' +
      options.map(function (o) {
        return '<option value="' + esc(o[0]) + '"' + (o[0] === current ? ' selected' : '') + '>' + esc(o[1]) + '</option>';
      }).join('') + '</select>' + icon('chevron-down', 18) + '</label>');
  }
  function merchantChipsHtml() {
    var form = view.form;
    var typed = form.merchant.trim().toLowerCase();
    var list = merchantList(txns());
    var picks = merchantSuggestions(list, form.merchant).filter(function (m) { return m.key !== typed; });
    return picks.map(function (m) {
      return '<button type="button" class="chip" data-dw="merchant-pick" data-name="' + esc(m.name) + '">' + esc(m.name) + '</button>';
    }).join('');
  }
  function detailsCardHtml() {
    var form = view.form;
    var ledgers = ledgerChoices().map(function (l) { return [l.id, l.name || l.id]; });
    var events = [['', 'No event']].concat(eventChoices().map(function (p) { return [p.id, p.name]; }), [['__new__', 'New event']]);
    return '<div class="dw-card" id="dw-details">' +
      '<div class="dw-row dw-halves">' +
        '<button type="button" class="dw-half" data-dw="date-toggle" aria-label="Change date">' + icon('calendar', 24) +
          '<span id="dw-date-label">' + esc(window.DhaddaCal.longDate(form.day)) + '</span></button>' +
        '<i class="dw-vsep" aria-hidden="true"></i>' +
        '<button type="button" class="dw-half" data-dw="time-toggle" aria-label="Change time">' + icon('time', 24) +
          '<span id="dw-time-label">' + formatTime12(form.hour, form.minute) + '</span></button>' +
      '</div>' +
      '<div class="dw-edit" id="dw-time-edit" hidden>' + timeSelectsHtml(form) + '</div>' +
      dateSelectsHtml(form.day) +
      (form.type === 'expense'
        ? '<div class="dw-row dw-merchant">' + icon('merchant', 24) +
            '<input id="dw-merchant" autocomplete="off" placeholder="Merchant" aria-label="Merchant" value="' + esc(form.merchant) + '">' +
            '<div class="dw-chips-row" id="dw-merchant-chips">' + merchantChipsHtml() + '</div></div>' : '') +
      selectRow('ledger', 'Account', 'dw-ledger', ledgers, form.ledgerId) +
      selectRow('event', 'Event', 'dw-event', events, form.projectId, !form.projectId) +
      row('note', '', '<input id="dw-note" placeholder="Note" aria-label="Note" autocomplete="off" value="' + esc(form.note) + '">') +
    '</div>' +
    '<p class="dw-hint">Receipt photos are added on your phone</p>';
  }

  /* The phone's add screen lists only the chosen type's categories. */
  function catsOfType(cats, type) {
    return cats.filter(function (cat) { return (cat.type === 'income') === (type === 'income'); });
  }

  function addHtml(data) {
    var form = view.form;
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
        '<div id="dw-cat-sec">' + catSectionHtml() + '</div>' +
        '<div class="dw-suggest" id="dw-suggest">' + suggestHtml() + '</div>' +
        '<div id="dw-pay-sec">' + paySectionHtml() + '</div>' +
        detailsCardHtml() +
        '<button type="button" class="dw-save" data-dw="save">' + label + '</button>' +
      '</div>';
  }

  /* ---------- Category and Payment Method: the phone's tiles (js/tiles.js) ---------- */

  function methods() { return window.dhaddaPayMethods; }
  /* The active payment methods in their order, plus the one this entry already
     uses if it was archived since (the phone's accountsForPicker). */
  function payChoices() {
    var live = methods() ? methods().active() : [];
    if (!live.length) live = DEFAULT_METHODS;
    var cur = view.form && view.form.accountId;
    if (cur && !live.some(function (a) { return a.id === cur; })) {
      var old = methods() && methods().byId(cur);
      if (old) live = live.concat([old]);
    }
    return live;
  }

  function catSectionHtml() {
    var T = window.dhaddaTiles, form = view.form;
    var items = catsOfType(S.load().cats, form.type).map(function (cat) {
      return T.categoryItem(cat, { selected: cat.id === form.catId });
    });
    return T.titleHtml('Category', 'data-dw="cat-new"') +
      T.gridHtml(items, { kind: 'cat', menu: true, drag: true, label: 'Category' });
  }
  function paySectionHtml() {
    var T = window.dhaddaTiles, form = view.form, list = payChoices();
    var items = list.map(function (a) { return T.paymentItem(a, { selected: a.id === form.accountId }); });
    // Fewer than four share the row equally; more wrap in rows of four.
    return T.titleHtml(form.type === 'income' ? 'Received In' : 'Payment Method') +
      '<div class="dw-pays" style="--ct-cols:' + Math.max(1, Math.min(4, items.length)) + '">' +
      T.gridHtml(items, { kind: 'pay', menu: false, drag: false, label: form.type === 'income' ? 'Received In' : 'Payment Method' }) + '</div>';
  }
  function paintCats() {
    var box = panel && panel.querySelector('#dw-cat-sec');
    if (box) box.innerHTML = catSectionHtml();
  }
  function paintPays() {
    var box = panel && panel.querySelector('#dw-pay-sec');
    if (box) box.innerHTML = paySectionHtml();
  }

  /* Keep what was typed before the form is redrawn or covered by an editor. */
  function keepTyped() {
    var amountEl = panel.querySelector('#dw-amount'), noteEl = panel.querySelector('#dw-note');
    var merchantEl = panel.querySelector('#dw-merchant');
    if (amountEl) view.form.amount = amountEl.value;
    if (noteEl) view.form.note = noteEl.value;
    if (merchantEl) view.form.merchant = merchantEl.value;
  }

  function bindTiles() {
    var T = window.dhaddaTiles, M = window.dhaddaManage;
    var cats = panel.querySelector('#dw-cat-sec'), pays = panel.querySelector('#dw-pay-sec');
    if (cats) {
      T.bind(cats, {
        onTap: function (id) { chooseCategory(id); },
        onMenu: function (id, anchor) {
          M.categoryMenu(id, anchor,
            function (cat) { editCategory(cat, false); }, function (cat) { editCategory(cat, true); });
        },
        onMove: function (id, target, before, type) { M.reorderByDrop(id, target, before, type).then(paintCats); },
        onNudge: function (id, delta, type) {
          M.nudge(id, delta, type).then(function () {
            paintCats();
            var again = panel.querySelector('.ct-wrap[data-tile="' + CSS.escape(id) + '"] .ct');
            if (again) again.focus();
          });
        }
      });
    }
    if (pays) {
      T.bind(pays, { onTap: function (id) { choosePayment(id); } });
    }
  }

  /* "+ New" and the tile menu open the category editor over the drawer; the
     drawer comes back with its form as it was (and a new category chosen). */
  function editCategory(record, confirm) {
    keepTyped();
    window.dhaddaManage.editFromDrawer(record, view.form.type, confirm, function (id) { resume(id); });
  }
  function resume(catId, eventId) {
    if (!view.form) return;
    view.mode = 'add';
    if (eventId) view.form.projectId = eventId;
    if (catId) { view.form.catId = catId; view.form.chosen = true; view.form.suggested = null; }
    // A category just created arrives with the phone's next snapshot; it is
    // chosen as soon as its tile can be drawn (save() falls back if it never comes).
    var ofType = catsOfType(S.load().cats, view.form.type);
    if (!catId && !ofType.some(function (cat) { return cat.id === view.form.catId; })) view.form.catId = ofType[0] && ofType[0].id;
    renderView();
    showAnswer();
    scrim.hidden = false;
    panel.classList.add('open');
    var focusEl = panel.querySelector('#dw-amount');
    if (focusEl) focusEl.focus();
  }

  function choosePayment(id) {
    var found = payChoices().filter(function (a) { return a.id === id; })[0];
    if (!found) return;
    view.form.accountId = id;
    view.form.mode = methods() ? methods().modeFor(found.type) : view.form.mode;
    window.dhaddaTiles.select(panel.querySelector('#dw-pay-sec'), id);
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
    window.dhaddaTiles.select(panel.querySelector('#dw-cat-sec'), id);
    showSuggestion();
  }

  /* "Split with", read-only: the lent-out loans the phone made from this
     expense (Loan.splitOf), then the rest as "Your part". Splitting itself
     stays on the phone. */
  function splitHtml(data, entry) {
    if (entry.type === 'income') return '';
    var loans = (data.loans || []).filter(function (l) { return l.splitOf === entry.id; });
    if (!loans.length) return '';
    var shared = 0;
    var rows = loans.map(function (l) {
      shared += Number(l.lent) || 0;
      var paid = !(S.loanPending(l) > 0);
      return '<div class="dw-split-row' + (paid ? ' paid' : '') + '"><span>' + esc(l.person) +
        ' <small>' + (paid ? 'Paid back' : 'Pending') + '</small></span><b class="n">' + money(l.lent) + '</b></div>';
    }).join('');
    var mine = Math.max(0, Math.round((entry.amount - shared) * 100) / 100);
    return '<h3 class="dw-split-title">Split with</h3><div class="dw-kv dw-split">' + rows +
      '<div class="dw-split-you"><span>Your part</span><b class="n">' + money(mine) + '</b></div></div>';
  }

  function detailsHtml(data, entry) {
    var cat = S.catOf(entry.categoryId);
    var event = data.projects.find(function (p) { return p.id === entry.projectId; });
    var rows = [
      ['Category', cat.name]
    ].concat(entry.type === 'income' || !entry.merchant ? [] : [['Merchant', entry.merchant]]).concat([
      ['Payment', S.MODE_LABEL[entry.mode] || 'Cash'],
      ['Account', ledgerName(entry.ledgerId)],
      ['Event', event ? event.name : 'No event'],
      ['Note', entry.note || 'No note'],
      ['Receipt', 'None']
    ]).map(function (row) {
      return '<div><span>' + row[0] + '</span>' + esc(row[1]) + '</div>';
    }).join('');
    return headerHtml('Details', true) +
      '<div class="dw-body">' +
        '<div class="dw-big">' + glyphTile('categories', cat.id, cat, 52) +
          '<div><small>' + (entry.type === 'income' ? 'Income' : 'Expense') + ' · ' + dayLabel(entry.date) + ' · ' +
          formatTime12(new Date(entry.date).getHours(), new Date(entry.date).getMinutes()) + '</small>' +
          '<b class="n">' + (entry.type === 'income' ? money(entry.amount, { sign: true }) : money(-entry.amount)) + '</b></div></div>' +
        '<div class="dw-kv">' + rows + '</div>' +
        splitHtml(data, entry) +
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
      bindTiles();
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
      var when = new Date(existing ? existing.date : Date.now());
      view.form = {
        type: from ? from.type : 'expense',
        amount: from ? Calc().formatAmountExpression(cleanAmount(from.amount)) : '',
        catId: from ? from.categoryId : (catsOfType(cats, 'expense')[0] || cats[0] || {}).id,
        mode: from ? from.mode : 'cash',
        accountId: from ? (from.accountId || (methods() ? methods().effectiveId(from) : 'acct_cash')) : 'acct_cash',
        note: from ? from.note || '' : '',
        chosen: false,
        suggested: null,
        // The phone's Date and Time rows: the day, and the clock time shown as hour and minute.
        day: new Date(when.getFullYear(), when.getMonth(), when.getDate()).getTime(),
        hour: when.getHours(),
        minute: when.getMinutes(),
        merchant: from && typeof from.merchant === 'string' ? from.merchant : '',
        // New entries go to the active account; an edit keeps its own book.
        ledgerId: from ? from.ledgerId || 'ledger_personal'
          : (window.dhaddaHome && window.dhaddaHome.state.account) || 'ledger_personal',
        projectId: from ? from.projectId || '' : ''
      };
      view.form.firstAccountId = existing ? view.form.accountId : null;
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
    var form0 = view.form;
    var date = combineDateTime(window.dhaddaDateField.read(panel, 'dw') || form0.day,
      form0.hour, form0.minute, existing ? existing.date : null);
    var known = catsOfType(S.load().cats, view.form.type);
    if (!known.some(function (cat) { return cat.id === view.form.catId; })) view.form.catId = known[0] && known[0].id;
    var typedMerchant = form0.type === 'expense' ? canonicalMerchant(
      (panel.querySelector('#dw-merchant') || {}).value || '', merchantList(txns())) : '';
    var changes = {
      type: view.form.type,
      amount: amount,
      categoryId: view.form.catId,
      date: date,
      note: document.getElementById('dw-note').value.trim(),
      mode: view.form.mode,
      ledgerId: form0.ledgerId,
      projectId: form0.projectId || ''
    };
    // As the phone: a merchant belongs to an expense only.
    if (typedMerchant) changes.merchant = typedMerchant;
    var dup = view.dup;
    var form = view.form;
    var entry = existing ? mergeEdit(existing, changes) : Object.assign({
      id: 'txn-' + Date.now() + '-' + Math.random().toString(36).slice(2, 6),
      accountId: dup ? dup.accountId || '' : undefined
    }, changes);
    if (!typedMerchant) delete entry.merchant;
    // The payment method chosen, as the phone saves it: its id, and the
    // payment its kind implies. An untouched edit keeps the entry as it was.
    if (!existing || form.accountId !== form.firstAccountId) {
      entry.accountId = form.accountId;
      entry.mode = form.mode;
    } else if (entry.accountId === undefined) delete entry.accountId;
    if (existing) rows = rows.map(function (row) { return row.id === entry.id ? entry : row; });
    else rows.push(entry);
    S.setTxns(rows);
    pushSync('txn', entry.id, entry, 0);
    close();
    refresh();
    if (window.dhaddaToast) window.dhaddaToast.show({ text: 'Saved' });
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
    if (action === 'date-toggle' || action === 'time-toggle') {
      // One editing row at a time, under the Date | Time row.
      var mine = panel.querySelector(action === 'date-toggle' ? '#dw-date-edit' : '#dw-time-edit');
      var other = panel.querySelector(action === 'date-toggle' ? '#dw-time-edit' : '#dw-date-edit');
      if (other) other.hidden = true;
      if (mine) mine.hidden = !mine.hidden;
      return;
    }
    if (action === 'merchant-pick') {
      var field = panel.querySelector('#dw-merchant');
      field.value = target.getAttribute('data-name');
      view.form.merchant = field.value;
      showMerchantChips();
      field.focus();
      return;
    }
    if (action === 'save') { save(); return; }
    if (action === 'type') {
      var form = view.form;
      var next = target.getAttribute('data-type');
      if (next === form.type) return;
      // Keep what was typed, then re-draw with the other type's categories.
      keepTyped();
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
    if (action === 'cat-new') { editCategory(null, false); return; }
    if (action === 'suggest') { chooseCategory(target.getAttribute('data-cat')); return; }
    if (action === 'calc') {
      var box = panel.querySelector('#dw-amount');
      var op = target.getAttribute('data-op');
      setAmount(box, op === '=' ? Calc().equals(box.value) : Calc().press(box.value, op));
      box.focus();
      return;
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
  function showMerchantChips() {
    var box = panel.querySelector('#dw-merchant-chips');
    if (box) box.innerHTML = merchantChipsHtml();
  }
  function onInput(event) {
    if (event.target.id === 'dw-merchant') {
      view.form.merchant = event.target.value;
      showMerchantChips();
      return;
    }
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
    if (!panel.contains(event.target)) return;
    var form = view.form, id = event.target.id;
    if (event.target.closest('.df')) {
      form.day = window.dhaddaDateField.read(panel, 'dw') || form.day;
      panel.querySelector('#dw-date-label').textContent = window.DhaddaCal.longDate(form.day);
    } else if (id === 'dw-hh' || id === 'dw-mm' || id === 'dw-ap') {
      var hh = Number(panel.querySelector('#dw-hh').value) % 12;
      form.hour = hh + (panel.querySelector('#dw-ap').value === 'PM' ? 12 : 0);
      form.minute = Number(panel.querySelector('#dw-mm').value);
      panel.querySelector('#dw-time-label').textContent = formatTime12(form.hour, form.minute);
    } else if (id === 'dw-ledger') {
      form.ledgerId = event.target.value;
    } else if (id === 'dw-event') {
      if (event.target.value === '__new__') {
        // The event editor opens over the drawer; the new event is chosen when it is saved.
        event.target.value = form.projectId;
        newEvent();
        return;
      }
      form.projectId = event.target.value;
      event.target.closest('.dw-pick').classList.toggle('muted', !form.projectId);
    }
  }
  function newEvent() {
    keepTyped();
    window.dhaddaManage.newEventFromDrawer(function (id) { resume(null, id); });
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
    cleanAmount: cleanAmount, parseAmount: parseAmount, withTimeOf: withTimeOf, mergeEdit: mergeEdit,
    formatTime12: formatTime12, combineDateTime: combineDateTime, merchantList: merchantList,
    merchantSuggestions: merchantSuggestions, canonicalMerchant: canonicalMerchant
  };
  window.addEventListener('dhadda:add', openAdd);
  window.addEventListener('dhadda:entry-details', function (event) {
    openDetails(event.detail && event.detail.id);
  });
})();
