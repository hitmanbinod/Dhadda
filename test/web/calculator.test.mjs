// The amount box calculator (webapp/js/calc.js) must answer exactly like the
// phone's lib/calculator.dart; the cases below mirror test/calculator_test.dart.
// Run: node test/web/calculator.test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const src = readFileSync(
  fileURLToPath(new URL('../../webapp/js/calc.js', import.meta.url)), 'utf8');
const window = {};
vm.runInNewContext(src, { window });
const C = window.dhaddaCalc;

const cents = (t) => C.evaluate(t).cents ?? null;
const issue = (t) => C.evaluate(t).issue ?? null;

// evaluate
assert.equal(cents('250 + 120 + 85'), 45500);
assert.equal(cents('1,000 − 250 − 50'), 70000);
assert.equal(cents('2 × 3 × 4'), 2400);
assert.equal(cents('100 ÷ 4 ÷ 5'), 500);
// × and ÷ bind tighter than + and −
assert.equal(cents('2 + 3 × 4'), 1400);
assert.equal(cents('10 − 6 ÷ 3'), 800);
assert.equal(cents('2 × 3 + 4 × 5'), 2600);
assert.equal(cents('100 − 10 × 2 + 5'), 8500);
// exact decimals
assert.equal(cents('0.1 + 0.2'), 30);
assert.equal(cents('0.1 × 3'), 30);
assert.equal(cents('19.99 + 0.01'), 2000);
assert.equal(cents('33.33 + 33.33 + 33.34'), 10000);
// rounds only the final answer, half up
assert.equal(cents('1,250 ÷ 3'), 41667);
assert.equal(cents('1 ÷ 3 × 3'), 100);
assert.equal(cents('2 ÷ 3'), 67);
assert.equal(cents('0.005 × 1'), 1);
assert.equal(cents('1 ÷ 8'), 13);
assert.equal(cents('0.125 × 1'), 13);
assert.equal(cents('0.004 × 1'), null);
assert.equal(issue('0.004 × 1'), 'notPositive');
// ascii operators from a keyboard
assert.equal(cents('250 + 120 * 2'), 49000);
assert.equal(cents('90 / 4'), 2250);
assert.equal(cents('90 - 4'), 8600);
// unfinished input
assert.equal(issue('250 + '), 'unfinished');
assert.equal(issue('250 +'), 'unfinished');
assert.equal(issue('250 + 3 ×'), 'unfinished');
assert.equal(issue(''), 'empty');
assert.equal(issue('   '), 'empty');
// divide by zero
assert.equal(issue('5 ÷ 0'), 'divideByZero');
assert.equal(issue('5 ÷ 0.00'), 'divideByZero');
assert.equal(issue('1 + 5 ÷ 0'), 'divideByZero');
// negative and zero results
assert.equal(issue('5 − 9'), 'notPositive');
assert.equal(issue('5 − 5'), 'notPositive');
assert.equal(issue('0 × 9'), 'notPositive');
// very large numbers
assert.equal(cents('999,999,999,999 + 0.99'), 99999999999999);
assert.equal(issue('999,999,999,999 + 1'), 'tooLarge');
assert.equal(issue('999,999,999,999 × 999,999,999,999'), 'tooLarge');
assert.equal(cents('999,999,999,999.99'), 99999999999999);
// trailing dot counts as the whole number
assert.equal(cents('12. + 3'), 1500);

// readAmount: one number is read strictly, a sum by its answer
assert.equal(C.readAmount('1,250.50'), 1250.5);
assert.equal(C.readAmount('12.'), 12);
assert.equal(C.readAmount('250 + 120'), 370);
assert.equal(C.readAmount('1,250 ÷ 3'), 416.67);
assert.equal(C.readAmount('250 + '), null);
assert.equal(C.readAmount('5 ÷ 0'), null);
assert.equal(C.readAmount('5 − 9'), null);
assert.equal(C.readAmount(''), null);
assert.equal(C.readAmount('0'), null);
// answerText replaces a valid sum
assert.equal(C.answerText('250 + 120 + 85'), '455');
assert.equal(C.answerText('1,250 ÷ 3'), '416.67');
assert.equal(C.answerText('250 + '), null);
assert.equal(C.answerText('1,000 × 1,000'), '1,000,000');

// typing: the same loop as the Dart test ('<' is a backspace)
function type(keys, start = '') {
  let text = start;
  for (const ch of keys) {
    if (ch === '<') {
      const f = C.formatAmountExpression(text === '' ? '' : text.slice(0, -1));
      text = f === text ? C.dropLastOfExpression(text) : f;
    } else text = C.formatAmountExpression(text + ch);
  }
  return text;
}
assert.equal(type('1234.5'), '1,234.5');
assert.equal(type('.5'), '0.5');
assert.equal(type('12.345'), '12.34');
assert.equal(type('250+120+85'), '250 + 120 + 85');
assert.equal(type('1234×2'), '1,234 × 2');
assert.equal(type('250+'), '250 + ');
// an operator after an operator replaces it
assert.equal(type('250+-'), '250 − ');
assert.equal(type('250+*3'), '250 × 3');
assert.equal(type('250+/'), '250 ÷ ');
// an operator on an empty box does nothing
assert.equal(type('+'), '');
assert.equal(type('-5'), '5');
assert.equal(type('*'), '');
// backspace removes one character and leaves no odd spaces
assert.equal(type('250+120<'), '250 + 12');
assert.equal(type('250+1<'), '250 + ');
assert.equal(type('250+1<<'), '250');
assert.equal(type('250+1<<<'), '25');
assert.equal(type('250+<'), '250');
assert.equal(type('1,234<'), '123');
assert.equal(type('250+120<<<<'), '250');
// pasted sums are cleaned
assert.equal(C.formatAmountExpression('रू 250+120'), '250 + 120');
assert.equal(C.formatAmountExpression('1,250.75 * 2'), '1,250.75 × 2');
assert.equal(C.formatAmountExpression('abc'), '');
// a very long sum stays bounded
assert.ok(C.formatAmountExpression(Array(60).fill('99').join('+')).length <= 120);

// the field's edit rule (a deletion that only took a space drops the operator)
assert.equal(C.formatEdit('250 + ', '250 +'), '250');
assert.equal(C.formatEdit('250', '2500'), '2,500');

// the keys and the live answer beside the sum
assert.equal(C.press('250', '×'), '250 × ');
assert.equal(C.press('', '+'), '');
assert.equal(C.equals('250 + 120'), '370');
assert.equal(C.equals('250 + '), '250 + ');
const show = (v) => 'रू ' + v;
assert.equal(C.answerView('1,250', show), null);
assert.equal(JSON.stringify(C.answerView('250 + 120', show)), JSON.stringify({ text: '= रू 370', tone: 'ok' }));
assert.equal(C.answerView('5 ÷ 0', show).text, "Can't divide by 0");
assert.equal(C.answerView('5 − 9', show).text, 'Must be above 0');
assert.equal(C.answerView('999,999,999,999 + 1', show).text, 'Too large');
assert.equal(C.answerView('250 + ', show).text, 'Finish the sum');

// the number rule and the amount text (lib/format.dart)
assert.equal(C.formatAmountInput('007'), '7');
assert.equal(C.formatAmountInput('1234567.891'), '1,234,567.89');
assert.equal(C.amountInputText(1250), '1,250');
assert.equal(C.amountInputText(416.67), '416.67');
assert.equal(C.parseAmount('12.50'), 12.5);
assert.equal(C.parseAmount('1.234'), null);

console.log('calculator: all assertions passed');
