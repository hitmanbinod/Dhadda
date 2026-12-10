// Web drawer edit helpers: decimal amounts and field-preserving edits.
// Run: node test/web/drawer_edit.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const src = readFileSync(
  fileURLToPath(new URL('../../webapp/js/drawer.js', import.meta.url)), 'utf8');
const window = {
  DhaddaStats: { KEYS: {} },
  BsDate: {},
  addEventListener() {},
};
vm.runInNewContext(src, { window, document: {}, localStorage: {}, CustomEvent: class {} });
const D = window.dhaddaDrawer;

// Amount: same rule as the phone's formatAmountInput.
assert.equal(D.cleanAmount('12.50'), '12.50');
assert.equal(D.cleanAmount(12.5), '12.5');
assert.equal(D.cleanAmount('1,234.567'), '1234.56');
assert.equal(D.cleanAmount('1.2.3'), '1.2');
assert.equal(D.cleanAmount('abc'), '');
assert.equal(D.cleanAmount('12.'), '12.');
assert.equal(D.parseAmount('12.50'), 12.5);
assert.equal(D.parseAmount(String(12.5)), 12.5); // edit round-trip
assert.equal(D.parseAmount('0.05'), 0.05);
assert.equal(D.parseAmount('0'), 0);
assert.equal(D.parseAmount(''), 0);

// Time of day: same day keeps the exact time; a new day keeps the clock time.
const original = new Date(2026, 11, 10, 14, 35, 12, 7).getTime();
assert.equal(D.withTimeOf(new Date(2026, 11, 10).getTime(), original), original);
assert.equal(D.withTimeOf(new Date(2026, 11, 8).getTime(), original),
  new Date(2026, 11, 8, 14, 35, 12, 7).getTime());

// Edit keeps fields the web form does not show.
const existing = {
  id: 't1', type: 'expense', amount: 12.5, categoryId: 'food', date: original,
  note: 'old', mode: 'card', accountId: 'pm_custom', projectId: 'p1',
  ledgerId: 'ledger_business', merchant: 'Bhatbhateni',
};
const edited = D.mergeEdit(existing, {
  type: 'expense', amount: 12.5, categoryId: 'food', date: original,
  note: 'new', mode: 'card',
});
assert.deepEqual(JSON.parse(JSON.stringify(edited)), { ...existing, note: 'new' });

// A changed Payment clears the stale payment-method id; Account stays.
const repaid = D.mergeEdit(existing, { ...existing, mode: 'cash' });
assert.equal(repaid.accountId, '');
assert.equal(repaid.ledgerId, 'ledger_business');
assert.equal(repaid.merchant, 'Bhatbhateni');

console.log('drawer_edit: all assertions passed');
