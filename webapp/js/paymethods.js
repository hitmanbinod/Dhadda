/* Payment methods (Cash, Bank, Card, E-wallet, your own): the list, and
   Merge. A method's menu has Merge, which moves its entries to another
   active method and archives it, as the phone's Settings > Payment methods
   does (lib/screens/accounts_screen.dart _merge, Store.mergeAccount).

   Written as plain records the phone accepts like any other device's: each
   entry of the merged method gets the target's id and the target type's
   payment (modeForAccountType), and the merged method's record is saved
   archived, with its name, type and colour unchanged. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var mergeFrom = null; // id of the method being merged, while that panel is open

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  /* Store.modeForAccountType */
  function modeFor(type) {
    return type === 'bank' ? 'bank' : type === 'card' ? 'card' : type === 'wallet' ? 'ewallet' : 'cash';
  }
  /* Txn.effectiveAccountId: an entry without a method uses its payment's own. */
  function effectiveId(t) {
    return t.accountId || ({ bank: 'acct_bank', card: 'acct_card', ewallet: 'acct_ewallet' }[t.mode] || 'acct_cash');
  }
  function methods() {
    return S.load().accts.slice().sort(function (a, b) { return (a.sortOrder || 0) - (b.sortOrder || 0); });
  }
  function active() { return methods().filter(function (a) { return !a.archived; }); }
  function byId(id) { return methods().filter(function (a) { return a.id === id; })[0]; }
  function counts() {
    var n = {};
    S.load().txns.forEach(function (t) { var id = effectiveId(t); n[id] = (n[id] || 0) + 1; });
    return n;
  }

  /* ---------- the list ---------- */

  function rowHtml(a, n, archived) {
    return '<div class="row mg-row le-row" data-pm="' + esc(a.id) + '">' +
      '<div class="t"><b>' + esc(a.name) + '</b><small>' + esc(a.type + ' · ' + (n[a.id] || 0) +
        ((n[a.id] || 0) === 1 ? ' entry' : ' entries') + (archived ? ' · archived' : '')) + '</small></div>' +
      '<button type="button" class="ib" data-pn="pm-menu" data-id="' + esc(a.id) + '" aria-haspopup="menu" aria-label="' +
        esc(a.name) + ' menu">' + icon('moreVertical', 18) + '</button></div>';
  }

  function listHtml() {
    var n = counts(), live = active(), old = methods().filter(function (a) { return a.archived; });
    return (live.length ? '<div class="le-list">' + live.map(function (a) { return rowHtml(a, n, false); }).join('') + '</div>'
        : '<div class="le-empty">No payment methods</div>') +
      (old.length ? '<div class="dw-label">Archived</div><div class="le-list">' +
        old.map(function (a) { return rowHtml(a, n, true); }).join('') + '</div>' : '');
  }

  function open() {
    mergeFrom = null;
    window.dhaddaPanel.open({
      title: 'Payment methods', html: listHtml(),
      onAction: function (act, el) {
        if (act !== 'pm-menu') return;
        var id = el.getAttribute('data-id');
        window.dhaddaMenu.open(el, [{ id: 'merge', label: 'Merge' }], function (pick) {
          if (pick === 'merge') openMerge(id);
        });
      }
    });
  }

  /* ---------- Merge ---------- */

  function mergeHtml(source, targets, chosen) {
    return '<p class="ln-line"><b>' + esc(source.name) + '</b></p>' +
      '<div class="dw-label">Target method</div>' +
      '<label class="sel on"><select id="pm-target" aria-label="Target method">' + targets.map(function (a) {
        return '<option value="' + esc(a.id) + '"' + (a.id === chosen ? ' selected' : '') + '>' + esc(a.name) + '</option>';
      }).join('') + '</select>' + icon('chevron-down', 18) + '</label>' +
      '<button type="button" class="dw-save" data-pn="pm-merge">Merge</button>';
  }

  function openMerge(id) {
    var source = byId(id);
    if (!source) return;
    var targets = active().filter(function (a) { return a.id !== id; });
    if (!targets.length) {
      window.dhaddaToast.show({ text: 'There is no other active payment method to merge into.' });
      return;
    }
    mergeFrom = id;
    window.dhaddaPanel.open({
      title: 'Merge', html: mergeHtml(source, targets, targets[0].id), focus: '#pm-target',
      onAction: function (act) {
        if (act !== 'pm-merge') return;
        var picked = window.dhaddaPanel.el().querySelector('#pm-target').value;
        window.dhaddaPanel.close();
        merge(id, picked);
      },
      onClose: function () { mergeFrom = null; }
    });
  }

  /* The records of Store.mergeAccount, as plain writes. */
  function records(sourceId, targetId) {
    var source = byId(sourceId), target = byId(targetId), W = window.dhaddaWrite;
    if (!source || !target || sourceId === targetId) return [];
    var mode = modeFor(target.type);
    var list = [];
    S.load().txns.forEach(function (t) {
      if (effectiveId(t) !== sourceId) return;
      list.push({ t: 'txn', id: t.id, data: W.txnData(W.copy(t, { accountId: targetId, mode: mode })) });
    });
    list.push({ t: 'acct', id: sourceId, data: {
      id: source.id, name: source.name, type: source.type, color: source.color || 0,
      sortOrder: source.sortOrder || 0, archived: true
    } });
    return list;
  }

  function merge(sourceId, targetId) {
    var list = records(sourceId, targetId);
    if (!list.length) return Promise.resolve();
    return window.dhaddaWrite.commit(list);
  }

  window.dhaddaPayMethods = { open: open, openMerge: openMerge, records: records, modeFor: modeFor };
})();
