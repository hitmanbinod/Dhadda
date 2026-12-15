/* The amount box's little calculator: text -> answer, no page code. A port of
   lib/calculator.dart plus the amount rules of lib/format.dart
   (formatAmountInput, parseAmount, amountInputText), so the computer reads and
   rounds a sum exactly as the phone does.

   The box holds one number ("1,250.50") or a sum such as "250 + 120 + 85" or
   "1,250 ÷ 3". The answer is exact: every number is read as a fraction
   (digits over a power of ten), the arithmetic runs on BigInt fractions, × and
   ÷ bind tighter than + and −, and only the final answer is rounded, to two
   decimals, half up (1250 ÷ 3 = 416.67, 0.1 + 0.2 = 0.30).
   Tested by test/web/calculator.test.mjs (the cases of test/calculator_test.dart). */
(function () {
  'use strict';

  var PLUS = '+', MINUS = '−', TIMES = '×', DIVIDE = '÷';
  var OPERATORS = [PLUS, MINUS, TIMES, DIVIDE];
  /* Largest answer kept: 12 whole digits and two decimals, as typing allows. */
  var MAX_CENTS = 99999999999999n;
  var MAX_LENGTH = 120;

  /* The operator a typed character stands for (the box's own, or what a
     keyboard sends), or null. */
  function operatorOf(ch) {
    switch (ch) {
      case '+': return PLUS;
      case '-': case '−': case '–': return MINUS;
      case '*': case '×': case '✕': return TIMES;
      case '/': case '÷': return DIVIDE;
    }
    return null;
  }

  function hasOperator(text) {
    for (var i = 0; i < text.length; i++) if (operatorOf(text[i])) return true;
    return false;
  }

  /* ---------- number rule (lib/format.dart formatAmountInput) ---------- */

  function formatAmountInput(raw) {
    var whole = '', fraction = '', hasDot = false;
    var units = Array.from(String(raw));
    for (var i = 0; i < units.length; i++) {
      var ch = units[i];
      if (ch >= '0' && ch <= '9') {
        if (hasDot) { if (fraction.length < 2) fraction += ch; }
        else whole += ch;
      } else if (ch === '.') {
        // The decimal point only before a digit or at the very end (just
        // typed); the dot of "Rs." in pasted text is not.
        var last = i === units.length - 1;
        var beforeDigit = !last && units[i + 1] >= '0' && units[i + 1] <= '9';
        if (last || beforeDigit) hasDot = true;
      }
    }
    var w = whole.replace(/^0+/, '');
    if (w.length > 12) w = w.substring(0, 12);
    if (w === '' && (whole !== '' || hasDot)) w = '0';
    var grouped = '';
    for (var j = 0; j < w.length; j++) {
      if (j > 0 && (w.length - j) % 3 === 0) grouped += ',';
      grouped += w[j];
    }
    return hasDot ? grouped + '.' + fraction : grouped;
  }

  /* Strict reader of one number: digits, optional commas, up to 2 decimals;
     null for anything else and for zero. */
  function parseAmount(raw) {
    var s = String(raw).trim().replace(/,/g, '').replace(/ /g, '');
    if (s === '' || !/^\d+(\.\d{0,2})?$/.test(s)) return null;
    var v = parseFloat(s.endsWith('.') ? s.slice(0, -1) : s);
    return isFinite(v) && v > 0 ? v : null;
  }

  /* Text for an amount of `cents`: grouped, no decimals when whole, exactly
     two otherwise (lib/format.dart amountInputText / moneyNumber). */
  function centsText(cents) {
    var whole = Math.floor(cents / 100), rest = cents % 100;
    var group = String(whole).replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    return rest === 0 ? group : group + '.' + (rest < 10 ? '0' : '') + rest;
  }
  function amountInputText(value) { return centsText(Math.round(Math.abs(value) * 100)); }

  /* ---------- exact arithmetic ---------- */

  function gcd(a, b) {
    if (a < 0n) a = -a;
    while (b !== 0n) { var t = a % b; a = b; b = t; }
    return a;
  }
  function frac(n, d) {
    var g = gcd(n, d);
    return g === 0n || g === 1n ? { n: n, d: d } : { n: n / g, d: d / g };
  }
  function add(a, b) { return frac(a.n * b.d + b.n * a.d, a.d * b.d); }
  function sub(a, b) { return frac(a.n * b.d - b.n * a.d, a.d * b.d); }
  function mul(a, b) { return frac(a.n * b.n, a.d * b.d); }
  function div(a, b) {
    var sign = b.n < 0n ? -1n : 1n;
    return frac(a.n * b.d * sign, a.d * (b.n < 0n ? -b.n : b.n));
  }

  /* One typed number as an exact fraction; null when it has no digits. */
  function number(raw) {
    var s = raw.replace(/,/g, '').replace(/ /g, '');
    if (s === '') return null;
    var parts = s.split('.');
    if (parts.length > 2) return null;
    var fraction = parts.length === 2 ? parts[1] : '';
    var digits = parts[0] + fraction;
    if (digits === '' || !/^\d+$/.test(digits)) return null;
    return { n: BigInt(digits), d: 10n ** BigInt(fraction.length) };
  }

  /* Numbers and operators; null when a number is missing. */
  function tokens(text) {
    var numbers = [], ops = [], buf = '';
    for (var i = 0; i < text.length; i++) {
      var op = operatorOf(text[i]);
      if (!op) { buf += text[i]; continue; }
      var n = number(buf);
      if (!n) return null;
      numbers.push(n);
      ops.push(op);
      buf = '';
    }
    var last = number(buf);
    if (!last) return null;
    numbers.push(last);
    return { numbers: numbers, ops: ops };
  }

  /* {cents} or {issue}: empty | unfinished | divideByZero | notPositive | tooLarge */
  function evaluate(text) {
    if (String(text).trim() === '') return { issue: 'empty' };
    var t = tokens(String(text));
    if (!t) return { issue: 'unfinished' };
    var terms = [t.numbers[0]], signs = [PLUS];
    for (var i = 0; i < t.ops.length; i++) {
      var op = t.ops[i], next = t.numbers[i + 1];
      if (op === TIMES) terms[terms.length - 1] = mul(terms[terms.length - 1], next);
      else if (op === DIVIDE) {
        if (next.n === 0n) return { issue: 'divideByZero' };
        terms[terms.length - 1] = div(terms[terms.length - 1], next);
      } else { terms.push(next); signs.push(op); }
    }
    var sum = terms[0];
    for (var k = 1; k < terms.length; k++) sum = signs[k] === PLUS ? add(sum, terms[k]) : sub(sum, terms[k]);
    if (sum.n <= 0n) return { issue: 'notPositive' };
    // Half up, to two decimals: floor(n * 100 / d + 1/2).
    var cents = (sum.n * 200n + sum.d) / (sum.d * 2n);
    if (cents <= 0n) return { issue: 'notPositive' };
    if (cents > MAX_CENTS) return { issue: 'tooLarge' };
    return { cents: Number(cents) };
  }

  /* What the box holds as an amount: the one number, or the sum's answer.
     Null when empty, unfinished or invalid. */
  function readAmount(text) {
    if (!hasOperator(text)) return parseAmount(text);
    var r = evaluate(text);
    return r.cents == null ? null : r.cents / 100;
  }

  /* The text that replaces a valid sum when "=" is pressed, or null. */
  function answerText(text) {
    var r = evaluate(text);
    return r.cents == null ? null : centsText(r.cents);
  }

  /* ---------- typing (formatAmountExpression, dropLastOfExpression) ---------- */

  function formatAmountExpression(raw) {
    var out = '', segment = '', pending = null, started = false;
    function flush() {
      var n = formatAmountInput(segment);
      segment = '';
      if (n === '') return;
      if (started && pending != null) out += ' ' + pending + ' ';
      out += n;
      started = true;
      pending = null;
    }
    var chars = Array.from(String(raw));
    for (var i = 0; i < chars.length; i++) {
      var op = operatorOf(chars[i]);
      if (!op) { segment += chars[i]; continue; }
      flush();
      // An operator needs a number before it; one right after another replaces it.
      if (!started) continue;
      pending = op;
    }
    flush();
    var text = out;
    if (started && pending != null) text = text + ' ' + pending + ' ';
    if (text.length > MAX_LENGTH) {
      text = text.substring(0, MAX_LENGTH).replace(/\s+$/, '');
      return formatAmountExpression(text);
    }
    return text;
  }

  /* `formatted` with its last character removed, the way backspace should read. */
  function dropLastOfExpression(formatted) {
    if (formatted.endsWith(' ') && formatted.length >= 3) {
      return formatAmountExpression(formatted.substring(0, formatted.length - 3));
    }
    if (formatted === '') return formatted;
    return formatAmountExpression(formatted.substring(0, formatted.length - 1));
  }

  /* The field's rule for one edit: format the new text; a deletion of exactly
     one character that changed nothing (it only took a space) drops the
     operator or character it was aimed at. */
  function formatEdit(oldText, newText) {
    var formatted = formatAmountExpression(newText);
    if (newText.length === oldText.length - 1 && formatted === oldText && formatted !== '') {
      formatted = dropLastOfExpression(oldText);
    }
    return formatted;
  }

  /* The live answer beside the sum (amount_field.dart _answer): null when the
     box holds one number; else {text, tone: ok|error|hint}. `show` formats a
     number as money. */
  function answerView(text, show) {
    if (!hasOperator(text)) return null;
    var r = evaluate(text);
    if (r.cents != null) return { text: '= ' + show(r.cents / 100), tone: 'ok' };
    switch (r.issue) {
      case 'divideByZero': return { text: "Can't divide by 0", tone: 'error' };
      case 'notPositive': return { text: 'Must be above 0', tone: 'error' };
      case 'tooLarge': return { text: 'Too large', tone: 'error' };
    }
    return { text: 'Finish the sum', tone: 'hint' };
  }

  /* The "=" key and the + − × ÷ keys on a box holding `text`. */
  function press(text, op) { return formatAmountExpression(text + op); }
  function equals(text) { var a = answerText(text); return a == null ? text : a; }

  if (typeof window !== 'undefined') {
    window.dhaddaCalc = {
      OPERATORS: OPERATORS, operatorOf: operatorOf, hasOperator: hasOperator,
      formatAmountInput: formatAmountInput, parseAmount: parseAmount, amountInputText: amountInputText,
      evaluate: evaluate, readAmount: readAmount, answerText: answerText,
      formatAmountExpression: formatAmountExpression, dropLastOfExpression: dropLastOfExpression,
      formatEdit: formatEdit, answerView: answerView, press: press, equals: equals
    };
  }
})();
