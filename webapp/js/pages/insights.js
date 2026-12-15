/* Insights - period control, breakdown, trend and top days, following the
   phone screen in design/UI_TABS_GUIDE.md. Dates follow the shared calendar. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var PERIODS = [
    { id: 'month', label: 'Month', months: 1, caption: 'Spent this month' },
    { id: '3months', label: '3 months', months: 3, caption: 'Spent in the last 3 months' },
    { id: '6months', label: '6 months', months: 6, caption: 'Spent in the last 6 months' },
    { id: 'year', label: 'Year', months: 12, caption: 'Spent in the last 12 months' }
  ];
  var state = { period: 'month' };

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function num(value) { return Math.round(Math.abs(value || 0)).toLocaleString('en-IN'); }
  function period() { return PERIODS.find(function (p) { return p.id === state.period; }) || PERIODS[0]; }
  function bounds(back) {
    var months = period().months;
    var today = Cal.todayCursor();
    var target = Cal.shift(today.year, today.month, -months * (back || 0));
    return Cal.bounds(target.year, target.month, months);
  }

  function summaryHtml(a, previous, from, to) {
    var days = Math.max(1, Math.ceil((to - from) / 86400000));
    return '<section class="card pad span-12 insight-summary">' +
      '<div class="kl">' + esc(period().caption) + '</div>' +
      '<div class="kv lg n" style="color:var(--spent)">' + money(a.spend) + '</div>' +
      '<div class="ks">Previous period ' + money(previous.spend) + '</div>' +
      '<div class="insight-stats">' +
        '<div><span>Income</span><b class="n">' + money(a.income) + '</b></div>' +
        '<div><span>Net</span><b class="n">' + money(a.balance, { sign: true }) + '</b></div>' +
        '<div><span>Daily average</span><b class="n">' + money(a.spend / days) + '</b></div>' +
      '</div></section>';
  }

  /* The last six months, always: months without entries are empty bars, so
     one busy month never fills the chart. */
  var TREND_MONTHS = 6;
  function trendHtml() {
    var max = 1;
    var buckets = [];
    var today = Cal.todayCursor();
    for (var i = TREND_MONTHS - 1; i >= 0; i--) {
      var m = Cal.shift(today.year, today.month, -i);
      var range = Cal.bounds(m.year, m.month, 1);
      var a = S.analytics(range[0], range[1], null);
      max = Math.max(max, a.spend, a.income);
      buckets.push({ label: Cal.monthShort(m.month), spend: a.spend, income: a.income });
    }
    var slot = 800 / buckets.length;
    var bars = buckets.map(function (bucket, index) {
      var x = index * slot;
      var spendHeight = bucket.spend / max * 200;
      var incomeHeight = bucket.income / max * 200;
      return '<rect x="' + (x + slot * 0.18).toFixed(1) + '" y="' + (240 - spendHeight).toFixed(1) +
        '" width="' + (slot * 0.28).toFixed(1) + '" height="' + spendHeight.toFixed(1) + '" rx="4" fill="var(--spent)"/>' +
        '<rect x="' + (x + slot * 0.52).toFixed(1) + '" y="' + (240 - incomeHeight).toFixed(1) +
        '" width="' + (slot * 0.28).toFixed(1) + '" height="' + incomeHeight.toFixed(1) + '" rx="4" fill="var(--income)"/>';
    }).join('');
    var labels = buckets.map(function (bucket, index) {
      return '<span class="xl" style="left:' + ((index + 0.5) * slot / 8).toFixed(2) + '%">' + esc(bucket.label) + '</span>';
    }).join('');
    var grid = [0.5, 0.75].map(function (fraction) {
      return '<span class="yl" style="top:' + (100 - fraction * 91.6).toFixed(2) + '%">' + num(max * fraction) + '</span>';
    }).join('');
    return '<section class="card pad span-8"><div class="ch"><h2>Monthly rhythm</h2>' +
      '<div class="leg"><span><i class="spent"></i>Spent</span><span><i class="income"></i>Earned</span></div></div>' +
      '<div class="plot">' + grid + '<svg class="cv" viewBox="0 0 800 240" preserveAspectRatio="none" aria-label="Spending and income, last six months">' +
      bars + '</svg>' + labels + '</div></section>';
  }

  function categoryHtml(data, a) {
    var slices = Object.keys(a.byCat).map(function (id) {
      return { id: id, value: a.byCat[id], cat: S.catOf(id) };
    }).sort(function (x, y) { return y.value - x.value; }).slice(0, 6);
    if (!slices.length) {
      return '<section class="card pad span-4"><div class="ch"><h2>Where it went</h2></div><div class="empty">No spending</div></section>';
    }
    var total = slices.reduce(function (sum, item) { return sum + item.value; }, 0);
    var split = slices.map(function (item) {
      return '<i style="flex:' + item.value + ';background:' + S.colorOf('categories', item.id, item.cat) + '"></i>';
    }).join('');
    var rows = slices.map(function (item) {
      return '<div class="row ins-row" tabindex="0" role="button" data-ins-cat="' + esc(item.id) +
        '" aria-label="' + esc(item.cat.name) + ' details">' + glyphTile('categories', item.id, item.cat) +
        '<div class="t"><b>' + esc(item.cat.name) + '</b></div>' +
        '<span class="p n">' + Math.round(item.value / total * 100) + '%</span>' +
        '<span class="v n">' + money(item.value) + '</span></div>';
    }).join('');
    return '<section class="card pad span-4"><div class="ch"><h2>Where it went</h2></div>' +
      '<div class="split">' + split + '</div>' + rows + '</section>';
  }

  function topDaysHtml(a) {
    var byDay = {};
    a.rows.forEach(function (t) {
      if (t.type !== 'expense') return;
      var key = Cal.dayKey(t.date);
      var slot = byDay[key] || (byDay[key] = { date: t.date, value: 0 });
      slot.value += t.amount || 0;
    });
    var days = Object.keys(byDay).map(function (key) { return byDay[key]; })
      .sort(function (x, y) { return y.value - x.value; }).slice(0, 5);
    if (!days.length) {
      return '<section class="card pad span-4"><div class="ch"><h2>Top days</h2></div><div class="empty">No spending</div></section>';
    }
    return '<section class="card pad span-4"><div class="ch"><h2>Top days</h2></div>' +
      days.map(function (day) {
        var p = Cal.parts(day.date);
        return '<div class="row"><div class="t"><b>' + p.day + ' ' + Cal.monthShort(p.month) + '</b></div>' +
          '<span class="v n">' + money(day.value) + '</span></div>';
      }).join('') + '</section>';
  }

  function loansHtml(a) {
    return '<section class="card pad span-4"><div class="ch"><h2>Money on loan</h2><span class="cap">Now</span></div>' +
      '<div class="row"><div class="t"><b>To receive</b></div><span class="v n">' + money(a.toReceive) + '</span></div>' +
      '<div class="row"><div class="t"><b>To return</b></div><span class="v n">' + money(a.toReturn) + '</span></div></section>';
  }

  /* ---------- a category's entries and trend, in the side panel ---------- */

  var DRILL_ROWS = 100;

  function drillHtml(id) {
    var range = bounds(0);
    var a = S.analytics(range[0], range[1], null);
    var cat = S.catOf(id);
    var total = a.byCat[id] || 0;
    var entries = a.rows.filter(function (t) { return t.type === 'expense' && (t.categoryId || 'other') === id; });
    var share = a.spend > 0 ? Math.round(total / a.spend * 100) : 0;

    var months = Math.max(TREND_MONTHS, period().months);
    var today = Cal.todayCursor(), buckets = [], max = 1;
    for (var i = months - 1; i >= 0; i--) {
      var m = Cal.shift(today.year, today.month, -i);
      var r = Cal.bounds(m.year, m.month, 1);
      var value = S.analytics(r[0], r[1], null).byCat[id] || 0;
      max = Math.max(max, value);
      buckets.push({ label: Cal.monthShort(m.month), value: value });
    }
    var slot = 800 / buckets.length;
    var bars = buckets.map(function (bucket, index) {
      var height = bucket.value / max * 200;
      return '<rect x="' + (index * slot + slot * 0.2).toFixed(1) + '" y="' + (240 - height).toFixed(1) +
        '" width="' + (slot * 0.6).toFixed(1) + '" height="' + height.toFixed(1) + '" rx="4" fill="' + S.colorOf('categories', id, cat) + '"/>';
    }).join('');
    var labels = buckets.map(function (bucket, index) {
      return '<span class="xl" style="left:' + ((index + 0.5) * slot / 8).toFixed(2) + '%">' + esc(bucket.label) + '</span>';
    }).join('');
    var grid = [0.5, 1].map(function (fraction) {
      return '<span class="yl" style="top:' + (100 - fraction * 83.3).toFixed(2) + '%">' + num(max * fraction) + '</span>';
    }).join('');

    var shown = entries.slice(0, DRILL_ROWS);
    var list = shown.map(function (t) {
      return '<button type="button" class="row ins-entry" data-pn="ins-entry" data-id="' + esc(t.id) + '">' +
        '<span class="c-date">' + esc(Cal.shortDate(t.date)) + '</span>' +
        '<div class="t"><b>' + esc(t.note || cat.name) + '</b></div>' +
        '<span class="v n">' + money(-t.amount) + '</span></button>';
    }).join('');
    return '<div class="side-big">' + glyphTile('categories', id, cat, 52) +
        '<div><small>' + esc(period().caption) + '</small><b class="n">' + money(total) + '</b></div></div>' +
      '<div class="side-kv"><span>Entries</span><b class="n">' + entries.length.toLocaleString('en-IN') + '</b></div>' +
      '<div class="side-kv"><span>Share of spending</span><b class="n">' + share + '%</b></div>' +
      '<div class="dw-label">Month by month</div>' +
      '<div class="pn-trend"><div class="plot">' + grid + '<svg class="cv" viewBox="0 0 800 240" preserveAspectRatio="none" aria-label="' +
        esc(cat.name) + ' spending by month">' + bars + '</svg>' + labels + '</div></div>' +
      '<div class="dw-label">Entries</div>' +
      (list ? '<div class="pn-list">' + list + '</div>' +
        (entries.length > shown.length ? '<div class="side-note">Showing the newest ' + shown.length + ' of ' +
          entries.length.toLocaleString('en-IN') + '. History has the rest.</div>' : '')
        : '<div class="side-note">No entries in this period.</div>');
  }

  function openCategory(id) {
    var cat = S.catOf(id);
    window.dhaddaPanel.open({
      title: cat.name, html: drillHtml(id),
      onAction: function (act, el) {
        if (act !== 'ins-entry') return;
        var entry = el.getAttribute('data-id');
        window.dhaddaPanel.close();
        window.dispatchEvent(new CustomEvent('dhadda:entry-details', { detail: { id: entry } }));
      }
    });
  }

  function renderInsights(screen) {
    bind(screen);
    var data = S.load();
    if (!data.loaded) {
      screen.innerHTML = '<div class="page"><div class="head"><h1>Insights</h1></div><div class="g"><section class="card pad span-12"><div class="skeleton" style="height:200px"></div></section></div></div>';
      return;
    }
    var range = bounds(0);
    var previousRange = bounds(1);
    var a = S.analytics(range[0], range[1], null);
    var previous = S.analytics(previousRange[0], previousRange[1], null);
    screen.innerHTML = '<div class="page">' +
      '<div class="head"><h1>Insights</h1></div>' +
      '<div class="seg page-tabs">' + PERIODS.map(function (p) {
        return '<button type="button" data-period="' + p.id + '"' +
          (p.id === state.period ? ' class="on"' : '') + '>' + p.label + '</button>';
      }).join('') + '</div>' +
      '<div class="g">' + summaryHtml(a, previous, range[0], range[1]) +
        trendHtml() + categoryHtml(data, a) +
        topDaysHtml(a) + loansHtml(a) + '</div></div>';
  }

  function bind(screen) {
    if (screen.__insightsBound) return;
    screen.__insightsBound = true;
    screen.addEventListener('keydown', function (event) {
      var row = event.target.closest && event.target.closest('[data-ins-cat]');
      if (row && (event.key === 'Enter' || event.key === ' ')) { event.preventDefault(); openCategory(row.getAttribute('data-ins-cat')); }
    });
    screen.addEventListener('click', function (event) {
      var row = event.target.closest('[data-ins-cat]');
      if (row && screen.contains(row)) { openCategory(row.getAttribute('data-ins-cat')); return; }
      var target = event.target.closest('[data-period]');
      if (!target || !screen.contains(target)) return;
      state.period = target.getAttribute('data-period');
      renderInsights(screen);
    });
  }

  window.dhaddaRouter.register('insights', renderInsights);
})();
