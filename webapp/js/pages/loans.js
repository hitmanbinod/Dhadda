/* Ledger actions: Add loan, Repayment, Top up and Settle, in the slide-over
   panel. Fields, validation and the records written follow the phone
   (lib/screens/add_loan_screen.dart, lent_screen.dart and Store.addLoan /
   addBorrow / setReminderAt / addRepayment / lendMore). A repayment or top-up
   is its own record that names its loan (`parent`), as on the phone. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var form = null; // the open panel: {kind, ...}

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function D() { return window.dhaddaDrawer; }
  function loanById(id) { return S.load().loans.filter(function (l) { return l.id === id; })[0]; }
  function pad(n) { return (n < 10 ? '0' : '') + n; }

  /* The five most recent people, as the phone's chips (it shows six). */
  function recentPeople() {
    var seen = {}, names = [];
    S.load().loans.slice().sort(function (a, b) { return (b.dateLent || 0) - (a.dateLent || 0); }).forEach(function (loan) {
      var name = (loan.person || '').trim();
      if (!name || seen[name] || names.length >= 6) return;
      seen[name] = true;
      names.push(name);
    });
    return names;
  }

  /* ---------- Add loan ---------- */

  function addHtml() {
    var DF = window.dhaddaDateField;
    var borrowed = form.borrowed;
    var ledgers = S.load().ledgers.slice().sort(function (a, b) { return (a.sortOrder || 0) - (b.sortOrder || 0); });
    var people = recentPeople();
    var tomorrow = Date.now() + 86400000;
    return '<div class="dw-seg ln-kind" id="ln-kind">' +
        '<button type="button" data-pn="ln-kind" data-k="lent"' + (!borrowed ? ' class="on"' : '') + '>Lent</button>' +
        '<button type="button" data-pn="ln-kind" data-k="borrowed"' + (borrowed ? ' class="on"' : '') + '>Borrowed</button></div>' +
      '<label class="dw-amount"><span class="cur">' + esc(window.currencySymbol()) + '</span><input id="ln-amount" inputmode="decimal" autocomplete="off" placeholder="0" value="' + esc(form.amount) + '"></label>' +
      '<label class="dw-label" for="ln-person">Person</label>' +
      '<input class="dw-note ln-field" id="ln-person" autocomplete="off" placeholder="Person name" value="' + esc(form.person) + '">' +
      (people.length ? '<div class="dw-chips ln-people">' + people.map(function (name) {
        return '<button type="button" class="chip" data-pn="ln-person" data-name="' + esc(name) + '">' + esc(name) + '</button>';
      }).join('') + '</div>' : '') +
      '<div class="dw-label">' + (borrowed ? 'Borrowed on' : 'Lent on') + '</div>' + DF.html('ln-date', form.date, 'Date') +
      '<div class="dw-label">Account</div>' +
      '<label class="sel on"><select id="ln-acct" aria-label="Account">' + ledgers.map(function (l) {
        return '<option value="' + esc(l.id) + '"' + (l.id === form.ledgerId ? ' selected' : '') + '>' + esc(l.name || l.id) + '</option>';
      }).join('') + '</select>' + icon('chevron-down', 18) + '</label>' +
      '<input class="dw-note ln-field" id="ln-note" autocomplete="off" placeholder="Note" value="' + esc(form.note) + '">' +
      '<div class="dw-label">Remind me</div>' +
      '<div class="ln-remind"><button type="button" class="chip' + (form.remind ? ' on' : '') + '" data-pn="ln-remind" aria-pressed="' + form.remind + '">' +
        (form.remind ? 'Remind once' : 'Off') + '</button>' +
      '<span class="ln-when"' + (form.remind ? '' : ' hidden') + '>' + DF.html('ln-rdate', form.remindAt || tomorrow, 'Reminder date') +
        '<input type="time" class="ln-time" id="ln-rtime" aria-label="Reminder time" value="' + esc(form.remindTime) + '"></span></div>' +
      '<div class="mg-hint err" id="ln-err" role="alert">' + esc(form.error || '') + '</div>' +
      '<button type="button" class="dw-save" data-pn="ln-save">Save</button>';
  }

  function openAdd(kind) {
    var home = window.dhaddaHome && window.dhaddaHome.state.account;
    form = {
      kind: 'add', borrowed: kind === 'borrowed', amount: '', person: '', note: '', date: Date.now(),
      ledgerId: home || 'ledger_personal', remind: false, remindAt: 0, remindTime: '09:00', error: ''
    };
    window.dhaddaPanel.open({
      title: 'Add loan', html: addHtml(), focus: '#ln-amount',
      onAction: onAction, onInput: onInput, onChange: onChange, onClose: function () { form = null; },
      onKey: function (event) { if (event.key === 'Enter' && event.target.tagName === 'INPUT') { event.preventDefault(); onAction('ln-save'); } }
    });
  }

  /* Keep what was typed when the panel redraws for a toggle. */
  function syncFields() {
    var root = window.dhaddaPanel.el();
    function val(id) { var el = root.querySelector(id); return el ? el.value : null; }
    var amount = val('#ln-amount'); if (amount !== null) form.amount = amount;
    var person = val('#ln-person'); if (person !== null) form.person = person;
    var note = val('#ln-note'); if (note !== null) form.note = note;
    var acct = val('#ln-acct'); if (acct !== null) form.ledgerId = acct;
    var time = val('#ln-rtime'); if (time) form.remindTime = time;
    var day = window.dhaddaDateField.read(root, 'ln-date'); if (day != null) form.date = day;
    var rday = window.dhaddaDateField.read(root, 'ln-rdate'); if (rday != null) form.remindAt = rday;
  }

  function save() {
    syncFields();
    var amount = D().parseAmount(form.amount);
    var name = form.person.trim();
    if (!name || !amount) {
      form.error = 'Need a name and a valid amount';
      var err = window.dhaddaPanel.el().querySelector('#ln-err');
      if (err) err.textContent = form.error;
      return;
    }
    var W = window.dhaddaWrite;
    var id = W.uuid();
    var remindAt = 0;
    if (form.remind) {
      var t = form.remindTime.split(':');
      var day = new Date(form.remindAt);
      remindAt = new Date(day.getFullYear(), day.getMonth(), day.getDate(), Number(t[0]) || 9, Number(t[1]) || 0).getTime();
    }
    var data = {
      id: id, person: name, kind: form.borrowed ? 'borrowed' : 'lent', lent: amount,
      dateLent: window.dhaddaDateField.withTimeOf(form.date, Date.now()), dueDate: null,
      note: form.note.trim(), remindAt: remindAt, ledgerId: form.ledgerId
    };
    window.dhaddaPanel.close();
    return W.commit([{ t: 'loan', id: id, data: data }]);
  }

  /* ---------- Repayment, Top up, Settle ---------- */

  function actionHtml() {
    var loan = loanById(form.loanId);
    var DF = window.dhaddaDateField;
    var pending = S.loanPending(loan);
    if (form.kind === 'settle') {
      return '<p class="ln-line">' + (loan.kind === 'borrowed' ? 'Mark the remaining ' : 'Record the remaining ') +
        '<b class="n">' + money(pending) + '</b>' + (loan.kind === 'borrowed' ? ' as paid back to ' : ' as repaid by ') + '<b>' + esc(loan.person) + '</b>?</p>' +
        '<div class="dw-acts"><button type="button" class="btn" data-pn="close">Cancel</button>' +
        '<button type="button" class="btn dw-yes" data-pn="ln-settle">Settle</button></div>';
    }
    var repay = form.kind === 'repay';
    return '<p class="ln-line"><b>' + esc(loan.person) + '</b> · pending <span class="n">' + money(pending) + '</span></p>' +
      '<label class="dw-amount"><span class="cur">' + esc(window.currencySymbol()) + '</span><input id="ln-amount" inputmode="decimal" autocomplete="off" placeholder="0" value="' + esc(form.amount) + '"></label>' +
      (repay ? '' : '<div class="dw-label">Date</div>' + DF.html('ln-date', form.date, 'Date')) +
      '<input class="dw-note ln-field" id="ln-note" autocomplete="off" placeholder="Note" value="' + esc(form.note) + '">' +
      '<div class="mg-hint err" id="ln-err" role="alert"></div>' +
      '<button type="button" class="dw-save" data-pn="ln-save">Save</button>';
  }

  function openAction(id, action) {
    var loan = loanById(id);
    if (!loan) return;
    var pending = S.loanPending(loan);
    var borrowed = loan.kind === 'borrowed';
    form = {
      kind: action, loanId: id, amount: action === 'repay' ? D().cleanAmount(pending) : '', note: '', date: Date.now()
    };
    var title = action === 'repay' ? (borrowed ? 'Paid back' : 'Repayment')
      : action === 'topup' ? (borrowed ? 'Borrowed more' : 'Lent more') : 'Settle up';
    window.dhaddaPanel.open({
      title: title, html: actionHtml(), focus: '#ln-amount',
      onAction: onAction, onInput: onInput, onChange: onChange, onClose: function () { form = null; },
      onKey: function (event) { if (event.key === 'Enter' && event.target.tagName === 'INPUT') { event.preventDefault(); onAction('ln-save'); } }
    });
  }

  function child(type, loan, amount, date, note) {
    var W = window.dhaddaWrite;
    var id = W.uuid();
    return { t: type, id: id, parent: loan.id, data: { id: id, amount: amount, date: date, note: note } };
  }

  function saveAction() {
    var loan = loanById(form.loanId);
    if (!loan) { window.dhaddaPanel.close(); return; }
    syncFields();
    var amount = D().parseAmount(form.amount);
    if (!amount) {
      var err = window.dhaddaPanel.el().querySelector('#ln-err');
      if (err) err.textContent = 'Enter an amount';
      return;
    }
    var note = form.note.trim();
    var row = form.kind === 'repay' ? child('repay', loan, amount, Date.now(), note)
      : child('topup', loan, amount, window.dhaddaDateField.withTimeOf(form.date, Date.now()), note);
    window.dhaddaPanel.close();
    return window.dhaddaWrite.commit([row]);
  }

  function settle() {
    var loan = loanById(form.loanId);
    var pending = loan && S.loanPending(loan);
    window.dhaddaPanel.close();
    if (!loan || !(pending > 0)) return;
    return window.dhaddaWrite.commit([child('repay', loan, Math.round(pending * 100) / 100, Date.now(), '')]);
  }

  /* ---------- panel events ---------- */

  function onAction(act, el) {
    if (!form) return;
    if (act === 'ln-save') { if (form.kind === 'add') save(); else saveAction(); return; }
    if (act === 'ln-settle') { settle(); return; }
    if (act === 'ln-kind') {
      syncFields();
      form.borrowed = el.getAttribute('data-k') === 'borrowed';
      window.dhaddaPanel.setBody(addHtml());
      return;
    }
    if (act === 'ln-person') {
      var field = window.dhaddaPanel.el().querySelector('#ln-person');
      field.value = el.getAttribute('data-name');
      form.person = field.value;
      return;
    }
    if (act === 'ln-remind') {
      syncFields();
      form.remind = !form.remind;
      if (form.remind && !form.remindAt) form.remindAt = Date.now() + 86400000;
      window.dhaddaPanel.setBody(addHtml());
    }
  }

  function onInput(event) {
    if (event.target.id === 'ln-amount') {
      var cleaned = D().cleanAmount(event.target.value);
      if (cleaned !== event.target.value) event.target.value = cleaned;
    }
  }
  function onChange(event) {
    var root = window.dhaddaPanel.el();
    if (event.target.closest && event.target.closest('.df')) {
      window.dhaddaDateField.refit(root, event.target.closest('.df').getAttribute('data-df'));
    }
  }

  window.addEventListener('dhadda:add-loan', function (event) {
    openAdd(event.detail && event.detail.kind);
  });
  window.addEventListener('dhadda:loan-action', function (event) {
    openAction(event.detail.id, event.detail.action);
  });
  window.addEventListener('dhadda:settle-loan', function (event) {
    openAction(event.detail && event.detail.id, 'settle');
  });
})();
