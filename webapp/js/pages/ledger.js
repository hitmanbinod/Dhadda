/* Ledger - the phone's Ledger tab (lib/screens/lent_screen.dart) as a
   dashboard: four totals, tabs Loans · Groups · Events, and on a wide screen
   the list beside a sticky panel with the clicked loan's (or event's) details.
   Loans are one row each, newest first, as on the phone. Delete hides the loan
   at once and shows an Undo toast; the phone is only told when the toast ends
   (a loan tombstone, as Store.deleteLoan writes). Add loan, Repayment, Top up
   and Settle are the slide-over panels in loans.js; the event editor is
   manage.js. Dates follow the shared calendar. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var TABS = [['loans', 'Loans'], ['groups', 'Groups'], ['events', 'Events']];
  var STATUSES = [['pending', 'Pending'], ['settled', 'Settled'], ['all', 'All']];
  var DIRECTIONS = [['all', 'Lent and borrowed'], ['lent', 'Lent'], ['borrowed', 'Borrowed']];
  var UNDO_MS = 5000;
  var state = { tab: 'loans', status: 'pending', dir: 'all', query: '', loan: null, event: null };
  var hidden = Object.create(null);   // loans deleted here, until the phone's copy is gone
  var hiddenRev = 0;
  var memo = { key: '' };
  var evMemo = { key: '' };
  var searchTimer = null;
  var screenRef = null;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function isWide() { return window.matchMedia('(min-width: 1000px)').matches; }
  function account() { return (window.dhaddaHome && window.dhaddaHome.state.account) || null; }
  function sum(list) { return (list || []).reduce(function (s, r) { return s + (r.amount || 0); }, 0); }
  function plural(n, one, many) { return n + ' ' + (n === 1 ? one : many); }
  function clock(ms) {
    return new Date(ms).toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' });
  }
  function reminderText(row) {
    if (row.settled || !row.remind) return 'No reminder';
    return 'Reminder ' + Cal.shortDate(row.remind) + ' · ' + clock(row.remind);
  }
  /* The phone's avatar: the name's first letter, upper case. */
  function initial(name) {
    var text = String(name || '').trim();
    return text ? String.fromCodePoint(text.codePointAt(0)).toUpperCase() : 'D';
  }

  /* ---------- the loans, once per data version ---------- */

  function startOfToday() {
    var d = new Date();
    return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  }

  function model() {
    var data = S.load();
    var acct = account();
    var key = data.version + '|' + acct + '|' + hiddenRev + '|' + Math.floor(startOfToday() / 86400000);
    if (memo.key === key) return memo;
    var rows = [], receive = 0, payBack = 0, receivePeople = {}, payPeople = {}, reminders = 0, next = 0;
    var today = startOfToday();
    data.loans.forEach(function (loan) {
      if (hidden[loan.id]) return;
      if (acct && loan.ledgerId !== acct) return;
      var borrowed = loan.kind === 'borrowed';
      var total = (loan.lent || 0) + sum(loan.topups);
      var left = S.loanPending(loan);
      var settled = Math.round(left * 100) <= 0;
      var person = String(loan.person || '').trim() || 'Unknown';
      var row = {
        id: loan.id, loan: loan, person: person, kind: borrowed ? 'borrowed' : 'lent', total: total,
        repaid: sum(loan.repayments), left: left, settled: settled, since: loan.dateLent || 0,
        remind: loan.remindAt > 0 ? loan.remindAt : 0,
        key: (person + ' ' + (loan.note || '')).toLowerCase()
      };
      rows.push(row);
      if (settled) return;
      if (borrowed) { payBack += left; payPeople[person] = true; }
      else { receive += left; receivePeople[person] = true; }
      if (row.remind && row.remind >= today) {
        reminders++;
        if (!next || row.remind < next) next = row.remind;
      }
    });
    rows.sort(function (a, b) { return b.since - a.since; });
    memo = {
      key: key, rows: rows, receive: receive, payBack: payBack,
      receivePeople: Object.keys(receivePeople).length, payPeople: Object.keys(payPeople).length,
      reminders: reminders, nextReminder: next, view: { key: '' }
    };
    return memo;
  }

  /* Rows for the current tab filters; cached with the model. */
  function visible() {
    var m = model();
    var key = state.status + '|' + state.dir + '|' + state.query;
    if (m.view.key === key) return m.view;
    var q = state.query.trim().toLowerCase();
    var list = m.rows.filter(function (row) {
      if (state.dir !== 'all' && row.kind !== state.dir) return false;
      if (state.status === 'pending' && row.settled) return false;
      if (state.status === 'settled' && !row.settled) return false;
      return !q || row.key.indexOf(q) >= 0;
    });
    var receive = 0, payBack = 0;
    list.forEach(function (row) {
      if (row.settled) return;
      if (row.kind === 'borrowed') payBack += row.left; else receive += row.left;
    });
    m.view = { key: key, list: list, receive: receive, payBack: payBack };
    return m.view;
  }

  function rowById(id) {
    var rows = model().rows;
    for (var i = 0; i < rows.length; i++) if (rows[i].id === id) return rows[i];
    return null;
  }

  /* ---------- totals ---------- */

  function kpiHtml() {
    var m = model();
    var net = m.receive - m.payBack;
    var netColor = net < 0 ? 'var(--spent)' : net > 0 ? 'var(--income)' : 'var(--text)';
    function cell(label, value, color, sub, aria) {
      return '<div class="k"><div class="kl">' + label + '</div>' +
        '<div class="kv n" style="color:' + color + '"' + (aria ? ' aria-label="' + esc(aria) + '"' : '') + '>' + value + '</div>' +
        '<div class="ks">' + sub + '</div></div>';
    }
    return cell('To receive', money(m.receive), 'var(--income)', plural(m.receivePeople, 'person', 'people')) +
      cell('To pay back', money(m.payBack), 'var(--spent)', plural(m.payPeople, 'person', 'people')) +
      // As on Home: no minus sign; the colour carries it (and the label says it).
      cell('Net', money(Math.abs(net)), netColor, net < 0 ? 'you owe' : net > 0 ? 'in your favour' : 'all square',
        'Net ' + (net < 0 ? 'minus ' : '') + money(Math.abs(net))) +
      cell('Reminders', String(m.reminders), 'var(--text)', m.reminders ? 'next ' + esc(Cal.shortDate(m.nextReminder)) : 'None set');
  }

  /* ---------- loans list ---------- */

  function repaidPct(row) {
    return row.total > 0 ? Math.max(0, Math.min(100, row.repaid / row.total * 100)) : 0;
  }
  /* Thin progress bar: lent in the income colour, borrowed in the expense colour. */
  function barHtml(row, attrs) {
    // As on the phone: one income-coloured bar, hidden once settled.
    if (row.settled) return '';
    return '<span class="lg-bar"' + (attrs || ' aria-hidden="true"') + '><i style="width:' + repaidPct(row).toFixed(1) + '%;background:var(--income)"></i></span>';
  }
  function leftColor(row) {
    return row.settled ? 'var(--text-3)' : row.kind === 'borrowed' ? 'var(--spent)' : 'var(--income)';
  }

  function loanRowHtml(row) {
    return '<div class="row hist-row lg-row lg-loan' + (state.loan === row.id ? ' on' : '') + '" tabindex="0" data-lg-loan="' + esc(row.id) + '">' +
      '<span class="pa" aria-hidden="true">' + esc(initial(row.person)) + '</span>' +
      '<div class="t"><b>' + esc(row.person) + '</b><small>' + esc(reminderText(row)) + '</small>' +
        '<small class="lg-compact">' + (row.kind === 'borrowed' ? 'Borrowed' : 'Lent') + ' · ' + esc(Cal.shortDate(row.since)) + '</small></div>' +
      '<span class="lg-type">' + (row.kind === 'borrowed' ? 'Borrowed' : 'Lent') + '</span>' +
      '<span class="lg-since">' + esc(Cal.shortDate(row.since)) + '</span>' +
      '<div class="lg-rep">' + barHtml(row) + '<small class="n">' + money(row.repaid) + ' of ' + money(row.total) + '</small></div>' +
      '<span class="v n" style="color:' + leftColor(row) + '">' + (row.settled ? 'Settled' : money(row.left)) + '</span></div>';
  }

  function loansHtml() {
    var view = visible();
    if (!view.list.length) {
      var all = model().rows;
      var any = all.length > 0;
      var filtered = state.query.trim() || state.dir !== 'all';
      if (!any) {
        return '<div class="empty-state"><h2>No loans yet</h2><p>Money you lend or borrow shows here.</p>' +
          '<p><button type="button" class="btn ghost mg-new" data-lg-add="1">' + icon('plus', 18) + 'Add loan</button></p></div>';
      }
      if (filtered) {
        return '<div class="empty-state"><h2>No loans found</h2><p>Try a different search or change a filter.</p></div>';
      }
      return '<div class="empty-state"><h2>' + (state.status === 'settled' ? 'Nothing settled yet' : 'All settled') + '</h2>' +
        '<p>Change the filter above to see the other loans.</p></div>';
    }
    return '<div class="lg-colhead lg-row" aria-hidden="true"><span></span><span>Person</span><span>Type</span><span>Since</span>' +
      '<span>Repaid</span><span class="r">Left</span></div>' +
      view.list.map(loanRowHtml).join('');
  }

  /* ---------- loan details ---------- */

  function historyLines(row) {
    var loan = row.loan, borrowed = row.kind === 'borrowed';
    var lines = [{ label: (borrowed ? 'Borrowed' : 'Lent'), amount: loan.lent || 0, date: loan.dateLent }];
    (loan.repayments || []).forEach(function (r) {
      lines.push({ label: borrowed ? 'Paid back' : 'Returned', amount: r.amount, date: r.date, note: r.note });
    });
    (loan.topups || []).forEach(function (t) {
      lines.push({ label: borrowed ? 'Borrowed more' : 'Lent more', amount: t.amount, date: t.date, note: t.note });
    });
    return lines;
  }

  function loanDetailsHtml(row, inPanel) {
    var loan = row.loan, borrowed = row.kind === 'borrowed';
    var lines = historyLines(row).map(function (line) {
      return '<div class="side-kv"><span>' + esc(line.label) + '<small class="lg-sub">' + esc(Cal.shortDate(line.date)) +
        (line.note ? ' · ' + esc(line.note) : '') + '</small></span><b class="n">' + money(line.amount) + '</b></div>';
    }).join('');
    return (inPanel ? '' : '<div class="ch"><h2>Details</h2>' +
        '<button type="button" class="ib" data-lg-act="close" aria-label="Close details">' + icon('close', 18) + '</button></div>') +
      '<div class="side-big"><span class="pa lg-pa" aria-hidden="true">' + esc(initial(row.person)) + '</span>' +
        '<div><b class="lg-name">' + esc(row.person) + '</b>' +
        '<small>' + (borrowed ? 'Borrowed' : 'Lent') + ' · ' + esc(S.ledgerName(loan.ledgerId)) + ' · since ' + esc(Cal.longDate(row.since)) + '</small></div></div>' +
      '<div class="lg-left"><b class="n" style="color:' + leftColor(row) + '">' + (row.settled ? 'Settled' : money(row.left)) + '</b>' +
        '<small>' + (row.settled ? 'of ' + money(row.total) + ' repaid' : 'left of ' + money(row.total)) + '</small></div>' +
      barHtml(row, ' role="img" aria-label="' + Math.round(repaidPct(row)) + '% repaid"') +
      '<div class="lg-hd">History</div>' + lines +
      (loan.note ? '<div class="side-kv"><span>Note</span><b>' + esc(loan.note) + '</b></div>' : '') +
      '<div class="side-kv"><span>Reminder</span><b>' + (row.remind ? esc(Cal.shortDate(row.remind) + ' · ' + clock(row.remind)) : 'None') +
        '<button type="button" class="dw-change" data-lg-act="remind" data-lg-id="' + esc(row.id) + '">Change</button></b></div>' +
      '<div class="side-acts lg-acts">' +
        (row.settled ? '' : '<button type="button" class="btn" data-lg-act="repay" data-lg-id="' + esc(row.id) + '">Repayment</button>') +
        '<button type="button" class="btn" data-lg-act="topup" data-lg-id="' + esc(row.id) + '">Top up</button>' +
        (row.settled ? '' : '<button type="button" class="btn" data-lg-act="settle" data-lg-id="' + esc(row.id) + '">Settle</button>') +
        '<button type="button" class="btn del" data-lg-act="delete" data-lg-id="' + esc(row.id) + '">' + icon('trash', 18) + 'Delete</button></div>';
  }

  function loansSideHtml() {
    var row = state.loan && rowById(state.loan);
    if (state.loan && !row) state.loan = null;
    if (row) return loanDetailsHtml(row, false);
    var view = visible();
    return '<div class="ch"><h2>This view</h2></div>' +
      '<div class="side-kv"><span>Loans</span><b class="n">' + view.list.length.toLocaleString('en-IN') + '</b></div>' +
      '<div class="side-kv"><span>To receive</span><b class="n" style="color:var(--income)">' + money(view.receive) + '</b></div>' +
      '<div class="side-kv"><span>To pay back</span><b class="n" style="color:var(--spent)">' + money(view.payBack) + '</b></div>' +
      '<p class="side-hint">Click a loan to see what was repaid and to record a repayment.</p>';
  }

  /* ---------- events ---------- */

  function eventRows() {
    var data = S.load();
    var stats = window.dhaddaManage.eventStats();
    return data.projects.slice().sort(function (a, b) { return (b.created || 0) - (a.created || 0); })
      .map(function (p) { return { p: p, stat: stats[p.id] || { n: 0, spent: 0, earned: 0 } }; });
  }
  function spentText(stat) {
    return stat.spent === 0 && stat.earned > 0 ? money(stat.earned, { sign: true }) : money(-stat.spent);
  }

  function eventRowHtml(item) {
    var p = item.p, stat = item.stat, M = window.dhaddaManage;
    var span = M.spanLabel(stat);
    return '<div class="row hist-row lg-row lg-event' + (state.event === p.id ? ' on' : '') + '" tabindex="0" data-lg-event="' + esc(p.id) + '">' +
      glyphTile('events', p.id, p) +
      '<div class="t"><b>' + esc(p.name) + '</b>' + (p.note ? '<small>' + esc(p.note) + '</small>' : '') + '</div>' +
      '<span class="lg-since">' + (span ? esc(span) : '-') + '</span>' +
      '<span class="lg-count n">' + stat.n.toLocaleString('en-IN') + '</span>' +
      '<span class="v n">' + (stat.n ? spentText(stat) : '') + '</span></div>';
  }

  function eventsHtml() {
    var rows = eventRows();
    if (!rows.length) {
      return '<div class="empty-state"><h2>No events yet</h2><p>Events you create show here.</p>' +
        '<p><button type="button" class="btn ghost mg-new" data-mg="new">' + icon('plus', 18) + 'New event</button></p></div>';
    }
    return '<div class="lg-colhead lg-row lg-ev-cols" aria-hidden="true"><span></span><span>Event</span><span>Dates</span>' +
      '<span>Entries</span><span class="r">Spent</span></div>' + rows.map(eventRowHtml).join('');
  }

  /* One event's entries and spending by category, cached per data version. */
  function eventDetail(id) {
    var key = S.load().version + '|' + id;
    if (evMemo.key === key) return evMemo;
    var list = [], byCat = {}, spent = 0, earned = 0;
    S.derived().sorted.forEach(function (t) {
      if (t.projectId !== id) return;
      list.push(t);
      if (t.type === 'income') earned += t.amount || 0;
      else {
        spent += t.amount || 0;
        var c = t.categoryId || 'other';
        byCat[c] = (byCat[c] || 0) + (t.amount || 0);
      }
    });
    var cats = Object.keys(byCat).map(function (c) { return { id: c, amount: byCat[c] }; })
      .sort(function (a, b) { return b.amount - a.amount; });
    evMemo = { key: key, list: list, cats: cats, spent: spent, earned: earned };
    return evMemo;
  }

  function eventDetailsHtml(p, inPanel) {
    var M = window.dhaddaManage;
    var d = eventDetail(p.id);
    var stat = M.eventStats()[p.id] || { n: 0, spent: 0, earned: 0 };
    var span = M.spanLabel(stat);
    var total = d.spent === 0 && d.earned > 0 ? d.earned : d.spent;
    var bar = d.cats.length ? '<div class="lg-stack" role="img" aria-label="Spending by category">' + d.cats.map(function (c) {
      var cat = S.catOf(c.id);
      return '<i style="flex:' + c.amount + ';background:' + S.colorOf('categories', cat.id, cat) + '" title="' + esc(cat.name) + '"></i>';
    }).join('') + '</div>' + d.cats.slice(0, 5).map(function (c) {
      var cat = S.catOf(c.id);
      return '<div class="side-kv"><span class="lg-cat"><i style="background:' + S.colorOf('categories', cat.id, cat) + '"></i>' + esc(cat.name) + '</span>' +
        '<b class="n">' + money(c.amount) + '</b></div>';
    }).join('') : '';
    var entries = d.list.slice(0, 12).map(function (t) {
      var cat = S.catOf(t.categoryId);
      return '<div class="side-kv"><span>' + esc(t.note || cat.name) + '<small class="lg-sub">' + esc(Cal.shortDate(t.date)) +
        (t.note ? ' · ' + esc(cat.name) : '') + '</small></span><b class="n">' +
        (t.type === 'income' ? money(t.amount, { sign: true }) : money(-t.amount)) + '</b></div>';
    }).join('');
    return (inPanel ? '' : '<div class="ch"><h2>Details</h2>' +
        '<button type="button" class="ib" data-lg-act="close" aria-label="Close details">' + icon('close', 18) + '</button></div>') +
      '<div class="side-big">' + glyphTile('events', p.id, p, 52) +
        '<div><small>' + esc(p.name) + (span ? ' · ' + esc(span) : '') + '</small>' +
        '<b class="n" style="color:' + (d.spent === 0 && d.earned > 0 ? 'var(--income)' : 'var(--spent)') + '">' + money(total) + '</b></div></div>' +
      '<div class="side-kv"><span>Entries</span><b class="n">' + d.list.length.toLocaleString('en-IN') + '</b></div>' +
      (bar ? '<div class="lg-hd">By category</div>' + bar : '') +
      (entries ? '<div class="lg-hd">Entries</div>' + entries +
        (d.list.length > 12 ? '<div class="side-note">and ' + (d.list.length - 12).toLocaleString('en-IN') + ' more in History</div>' : '')
        : '<p class="side-hint">No entries in this event yet.</p>') +
      '<div class="side-acts"><button type="button" class="btn" data-lg-act="edit-event" data-lg-id="' + esc(p.id) + '">' + icon('edit', 18) + 'Edit</button>' +
        '<button type="button" class="btn del" data-lg-act="delete-event" data-lg-id="' + esc(p.id) + '">' + icon('trash', 18) + 'Delete</button></div>';
  }

  function eventById(id) {
    return S.load().projects.filter(function (p) { return p.id === id; })[0];
  }

  function eventsSideHtml() {
    var p = state.event && eventById(state.event);
    if (state.event && !p) state.event = null;
    if (p) return eventDetailsHtml(p, false);
    return '<div class="ch"><h2>Events</h2></div>' +
      '<p class="side-hint" style="margin-top:0">Select an event to see its spending and entries, rename it, change its icon and colour, or delete it.</p>';
  }

  /* ---------- groups ---------- */

  function groupsHtml() {
    return '<section class="card"><div class="empty-state"><h2>Groups stay on your phone</h2>' +
      '<p>Groups are kept only on the phone and do not sync to the computer.</p></div></section>';
  }

  /* ---------- shell ---------- */

  function headHtml() {
    var action = state.tab === 'loans'
      ? '<button type="button" class="btn ghost mg-new" data-lg-add="1">' + icon('plus', 18) + 'Add loan</button>'
      : state.tab === 'events'
        ? '<button type="button" class="btn ghost mg-new" data-mg="new">' + icon('plus', 18) + 'New event</button>' : '';
    return '<h1>Ledger</h1>' + (action ? '<div class="ctl">' + action + '</div>' : '');
  }

  function toolsHtml() {
    var tabs = '<div class="seg lg-tabs" role="tablist">' + TABS.map(function (t) {
      return '<button type="button" role="tab" aria-selected="' + (t[0] === state.tab) + '" data-lg-tab="' + t[0] + '"' +
        (t[0] === state.tab ? ' class="on"' : '') + '>' + t[1] + '</button>';
    }).join('') + '</div>';
    if (state.tab !== 'loans') return tabs;
    var chips = '<div class="lg-chips">' + STATUSES.map(function (s) {
      return '<button type="button" class="chip' + (s[0] === state.status ? ' on' : '') + '" aria-pressed="' + (s[0] === state.status) +
        '" data-lg-status="' + s[0] + '">' + s[1] + '</button>';
    }).join('') + '</div>';
    var dir = '<label class="sel' + (state.dir !== 'all' ? ' on' : '') + '"><select id="lg-dir" aria-label="Lent or borrowed">' +
      DIRECTIONS.map(function (d) {
        return '<option value="' + d[0] + '"' + (d[0] === state.dir ? ' selected' : '') + '>' + d[1] + '</option>';
      }).join('') + '</select>' + icon('chevron-down', 18) + '</label>';
    return tabs + chips + dir + '<input class="page-search" id="lg-q" type="search" placeholder="Search people" autocomplete="off" aria-label="Search people" value="' + esc(state.query) + '">';
  }

  function bodyHtml() {
    if (state.tab === 'groups') return groupsHtml();
    return '<div class="hist-grid"><div class="hist-main"><section class="card" id="hist-results"></section></div>' +
      '<aside class="hist-side"><section class="card pad lg-side" id="hist-side"></section></aside></div>';
  }

  function build(screen) {
    screen.innerHTML = '<div class="page"><div class="head" id="lg-head"></div>' +
      '<div class="g"><section class="card kpi eq span-12" id="lg-kpi"></section></div>' +
      '<div class="hist-tools lg-tools" id="lg-tools"></div>' + bodyHtml() + '</div>';
    screen.__lgTab = state.tab;
    var tools = screen.querySelector('#lg-tools');
    tools.innerHTML = toolsHtml();
  }

  function fillSide(screen) {
    var side = screen.querySelector('#hist-side');
    if (!side) return;
    if (state.tab === 'events' && window.dhaddaManage.isEditing() && isWide()) return; // the editor is open there
    side.innerHTML = state.tab === 'events' ? eventsSideHtml() : loansSideHtml();
  }

  function fill(screen) {
    screen.querySelector('#lg-head').innerHTML = headHtml();
    screen.querySelector('#lg-kpi').innerHTML = kpiHtml();
    var results = screen.querySelector('#hist-results');
    if (results) results.innerHTML = state.tab === 'events' ? eventsHtml() : loansHtml();
    fillSide(screen);
  }

  function renderLedger(screen) {
    screenRef = screen;
    bind(screen);
    if (!S.load().loaded) {
      screen.innerHTML = '<div class="page"><div class="head"><h1>Ledger</h1></div><div class="g"><section class="card span-12"><div class="skeleton" style="height:240px"></div></section></div></div>';
      return;
    }
    if (screen.__lgTab !== state.tab || !screen.querySelector('#lg-kpi')) build(screen);
    if (state.tab === 'events') {
      window.dhaddaManage.attachEvents(screen, { sideHtml: eventsSideHtml });
    }
    fill(screen);
  }

  function setTab(screen, tab) {
    if (tab === state.tab) return;
    if (state.tab === 'events') window.dhaddaManage.close();
    state.tab = tab;
    renderLedger(screen);
    window.dispatchEvent(new CustomEvent('dhadda:ledger-tab', { detail: { tab: tab } }));
  }

  /* ---------- selecting ---------- */

  function selectLoan(screen, id) {
    if (!isWide()) { state.loan = id; openSlide(id); return; }
    state.loan = state.loan === id ? null : id;
    var prev = screen.querySelector('.lg-loan.on');
    if (prev) prev.classList.remove('on');
    if (state.loan) {
      var row = screen.querySelector('.lg-loan[data-lg-loan="' + CSS.escape(state.loan) + '"]');
      if (row) row.classList.add('on');
    }
    fillSide(screen);
  }

  function selectEvent(screen, id) {
    if (window.dhaddaManage.isEditing()) window.dhaddaManage.close();
    if (!isWide()) { state.event = id; openSlide(id); return; }
    state.event = state.event === id ? null : id;
    var prev = screen.querySelector('.lg-event.on');
    if (prev) prev.classList.remove('on');
    if (state.event) {
      var row = screen.querySelector('.lg-event[data-lg-event="' + CSS.escape(state.event) + '"]');
      if (row) row.classList.add('on');
    }
    fillSide(screen);
  }

  /* On a narrow window the details open in the slide-over, as in History. */
  function openSlide(id) {
    var P = window.dhaddaPanel;
    var html, title;
    if (state.tab === 'events') {
      var p = eventById(id);
      if (!p) return;
      html = eventDetailsHtml(p, true); title = p.name;
    } else {
      var row = rowById(id);
      if (!row) return;
      html = loanDetailsHtml(row, true); title = row.person;
    }
    P.open({ title: title, html: html, onAction: function () {} });
    var el = P.el();
    if (!el.__lgBound) {
      el.__lgBound = true;
      el.addEventListener('click', function (event) {
        var button = event.target.closest('[data-lg-act]');
        if (button && el.contains(button)) act(button.getAttribute('data-lg-act'), button.getAttribute('data-lg-id'));
      });
    }
  }

  /* ---------- actions ---------- */

  function act(name, id) {
    if (name === 'close') {
      state.loan = null; state.event = null;
      if (window.dhaddaManage.isEditing()) window.dhaddaManage.close();
      if (screenRef) renderLedger(screenRef);
    } else if (name === 'repay' || name === 'topup') {
      window.dispatchEvent(new CustomEvent('dhadda:loan-action', { detail: { id: id, action: name } }));
    } else if (name === 'remind') {
      window.dispatchEvent(new CustomEvent('dhadda:loan-remind', { detail: { id: id } }));
    } else if (name === 'settle') {
      window.dispatchEvent(new CustomEvent('dhadda:settle-loan', { detail: { id: id } }));
    } else if (name === 'delete') {
      deleteLoan(id);
    } else if (name === 'edit-event') {
      window.dhaddaPanel.isOpen() && window.dhaddaPanel.close();
      window.dhaddaManage.editEvent(id, false);
    } else if (name === 'delete-event') {
      window.dhaddaPanel.isOpen() && window.dhaddaPanel.close();
      window.dhaddaManage.editEvent(id, true);
    }
  }

  /* Delete a loan like the phone (deleteLoanWithUndo): gone from the list at
     once, an Undo toast for a few seconds, and only when it ends is the phone
     sent the delete (what Store.deleteLoan writes: the loan's tombstone; its
     repayments and top-ups live inside the loan there). Undo sends nothing. A
     page closed meanwhile sends the delete, as the phone has already done it. */
  function deleteLoan(id) {
    var row = rowById(id);
    if (!row) return;
    var name = row.person === 'Unknown' ? '' : row.person;
    var job = { id: id, done: false };
    hidden[id] = true;
    hiddenRev++;
    if (state.loan === id) state.loan = null;
    if (window.dhaddaPanel.isOpen()) window.dhaddaPanel.close();
    if (screenRef) renderLedger(screenRef);
    window.dhaddaToast.show({
      text: name ? name + ' loan deleted' : 'Loan deleted', action: 'Undo', duration: UNDO_MS,
      onAction: function () {
        job.done = true;
        delete hidden[id];
        hiddenRev++;
        if (screenRef && screenRef.getAttribute('data-route') === 'ledger') renderLedger(screenRef);
      },
      onDone: function () { sendDelete(job); }
    });
  }

  function sendDelete(job) {
    if (job.done) return;
    job.done = true;
    function restore() {
      delete hidden[job.id];
      hiddenRev++;
      if (screenRef && screenRef.getAttribute('data-route') === 'ledger') renderLedger(screenRef);
    }
    window.dhaddaWrite.commit([{ t: 'loan', id: job.id, data: {}, d: 1 }]).then(function (ms) {
      if (ms === -1) restore();
    }, restore);
  }

  window.addEventListener('pagehide', function () { window.dhaddaToast.flush(); });

  /* ---------- events from the page ---------- */

  function bind(screen) {
    if (screen.__lentBound) return;
    screen.__lentBound = true;
    screen.addEventListener('input', function (event) {
      if (event.target.id !== 'lg-q') return;
      var value = event.target.value;
      clearTimeout(searchTimer);
      searchTimer = setTimeout(function () {
        state.query = value;
        var results = screen.querySelector('#hist-results');
        if (!results || state.tab !== 'loans') return;
        results.innerHTML = loansHtml();
        fillSide(screen);
      }, 160);
    });
    screen.addEventListener('change', function (event) {
      if (event.target.id !== 'lg-dir') return;
      state.dir = event.target.value;
      event.target.closest('.sel').classList.toggle('on', state.dir !== 'all');
      fill(screen);
    });
    screen.addEventListener('click', function (event) {
      var add = event.target.closest('[data-lg-add]');
      if (add && screen.contains(add)) {
        window.dispatchEvent(new CustomEvent('dhadda:add-loan', { detail: { kind: state.dir === 'borrowed' ? 'borrowed' : 'lent' } }));
        return;
      }
      var tab = event.target.closest('[data-lg-tab]');
      if (tab && screen.contains(tab)) { setTab(screen, tab.getAttribute('data-lg-tab')); return; }
      var status = event.target.closest('[data-lg-status]');
      if (status && screen.contains(status)) {
        state.status = status.getAttribute('data-lg-status');
        screen.querySelector('#lg-tools').innerHTML = toolsHtml();
        var q = screen.querySelector('#lg-q');
        if (q) q.value = state.query;
        fill(screen);
        return;
      }
      var button = event.target.closest('[data-lg-act]');
      if (button && screen.contains(button)) { act(button.getAttribute('data-lg-act'), button.getAttribute('data-lg-id')); return; }
      var loan = event.target.closest('[data-lg-loan]');
      if (loan && screen.contains(loan)) { selectLoan(screen, loan.getAttribute('data-lg-loan')); return; }
      var ev = event.target.closest('[data-lg-event]');
      if (ev && screen.contains(ev)) selectEvent(screen, ev.getAttribute('data-lg-event'));
    });
    screen.addEventListener('keydown', function (event) {
      if (event.key !== 'Enter') return;
      var row = event.target.closest && event.target.closest('.lg-row[data-lg-loan],.lg-row[data-lg-event]');
      if (row && event.target === row) row.click();
    });
  }

  window.dhaddaLedger = { tab: function () { return state.tab; } };
  window.dhaddaRouter.register('ledger', renderLedger);
})();
