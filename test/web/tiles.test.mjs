// The shared choice tile (webapp/js/tiles.js): markup, pressed state, sub text.
// Run: node test/web/tiles.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const src = readFileSync(
  fileURLToPath(new URL('../../webapp/js/tiles.js', import.meta.url)), 'utf8');
const window = { icon: (name) => `<i>${name}</i>`, DhaddaStats: {}, addEventListener() {} };
vm.runInNewContext(src, { window, requestAnimationFrame() {} });
const T = window.dhaddaTiles;

const food = { id: 'food', label: 'Food <b>', glyph: 'G', color: '#FF9800', selected: true, group: 'expense' };
const other = { id: 'other', label: 'Other', glyph: 'G', color: '', sub: '3 · रू 1,985.92', group: 'expense', fixed: true };
const html = T.gridHtml([food, other], { kind: 'cat', menu: true, drag: true });
assert.match(html, /data-tile="food"[^>]*draggable="true"/);
assert.doesNotMatch(html, /data-tile="other"[^>]*draggable/); // Other cannot be moved
assert.match(html, /aria-pressed="true"/);
assert.match(html, /aria-pressed="false"/);
assert.match(html, /Food &lt;b&gt;/);                      // names are escaped
assert.match(html, /<span>3<\/span><span class="ct-dot"> · <\/span><span>रू 1,985.92<\/span>/); // count and total can stack
assert.equal((html.match(/class="ct-more"/g) || []).length, 2);

// Payment tiles: no menu, no drag.
const pay = T.gridHtml([{ id: 'acct_cash', label: 'Cash', glyph: 'G', group: 'pay' }], { kind: 'pay', menu: false, drag: false });
assert.doesNotMatch(pay, /ct-more|draggable/);
assert.match(pay, /ct-pay/);

// Section title with "+ New".
assert.match(T.titleHtml('Category', 'data-dw="cat-new"'), /data-dw="cat-new"/);
assert.doesNotMatch(T.titleHtml('Payment Method'), /ct-new/);

console.log('tiles: all assertions passed');
