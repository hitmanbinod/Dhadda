/* Home page — values, labels and layout from design/Main.dc.html.
   All figures come from the real expense_*_v1 keys via DhaddaStats. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var L = window.dhaddaHomeLayout;
  var PERIODS = [
    { id: 'month', label: 'Month', months: 1 },
    { id: '3months', label: '3 months', months: 3 },
    { id: '6months', label: '6 months', months: 6 },
    { id: 'year', label: 'Year', months: 12 }
  ];
  // The calendar (AD/BS) is shared by every page (js/calendar.js); cursor is
  // a {year, month, day} in the active calendar.
  var state = {
    period: 'month', account: null, calSystem: null, cursor: Cal.todayCursor(),
    monthPopOpen: false, editMode: false, draft: null, drag: null,
    slice: null, draftChart: null
  };

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function num(value) { return Math.round(Math.abs(value || 0)).toLocaleString('en-IN'); }
  function period() { return PERIODS.find(function (p) { return p.id === state.period; }) || PERIODS[0]; }

  function useBs() { return Cal.isBs(); }
  function todayCursor() { return Cal.todayCursor(); }
  function monthName(month) { return Cal.monthName(month); }
  function daysInMonth(year, month) { return Cal.daysInMonth(year, month); }
  function firstYear() { return Cal.firstYear(); }
  function lastYear() { return Cal.lastYear(); }
  function shiftMonth(year, month, delta) { return Cal.shift(year, month, delta); }
  function bounds(year, month, months) { return Cal.bounds(year, month, months); }
  function dayOfAd(ms) { return Cal.parts(ms).day; }
  function shortDate(ms) { return Cal.shortDate(ms); }
  /* Follow the shared calendar: a switch (here or from the phone) moves the
     cursor to today in the new calendar. */
  function syncCalendar() {
    if (state.calSystem === Cal.system()) return;
    state.cursor = todayCursor();
    state.calSystem = Cal.system();
  }
  function isCurrentMonth() {
    var today = todayCursor();
    return state.cursor.year === today.year && state.cursor.month === today.month;
  }
  function range() { return bounds(state.cursor.year, state.cursor.month, period().months); }
  function txnsIn(data, from, to) { return S.txnsIn(from, to, state.account); }
  function loansIn(data) {
    return data.loans.filter(function (l) { return !state.account || l.ledgerId === state.account; });
  }

  function datePickerHtml() {
    var years = '';
    for (var year = firstYear(); year <= lastYear(); year++) {
      years += '<option value="' + year + '"' +
        (year === state.cursor.year ? ' selected' : '') + '>' + year + '</option>';
    }
    var months = '';
    for (var month = 1; month <= 12; month++) {
      months += '<option value="' + month + '"' +
        (month === state.cursor.month ? ' selected' : '') + '>' + monthName(month) + '</option>';
    }
    var days = '';
    for (var day = 1; day <= daysInMonth(state.cursor.year, state.cursor.month); day++) {
      days += '<option value="' + day + '"' +
        (day === state.cursor.day ? ' selected' : '') + '>' + day + '</option>';
    }
    return '<div class="month-pop"' + (state.monthPopOpen ? '' : ' hidden') + '>' +
      '<div class="cal-toggle" role="group" aria-label="Calendar system">' +
        '<button type="button" class="chip' + (useBs() ? '' : ' on') + '" data-act="cal-ad">AD</button>' +
        '<button type="button" class="chip' + (useBs() ? ' on' : '') + '" data-act="cal-bs">BS</button>' +
      '</div>' +
      '<select id="pick-year" aria-label="Year">' + years + '</select>' +
      '<select id="pick-month" aria-label="Month">' + months + '</select>' +
      '<select id="pick-day" aria-label="Day">' + days + '</select>' +
      '<button type="button" class="chip on" data-act="month-apply">Go</button>' +
      '<button type="button" class="chip" data-act="month-today">Today</button></div>';
  }

  function refreshDaySelect(screen) {
    var year = Number(screen.querySelector('#pick-year').value);
    var month = Number(screen.querySelector('#pick-month').value);
    var daySelect = screen.querySelector('#pick-day');
    var count = daysInMonth(year, month);
    if (daySelect.options.length === count) return;
    var options = '';
    for (var day = 1; day <= count; day++) options += '<option value="' + day + '">' + day + '</option>';
    daySelect.innerHTML = options;
    if (Number(daySelect.value) > count) daySelect.value = String(count);
  }

  /* The phone's icon for an account (or the "all accounts" glyph). */
  function acctIcon(id, size) {
    return id ? glyphHtml('accounts', id, size) : icon('bank', size);
  }

  function headerHtml(data) {
    if (state.editMode) {
      return '<div class="head edit-head"><div><h1>Edit home</h1>' +
        '<div class="sub">Drag cards to rearrange. Resize them, or hide what you don’t need.</div></div>' +
        '<div class="ctl"><button type="button" class="btn reset" data-act="layout-reset">Reset</button>' +
        '<button type="button" class="btn p" data-act="layout-done">Done</button></div></div>';
    }
    var accounts = S.accounts();
    var popover = accounts.map(function (acc) {
      var id = acc.id || '';
      var active = acc.id === state.account;
      // Selected account is shown by accent + weight, matching Android's
      // picker — no check mark.
      return '<button type="button" class="acct-row' + (active ? ' on' : '') +
        '" data-account="' + esc(id) + '">' +
        acctIcon(acc.id, 18) + '<span>' + esc(acc.name) + '</span></button>';
    }).join('') +
      (state.account ? '<button type="button" class="acct-row add" data-act="edit-account">Edit account</button>' : '') +
      '<button type="button" class="acct-row add" data-act="add-account">' +
      esc('Add account') + '</button>';

    return '<div class="head">' +
      '<h1><button type="button" class="month-title" data-act="month-pick" aria-label="Choose date">' +
          esc(monthName(state.cursor.month)) + ' <span>' + state.cursor.year + '</span></button>' +
        '<button type="button" class="sm" data-act="prev-month" aria-label="Previous month">' + icon('chevron-left', 16) + '</button>' +
        '<button type="button" class="sm" data-act="next-month" aria-label="Next month">' + icon('chevron-right', 16) + '</button>' +
        datePickerHtml() +
      '</h1>' +
      '<div class="ctl">' +
        '<div class="acct-wrap"><button type="button" class="bank-btn" data-act="account-toggle" aria-label="Switch account">' +
          acctIcon(state.account, 20) + '</button><div class="acct-pop" hidden>' + popover + '</div></div>' +
        '<div class="seg" id="home-period">' + PERIODS.map(function (p) {
          return '<button type="button" data-period="' + p.id + '"' +
            (p.id === state.period ? ' class="on"' : '') + '>' + p.label + '</button>';
        }).join('') + '</div>' +
        '<button type="button" class="edit-pill" data-act="edit-home">' + icon('edit', 18) + 'Edit home</button>' +
      '</div>' +
    '</div>';
  }

  /* The phone's Home line (lib/widgets/spend_comparison.dart): month-to-date
     spending against the same days last month, in the calendar's months (AD or
     BS), shown only while the current month is on screen. Null hides it. */
  function spendComparison() {
    var now = new Date();
    var today = todayCursor();
    var before = shiftMonth(today.year, today.month, -1);
    var start = bounds(today.year, today.month, 1)[0];
    var end = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1).getTime();
    var day = Math.min(today.day, daysInMonth(before.year, before.month));
    var prevStart = bounds(before.year, before.month, 1)[0];
    var first = new Date(prevStart);
    var prevEnd = new Date(first.getFullYear(), first.getMonth(), first.getDate() + day).getTime();
    var current = 0, previous = 0;
    S.txnsIn(prevStart, end, state.account).forEach(function (t) {
      if (t.type !== 'expense') return;
      if (t.date >= start && t.date < end) current += t.amount;
      else if (t.date >= prevStart && t.date < prevEnd) previous += t.amount;
    });
    if (previous <= 0) return current <= 0 ? null : { baseline: false };
    var delta = current - previous;
    var direction = Math.abs(delta) < 0.005 ? 0 : (delta < 0 ? -1 : 1);
    var pct = Math.round(Math.abs(delta) / previous * 100);
    return { baseline: true, direction: direction, percent: direction === 0 ? 0 : (pct === 0 ? 1 : pct) };
  }

  function comparisonHtml(c) {
    if (!c.baseline) {
      return '<div class="ks cmp">' + icon('info', 14) + '<span>No spending this time last month</span></div>';
    }
    if (c.direction === 0) {
      return '<div class="ks cmp">' + icon('arrowDown', 14) + '<span>same as this time last month</span></div>';
    }
    var lower = c.direction < 0;
    return '<div class="ks cmp ' + (lower ? 'lower' : 'higher') + '">' + icon(lower ? 'arrowDown' : 'arrowUp', 14) +
      '<span><b>' + c.percent + '%</b> ' + (lower ? 'less' : 'more') + ' than this time last month</span></div>';
  }

  function summaryHtml(a, from, to, people) {
    var days = Math.max(1, Math.ceil((to - from) / 86400000));
    var incomeSub = a.income === 0 ? 'None yet this month' : a.incomeCount + ' entries';
    // As on the phone: no minus sign; the colour carries it (and the label says it).
    var balanceColor = a.balance < 0 ? 'var(--spent)' : a.balance > 0 ? 'var(--income)' : 'var(--text)';
    var comparison = period().months === 1 && isCurrentMonth() ? spendComparison() : null;
    return '' +
      '<div class="k"><div class="kl">Balance</div>' +
        '<div class="kv lg n" style="color:' + balanceColor + '" aria-label="Balance ' + (a.balance < 0 ? 'minus ' : '') +
          money(Math.abs(a.balance)) + '">' + money(Math.abs(a.balance)) + '</div>' +
        (comparison ? comparisonHtml(comparison)
          : '<div class="ks">Income ' + money(a.income) + ' − Spent ' + money(a.spend) + '</div>') + '</div>' +
      '<div class="k"><div class="kl">Spent</div>' +
        '<div class="kv n" style="color:var(--spent)">' + money(a.spend) + '</div>' +
        '<div class="ks">' + a.count + ' entries · avg ' + money(a.spend / days) + ' a day</div></div>' +
      '<div class="k"><div class="kl">Income</div>' +
        '<div class="kv n" style="color:var(--income)">' + money(a.income) + '</div>' +
        '<div class="ks">' + incomeSub + '</div></div>' +
      '<div class="k"><div class="kl">Lent out</div>' +
        '<div class="kv n">' + money(a.toReceive) + '</div>' +
        '<div class="ks">' + people + (people === 1 ? ' person' : ' people') + ' · to receive</div></div>';
  }

  function paceHtml(data, a, from, to) {
    var months = period().months;
    var cap = '';
    var plot;
    if (months === 1) {
      var days = daysInMonth(state.cursor.year, state.cursor.month);
      var values = Array(days).fill(0);
      a.rows.forEach(function (t) {
        if (t.type === 'expense') values[dayOfAd(t.date) - 1] += t.amount || 0;
      });
      var cum = [], running = 0;
      values.forEach(function (v) { running += v; cum.push(running); });
      var todayDay = isCurrentMonth() ? todayCursor().day : days;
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
        ? 'At this pace ≈ ' + money(projected) + ' by the end of ' + monthName(state.cursor.month) : '';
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
        var m = shiftMonth(state.cursor.year, state.cursor.month, -i);
        var r = bounds(m.year, m.month, 1);
        var sum = S.analytics(r[0], r[1], state.account).spend;
        buckets.push({ label: monthName(m.month), value: sum });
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
    return '<div class="ch"><div><h2>Spending pace</h2>' +
      (cap ? '<div class="cap">' + esc(cap) + '</div>' : '') + '</div></div>' +
      (a.spend ? plot : '<div class="empty">No spending</div>');
  }

  function gridlines(max) {
    return [0.75, 0.5, 0.25].map(function (fraction) {
      var y = 240 - fraction * 220;
      return '<span class="yl" style="top:' + (y / 240 * 100).toFixed(2) + '%">' + num(max * fraction) + '</span>';
    }).join('');
  }

  /* 'ring' or 'bar', as chosen on the phone or here. */
  function chartChoice() {
    return S.load().meta.homeChart === 'bar' ? 'bar' : 'ring';
  }

  /* Saved on leaving edit mode, so Cancel drops it like a size change. */
  function saveChart() {
    var value = state.draftChart;
    state.draftChart = null;
    if (!value || value === chartChoice()) return;
    S.load().meta.homeChart = value;
    var sync = window.DhaddaSync;
    if (sync && sync.isPaired() && typeof sync.setLocalMany === 'function') {
      sync.setLocalMany([{ t: 'settings', id: 'homeChart', data: { value: value } }]);
    }
  }

  var ringModel = null; // {parts, total, range} of the card on screen

  /* The six biggest and one grey "Others", as the phone's card. */
  function ringHtml(slices, total) {
    var parts = slices.slice(0, 6).map(function (item) {
      return { id: item.id, value: item.value, name: item.cat.name,
        color: S.colorOf('categories', item.id, item.cat) };
    });
    var others = slices.slice(6).reduce(function (sum, item) { return sum + item.value; }, 0);
    if (others > 0) parts.push({ id: '__others__', value: others, name: 'Others', color: 'var(--text-2)' });
    if (!parts.some(function (p) { return p.id === state.slice; })) state.slice = null;
    var t = Cal.todayCursor();
    var current = state.cursor.year === t.year && state.cursor.month === t.month;
    ringModel = { parts: parts, total: total,
      range: current ? 'This month' : Cal.monthShort(state.cursor.month) + ' ' + state.cursor.year };
    return window.DhaddaRing.arc(ringModel, state.slice);
  }

  /* Fades the other slices and swaps the centre without redrawing the page. */
  function pickSlice(screen, id) {
    state.slice = state.slice === id ? null : id;
    Array.prototype.forEach.call(screen.querySelectorAll('[data-slice]'), function (path) {
      path.style.opacity = state.slice === null || state.slice === path.getAttribute('data-slice')
        ? 1 : window.DhaddaRing.DIM;
    });
    var centre = screen.querySelector('.ins-centre');
    if (centre) centre.innerHTML = window.DhaddaRing.centre(ringModel, state.slice);
  }

  function categoryHtml(data, a, from, to) {
    var slices = Object.keys(a.byCat).map(function (id) {
      return { id: id, value: a.byCat[id], cat: S.catOf(id) };
    }).sort(function (x, y) { return y.value - x.value; });
    if (!slices.length) {
      return '<div class="ch"><h2>By category</h2></div><div class="empty">No expenses in this period</div>';
    }
    var total = slices.reduce(function (sum, item) { return sum + item.value; }, 0);
    var split = slices.map(function (item) {
      return '<i style="flex:' + item.value + ';background:' + S.colorOf('categories', item.id, item.cat) + '"></i>';
    }).join('');
    // Every category is rendered; fitLists() keeps as many rows as the card
    // is tall, so the card is never half empty.
    var rows = slices.slice(0, 40).map(function (item) {
      return '<div class="row cat-row">' + glyphTile('categories', item.id, item.cat, 30) +
        '<div class="t"><b>' + esc(item.cat.name) + '</b></div>' +
        '<span class="p n">' + Math.round(item.value / total * 100) + '%</span>' +
        '<span class="v n">' + money(item.value) + '</span></div>';
    }).join('');
    var ring = chartChoice() === 'ring' && window.DhaddaRing;
    return '<div class="ch"><h2>By category</h2></div>' +
      (ring ? ringHtml(slices, total) : '<div class="split">' + split + '</div>') +
      '<div class="fit' + (ring ? ' ringed' : '') + '" data-fit="6"><div class="fit-in cat-list">' + rows + '</div></div>';
  }

  function recentHtml(data, from, to) {
    var recent = txnsIn(data, from, to).slice(0, 30);
    var rows = recent.length ? recent.map(function (t) {
      var cat = S.catOf(t.categoryId);
      var title = t.note || cat.name;
      return '<div class="row recent-row" data-act="entry" data-txn="' + esc(t.id) + '">' +
        glyphTile('categories', cat.id, cat) +
        '<div class="t"><b>' + esc(title) + '</b>' +
          (t.note ? '<small>' + esc(cat.name) + '</small>' : '') + '</div>' +
        '<span class="c-pay">' + esc(S.MODE_LABEL[t.mode] || 'Cash') + '</span>' +
        '<span class="c-date">' + esc(shortDate(t.date)) + '</span>' +
        '<span class="v n">' + (t.type === 'income' ? money(t.amount, { sign: true }) : money(-t.amount)) + '</span></div>';
    }).join('') : '<div class="empty">No entries yet.</div>';
    return '<div class="ch"><h2>Recent</h2>' +
      '<button type="button" class="link" data-act="see-all">See all</button></div>' +
      '<div class="fit" data-fit="5"><div class="fit-in">' + rows + '</div></div>';
  }

  function paymentHtml(a) {
    var modes = ['bank', 'cash', 'card', 'ewallet'];
    var total = modes.reduce(function (sum, mode) { return sum + (a.byMode[mode] || 0); }, 0);
    if (!total) return '<div class="ch"><h2>Payment</h2></div><div class="empty">No spending</div>';
    var rows = modes.map(function (mode) {
      var value = a.byMode[mode] || 0;
      return '<div class="mode"><div class="mh"><span>' + S.MODE_LABEL[mode] + '</span>' +
        '<b class="n">' + money(value) + '</b></div><div class="tr"><div style="width:' +
        (value / total * 100).toFixed(1) + '%"></div></div></div>';
    }).join('');
    return '<div class="ch"><h2>Payment</h2></div>' + rows;
  }

  function pendingLoans(data) {
    return loansIn(data).filter(function (l) {
      return (l.kind || 'lent') === 'lent' && S.loanPending(l) > 0;
    });
  }

  /* One quiet line when nobody owes anything; the full card otherwise. */
  function lentLineHtml() {
    return '<div class="lent-line"><span>Lent out</span><span class="lent-none">Nobody owes you</span>' +
      '<button type="button" class="link" data-act="open-lent">Open</button></div>';
  }

  function lentHtml(data) {
    var loans = pendingLoans(data);
    if (!loans.length) return lentLineHtml();
    var people = loans.slice(0, 3).map(function (l) {
      var reminder = l.remindAt
        ? 'Reminder ' + shortDate(l.remindAt) + ' · ' +
          new Date(l.remindAt).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' })
        : 'No reminder';
      return '<div class="person"><div class="pa">' + esc((l.person || '?').slice(0, 2).toUpperCase()) + '</div>' +
        '<div class="pn"><b>' + esc(l.person) + '</b><small>' + esc(reminder) + '</small></div>' +
        '<div class="owe"><div class="kv n">' + money(S.loanPending(l)) + '</div>' +
        '<button type="button" class="btn ghost settle" data-act="settle" data-loan="' + esc(l.id) + '">Settle</button></div></div>';
    }).join('<div class="person-sep"></div>');
    return '<div class="ch"><h2>Lent out</h2>' +
      '<button type="button" class="link" data-act="open-lent">Open</button></div>' + people;
  }

  function cardInner(id, data, a, bounds, people) {
    if (id === 'summary') return summaryHtml(a, bounds[0], bounds[1], people);
    if (id === 'pace') return paceHtml(data, a, bounds[0], bounds[1]);
    if (id === 'category') return categoryHtml(data, a, bounds[0], bounds[1]);
    if (id === 'recent') return recentHtml(data, bounds[0], bounds[1]);
    if (id === 'payment') return paymentHtml(a);
    return lentHtml(data);
  }

  function cardHtml(row, data, a, bounds, people) {
    var id = row.id;
    var span = row.span;
    var title = L.TITLES[id] || id;
    var style = 'grid-column:span ' + span;
    if (!state.editMode) {
      var cls = id === 'summary' ? 'card kpi' : 'card pad';
      return '<section class="' + cls + '" data-card="' + id + '" style="' + style + '">' +
        cardInner(id, data, a, bounds, people) + '</section>';
    }
    // edit mode: every card is its own draggable tile
    var sizes = L.SPANS[id].map(function (value) {
      return '<button type="button" data-edit="size" data-id="' + id + '" class="' +
        (value === span ? 'on' : '') + '">' + L.sizeLabel(value) + '</button>';
    }).join('');
    var chart = state.draftChart || chartChoice();
    var charts = id !== 'category' ? '' : '<div class="sz chart">' +
      [['bar', 'Bar'], ['ring', 'Half ring']].map(function (option) {
        return '<button type="button" data-edit="chart" data-value="' + option[0] + '" class="' +
          (chart === option[0] ? 'on' : '') + '">' + option[1] + '</button>';
      }).join('') + '</div>';
    var lifted = state.drag && state.drag.id === id ? ' lift' : '';
    return '<section class="card et' + lifted + '" data-card="' + id + '" data-id="' + id + '" style="' + style + '">' +
      '<div class="hd"><button type="button" class="grip" data-edit="grip" data-id="' + id +
        '" aria-label="Move ' + esc(title) + '">' + icon('grip', 18) + '</button>' + esc(title) + '</div>' +
      '<div class="et-lines"><div class="sk" style="width:90%"></div><div class="sk" style="width:62%"></div>' +
        '<div class="sk" style="width:76%"></div></div>' +
      charts +
      '<div class="ft"><span>' + esc(L.HINTS[id] || '') + '</span><div class="sz">' + sizes + '</div></div>' +
      '<button type="button" class="rm" data-edit="hide" data-id="' + id + '" aria-label="Hide ' + esc(title) + '">' +
        icon('minus', 14) + '</button></section>';
  }

  function trayHtml() {
    if (!state.editMode) return '';
    var hidden = state.draft.filter(function (row) { return row.hidden; });
    return '<div class="tray"><h2>Hidden cards</h2><p>Tap + to bring a card back onto Home.</p><div class="tg">' +
      hidden.map(function (row) {
        var title = L.TITLES[row.id] || row.id;
        return '<button type="button" class="ad" data-edit="show" data-id="' + row.id + '">' +
          '<div><b>' + esc(title) + '</b><small>' + esc(L.HINTS[row.id] || '') + '</small></div>' +
          '<span class="pl">' + icon('plus', 16) + '</span></button>';
      }).join('') + '</div></div>';
  }

  /* Payment and Lent out share one column: Lent out is a single line under
     Payment while nobody owes anything, and a full card below it otherwise. */
  function stackHtml(row, lentRow, data, a, bounds, people) {
    var span = 'grid-column:span ' + row.span;
    if (!people) {
      return '<section class="card pad" data-card="payment" style="' + span + '">' +
        paymentHtml(a) + lentLineHtml() + '</section>';
    }
    return '<div class="stack" style="' + span + '">' +
      '<section class="card pad" data-card="payment">' + paymentHtml(a) + '</section>' +
      '<section class="card pad" data-card="lent">' + lentHtml(data) + '</section></div>';
  }

  function gridHtml(data, a, bounds, people) {
    var layout = state.editMode ? state.draft : L.getLayout();
    var visible = layout.filter(function (row) { return !row.hidden; });
    var html = '';
    var lentRow = visible.filter(function (row) { return row.id === 'lent'; })[0];
    var paymentRow = visible.filter(function (row) { return row.id === 'payment'; })[0];
    var merged = !state.editMode && lentRow && paymentRow;
    // A ledger with no entries at all (not only none this month): the money
    // card, then one first-use card, as on the phone. Cards that would only
    // show their own empty wait for the first entry.
    var firstUse = !state.editMode && !data.txns.some(function (t) {
      return !state.account || t.ledgerId === state.account;
    });
    visible.forEach(function (row, index) {
      if (firstUse && row.id !== 'summary') return;
      if (state.drag && state.drag.targetIndex === index) {
        html += '<div class="slot" style="grid-column:span ' + row.span + '">Drop here</div>';
      }
      if (merged && row.id === 'lent') return;
      if (merged && row.id === 'payment') {
        html += stackHtml(row, lentRow, data, a, bounds, people);
        return;
      }
      html += cardHtml(row, data, a, bounds, people);
    });
    if (firstUse) {
      html += '<section class="card pad" data-card="first-use" style="grid-column:span 12">' +
        '<div class="empty-state"><h2>No entries yet</h2><p>Your month fills in as you add.</p>' +
        '<p><button type="button" class="btn ghost" data-act="add-entry">' + icon('plus', 18) + 'Add transaction</button></p></div></section>';
    }
    if (state.drag && state.drag.targetIndex >= visible.length) {
      html += '<div class="slot" style="grid-column:span 4">Drop here</div>';
    }
    return '<div class="g">' + html + '</div>' + trayHtml();
  }

  function focusGrip(id) {
    var grip = document.querySelector('#screen .grip[data-id="' + id + '"]');
    if (grip) grip.focus();
  }

  function visibleLayout() { return state.draft.filter(function (row) { return !row.hidden; }); }

  function applyDrop() {
    var drag = state.drag;
    if (!drag) return null;
    var visible = visibleLayout();
    var from = visible.findIndex(function (row) { return row.id === drag.id; });
    if (from >= 0) {
      var row = visible.splice(from, 1)[0];
      visible.splice(Math.max(0, Math.min(visible.length, drag.targetIndex)), 0, row);
    }
    var id = drag.id;
    state.draft = visible.concat(state.draft.filter(function (row) { return row.hidden; }));
    state.drag = null;
    return id;
  }

  function cancelDrag() {
    if (!state.drag) return null;
    var id = state.drag.id;
    state.draft = L.normalize(state.drag.originLayout);
    state.drag = null;
    return id;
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
      // #screen is shared: other pages use data-period too.
      if (screen.getAttribute('data-route') !== 'home') return;
      var slice = event.target.closest('[data-slice]');
      if (slice && screen.contains(slice)) {
        pickSlice(screen, slice.getAttribute('data-slice'));
        return;
      }
      var target = event.target.closest('[data-act],[data-account],[data-period],[data-edit]');
      if (!target || !screen.contains(target)) return;
      if (target.hasAttribute('data-edit')) {
        var edit = target.getAttribute('data-edit');
        var editId = target.getAttribute('data-id');
        if (edit === 'grip' || !state.editMode) return;
        if (edit === 'hide') {
          state.draft = state.draft.map(function (row) {
            return row.id === editId ? { id: editId, span: row.span, hidden: true } : row;
          });
        } else if (edit === 'show') {
          var restored = state.draft.filter(function (row) { return row.id === editId; }).map(function (row) {
            return { id: editId, span: row.span, hidden: false };
          });
          state.draft = state.draft.filter(function (row) { return row.id !== editId; }).concat(restored);
        } else if (edit === 'chart') {
          state.draftChart = target.getAttribute('data-value');
        } else if (edit === 'size') {
          var current = state.draft.find(function (row) { return row.id === editId; });
          if (current) {
            var allowed = L.SPANS[editId];
            var next = allowed[(allowed.indexOf(current.span) + 1) % allowed.length];
            state.draft = state.draft.map(function (row) {
              return row.id === editId ? { id: editId, span: next, hidden: row.hidden } : row;
            });
          }
        }
        renderHome(screen);
        return;
      }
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
        state.cursor = shiftMonth(state.cursor.year, state.cursor.month, action === 'prev-month' ? -1 : 1);
        renderHome(screen);
      } else if (action === 'month-pick') {
        state.monthPopOpen = !state.monthPopOpen;
        var monthPop = screen.querySelector('.month-pop');
        if (monthPop) monthPop.hidden = !state.monthPopOpen;
      } else if (action === 'month-apply') {
        state.cursor = {
          year: Number(screen.querySelector('#pick-year').value),
          month: Number(screen.querySelector('#pick-month').value),
          day: Number(screen.querySelector('#pick-day').value),
        };
        state.monthPopOpen = false;
        renderHome(screen);
      } else if (action === 'month-today') {
        state.cursor = todayCursor();
        state.monthPopOpen = false;
        renderHome(screen);
      } else if (action === 'cal-ad' || action === 'cal-bs') {
        Cal.setSystem(action === 'cal-bs' ? 'bs' : 'ad');
        state.monthPopOpen = true;
        renderHome(screen);
      } else if (action === 'account-toggle') {
        var pop = screen.querySelector('.acct-pop');
        if (pop) pop.hidden = !pop.hidden;
      } else if (action === 'edit-account') {
        var editAccountPop = screen.querySelector('.acct-pop');
        if (editAccountPop) editAccountPop.hidden = true;
        window.dispatchEvent(new CustomEvent('dhadda:edit-account', { detail: { id: state.account } }));
      } else if (action === 'add-account') {
        var accountPop = screen.querySelector('.acct-pop');
        if (accountPop) accountPop.hidden = true;
        window.dispatchEvent(new CustomEvent('dhadda:add-account'));
      } else if (action === 'edit-home') {
        var editPop = screen.querySelector('.acct-pop');
        if (editPop) editPop.hidden = true;
        state.editMode = true;
        state.draft = L.getLayout();
        renderHome(screen);
      } else if (action === 'layout-done') {
        if (state.draft) L.setLayout(state.draft);
        saveChart();
        state.editMode = false;
        state.draft = null;
        state.drag = null;
        renderHome(screen);
      } else if (action === 'layout-reset') {
        if (window.confirm('Reset home layout?')) {
          L.setLayout(L.defaultLayout());
          state.draft = L.getLayout();
          state.draftChart = 'ring';
          state.drag = null;
          renderHome(screen);
        }
      } else if (action === 'add-entry') {
        window.dispatchEvent(new CustomEvent('dhadda:add'));
      } else if (action === 'see-all') {
        window.dhaddaRouter.navigate('history');
      } else if (action === 'open-lent') {
        window.dhaddaRouter.navigate('ledger');
      } else if (action === 'entry') {
        window.dispatchEvent(new CustomEvent('dhadda:entry-details', { detail: { id: target.getAttribute('data-txn') } }));
      } else if (action === 'settle') {
        window.dispatchEvent(new CustomEvent('dhadda:settle-loan', { detail: { id: target.getAttribute('data-loan') } }));
      }
    });

    screen.addEventListener('change', function (event) {
      if (event.target.id === 'pick-year' || event.target.id === 'pick-month') refreshDaySelect(screen);
    });

    screen.addEventListener('pointerdown', function (event) {
      if (!state.editMode || state.drag || !event.target.closest) return;
      var card = event.target.closest('.g > [data-card]');
      if (!card) return;
      // The size/hide buttons stay clickable; the rest of an edit card is a
      // drag handle, not just the grip icon.
      if (!event.target.closest('.grip') && event.target.closest('button')) return;
      var cards = Array.prototype.slice.call(screen.querySelectorAll('.g > [data-card]'));
      var index = cards.indexOf(card);
      state.drag = {
        id: card.getAttribute('data-id'), fromIndex: index, targetIndex: index,
        originLayout: L.normalize(state.draft), keyboard: false
      };
      event.preventDefault();
      renderHome(screen);
    });

    document.addEventListener('pointermove', function (event) {
      if (!state.drag || state.drag.keyboard) return;
      var cards = Array.prototype.slice.call(screen.querySelectorAll('.g > [data-card]'));
      if (!cards.length) return;
      var nearest = cards.length, best = Infinity;
      cards.forEach(function (card, index) {
        var rect = card.getBoundingClientRect();
        var distance = Math.abs(event.clientY - (rect.top + rect.height / 2));
        if (distance < best) { best = distance; nearest = index; }
      });
      if (nearest !== state.drag.targetIndex) {
        state.drag.targetIndex = nearest;
        renderHome(screen);
      }
    });
    document.addEventListener('pointerup', function () {
      if (!state.drag || state.drag.keyboard) return;
      var id = applyDrop();
      renderHome(screen);
      if (id) focusGrip(id);
    });
    document.addEventListener('pointercancel', function () {
      if (!state.drag || state.drag.keyboard) return;
      var id = cancelDrag();
      renderHome(screen);
      if (id) focusGrip(id);
    });

    document.addEventListener('keydown', function (event) {
      if (!state.editMode) return;
      var tag = event.target && event.target.tagName;
      if (tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA') return;
      if (state.drag) {
        if (event.key === 'Escape') {
          var cancelled = cancelDrag();
          renderHome(screen);
          if (cancelled) focusGrip(cancelled);
          event.preventDefault();
        } else if (event.key === ' ') {
          var dropped = applyDrop();
          renderHome(screen);
          if (dropped) focusGrip(dropped);
          event.preventDefault();
        } else if (['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'].indexOf(event.key) >= 0) {
          var delta = (event.key === 'ArrowLeft' || event.key === 'ArrowUp') ? -1 : 1;
          state.drag.targetIndex = Math.max(0, Math.min(visibleLayout().length, state.drag.targetIndex + delta));
          renderHome(screen);
          focusGrip(state.drag.id);
          event.preventDefault();
        }
        return;
      }
      var grip = event.target && event.target.closest && event.target.closest('.grip');
      if (grip && event.key === ' ') {
        var cards = Array.prototype.slice.call(screen.querySelectorAll('.g > [data-card]'));
        state.drag = {
          id: grip.getAttribute('data-id'),
          fromIndex: cards.indexOf(grip.closest('[data-card]')),
          targetIndex: cards.indexOf(grip.closest('[data-card]')),
          originLayout: L.normalize(state.draft), keyboard: true
        };
        event.preventDefault();
        renderHome(screen);
        focusGrip(state.drag.id);
      }
    });
  }

  /* Show as many rows as the list box is tall. The box takes the height the
     grid row gives it (see .fit in home.css); rows are a fixed height, so the
     count is one division and no row is ever cut in half. */
  var fitObserver = null;
  function fitList(box) {
    var inner = box.firstChild;
    if (!inner || !inner.children.length) return;
    var narrow = window.matchMedia('(max-width: 999px)').matches;
    var rows = inner.children;
    var rowHeight = rows[0].offsetHeight || 58;
    var count = narrow ? Number(box.getAttribute('data-fit')) : Math.floor(box.clientHeight / rowHeight);
    count = Math.max(1, count);
    for (var i = 0; i < rows.length; i++) rows[i].hidden = i >= count;
  }
  function fitLists(screen) {
    if (fitObserver) fitObserver.disconnect();
    var boxes = screen.querySelectorAll('.fit');
    if (!boxes.length) return;
    if (typeof ResizeObserver === 'function') {
      fitObserver = new ResizeObserver(function () {
        Array.prototype.forEach.call(screen.querySelectorAll('.fit'), fitList);
      });
      Array.prototype.forEach.call(boxes, function (box) { fitObserver.observe(box); });
    }
    Array.prototype.forEach.call(boxes, fitList);
  }

  function renderHome(screen) {
    bind(screen);
    syncCalendar();
    if (state.editMode && !state.draft) state.draft = L.getLayout();
    var data = S.load();
    if (!data.loaded) {
      screen.innerHTML = '<div class="home-page"><div class="g">' + skeletonHtml() + '</div></div>';
      return;
    }
    var bounds = range();
    var a = S.analytics(bounds[0], bounds[1], state.account);
    var people = pendingLoans(data).length;
    screen.innerHTML = '<div class="home-page">' + headerHtml(data) +
      gridHtml(data, a, bounds, people) + '</div>';
    fitLists(screen);
  }

  window.dhaddaHome = {
    render: renderHome,
    state: state,
    enterEdit: function () {
      state.editMode = true;
      state.draft = L.getLayout();
      renderHome(document.getElementById('screen'));
    },
    exitEdit: function (save) {
      if (save && state.draft) L.setLayout(state.draft);
      if (save) saveChart();
      state.draftChart = null;
      state.editMode = false;
      state.draft = null;
      state.drag = null;
      renderHome(document.getElementById('screen'));
    }
  };
  window.dhaddaRouter.register('home', renderHome);
})();
