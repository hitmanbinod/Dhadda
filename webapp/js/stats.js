/* The computer's in-memory copy of the phone's data, plus the aggregation
   helpers every page shares. Nothing is stored in the browser: pairing.js
   hands each snapshot to setData(). Everything derived (sorted entries,
   category lookup, range totals) is computed once per data version. */
(function () {
  'use strict';

  var MODE_LABEL = { bank: 'Bank', cash: 'Cash', card: 'Card', ewallet: 'E-wallet' };
  var EMPTY_GLYPHS = { categories: {}, accounts: {}, events: {}, ui: {}, nav: {}, pick: {}, payment: {} };
  /* What this computer just wrote (an edited category, a new account), drawn
     until the phone sends its own glyphs again; cleared when it does. */
  var overlay = { categories: {}, accounts: {}, events: {} };
  var lastGlyphRaw = null;
  var baseGlyphs = EMPTY_GLYPHS;

  var store = {
    version: 0, loaded: false, txns: [], cats: [], loans: [], projects: [], accts: [],
    meta: {}, ledgers: [], glyphs: EMPTY_GLYPHS
  };
  var memo = { version: -1 };

  function parseJson(value) {
    if (value && typeof value === 'object') return value;
    try { return JSON.parse(value); } catch (err) { return null; }
  }

  /* One snapshot from DhaddaSync.getAll(): {categories, transactions, loans,
     projects, settings:[{id, value}]}. */
  function setData(out) {
    var meta = {}, ledgers = [], glyphs = baseGlyphs;
    (out.settings || []).forEach(function (row) {
      if (row.id === 'glyphs') {
        var raw = typeof row.value === 'string' ? row.value : JSON.stringify(row.value);
        if (raw !== lastGlyphRaw) {
          lastGlyphRaw = raw;
          overlay = { categories: {}, accounts: {}, events: {} };
        }
        var parsed = parseJson(row.value);
        if (parsed) {
          baseGlyphs = {
            categories: parsed.categories || {}, accounts: parsed.accounts || {},
            events: parsed.events || {}, ui: parsed.ui || {}, nav: (parsed.ui && parsed.ui.nav) || {},
            pick: parsed.pick || {}, payment: parsed.payment || {}
          };
          glyphs = baseGlyphs;
        }
      } else if (row.id === 'accounts') {
        ledgers = Array.isArray(row.value) ? row.value : [];
      } else meta[row.id] = row.value;
    });
    // The phone also sends each account as a record; those carry a local
    // change at once, the settings row only follows the phone's echo.
    if (out.ledgers && out.ledgers.length) ledgers = out.ledgers;
    // Categories keep the order the phone saved (sortOrder), whatever order
    // the rows arrived in; 'other' is last there.
    var cats = (out.categories || []).slice();
    cats.sort(function (a, b) {
      var x = a.id === 'other' ? 2e9 : typeof a.sortOrder === 'number' ? a.sortOrder : 1e9;
      var y = b.id === 'other' ? 2e9 : typeof b.sortOrder === 'number' ? b.sortOrder : 1e9;
      return x - y;
    });
    if (typeof window !== 'undefined' && window.setCurrencySymbol) window.setCurrencySymbol(meta.currencySymbol);
    store = {
      version: store.version + 1, loaded: true,
      txns: out.transactions || [], cats: cats, accts: out.accts || [],
      loans: out.loans || [], projects: out.projects || [],
      meta: meta, ledgers: ledgers, glyphs: withOverlay(glyphs)
    };
  }

  function withOverlay(base) {
    var merged = Object.assign({}, base);
    ['categories', 'accounts', 'events'].forEach(function (kind) {
      merged[kind] = Object.assign({}, base[kind], overlay[kind]);
    });
    return merged;
  }

  /* Draw a record this computer just wrote before the phone's glyphs catch up. */
  function setGlyph(kind, id, glyph) {
    if (!overlay[kind]) return;
    overlay[kind][id] = glyph;
    store = Object.assign({}, store, { glyphs: withOverlay(baseGlyphs), version: store.version + 1 });
  }

  /* The drawer edits entries locally before the phone echoes them back. */
  function setTxns(rows) {
    store = Object.assign({}, store, { txns: rows, version: store.version + 1 });
  }

  function load() { return store; }

  /* ---- memoised per data version ---- */
  function derived() {
    if (memo.version === store.version) return memo;
    var sorted = store.txns.slice().sort(function (a, b) { return b.date - a.date; });
    var catById = Object.create(null);
    store.cats.forEach(function (c) { catById[c.id] = c; });
    memo = {
      version: store.version, sorted: sorted, catById: catById,
      other: catById.other || { id: 'other', name: 'Other', color: 0xFF607D8B, type: 'expense' },
      ranges: Object.create(null), keys: null
    };
    return memo;
  }

  /* One entry by id (index built on first use for each data version). */
  function txnById(id) {
    var d = derived();
    if (!d.byId) {
      d.byId = new Map();
      for (var i = 0; i < store.txns.length; i++) d.byId.set(store.txns[i].id, store.txns[i]);
    }
    return d.byId.get(id) || null;
  }

  function catOf(id) {
    var d = derived();
    return d.catById[id] || d.other;
  }

  /* Index range [start, end) of the newest-first list with from <= date < to. */
  function bounds(from, to) {
    var sorted = derived().sorted;
    function firstBelow(limit) {
      var lo = 0, hi = sorted.length;
      while (lo < hi) {
        var mid = (lo + hi) >> 1;
        if (sorted[mid].date < limit) hi = mid; else lo = mid + 1;
      }
      return lo;
    }
    return [firstBelow(to), firstBelow(from)];
  }

  function txnsIn(from, to, ledgerId) {
    var range = bounds(from, to);
    var rows = derived().sorted.slice(range[0], range[1]);
    return ledgerId ? rows.filter(function (t) { return t.ledgerId === ledgerId; }) : rows;
  }

  function loanPending(loan) {
    var repaid = (loan.repayments || []).reduce(function (s, r) { return s + (r.amount || 0); }, 0);
    var topups = (loan.topups || []).reduce(function (s, r) { return s + (r.amount || 0); }, 0);
    return (loan.lent || 0) + topups - repaid;
  }

  function analytics(from, to, ledgerId) {
    var d = derived();
    var key = from + '|' + to + '|' + (ledgerId || '');
    if (d.ranges[key]) return d.ranges[key];
    var result = {
      spend: 0, income: 0, balance: 0, byCat: {}, byMode: {},
      toReceive: 0, toReturn: 0, count: 0, incomeCount: 0, rows: []
    };
    var rows = txnsIn(from, to, ledgerId);
    result.rows = rows;
    for (var i = 0; i < rows.length; i++) {
      var t = rows[i];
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
    }
    store.loans.forEach(function (l) {
      if (ledgerId && l.ledgerId !== ledgerId) return;
      var pending = loanPending(l);
      if ((l.kind || 'lent') === 'lent') result.toReceive += pending;
      else result.toReturn += pending;
    });
    result.balance = result.income - result.spend;
    d.ranges[key] = result;
    return result;
  }

  /* Lower-cased "note category payment type" per entry, built once per data
     version so typing in the History search is a string scan. */
  function searchKeys() {
    var d = derived();
    if (d.keys) return d.keys;
    var keys = new Array(d.sorted.length);
    for (var i = 0; i < d.sorted.length; i++) {
      var t = d.sorted[i];
      var cat = d.catById[t.categoryId] || d.other;
      keys[i] = ((t.note || '') + ' ' + cat.name + ' ' + (MODE_LABEL[t.mode] || t.mode || '') + ' ' + (t.type || '')).toLowerCase();
    }
    d.keys = keys;
    return keys;
  }

  function accounts() {
    var list = store.ledgers.slice().sort(function (a, b) { return (a.sortOrder || 0) - (b.sortOrder || 0); });
    return [{ id: null, name: 'All accounts' }].concat(list.map(function (l) {
      return { id: l.id, name: l.name || l.id, record: l };
    }));
  }
  /* Payment method name (Cash, Bank, ...) for an entry, as the phone's CSV and lists name it. */
  function paymentName(t) {
    var id = t.accountId || ({ bank: 'acct_bank', card: 'acct_card', ewallet: 'acct_ewallet' }[t.mode] || 'acct_cash');
    var found = store.accts.filter(function (a) { return a.id === id; })[0];
    return found && found.name ? found.name : (MODE_LABEL[t.mode] || 'Cash');
  }
  function ledgerName(id) {
    var found = store.ledgers.filter(function (l) { return l.id === id; })[0];
    return found ? found.name : (id || 'All accounts');
  }

  function hex(argb) {
    return '#' + ((argb >>> 0) & 0xFFFFFF).toString(16).padStart(6, '0').toUpperCase();
  }
  /* The tile colour the phone shows (glyphs), else the stored colour. */
  function colorOf(kind, id, record) {
    var g = store.glyphs[kind] && store.glyphs[kind][id];
    var argb = g && typeof g.color === 'number' ? g.color : (record && record.color);
    return typeof argb === 'number' ? hex(argb) : '#607D8B';
  }

  /* Drawer shows the BS day it edits; kept for it. */
  function formatBsDay(ms) {
    var bs = window.BsDate.adToBs(new Date(ms));
    return window.BsDate.weekdayShort(new Date(ms)) + ' ' + bs.day + ' ' + window.BsDate.monthName(bs.month);
  }

  window.DhaddaStats = {
    MODE_LABEL: MODE_LABEL, setData: setData, setTxns: setTxns, load: load,
    derived: derived, txnById: txnById, catOf: catOf, bounds: bounds, txnsIn: txnsIn,
    loanPending: loanPending, analytics: analytics, searchKeys: searchKeys,
    accounts: accounts, ledgerName: ledgerName, paymentName: paymentName, colorOf: colorOf, hex: hex, setGlyph: setGlyph,
    formatBsDay: formatBsDay
  };
})();
