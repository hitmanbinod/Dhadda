/* One date field for every form: three menus (year, month, day) that follow
   the shared AD/BS calendar (calendar.js), so the form shows the same
   calendar as Home, History and the phone. A value is the local midnight of
   the chosen day, in epoch milliseconds. */
(function () {
  'use strict';

  var Cal = window.DhaddaCal;
  var B = window.BsDate;

  function opts(from, to, current, label) {
    var html = '';
    for (var i = from; i <= to; i++) {
      html += '<option value="' + i + '"' + (i === current ? ' selected' : '') + '>' + (label ? label(i) : i) + '</option>';
    }
    return html;
  }

  /* Menus for the day `ms` (default today). `prefix` names the three ids. */
  function html(prefix, ms, aria) {
    var p = Cal.parts(ms == null ? Date.now() : ms);
    var first = Math.min(Cal.firstYear(), p.year), last = Math.max(Cal.lastYear(), p.year);
    return '<div class="dw-date-selects df" data-df="' + prefix + '">' +
      '<select id="' + prefix + '-year" aria-label="' + (aria || '') + ' year">' + opts(first, last, p.year) + '</select>' +
      '<select id="' + prefix + '-month" aria-label="' + (aria || '') + ' month">' +
        opts(1, 12, p.month, function (m) { return Cal.monthName(m); }) + '</select>' +
      '<select id="' + prefix + '-day" aria-label="' + (aria || '') + ' day">' +
        opts(1, Cal.daysInMonth(p.year, p.month), p.day) + '</select></div>';
  }

  /* Keeps the day menu to the month's length after a year or month change. */
  function refit(root, prefix) {
    var y = root.querySelector('#' + prefix + '-year'), m = root.querySelector('#' + prefix + '-month');
    var d = root.querySelector('#' + prefix + '-day');
    if (!y || !m || !d) return;
    var days = Cal.daysInMonth(Number(y.value), Number(m.value));
    if (d.options.length !== days) {
      var keep = Number(d.value);
      d.innerHTML = opts(1, days, Math.min(keep, days));
    }
  }

  /* Local midnight of the chosen day, or null when the menus are not there. */
  function read(root, prefix) {
    var y = root.querySelector('#' + prefix + '-year');
    if (!y) return null;
    refit(root, prefix);
    var year = Number(y.value), month = Number(root.querySelector('#' + prefix + '-month').value);
    var day = Number(root.querySelector('#' + prefix + '-day').value);
    return Cal.isBs() ? B.bsToAd({ year: year, month: month, day: day }).getTime()
      : new Date(year, month - 1, day).getTime();
  }

  /* Time of day of `source` on the day `dayMs`; an unchanged day keeps
     `source` exactly. */
  function withTimeOf(dayMs, source) {
    var day = new Date(dayMs), time = new Date(source);
    if (day.getFullYear() === time.getFullYear() && day.getMonth() === time.getMonth() &&
        day.getDate() === time.getDate()) return source;
    day.setHours(time.getHours(), time.getMinutes(), time.getSeconds(), time.getMilliseconds());
    return day.getTime();
  }

  window.dhaddaDateField = { html: html, refit: refit, read: read, withTimeOf: withTimeOf };
})();
