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
  // slice: the picked part of the half ring; more: the folded categories are
  // open. Both last while the period does.
  var state = { period: 'month', slice: null, more: false };

  /* Cards the computer can draw, with the phone's card each one is
     (lib/insight_layout.dart InsightCard). The phone's other cards (cash
     flow, spending trend, movers, ...) exist only on the phone and keep their
     place in its list; "Top days" exists only here and always comes last. */
  var CARDS = [
    { id: 'summary', title: 'Summary', hint: 'Spent, income, net and per-day average.' },
    { id: 'whereItWent', title: 'Where it went', hint: 'Half ring and ranked categories.' },
    { id: 'rhythm', title: 'Monthly rhythm', hint: 'Average net and spending over six months.' },
    { id: 'loans', title: 'Money on loan', hint: 'What you owe and what is owed to you.' }
  ];
  /* The phone's defaults: all four on, in the phone's order. */
  var PHONE_DEFAULT = ['summary', 'cashFlow', 'whereItWent', 'trend', 'movers', 'rhythm', 'loans'];

  /* The phone's list [{id, visible}] from its settings row, or null before it
     has been sent. */
  function phoneLayout() {
    var raw = S.load().meta.insightLayout;
    try {
      var list = typeof raw === 'string' ? JSON.parse(raw) : raw;
      if (!Array.isArray(list)) return null;
      return list.filter(function (row) { return row && typeof row.id === 'string'; })
        .map(function (row) { return { id: row.id, visible: row.visible === true }; });
    } catch (err) { return null; }
  }

  /* The computer's cards in the phone's order, each with its visibility. */
  function webLayout() {
    var known = {};
    CARDS.forEach(function (card) { known[card.id] = card; });
    var list = phoneLayout();
    var out = [];
    if (list) {
      list.forEach(function (row) { if (known[row.id]) out.push({ id: row.id, visible: row.visible }); });
    }
    CARDS.forEach(function (card) {
      if (!out.some(function (row) { return row.id === card.id; })) out.push({ id: card.id, visible: true });
    });
    return out;
  }

  /* The phone's full list after the computer's cards were re-ordered or
     switched: the cards only the phone has keep their slots, the computer's
     cards fill the remaining slots in their new order. */
  function mergedLayout(web) {
    var full = phoneLayout() || PHONE_DEFAULT.map(function (id) { return { id: id, visible: true }; });
    var byId = {};
    web.forEach(function (row) { byId[row.id] = row; });
    var queue = web.slice();
    var out = full.map(function (row) {
      if (!byId[row.id]) return row;
      return queue.shift();
    });
    // a card the phone's list did not have yet goes after the others
    queue.forEach(function (row) { out.push(row); });
    return out;
  }

  function saveLayout(full) {
    var sync = window.DhaddaSync;
    if (!sync || !sync.isPaired() || typeof sync.setLocalMany !== 'function') return Promise.resolve();
    return sync.setLocalMany([{ t: 'settings', id: 'insightLayout', data: { value: JSON.stringify(full) } }]);
  }

  /* The phone's own default (InsightCard order; the first eight, movers,
     loans and top merchants are on). Reset sends all of it. */
  var PHONE_ALL = ['summary', 'cashFlow', 'whereItWent', 'trend', 'movers', 'rhythm', 'loans', 'largest',
    'howYouPay', 'topNotes', 'topMerchants', 'weekday', 'incomeSources', 'personalBusiness', 'noSpend',
    'recurring', 'biggestDay', 'loanAgeing', 'events'];
  function phoneDefault() {
    return PHONE_ALL.map(function (id, i) { return { id: id, visible: i <= 7 || id === 'topMerchants' }; });
  }
  var editing = null; // {focus} while the Customize panel is open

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
        '<div><span>Per day</span><b class="n">' + money(a.spend / days) + '</b></div>' +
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
        '" width="' + (slot * 0.28).toFixed(1) + '" height="' + spendHeight.toFixed(1) + '" rx="4" fill="var(--accent)"' +
        (index === buckets.length - 1 ? '' : ' fill-opacity="0.5"') + '/>' +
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
      '<div class="leg"><span><i style="background:var(--accent)"></i>Spent</span><span><i class="income"></i>Earned</span></div></div>' +
      '<div class="plot">' + grid + '<svg class="cv" viewBox="0 0 800 240" preserveAspectRatio="none" aria-label="Spending and income, last six months">' +
      bars + '</svg>' + labels + '</div></section>';
  }

  /* ---------- Where it went: the phone's half ring and rows ---------- */

  /* With more than FOLD_ABOVE categories the first FOLD_TO show and the rest
     fold into one row and one grey slice (lib/screens/insights_screen.dart). */
  var FOLD_ABOVE = 6, FOLD_TO = 5;
  var REST = 'rest of the categories';
  /* The ring in viewBox units: centre, radii, gap, corner, smallest slice. */
  var RING = { w: 313, h: 166, cx: 156.5, cy: 160, out: 154, inner: 104, gap: 4, corner: 6, min: 7 * Math.PI / 180 };
  var DIM = 0.32;
  var ringModel = null; // {parts, total, range} of the card on screen

  function percent(value, total) {
    if (total <= 0) return '0%';
    var pct = value / total * 100;
    return pct > 0 && pct < 1 ? '<1%' : Math.round(pct) + '%';
  }

  /* Sweeps (radians, summing to pi): proportional, none thinner than the
     smallest; the larger ones give up the room. */
  function sweeps(values) {
    var small = values.map(function () { return false; });
    for (;;) {
      var fixed = 0, rest = 0, changed = false;
      values.forEach(function (v, i) { if (small[i]) fixed += RING.min; else rest += v; });
      var room = Math.max(0, Math.PI - fixed);
      values.forEach(function (v, i) {
        if (!small[i] && rest > 0 && v / rest * room < RING.min) { small[i] = true; changed = true; }
      });
      if (!changed) {
        return values.map(function (v, i) { return small[i] ? RING.min : (rest > 0 ? v / rest * room : 0); });
      }
    }
  }

  function slicePath(from, to, first, last) {
    var R = RING.out, r = RING.inner, g = RING.gap;
    function P(rad, a) {
      return (RING.cx + rad * Math.cos(a)).toFixed(2) + ' ' + (RING.cy + rad * Math.sin(a)).toFixed(2);
    }
    // Half the gap as an angle at each radius keeps the two sides parallel.
    var o0 = from + (first ? 0 : g / 2 / R), o1 = to - (last ? 0 : g / 2 / R);
    var i0 = from + (first ? 0 : g / 2 / r), i1 = to - (last ? 0 : g / 2 / r);
    if (i1 <= i0 || o1 <= o0) return '';
    var c = Math.min(RING.corner, (i1 - i0) * r / 2.2);
    return 'M' + P(R - c, o0) + ' Q' + P(R, o0) + ' ' + P(R, o0 + c / R) +
      ' A' + R + ' ' + R + ' 0 0 1 ' + P(R, o1 - c / R) + ' Q' + P(R, o1) + ' ' + P(R - c, o1) +
      ' L' + P(r + c, i1) + ' Q' + P(r, i1) + ' ' + P(r, i1 - c / r) +
      ' A' + r + ' ' + r + ' 0 0 0 ' + P(r, i0 + c / r) + ' Q' + P(r, i0) + ' ' + P(r + c, i0) + ' Z';
  }

  /* The figures inside the ring: the total and its dates, or the picked part.
     model: {parts, total, range}; picked: a part's id or null. Home passes its
     own; this page uses the card on screen. */
  function centreHtml(model, picked) {
    model = model || ringModel;
    if (picked === undefined) picked = state.slice;
    var part = null;
    model.parts.forEach(function (p) { if (p.id === picked) part = p; });
    var name = part ? part.name : 'Spent';
    var amount = money(part ? part.value : model.total);
    var caption = part ? percent(part.value, model.total) + ' of spending' : model.range;
    if (name.length > 22) name = name.slice(0, 21) + '\u2026';
    // A long figure shrinks to stay inside the ring.
    var size = Math.min(28, Math.floor(300 / Math.max(1, String(amount).length)));
    return '<text class="nm" x="' + RING.cx + '" y="104">' + esc(name) + '</text>' +
      '<text class="tot n" x="' + RING.cx + '" y="136" style="font-size:' + size + 'px">' + amount + '</text>' +
      '<text class="sub" x="' + RING.cx + '" y="156">' + esc(caption) + '</text>';
  }

  function arcHtml(model, picked) {
    model = model || ringModel;
    if (picked === undefined) picked = state.slice;
    var spans = sweeps(model.parts.map(function (p) { return p.value; }));
    var at = Math.PI, defs = '', paths = '';
    model.parts.forEach(function (p, i) {
      var from = at;
      at += spans[i];
      var d = slicePath(from, at, i === 0, i === model.parts.length - 1);
      if (!d) return;
      defs += '<linearGradient id="ins-shade-' + i + '" x1="0" y1="0" x2="0" y2="1">' +
        '<stop offset="0" style="stop-color:color-mix(in srgb,' + p.color + ' 90%,#fff)"/>' +
        '<stop offset="1" style="stop-color:color-mix(in srgb,' + p.color + ' 68%,var(--surface))"/></linearGradient>';
      paths += '<path data-slice="' + esc(p.id) + '" d="' + d + '" fill="url(#ins-shade-' + i + ')" style="stroke:color-mix(in srgb,' +
        p.color + ' 72%,#fff);opacity:' + (picked === null || picked === p.id ? 1 : DIM) + '"/>';
    });
    return '<svg class="ins-arc" viewBox="0 0 ' + RING.w + ' ' + RING.h + '"><defs>' + defs + '</defs>' + paths +
      '<g class="ins-centre">' + centreHtml(model, picked) + '</g></svg>';
  }

  /* The same ring for Home's "By category" card (pages/home.js). */
  window.DhaddaRing = { arc: arcHtml, centre: centreHtml, DIM: DIM };

  /* Fades the other slices and swaps the centre without redrawing the page. */
  function pickSlice(screen, id) {
    state.slice = state.slice === id ? null : id;
    Array.prototype.forEach.call(screen.querySelectorAll('[data-slice]'), function (path) {
      path.style.opacity = state.slice === null || state.slice === path.getAttribute('data-slice') ? 1 : DIM;
    });
    var centre = screen.querySelector('.ins-centre');
    if (centre) centre.innerHTML = centreHtml();
  }

  /* "Dec 1 – 25": the period's days, up to today while it is still open. */
  function rangeLabel(a, from, to) {
    var last = to - 1;
    var now = Date.now();
    if (now >= from && now < last) last = a.rows.length ? Math.max(now, a.rows[0].date) : now;
    return Cal.dayRange(from, last);
  }

  /* A category against the previous period, or nothing to compare with. */
  function changeText(id, value, previous) {
    if (!(previous.spend > 0)) return '';
    var was = previous.byCat[id] || 0;
    var month = state.period === 'month';
    var than = month ? 'last month' : 'the previous period';
    if (was <= 0) return month ? 'New this month' : 'New';
    var pct = Math.round((value - was) / was * 100);
    if (pct === 0) return 'Same as ' + than;
    return (pct > 0 ? '\u2191 ' : '\u2193 ') + Math.abs(pct) + '% vs ' + than;
  }

  function figuresHtml(value, total) {
    return '<div class="ins-end"><b class="n">' + money(value) + '</b><small class="n">' + percent(value, total) + '</small></div>';
  }

  function categoryHtml(a, previous, from, to) {
    var slices = Object.keys(a.byCat).map(function (id) {
      var cat = S.catOf(id);
      return { id: id, value: a.byCat[id], cat: cat, name: cat.name, color: S.colorOf('categories', id, cat) };
    }).sort(function (x, y) { return y.value - x.value; });
    if (!slices.length) {
      ringModel = null;
      return '<section class="card pad span-4"><div class="ch"><h2>Where it went</h2></div><div class="empty">No spending</div></section>';
    }
    var total = slices.reduce(function (sum, item) { return sum + item.value; }, 0);
    var folds = slices.length > FOLD_ABOVE;
    var shown = folds ? slices.slice(0, FOLD_TO) : slices;
    var rest = folds ? slices.slice(FOLD_TO) : [];
    var restTotal = rest.reduce(function (sum, item) { return sum + item.value; }, 0);
    var parts = shown.slice();
    if (folds) parts.push({ id: REST, value: restTotal, name: rest.length + ' more', color: 'var(--text-2)' });
    if (!parts.some(function (p) { return p.id === state.slice; })) state.slice = null;
    ringModel = { parts: parts, total: total, range: rangeLabel(a, from, to) };

    function row(item) {
      var change = changeText(item.id, item.value, previous);
      return '<div class="ins-part" tabindex="0" role="button" data-ins-cat="' + esc(item.id) +
        '" aria-label="' + esc(item.name) + ' details">' +
        '<div class="ins-top">' + glyphTile('categories', item.id, item.cat, 40) +
        '<div class="t"><b>' + esc(item.name) + '</b>' + (change ? '<small>' + esc(change) + '</small>' : '') + '</div>' +
        figuresHtml(item.value, total) + '</div>' +
        '<div class="ins-line"><i style="width:' + (item.value / total * 100).toFixed(2) +
        '%;background:color-mix(in srgb,' + item.color + ' 68%,var(--surface))"></i></div></div>';
    }
    var rows = shown.map(row).join('');
    if (folds && !state.more) {
      rows += '<button type="button" class="ins-more" data-ins-more>' +
        '<span class="ins-stack" aria-hidden="true">' + rest.slice(0, 3).map(function (item) {
          return '<span>' + window.glyphHtml('categories', item.id, 17, item.name) + '</span>';
        }).join('') + '</span>' +
        '<b class="t">' + rest.length + ' more categories</b>' + figuresHtml(restTotal, total) + '</button>';
    } else {
      rows += rest.map(row).join('');
    }
    return '<section class="card pad span-4"><div class="ch"><h2>Where it went</h2></div>' +
      arcHtml() + '<div class="ins-parts">' + rows + '</div></section>';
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
        return '<div class="row"><div class="t"><b>' + Cal.dayShort(day.date) + '</b></div>' +
          '<span class="v n">' + money(day.value) + '</span></div>';
      }).join('') + '</section>';
  }

  function loansHtml(a) {
    return '<section class="card pad span-4"><div class="ch"><h2>Money on loan</h2><span class="cap">Now</span></div>' +
      '<div class="row"><div class="t"><b>To receive</b></div><span class="v n">' + money(a.toReceive) + '</span></div>' +
      '<div class="row"><div class="t"><b>To pay back</b></div><span class="v n">' + money(a.toReturn) + '</span></div></section>';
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

  /* ---------- Edit insights (lib/screens/edit_insights_screen.dart) ---------- */

  function editBody() {
    var web = webLayout();
    var rows = web.map(function (row, i) {
      var card = CARDS.filter(function (c) { return c.id === row.id; })[0];
      return '<div class="row mg-row le-row" draggable="true" data-i="' + i + '">' +
        window.dhaddaListEdit.moveHtml(i, web.length, card.title, 'ie-move') +
        '<div class="t"><b>' + esc(card.title) + '</b><small>' + esc(card.hint) + '</small></div>' +
        window.dhaddaListEdit.switchHtml(row.visible, card.title, 'data-pn="ie-switch" data-i="' + i + '"') + '</div>';
    }).join('');
    return '<p class="le-note" style="margin:0 0 12px">Drag to reorder</p>' +
      '<div class="le-list">' + rows + '</div>' +
      '<p class="le-note">Cards that only the phone has (cash flow, trend, movers and more) are set on the phone. Top days is shown here only.</p>' +
      '<div class="le-acts"><button type="button" class="btn" data-pn="ie-reset">' + icon('restart', 18) + 'Reset to default</button></div>';
  }

  function openEdit() {
    var P = window.dhaddaPanel, L = window.dhaddaListEdit;
    // The page and this list redraw when the saved layout comes back (renderInsights).
    function apply(web, focus) { editing.focus = focus || null; saveLayout(mergedLayout(web)); }
    editing = { focus: null };
    P.open({
      title: 'Edit insights', html: editBody(), onClose: function () { editing = null; },
      onAction: function (act, el) {
        var web = webLayout();
        var i = Number(el.getAttribute('data-i'));
        if (act === 'ie-switch') {
          web[i] = { id: web[i].id, visible: !web[i].visible };
          apply(web, '[data-pn="ie-switch"][data-i="' + i + '"]');
        } else if (act === 'ie-move') {
          var to = i + Number(el.getAttribute('data-dir'));
          if (to < 0 || to >= web.length) return;
          var dir = el.getAttribute('data-dir');
          apply(L.moved(web, i, to), '.le-mv [data-i="' + to + '"][data-dir="' + dir + '"]');
        } else if (act === 'ie-reset') {
          // The phone's resetInsightLayout: its own default for every card.
          editing.focus = null;
          saveLayout(phoneDefault());
          window.dhaddaToast.show({ text: 'Insights reset to default.' });
        }
      }
    });
    L.bindDrag(P.el(), function (from, to) { apply(L.moved(webLayout(), from, to)); });
  }

  function renderInsights(screen) {
    bind(screen);
    var data = S.load();
    if (editing && window.dhaddaPanel.isOpen()) {
      window.dhaddaPanel.setBody(editBody());
      var again = editing.focus && window.dhaddaPanel.el().querySelector(editing.focus);
      if (again && !again.disabled) again.focus();
      editing.focus = null;
    }
    if (!data.loaded) {
      screen.innerHTML = '<div class="page"><div class="head"><h1>Insights</h1></div><div class="g"><section class="card pad span-12"><div class="skeleton" style="height:200px"></div></section></div></div>';
      return;
    }
    var range = bounds(0);
    var previousRange = bounds(1);
    var a = S.analytics(range[0], range[1], null);
    var previous = S.analytics(previousRange[0], previousRange[1], null);
    screen.innerHTML = '<div class="page">' +
      '<div class="head"><h1>Insights</h1><div class="ctl">' +
        '<button type="button" class="edit-pill" data-act="edit-insights">' + icon('edit', 18) + 'Edit insights</button></div></div>' +
      '<div class="seg page-tabs">' + PERIODS.map(function (p) {
        return '<button type="button" data-period="' + p.id + '"' +
          (p.id === state.period ? ' class="on"' : '') + '>' + p.label + '</button>';
      }).join('') + '</div>' +
      '<div class="g dense">' + webLayout().filter(function (row) { return row.visible; }).map(function (row) {
        if (row.id === 'summary') return summaryHtml(a, previous, range[0], range[1]);
        if (row.id === 'rhythm') return trendHtml();
        if (row.id === 'whereItWent') return categoryHtml(a, previous, range[0], range[1]);
        return loansHtml(a);
      }).join('') + topDaysHtml(a) + '</div></div>';
  }

  function bind(screen) {
    if (screen.__insightsBound) return;
    screen.__insightsBound = true;
    screen.addEventListener('keydown', function (event) {
      var row = event.target.closest && event.target.closest('[data-ins-cat]');
      if (row && (event.key === 'Enter' || event.key === ' ')) { event.preventDefault(); openCategory(row.getAttribute('data-ins-cat')); }
    });
    screen.addEventListener('click', function (event) {
      if (event.target.closest('[data-act="edit-insights"]')) { openEdit(); return; }
      var slice = event.target.closest('[data-slice]');
      if (slice && screen.contains(slice)) { pickSlice(screen, slice.getAttribute('data-slice')); return; }
      if (event.target.closest('[data-ins-more]')) { state.more = true; renderInsights(screen); return; }
      var row = event.target.closest('[data-ins-cat]');
      if (row && screen.contains(row)) { openCategory(row.getAttribute('data-ins-cat')); return; }
      var target = event.target.closest('[data-period]');
      if (!target || !screen.contains(target)) return;
      state.period = target.getAttribute('data-period');
      state.slice = null;
      state.more = false;
      renderInsights(screen);
    });
  }

  window.dhaddaRouter.register('insights', renderInsights);
})();
