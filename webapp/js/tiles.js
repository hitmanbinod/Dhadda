/* The phone's choice tile, once, for the whole web: the category grid of the
   Add drawer (lib/widgets/choice_grid.dart), the payment tiles of the Add
   screen (_paymentTile) and the Categories tab of History. A tile is a
   rounded card with the item's tinted icon square above its name; selected =
   accent outline and accent name. Sizes, radius, border and gaps come from the
   tokens (css/tokens.css --tile-*, from design/tokens.json); the look is in
   css/tiles.css. Nothing in a page copies this markup.

   item: {id, label, glyph (html), color ('#RRGGBB' or '' = accent), sub,
          selected, group, fixed}
   fixed = not draggable (Other). opts: {kind: 'cat' | 'pay', menu, drag, pressed}
   bind(root, handlers) wires one root once; handlers can be replaced on every
   draw: {onTap(id, el), onMenu(id, anchor), onMove(id, targetId, before, group),
   onNudge(id, delta, group)}. */
(function () {
  'use strict';

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }

  /* "209 . ru 27,63,767.78": one line, as three spans so fit() can stack the
     count over the total (dropping the dot) when the line is wider than the tile. */
  function subHtml(text) {
    var at = String(text).indexOf(' \u00b7 ');
    if (at < 0) return esc(text);
    return '<span>' + esc(text.slice(0, at)) + '</span><span class="ct-dot"> \u00b7 </span><span>' + esc(text.slice(at + 3)) + '</span>';
  }

  /* Equal tiles read alike: if any tile's one-line text does not fit, every
     tile stacks its count over its total. All reads first, then the writes:
     one layout pass. */
  function fit(root) {
    var subs = Array.prototype.slice.call((root || document).querySelectorAll('.ct-sub'));
    subs.forEach(function (el) { el.classList.remove('wrap'); });
    var over = subs.some(function (el) { return el.scrollWidth > el.clientWidth + 1; });
    if (over) subs.forEach(function (el) { el.classList.add('wrap'); });
  }
  var fitQueued = false;
  window.addEventListener('resize', function () {
    if (fitQueued) return;
    fitQueued = true;
    requestAnimationFrame(function () { fitQueued = false; fit(document); });
  });

  /* One tile. Payment tiles take their icon colour from the label (selected
     = accent); category tiles keep the item's own colour, as the phone does. */
  function tileHtml(item, opts) {
    var drag = opts.drag && !item.fixed;
    return '<div class="ct-wrap" data-tile="' + esc(item.id) + '" data-group="' + esc(item.group || '') + '"' +
        (drag ? ' draggable="true"' : '') + '>' +
      '<button type="button" class="ct ct-' + opts.kind + (item.selected ? ' on' : '') + (item.sub ? ' has-sub' : '') + '"' +
        (opts.pressed === false ? '' : ' aria-pressed="' + !!item.selected + '"') + ' data-ct="tap">' +
        '<span class="tile ct-ico"' + (item.color ? ' style="--c:' + esc(item.color) + '"' : '') + '>' + item.glyph + '</span>' +
        '<span class="ct-label">' + esc(item.label) + '</span>' +
        (item.sub ? '<span class="ct-sub n">' + subHtml(item.sub) + '</span>' : '') +
      '</button>' +
      (opts.menu ? '<button type="button" class="ct-more" data-ct="more" aria-haspopup="menu" aria-label="' +
        esc(item.label) + ' menu">' + window.icon('moreVertical', 18) + '</button>' : '') +
    '</div>';
  }

  /* The tiles of one grid. */
  function gridHtml(items, opts) {
    return '<div class="ct-grid' + (opts.kind === 'pay' ? ' ct-grid-pay' : '') + '" role="group"' +
      (opts.label ? ' aria-label="' + esc(opts.label) + '"' : '') + '>' +
      items.map(function (item) { return tileHtml(item, opts); }).join('') + '</div>';
  }

  /* "Category" with its "+ New" button, as FormSectionTitle + the grid's New. */
  function titleHtml(title, newAttrs, count) {
    return '<div class="ct-head"><span class="ct-title" role="heading" aria-level="3">' + esc(title) + '</span>' +
      (count != null ? '<span class="ct-count n">' + esc(count) + '</span>' : '') +
      (newAttrs ? '<button type="button" class="ct-new" ' + newAttrs + '>' + window.icon('plus', 18) + 'New</button>' : '') +
      '</div>';
  }

  /* Move the pressed state without redrawing the grid. */
  function select(root, id) {
    Array.prototype.forEach.call(root.querySelectorAll('.ct-wrap'), function (wrap) {
      var on = wrap.getAttribute('data-tile') === id;
      var button = wrap.querySelector('.ct');
      button.classList.toggle('on', on);
      if (button.hasAttribute('aria-pressed')) button.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
  }

  function bind(root, handlers) {
    root.__ct = handlers;
    if (root.__ctBound) return;
    root.__ctBound = true;
    var dragging = null; // {id, group}
    function wrapOf(event) { return event.target.closest && event.target.closest('.ct-wrap'); }
    function clear() {
      Array.prototype.forEach.call(root.querySelectorAll('.drop-before,.drop-after,.dragging'), function (el) {
        el.classList.remove('drop-before', 'drop-after', 'dragging');
      });
    }
    function before(event, wrap) {
      var rect = wrap.getBoundingClientRect();
      return event.clientX < rect.left + rect.width / 2;
    }

    root.addEventListener('click', function (event) {
      var button = event.target.closest('[data-ct]');
      if (!button || !root.contains(button)) return;
      var wrap = button.closest('.ct-wrap');
      var h = root.__ct;
      if (!wrap || !h) return;
      var id = wrap.getAttribute('data-tile');
      if (button.getAttribute('data-ct') === 'more') { if (h.onMenu) h.onMenu(id, button); return; }
      if (h.onTap) h.onTap(id, button);
    });
    // Right-click is the phone's long-press: the tile's menu.
    root.addEventListener('contextmenu', function (event) {
      var wrap = wrapOf(event);
      var more = wrap && wrap.querySelector('.ct-more');
      var h = root.__ct;
      if (!more || !h || !h.onMenu) return;
      event.preventDefault();
      h.onMenu(wrap.getAttribute('data-tile'), more);
    });
    root.addEventListener('keydown', function (event) {
      var wrap = wrapOf(event), h = root.__ct;
      if (!wrap || !h || !event.altKey || event.target.getAttribute('data-ct') !== 'tap') return;
      var delta = event.key === 'ArrowLeft' || event.key === 'ArrowUp' ? -1
        : event.key === 'ArrowRight' || event.key === 'ArrowDown' ? 1 : 0;
      if (!delta || !h.onNudge || wrap.getAttribute('draggable') !== 'true') return;
      event.preventDefault();
      h.onNudge(wrap.getAttribute('data-tile'), delta, wrap.getAttribute('data-group'));
    });

    root.addEventListener('dragstart', function (event) {
      var wrap = wrapOf(event);
      if (!wrap || wrap.getAttribute('draggable') !== 'true') return;
      dragging = { id: wrap.getAttribute('data-tile'), group: wrap.getAttribute('data-group') };
      event.dataTransfer.effectAllowed = 'move';
      try { event.dataTransfer.setData('text/plain', dragging.id); } catch (err) { /* ignore */ }
      wrap.classList.add('dragging');
    });
    root.addEventListener('dragover', function (event) {
      var wrap = wrapOf(event);
      if (!dragging || !wrap || wrap.getAttribute('data-group') !== dragging.group ||
          wrap.getAttribute('draggable') !== 'true') return;
      event.preventDefault();
      Array.prototype.forEach.call(root.querySelectorAll('.drop-before,.drop-after'), function (el) {
        el.classList.remove('drop-before', 'drop-after');
      });
      wrap.classList.add(before(event, wrap) ? 'drop-before' : 'drop-after');
    });
    root.addEventListener('drop', function (event) {
      var wrap = wrapOf(event), h = root.__ct;
      if (!dragging || !wrap || wrap.getAttribute('data-group') !== dragging.group) { clear(); dragging = null; return; }
      event.preventDefault();
      var drag = dragging, isBefore = before(event, wrap), target = wrap.getAttribute('data-tile');
      clear();
      dragging = null;
      if (target !== drag.id && h && h.onMove) h.onMove(drag.id, target, isBefore, drag.group);
    });
    root.addEventListener('dragend', function () { clear(); dragging = null; });
  }

  /* The tile data for one category (the tile colour and glyph the phone sends)
     and for one payment method; opts: {selected, sub}. */
  function categoryItem(c, opts) {
    opts = opts || {};
    return {
      id: c.id, label: c.name, sub: opts.sub || '', selected: !!opts.selected,
      glyph: window.glyphHtml('categories', c.id, 24, c.name),
      color: window.DhaddaStats.colorOf('categories', c.id, c),
      group: c.type === 'income' ? 'income' : 'expense', fixed: c.id === 'other'
    };
  }
  function paymentItem(a, opts) {
    opts = opts || {};
    return {
      id: a.id, label: a.name, selected: !!opts.selected, group: 'pay',
      glyph: window.paymentGlyph(a.type, 24, a.name),
      color: a.color ? window.DhaddaStats.hex(a.color) : ''
    };
  }

  window.dhaddaTiles = { fit: fit, categoryItem: categoryItem, paymentItem: paymentItem, gridHtml: gridHtml, titleHtml: titleHtml, tileHtml: tileHtml, select: select, bind: bind };
})();
