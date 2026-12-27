// Home's "By category" card on the computer (webapp/js/pages/home.js): the half
// ring by default, the bar when the phone or this page chooses it.
// Run: node test/web/home_ring.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const read = (name) => readFileSync(
  fileURLToPath(new URL(`../../webapp/js/${name}`, import.meta.url)), 'utf8');

const byCat = { a: 3285, b: 1781, c: 985, d: 640, e: 500, f: 300, g: 160, h: 90 };

function render(meta) {
  const spend = Object.values(byCat).reduce((x, y) => x + y, 0);
  const sent = [];
  const pages = {};
  const data = {
    loaded: true, meta, txns: [{ ledgerId: 'personal' }], loans: [], ledgers: [], cats: [],
  };
  const cursor = { year: 2026, month: 12, day: 25 };
  const window = {
    money: (v) => `Rs ${Math.abs(v)}`,
    glyphHtml: () => 'g',
    DhaddaStats: {
      load: () => data,
      catOf: (id) => ({ id, name: `Cat ${id}` }),
      colorOf: () => '#E8528A',
      analytics: () => ({
        byCat, byMode: {}, spend, income: 0, balance: -spend, rows: [], toReceive: 0, toReturn: 0,
      }),
      txnsIn: () => [],
      accounts: () => [], accountName: () => '', categoriesOf: () => [],
    },
    DhaddaCal: {
      todayCursor: () => cursor, system: () => 'ad', isBs: () => false,
      shift: () => cursor, bounds: () => [0, 1], monthShort: () => 'Dec',
      monthName: () => 'December', daysInMonth: () => 31, parts: () => cursor,
      shortDate: () => 'Dec 25', firstYear: () => 2000, lastYear: () => 2030,
    },
    DhaddaSync: { isPaired: () => true, setLocalMany: (list) => { sent.push(...list); } },
    dhaddaRouter: { register: (name, fn) => { pages[name] = fn; } },
    dhaddaPanel: { isOpen: () => false },
    addEventListener: () => {},
    dispatchEvent: () => {},
    matchMedia: () => ({ matches: false }),
    confirm: () => true,
  };
  const context = {
    window,
    icon: () => '',
    glyphTile: () => '<span class="tile"></span>',
    localStorage: { getItem: () => null, setItem: () => {} },
    CustomEvent: class {},
    document: { getElementById: () => screen, addEventListener: () => {} },
  };
  const listeners = {};
  const screen = {
    innerHTML: '',
    addEventListener: (type, fn) => { listeners[type] = fn; },
    getAttribute: () => 'home',
    contains: () => true,
    querySelectorAll: () => [],
    querySelector: () => null,
  };
  vm.createContext(context);
  for (const file of ['home-layout.js', 'pages/insights.js', 'pages/home.js']) {
    vm.runInContext(read(file), context);
  }
  pages.home(screen);
  const click = (attributes) => listeners.click({
    target: {
      closest: (selector) => {
        const hit = Object.keys(attributes).some((a) => selector.includes(`[${a}]`));
        const el = {
          hasAttribute: (a) => a in attributes,
          getAttribute: (a) => attributes[a] ?? null,
        };
        return hit ? el : null;
      },
    },
  });
  return { screen, click, window, data, sent };
}

const count = (html, pattern) => (html.match(pattern) || []).length;

// The half ring by default.
assert.equal(count(render({}).screen.innerHTML, /data-slice=/g), 7);

// The bar, when the phone says so.
const bar = render({ homeChart: 'bar' });
assert.match(bar.screen.innerHTML, /class="split"/);
assert.equal(count(bar.screen.innerHTML, /data-slice=/g), 0);

// The phone's choice: six slices and Others, the total in the middle.
const ring = render({ homeChart: 'ring' });
assert.equal(count(ring.screen.innerHTML, /data-slice=/g), 7);
assert.doesNotMatch(ring.screen.innerHTML, /class="split"/);
assert.match(ring.screen.innerHTML, />Spent<\/text>/);
assert.match(ring.screen.innerHTML, />Rs 7741<\/text>/);
assert.match(ring.screen.innerHTML, />This month<\/text>/);

// Chosen here: nothing is sent until Done.
bar.window.dhaddaHome.enterEdit();
bar.click({ 'data-edit': 'chart', 'data-value': 'ring' });
assert.equal(bar.sent.length, 0);
bar.click({ 'data-act': 'layout-done' });
assert.deepEqual(JSON.parse(JSON.stringify(bar.sent)),
  [{ t: 'settings', id: 'homeChart', data: { value: 'ring' } }]);
assert.equal(bar.data.meta.homeChart, 'ring');

// Reset goes back to the default.
const reset = render({ homeChart: 'bar' });
reset.window.dhaddaHome.enterEdit();
reset.click({ 'data-act': 'layout-reset' });
reset.click({ 'data-act': 'layout-done' });
assert.equal(reset.data.meta.homeChart, 'ring');

console.log('home ring: ok');
