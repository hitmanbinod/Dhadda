/* Money and percent formatting. Symbol, minus sign and grouping follow the
   session rules: "रू" prefix, real minus "−", Indian grouping (1,00,000).
   Tabular numerals come from the .n helper in css/base.css. */
const CURRENCY_SYMBOL = 'रू';
/* The phone's own symbol (settings `currencySymbol`); रू until it arrives. */
let activeSymbol = CURRENCY_SYMBOL;
function setCurrencySymbol(sym) { activeSymbol = typeof sym === 'string' && sym ? sym : CURRENCY_SYMBOL; }
function currencySymbol() { return activeSymbol; }
const MINUS = '−';

/** Same rule as the phone: whole amounts have no decimals (900), every
    other amount exactly two (99.50), decided on the value rounded to the paisa. */
function groupedMoney(abs) {
  const cents = Math.round(abs * 100 + 1e-6);
  const whole = cents % 100 === 0;
  return (cents / 100).toLocaleString('en-IN', {
    minimumFractionDigits: whole ? 0 : 2,
    maximumFractionDigits: whole ? 0 : 2
  });
}

/** Split a number into its sign, currency symbol and grouped digits. */
function amountParts(n) {
  const value = Number(n) || 0;
  const negative = value < 0;
  return {
    sign: negative ? MINUS : '',
    symbol: activeSymbol,
    number: groupedMoney(Math.abs(value)),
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
  window.setCurrencySymbol = setCurrencySymbol;
  window.currencySymbol = currencySymbol;
  window.amountParts = amountParts;
  window.money = money;
  window.percent = percent;
}
if (typeof module !== 'undefined' && module.exports) {
  module.exports = { CURRENCY_SYMBOL, setCurrencySymbol, currencySymbol, amountParts, money, percent };
}
