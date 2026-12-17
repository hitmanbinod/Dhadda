/* Auto-category rules: ordered "note contains -> category" rules, as the
   phone's Settings > Auto-category rules (lib/screens/category_rules_screen.dart,
   lib/category_rules.dart). The phone sends the list in the `categoryRules`
   setting and takes the whole list back; this page and the add-entry drawer
   read the same list. Matching is the phone's matchCategoryRule: the first
   enabled rule whose text is inside the note, of the entry's type, with a
   category that still exists. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var TYPES = [['any', 'Any type'], ['expense', 'Expense'], ['income', 'Income']];
  var ui = null; // {mode: 'list'|'form', rules, edit, test, error} while the panel is open

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  /* The phone's normalizeRuleText. */
  function normalize(raw) { return String(raw == null ? '' : raw).trim().toLowerCase().replace(/\s+/g, ' '); }

  function clean(item) {
    return {
      id: String(item.id == null ? '' : item.id), text: String(item.text == null ? '' : item.text),
      categoryId: String(item.categoryId == null ? '' : item.categoryId),
      type: item.type === 'expense' || item.type === 'income' ? item.type : 'any',
      enabled: item.enabled !== false
    };
  }

  /* The rules the phone sent, in order. */
  function load() {
    var raw = S.load().meta.categoryRules;
    try {
      var list = typeof raw === 'string' ? JSON.parse(raw) : raw;
      return Array.isArray(list) ? list.filter(function (r) { return r && typeof r === 'object'; }).map(clean) : [];
    } catch (err) { return []; }
  }

  /* lib/category_rules.dart matchCategoryRule: the first enabled, valid rule. */
  function match(note, type, cats, rules) {
    var haystack = normalize(note);
    if (haystack.length < 2) return null;
    var ids = {};
    (cats || S.load().cats).forEach(function (c) { ids[c.id] = true; });
    var list = rules || load();
    for (var i = 0; i < list.length; i++) {
      var rule = list[i];
      if (!rule.enabled || !ids[rule.categoryId]) continue;
      if (rule.type !== 'any' && rule.type !== type) continue;
      var needle = normalize(rule.text);
      if (needle.length < 2) continue;
      if (haystack.indexOf(needle) >= 0) return rule;
    }
    return null;
  }

  function save(rules) {
    if (ui) ui.rules = rules;
    var sync = window.DhaddaSync;
    if (!sync || !sync.isPaired() || typeof sync.setLocalMany !== 'function') return Promise.resolve();
    return sync.setLocalMany([{ t: 'settings', id: 'categoryRules', data: { value: JSON.stringify(rules) } }]);
  }

  /* ---------- the list ---------- */

  function typeLabel(rule) {
    return rule.type === 'any' ? 'Any type' : rule.type === 'income' ? 'Income' : 'Expense';
  }

  function listHtml() {
    var L = window.dhaddaListEdit, cats = S.load().cats;
    var rows = ui.rules.map(function (rule, i) {
      var cat = cats.filter(function (c) { return c.id === rule.categoryId; })[0];
      var orphan = !cat;
      return '<div class="row mg-row le-row" draggable="true" data-i="' + i + '">' +
        L.moveHtml(i, ui.rules.length, rule.text, 'ru-move') +
        '<div class="t"><b>' + esc(rule.text) + '</b>' +
          (orphan ? '<small class="err">Category deleted. Rule is off.</small>'
            : '<small>' + esc(cat.name + ' · ' + typeLabel(rule)) + '</small>') + '</div>' +
        L.switchHtml(rule.enabled && !orphan, 'Use rule ' + rule.text, 'data-pn="ru-switch" data-i="' + i + '"' + (orphan ? ' disabled' : '')) +
        '<button type="button" class="ib" data-pn="ru-edit" data-i="' + i + '" aria-label="Edit rule ' + esc(rule.text) + '">' + icon('edit', 18) + '</button>' +
        '<button type="button" class="ib" data-pn="ru-delete" data-i="' + i + '" aria-label="Delete rule ' + esc(rule.text) + '">' + icon('trash', 18) + '</button></div>';
    }).join('');
    var found = ui.test ? match(ui.test, 'expense', null, ui.rules) : null;
    return '<p class="le-note" style="margin:0 0 12px">First match wins</p>' +
      (ui.rules.length ? '<div class="le-list">' + rows + '</div>' : '<div class="le-empty">No rules</div>') +
      '<div class="le-acts"><button type="button" class="btn p" data-pn="ru-add">' + icon('plus', 18) + 'Add rule</button></div>' +
      '<div class="dw-label">Test a note</div>' +
      '<input class="dw-note" id="ru-test" autocomplete="off" placeholder="Note" aria-label="Note" value="' + esc(ui.test || '') + '">' +
      '<p class="le-note" id="ru-found" role="status">' + esc(found ? 'Matches: ' + S.catOf(found.categoryId).name : 'No matching rule') + '</p>';
  }

  /* ---------- new / edit rule ---------- */

  function formHtml() {
    var f = ui.edit, cats = S.load().cats;
    var catOptions = cats.map(function (c) {
      return '<option value="' + esc(c.id) + '"' + (c.id === f.categoryId ? ' selected' : '') + '>' + esc(c.name) + '</option>';
    }).join('');
    var typeOptions = TYPES.map(function (t) {
      return '<option value="' + t[0] + '"' + (t[0] === f.type ? ' selected' : '') + '>' + t[1] + '</option>';
    }).join('');
    var ok = normalize(f.text).length >= 2;
    return '<div class="le-rule-form">' +
      '<div class="dw-label">Note contains</div>' +
      '<input class="dw-note" id="ru-text" autocomplete="off" aria-label="Note contains" value="' + esc(f.text) + '">' +
      '<div class="dw-label">Category</div>' +
      '<label class="sel on"><select id="ru-cat" aria-label="Category">' + catOptions + '</select>' + icon('chevron-down', 18) + '</label>' +
      '<div class="dw-label">Applies to</div>' +
      '<label class="sel on"><select id="ru-type" aria-label="Applies to">' + typeOptions + '</select>' + icon('chevron-down', 18) + '</label>' +
      '<button type="button" class="dw-save" data-pn="ru-save"' + (ok ? '' : ' disabled') + '>' + (f.id ? 'Save' : 'Create') + '</button></div>';
  }

  /* ---------- panel ---------- */

  function show() {
    var P = window.dhaddaPanel;
    var isForm = ui.mode === 'form';
    P.open({
      title: isForm ? (ui.edit.id ? 'Edit rule' : 'New rule') : 'Auto-category rules',
      html: isForm ? formHtml() : listHtml(),
      focus: isForm ? '#ru-text' : null,
      onAction: onAction, onInput: onInput, onChange: onChange,
      onKey: function (event) {
        if (event.key === 'Enter' && event.target.id === 'ru-text') { event.preventDefault(); onAction('ru-save'); }
      },
      onClose: function () { ui = null; }
    });
    if (!isForm) window.dhaddaListEdit.bindDrag(P.el(), function (from, to) {
      if (ui && ui.mode === 'list') { save(window.dhaddaListEdit.moved(ui.rules, from, to)); redraw(); }
    });
  }

  function redraw(focus) {
    window.dhaddaPanel.setBody(listHtml());
    var el = focus && window.dhaddaPanel.el().querySelector(focus);
    if (el && !el.disabled) el.focus();
  }

  function onInput(event) {
    if (!ui) return;
    if (event.target.id === 'ru-test') {
      ui.test = event.target.value;
      var found = match(ui.test, 'expense', null, ui.rules);
      window.dhaddaPanel.el().querySelector('#ru-found').textContent =
        found ? 'Matches: ' + S.catOf(found.categoryId).name : 'No matching rule';
    } else if (event.target.id === 'ru-text') {
      ui.edit.text = event.target.value;
      window.dhaddaPanel.el().querySelector('[data-pn="ru-save"]').disabled = normalize(ui.edit.text).length < 2;
    }
  }
  function onChange(event) {
    if (!ui || ui.mode !== 'form') return;
    if (event.target.id === 'ru-cat') ui.edit.categoryId = event.target.value;
    else if (event.target.id === 'ru-type') ui.edit.type = event.target.value;
  }

  function onAction(act, el) {
    if (!ui) return;
    var i = el ? Number(el.getAttribute('data-i')) : -1;
    var L = window.dhaddaListEdit, rules = ui.rules.slice();
    if (act === 'ru-add') {
      var cats = S.load().cats;
      ui.edit = { id: '', text: '', categoryId: cats.length ? cats[0].id : '', type: 'any', enabled: true };
      ui.mode = 'form';
      show();
    } else if (act === 'ru-edit') {
      ui.edit = Object.assign({}, rules[i]);
      ui.mode = 'form';
      show();
    } else if (act === 'ru-save') {
      var f = ui.edit, text = normalize(f.text);
      if (text.length < 2) return;
      if (f.id) {
        rules = rules.map(function (r) { return r.id === f.id ? { id: r.id, text: text, categoryId: f.categoryId, type: f.type, enabled: r.enabled } : r; });
      } else if (!rules.some(function (r) { return normalize(r.text) === text && r.categoryId === f.categoryId && r.type === f.type; })) {
        // the phone's addCategoryRule: an identical rule is not added twice
        rules.push({ id: window.dhaddaWrite.uuid(), text: text, categoryId: f.categoryId, type: f.type, enabled: true });
      }
      ui.mode = 'list';
      save(rules);
      show();
    } else if (act === 'ru-switch') {
      rules[i] = Object.assign({}, rules[i], { enabled: !rules[i].enabled });
      save(rules);
      redraw('[data-pn="ru-switch"][data-i="' + i + '"]');
    } else if (act === 'ru-move') {
      var to = i + Number(el.getAttribute('data-dir'));
      if (to < 0 || to >= rules.length) return;
      var dir = el.getAttribute('data-dir');
      save(L.moved(rules, i, to));
      redraw('.le-mv [data-i="' + to + '"][data-dir="' + dir + '"]');
    } else if (act === 'ru-delete') {
      var gone = rules[i];
      rules.splice(i, 1);
      save(rules);
      redraw();
      window.dhaddaToast.show({
        text: 'Rule deleted', action: 'Undo',
        onAction: function () {
          // the phone's restoreCategoryRule: back at its place, unless it is already there
          var back = (ui ? ui.rules : load()).slice();
          if (back.some(function (r) { return r.id === gone.id; })) return;
          back.splice(Math.min(i, back.length), 0, gone);
          save(back);
          if (ui && ui.mode === 'list') redraw();
        }
      });
    }
  }

  function open() {
    ui = { mode: 'list', rules: load(), edit: null, test: '' };
    show();
  }

  window.dhaddaRules = { open: open, match: match, load: load, normalize: normalize };
})();
