/* Small shared data/aggregation helpers for the standalone web UI.
   Reads the real expense_*_v1 localStorage keys written by the phone sync;
   no sample data is generated. Analytics mirrors app.js analytics() and
   loanPending() from docs/WEB_RECON.md. */
(function () {
  'use strict';

  var KEYS = {
    cats: 'expense_cats_v1', txns: 'expense_txns_v1', loans: 'expense_loans_v1',
    projects: 'expense_projects_v1', meta: 'expense_meta_v1'
  };

  /* lib/models.dart defaultCategories() — used only when storage is empty. */
  var DEFAULT_CATS = [
    { id: 'food', name: 'Food', color: 0xFFEF6C00 },
    { id: 'travel', name: 'Travel', color: 0xFF1565C0 },
    { id: 'fuel', name: 'Fuel', color: 0xFF795548 },
    { id: 'rent', name: 'Rent', color: 0xFF6A1B9A },
    { id: 'shopping', name: 'Shopping', color: 0xFFC2185B },
    { id: 'bills', name: 'Bills', color: 0xFF00838F },
    { id: 'health', name: 'Health', color: 0xFF2E7D32 },
    { id: 'other', name: 'Other', color: 0xFF607D8B }
  ];

  var CAT_ICON = {
    food: 'food', travel: 'travel', fuel: 'fuel', rent: 'rent',
    shopping: 'shopping', bills: 'bills', health: 'health', other: 'other'
  };
  var CODEPOINT_ICON = {
    58763: 'bills', 58765: 'shopping', 0xe1d4: 'insights', 0xe2dc: 'rent', 0xe8b0: 'other'
  };
  var MODE_LABEL = { bank: 'Bank', cash: 'Cash', card: 'Card', ewallet: 'E-wallet' };
  var BUILTIN_LEDGER = { ledger_personal: 'Personal', ledger_business: 'Business' };

  function read(key) {
    try {
      var raw = localStorage.getItem(key);
      return raw == null ? null : JSON.parse(raw);
    } catch (err) { return undefined; }
  }

  function load() {
    var rawTxns = read(KEYS.txns);
    var txns = read(KEYS.txns), cats = read(KEYS.cats), loans = read(KEYS.loans);
    var meta = read(KEYS.meta);
    return {
      txns: Array.isArray(txns) ? txns : [],
      cats: Array.isArray(cats) && cats.length ? cats : DEFAULT_CATS,
      loans: Array.isArray(loans) ? loans : [],
      meta: meta && typeof meta === 'object' ? meta : {},
      loaded: rawTxns !== undefined
    };
  }

  function colorOf(cat) {
    if (!cat) return '#607D8B';
    if (typeof cat.color === 'string') return cat.color;
    return '#' + ((cat.color >>> 0) & 0xFFFFFF).toString(16).padStart(6, '0').toUpperCase();
  }

  function iconOf(cat) {
    if (!cat) return 'other';
    return CAT_ICON[cat.id] || CODEPOINT_ICON[cat.icon] || 'other';
  }

  function catOf(cats, id) {
    return cats.find(function (c) { return c.id === id; }) || cats[cats.length - 1] || DEFAULT_CATS[7];
  }

  function loanPending(loan) {
    var repaid = (loan.repayments || []).reduce(function (s, r) { return s + (r.amount || 0); }, 0);
    var topups = (loan.topups || []).reduce(function (s, r) { return s + (r.amount || 0); }, 0);
    return (loan.lent || 0) + topups - repaid;
  }

  function shiftBs(year, month, delta) {
    var index = year * 12 + (month - 1) + delta;
    return { year: Math.floor(index / 12), month: ((index % 12) + 12) % 12 + 1 };
  }

  /* [from, to) epoch ms for a BS month or the N BS months ending with it. */
  function bsRange(year, month, months) {
    var count = months || 1;
    var start = window.BsDate.bsMonthStartAd(shiftBs(year, month, -(count - 1)).year,
      shiftBs(year, month, -(count - 1)).month).getTime();
    var next = shiftBs(year, month, 1);
    var end = window.BsDate.bsMonthStartAd(next.year, next.month).getTime();
    return [start, end];
  }

  function analytics(data, from, to, ledgerId) {
    var result = {
      spend: 0, income: 0, balance: 0, byCat: {}, byMode: {},
      toReceive: 0, toReturn: 0, count: 0, incomeCount: 0
    };
    data.txns.forEach(function (t) {
      if (t.date < from || t.date >= to) return;
      if (ledgerId && t.ledgerId !== ledgerId) return;
      result.count++;
      if (t.type === 'income') {
        result.income += t.amount || 0;
        result.incomeCount++;
      } else {
        result.spend += t.amount || 0;
        var cat = t.categoryId || 'other';
        result.byCat[cat] = (result.byCat[cat] || 0) + (t.amount || 0);
        var mode = t.mode || 'cash';
        result.byMode[mode] = (result.byMode[mode] || 0) + (t.amount || 0);
      }
    });
    data.loans.forEach(function (l) {
      if (ledgerId && l.ledgerId !== ledgerId) return;
      var pending = loanPending(l);
      if ((l.kind || 'lent') === 'lent') result.toReceive += pending;
      else result.toReturn += pending;
    });
    result.balance = result.income - result.spend;
    return result;
  }

  function accounts(data) {
    var stored = [];
    try {
      var rows = JSON.parse(localStorage.getItem('dhadda.accounts.v1') || '[]');
      if (Array.isArray(rows)) stored = rows;
    } catch (err) { /* fall back to ids seen in transactions */ }
    var names = {};
    stored.forEach(function (row) {
      if (row && row.id) names[row.id] = row.name || row.id;
    });
    var ids = Object.keys(names);
    data.txns.concat(data.loans).forEach(function (row) {
      if (row.ledgerId && ids.indexOf(row.ledgerId) < 0) ids.push(row.ledgerId);
    });
    return [{ id: null, name: 'All accounts' }].concat(ids.map(function (id) {
      return { id: id, name: names[id] || BUILTIN_LEDGER[id] || id };
    }));
  }

  function formatBsDay(ms) {
    var bs = window.BsDate.adToBs(new Date(ms));
    return window.BsDate.weekdayShort(new Date(ms)) + ' ' + bs.day + ' ' + window.BsDate.monthName(bs.month);
  }

  function monthTitle(year, month) {
    return window.BsDate.monthName(month) + ' ' + year;
  }

  window.DhaddaStats = {
    KEYS: KEYS, DEFAULT_CATS: DEFAULT_CATS, MODE_LABEL: MODE_LABEL,
    load: load, colorOf: colorOf, iconOf: iconOf, catOf: catOf,
    loanPending: loanPending, shiftBs: shiftBs, bsRange: bsRange,
    analytics: analytics, accounts: accounts, formatBsDay: formatBsDay, monthTitle: monthTitle
  };
})();
