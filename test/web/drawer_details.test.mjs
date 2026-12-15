// Add drawer Details card: time, merchant and the top-bar + target.
// Run: node test/web/drawer_details.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const plain = (value) => JSON.parse(JSON.stringify(value));

function load(path, extra) {
  const src = readFileSync(fileURLToPath(new URL(path, import.meta.url)), 'utf8');
  const window = Object.assign({ DhaddaStats: { KEYS: {} }, BsDate: {}, addEventListener() {} }, extra);
  vm.runInNewContext(src, {
    window, document: { readyState: 'loading', addEventListener() {} }, localStorage: {}, CustomEvent: class {}
  });
  return window;
}
const D = load('../../webapp/js/drawer.js').dhaddaDrawer;

// 12-hour clock, as the phone's TimeOfDay.format.
assert.equal(D.formatTime12(20, 40), '8:40 PM');
assert.equal(D.formatTime12(0, 5), '12:05 AM');
assert.equal(D.formatTime12(12, 0), '12:00 PM');
assert.equal(D.formatTime12(9, 7), '9:07 AM');

// Day + hour + minute, seconds zero; an unchanged edit keeps the stored time.
const day = new Date(2026, 11, 10).getTime();
assert.equal(D.combineDateTime(day, 20, 40, null), new Date(2026, 11, 10, 20, 40).getTime());
const stored = new Date(2026, 11, 10, 20, 40, 33, 5).getTime();
assert.equal(D.combineDateTime(day, 20, 40, stored), stored);
assert.equal(D.combineDateTime(day, 20, 41, stored), new Date(2026, 11, 10, 20, 41).getTime());
assert.equal(D.combineDateTime(new Date(2026, 11, 9).getTime(), 20, 40, stored),
  new Date(2026, 11, 9, 20, 40).getTime());

// Merchants: newest spelling, case-insensitive, most recent first.
const rows = [
  { merchant: 'Bhat-Bhateni', date: 100, type: 'expense' },
  { merchant: 'bhat-bhateni ', date: 300, type: 'expense' },
  { merchant: 'Daraz', date: 200, type: 'expense' },
  { merchant: '', date: 400, type: 'expense' },
  { date: 500, type: 'income' }
];
const list = D.merchantList(rows);
assert.deepEqual(plain(list.map((m) => m.name)), ['bhat-bhateni', 'Daraz']);
assert.equal(list[0].useCount, 2);
assert.deepEqual(plain(D.merchantSuggestions(list, '').map((m) => m.name)), ['bhat-bhateni', 'Daraz']);
assert.deepEqual(plain(D.merchantSuggestions(list, 'DA').map((m) => m.name)), ['Daraz']);
assert.deepEqual(plain(D.merchantSuggestions(list, 'ni').map((m) => m.name)), ['bhat-bhateni']); // substring
assert.deepEqual(plain(D.merchantSuggestions(list, 'zzz')), []);
// Typed text is trimmed and reuses an existing name as it is spelled.
assert.equal(D.canonicalMerchant('  DARAZ ', list), 'Daraz');
assert.equal(D.canonicalMerchant(' New Shop ', list), 'New Shop');
assert.equal(D.canonicalMerchant('   ', list), '');

// Top-bar + target per page (main.dart _openAdd, lent_screen.dart _applySectionAdd).
const T = load('../../webapp/js/shell.js').dhaddaShell.addTarget;
for (const route of ['home', 'history', 'insights']) {
  assert.deepEqual(plain(T(route, 'loans')), { action: 'entry', label: 'Add' });
}
assert.deepEqual(plain(T('ledger', 'loans')), { action: 'loan', label: 'Add loan' });
assert.deepEqual(plain(T('ledger', 'events')), { action: 'event', label: 'New event' });
assert.deepEqual(plain(T('ledger', 'groups')), { action: 'groups', label: 'New group' });
console.log('drawer details tests passed');
