/* Lent — people and loans, following the phone screen in
   design/UI_TABS_GUIDE.md. Reads only real expense_loans_v1 data. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var B = window.BsDate;
  var state = { direction: 'lent', status: 'pending', open: null };

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function loans(data) {
    return data.loans.filter(function (loan) {
      if ((loan.kind || 'lent') !== state.direction) return false;
      var pending = S.loanPending(loan);
      if (state.status === 'pending') return pending > 0;
      if (state.status === 'settled') return pending <= 0;
      return true;
    });
  }
  function people(rows) {
    var groups = [], byName = {};
    rows.forEach(function (loan) {
      var name = loan.person || 'Unknown';
      if (!byName[name]) {
        byName[name] = { name: name, loans: [] };
        groups.push(byName[name]);
      }
      byName[name].loans.push(loan);
    });
    return groups;
  }
  function reminder(loan) {
    if (!loan.remindAt) return 'No reminder';
    return 'Reminder ' + S.formatBsDay(loan.remindAt) + ' · ' +
      new Date(loan.remindAt).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' });
  }

  function loanRowHtml(loan) {
    var pending = S.loanPending(loan);
    var bs = B.adToBs(new Date(loan.dateLent || Date.now()));
    return '<div class="row loan-row"><div class="t"><b>' + esc(loan.note || (loan.kind === 'borrowed' ? 'Borrowed' : 'Lent')) + '</b>' +
      '<small>' + bs.day + ' ' + B.monthName(bs.month) + ' · ' + esc(reminder(loan)) + '</small></div>' +
      '<span class="v n">' + money(pending) + '</span>' +
      '<button type="button" class="btn ghost settle" data-settle="' + esc(loan.id) + '">Settle</button></div>';
  }

  function peopleHtml(data) {
    var rows = loans(data);
    if (!rows.length) {
      var empty = state.direction === 'lent' ? 'No loans here yet.' : 'No borrowed money here yet.';
      return '<div class="empty">' + empty + '</div>';
    }
    return people(rows).map(function (group) {
      var total = group.loans.reduce(function (sum, loan) {
        return sum + Math.max(0, S.loanPending(loan));
      }, 0);
      var lent = group.loans.reduce(function (sum, loan) {
        return sum + (loan.lent || 0) + (loan.topups || []).reduce(function (t, top) { return t + (top.amount || 0); }, 0);
      }, 0);
      var progress = lent > 0 ? Math.max(0, Math.min(100, (lent - total) / lent * 100)) : 0;
      var open = state.open === group.name;
      return '<div class="loan-person"' + (open ? ' data-open="true"' : '') + '>' +
        '<div class="row person-row" data-person="' + esc(group.name) + '">' +
          '<span class="pa">' + esc(group.name.slice(0, 2).toUpperCase()) + '</span>' +
          '<div class="t"><b>' + esc(group.name) + '</b><small>' + group.loans.length +
            ' loan' + (group.loans.length === 1 ? '' : 's') + ' · ' + esc(reminder(group.loans[0])) + '</small></div>' +
          '<span class="v n">' + money(total) + '</span>' +
          '<span class="person-chevron">' + icon('chevron-down', 18) + '</span></div>' +
        '<div class="meter"><i style="width:' + progress.toFixed(1) + '%"></i></div>' +
        (open ? '<div class="loan-details">' + group.loans.map(loanRowHtml).join('') + '</div>' : '') +
        '</div>';
    }).join('');
  }

  function renderLent(screen) {
    bind(screen);
    var data = S.load();
    screen.innerHTML = '<div class="page">' +
      '<div class="head"><h1>Lent</h1></div>' +
      '<div class="seg page-tabs">' +
        '<button type="button" data-direction="lent"' + (state.direction === 'lent' ? ' class="on"' : '') + '>Lent</button>' +
        '<button type="button" data-direction="borrowed"' + (state.direction === 'borrowed' ? ' class="on"' : '') + '>Borrowed</button>' +
      '</div>' +
      '<div class="page-chips">' + ['pending', 'settled', 'all'].map(function (status) {
        return '<button type="button" class="chip' + (status === state.status ? ' on' : '') +
          '" data-status="' + status + '">' + status.charAt(0).toUpperCase() + status.slice(1) + '</button>';
      }).join('') + '</div>' +
      '<div class="g"><section class="card span-12" id="lent-results">' + peopleHtml(data) + '</section></div>' +
      '</div>';
  }

  function bind(screen) {
    if (screen.__lentBound) return;
    screen.__lentBound = true;
    screen.addEventListener('click', function (event) {
      var settle = event.target.closest('[data-settle]');
      if (settle && screen.contains(settle)) {
        window.dispatchEvent(new CustomEvent('dhadda:settle-loan', { detail: { id: settle.getAttribute('data-settle') } }));
        return;
      }
      var target = event.target.closest('[data-direction],[data-status],[data-person]');
      if (!target || !screen.contains(target)) return;
      if (target.hasAttribute('data-direction')) state.direction = target.getAttribute('data-direction');
      else if (target.hasAttribute('data-status')) state.status = target.getAttribute('data-status');
      else if (target.hasAttribute('data-person')) {
        var name = target.getAttribute('data-person');
        state.open = state.open === name ? null : name;
      }
      renderLent(screen);
    });
  }

  window.dhaddaRouter.register('lent', renderLent);
})();
