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
  /* Dates read as on the phone (lib/app_dates.dart): AD month-first,
     BS day-first. */
  /* AD "Dec 13", BS "28 Mangsir" (phone appDayShort). */
  function dayShort(ms) {
    var p = parts(ms);
    return isBs() ? p.day + ' ' + monthShort(p.month) : monthShort(p.month) + ' ' + p.day;
  }
  /* AD "Sat, Dec 13", BS "Sat 28 Mangsir" (phone appDayHead, same year). */
  function shortDate(ms) {
    var wd = B.weekdayShort(new Date(ms));
    return isBs() ? wd + ' ' + dayShort(ms) : wd + ', ' + dayShort(ms);
  }
  /* AD "Dec 13, 2026", BS "Sat 28 Mangsir 2083" (phone appDayStr). */
  function longDate(ms) {
    var y = parts(ms).year;
    return isBs() ? shortDate(ms) + ' ' + y : dayShort(ms) + ', ' + y;
  }
  /* History day header (phone dayLabel): Today, Yesterday, the short date
     this year, else the long one. */
  function dayHead(ms) {
    var now = new Date();
    var today = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
    var d = new Date(ms);
    var day = new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    if (day === today) return 'Today';
    if (day === new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).getTime()) return 'Yesterday';
    if (isBs()) return longDate(ms);
    return d.getFullYear() === now.getFullYear() ? shortDate(ms) : longDate(ms);
  }
  /* Span of two days (phone appDayRange): AD "Nov 14 – 16" or
     "Oct 27 – Nov 3"; BS "4 – 6 Mangsir". */
  function dayRange(a, b) {
    var lo = Math.min(a, b), hi = Math.max(a, b);
    var f = parts(lo), t = parts(hi);
    if (f.year === t.year && f.month === t.month) {
      if (f.day === t.day) return dayShort(lo);
      return isBs() ? f.day + ' – ' + t.day + ' ' + monthShort(t.month)
        : monthShort(f.month) + ' ' + f.day + ' – ' + t.day;
    }
    return dayShort(lo) + ' – ' + dayShort(hi);
  }
  function monthTitle(year, month) { return monthName(month) + ' ' + year; }

  window.DhaddaCal = {
    system: system, isBs: isBs, applyMeta: applyMeta, setSystem: setSystem,
    todayCursor: todayCursor, monthName: monthName, monthShort: monthShort,
    daysInMonth: daysInMonth, firstYear: firstYear, lastYear: lastYear,
    shift: shift, monthStart: monthStart, bounds: bounds, parts: parts,
    dayKey: dayKey, dayShort: dayShort, shortDate: shortDate, longDate: longDate,
    dayHead: dayHead, dayRange: dayRange, monthTitle: monthTitle
  };
})();
