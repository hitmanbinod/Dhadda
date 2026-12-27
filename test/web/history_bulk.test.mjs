// History selection bar: Change account.
// Run: node test/web/history_bulk.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const read = (path) => readFileSync(fileURLToPath(new URL(path, import.meta.url)), 'utf8');
const txns = {
  a: { id: 'a', type: 'expense', amount: 160, categoryId: 'food', ledgerId: 'ledger_personal', accountId: 'acct_bank', projectId: 'p1', date: 1 },
  b: { id: 'b', type: 'income', amount: 500, categoryId: 'salary', ledgerId: 'ledger_shop', date: 2 }
};
let menu = null;
const pushed = [];
const noop = () => {};
const window = {
  addEventListener: noop, matchMedia: () => ({ matches: true, addEventListener: noop }),
  DhaddaStats: {
    load: () => ({ loaded: false, cats: [], projects: [] }), txnById: (id) => txns[id],
    accounts: () => [{ id: null, name: 'All accounts' }, { id: 'ledger_personal', name: 'Personal' }, { id: 'ledger_shop', name: 'Shop' }]
  },
  dhaddaMenu: { open: (anchor, items, pick) => { menu = { items, pick }; } },
  dhaddaRouter: { register: (name, render) => { window.render = render; } }
};
const context = {
  window, document: { addEventListener: noop }, CustomEvent: class {}, localStorage: { getItem: () => null, setItem: noop },
  glyphHtml: () => '', glyphTile: () => '', icon: () => '', setTimeout, clearTimeout
};
vm.runInNewContext(read('../../webapp/js/write.js'), context);
window.dhaddaWrite.commit = (rows) => { pushed.push(rows); return Promise.resolve(1); };
vm.runInNewContext(read('../../webapp/js/pages/history.js'), context);

let click = null;
const screen = {
  addEventListener: (type, fn) => { if (type === 'click') click = fn; },
  contains: () => true, querySelector: () => null, querySelectorAll: () => []
};
window.render(screen);
const press = (what) => click({
  target: { closest: (q) => (q === '[data-bar]' ? { getAttribute: () => what } : null) },
  stopPropagation: noop, preventDefault: noop
});

const state = window.dhaddaHistory.state;
state.sel.add('a');
state.sel.add('b');
press('account');
// "All accounts" is a filter, never a place to move entries to.
assert.deepEqual(Array.from(menu.items, (i) => i.label), ['Personal', 'Shop']);
menu.pick('ledger_shop');

// One push; only whose book it is changes, not how it was paid.
assert.equal(pushed.length, 1);
const [a, b] = JSON.parse(JSON.stringify(pushed[0]));
assert.equal(a.data.ledgerId, 'ledger_shop');
assert.equal(b.data.ledgerId, 'ledger_shop');
const before = JSON.parse(JSON.stringify(window.dhaddaWrite.txnData(txns.a)));
assert.deepEqual(a.data, { ...before, ledgerId: 'ledger_shop' });
assert.equal(state.sel.size, 0);
console.log('history_bulk ok');
