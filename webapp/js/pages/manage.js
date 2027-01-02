/* History > Categories, and the event editor used by Ledger > Events: the
   category list, and the editor beside them (a slide-over on a narrow window). Fields, rules and the records written follow
   the phone's own sheets (lib/widgets/category_grid.dart, event_actions.dart,
   Store.addCategory / updateCategory / moveCategoryTo / deleteCategory and
   the project methods). The phone has no archive for either: deleting a
   category moves its entries to Other, deleting an event leaves them untagged. */
(function () {
  'use strict';

  var S = window.DhaddaStats;
  var Cal = window.DhaddaCal;
  var ed = null;     // the open editor: {kind, record, type, name, pk, confirm}
  var host = null;   // Ledger > Events: {sideHtml()} draws the panel when no editor is open
  var after = null;  // an editor opened from the Add drawer: called with the saved id, or null
  var lastSaved = '';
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

  /* Categories as the phone's tiles (js/tiles.js, shared with the Add
     drawer): Expense and Income sections, each with its count and "+ New",
     "N entries . money" under the name. Stats are the memoised per-version
     counts, so a tile costs a few string joins. */
  function tileSub(c, stat) {
    if (!stat || !stat.n) return '0';
    var income = c.type === 'income';
    return stat.n.toLocaleString('en-IN') + ' \u00b7 ' + money(income ? stat.earned : stat.spent);
  }

  function categoriesHtml() {
    var data = S.load();
    var c0 = counts();
    var T = window.dhaddaTiles;
    var selected = ed && ed.record ? ed.record.id : '';
    return ['expense', 'income'].map(function (type) {
      var list = data.cats.filter(function (c) { return (c.type === 'income') === (type === 'income'); });
      var items = list.map(function (c) {
        return T.categoryItem(c, { selected: c.id === selected, sub: tileSub(c, c0.byCat[c.id]) });
      });
      return '<section class="mg-sec" data-type="' + type + '">' +
        T.titleHtml(type === 'income' ? 'Income' : 'Expense', 'data-mg="new" data-type="' + type + '"', list.length) +
        (items.length ? T.gridHtml(items, { kind: 'cat', menu: true, drag: true, pressed: false, label: type === 'income' ? 'Income categories' : 'Expense categories' })
          : '<div class="le-empty">No ' + type + ' categories yet</div>') + '</section>';
    }).join('');
  }

  function spanLabel(stat) {
    if (!stat || !stat.n) return '';
    return Cal.dayRange(stat.min, stat.max);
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

  function emptySideHtml() {
    return '<div class="ch"><h2>Categories</h2></div>' +
      '<p class="side-hint" style="margin-top:0">Select a category to edit it. Drag a tile to re-order; Expense and Income keep their own order.</p>';
  }

  var screenRef = null;

  /* What the side panel shows when no editor is open. */
  function emptySide() {
    return host ? host.sideHtml() : emptySideHtml();
  }

  /* The side panel beside the list, or null when the editor is in the slide-over
     (a narrow window, or opened from the Add drawer). */
  function sideEl() {
    if (!screenRef || (ed && ed.panel) || !isWide()) return null;
    return screenRef.querySelector('#hist-side');
  }

  function paintEditor() {
    if (!screenRef && !(ed && ed.panel)) return;
    var side = sideEl();
    if (side) {
      if (window.dhaddaPanel.isOpen()) window.dhaddaPanel.close();
      side.innerHTML = ed ? sideHtml() : emptySide();
    } else if (ed) {
      var open = window.dhaddaPanel.isOpen();
      if (open) window.dhaddaPanel.setBody(editorBody());
    }
  }
  function currentView() {
    return host ? 'events' : window.dhaddaHistory && window.dhaddaHistory.state.view;
  }

  function openEditor(kind, record, type, confirm, inPanel) {
    var G = window.dhaddaPick;
    ed = {
      kind: kind, record: record || null, type: type || (record && record.type) || 'expense',
      name: record ? record.name : '', note: record && record.note ? record.note : '',
      pk: G.start(kind, record), confirm: !!confirm, panel: !!inPanel
    };
    if (sideEl()) {
      paintEditor();
      markActive();
      var field = screenRef.querySelector('#mg-name');
      if (field) field.focus();
    } else {
      window.dhaddaPanel.open({
        title: editorTitle(), html: editorBody(), focus: '#mg-name',
        onAction: function (act, el) { handle(act, el); },
        onInput: onInput,
        onClose: function () {
          ed = null;
          markActive();
          var done = after;
          after = null;
          if (done) done(null);
        }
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
      if (side) side.innerHTML = emptySide();
    }
    markActive();
  }

  function markActive() {
    if (!screenRef) return;
    Array.prototype.forEach.call(screenRef.querySelectorAll('.mg-row'), function (row) {
      var id = row.getAttribute('data-cat') || row.getAttribute('data-event');
      row.classList.toggle('on', !!(ed && ed.record && ed.record.id === id));
    });
    var grid = screenRef.querySelector('.mg-sec');
    if (grid) window.dhaddaTiles.select(screenRef.querySelector('#hist-results'), ed && ed.record ? ed.record.id : '');
  }

  function refreshEditorBits() {
    var root = sideEl() || window.dhaddaPanel.el();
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
    var root = sideEl() || window.dhaddaPanel.el();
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
      var old = data.glyphs.categories[c.id] || {};
      // As pickedCategoryColor in lib/models.dart: the phone draws Health's old green as crimson.
      var picked = c.id === 'health' && pk.color === 0xFF2E7D32 ? pk.color + 1 : pk.color;
      record = W.copy(c, { name: name, icon: icon, color: picked || c.color });
      var shown = picked || (typeof old.color === 'number' ? old.color : c.color);
      rows.push({ t: 'cat', id: c.id, data: record });
      var had = data.glyphs.categories[c.id] && data.glyphs.categories[c.id].emoji;
      if (emoji || had) rows.push({ t: 'settings', id: 'categoryEmoji', data: { value: (function () { var o = {}; o[c.id] = emoji; return o; })() } });
      glyph = emoji ? { emoji: emoji, color: shown }
        : { cp: pk.icon === pk.startIcon && old.cp != null ? old.cp : pk.cp, symbol: pk.icon === pk.startIcon ? old.symbol : undefined, color: shown };
      id = c.id;
    }
    lastSaved = id;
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
    lastSaved = id;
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
      var then = after;
      after = null;
      closeEditor();
      if (then) { var saved = lastSaved; return Promise.resolve(done).then(function () { then(saved); }); }
      return done;
    }
    if (act === 'delete') { ed.confirm = true; paintEditor(); return; }
    if (act === 'delete-no') { ed.confirm = false; paintEditor(); return; }
    if (act === 'delete-yes') {
      var d = deleteCurrent();
      var gone = after;
      after = null;
      closeEditor();
      if (gone) return Promise.resolve(d).then(function () { gone(null); });
      return d;
    }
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
          openEditor(kind, null, mg.getAttribute('data-type') || 'expense');
        } else handle(act, mg);
        return;
      }
      var pn = event.target.closest('[data-pn]');
      if (pn && screen.contains(pn) && ed) { handle(pn.getAttribute('data-pn'), pn); return; }
      var row = event.target.closest('[data-event]');
      if (!row || !screen.contains(row) || !row.classList.contains('mg-row')) return;
      var ev = S.load().projects.filter(function (p) { return p.id === row.getAttribute('data-event'); })[0];
      if (ev) openEditor('event', ev);
    });
    screen.addEventListener('input', onInput);
  }

  /* ---------- the tiles' menu and re-order (shared with the Add drawer) ---------- */

  function catById(id) { return S.load().cats.filter(function (c) { return c.id === id; })[0]; }

  /* Edit / Delete, as the phone's long-press sheet offers (Other cannot be deleted). */
  function categoryMenu(id, anchor, edit, remove) {
    var c = catById(id);
    if (!c) return;
    var items = [{ id: 'edit', label: 'Edit' }];
    if (c.id !== 'other') items.push({ id: 'delete', label: 'Delete', danger: true });
    window.dhaddaMenu.open(anchor, items, function (pick) {
      if (pick === 'edit') (edit || function (cat) { openEditor('category', cat); })(c);
      else (remove || function (cat) { openEditor('category', cat, null, true); })(c);
    });
  }

  /* A tile dropped before/after another of its own type. */
  function reorderByDrop(id, targetId, before, type) {
    var to = dropIndex(sameType(type), id, targetId, before);
    return to < 0 ? Promise.resolve(-1) : moveCategory(id, to, type);
  }
  function nudge(id, delta, type) {
    var at = sameType(type).findIndex(function (c) { return c.id === id; });
    return at < 0 ? Promise.resolve(-1) : moveCategory(id, at + delta, type);
  }

  /* The Add drawer's "+ New" and tile menu: the same editor, in a slide-over;
     done(id) is called with the saved category's id, or null if it was
     closed or deleted. */
  function editFromDrawer(record, type, confirm, done) {
    after = done || null;
    openEditor('category', record || null, type, !!confirm, true);
  }

  /* Called by History for the Categories tab. */
  function render(screen, view) {
    screenRef = screen;
    host = null;
    bind(screen);
    var tools = screen.querySelector('#mg-tools');
    var results = screen.querySelector('#hist-results');
    if (tools) tools.innerHTML = '';
    if (results) {
      results.innerHTML = categoriesHtml();
      results.classList.add('mg-tiles');
      window.dhaddaTiles.fit(results);
      window.dhaddaTiles.bind(results, {
        onTap: function (id) { var c = catById(id); if (c) openEditor('category', c); },
        onMenu: function (id, anchor) { categoryMenu(id, anchor); },
        onMove: function (id, target, before, type) { reorderByDrop(id, target, before, type); },
        onNudge: function (id, delta, type) { nudge(id, delta, type); }
      });
    }
    // an editor left open for another list, or for a record that is gone, closes
    if (ed && (ed.kind === 'event' || (ed.record && !S.load().cats.some(function (r) { return r.id === ed.record.id; })))) {
      ed = null;
    }
    var side = screen.querySelector('#hist-side');
    if (side && isWide()) side.innerHTML = ed ? sideHtml() : emptySideHtml();
  }

  /* Ledger > Events uses the event editor: the page keeps its own list and
     side panel (#hist-side) and hands over how that panel looks when no editor
     is open. data-mg="new" in the page opens a new event. */
  function attachEvents(screen, options) {
    screenRef = screen;
    host = options;
    bind(screen);
    if (ed && (ed.kind !== 'event' ||
        (ed.record && !S.load().projects.some(function (r) { return r.id === ed.record.id; })))) {
      ed = null;
    }
  }
  /* The top-bar + on Ledger > Events. */
  function newEvent() { openEditor('event', null, 'expense'); }
  /* The Add drawer's Event > New event: the same editor in a slide-over;
     done(id) gets the saved event's id, or null if it was closed. */
  function newEventFromDrawer(done) {
    after = done || null;
    openEditor('event', null, 'expense', false, true);
  }
  function editEvent(id, confirm) {
    var ev = S.load().projects.filter(function (p) { return p.id === id; })[0];
    if (ev) openEditor('event', ev, null, confirm);
  }

  window.dhaddaManage = {
    render: render, close: closeEditor, attachEvents: attachEvents, editEvent: editEvent, newEvent: newEvent, newEventFromDrawer: newEventFromDrawer,
    isEditing: function () { return !!ed; }, eventStats: function () { return counts().byProj; },
    spanLabel: spanLabel, entriesLabel: entriesLabel,
    editFromDrawer: editFromDrawer, categoryMenu: categoryMenu, reorderByDrop: reorderByDrop, nudge: nudge,
    // pure helpers, exposed for tests
    movedList: movedList, dropIndex: dropIndex
  };
})();
