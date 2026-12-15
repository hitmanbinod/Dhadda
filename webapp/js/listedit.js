/* Shared pieces of the editable lists inside a side panel (Customize
   insights, Auto-category rules): the on/off switch, the grip with its
   move up / move down buttons, and drag to re-order. One look and one
   behaviour for every such list. */
(function () {
  'use strict';

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  /* A switch button; `attrs` is extra markup (data-pn="...", disabled). */
  function switchHtml(on, label, attrs) {
    return '<button type="button" class="dh-switch' + (on ? ' on' : '') + '" role="switch" aria-checked="' + !!on +
      '" aria-label="' + esc(label) + '" ' + (attrs || '') + '><i></i></button>';
  }

  /* The drag grip and the keyboard-reachable move buttons of one row. */
  function moveHtml(index, count, label, act) {
    return '<span class="grip mg-grip" aria-hidden="true" title="Drag to re-order">' + icon('grip', 18) + '</span>' +
      '<span class="le-mv">' +
        '<button type="button" class="ib" data-pn="' + act + '" data-dir="-1" data-i="' + index + '"' + (index === 0 ? ' disabled' : '') +
          ' aria-label="Move ' + esc(label) + ' up">' + icon('chevron-up', 16) + '</button>' +
        '<button type="button" class="ib" data-pn="' + act + '" data-dir="1" data-i="' + index + '"' + (index === count - 1 ? ' disabled' : '') +
          ' aria-label="Move ' + esc(label) + ' down">' + icon('chevron-down', 16) + '</button>' +
      '</span>';
  }

  /* The list with item `from` moved to index `to` (a new array). */
  function moved(list, from, to) {
    var next = list.slice();
    if (from < 0 || from >= next.length) return next;
    var item = next.splice(from, 1)[0];
    next.splice(Math.max(0, Math.min(next.length, to)), 0, item);
    return next;
  }

  /* Final index of a dragged row dropped before/after the row at `target`. */
  function dropIndex(from, target, before) {
    var at = before ? target : target + 1;
    return from < at ? at - 1 : at;
  }

  /* Drag to re-order the rows `.le-row[data-i]` under `root` (the panel). The
     latest onMove(from, to) is used, so the list can be redrawn freely. */
  function bindDrag(root, onMove) {
    root.__leMove = onMove;
    if (root.__leBound) return;
    root.__leBound = true;
    var from = -1;
    function rowOf(event) { return event.target.closest && event.target.closest('.le-row[data-i]'); }
    function clear() {
      Array.prototype.forEach.call(root.querySelectorAll('.drop-before,.drop-after,.dragging'), function (el) {
        el.classList.remove('drop-before', 'drop-after', 'dragging');
      });
    }
    root.addEventListener('dragstart', function (event) {
      var row = rowOf(event);
      if (!row) return;
      from = Number(row.getAttribute('data-i'));
      event.dataTransfer.effectAllowed = 'move';
      try { event.dataTransfer.setData('text/plain', String(from)); } catch (err) { /* ignore */ }
      row.classList.add('dragging');
    });
    root.addEventListener('dragover', function (event) {
      var row = rowOf(event);
      if (from < 0 || !row) return;
      event.preventDefault();
      var rect = row.getBoundingClientRect();
      var before = event.clientY < rect.top + rect.height / 2;
      Array.prototype.forEach.call(root.querySelectorAll('.drop-before,.drop-after'), function (el) {
        el.classList.remove('drop-before', 'drop-after');
      });
      row.classList.add(before ? 'drop-before' : 'drop-after');
    });
    root.addEventListener('drop', function (event) {
      var row = rowOf(event);
      if (from < 0 || !row) { clear(); from = -1; return; }
      event.preventDefault();
      var rect = row.getBoundingClientRect();
      var before = event.clientY < rect.top + rect.height / 2;
      var to = dropIndex(from, Number(row.getAttribute('data-i')), before);
      var start = from;
      clear();
      from = -1;
      if (to !== start && root.__leMove) root.__leMove(start, to);
    });
    root.addEventListener('dragend', function () { clear(); from = -1; });
  }

  window.dhaddaListEdit = {
    switchHtml: switchHtml, moveHtml: moveHtml, moved: moved, dropIndex: dropIndex, bindDrag: bindDrag
  };
})();
