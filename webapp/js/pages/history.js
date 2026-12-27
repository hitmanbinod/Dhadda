/* History - Entries / Categories, following the phone screen in
   design/UI_TABS_GUIDE.md. On a wide screen the entry list sits beside a
   sticky panel: totals for the current filter, or the clicked entry's
   details. A long list is drawn 200 rows at a time as you scroll. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var CHUNK = 200;
  var VIEWS = [{ id: 'entries', label: 'Entries' }, { id: 'categories', label: 'Categories' }];
  var PERIODS = [
    { id: 'all', label: 'All time' }, { id: 'month', label: 'This month' },
    { id: 'last', label: 'Last month' }, { id: '3months', label: 'Last 3 months' },
    { id: 'year', label: 'This year' }
  ];
  var SORTS = [['newest', 'Newest first'], ['oldest', 'Oldest first'], ['high', 'Highest amount'], ['low', 'Lowest amount']];
  var MODES = [['all', 'All payments'], ['cash', 'Cash'], ['bank', 'Bank'], ['card', 'Card'], ['ewallet', 'E-wallet']];
  var state = {
    view: 'entries', query: '', cat: 'all', mode: 'all', account: 'all', period: 'all', sort: 'newest',
    selected: null, confirming: false,
    sel: new Set(), lastIdx: -1, confirmBulk: false
  };
  var view = { list: [], rendered: 0, lastDay: null, observer: null, key: '' };
  var searchTimer = null;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function isWide() { return window.matchMedia('(min-width: 1000px)').matches; }
  function amountText(t) {
    return t.type === 'income' ? money(t.amount, { sign: true }) : money(-t.amount);
  }

  /* ---------- filtering (one pass over the newest-first list) ---------- */

  function periodRange(id) {
    id = id || state.period;
    var today = Cal.todayCursor();
    if (id === 'month') return Cal.bounds(today.year, today.month, 1);
    if (id === 'last') {
      var prev = Cal.shift(today.year, today.month, -1);
      return Cal.bounds(prev.year, prev.month, 1);
    }
    if (id === '3months') return Cal.bounds(today.year, today.month, 3);
    if (id === 'year') {
      return [Cal.monthStart(today.year, 1), Cal.monthStart(today.year + 1, 1)];
    }
    return null;
  }

  /* The phone's History sort (history_screen.dart _filtered/_dayGroups): the
     list arrives newest first. Oldest reverses it; by amount the list is
     sorted (stable), then collected under day headers in the order each day
     first appears, so a day's entries stay together. Runs once per filter or
     data change (compute is memoised), not per render. */
  function sortList(list) {
    var mode = state.sort;
    if (mode === 'newest') return list;
    if (mode === 'oldest') return list.reverse();
    var sign = mode === 'high' ? -1 : 1;
    var ranked = list.map(function (t, i) { return { t: t, i: i }; });
    ranked.sort(function (a, b) { return sign * ((a.t.amount || 0) - (b.t.amount || 0)) || a.i - b.i; });
    var order = [], byDay = {};
    ranked.forEach(function (r) {
      var key = Cal.dayKey(r.t.date);
      if (!byDay[key]) { byDay[key] = []; order.push(key); }
      byDay[key].push(r.t);
    });
    var out = [];
    order.forEach(function (key) { Array.prototype.push.apply(out, byDay[key]); });
    return out;
  }

  function compute() {
    var d = S.derived();
    var key = [d.version, Cal.system(), state.query, state.cat, state.mode, state.account, state.period, state.sort].join('|');
    if (view.key === key) return;
    view.key = key;
    var sorted = d.sorted, lo = 0, hi = sorted.length;
    var range = periodRange();
    if (range) { var b = S.bounds(range[0], range[1]); lo = b[0]; hi = b[1]; }
    var q = state.query.trim().toLowerCase();
    var keys = q ? S.searchKeys() : null;
    var list = [], spent = 0, income = 0, biggest = null;
    for (var i = lo; i < hi; i++) {
      var t = sorted[i];
      if (state.cat !== 'all' && (t.categoryId || 'other') !== state.cat) continue;
      if (state.mode !== 'all' && (t.mode || 'cash') !== state.mode) continue;
      if (state.account !== 'all' && t.ledgerId !== state.account) continue;
      if (keys && keys[i].indexOf(q) < 0) continue;
      list.push(t);
      if (t.type === 'income') income += t.amount || 0;
      else {
        spent += t.amount || 0;
        if (!biggest || (t.amount || 0) > (biggest.amount || 0)) biggest = t;
      }
    }
    view.list = sortList(list);
    view.totals = { count: list.length, spent: spent, income: income, biggest: biggest };
  }

  /* ---------- rows ---------- */

  function dayLabel(ms) { return Cal.dayHead(ms); }

  function rowHtml(t) {
    var cat = S.catOf(t.categoryId);
    var title = t.note || cat.name;
    var picked = state.sel.has(t.id);
    return '<div class="row hist-row' + (state.selected === t.id ? ' on' : '') + (picked ? ' is-picked' : '') + '" data-txn="' + esc(t.id) + '">' +
      '<button type="button" class="ck' + (picked ? ' on' : '') + '" role="checkbox" aria-checked="' + picked +
        '" aria-label="' + esc('Select ' + title + ', ' + (t.type === 'income' ? money(t.amount, { sign: true }) : money(-t.amount))) + '" data-ck="' + esc(t.id) + '">' + (picked ? icon('check', 14) : '') + '</button>' +
      '<span class="c-date">' + esc(Cal.shortDate(t.date)) + '</span>' +
      glyphTile('categories', cat.id, cat) +
      '<div class="t"><b>' + esc(title) + '</b>' + (t.note ? '<small>' + esc(cat.name) + '</small>' : '') + '</div>' +
      '<span class="c-pay">' + esc(S.MODE_LABEL[t.mode] || 'Cash') + '</span>' +
      '<span class="v n">' + amountText(t) + '</span>' +
      '<button type="button" class="ib row-more" data-rm="' + esc(t.id) + '" aria-label="Entry menu" aria-haspopup="menu">' +
        icon('moreVertical', 18) + '</button></div>';
  }

  /* Rows [from, to) as HTML, with a day header whenever the day changes. */
  function chunkHtml(from, to) {
    var html = '';
    for (var i = from; i < to; i++) {
      var t = view.list[i];
      var key = Cal.dayKey(t.date);
      if (key !== view.lastDay) {
        view.lastDay = key;
        // the day's net is over the rows loaded so far plus the rest of that day
        var net = 0;
        for (var j = i; j < view.list.length && Cal.dayKey(view.list[j].date) === key; j++) {
          net += view.list[j].type === 'income' ? (view.list[j].amount || 0) : -(view.list[j].amount || 0);
        }
        html += '<div class="day-head"><span>' + esc(dayLabel(t.date)) + '</span>' +
          '<span class="n net">' + money(net, { sign: true }) + '</span></div>';
      }
      html += rowHtml(t);
    }
    return html;
  }

  function fillResults(results, keepCount) {
    if (view.observer) { view.observer.disconnect(); view.observer = null; }
    if (!view.list.length) {
      var filtered = state.query || state.cat !== 'all' || state.mode !== 'all' ||
        state.account !== 'all' || state.period !== 'all';
      results.innerHTML = '<div class="empty-state"><h2>' + (filtered ? 'No entries found' : 'No entries yet') + '</h2>' +
        '<p>' + (filtered ? 'Try a different search or clear a filter.' : 'Entries you add on the phone or here show up in this list.') + '</p></div>';
      view.rendered = 0;
      return;
    }
    view.lastDay = null;
    var count = Math.min(view.list.length, Math.max(CHUNK, keepCount || 0));
    results.innerHTML = chunkHtml(0, count) + (count < view.list.length ? '<div class="more" aria-hidden="true"></div>' : '');
    view.rendered = count;
    watchMore(results);
  }

  function watchMore(results) {
    var sentinel = results.querySelector('.more');
    if (!sentinel || typeof IntersectionObserver !== 'function') return;
    view.observer = new IntersectionObserver(function (entries) {
      if (!entries[0].isIntersecting) return;
      var to = Math.min(view.list.length, view.rendered + CHUNK);
      sentinel.insertAdjacentHTML('beforebegin', chunkHtml(view.rendered, to));
      view.rendered = to;
      if (to >= view.list.length) { view.observer.disconnect(); sentinel.remove(); }
    }, { rootMargin: '800px 0px' });
    view.observer.observe(sentinel);
  }

  /* ---------- side panel ---------- */

  function totalsHtml() {
    var t = view.totals;
    var big = t.biggest;
    var bigCat = big ? S.catOf(big.categoryId) : null;
    return '<div class="ch"><h2>This view</h2></div>' +
      '<div class="side-kv"><span>Entries</span><b class="n">' + t.count.toLocaleString('en-IN') + '</b></div>' +
      '<div class="side-kv"><span>Spent</span><b class="n" style="color:var(--spent)">' + money(t.spent) + '</b></div>' +
      '<div class="side-kv"><span>Income</span><b class="n" style="color:var(--income)">' + money(t.income) + '</b></div>' +
      '<div class="side-kv"><span>Biggest</span><b class="n">' + (big ? money(big.amount) : '-') + '</b></div>' +
      (big ? '<div class="side-note">' + esc(big.note || bigCat.name) + ' · ' + esc(Cal.shortDate(big.date)) + '</div>' : '') +
      '<p class="side-hint">Click an entry to see its details here.</p>';
  }

  function detailsPanelHtml(t) {
    var cat = S.catOf(t.categoryId);
    var event = S.load().projects.filter(function (p) { return p.id === t.projectId; })[0];
    var rows = [
      ['Category', cat.name], ['Payment', S.MODE_LABEL[t.mode] || 'Cash'],
      ['Account', S.ledgerName(t.ledgerId)], ['Event', event ? event.name : 'No event'],
      ['Note', t.note || 'No note']
    ].map(function (row) {
      return '<div class="side-kv"><span>' + row[0] + '</span><b>' + esc(row[1]) + '</b></div>';
    }).join('');
    return '<div class="ch"><h2>Details</h2>' +
        '<button type="button" class="ib" data-side="close" aria-label="Close details">' + icon('close', 18) + '</button></div>' +
      '<div class="side-big">' + glyphTile('categories', cat.id, cat, 52) +
        '<div><small>' + (t.type === 'income' ? 'Income' : 'Expense') + ' · ' + esc(Cal.longDate(t.date)) + '</small>' +
        '<b class="n">' + amountText(t) + '</b></div></div>' + rows +
      (state.confirming
        ? '<div class="side-confirm"><span>Delete this entry?</span>' +
            '<button type="button" class="btn del" data-side="delete-yes">Delete</button>' +
            '<button type="button" class="btn" data-side="delete-no">Cancel</button></div>'
        : '<div class="side-acts"><button type="button" class="btn" data-side="edit">' + icon('edit', 18) + 'Edit</button>' +
            '<button type="button" class="btn" data-side="duplicate">Duplicate</button>' +
            '<button type="button" class="btn del" data-side="delete">' + icon('trash', 18) + 'Delete</button></div>');
  }

  function fillSide(screen) {
    var side = screen.querySelector('#hist-side');
    if (!side) return;
    var t = state.selected && S.derived().sorted.filter(function (x) { return x.id === state.selected; })[0];
    if (state.selected && !t) { state.selected = null; state.confirming = false; }
    side.innerHTML = t ? detailsPanelHtml(t) : totalsHtml();
  }

  /* ---------- shell ---------- */

  function selectHtml(id, label, options, value, allValue) {
    return '<label class="sel' + (value !== allValue ? ' on' : '') + '" data-all="' + allValue + '">' +
      '<select id="' + id + '" aria-label="' + label + '">' + options + '</select>' +
      icon('chevron-down', 18) + '</label>';
  }
  function opt(value, label, current) {
    return '<option value="' + esc(value) + '"' + (value === current ? ' selected' : '') + '>' + esc(label) + '</option>';
  }

  function toolsHtml() {
    var cats = S.load().cats;
    function group(label, type) {
      return '<optgroup label="' + label + '">' + cats.filter(function (c) { return (c.type === 'income') === (type === 'income'); })
        .map(function (c) { return opt(c.id, c.name, state.cat); }).join('') + '</optgroup>';
    }
    var catOptions = opt('all', 'All categories', state.cat) + group('Expense', 'expense') + group('Income', 'income');
    var modeOptions = MODES.map(function (m) { return opt(m[0], m[1], state.mode); }).join('');
    var acctOptions = opt('all', 'All accounts', state.account) + S.accounts().filter(function (a) { return a.id; })
      .map(function (a) { return opt(a.id, a.name, state.account); }).join('');
    var periodOptions = PERIODS.map(function (p) { return opt(p.id, p.label, state.period); }).join('');
    var sortOptions = SORTS.map(function (m) { return opt(m[0], m[1], state.sort); }).join('');
    return '<div class="hist-tools"><input class="page-search" id="hist-q" type="search" placeholder="Search" autocomplete="off" value="' + esc(state.query) + '">' +
      '<div class="filters">' +
        selectHtml('f-period', 'Period', periodOptions, state.period, 'all') +
        selectHtml('f-cat', 'Category', catOptions, state.cat, 'all') +
        selectHtml('f-mode', 'Payment', modeOptions, state.mode, 'all') +
        selectHtml('f-acct', 'Account', acctOptions, state.account, 'all') +
        selectHtml('f-sort', 'Sort', sortOptions, state.sort, 'newest') +
      '</div></div>';
  }

  /* ---------- selection bar ---------- */

  function selectionTotals() {
    var net = 0, expense = 0, income = 0, types = {};
    state.sel.forEach(function (id) {
      var t = S.txnById(id);
      if (!t) return;
      types[t.type === 'income' ? 'income' : 'expense'] = true;
      if (t.type === 'income') { income += t.amount || 0; net += t.amount || 0; }
      else { expense += t.amount || 0; net -= t.amount || 0; }
    });
    return { net: net, expense: expense, income: income, types: Object.keys(types) };
  }

  function fillBar(screen) {
    var bar = screen.querySelector('#hist-bar');
    if (!bar) return;
    var n = state.sel.size;
    bar.hidden = n === 0;
    if (!n) { bar.innerHTML = ''; state.confirmBulk = false; return; }
    var totals = selectionTotals();
    var label = '<span class="sel-count"><b>' + n.toLocaleString('en-IN') + ' selected</b> · <span class="n">' +
      money(totals.net, { sign: true }) + '</span></span>';
    if (state.confirmBulk) {
      bar.innerHTML = label + '<div class="sel-acts"><span class="sel-ask">Delete ' + n.toLocaleString('en-IN') +
        (n === 1 ? ' entry' : ' entries') + '?</span>' +
        '<button type="button" class="btn del" data-bar="delete-yes">Delete</button>' +
        '<button type="button" class="btn" data-bar="delete-no">Cancel</button></div>';
      return;
    }
    bar.innerHTML = label + '<div class="sel-acts">' +
      (n < view.list.length ? '<button type="button" class="btn" data-bar="all">Select all ' + view.list.length.toLocaleString('en-IN') + '</button>' : '') +
      '<button type="button" class="btn" data-bar="category" aria-haspopup="menu">Change category</button>' +
      '<button type="button" class="btn" data-bar="account" aria-haspopup="menu">Change account</button>' +
      '<button type="button" class="btn" data-bar="event" aria-haspopup="menu">Move to event</button>' +
      '<button type="button" class="btn del" data-bar="delete">' + icon('trash', 16) + 'Delete</button>' +
      '<button type="button" class="ib" data-bar="clear" aria-label="Clear selection">' + icon('close', 18) + '</button></div>';
  }

  function setChecked(row, on) {
    row.classList.toggle('is-picked', on);
    var box = row.querySelector('.ck');
    if (!box) return;
    box.classList.toggle('on', on);
    box.setAttribute('aria-checked', String(on));
    box.innerHTML = on ? icon('check', 14) : '';
  }

  /* Tick or untick one entry; with Shift, every entry between this and the
     last one ticked in the list. */
  function toggleEntry(screen, id, shift) {
    var index = -1;
    for (var i = 0; i < view.list.length; i++) if (view.list[i].id === id) { index = i; break; }
    var on = !state.sel.has(id);
    var ids = [id];
    if (shift && state.lastIdx >= 0 && index >= 0) {
      ids = [];
      for (var j = Math.min(index, state.lastIdx); j <= Math.max(index, state.lastIdx); j++) ids.push(view.list[j].id);
    }
    ids.forEach(function (one) { if (on) state.sel.add(one); else state.sel.delete(one); });
    state.lastIdx = index;
    ids.forEach(function (one) {
      var row = screen.querySelector('.hist-row[data-txn="' + CSS.escape(one) + '"]');
      if (row) setChecked(row, on);
    });
    state.confirmBulk = false;
    fillBar(screen);
  }

  function clearSelection(screen) {
    if (!state.sel.size) return;
    state.sel = new Set();
    state.lastIdx = -1;
    state.confirmBulk = false;
    var rows = screen.querySelectorAll('.hist-row.is-picked');
    Array.prototype.forEach.call(rows, function (row) { setChecked(row, false); });
    fillBar(screen);
  }

  /* One push for the whole selection (and one redraw when the phone's copy
     comes back), however many entries there are. */
  function bulk(screen, change) {
    var W = window.dhaddaWrite;
    var rows = [];
    state.sel.forEach(function (id) {
      var t = S.txnById(id);
      if (!t) return;
      if (change === 'delete') rows.push({ t: 'txn', id: id, data: {}, d: 1 });
      else rows.push({ t: 'txn', id: id, data: W.txnData(W.copy(t, change)) });
    });
    state.sel = new Set();
    state.lastIdx = -1;
    state.confirmBulk = false;
    if (change === 'delete' && state.selected && rows.some(function (r) { return r.id === state.selected; })) {
      state.selected = null;
    }
    return W.commit(rows).then(function (ms) {
      window.__lastBulk = { rows: rows.length, ms: ms };
      fillBar(screen);
    });
  }

  function categoryMenu(anchor, screen) {
    var types = selectionTotals().types;
    if (types.length !== 1) {
      window.dhaddaMenu.open(anchor, [{ id: '', label: 'Select expenses or income, not both', disabled: true }], function () {});
      return;
    }
    var cats = S.load().cats.filter(function (c) { return (c.type === 'income') === (types[0] === 'income'); });
    window.dhaddaMenu.open(anchor, cats.map(function (c) {
      return { id: c.id, label: c.name, html: glyphTile('categories', c.id, c, 22) };
    }), function (id) { bulk(screen, { categoryId: id }); }, { alignLeft: true });
  }

  /* Whose book the entries belong to, not how they were paid. */
  function accountMenu(anchor, screen) {
    window.dhaddaMenu.open(anchor, S.accounts().filter(function (a) { return a.id; }).map(function (a) {
      return { id: a.id, label: a.name, html: glyphHtml('accounts', a.id, 22) };
    }), function (id) { bulk(screen, { ledgerId: id }); }, { alignLeft: true });
  }

  function eventMenu(anchor, screen) {
    var items = [{ id: '', label: 'No event' }].concat(S.load().projects.map(function (p) {
      return { id: 'e:' + p.id, label: p.name, html: glyphTile('events', p.id, p, 22) };
    }));
    window.dhaddaMenu.open(anchor, items, function (id) {
      bulk(screen, { projectId: id.indexOf('e:') === 0 ? id.slice(2) : '' });
    }, { alignLeft: true });
  }

  function entryMenu(anchor, id, screen) {
    window.dhaddaMenu.open(anchor, [
      { id: 'edit', label: 'Edit' }, { id: 'duplicate', label: 'Duplicate' },
      { id: 'delete', label: 'Delete', danger: true }
    ], function (choice) {
      if (choice === 'edit') window.dhaddaDrawer.openEdit(id);
      else if (choice === 'duplicate') window.dhaddaDrawer.openDuplicate(id);
      else requestDelete(screen, id);
    });
  }

  /* Delete asks first, where the entry's details are shown. */
  function requestDelete(screen, id) {
    if (!isWide()) { window.dhaddaDrawer.openDetails(id, { confirm: true }); return; }
    state.confirming = true;
    select(screen, id);
  }

  function shellHtml() {
    var tabs = '<div class="seg page-tabs">' + VIEWS.map(function (v) {
      return '<button type="button" data-view="' + v.id + '"' + (v.id === state.view ? ' class="on"' : '') + '>' + v.label + '</button>';
    }).join('') + '</div>';
    var body;
    if (state.view === 'entries') {
      body = '<div class="hist-grid"><div class="hist-main">' + toolsHtml() +
        '<div class="sel-bar card" id="hist-bar" hidden></div>' +
        '<section class="card" id="hist-results"></section></div>' +
        '<aside class="hist-side"><section class="card pad" id="hist-side"></section></aside></div>';
    } else {
      body = '<div class="hist-grid"><div class="hist-main"><div class="hist-tools" id="mg-tools"></div>' +
        '<section class="card" id="hist-results"></section></div>' +
        '<aside class="hist-side"><section class="card pad" id="hist-side"></section></aside></div>';
    }
    return '<div class="page"><div class="head"><h1>History</h1></div>' + tabs + body + '</div>';
  }

  function renderHistory(screen) {
    bind(screen);
    if (!S.load().loaded) {
      screen.innerHTML = '<div class="page"><div class="head"><h1>History</h1></div><div class="g"><section class="card span-12"><div class="skeleton" style="height:240px"></div></section></div></div>';
      screen.__histBuilt = null;
      return;
    }
    if (screen.__histBuilt !== state.view || !screen.querySelector('#hist-results')) {
      screen.innerHTML = shellHtml();
      screen.__histBuilt = state.view;
      view.key = '';
      view.rendered = 0;
    }
    if (state.view !== 'entries') {
      window.dhaddaManage.render(screen, state.view);
      return;
    }
    // Data refresh: keep the typed query and the number of rows already loaded.
    var keep = view.rendered;
    compute();
    pruneSelection();
    fillResults(screen.querySelector('#hist-results'), keep);
    fillSide(screen);
    fillBar(screen);
  }

  /* Entries deleted elsewhere drop out of the selection. */
  function pruneSelection() {
    if (!state.sel.size) return;
    state.sel.forEach(function (id) { if (!S.txnById(id)) state.sel.delete(id); });
  }

  function refilter(screen) {
    view.key = '';
    compute();
    fillResults(screen.querySelector('#hist-results'), 0);
    fillSide(screen);
    fillBar(screen);
    // the toolbar highlights an active filter
    Array.prototype.forEach.call(screen.querySelectorAll('.sel'), function (label) {
      var sel = label.querySelector('select');
      label.classList.toggle('on', sel.value !== (label.getAttribute('data-all') || 'all'));
    });
  }

  function bind(screen) {
    if (screen.__historyBound) return;
    screen.__historyBound = true;
    screen.addEventListener('input', function (event) {
      if (event.target.id !== 'hist-q') return;
      var value = event.target.value;
      clearTimeout(searchTimer);
      searchTimer = setTimeout(function () { state.query = value; refilter(screen); }, 160);
    });
    screen.addEventListener('change', function (event) {
      var map = { 'f-cat': 'cat', 'f-mode': 'mode', 'f-acct': 'account', 'f-period': 'period', 'f-sort': 'sort' };
      var key = map[event.target.id];
      if (!key) return;
      state[key] = event.target.value;
      refilter(screen);
    });
    screen.addEventListener('click', function (event) {
      var side = event.target.closest('[data-side]');
      if (side && screen.contains(side)) {
        var act = side.getAttribute('data-side');
        if (act === 'close') { state.selected = null; state.confirming = false; select(screen, null); }
        else if (act === 'edit') window.dhaddaDrawer.openEdit(state.selected);
        else if (act === 'duplicate') window.dhaddaDrawer.openDuplicate(state.selected);
        else if (act === 'delete') { state.confirming = true; fillSide(screen); }
        else if (act === 'delete-no') { state.confirming = false; fillSide(screen); }
        else if (act === 'delete-yes') {
          var id = state.selected;
          state.selected = null; state.confirming = false;
          window.dhaddaDrawer.deleteEntry(id);
        }
        return;
      }
      var bar = event.target.closest('[data-bar]');
      if (bar && screen.contains(bar)) {
        var what = bar.getAttribute('data-bar');
        if (what === 'clear') clearSelection(screen);
        else if (what === 'all') {
          view.list.forEach(function (t) { state.sel.add(t.id); });
          fillResults(screen.querySelector('#hist-results'), view.rendered);
          fillBar(screen);
        }
        else if (what === 'category') categoryMenu(bar, screen);
        else if (what === 'account') accountMenu(bar, screen);
        else if (what === 'event') eventMenu(bar, screen);
        else if (what === 'delete') { state.confirmBulk = true; fillBar(screen); }
        else if (what === 'delete-no') { state.confirmBulk = false; fillBar(screen); }
        else if (what === 'delete-yes') bulk(screen, 'delete');
        return;
      }
      var tick = event.target.closest('[data-ck]');
      if (tick && screen.contains(tick)) {
        event.stopPropagation();
        toggleEntry(screen, tick.getAttribute('data-ck'), event.shiftKey);
        return;
      }
      var more = event.target.closest('[data-rm]');
      if (more && screen.contains(more)) {
        event.stopPropagation();
        entryMenu(more, more.getAttribute('data-rm'), screen);
        return;
      }
      var target = event.target.closest('[data-view],[data-txn]');
      if (!target || !screen.contains(target)) return;
      if (target.hasAttribute('data-view')) {
        state.view = target.getAttribute('data-view');
        renderHistory(screen);
        return;
      }
      var txnId = target.getAttribute('data-txn');
      if (!isWide()) {
        window.dispatchEvent(new CustomEvent('dhadda:entry-details', { detail: { id: txnId } }));
        return;
      }
      state.confirming = false;
      select(screen, state.selected === txnId ? null : txnId);
    });
  }

  function select(screen, id) {
    state.selected = id;
    var prev = screen.querySelector('.hist-row.on');
    if (prev) prev.classList.remove('on');
    if (id) {
      var row = screen.querySelector('.hist-row[data-txn="' + CSS.escape(id) + '"]');
      if (row) row.classList.add('on');
    }
    fillSide(screen);
  }

  document.addEventListener('keydown', function (event) {
    if (event.key !== 'Escape' || !state.sel.size || window.dhaddaMenu.isOpen()) return;
    var screen = document.getElementById('screen');
    var panelOpen = (window.dhaddaPanel && window.dhaddaPanel.isOpen()) ||
      (window.dhaddaDrawer && window.dhaddaDrawer.isOpen && window.dhaddaDrawer.isOpen());
    if (screen && !panelOpen && screen.getAttribute('data-route') === 'history') clearSelection(screen);
  });

  /* The entries the History list shows now (for Export). */
  function currentList() {
    compute();
    return view.list;
  }

  window.dhaddaHistory = {
    state: state, currentList: currentList, periodRange: periodRange, PERIODS: PERIODS, filterLabel: function () {
      return state.query || state.cat !== 'all' || state.mode !== 'all' || state.account !== 'all' || state.period !== 'all';
    },
    isEntriesView: function () { return state.view === 'entries'; }
  };
  window.dhaddaRouter.register('history', renderHistory);
})();
