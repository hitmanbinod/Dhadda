/* Home page — values, labels and layout from design/Main.dc.html.
   All figures come from the real expense_*_v1 keys via DhaddaStats. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
  var PERIODS = [
    { id: 'month', label: 'Month', months: 1 },
    { id: '3months', label: '3 months', months: 3 },
    { id: '6months', label: '6 months', months: 6 },
    { id: 'year', label: 'Year', months: 12 }
  ];
  var state = { period: 'month', account: null, bs: B.todayBs() };

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function num(value) { return Math.round(Math.abs(value || 0)).toLocaleString('en-IN'); }
  function period() { return PERIODS.find(function (p) { return p.id === state.period; }) || PERIODS[0]; }
  function isCurrentMonth() {
    var today = B.todayBs();
    return state.bs.year === today.year && state.bs.month === today.month;
  }
  function range() { return S.bsRange(state.bs.year, state.bs.month, period().months); }
  function txnsIn(data, from, to) {
    return data.txns.filter(function (t) {
      return t.date >= from && t.date < to && (!state.account || t.ledgerId === state.account);
    });
  }
  function loansIn(data) {
    return data.loans.filter(function (l) { return !state.account || l.ledgerId === state.account; });
  }

  function headerHtml(data) {
    var accounts = S.accounts(data);
    var popover = accounts.map(function (acc) {
      var id = acc.id || '';
      var active = acc.id === state.account;
      return '<button type="button" class="acct-row" data-account="' + esc(id) + '">' +
        icon('bank', 16) + '<span>' + esc(acc.name) + '</span>' +
        (active ? '<span class="acct-check">' + icon('check', 16) + '</span>' : '') + '</button>';
    }).join('') + '<button type="button" class="acct-row add" data-act="add-account">' +
      esc('Add account') + '</button>';

    return '<div class="head">' +
      '<h1>' + esc(B.monthName(state.bs.month)) + ' <span>' + state.bs.year + '</span>' +
        '<button type="button" class="sm" data-act="prev-month" aria-label="Previous month">' + icon('chevron-left', 16) + '</button>' +
        '<button type="button" class="sm" data-act="next-month" aria-label="Next month">' + icon('chevron-right', 16) + '</button>' +
      '</h1>' +
      '<div class="ctl">' +
        '<div class="acct-wrap"><button type="button" class="bank-btn" data-act="account-toggle" aria-label="Switch account">' +
          icon('bank', 20) + '</button><div class="acct-pop" hidden>' + popover + '</div></div>' +
        '<div class="seg" id="home-period">' + PERIODS.map(function (p) {
          return '<button type="button" data-period="' + p.id + '"' +
            (p.id === state.period ? ' class="on"' : '') + '>' + p.label + '</button>';
        }).join('') + '</div>' +
        '<button type="button" class="edit-pill" data-act="edit-home">' + icon('grid', 18) + 'Edit home</button>' +
      '</div>' +
    '</div>';
  }

  function summaryHtml(a, from, to, people) {
    var days = Math.max(1, Math.ceil((to - from) / 86400000));
    var negative = a.balance < 0;
    var incomeSub = a.income === 0 ? 'None yet this month' : a.incomeCount + ' entries';
    return '<section class="card kpi span-12">' +
      '<div class="k"><div class="kl">Balance' + (negative ? '<em>· Overspent</em>' : '') + '</div>' +
        '<div class="kv lg n" style="color:' + (negative ? 'var(--spent)' : 'var(--text)') + '">' + money(a.balance) + '</div>' +
        '<div class="ks">Income ' + money(a.income) + ' − Spent ' + money(a.spend) + '</div></div>' +
      '<div class="k"><div class="kl">Spent</div>' +
        '<div class="kv n" style="color:var(--spent)">' + money(a.spend) + '</div>' +
        '<div class="ks">' + a.count + ' entries · avg ' + money(a.spend / days) + ' a day</div></div>' +
      '<div class="k"><div class="kl">Income</div>' +
        '<div class="kv n" style="color:var(--income)">' + money(a.income) + '</div>' +
        '<div class="ks">' + incomeSub + '</div></div>' +
      '<div class="k"><div class="kl">Lent out</div>' +
        '<div class="kv n">' + money(a.toReceive) + '</div>' +
        '<div class="ks">' + people + ' people · to receive</div></div>' +
    '</section>';
  }

  function paceHtml(data, a, from, to) {
    var months = period().months;
    var cap = '';
    var plot;
    if (months === 1) {
      var days = B.daysInBsMonth(state.bs.year, state.bs.month);
      var values = Array(days).fill(0);
      txnsIn(data, from, to).forEach(function (t) {
        if (t.type === 'expense') values[B.adToBs(new Date(t.date)).day - 1] += t.amount || 0;
      });
      var cum = [], running = 0;
      values.forEach(function (v) { running += v; cum.push(running); });
      var todayDay = isCurrentMonth() ? B.todayBs().day : days;
      var projected = a.spend / Math.max(1, todayDay) * days;
      var max = Math.max(1, a.spend, isCurrentMonth() ? projected : 0);
      var pts = cum.map(function (v, i) {
        return [i / (days - 1) * 800, 240 - v / max * 220];
      });
      var line = 'M' + pts.map(function (p) { return p[0].toFixed(1) + ' ' + p[1].toFixed(1); }).join('L');
      var dotX = (todayDay - 1) / (days - 1) * 100;
      var dotY = 240 - cum[todayDay - 1] / max * 220;
      var projection = isCurrentMonth()
        ? '<path class="proj" d="M' + dotX / 100 * 800 + ' ' + dotY + 'L800 ' + (240 - projected / max * 220) + '"/>' : '';
      cap = isCurrentMonth()
        ? 'At this pace ≈ ' + money(projected) + ' by the end of ' + B.monthName(state.bs.month) : '';
      var xlabels = [1, 5, 10, 15, 20, 25, days].map(function (day) {
        return '<span class="xl" style="left:' + ((day - 1) / (days - 1) * 100).toFixed(2) + '%">' + day + '</span>';
      }).join('');
      plot = '<div class="plot">' + gridlines(max) +
        '<svg class="cv" viewBox="0 0 800 240" preserveAspectRatio="none" aria-label="Cumulative spending">' +
          '<defs><linearGradient id="home-area" x1="0" y1="0" x2="0" y2="1">' +
            '<stop offset="0" stop-color="var(--accent)" stop-opacity=".30"/>' +
            '<stop offset="1" stop-color="var(--accent)" stop-opacity="0"/></linearGradient></defs>' +
          '<path d="' + line + 'L800 240L0 240Z" fill="url(#home-area)"/>' +
          '<path d="' + line + '" class="actual"/>' + projection +
        '</svg>' +
        '<i class="tl" style="left:' + dotX.toFixed(2) + '%"></i>' +
        '<i class="pt" style="left:' + dotX.toFixed(2) + '%;top:' + (dotY / 240 * 100).toFixed(2) + '%"></i>' +
        '<div class="tip n" style="left:' + dotX.toFixed(2) + '%;top:' + (dotY / 240 * 100).toFixed(2) + '%">' +
          '<span>Today</span>' + money(cum[todayDay - 1]) + '</div>' + xlabels + '</div>';
    } else {
      var buckets = [];
      for (var i = months - 1; i >= 0; i--) {
        var m = S.shiftBs(state.bs.year, state.bs.month, -i);
        var r = S.bsRange(m.year, m.month, 1);
        var sum = txnsIn(data, r[0], r[1]).reduce(function (total, t) {
          return total + (t.type === 'expense' ? (t.amount || 0) : 0);
        }, 0);
        buckets.push({ label: B.monthName(m.month), value: sum });
      }
      var top = Math.max.apply(null, buckets.map(function (b) { return b.value; }).concat([1]));
      var bars = buckets.map(function (b, index) {
        var slot = 800 / buckets.length;
        var height = b.value / top * 200;
        return '<rect x="' + (index * slot + slot * 0.2).toFixed(1) + '" y="' + (240 - height).toFixed(1) +
          '" width="' + (slot * 0.6).toFixed(1) + '" height="' + height.toFixed(1) + '" rx="4" fill="var(--accent)"/>' +
          '<text x="' + (index * slot + slot / 2).toFixed(1) + '" y="239" text-anchor="middle" class="bar-label">' + esc(b.label) + '</text>';
      }).join('');
      plot = '<div class="plot">' + gridlines(top) +
        '<svg class="cv" viewBox="0 0 800 240" preserveAspectRatio="none" aria-label="Monthly spending">' +
          bars + '</svg></div>';
      cap = period().label;
    }
    return '<section class="card pad span-8"><div class="ch"><div><h2>Spending pace</h2>' +
      (cap ? '<div class="cap">' + esc(cap) + '</div>' : '') + '</div></div>' +
      (a.spend ? plot : '<div class="empty">No spending</div>') + '</section>';
  }

  function gridlines(max) {
    return [0.75, 0.5, 0.25].map(function (fraction) {
      var y = 240 - fraction * 220;
      return '<span class="yl" style="top:' + (y / 240 * 100).toFixed(2) + '%">' + num(max * fraction) + '</span>';
    }).join('');
  }

  function categoryHtml(data, a, from, to) {
    var slices = Object.keys(a.byCat).map(function (id) {
      return { id: id, value: a.byCat[id], cat: S.catOf(data.cats, id) };
    }).sort(function (x, y) { return y.value - x.value; }).slice(0, 6);
    if (!slices.length) {
      return '<section class="card pad span-4"><div class="ch"><h2>By category</h2></div><div class="empty">No expenses this month</div></section>';
    }
    var total = slices.reduce(function (sum, item) { return sum + item.value; }, 0);
    var split = slices.map(function (item) {
      return '<i style="flex:' + item.value + ';background:' + S.colorOf(item.cat) + '"></i>';
    }).join('');
    var rows = slices.map(function (item) {
      return '<div class="row cat-row"><span class="tile" style="--c:' + S.colorOf(item.cat) + '">' +
        icon(S.iconOf(item.cat), 18) + '</span><div class="t"><b>' + esc(item.cat.name) + '</b></div>' +
        '<span class="p n">' + Math.round(item.value / total * 100) + '%</span>' +
        '<span class="v n">' + money(item.value) + '</span></div>';
    }).join('');
    return '<section class="card pad span-4"><div class="ch"><h2>By category</h2></div>' +
      '<div class="split">' + split + '</div><div class="cat-list">' + rows + '</div></section>';
  }

  function recentHtml(data, from, to) {
    var recent = txnsIn(data, from, to).slice().sort(function (x, y) { return y.date - x.date; }).slice(0, 5);
    var rows = recent.length ? recent.map(function (t) {
      var cat = S.catOf(data.cats, t.categoryId);
      return '<div class="row" data-act="entry" data-txn="' + esc(t.id) + '">' +
        '<span class="tile" style="--c:' + S.colorOf(cat) + '">' + icon(S.iconOf(cat), 18) + '</span>' +
        '<div class="t"><b>' + esc(t.note || cat.name) + '</b><small>' +
          esc(S.formatBsDay(t.date) + ' · ' + (S.MODE_LABEL[t.mode] || 'Cash')) + '</small></div>' +
        '<span class="v n">' + (t.type === 'income' ? money(t.amount, { sign: true }) : money(-t.amount)) + '</span></div>';
    }).join('') : '<div class="empty">No entries yet.</div>';
    return '<section class="card pad span-5"><div class="ch"><h2>Recent</h2>' +
      '<button type="button" class="link" data-act="see-all">See all</button></div>' + rows + '</section>';
  }

  function paymentHtml(a) {
    var modes = ['bank', 'cash', 'card', 'ewallet'];
    var total = modes.reduce(function (sum, mode) { return sum + (a.byMode[mode] || 0); }, 0);
    if (!total) return '<section class="card pad span-3"><div class="ch"><h2>Payment</h2></div><div class="empty">No spending</div></section>';
    var rows = modes.map(function (mode) {
      var value = a.byMode[mode] || 0;
      return '<div class="mode"><div class="mh"><span>' + S.MODE_LABEL[mode] + '</span>' +
        '<b class="n">' + money(value) + '</b></div><div class="tr"><div style="width:' +
        (value / total * 100).toFixed(1) + '%"></div></div></div>';
    }).join('');
    return '<section class="card pad span-3"><div class="ch"><h2>Payment</h2></div>' + rows + '</section>';
  }

  function lentHtml(data) {
    var loans = loansIn(data).filter(function (l) {
      return (l.kind || 'lent') === 'lent' && S.loanPending(l) > 0;
    });
    if (!loans.length) {
      return '<section class="card pad span-4"><div class="ch"><h2>Lent out</h2></div><div class="empty">No loans here yet.</div></section>';
    }
    var people = loans.map(function (l) {
      var reminder = l.remindAt
        ? 'Reminder ' + S.formatBsDay(l.remindAt) + ' · ' +
          new Date(l.remindAt).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' })
        : 'No reminder';
      return '<div class="person"><div class="pa">' + esc((l.person || '?').slice(0, 2).toUpperCase()) + '</div>' +
        '<div class="pn"><b>' + esc(l.person) + '</b><small>' + esc(reminder) + '</small></div></div>' +
        '<div class="owe"><div><div class="kl">To receive</div><div class="kv n">' + money(S.loanPending(l)) + '</div></div>' +
        '<button type="button" class="btn ghost settle" data-act="settle" data-loan="' + esc(l.id) + '">Settle</button></div>';
    }).join('<div class="person-sep"></div>');
    return '<section class="card pad span-4"><div class="ch"><h2>Lent out</h2>' +
      '<button type="button" class="link" data-act="open-lent">Open</button></div>' + people + '</section>';
  }

  function skeletonHtml() {
    return '<section class="card kpi span-12"><div class="k"><div class="skeleton" style="height:56px"></div></div></section>' +
      '<section class="card pad span-8"><div class="skeleton" style="height:200px"></div></section>' +
      '<section class="card pad span-4"><div class="skeleton" style="height:200px"></div></section>';
  }

  function bind(screen) {
    if (screen.__homeBound) return;
    screen.__homeBound = true;
    screen.addEventListener('click', function (event) {
      var target = event.target.closest('[data-act],[data-account],[data-period]');
      if (!target || !screen.contains(target)) return;
      if (target.hasAttribute('data-period')) {
        state.period = target.getAttribute('data-period');
        renderHome(screen);
        return;
      }
      if (target.hasAttribute('data-account')) {
        state.account = target.getAttribute('data-account') || null;
        renderHome(screen);
        return;
      }
      var action = target.getAttribute('data-act');
      if (action === 'prev-month' || action === 'next-month') {
        var moved = S.shiftBs(state.bs.year, state.bs.month, action === 'prev-month' ? -1 : 1);
        state.bs = moved;
        renderHome(screen);
      } else if (action === 'account-toggle') {
        var pop = screen.querySelector('.acct-pop');
        if (pop) pop.hidden = !pop.hidden;
      } else if (action === 'add-account' || action === 'edit-home') {
        screen.querySelector('.acct-pop').hidden = true;
        window.dispatchEvent(new CustomEvent(action === 'add-account' ? 'dhadda:add-account' : 'dhadda:edit-home'));
      } else if (action === 'see-all') {
        window.dhaddaRouter.navigate('history');
      } else if (action === 'open-lent') {
        window.dhaddaRouter.navigate('lent');
      } else if (action === 'entry') {
        window.dispatchEvent(new CustomEvent('dhadda:entry-details', { detail: { id: target.getAttribute('data-txn') } }));
      } else if (action === 'settle') {
        window.dispatchEvent(new CustomEvent('dhadda:settle-loan', { detail: { id: target.getAttribute('data-loan') } }));
      }
    });
  }

  function renderHome(screen) {
    bind(screen);
    var data = S.load();
    if (!data.loaded) {
      screen.innerHTML = '<div class="home-page">' + skeletonHtml() + '</div>';
      return;
    }
    var bounds = range();
    var a = S.analytics(data, bounds[0], bounds[1], state.account);
    var people = loansIn(data).filter(function (l) {
      return (l.kind || 'lent') === 'lent' && S.loanPending(l) > 0;
    }).length;
    screen.innerHTML = '<div class="home-page">' + headerHtml(data) +
      '<div class="g">' +
        summaryHtml(a, bounds[0], bounds[1], people) +
        paceHtml(data, a, bounds[0], bounds[1]) +
        categoryHtml(data, a, bounds[0], bounds[1]) +
        recentHtml(data, bounds[0], bounds[1]) +
        paymentHtml(a) + lentHtml(data) +
      '</div></div>';
  }

  window.dhaddaHome = { render: renderHome, state: state };
  window.dhaddaRouter.register('home', renderHome);
})();
