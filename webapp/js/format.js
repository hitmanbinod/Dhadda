/* Money and percent formatting. Symbol, minus sign and grouping follow the
   session rules: "रू" prefix, real minus "−", Indian grouping (1,00,000).
   Tabular numerals come from the .n helper in css/base.css. */
const CURRENCY_SYMBOL = 'रू';
const MINUS = '−';

/** Split a number into its sign, currency symbol and grouped digits. */
function amountParts(n) {
  const value = Number(n) || 0;
  const negative = value < 0;
  return {
    sign: negative ? MINUS : '',
    symbol: CURRENCY_SYMBOL,
    number: Math.abs(value).toLocaleString('en-IN', { maximumFractionDigits: 0 }),
    negative: negative
  };
}

/**
 * money(-2200)          -> "−रू 2,200"
 * money(2200, {sign:true}) -> "+रू 2,200"
 * Without {sign:true}, positive amounts carry no leading "+".
 */
function money(n, options = {}) {
  const parts = amountParts(n);
  const sign = options.sign ? (parts.negative ? MINUS : '+') : parts.sign;
  return sign + parts.symbol + ' ' + parts.number;
}

/** Whole-number percentage, as used by the app's category rows. */
function percent(n) {
  return Math.round(Number(n) || 0) + '%';
}

if (typeof window !== 'undefined') {
  window.CURRENCY_SYMBOL = CURRENCY_SYMBOL;
  window.amountParts = amountParts;
  window.money = money;
  window.percent = percent;
}
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { CURRENCY_SYMBOL, amountParts, money, percent };
}
