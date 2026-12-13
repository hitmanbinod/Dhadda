/* One shared calendar state for every page. The phone's calendarSystem
   setting ('ad' | 'bs') decides it; switching on Home applies everywhere and
   is pushed back to the phone. Month arithmetic is the same in both systems
   (12 months a year), only the boundaries and names differ. */
(function () {
  'use strict';

  var B = window.BsDate;
  var AD_NAMES = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];
  var AD_SHORT = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  var state = { system: 'ad', touched: false };
  var dayCache = Object.create(null);

  function isBs() { return state.system === 'bs'; }
  function system() { return state.system; }

  /* Called with the phone's settings on every data change. Returns true when
     the active calendar changed. A local choice is kept until the phone
     echoes it back. */
  function applyMeta(meta) {
    var mode = meta && meta.calendarSystem === 'bs' ? 'bs' : 'ad';
    if (state.touched) {
      if (mode === state.system) state.touched = false;
      return false;
    }
    if (mode === state.system) return false;
    state.system = mode;
    dayCache = Object.create(null);
    return true;
  }

  function setSystem(mode) {
    mode = mode === 'bs' ? 'bs' : 'ad';
    if (mode === state.system) return false;
    state.system = mode;
    state.touched = true;
    dayCache = Object.create(null);
    var sync = window.DhaddaSync;
    if (sync && typeof sync.setLocal === 'function') {
      sync.setLocal('settings', 'calendarSystem', { value: mode });
    }
    return true;
  }

  function todayCursor() {
    if (isBs()) return B.todayBs();
    var now = new Date();
    return { year: now.getFullYear(), month: now.getMonth() + 1, day: now.getDate() };
  }
  function monthName(month) { return isBs() ? B.monthName(month) : AD_NAMES[month - 1]; }
  function monthShort(month) { return isBs() ? B.monthName(month) : AD_SHORT[month - 1]; }
  function daysInMonth(year, month) {
    return isBs() ? B.daysInBsMonth(year, month) : new Date(year, month, 0).getDate();
  }
  function firstYear() { return isBs() ? B.BS_FIRST_YEAR : 2013; }
  function lastYear() { return isBs() ? B.BS_LAST_YEAR : new Date().getFullYear() + 3; }

  function shift(year, month, delta) {
    var index = year * 12 + (month - 1) + delta;
    return { year: Math.floor(index / 12), month: ((index % 12) + 12) % 12 + 1 };
  }
  function monthStart(year, month) {
    return isBs() ? B.bsMonthStartAd(year, month).getTime() : new Date(year, month - 1, 1).getTime();
  }
  /* [from, to) epoch ms for the month, or the N months ending with it. */
  function bounds(year, month, months) {
    var first = shift(year, month, -((months || 1) - 1));
    var next = shift(year, month, 1);
    return [monthStart(first.year, first.month), monthStart(next.year, next.month)];
  }

  /* {year, month, day} of an instant in the active calendar. */
  function parts(ms) {
    var date = new Date(ms);
    var key = date.getFullYear() * 10000 + date.getMonth() * 100 + date.getDate();
    var hit = dayCache[key];
    if (hit) return hit;
    var result;
    if (isBs()) result = B.adToBs(date);
    else result = { year: date.getFullYear(), month: date.getMonth() + 1, day: date.getDate() };
    dayCache[key] = result;
    return result;
  }
  function dayKey(ms) {
    var p = parts(ms);
    return p.year * 10000 + p.month * 100 + p.day;
  }
  /* "Sat 13 Dec" */
  function shortDate(ms) {
    var p = parts(ms);
    return B.weekdayShort(new Date(ms)) + ' ' + p.day + ' ' + monthShort(p.month);
  }
  /* "Sat 13 Dec 2026" */
  function longDate(ms) { return shortDate(ms) + ' ' + parts(ms).year; }
  function monthTitle(year, month) { return monthName(month) + ' ' + year; }

  window.DhaddaCal = {
    system: system, isBs: isBs, applyMeta: applyMeta, setSystem: setSystem,
    todayCursor: todayCursor, monthName: monthName, monthShort: monthShort,
    daysInMonth: daysInMonth, firstYear: firstYear, lastYear: lastYear,
    shift: shift, monthStart: monthStart, bounds: bounds, parts: parts,
    dayKey: dayKey, shortDate: shortDate, longDate: longDate, monthTitle: monthTitle
  };
})();
