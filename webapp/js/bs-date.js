/* Pure-JS port of lib/calendar/bs_calendar.dart + bs_data.dart.
   Month lengths are copied verbatim from bs_data.dart; no date is estimated
   here. Day counts use UTC midnights so DST can never shift a result.
   Classic script (works from file://); also exposes CommonJS exports. */
const BS_FIRST_YEAR = 2070;
const BS_LAST_OFFICIAL_YEAR = 2083;
const BS_LAST_YEAR = 2086;
const BS_FIRST_YEAR_START_AD = [2013, 4, 14];
const DAY_MS = 86400000;

const BS_MONTH_NAMES = [
  'Baisakh', 'Jestha', 'Asar', 'Shrawan', 'Bhadra', 'Aswin',
  'Kartik', 'Mangsir', 'Poush', 'Magh', 'Falgun', 'Chaitra'
];

/* bs_data.dart bsMonthLengths: rows 2070..2086, columns Baisakh..Chaitra. */
const BS_MONTH_LENGTHS = [
  [31, 31, 31, 32, 31, 31, 29, 30, 30, 29, 30, 30], // 2070
  [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30], // 2071
  [31, 32, 31, 32, 31, 30, 30, 29, 30, 29, 30, 30], // 2072
  [31, 32, 31, 32, 31, 30, 30, 30, 29, 29, 30, 31], // 2073
  [31, 31, 31, 32, 31, 31, 30, 29, 30, 29, 30, 30], // 2074
  [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30], // 2075
  [31, 32, 31, 32, 31, 30, 30, 30, 29, 29, 30, 30], // 2076
  [31, 32, 31, 32, 31, 30, 30, 30, 29, 30, 29, 31], // 2077
  [31, 31, 31, 32, 31, 31, 30, 29, 30, 29, 30, 30], // 2078
  [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30], // 2079
  [31, 32, 31, 32, 31, 30, 30, 30, 29, 29, 30, 30], // 2080
  [31, 32, 31, 32, 31, 30, 30, 30, 29, 30, 29, 31], // 2081
  [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30], // 2082
  [31, 31, 32, 31, 31, 31, 30, 29, 30, 29, 30, 30], // 2083
  [31, 31, 32, 31, 31, 30, 30, 30, 29, 30, 30, 30], // 2084 (provisional)
  [31, 32, 31, 32, 30, 31, 30, 30, 29, 30, 30, 30], // 2085 (provisional)
  [30, 32, 31, 32, 31, 30, 30, 30, 29, 30, 30, 30]  // 2086 (provisional)
];

const WEEKDAY_SHORT = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const BASE_DAY = Date.UTC(BS_FIRST_YEAR_START_AD[0], BS_FIRST_YEAR_START_AD[1] - 1, BS_FIRST_YEAR_START_AD[2]) / DAY_MS;

function _localDay(date) {
  return Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / DAY_MS;
}
function _validYear(year) { return year >= BS_FIRST_YEAR && year <= BS_LAST_YEAR; }
function _validMonth(month) { return month >= 1 && month <= 12; }
function _yearLength(year) {
  return BS_MONTH_LENGTHS[year - BS_FIRST_YEAR].reduce((sum, n) => sum + n, 0);
}
function _totalDays() {
  let total = 0;
  for (let year = BS_FIRST_YEAR; year <= BS_LAST_YEAR; year++) total += _yearLength(year);
  return total;
}
function _bsOffset(bs) {
  let offset = 0;
  for (let year = BS_FIRST_YEAR; year < bs.year; year++) offset += _yearLength(year);
  const row = BS_MONTH_LENGTHS[bs.year - BS_FIRST_YEAR];
  for (let month = 1; month < bs.month; month++) offset += row[month - 1];
  return offset + bs.day - 1;
}
function _adFromOffset(offset) {
  const utc = new Date((BASE_DAY + offset) * DAY_MS);
  return new Date(utc.getUTCFullYear(), utc.getUTCMonth(), utc.getUTCDate());
}
function _ymd(date) {
  return date.getFullYear() + '-' + String(date.getMonth() + 1).padStart(2, '0') + '-' +
    String(date.getDate()).padStart(2, '0');
}

/** AD Date -> {year, month, day}. Mirrors adToBs() in bs_calendar.dart. */
function adToBs(ad) {
  const remainingTotal = _localDay(ad) - BASE_DAY;
  const total = _totalDays();
  if (remainingTotal < 0 || remainingTotal >= total) {
    throw new RangeError('AD date outside BS ' + BS_FIRST_YEAR + '-' + BS_LAST_YEAR + ': ' + _ymd(ad));
  }
  let remaining = remainingTotal;
  let year = BS_FIRST_YEAR;
  while (year <= BS_LAST_YEAR) {
    const length = _yearLength(year);
    if (remaining < length) break;
    remaining -= length;
    year++;
  }
  let month = 1;
  const row = BS_MONTH_LENGTHS[year - BS_FIRST_YEAR];
  while (month <= 12) {
    const length = row[month - 1];
    if (remaining < length) break;
    remaining -= length;
    month++;
  }
  return { year: year, month: month, day: remaining + 1 };
}

/** {year, month, day} -> AD Date at local midnight. Mirrors bsToAd(). */
function bsToAd(bs) {
  if (!bs || !_validYear(bs.year) || !_validMonth(bs.month) ||
      bs.day < 1 || bs.day > daysInBsMonth(bs.year, bs.month)) {
    throw new RangeError('Invalid BS date: BsDate(' + (bs ? [bs.year, bs.month, bs.day].join('-') : 'null') + ')');
  }
  return _adFromOffset(_bsOffset(bs));
}

/** Today's BS date. (No Dart todayBs exists; this is adToBs(new Date()).) */
function todayBs() { return adToBs(new Date()); }

function daysInBsMonth(year, month) {
  if (!_validYear(year) || !_validMonth(month)) {
    throw new RangeError('BS month out of range: ' + year + '-' + month);
  }
  return BS_MONTH_LENGTHS[year - BS_FIRST_YEAR][month - 1];
}

function monthName(month) { return BS_MONTH_NAMES[month - 1]; }

/** English short weekday, as produced by DateFormat.E() in lib/app_dates.dart. */
function weekdayShort(date) { return WEEKDAY_SHORT[date.getDay()]; }

function bsMonthStartAd(year, month) {
  return bsToAd({ year: year, month: month, day: 1 });
}
function isSupported(ad) {
  try {
    const offset = _localDay(ad) - BASE_DAY;
    return offset >= 0 && offset < _totalDays();
  } catch (_) { return false; }
}
function isProvisional(year) { return year > BS_LAST_OFFICIAL_YEAR; }

const BsDateApi = {
  BS_FIRST_YEAR, BS_LAST_OFFICIAL_YEAR, BS_LAST_YEAR, BS_MONTH_LENGTHS, BS_MONTH_NAMES,
  adToBs, bsToAd, todayBs, daysInBsMonth, monthName, weekdayShort,
  bsMonthStartAd, isSupported, isProvisional
};
if (typeof window !== 'undefined') { window.BsDate = BsDateApi; }
if (typeof module !== 'undefined' && module.exports) module.exports = BsDateApi;
