/* History - Entries / Categories / Events, following the phone screen in
   design/UI_TABS_GUIDE.md. On a wide screen the entry list sits beside a
   sticky panel: totals for the current filter, or the clicked entry's
   details. A long list is drawn 200 rows at a time as you scroll. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var CHUNK = 200;
  var VIEWS = [{ id: 'entries', label: 'Entries' }, { id: 'categories', label: 'Categories' }, { id: 'events', label: 'Events' }];
  var PERIODS = [
    { id: 'all', label: 'All time' }, { id: 'month', label: 'This month' },
    { id: 'last', label: 'Last month' }, { id: '3months', label: 'Last 3 months' },
    { id: 'year', label: 'This year' }
  ];
  var MODES = [['all', 'All payments'], ['cash', 'Cash'], ['bank', 'Bank'], ['card', 'Card'], ['ewallet', 'E-wallet']];
  var state = {
    view: 'entries', query: '', cat: 'all', mode: 'all', account: 'all', period: 'all',
    selected: null, confirming: false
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

  function periodRange() {
    var today = Cal.todayCursor();
    if (state.period === 'month') return Cal.bounds(today.year, today.month, 1);
    if (state.period === 'last') {
      var prev = Cal.shift(today.year, today.month, -1);
      return Cal.bounds(prev.year, prev.month, 1);
    }
    if (state.period === '3months') return Cal.bounds(today.year, today.month, 3);
    if (state.period === 'year') {
      return [Cal.monthStart(today.year, 1), Cal.monthStart(today.year + 1, 1)];
    }
    return null;
  }

  function compute() {
    var d = S.derived();
    var key = [d.version, Cal.system(), state.query, state.cat, state.mode, state.account, state.period].join('|');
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
    view.list = list;
    view.totals = { count: list.length, spent: spent, income: income, biggest: biggest };
  }

  /* ---------- rows ---------- */

  function dayLabel(ms) { return Cal.longDate(ms); }

  function rowHtml(t) {
    var cat = S.catOf(t.categoryId);
    var title = t.note || cat.name;
    return '<div class="row hist-row' + (state.selected === t.id ? ' on' : '') + '" data-txn="' + esc(t.id) + '">' +
      '<span class="c-date">' + esc(Cal.shortDate(t.date)) + '</span>' +
      glyphTile('categories', cat.id, cat) +
      '<div class="t"><b>' + esc(title) + '</b>' + (t.note ? '<small>' + esc(cat.name) + '</small>' : '') + '</div>' +
      '<span class="c-pay">' + esc(S.MODE_LABEL[t.mode] || 'Cash') + '</span>' +
      '<span class="v n">' + amountText(t) + '</span></div>';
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
            '<button type="button" class="btn del" data-side="delete">' + icon('trash', 18) + 'Delete</button></div>');
  }

  function fillSide(screen) {
    var side = screen.querySelector('#hist-side');
    if (!side) return;
    var t = state.selected && S.derived().sorted.filter(function (x) { return x.id === state.selected; })[0];
    if (state.selected && !t) { state.selected = null; state.confirming = false; }
    side.innerHTML = t ? detailsPanelHtml(t) : totalsHtml();
  }

  /* ---------- other views ---------- */

  function categoriesHtml() {
    var data = S.load();
    if (!data.cats.length) return '<div class="empty-state"><h2>No categories yet</h2><p>Categories you create on the phone show up here.</p></div>';
    var spends = {};
    data.txns.forEach(function (t) {
      if (t.type === 'expense') spends[t.categoryId || 'other'] = (spends[t.categoryId || 'other'] || 0) + (t.amount || 0);
    });
    return data.cats.map(function (cat) {
      var spent = spends[cat.id] || 0;
      var kind = cat.type === 'income' ? 'Income' : 'Expense';
      return '<div class="row">' + glyphTile('categories', cat.id, cat) +
        '<div class="t"><b>' + esc(cat.name) + '</b><small>' + kind +
        (cat.budget > 0 ? ' · ' + money(spent) + ' / ' + money(cat.budget) : '') + '</small></div>' +
        '<span class="v n">' + (cat.type === 'income' ? '' : money(spent)) + '</span></div>';
    }).join('');
  }

  /* Event span, like the phone card: "4 - 6 Mangsir" or "4 Mangsir". */
  function spanLabel(rows) {
    if (!rows.length) return '';
    var min = Infinity, max = -Infinity;
    rows.forEach(function (t) { if (t.date < min) min = t.date; if (t.date > max) max = t.date; });
    var from = Cal.parts(min), to = Cal.parts(max);
    if (from.year === to.year && from.month === to.month) {
      if (from.day === to.day) return from.day + ' ' + Cal.monthShort(to.month);
      return from.day + ' – ' + to.day + ' ' + Cal.monthShort(to.month);
    }
    return from.day + ' ' + Cal.monthShort(from.month) + ' – ' + to.day + ' ' + Cal.monthShort(to.month);
  }

  function eventsHtml() {
    var data = S.load();
    if (!data.projects.length) return '<div class="empty-state"><h2>No events yet</h2><p>Events you create on the phone show up here.</p></div>';
    var byEvent = {};
    data.txns.forEach(function (t) { if (t.projectId) (byEvent[t.projectId] = byEvent[t.projectId] || []).push(t); });
    return data.projects.map(function (project) {
      var rows = byEvent[project.id] || [];
      var spent = 0, earned = 0;
      rows.forEach(function (t) { if (t.type === 'income') earned += t.amount || 0; else spent += t.amount || 0; });
      var amount = spent === 0 && earned > 0 ? money(earned, { sign: true }) : money(-spent);
      var count = rows.length === 1 ? '1 entry' : rows.length + ' entries';
      var span = spanLabel(rows);
      return '<div class="row">' + glyphTile('events', project.id, project) +
        '<div class="t"><b>' + esc(project.name) + '</b><small>' + esc(span ? span + ' · ' + count : count) + '</small></div>' +
        '<span class="v n">' + amount + '</span></div>';
    }).join('');
  }

  /* ---------- shell ---------- */

  function selectHtml(id, label, options, value, allValue) {
    return '<label class="sel' + (value !== allValue ? ' on' : '') + '">' +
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
    return '<div class="hist-tools"><input class="page-search" id="hist-q" type="search" placeholder="Search" autocomplete="off" value="' + esc(state.query) + '">' +
      '<div class="filters">' +
        selectHtml('f-cat', 'Category', catOptions, state.cat, 'all') +
        selectHtml('f-mode', 'Payment', modeOptions, state.mode, 'all') +
        selectHtml('f-acct', 'Account', acctOptions, state.account, 'all') +
        selectHtml('f-period', 'Period', periodOptions, state.period, 'all') +
      '</div></div>';
  }

  function shellHtml() {
    var tabs = '<div class="seg page-tabs">' + VIEWS.map(function (v) {
      return '<button type="button" data-view="' + v.id + '"' + (v.id === state.view ? ' class="on"' : '') + '>' + v.label + '</button>';
    }).join('') + '</div>';
    var body;
    if (state.view === 'entries') {
      body = '<div class="hist-grid"><div class="hist-main">' + toolsHtml() +
        '<section class="card" id="hist-results"></section></div>' +
        '<aside class="hist-side"><section class="card pad" id="hist-side"></section></aside></div>';
    } else {
      body = '<div class="g"><section class="card span-12" id="hist-results">' +
        (state.view === 'categories' ? categoriesHtml() : eventsHtml()) + '</section></div>';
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
    if (screen.__histBuilt !== state.view || !screen.querySelector('.page')) {
      screen.innerHTML = shellHtml();
      screen.__histBuilt = state.view;
      view.key = '';
      view.rendered = 0;
    }
    if (state.view !== 'entries') {
      var results = screen.querySelector('#hist-results');
      if (results) results.innerHTML = state.view === 'categories' ? categoriesHtml() : eventsHtml();
      return;
    }
    // Data refresh: keep the typed query and the number of rows already loaded.
    var keep = view.rendered;
    compute();
    fillResults(screen.querySelector('#hist-results'), keep);
    fillSide(screen);
  }

  function refilter(screen) {
    view.key = '';
    compute();
    fillResults(screen.querySelector('#hist-results'), 0);
    fillSide(screen);
    // the toolbar highlights an active filter
    Array.prototype.forEach.call(screen.querySelectorAll('.sel'), function (label) {
      var sel = label.querySelector('select');
      label.classList.toggle('on', sel.value !== 'all');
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
      var map = { 'f-cat': 'cat', 'f-mode': 'mode', 'f-acct': 'account', 'f-period': 'period' };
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
        else if (act === 'delete') { state.confirming = true; fillSide(screen); }
        else if (act === 'delete-no') { state.confirming = false; fillSide(screen); }
        else if (act === 'delete-yes') {
          var id = state.selected;
          state.selected = null; state.confirming = false;
          window.dhaddaDrawer.deleteEntry(id);
        }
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

  window.dhaddaHistory = { state: state };
  window.dhaddaRouter.register('history', renderHistory);
})();
