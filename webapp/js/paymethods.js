/* Payment methods (Cash, Bank, Card, E-wallet, your own): the phone's
   Settings > Payment methods screen (lib/screens/accounts_screen.dart) as a
   slide-over: the ordered list with drag handle, colour dot, name, "<Kind> .
   N entries" and Delete / Archive / Merge buttons, Add, the Archived section
   (Unarchive, Merge) and the New / Edit payment method sheet. Each action
   writes the records the phone's own store methods produce (addAccount,
   updateAccount, archiveAccount, deleteAccount with its tombstone,
   reorderAccounts, mergeAccount), as plain acct / txn records the phone
   accepts like any other device's (lib/sync/lan_store_adapter.dart). */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var TYPES = ['cash', 'bank', 'card', 'wallet', 'other'];
  var UNDO_MS = 5000;
  var ui = null;      // {mode: 'list'|'edit'|'merge'|'delete', ...} while the panel is open
  var hidden = {};    // deleted, waiting for the Undo toast to end

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function W() { return window.dhaddaWrite; }
  function say(text) { window.dhaddaToast.show({ text: text }); }

  /* Store.modeForAccountType */
  function modeFor(type) {
    return type === 'bank' ? 'bank' : type === 'card' ? 'card' : type === 'wallet' ? 'ewallet' : 'cash';
  }
  /* Txn.effectiveAccountId: an entry without a method uses its payment's own. */
  function effectiveId(t) {
    return t.accountId || ({ bank: 'acct_bank', card: 'acct_card', ewallet: 'acct_ewallet' }[t.mode] || 'acct_cash');
  }
  /* The kind under each name, as the phone's _typeLabel. */
  function typeLabel(type) {
    return { cash: 'Cash', bank: 'Bank', card: 'Card', wallet: 'E-wallet', ewallet: 'E-wallet' }[type] || type;
  }

  function methods() {
    return S.load().accts.filter(function (a) { return !hidden[a.id]; })
      .sort(function (a, b) { return (a.sortOrder || 0) - (b.sortOrder || 0); });
  }
  function active() { return methods().filter(function (a) { return !a.archived; }); }
  function archived() { return methods().filter(function (a) { return a.archived; }); }
  function byId(id) { return methods().filter(function (a) { return a.id === id; })[0]; }

  /* Entries per method, once per data version. */
  var memo = { version: -1, n: {} };
  function counts() {
    var data = S.load();
    if (memo.version === data.version) return memo.n;
    var n = {};
    data.txns.forEach(function (t) { var id = effectiveId(t); n[id] = (n[id] || 0) + 1; });
    memo = { version: data.version, n: n };
    return n;
  }
  function entriesText(n) { return n + ' ' + (n === 1 ? 'entry' : 'entries'); }

  /* The record as the phone stores it (Account.toJson). */
  function acctData(a, changes) {
    var out = { id: a.id, name: a.name, type: a.type, color: a.color || 0, sortOrder: a.sortOrder || 0, archived: !!a.archived };
    Object.keys(changes || {}).forEach(function (key) { out[key] = changes[key]; });
    return out;
  }
  function tint(a) { return a.color ? S.hex(a.color) : 'var(--accent)'; }

  /* ---------- the list ---------- */

  function activeRow(a, i, n) {
    var count = n[a.id] || 0;
    return '<div class="row le-row pm-row" tabindex="0" draggable="true" data-i="' + i + '" data-pm="' + esc(a.id) +
        '" aria-label="' + esc(a.name + ', ' + a.type + ', ' + count + ' entries') + '" title="Edit">' +
      '<span class="grip mg-grip" aria-hidden="true" title="Drag to re-order">' + icon('dragHandle', 24) + '</span>' +
      '<i class="pm-dot" style="background:' + tint(a) + '" aria-hidden="true"></i>' +
      '<div class="t"><b>' + esc(a.name) + '</b><small>' + esc(typeLabel(a.type) + ' · ' + entriesText(count)) + '</small></div>' +
      '<button type="button" class="ib" data-pn="pm-delete" data-id="' + esc(a.id) + '" aria-label="Delete" title="Delete">' + icon('trash', 24) + '</button>' +
      '<button type="button" class="ib" data-pn="pm-archive" data-id="' + esc(a.id) + '" aria-label="Archive" title="Archive">' + icon('archive', 24) + '</button>' +
      '<button type="button" class="ib" data-pn="pm-merge-open" data-id="' + esc(a.id) + '" aria-label="Merge into another" title="Merge into another">' + icon('merge', 24) + '</button>' +
    '</div>';
  }

  function archivedRow(a, n) {
    return '<div class="row le-row pm-row pm-old" aria-label="' + esc(a.name) + ', archived">' +
      '<span class="pm-arch" aria-hidden="true">' + icon('archive', 24) + '</span>' +
      '<div class="t"><b>' + esc(a.name) + '</b><small>' + (n[a.id] || 0) + ' entries · hidden from pickers</small></div>' +
      '<button type="button" class="pm-text" data-pn="pm-unarchive" data-id="' + esc(a.id) + '">Unarchive</button>' +
      '<button type="button" class="pm-text" data-pn="pm-merge-open" data-id="' + esc(a.id) + '">Merge</button>' +
    '</div>';
  }

  function listHtml() {
    var n = counts(), live = active(), old = archived();
    return '<div class="pm-cap">Payment methods</div>' +
      (live.length ? '<div class="le-list" id="pm-list">' + live.map(function (a, i) { return activeRow(a, i, n); }).join('') + '</div>'
        : '<div class="le-empty">No payment methods</div>') +
      '<button type="button" class="dw-save pm-add" data-pn="pm-add">' + icon('plus', 18) + 'Add</button>' +
      '<div class="pm-cap pm-cap2">Archive or merge</div>' +
      (old.length ? '<div class="pm-head">Archived</div><div class="le-list">' +
        old.map(function (a) { return archivedRow(a, n); }).join('') + '</div>' : '');
  }

  function open() {
    showList();
  }
  function showList() {
    ui = { mode: 'list' };
    var P = window.dhaddaPanel;
    P.open({ title: 'Payment methods', html: listHtml(), onAction: onAction, onInput: onInput, onChange: onChange, onKey: onKey, onClose: function () { ui = null; } });
    window.dhaddaListEdit.bindDrag(P.el(), function (from, to) { reorder(from, to); });
  }
  function repaintList() {
    if (!ui || ui.mode !== 'list' || !window.dhaddaPanel.isOpen()) return;
    window.dhaddaPanel.setBody(listHtml());
  }

  /* ---------- actions ---------- */

  function onAction(act, el) {
    var id = el.getAttribute('data-id');
    if (act === 'pm-add') { openEdit(null); return; }
    if (act === 'pm-delete') { requestDelete(id); return; }
    if (act === 'pm-archive') { archive(id); return; }
    if (act === 'pm-unarchive') { setArchived(id, false); return; }
    if (act === 'pm-merge-open') { openMerge(id); return; }
    if (act === 'pm-merge') {
      var picked = window.dhaddaPanel.el().querySelector('#pm-target').value;
      var from = ui.id;
      showList();
      merge(from, picked);
      return;
    }
    if (act === 'pm-color') { ui.color = Number(el.getAttribute('data-c')); paintEdit(); return; }
    if (act === 'pm-default') { ui.color = 0; paintEdit(); return; }
    if (act === 'pm-save') { saveEdit(); return; }
    if (act === 'pm-back') { showList(); return; }
    if (act === 'pm-delete-yes') { var gone = ui.id; showList(); deleteNow(gone); }
  }

  /* A click on a row, other than its buttons, is the phone's long-press: Edit. */
  document.addEventListener('click', function (event) {
    if (!ui || ui.mode !== 'list' || !window.dhaddaPanel.isOpen()) return;
    var row = event.target.closest && event.target.closest('.pm-row[data-pm]');
    if (!row || !window.dhaddaPanel.el().contains(row) || event.target.closest('button')) return;
    openEdit(row.getAttribute('data-pm'));
  });

  function onKey(event) {
    var row = event.target.closest && event.target.closest('.pm-row[data-i]');
    if (!row || event.target !== row) return;
    var i = Number(row.getAttribute('data-i'));
    if (event.key === 'Enter') { event.preventDefault(); openEdit(row.getAttribute('data-pm')); return; }
    if (!event.altKey || (event.key !== 'ArrowUp' && event.key !== 'ArrowDown')) return;
    event.preventDefault();
    var id = row.getAttribute('data-pm');
    reorder(i, i + (event.key === 'ArrowUp' ? -1 : 1)).then(function () {
      var again = window.dhaddaPanel.el().querySelector('.pm-row[data-pm="' + CSS.escape(id) + '"]');
      if (again) again.focus();
    });
  }

  /* Store.reorderAccounts: the moved active list is numbered first, the
     archived ones after it; only methods whose number changed are written. */
  function reorder(from, to) {
    var live = active(), old = archived();
    if (from < 0 || from >= live.length) return Promise.resolve(-1);
    var order = live.slice();
    var moved = order.splice(from, 1)[0];
    order.splice(Math.max(0, Math.min(order.length, to)), 0, moved);
    var next = order.concat(old), rows = [];
    next.forEach(function (a, i) {
      if ((a.sortOrder || 0) !== i) rows.push({ t: 'acct', id: a.id, data: acctData(a, { sortOrder: i }) });
    });
    return W().commit(rows).then(repaintSoon);
  }
  function repaintSoon(value) {
    setTimeout(repaintList, 60);
    return value;
  }

  /* Store.archiveAccount refuses the last active method. */
  function archive(id) {
    var a = byId(id);
    if (!a) return;
    if (active().length <= 1) { say('Keep at least one active payment method.'); return; }
    setArchived(id, true);
  }
  function setArchived(id, value) {
    var a = byId(id);
    if (!a) return;
    W().commit([{ t: 'acct', id: id, data: acctData(a, { archived: value }) }]).then(repaintSoon);
  }

  /* Delete: the phone's refusals, then its confirm, then gone at once with an
     Undo toast; the tombstone is sent when the toast ends (as for loans). */
  function requestDelete(id) {
    var a = byId(id);
    if (!a) return;
    var n = counts()[id] || 0;
    if (n > 0) {
      say('Has ' + entriesText(n) + ': archive it or merge it into another payment method.');
      return;
    }
    if (active().length <= 1) { say('The last active payment method cannot be deleted.'); return; }
    ui = { mode: 'delete', id: id };
    window.dhaddaPanel.open({
      title: 'Delete ' + a.name + '?',
      html: '<p class="ln-line">This payment method has no entries. It will be removed.</p>' +
        '<div class="side-acts"><button type="button" class="btn" data-pn="pm-back">Cancel</button>' +
        '<button type="button" class="btn del" data-pn="pm-delete-yes">Delete</button></div>',
      onAction: onAction, onClose: function () { ui = null; }
    });
  }
  function deleteNow(id) {
    var a = byId(id);
    if (!a) return;
    var job = { id: id, done: false };
    hidden[id] = true;
    repaintList();
    window.dhaddaToast.show({
      text: a.name.trim() ? a.name.trim() + ' deleted' : 'Payment method deleted', action: 'Undo', duration: UNDO_MS,
      onAction: function () { job.done = true; delete hidden[id]; repaintList(); },
      onDone: function () {
        if (job.done) return;
        job.done = true;
        function restore() { delete hidden[id]; repaintList(); }
        W().commit([{ t: 'acct', id: id, data: {}, d: 1 }]).then(function (ms) {
          if (ms === -1) restore(); else { delete hidden[id]; }
        }, restore);
      }
    });
  }
  window.addEventListener('pagehide', function () { window.dhaddaToast.flush(); });

  /* ---------- New / Edit payment method ---------- */

  function colourHtml() {
    return ((S.load().glyphs.pick || {}).colors || []).map(function (c) {
      return '<button type="button" class="pk-sw' + (c === ui.color ? ' on' : '') + '" data-pn="pm-color" data-c="' + c +
        '" style="--sw:' + S.hex(c) + '" aria-label="Colour ' + S.hex(c) + '"></button>';
    }).join('');
  }
  function previewHtml() {
    return '<span class="tile pk-preview" style="--c:' + (ui.color ? S.hex(ui.color) : 'var(--accent)') + '">' +
      window.paymentGlyph(ui.type, 32, ui.name) + '</span>';
  }
  function editHtml() {
    return '<div class="pk-top" id="pm-prev">' + previewHtml() + '</div>' +
      '<label class="dw-label" for="pm-name">Name</label>' +
      '<input class="dw-note mg-name" id="pm-name" autocomplete="off" placeholder="Name" value="' + esc(ui.name) + '">' +
      '<div class="dw-label">Type</div>' +
      '<label class="sel on"><select id="pm-type" aria-label="Type">' + TYPES.map(function (t) {
        return '<option value="' + t + '"' + (t === ui.type ? ' selected' : '') + '>' + esc(typeLabel(t)) + '</option>';
      }).join('') + '</select>' + icon('chevron-down', 18) + '</label>' +
      '<div class="dw-label">Colour</div><div class="pk-colors" id="pm-colors">' + colourHtml() + '</div>' +
      '<button type="button" class="pm-text pm-default" data-pn="pm-default">Use default colour</button>' +
      '<button type="button" class="dw-save" data-pn="pm-save" id="pm-save"' + (ui.name.trim() ? '' : ' disabled') + '>' +
        (ui.id ? 'Save' : 'Create') + '</button>' +
      '<button type="button" class="pm-text pm-cancel" data-pn="pm-back">Cancel</button>';
  }
  function openEdit(id) {
    var a = id ? byId(id) : null;
    if (id && !a) return;
    ui = { mode: 'edit', id: id, name: a ? a.name : '', type: a ? a.type : TYPES[0], color: a ? a.color || 0 : 0 };
    window.dhaddaPanel.open({
      title: a ? 'Edit payment method' : 'New payment method', html: editHtml(), focus: '#pm-name',
      onAction: onAction, onInput: onInput, onChange: onChange, onClose: function () { ui = null; }
    });
  }
  function paintEdit() {
    var root = window.dhaddaPanel.el();
    var prev = root.querySelector('#pm-prev');
    if (prev) prev.innerHTML = previewHtml();
    var colors = root.querySelector('#pm-colors');
    if (colors) colors.innerHTML = colourHtml();
    var save = root.querySelector('#pm-save');
    if (save) save.disabled = !ui.name.trim();
  }
  function onInput(event) {
    if (!ui || ui.mode !== 'edit' || event.target.id !== 'pm-name') return;
    ui.name = event.target.value;
    paintEdit();
  }
  function onChange(event) {
    if (!ui || ui.mode !== 'edit' || event.target.id !== 'pm-type') return;
    ui.type = event.target.value;
    paintEdit();
  }

  /* Store.addAccount (a new id, the next position, active) / updateAccount. */
  function saveEdit() {
    var name = ui.name.trim();
    if (!name) return;
    var all = S.load().accts, row;
    if (ui.id) {
      var a = byId(ui.id);
      if (!a) return;
      row = { t: 'acct', id: a.id, data: acctData(a, { name: name, type: ui.type, color: ui.color || 0 }) };
    } else {
      var id = W().uuid();
      row = { t: 'acct', id: id, data: { id: id, name: name, type: ui.type, color: ui.color || 0, sortOrder: all.length, archived: false } };
    }
    showList();
    W().commit([row]).then(repaintSoon);
  }

  /* ---------- Merge ---------- */

  function mergeHtml(source, targets, chosen) {
    return '<p class="ln-line"><b>' + esc(source.name) + '</b></p>' +
      '<div class="dw-label">Target method</div>' +
      '<label class="sel on"><select id="pm-target" aria-label="Target method">' + targets.map(function (a) {
        return '<option value="' + esc(a.id) + '"' + (a.id === chosen ? ' selected' : '') + '>' + esc(a.name) + '</option>';
      }).join('') + '</select>' + icon('chevron-down', 18) + '</label>' +
      '<button type="button" class="dw-save" data-pn="pm-merge">Merge</button>' +
      '<button type="button" class="pm-text pm-cancel" data-pn="pm-back">Cancel</button>';
  }

  function openMerge(id) {
    var source = byId(id);
    if (!source) return;
    var targets = active().filter(function (a) { return a.id !== id; });
    if (!targets.length) { say('There is no other active payment method to merge into.'); return; }
    ui = { mode: 'merge', id: id };
    window.dhaddaPanel.open({
      title: 'Merge', html: mergeHtml(source, targets, targets[0].id), focus: '#pm-target',
      onAction: onAction, onClose: function () { ui = null; }
    });
  }

  /* The records of Store.mergeAccount, as plain writes. */
  function records(sourceId, targetId) {
    var source = byId(sourceId), target = byId(targetId);
    if (!source || !target || sourceId === targetId) return [];
    var mode = modeFor(target.type);
    var list = [];
    S.load().txns.forEach(function (t) {
      if (effectiveId(t) !== sourceId) return;
      list.push({ t: 'txn', id: t.id, data: W().txnData(W().copy(t, { accountId: targetId, mode: mode })) });
    });
    list.push({ t: 'acct', id: sourceId, data: acctData(source, { archived: true }) });
    return list;
  }

  function merge(sourceId, targetId) {
    var list = records(sourceId, targetId);
    if (!list.length) return Promise.resolve();
    return W().commit(list).then(repaintSoon);
  }

  // The phone changed (or echoed) a payment method: redraw an open list.
  window.addEventListener('dhadda:data-changed', repaintList);

  window.dhaddaPayMethods = {
    open: open, openMerge: openMerge, records: records, modeFor: modeFor,
    active: active, byId: byId, effectiveId: effectiveId
  };
})();
