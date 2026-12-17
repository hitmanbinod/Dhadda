/* Profile menu > Export: a CSV of the entries, saved by the browser. The
   columns and format are the phone's own export (FileSync.buildCsv with the
   account column): date, type, amount, category, mode, note, account. The
   file is built here from what the phone sent and goes nowhere else. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var form = null;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function pad(n, width) { var s = String(n); while (s.length < (width || 2)) s = '0' + s; return s; }

  /* RFC 4180 quoting, as the phone does it. */
  function field(value) {
    var s = String(value == null ? '' : value);
    return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s;
  }
  /* plainMoney(): whole amounts without decimals, others with two. */
  function plainMoney(value) {
    var cents = Math.round(Math.abs(value) * 100 + 1e-6);
    if (cents === 0) return '0';
    var sign = value < 0 ? '-' : '';
    var frac = pad(cents % 100);
    return cents % 100 === 0 ? sign + Math.floor(cents / 100) : sign + Math.floor(cents / 100) + '.' + frac;
  }
  /* Dart's DateTime.toIso8601String() for a local time. */
  function isoLocal(ms) {
    var d = new Date(ms);
    return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + 'T' + pad(d.getHours()) + ':' +
      pad(d.getMinutes()) + ':' + pad(d.getSeconds()) + '.' + pad(d.getMilliseconds(), 3);
  }

  function buildCsv(txns) {
    var lines = ['date,type,amount,category,mode,note,account'];
    for (var i = 0; i < txns.length; i++) {
      var t = txns[i];
      lines.push([isoLocal(t.date), t.type, plainMoney(t.amount || 0), S.catOf(t.categoryId).name,
        t.mode || 'cash', t.note || '', S.paymentName(t)].map(field).join(','));
    }
    return lines.join('\n') + '\n';
  }

  function fileName() {
    var now = new Date();
    var month = now.getMonth() + 1;
    return 'dhadda-' + now.getFullYear() + '-' + (month < 10 ? '0' : '') + month + '.csv';
  }

  /* The entries for the form's period and account, newest first. */
  function entries() {
    var H = window.dhaddaHistory;
    if (form.period === 'view') return H.currentList();
    var account = form.account === 'all' ? null : form.account;
    if (form.period === 'all') {
      var all = S.derived().sorted;
      return account ? all.filter(function (t) { return t.ledgerId === account; }) : all;
    }
    var range = H.periodRange(form.period);
    return S.txnsIn(range[0], range[1], account);
  }

  function save(text, name) {
    var blob = new Blob([text], { type: 'text/csv;charset=utf-8' });
    var link = document.createElement('a');
    link.href = URL.createObjectURL(blob);
    link.download = name;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(function () { URL.revokeObjectURL(link.href); }, 1000);
  }

  function opt(value, label, current) {
    return '<option value="' + esc(value) + '"' + (value === current ? ' selected' : '') + '>' + esc(label) + '</option>';
  }

  function bodyHtml() {
    var H = window.dhaddaHistory;
    var onView = form.hasView;
    var periods = (onView ? opt('view', 'As filtered in History', form.period) : '') +
      H.PERIODS.map(function (p) { return opt(p.id, p.label, form.period); }).join('');
    var accounts = opt('all', 'All accounts', form.account) + S.accounts().filter(function (a) { return a.id; })
      .map(function (a) { return opt(a.id, a.name, form.account); }).join('');
    var count = entries().length;
    return '<p class="ln-line">A spreadsheet file of your entries, saved on this PC. Nothing is sent anywhere else.</p>' +
      '<div class="dw-label">Period</div>' +
      '<label class="sel on"><select id="ex-period" aria-label="Period">' + periods + '</select>' + icon('chevron-down', 18) + '</label>' +
      (form.period === 'view' ? '' : '<div class="dw-label">Account</div>' +
        '<label class="sel on"><select id="ex-account" aria-label="Account">' + accounts + '</select>' + icon('chevron-down', 18) + '</label>') +
      '<div class="side-kv ex-count"><span>Entries</span><b class="n" id="ex-count">' + count.toLocaleString('en-IN') + '</b></div>' +
      '<div class="mg-hint ok" id="ex-done" role="status">' + esc(form.done || '') + '</div>' +
      '<button type="button" class="dw-save" data-pn="ex-go"' + (count ? '' : ' disabled') + '>Download CSV</button>';
  }

  function open() {
    var H = window.dhaddaHistory;
    var route = document.getElementById('screen') && document.getElementById('screen').getAttribute('data-route');
    var hasView = !!(H && route === 'history' && H.isEntriesView() && H.filterLabel());
    form = { period: hasView ? 'view' : 'all', account: 'all', hasView: hasView, done: '' };
    window.dhaddaPanel.open({
      title: 'Export', html: bodyHtml(),
      onAction: function (act) { if (act === 'ex-go') download(); },
      onChange: function (event) {
        if (event.target.id === 'ex-period') form.period = event.target.value;
        else if (event.target.id === 'ex-account') form.account = event.target.value;
        else return;
        form.done = '';
        window.dhaddaPanel.setBody(bodyHtml());
      },
      onClose: function () { form = null; }
    });
  }

  function download() {
    var list = entries();
    if (!list.length) return;
    var name = fileName();
    save(buildCsv(list), name);
    form.done = 'Saved ' + list.length.toLocaleString('en-IN') + (list.length === 1 ? ' entry' : ' entries') + ' as ' + name + '.';
    var hint = window.dhaddaPanel.el().querySelector('#ex-done');
    if (hint) hint.textContent = form.done;
  }

  /* The profile button in the top bar opens a small menu: Export, and the
     phone's Settings pages that work on the computer too. */
  document.addEventListener('click', function (event) {
    var button = event.target.closest && event.target.closest('#account-btn');
    if (!button) return;
    window.dhaddaMenu.open(button, [
      { id: 'export', label: 'Export' },
      { id: 'methods', label: 'Payment methods' },
      { id: 'rules', label: 'Auto-category rules' }
    ], function (id) {
      if (id === 'export') open();
      else if (id === 'methods') window.dhaddaPayMethods.open();
      else if (id === 'rules') window.dhaddaRules.open();
    });
  });

  window.dhaddaExport = { open: open, buildCsv: buildCsv, plainMoney: plainMoney, isoLocal: isoLocal };
})();
