/* Writes to the phone. The computer keeps nothing: a change is a set of
   records pushed to the phone (one request, however many), which applies
   them like any other device's and sends them back to every paired page.
   Records have exactly the fields the phone writes (lib/models.dart). */
(function () {
  'use strict';

  function uuid() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') return window.crypto.randomUUID();
    var s = '';
    for (var i = 0; i < 32; i++) {
      if (i === 12) s += '4'; else s += Math.floor(Math.random() * 16).toString(16);
      if (i === 7 || i === 11 || i === 15 || i === 19) s += '-';
    }
    return s;
  }

  function copy(source, changes) {
    var out = {};
    Object.keys(source).forEach(function (key) { out[key] = source[key]; });
    Object.keys(changes || {}).forEach(function (key) { out[key] = changes[key]; });
    return out;
  }

  /* An entry exactly as the phone stores it (Txn.toJson). */
  function txnData(t) {
    var data = {
      id: t.id, type: t.type, amount: t.amount, categoryId: t.categoryId || 'other',
      date: t.date, note: t.note || '', mode: t.mode || 'cash', accountId: t.accountId || '',
      projectId: t.projectId || '', ledgerId: t.ledgerId || 'ledger_personal'
    };
    if (t.merchant) data.merchant = t.merchant;
    return data;
  }

  /* Push records: [{t, id, data, d, parent}]. Resolves with the milliseconds
     the change took, or -1 when the computer is not paired. */
  function commit(list) {
    var sync = window.DhaddaSync;
    if (!sync || !sync.isPaired() || typeof sync.setLocalMany !== 'function' || !list.length) {
      return Promise.resolve(-1);
    }
    var started = performance.now();
    return sync.setLocalMany(list).then(function () {
      var ms = Math.round(performance.now() - started);
      window.__lastWriteMs = ms;
      return ms;
    });
  }

  window.dhaddaWrite = { uuid: uuid, copy: copy, txnData: txnData, commit: commit };
})();
