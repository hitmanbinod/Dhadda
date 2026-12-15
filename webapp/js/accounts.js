/* Add and edit an account (whose books an entry belongs to: Personal,
   Business, your own). Name, icon or emoji, as on the phone
   (lib/widgets/account_switcher_sheet.dart; Store.addLedger / renameLedger).
   The record is the phone's Ledger; an edit keeps its order, budgets and
   everything the form does not show. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var form = null; // {record|null, name, pk}

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  function taken() {
    var key = form.name.trim().toLowerCase();
    if (!key) return false;
    var own = form.record ? form.record.id : null;
    return S.load().ledgers.some(function (l) { return l.id !== own && String(l.name).trim().toLowerCase() === key; });
  }
  function valid() { return form.name.trim() !== '' && !taken(); }

  function bodyHtml() {
    return '<label class="dw-label" for="ac-name">Name</label>' +
      '<input class="dw-note ln-field" id="ac-name" autocomplete="off" placeholder="Account name" value="' + esc(form.name) + '">' +
      '<div class="mg-hint" id="ac-hint">' + (taken() ? 'This name is already used.' : '') + '</div>' +
      '<div class="dw-label">Icon</div>' + window.dhaddaPick.html(form.pk) +
      '<button type="button" class="dw-save" data-pn="ac-save"' + (valid() ? '' : ' disabled') + '>' + (form.record ? 'Save' : 'Create') + '</button>';
  }

  function open(id) {
    var record = id ? S.load().ledgers.filter(function (l) { return l.id === id; })[0] : null;
    form = { record: record || null, name: record ? record.name : '', pk: window.dhaddaPick.start('account', record) };
    window.dhaddaPanel.open({
      title: record ? 'Edit account' : 'Add account', html: bodyHtml(), focus: '#ac-name',
      onAction: function (act, el) {
        if (!form) return;
        if (act === 'ac-save') { save(); return; }
        if (window.dhaddaPick.click(el, form.pk)) window.dhaddaPick.refresh(window.dhaddaPanel.el(), form.pk);
      },
      onInput: function (event) {
        if (!form || event.target.id !== 'ac-name') return;
        form.name = event.target.value;
        var root = window.dhaddaPanel.el();
        root.querySelector('#ac-hint').textContent = taken() ? 'This name is already used.' : '';
        root.querySelector('[data-pn="ac-save"]').disabled = !valid();
      },
      onKey: function (event) {
        if (event.key === 'Enter' && event.target.id === 'ac-name') { event.preventDefault(); save(); }
      },
      onClose: function () { form = null; }
    });
  }

  function save() {
    if (!form || !valid()) return;
    var W = window.dhaddaWrite, pk = form.pk, data = S.load();
    var emoji = pk.tab === 'emoji' && pk.emoji;
    var iconType = emoji ? 'emoji' : 'icon';
    var iconValue = emoji ? pk.emoji : pk.key;
    var entry = window.dhaddaPick.flat(window.dhaddaPick.pick().accountIcons).filter(function (e) { return e.key === pk.key; })[0];
    var cp = emoji || !entry ? 0 : entry.cp;
    var record, id;
    if (form.record) {
      id = form.record.id;
      record = W.copy(form.record, { name: form.name.trim(), icon: cp, iconType: iconType, iconValue: iconValue });
    } else {
      id = W.uuid();
      var top = data.ledgers.reduce(function (m, l) { return Math.max(m, l.sortOrder || 0); }, 0);
      record = {
        id: id, name: form.name.trim(), isDefault: false, sortOrder: top + 1, createdAt: Date.now(),
        icon: cp, iconType: iconType, iconValue: iconValue, budgets: {}
      };
    }
    S.setGlyph('accounts', id, emoji ? { emoji: pk.emoji } : { cp: cp });
    window.dhaddaPanel.close();
    return W.commit([{ t: 'led', id: id, data: record }]);
  }

  window.addEventListener('dhadda:add-account', function () { open(null); });
  window.addEventListener('dhadda:edit-account', function (event) { open(event.detail && event.detail.id); });
})();
