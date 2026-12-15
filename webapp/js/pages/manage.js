/* History > Categories and Events: the lists, and the editor beside them (a
   slide-over on a narrow window). Fields, rules and the records written follow
   the phone's own sheets (lib/widgets/category_grid.dart, event_actions.dart,
   Store.addCategory / updateCategory / moveCategoryTo / deleteCategory and
   the project methods). The phone has no archive for either: deleting a
   category moves its entries to Other, deleting an event leaves them untagged. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var ed = null;     // the open editor: {kind, record, type, name, pk, confirm}
  var drag = null;   // {id, type}
  var memo = { version: -1 };

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function money(value, options) { return window.money(value, options); }
  function isWide() { return window.matchMedia('(min-width: 1000px)').matches; }

  /* Entry counts and totals per category and event, once per data version. */
  function counts() {
    var data = S.load();
    if (memo.version === data.version) return memo;
    var byCat = {}, byProj = {};
    data.txns.forEach(function (t) {
      var c = byCat[t.categoryId || 'other'] || (byCat[t.categoryId || 'other'] = { n: 0, spent: 0, earned: 0 });
      c.n++;
      if (t.type === 'income') c.earned += t.amount || 0; else c.spent += t.amount || 0;
      if (t.projectId) {
        var p = byProj[t.projectId] || (byProj[t.projectId] = { n: 0, spent: 0, earned: 0, min: Infinity, max: -Infinity });
        p.n++;
        if (t.type === 'income') p.earned += t.amount || 0; else p.spent += t.amount || 0;
        if (t.date < p.min) p.min = t.date;
        if (t.date > p.max) p.max = t.date;
      }
    });
    memo = { version: data.version, byCat: byCat, byProj: byProj };
    return memo;
  }
  function entriesLabel(n) { return n === 1 ? '1 entry' : n.toLocaleString('en-IN') + ' entries'; }

  /* ---------- lists ---------- */

  function categoryRow(c, c0) {
    var stat = c0.byCat[c.id] || { n: 0, spent: 0, earned: 0 };
    var income = c.type === 'income';
    var amount = income ? stat.earned : stat.spent;
    var fixed = c.id === 'other';
    return '<div class="row mg-row' + (ed && ed.record && ed.record.id === c.id ? ' on' : '') + '" tabindex="0" data-cat="' + esc(c.id) +
      '" data-type="' + (income ? 'income' : 'expense') + '"' + (fixed ? '' : ' draggable="true"') + '>' +
      (fixed ? '<span class="grip mg-grip off" aria-hidden="true"></span>'
        : '<span class="grip mg-grip" aria-hidden="true" title="Drag to re-order">' + icon('grip', 18) + '</span>') +
      glyphTile('categories', c.id, c) +
      '<div class="t"><b>' + esc(c.name) + '</b><small>' + entriesLabel(stat.n) + '</small></div>' +
      '<span class="v n">' + (stat.n ? money(income ? amount : -amount, income ? { sign: true } : undefined) : '') + '</span></div>';
  }

  function categoriesHtml() {
    var data = S.load();
    var c0 = counts();
    var sections = ['expense', 'income'].map(function (type) {
      var list = data.cats.filter(function (c) { return (c.type === 'income') === (type === 'income'); });
      if (!list.length) return '';
      return '<div class="day-head"><span>' + (type === 'income' ? 'Income' : 'Expense') + '</span><span class="n net">' +
        list.length + '</span></div><div class="mg-list" data-type="' + type + '">' +
        list.map(function (c) { return categoryRow(c, c0); }).join('') + '</div>';
    }).join('');
    return sections || '<div class="empty-state"><h2>No categories yet</h2><p>Create one with New category.</p></div>';
  }

  function spanLabel(stat) {
    if (!stat || !stat.n) return '';
    var from = Cal.parts(stat.min), to = Cal.parts(stat.max);
    if (from.year === to.year && from.month === to.month) {
      if (from.day === to.day) return from.day + ' ' + Cal.monthShort(to.month);
      return from.day + ' – ' + to.day + ' ' + Cal.monthShort(to.month);
    }
    return from.day + ' ' + Cal.monthShort(from.month) + ' – ' + to.day + ' ' + Cal.monthShort(to.month);
  }

  function eventsHtml() {
    var data = S.load();
    if (!data.projects.length) return '<div class="empty-state"><h2>No events yet</h2><p>Create one with New event.</p></div>';
    var c0 = counts();
    return data.projects.map(function (p) {
      var stat = c0.byProj[p.id] || { n: 0, spent: 0, earned: 0 };
      var amount = stat.spent === 0 && stat.earned > 0 ? money(stat.earned, { sign: true }) : money(-stat.spent);
      var span = spanLabel(stat);
      return '<div class="row mg-row' + (ed && ed.record && ed.record.id === p.id ? ' on' : '') + '" tabindex="0" data-event="' + esc(p.id) + '">' +
        glyphTile('events', p.id, p) +
        '<div class="t"><b>' + esc(p.name) + '</b><small>' + esc(span ? span + ' · ' + entriesLabel(stat.n) : entriesLabel(stat.n)) + '</small></div>' +
        '<span class="v n">' + amount + '</span></div>';
    }).join('');
  }

  /* ---------- editor ---------- */

  function nameTaken() {
    if (!ed) return false;
    var key = ed.name.trim().toLowerCase();
    if (!key) return false;
    var own = ed.record ? ed.record.id : null;
    var data = S.load();
    var pool = ed.kind === 'event' ? data.projects
      : data.cats.filter(function (c) { return (c.type === 'income') === (ed.type === 'income'); });
    return pool.some(function (item) { return item.id !== own && String(item.name).trim().toLowerCase() === key; });
  }
  function canSave() { return !!ed && ed.name.trim() !== '' && !nameTaken(); }

  function editorBody() {
    var isEvent = ed.kind === 'event';
    var word = isEvent ? 'event' : 'category';
    var fixedType = ed.record && ed.record.id === 'other';
    return (!ed.record && !isEvent
        ? '<div class="dw-type seg-type"><button type="button" data-mg="type" data-type="expense"' + (ed.type === 'expense' ? ' class="on expense"' : '') + '>Expense</button>' +
          '<button type="button" data-mg="type" data-type="income"' + (ed.type === 'income' ? ' class="on income"' : '') + '>Income</button></div>'
        : (isEvent ? '' : '<div class="side-kv"><span>Type</span><b>' + (ed.type === 'income' ? 'Income' : 'Expense') + '</b></div>')) +
      '<label class="dw-label" for="mg-name">Name</label>' +
      '<input class="dw-note mg-name" id="mg-name" autocomplete="off" placeholder="' + (isEvent ? 'Event name' : 'Category name') + '" value="' + esc(ed.name) + '">' +
      '<div class="mg-hint" id="mg-hint">' + (nameTaken() ? 'This name is already used.' : '') + '</div>' +
      (isEvent ? '<label class="dw-label" for="mg-note">Note</label><input class="dw-note mg-name" id="mg-note" autocomplete="off" placeholder="Note" value="' + esc(ed.note) + '">' : '') +
      '<div class="dw-label">Icon</div>' + window.dhaddaPick.html(ed.pk) +
      '<button type="button" class="dw-save" data-mg="save"' + (canSave() ? '' : ' disabled') + '>' + (ed.record ? 'Save' : 'Create') + '</button>' +
      (ed.record && !fixedType
        ? (ed.confirm
          ? '<div class="side-confirm"><span>' + (isEvent
              ? 'Delete this event? Its entries stay in History, untagged.'
              : 'Delete this category? Its entries move to Other.') + '</span>' +
              '<button type="button" class="btn del" data-mg="delete-yes">Delete</button>' +
              '<button type="button" class="btn" data-mg="delete-no">Cancel</button></div>'
          : '<div class="side-acts"><button type="button" class="btn del" data-mg="delete">' + icon('trash', 18) + 'Delete ' + word + '</button></div>')
        : '');
  }

  function editorTitle() {
    var word = ed.kind === 'event' ? 'event' : 'category';
    return (ed.record ? 'Edit ' : 'New ') + word;
  }

  function sideHtml() {
    return '<div class="ch"><h2>' + editorTitle() + '</h2>' +
      '<button type="button" class="ib" data-mg="close" aria-label="Close editor">' + icon('close', 18) + '</button></div>' + editorBody();
  }

  function emptySideHtml(view) {
    return '<div class="ch"><h2>' + (view === 'events' ? 'Events' : 'Categories') + '</h2></div>' +
      '<p class="side-hint" style="margin-top:0">' + (view === 'events'
        ? 'Select an event to rename it, change its icon and colour, or delete it.'
        : 'Select a category to edit it. Drag the handle to re-order; Expense and Income keep their own order.') + '</p>';
  }

  var screenRef = null;

  function paintEditor() {
    if (!screenRef) return;
    var side = screenRef.querySelector('#hist-side');
    if (isWide() && side) {
      if (window.dhaddaPanel.isOpen()) window.dhaddaPanel.close();
      side.innerHTML = ed ? sideHtml() : emptySideHtml(ed ? ed.kind + 's' : currentView());
    } else if (ed) {
      var open = window.dhaddaPanel.isOpen();
      if (open) window.dhaddaPanel.setBody(editorBody());
    }
  }
  function currentView() { return window.dhaddaHistory && window.dhaddaHistory.state.view; }

  function openEditor(kind, record, type) {
    var G = window.dhaddaPick;
    ed = {
      kind: kind, record: record || null, type: type || (record && record.type) || 'expense',
      name: record ? record.name : '', note: record && record.note ? record.note : '',
      pk: G.start(kind, record), confirm: false
    };
    if (isWide() && screenRef && screenRef.querySelector('#hist-side')) {
      paintEditor();
      markActive();
      var field = screenRef.querySelector('#mg-name');
      if (field) field.focus();
    } else {
      window.dhaddaPanel.open({
        title: editorTitle(), html: editorBody(), focus: '#mg-name',
        onAction: function (act, el) { handle(act, el); },
        onInput: onInput, onClose: function () { ed = null; markActive(); }
      });
      var panelEl = window.dhaddaPanel.el();
      if (!panelEl.__mgBound) {
        panelEl.__mgBound = true;
        panelEl.addEventListener('click', function (event) {
          var button = event.target.closest('[data-mg]');
          if (button && ed) handle(button.getAttribute('data-mg'), button);
        });
      }
    }
  }

  function closeEditor() {
    ed = null;
    if (window.dhaddaPanel.isOpen()) window.dhaddaPanel.close();
    if (screenRef) {
      var side = screenRef.querySelector('#hist-side');
      if (side) side.innerHTML = emptySideHtml(currentView());
    }
    markActive();
  }

  function markActive() {
    if (!screenRef) return;
    Array.prototype.forEach.call(screenRef.querySelectorAll('.mg-row'), function (row) {
      var id = row.getAttribute('data-cat') || row.getAttribute('data-event');
      row.classList.toggle('on', !!(ed && ed.record && ed.record.id === id));
    });
  }

  function refreshEditorBits() {
    var root = isWide() ? screenRef && screenRef.querySelector('#hist-side') : window.dhaddaPanel.el();
    if (!root || !ed) return;
    var hint = root.querySelector('#mg-hint');
    if (hint) hint.textContent = nameTaken() ? 'This name is already used.' : '';
    var save = root.querySelector('[data-mg="save"]');
    if (save) save.disabled = !canSave();
  }

  function onInput(event) {
    if (!ed) return;
    if (event.target.id === 'mg-name') ed.name = event.target.value;
    else if (event.target.id === 'mg-note') ed.note = event.target.value;
    else return;
    refreshEditorBits();
  }

  function rerenderPicker() {
    var root = isWide() ? screenRef.querySelector('#hist-side') : window.dhaddaPanel.el();
    if (root) window.dhaddaPick.refresh(root, ed.pk);
  }

  /* ---------- saving: the records the phone writes ---------- */

  function nextSort(cats) {
    return cats.reduce(function (m, c) { return Math.max(m, typeof c.sortOrder === 'number' ? c.sortOrder : 0); }, -1) + 1;
  }

  /* The first icon and colour no category uses yet, as Store.addCategory picks them. */
  function autoLook(cats) {
    var g = window.dhaddaPick.pick();
    var usedIcons = {}, usedColors = {};
    cats.forEach(function (c) { usedIcons[c.icon] = true; usedColors[c.color] = true; });
    var icons = g.iconChoices || [], colors = g.colors || [];
    var icon = icons.filter(function (i) { return !usedIcons[i.v]; })[0] || icons[cats.length % icons.length];
    var color = colors.filter(function (c) { return !usedColors[c]; })[0] || colors[cats.length % colors.length];
    return { icon: icon ? icon.v : 0, color: color || 0xFF607D8B };
  }

  function saveCategory() {
    var W = window.dhaddaWrite, data = S.load(), pk = ed.pk, name = ed.name.trim();
    var emoji = pk.tab === 'emoji' && pk.emoji ? pk.emoji : '';
    var rows = [], id, record, glyph;
    if (!ed.record) {
      id = W.uuid();
      var look = autoLook(data.cats);
      record = {
        id: id, name: name, icon: emoji ? look.icon : pk.icon, color: pk.color || look.color,
        budget: 0, type: ed.type === 'income' ? 'income' : 'expense', sortOrder: nextSort(data.cats)
      };
      rows.push({ t: 'cat', id: id, data: record });
      if (emoji) rows.push({ t: 'settings', id: 'categoryEmoji', data: { value: (function () { var o = {}; o[id] = emoji; return o; })() } });
      glyph = emoji ? { emoji: emoji, color: record.color } : { cp: pk.cp, color: record.color };
    } else {
      var c = ed.record;
      var icon = emoji ? c.icon : (pk.icon === pk.startIcon ? c.icon : pk.icon);
      record = W.copy(c, { name: name, icon: icon, color: pk.color ? pk.color : c.color });
      rows.push({ t: 'cat', id: c.id, data: record });
      var had = data.glyphs.categories[c.id] && data.glyphs.categories[c.id].emoji;
      if (emoji || had) rows.push({ t: 'settings', id: 'categoryEmoji', data: { value: (function () { var o = {}; o[c.id] = emoji; return o; })() } });
      var old = data.glyphs.categories[c.id] || {};
      glyph = emoji ? { emoji: emoji, color: record.color }
        : { cp: pk.icon === pk.startIcon && old.cp != null ? old.cp : pk.cp, symbol: pk.icon === pk.startIcon ? old.symbol : undefined, color: record.color };
      id = c.id;
    }
    S.setGlyph('categories', id, glyph);
    return W.commit(rows);
  }

  function saveEvent() {
    var W = window.dhaddaWrite, pk = ed.pk, name = ed.name.trim();
    var data = S.load();
    var g = window.dhaddaPick.pick();
    var record, id;
    if (!ed.record) {
      id = W.uuid();
      var first = (g.iconChoices || [])[0];
      record = {
        id: id, name: name, note: ed.note.trim(), created: Date.now(),
        icon: pk.icon || (first ? first.v : 0), color: pk.color || (g.colors || [])[5] || 0xFF009688
      };
    } else {
      var p = ed.record;
      id = p.id;
      record = W.copy(p, {
        name: name, note: ed.note.trim(), icon: pk.icon || p.icon, color: pk.color ? pk.color : p.color
      });
    }
    var old = data.glyphs.events[id] || {};
    S.setGlyph('events', id, { cp: pk.icon === pk.startIcon && old.cp != null ? old.cp : pk.cp, color: record.color });
    return W.commit([{ t: 'proj', id: id, data: record }]);
  }

  function deleteCurrent() {
    var W = window.dhaddaWrite, data = S.load(), rows = [], rec = ed.record;
    if (ed.kind === 'event') {
      rows.push({ t: 'proj', id: rec.id, data: {}, d: 1 });
      data.txns.forEach(function (t) {
        if (t.projectId === rec.id) rows.push({ t: 'txn', id: t.id, data: W.txnData(W.copy(t, { projectId: '' })) });
      });
    } else {
      rows.push({ t: 'cat', id: rec.id, data: {}, d: 1 });
      rows.push({ t: 'settings', id: 'categoryEmoji', data: { value: (function () { var o = {}; o[rec.id] = ''; return o; })() } });
      data.txns.forEach(function (t) {
        if (t.categoryId === rec.id) rows.push({ t: 'txn', id: t.id, data: W.txnData(W.copy(t, { categoryId: 'other' })) });
      });
    }
    return W.commit(rows);
  }

  /* ---------- re-order (Store.moveCategoryTo with a type) ---------- */

  function movedList(cats, id, index, type) {
    var list = cats.slice();
    var i = list.findIndex(function (c) { return c.id === id; });
    var same = list.filter(function (c) { return (c.type === 'income') === (type === 'income'); });
    var from = same.findIndex(function (c) { return c.id === id; });
    if (i < 0 || from < 0 || !same.length) return null;
    var to = Math.max(0, Math.min(same.length - 1, index));
    if (from === to) return null;
    var targetId = same[to].id;
    var item = list.splice(i, 1)[0];
    var j = list.findIndex(function (c) { return c.id === targetId; });
    if (j < 0) j = list.length; else if (from < to) j += 1;
    list.splice(j, 0, item);
    return list;
  }

  /* Only categories whose place changed are written, with their new position. */
  function moveCategory(id, index, type) {
    var cats = S.load().cats;
    var next = movedList(cats, id, index, type);
    if (!next) return Promise.resolve(-1);
    var oldPos = {};
    cats.forEach(function (c, k) { oldPos[c.id] = k; });
    var W = window.dhaddaWrite, rows = [];
    next.forEach(function (c, k) {
      if (oldPos[c.id] !== k) rows.push({ t: 'cat', id: c.id, data: W.copy(c, { sortOrder: k }) });
    });
    return W.commit(rows);
  }

  function dropIndex(list, id, targetId, before) {
    var from = list.findIndex(function (c) { return c.id === id; });
    var t = list.findIndex(function (c) { return c.id === targetId; });
    if (from < 0 || t < 0) return -1;
    return before ? (from < t ? t - 1 : t) : (from < t ? t : t + 1);
  }

  function sameType(type) {
    return S.load().cats.filter(function (c) { return (c.type === 'income') === (type === 'income'); });
  }

  /* ---------- events from the page ---------- */

  function handle(act, el) {
    var G = window.dhaddaPick;
    if (!ed && act !== 'new') return;
    if (act === 'close') { closeEditor(); return; }
    if (act === 'type') {
      ed.type = el.getAttribute('data-type');
      Array.prototype.forEach.call(el.parentNode.children, function (b) {
        b.className = b.getAttribute('data-type') === ed.type ? 'on ' + ed.type : '';
      });
      refreshEditorBits();
      return;
    }
    if (act === 'save') {
      if (!canSave()) return;
      var done = ed.kind === 'event' ? saveEvent() : saveCategory();
      closeEditor();
      return done;
    }
    if (act === 'delete') { ed.confirm = true; paintEditor(); return; }
    if (act === 'delete-no') { ed.confirm = false; paintEditor(); return; }
    if (act === 'delete-yes') { var d = deleteCurrent(); closeEditor(); return d; }
    if (G.click(el, ed.pk)) rerenderPicker();
  }

  function bind(screen) {
    if (screen.__manageBound) return;
    screen.__manageBound = true;
    screen.addEventListener('click', function (event) {
      var mg = event.target.closest('[data-mg]');
      if (mg && screen.contains(mg)) {
        var act = mg.getAttribute('data-mg');
        if (act === 'new') {
          var kind = currentView() === 'events' ? 'event' : 'category';
          openEditor(kind, null, 'expense');
        } else handle(act, mg);
        return;
      }
      var pn = event.target.closest('[data-pn]');
      if (pn && screen.contains(pn) && ed) { handle(pn.getAttribute('data-pn'), pn); return; }
      var row = event.target.closest('[data-cat],[data-event]');
      if (!row || !screen.contains(row) || !row.classList.contains('mg-row')) return;
      var data = S.load();
      if (row.hasAttribute('data-cat')) {
        var cat = data.cats.filter(function (c) { return c.id === row.getAttribute('data-cat'); })[0];
        if (cat) openEditor('category', cat);
      } else {
        var ev = data.projects.filter(function (p) { return p.id === row.getAttribute('data-event'); })[0];
        if (ev) openEditor('event', ev);
      }
    });
    screen.addEventListener('input', onInput);

    screen.addEventListener('keydown', function (event) {
      var row = event.target.closest && event.target.closest('.mg-row[data-cat]');
      if (!row || !event.altKey || (event.key !== 'ArrowUp' && event.key !== 'ArrowDown')) {
        if (row && (event.key === 'Enter') && event.target === row) row.click();
        return;
      }
      event.preventDefault();
      var id = row.getAttribute('data-cat'), type = row.getAttribute('data-type');
      var list = sameType(type);
      var at = list.findIndex(function (c) { return c.id === id; });
      moveCategory(id, at + (event.key === 'ArrowUp' ? -1 : 1), type).then(function () {
        var again = screen.querySelector('.mg-row[data-cat="' + CSS.escape(id) + '"]');
        if (again) again.focus();
      });
    });

    // drag to re-order, inside one type
    screen.addEventListener('dragstart', function (event) {
      var row = event.target.closest && event.target.closest('.mg-row[data-cat]');
      if (!row) return;
      drag = { id: row.getAttribute('data-cat'), type: row.getAttribute('data-type') };
      event.dataTransfer.effectAllowed = 'move';
      try { event.dataTransfer.setData('text/plain', drag.id); } catch (err) { /* ignore */ }
      row.classList.add('dragging');
    });
    function clearMarks() {
      Array.prototype.forEach.call(screen.querySelectorAll('.drop-before,.drop-after,.dragging'), function (el) {
        el.classList.remove('drop-before', 'drop-after', 'dragging');
      });
    }
    screen.addEventListener('dragover', function (event) {
      var row = event.target.closest && event.target.closest('.mg-row[data-cat]');
      if (!drag || !row || row.getAttribute('data-type') !== drag.type || row.getAttribute('data-cat') === 'other') return;
      event.preventDefault();
      var rect = row.getBoundingClientRect();
      var before = event.clientY < rect.top + rect.height / 2;
      Array.prototype.forEach.call(screen.querySelectorAll('.drop-before,.drop-after'), function (el) {
        el.classList.remove('drop-before', 'drop-after');
      });
      row.classList.add(before ? 'drop-before' : 'drop-after');
    });
    screen.addEventListener('drop', function (event) {
      var row = event.target.closest && event.target.closest('.mg-row[data-cat]');
      if (!drag || !row || row.getAttribute('data-type') !== drag.type) { clearMarks(); drag = null; return; }
      event.preventDefault();
      var rect = row.getBoundingClientRect();
      var before = event.clientY < rect.top + rect.height / 2;
      var list = sameType(drag.type);
      var to = dropIndex(list, drag.id, row.getAttribute('data-cat'), before);
      var id = drag.id, type = drag.type;
      clearMarks();
      drag = null;
      if (to >= 0) moveCategory(id, to, type);
    });
    screen.addEventListener('dragend', function () { clearMarks(); drag = null; });
  }

  /* Called by History for the Categories and Events tabs. */
  function render(screen, view) {
    screenRef = screen;
    bind(screen);
    var tools = screen.querySelector('#mg-tools');
    var results = screen.querySelector('#hist-results');
    if (tools) {
      tools.innerHTML = '<span class="mg-count">' + (view === 'events'
        ? plural(S.load().projects.length, 'event', 'events') : plural(S.load().cats.length, 'category', 'categories')) + '</span>' +
        '<button type="button" class="btn ghost mg-new" data-mg="new">' + icon('plus', 18) + (view === 'events' ? 'New event' : 'New category') + '</button>';
    }
    if (results) results.innerHTML = view === 'events' ? eventsHtml() : categoriesHtml();
    // an editor left open for the other tab, or for a record that is gone, closes
    if (ed && ((view === 'events') !== (ed.kind === 'event') ||
        (ed.record && !(ed.kind === 'event' ? S.load().projects : S.load().cats).some(function (r) { return r.id === ed.record.id; })))) {
      ed = null;
    }
    var side = screen.querySelector('#hist-side');
    if (side && isWide()) side.innerHTML = ed ? sideHtml() : emptySideHtml(view);
  }
  function plural(n, one, many) { return n + ' ' + (n === 1 ? one : many); }

  window.dhaddaManage = {
    render: render, close: closeEditor,
    // pure helpers, exposed for tests
    movedList: movedList, dropIndex: dropIndex
  };
})();
