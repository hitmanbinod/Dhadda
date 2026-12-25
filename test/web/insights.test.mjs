// The web's "Where it went" (webapp/js/pages/insights.js): half ring, centre
// total, rows, folded categories and the change line, as on the phone.
// Run: node test/web/insights.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const src = readFileSync(
  fileURLToPath(new URL('../../webapp/js/pages/insights.js', import.meta.url)), 'utf8');

const amounts = { a: 3285, b: 1781, c: 985, d: 640, e: 500, f: 300, g: 160, h: 90 };

function render({ current = amounts, previous = {} } = {}) {
  const sum = (byCat) => Object.values(byCat).reduce((x, y) => x + y, 0);
  const result = (byCat) => ({
    byCat, spend: sum(byCat), income: 0, balance: -sum(byCat), rows: [], toReceive: 0, toReturn: 0,
  });
  let page = null;
  const window = {
    money: (v) => `Rs ${Math.abs(v)}`,
    glyphHtml: () => 'g',
    DhaddaStats: {
      load: () => ({ loaded: true, meta: {} }),
      catOf: (id) => ({ id, name: `Cat ${id}` }),
      colorOf: () => '#E8528A',
      // bounds(0) asks for the month ending 2, bounds(1) for the one before.
      analytics: (from) => result(from === 2 ? current : from === 1 ? previous : {}),
    },
    DhaddaCal: {
      todayCursor: () => ({ year: 2026, month: 2 }),
      shift: (year, month, delta) => ({ year, month: month + delta }),
      bounds: (year, month) => [month, month + 1],
      monthShort: (m) => `M${m}`,
      dayRange: () => 'Dec 1 – 25',
      dayKey: () => 0,
    },
    dhaddaRouter: { register: (name, fn) => { page = fn; } },
    dhaddaPanel: { isOpen: () => false },
  };
  const listeners = {};
  const screen = {
    innerHTML: '',
    addEventListener: (type, fn) => { listeners[type] = fn; },
    contains: () => true,
    querySelectorAll: () => [],
    querySelector: () => null,
  };
  vm.runInNewContext(src, { window, icon: () => '', glyphTile: () => '<span class="tile"></span>' });
  page(screen);
  const click = (attribute, value) => listeners.click({
    target: {
      closest: (selector) => (selector.startsWith(`[${attribute}`)
        ? { getAttribute: () => value } : null),
    },
  });
  return { screen, click };
}

const count = (html, pattern) => (html.match(pattern) || []).length;

// Eight categories: a half ring of five and a grey rest, five rows and the fold.
const { screen, click } = render({ previous: { a: 2920, b: 1936, c: 985 } });
assert.equal(count(screen.innerHTML, /data-slice=/g), 6);
assert.equal(count(screen.innerHTML, /data-ins-cat=/g), 5);
assert.match(screen.innerHTML, /3 more categories/);
assert.match(screen.innerHTML, />Spent<\/text>/);
assert.match(screen.innerHTML, />Rs 7741<\/text>/);
assert.match(screen.innerHTML, />Dec 1 – 25<\/text>/);
assert.match(screen.innerHTML, /\u2191 13% vs last month/);
assert.match(screen.innerHTML, /\u2193 8% vs last month/);
assert.match(screen.innerHTML, /Same as last month/);
assert.match(screen.innerHTML, /New this month/);
assert.match(screen.innerHTML, /<span>Per day<\/span>/);

// Opening the fold keeps the ring grouped; another period folds again.
click('data-ins-more', '');
assert.equal(count(screen.innerHTML, /data-ins-cat=/g), 8);
assert.equal(count(screen.innerHTML, /data-slice=/g), 6);
assert.doesNotMatch(screen.innerHTML, /data-ins-more/);
click('data-period', '3months');
click('data-period', 'month');
assert.equal(count(screen.innerHTML, /data-ins-cat=/g), 5);

// Six categories all show, and nothing is compared with an empty period.
const six = render({ current: { a: 6, b: 5, c: 4, d: 3, e: 2, f: 1 } });
assert.equal(count(six.screen.innerHTML, /data-ins-cat=/g), 6);
assert.doesNotMatch(six.screen.innerHTML, /data-ins-more|vs last month|New this month/);

console.log('insights: all assertions passed');
