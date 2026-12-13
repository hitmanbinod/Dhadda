/* Home card layout: {id, span, hidden}[]. Persisted under
   dhadda.homeLayout.v1 so a later sync task can replace it via setLayout(). */
(function () {
  'use strict';

  var KEY = 'dhadda.homeLayout.v1';
  var IDS = ['summary', 'pace', 'category', 'recent', 'payment', 'lent'];
  var SPANS = {
    summary: [12], pace: [8, 12], category: [4, 6], recent: [6, 8, 12],
    payment: [4, 6], lent: [4, 6]
  };
  var TITLES = {
    summary: 'Summary', pace: 'Spending pace', category: 'By category',
    recent: 'Recent', payment: 'Payment', lent: 'Lent out'
  };
  var HINTS = {
    summary: 'Balance, spent, income, lent out',
    pace: 'Chart',
    category: 'List',
    recent: 'List',
    payment: 'Bank, cash, card, e-wallet',
    lent: 'One line, or a card when people owe you'
  };
  /* Order and spans from design/Main.dc.html. */
  var DEFAULT = [
    { id: 'summary', span: 12, hidden: false },
    { id: 'pace', span: 8, hidden: false },
    { id: 'category', span: 4, hidden: false },
    { id: 'recent', span: 8, hidden: false },
    { id: 'payment', span: 4, hidden: false },
    { id: 'lent', span: 4, hidden: false }
  ];

  function defaultLayout() {
    return DEFAULT.map(function (row) { return { id: row.id, span: row.span, hidden: row.hidden }; });
  }

  function normalize(input) {
    var seen = {}, result = [];
    (Array.isArray(input) ? input : []).forEach(function (row) {
      if (!row || IDS.indexOf(row.id) < 0 || seen[row.id]) return;
      seen[row.id] = true;
      var base = DEFAULT.find(function (item) { return item.id === row.id; });
      var span = SPANS[row.id].indexOf(Number(row.span)) >= 0 ? Number(row.span) : base.span;
      result.push({ id: row.id, span: span, hidden: row.hidden === true });
    });
    DEFAULT.forEach(function (row) {
      if (!seen[row.id]) result.push({ id: row.id, span: row.span, hidden: row.hidden });
    });
    return result;
  }

  function getLayout() {
    try {
      var raw = localStorage.getItem(KEY);
      return raw == null ? defaultLayout() : normalize(JSON.parse(raw));
    } catch (err) { return defaultLayout(); }
  }

  function setLayout(layout) {
    var next = normalize(layout);
    try { localStorage.setItem(KEY, JSON.stringify(next)); }
    catch (err) { /* storage is optional in preview */ }
    window.dispatchEvent(new CustomEvent('dhadda:layout-changed', { detail: { layout: next } }));
    return next;
  }

  function sizeLabel(span) {
    return span === 12 || span === 8 || span === 6 ? 'L' : span === 4 ? 'M' : 'S';
  }

  function move(layout, id, targetIndex) {
    var next = normalize(layout);
    var from = next.findIndex(function (row) { return row.id === id; });
    if (from < 0) return next;
    var row = next.splice(from, 1)[0];
    next.splice(Math.max(0, Math.min(next.length, targetIndex)), 0, row);
    return next;
  }

  window.dhaddaHomeLayout = {
    KEY: KEY, IDS: IDS, SPANS: SPANS, TITLES: TITLES, HINTS: HINTS, DEFAULT: DEFAULT,
    getLayout: getLayout, setLayout: setLayout, defaultLayout: defaultLayout,
    normalize: normalize, move: move, sizeLabel: sizeLabel
  };
})();
