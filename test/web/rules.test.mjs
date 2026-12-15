// The web's Auto-category rule matching (webapp/js/rules.js) must pick the
// same rule as the phone's matchCategoryRule (test/category_rules_test.dart).
// Run: node test/web/rules.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const src = readFileSync(
  fileURLToPath(new URL('../../webapp/js/rules.js', import.meta.url)), 'utf8');
const window = { DhaddaStats: { load: () => ({ meta: {}, cats: [] }) } };
vm.runInNewContext(src, { window });
const R = window.dhaddaRules;

const cats = ['food', 'travel', 'other'].map((id) => ({ id }));
const rule = (id, text, categoryId, type = 'any', enabled = true) => ({ id, text, categoryId, type, enabled });
const match = (rules, note, type = 'expense', valid = cats) => {
  const r = R.match(note, type, valid, rules);
  return r ? r.categoryId : null;
};

// first enabled rule wins, order matters
const rules = [rule('1', 'momo', 'food'), rule('2', 'momo', 'travel'), rule('3', 'momo', 'other', 'any', false)];
assert.equal(match(rules, 'Momo'), 'food');
assert.equal(match([rule('2', 'momo', 'travel'), rule('1', 'momo', 'food')], 'momo'), 'travel');
assert.equal(match([rule('1', 'momo', 'food', 'any', false), rules[1]], 'momo'), 'travel');

// case, inner whitespace and substring matching
const one = [rule('1', 'momo', 'food')];
assert.equal(match(one, '  MOMO  '), 'food');
assert.equal(match(one, 'momo   special'), 'food');
assert.equal(match(one, 'extraMomodinner'), 'food');
assert.equal(match(one, 'mom'), null);

// type filter and empty / one-character notes
const typed = [rule('1', 'momo', 'food', 'expense'), rule('2', 'salary', 'other', 'income')];
assert.equal(match(typed, 'momo', 'expense'), 'food');
assert.equal(match(typed, 'momo', 'income'), null);
assert.equal(match(typed, 'salary', 'income'), 'other');
assert.equal(match(typed, 'a'), null);
assert.equal(match(typed, ''), null);
assert.equal(match([rule('x', 'a', 'food')], 'abc'), null);

// a deleted category disables the rule; a renamed one (same id) still matches
assert.equal(match([rule('1', 'momo', 'travel')], 'momo', 'expense', [{ id: 'food' }]), null);
assert.equal(match([rule('1', 'momo', 'travel')], 'momo', 'expense', [{ id: 'travel' }]), 'travel');

// normalizeRuleText
assert.equal(R.normalize('  Pathao   Ride '), 'pathao ride');

console.log('rules: all assertions passed');
