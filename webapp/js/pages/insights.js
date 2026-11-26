/* Insights — period control, breakdown, trend and top days, following the
   phone screen in design/UI_TABS_GUIDE.md. Uses real expense_*_v1 data. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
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
    var target = S.shiftBs(B.todayBs().year, B.todayBs().month, -months * (back || 0));
    return S.bsRange(target.year, target.month, months);
  }
  function txnsIn(data, from, to) {
    return data.txns.filter(function (t) { return t.date >= from && t.date < to; });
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

  function trendHtml(data, from, to) {
    var months = period().months;
    var max = 1;
    var buckets = [];
    for (var i = months - 1; i >= 0; i--) {
      var m = S.shiftBs(B.todayBs().year, B.todayBs().month, -i);
      var range = S.bsRange(m.year, m.month, 1);
      var rows = txnsIn(data, range[0], range[1]);
      var spend = rows.filter(function (t) { return t.type === 'expense'; }).reduce(function (s, t) { return s + (t.amount || 0); }, 0);
      var income = rows.filter(function (t) { return t.type === 'income'; }).reduce(function (s, t) { return s + (t.amount || 0); }, 0);
      max = Math.max(max, spend, income);
      buckets.push({ label: B.monthName(m.month), spend: spend, income: income });
    }
    var slot = 800 / buckets.length;
    var bars = buckets.map(function (bucket, index) {
      var x = index * slot;
      var spendHeight = bucket.spend / max * 200;
      var incomeHeight = bucket.income / max * 200;
      return '<rect x="' + (x + slot * 0.18).toFixed(1) + '" y="' + (240 - spendHeight).toFixed(1) +
        '" width="' + (slot * 0.28).toFixed(1) + '" height="' + spendHeight.toFixed(1) + '" rx="4" fill="var(--spent)"/>' +
        '<rect x="' + (x + slot * 0.52).toFixed(1) + '" y="' + (240 - incomeHeight).toFixed(1) +
        '" width="' + (slot * 0.28).toFixed(1) + '" height="' + incomeHeight.toFixed(1) + '" rx="4" fill="var(--income)"/>' +
        '<text x="' + (x + slot / 2).toFixed(1) + '" y="239" text-anchor="middle" class="bar-label">' + esc(bucket.label) + '</text>';
    }).join('');
    var grid = [0.5, 0.75].map(function (fraction) {
      return '<span class="yl" style="top:' + (100 - fraction * 91.6).toFixed(2) + '%">' + num(max * fraction) + '</span>';
    }).join('');
    return '<section class="card pad span-8"><div class="ch"><h2>Monthly rhythm</h2>' +
      '<div class="leg"><span><i class="spent"></i>Spent</span><span><i class="income"></i>Earned</span></div></div>' +
      '<div class="plot">' + grid + '<svg class="cv" viewBox="0 0 800 240" preserveAspectRatio="none" aria-label="Spending and income by month">' +
      bars + '</svg></div></section>';
  }

  function categoryHtml(data, a) {
    var slices = Object.keys(a.byCat).map(function (id) {
      return { id: id, value: a.byCat[id], cat: S.catOf(data.cats, id) };
    }).sort(function (x, y) { return y.value - x.value; }).slice(0, 6);
    if (!slices.length) {
      return '<section class="card pad span-4"><div class="ch"><h2>Where it went</h2></div><div class="empty">No spending</div></section>';
    }
    var total = slices.reduce(function (sum, item) { return sum + item.value; }, 0);
    var split = slices.map(function (item) {
      return '<i style="flex:' + item.value + ';background:' + S.colorOf(item.cat) + '"></i>';
    }).join('');
    var rows = slices.map(function (item) {
      return '<div class="row"><span class="tile" style="--c:' + S.colorOf(item.cat) + '">' +
        icon(S.iconOf(item.cat), 18) + '</span><div class="t"><b>' + esc(item.cat.name) + '</b></div>' +
        '<span class="p n">' + Math.round(item.value / total * 100) + '%</span>' +
        '<span class="v n">' + money(item.value) + '</span></div>';
    }).join('');
    return '<section class="card pad span-4"><div class="ch"><h2>Where it went</h2></div>' +
      '<div class="split">' + split + '</div>' + rows + '</section>';
  }

  function topDaysHtml(data, from, to) {
    var byDay = {};
    txnsIn(data, from, to).forEach(function (t) {
      if (t.type !== 'expense') return;
      byDay[t.date] = (byDay[t.date] || 0) + (t.amount || 0);
    });
    var days = Object.keys(byDay).map(function (ms) { return { date: Number(ms), value: byDay[ms] }; })
      .sort(function (a, b) { return b.value - a.value; }).slice(0, 5);
    if (!days.length) {
      return '<section class="card pad span-4"><div class="ch"><h2>Top days</h2></div><div class="empty">No spending</div></section>';
    }
    return '<section class="card pad span-4"><div class="ch"><h2>Top days</h2></div>' +
      days.map(function (day) {
        var bs = B.adToBs(new Date(day.date));
        return '<div class="row"><div class="t"><b>' + bs.day + ' ' + B.monthName(bs.month) + '</b></div>' +
          '<span class="v n">' + money(day.value) + '</span></div>';
      }).join('') + '</section>';
  }

  function loansHtml(a) {
    return '<section class="card pad span-4"><div class="ch"><h2>Money on loan</h2><span class="cap">Now</span></div>' +
      '<div class="row"><div class="t"><b>To receive</b></div><span class="v n">' + money(a.toReceive) + '</span></div>' +
      '<div class="row"><div class="t"><b>To return</b></div><span class="v n">' + money(a.toReturn) + '</span></div></section>';
  }

  function renderInsights(screen) {
    bind(screen);
    var data = S.load();
    var range = bounds(0);
    var previousRange = bounds(1);
    var a = S.analytics(data, range[0], range[1], null);
    var previous = S.analytics(data, previousRange[0], previousRange[1], null);
    screen.innerHTML = '<div class="page">' +
      '<div class="head"><h1>Insights</h1></div>' +
      '<div class="seg page-tabs">' + PERIODS.map(function (p) {
        return '<button type="button" data-period="' + p.id + '"' +
          (p.id === state.period ? ' class="on"' : '') + '>' + p.label + '</button>';
      }).join('') + '</div>' +
      '<div class="g">' + summaryHtml(a, previous, range[0], range[1]) +
        trendHtml(data, range[0], range[1]) + categoryHtml(data, a) +
        topDaysHtml(data, range[0], range[1]) + loansHtml(a) + '</div></div>';
  }

  function bind(screen) {
    if (screen.__insightsBound) return;
    screen.__insightsBound = true;
    screen.addEventListener('click', function (event) {
      var target = event.target.closest('[data-period]');
      if (!target || !screen.contains(target)) return;
      state.period = target.getAttribute('data-period');
      renderInsights(screen);
    });
  }

  window.dhaddaRouter.register('insights', renderInsights);
})();
