/* History — Entries / Categories / Events, following the phone screen in
   design/UI_TABS_GUIDE.md. Reads only real expense_*_v1 data. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
  var VIEWS = [{ id: 'entries', label: 'Entries' }, { id: 'categories', label: 'Categories' }, { id: 'events', label: 'Events' }];
  var state = { view: 'entries', query: '', cat: 'all' };

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function projects() {
    try {
      var rows = JSON.parse(localStorage.getItem(S.KEYS.projects) || '[]');
      return Array.isArray(rows) ? rows : [];
    } catch (err) { return []; }
  }
  function dayKey(ms) {
    var bs = B.adToBs(new Date(ms));
    return bs.year + '-' + bs.month + '-' + bs.day;
  }
  function dayLabel(ms) {
    var bs = B.adToBs(new Date(ms));
    return B.weekdayShort(new Date(ms)) + ' ' + bs.day + ' ' + B.monthName(bs.month) + ' ' + bs.year;
  }
  /* Event span, like the phone card: "4 \u2013 6 Mangsir",
     "27 Kartik \u2013 3 Mangsir", or one day "4 Mangsir". */
  function spanLabel(rows) {
    if (!rows.length) return '';
    var times = rows.map(function (t) { return t.date; });
    var from = B.adToBs(new Date(Math.min.apply(null, times)));
    var to = B.adToBs(new Date(Math.max.apply(null, times)));
    if (from.year === to.year && from.month === to.month) {
      if (from.day === to.day) return from.day + ' ' + B.monthName(to.month);
      return from.day + ' \u2013 ' + to.day + ' ' + B.monthName(to.month);
    }
    return from.day + ' ' + B.monthName(from.month) + ' \u2013 ' + to.day + ' ' + B.monthName(to.month);
  }
  function filtered(data) {
    var query = state.query.trim().toLowerCase();
    return data.txns.slice().sort(function (a, b) { return b.date - a.date; }).filter(function (t) {
      if (state.cat !== 'all' && (t.categoryId || 'other') !== state.cat) return false;
      if (!query) return true;
      var cat = S.catOf(data.cats, t.categoryId);
      return [t.note, cat.name, t.mode, t.type].some(function (value) {
        return String(value || '').toLowerCase().indexOf(query) >= 0;
      });
    });
  }

  function chipsHtml(data) {
    var cats = [{ id: 'all', name: 'All' }].concat(data.cats.map(function (cat) {
      return { id: cat.id, name: cat.name };
    }));
    return cats.map(function (cat) {
      return '<button type="button" class="chip' + (cat.id === state.cat ? ' on' : '') + '" data-cat="' + esc(cat.id) + '">' +
        esc(cat.name) + '</button>';
    }).join('');
  }

  function rowHtml(t, data) {
    var cat = S.catOf(data.cats, t.categoryId);
    return '<div class="row" data-txn="' + esc(t.id) + '">' +
      '<span class="tile" style="--c:' + S.colorOf(cat) + '">' + icon(S.iconOf(cat), 18) + '</span>' +
      '<div class="t"><b>' + esc(t.note || cat.name) + '</b><small>' +
        esc(cat.name + ' · ' + (S.MODE_LABEL[t.mode] || 'Cash')) + '</small></div>' +
      '<span class="v n">' + (t.type === 'income' ? money(t.amount, { sign: true }) : money(-t.amount)) + '</span></div>';
  }

  function entriesHtml(data) {
    var txns = filtered(data);
    if (!txns.length) {
      return '<div class="empty">' + (state.query || state.cat !== 'all' ? 'No entries found.' : 'No entries yet.') + '</div>';
    }
    var groups = [], byKey = {};
    txns.forEach(function (t) {
      var key = dayKey(t.date);
      if (!byKey[key]) {
        byKey[key] = { date: t.date, rows: [], net: 0 };
        groups.push(byKey[key]);
      }
      byKey[key].rows.push(t);
      byKey[key].net += (t.type === 'income' ? (t.amount || 0) : -(t.amount || 0));
    });
    return groups.map(function (group) {
      return '<div class="day-head"><span>' + esc(dayLabel(group.date)) + '</span>' +
        '<span class="n net">' + money(group.net, { sign: true }) + '</span></div>' +
        group.rows.map(function (t) { return rowHtml(t, data); }).join('');
    }).join('');
  }

  function categoriesHtml(data) {
    if (!data.cats.length) return '<div class="empty">No categories yet.</div>';
    var spends = {};
    data.txns.forEach(function (t) {
      if (t.type === 'expense') spends[t.categoryId || 'other'] = (spends[t.categoryId || 'other'] || 0) + (t.amount || 0);
    });
    return data.cats.map(function (cat) {
      var spent = spends[cat.id] || 0;
      return '<div class="row"><span class="tile" style="--c:' + S.colorOf(cat) + '">' + icon(S.iconOf(cat), 18) + '</span>' +
        '<div class="t"><b>' + esc(cat.name) + '</b><small>' +
        (cat.budget > 0 ? money(spent) + ' / ' + money(cat.budget) : 'No budget') + '</small></div>' +
        '<span class="v n">' + money(spent) + '</span></div>';
    }).join('');
  }

  function eventsHtml(data) {
    var events = projects();
    if (!events.length) return '<div class="empty">No events yet.</div>';
    return events.map(function (project) {
      var rows = data.txns.filter(function (t) { return t.projectId === project.id; });
      function total(type) {
        return rows.filter(function (t) { return t.type === type; }).reduce(function (sum, t) { return sum + (t.amount || 0); }, 0);
      }
      var spent = total('expense');
      var earned = total('income');
      // The money column shows what the event cost; an income-only event
      // shows what it brought in instead of a bare zero.
      var amount = spent === 0 && earned > 0 ? money(earned, { sign: true }) : money(-spent);
      var count = rows.length === 1 ? '1 entry' : rows.length + ' entries';
      var span = spanLabel(rows);
      return '<div class="row"><span class="tile" style="--c:' + S.colorOf(project) + '">' + icon('grid', 18) + '</span>' +
        '<div class="t"><b>' + esc(project.name) + '</b><small>' + esc(span ? span + ' · ' + count : count) + '</small></div>' +
        '<span class="v n">' + amount + '</span></div>';
    }).join('');
  }

  function resultsHtml(data) {
    if (state.view === 'categories') return categoriesHtml(data);
    if (state.view === 'events') return eventsHtml(data);
    return entriesHtml(data);
  }

  function renderHistory(screen) {
    bind(screen);
    var data = S.load();
    screen.innerHTML = '<div class="page">' +
      '<div class="head"><h1>History</h1></div>' +
      '<div class="seg page-tabs">' + VIEWS.map(function (view) {
        return '<button type="button" data-view="' + view.id + '"' +
          (view.id === state.view ? ' class="on"' : '') + '>' + view.label + '</button>';
      }).join('') + '</div>' +
      '<div class="page-tools">' +
        '<input class="page-search" id="hist-q" placeholder="Search" value="' + esc(state.query) + '">' +
        '<div class="page-chips">' + chipsHtml(data) + '</div>' +
      '</div>' +
      '<div class="g"><section class="card span-12" id="hist-results">' + resultsHtml(data) + '</section></div>' +
      '</div>';
  }

  function bind(screen) {
    if (screen.__historyBound) return;
    screen.__historyBound = true;
    screen.addEventListener('input', function (event) {
      if (event.target.id !== 'hist-q') return;
      state.query = event.target.value;
      var results = screen.querySelector('#hist-results');
      if (results) results.innerHTML = resultsHtml(S.load());
    });
    screen.addEventListener('click', function (event) {
      var target = event.target.closest('[data-view],[data-cat],[data-txn]');
      if (!target || !screen.contains(target)) return;
      if (target.hasAttribute('data-view')) {
        state.view = target.getAttribute('data-view');
      } else if (target.hasAttribute('data-cat')) {
        state.cat = target.getAttribute('data-cat');
      } else if (target.hasAttribute('data-txn')) {
        window.dispatchEvent(new CustomEvent('dhadda:entry-details', { detail: { id: target.getAttribute('data-txn') } }));
        return;
      }
      renderHistory(screen);
    });
  }

  window.dhaddaRouter.register('history', renderHistory);
})();
