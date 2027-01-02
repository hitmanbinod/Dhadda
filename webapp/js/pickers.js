/* Icon, emoji and colour pickers for the category, event and account forms.
   The choices are the phone's own (sent in the glyphs setting as `pick`):
   the four-page icon sets, the 12 colours and the emoji pages. Nothing here
   lists an icon by hand. */
(function () {
  'use strict';

  var S = window.DhaddaStats;

  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (ch) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[ch];
    });
  }
  function pick() { return S.load().glyphs.pick || {}; }
  function flat(pages) { return (pages || []).reduce(function (all, page) { return all.concat(page); }, []); }
  /* An account icon choice: All Accounts is the phone's SVG, the rest are font glyphs. */
  function choiceHtml(e, size) {
    return e.key === 'all' ? window.iconSvg('/icons/account_all.svg', size) : cpHtml(e.cp, size);
  }

  function cpHtml(cp, size) {
    return '<span class="mi" style="font-size:' + size + 'px" aria-hidden="true">' + String.fromCodePoint(cp) + '</span>';
  }

  /* The phone's colour that a swatch means, as #RRGGBB. */
  function hex(argb) { return S.hex(argb); }

  /* kind: 'category' | 'event' | 'account'.
     record: the stored record, or null for a new one.
     State: {kind, tab, icon, key, emoji, color, startIcon, startColor}
       icon   code point the phone stores for category/event icons
       key    account icon key
       color  ARGB, or 0 for "not chosen" (the stored colour stays) */
  function start(kind, record) {
    var g = pick();
    var st = { kind: kind, record: record || null, tab: 'icon', icon: 0, key: '', emoji: '', color: 0, startIcon: 0, startColor: 0 };
    if (kind === 'account') {
      var iconType = record && record.iconType === 'emoji' ? 'emoji' : 'icon';
      var value = record ? (record.iconValue || '') : '';
      var keys = flat(g.accountIcons).map(function (e) { return e.key; });
      st.tab = iconType;
      if (iconType === 'emoji') st.emoji = value;
      else st.key = keys.indexOf(value) >= 0 ? value : (keys[0] || 'wallet');
      st.startIcon = st.key;
      return st;
    }
    var glyph = record && S.load().glyphs[kind === 'event' ? 'events' : 'categories'][record.id];
    var choices = (g.iconChoices || []);
    if (record) {
      if (glyph && glyph.emoji && kind === 'category') { st.tab = 'emoji'; st.emoji = glyph.emoji; }
      st.icon = record.icon || (choices[0] && choices[0].v) || 0;
      st.cp = glyph && typeof glyph.cp === 'number' ? glyph.cp : null;
      // What the phone draws, which for an old Health differs from the record.
      st.shown = glyph && typeof glyph.color === 'number' ? glyph.color : record.color;
      st.color = (g.colors || []).indexOf(st.shown) >= 0 ? st.shown : 0;
    } else {
      // The phone's New category/event sheet opens on its first icon and teal.
      st.icon = choices[0] ? choices[0].v : 0;
      st.cp = choices[0] ? choices[0].cp : null;
      st.color = (g.colors || [])[5] || 0;
    }
    st.startIcon = st.icon;
    st.startColor = st.color;
    return st;
  }

  function previewHtml(st) {
    var g = pick();
    var color = st.kind === 'account' ? '' : '--c:' + hex(st.color || st.shown || (st.record && st.record.color) || 0xFF607D8B) + ';';
    var inner;
    if (st.tab === 'emoji' && st.emoji) inner = '<span class="emo" style="font-size:32px">' + esc(st.emoji) + '</span>';
    else if (st.kind === 'account') {
      var entry = flat(g.accountIcons).filter(function (e) { return e.key === st.key; })[0];
      inner = entry ? choiceHtml(entry, 32) : '';
    } else {
      inner = st.cp != null ? cpHtml(st.cp, 32) : '';
    }
    return '<span class="tile pk-preview" style="' + color + '">' + inner + '</span>';
  }

  function iconGrid(st) {
    var g = pick();
    if (st.kind === 'account') {
      return flat(g.accountIcons).map(function (e) {
        return '<button type="button" class="pk-cell' + (e.key === st.key && st.tab === 'icon' ? ' on' : '') +
          '" data-pn="pk-icon" data-key="' + esc(e.key) + '" aria-label="' + esc(e.key.replace(/_/g, ' ')) + '">' + choiceHtml(e, 24) + '</button>';
      }).join('');
    }
    var list = flat(g.categoryIcons);
    // The glyph the record is drawn with now, when no page lists it (as the phone adds it first).
    if (st.cp != null && !list.some(function (e) { return e.cp === st.cp; })) list = [{ v: st.icon, cp: st.cp }].concat(list);
    return list.map(function (e) {
      return '<button type="button" class="pk-cell' + (e.cp === st.cp && st.tab === 'icon' ? ' on' : '') +
        '" data-pn="pk-icon" data-v="' + e.v + '" data-cp="' + e.cp + '" aria-label="Icon">' + cpHtml(e.cp, 24) + '</button>';
    }).join('');
  }

  function emojiGrid(st) {
    return flat(pick().emoji).map(function (e) {
      return '<button type="button" class="pk-cell' + (e === st.emoji && st.tab === 'emoji' ? ' on' : '') +
        '" data-pn="pk-emoji" data-e="' + esc(e) + '" aria-label="Emoji ' + esc(e) + '"><span class="emo" style="font-size:24px">' + esc(e) + '</span></button>';
    }).join('');
  }

  function colours(st) {
    return (pick().colors || []).map(function (c) {
      return '<button type="button" class="pk-sw' + (c === st.color ? ' on' : '') + '" data-pn="pk-color" data-c="' + c +
        '" style="--sw:' + hex(c) + '" aria-label="Colour ' + hex(c) + '"></button>';
    }).join('');
  }

  function html(st) {
    var tabs = st.kind === 'event' ? '' :
      '<div class="dw-seg pk-tabs"><button type="button" data-pn="pk-tab" data-tab="icon"' + (st.tab === 'icon' ? ' class="on"' : '') + '>Icons</button>' +
      '<button type="button" data-pn="pk-tab" data-tab="emoji"' + (st.tab === 'emoji' ? ' class="on"' : '') + '>Emoji</button></div>';
    return '<div class="pk">' + '<div class="pk-top">' + previewHtml(st) + '</div>' + tabs +
      '<div class="pk-grid">' + (st.tab === 'emoji' ? emojiGrid(st) : iconGrid(st)) + '</div>' +
      (st.kind === 'account' ? '' : '<div class="dw-label">Colour</div><div class="pk-colors">' + colours(st) + '</div>') + '</div>';
  }

  /* Handles a click on a picker control; true when the state changed. */
  function click(el, st) {
    var act = el.getAttribute('data-pn');
    if (act === 'pk-tab') { st.tab = el.getAttribute('data-tab') === 'emoji' ? 'emoji' : 'icon'; return true; }
    if (act === 'pk-icon') {
      st.tab = 'icon';
      if (st.kind === 'account') st.key = el.getAttribute('data-key');
      else { st.icon = Number(el.getAttribute('data-v')); st.cp = Number(el.getAttribute('data-cp')); }
      return true;
    }
    if (act === 'pk-emoji') { st.tab = 'emoji'; st.emoji = el.getAttribute('data-e'); return true; }
    if (act === 'pk-color') { st.color = Number(el.getAttribute('data-c')); return true; }
    return false;
  }

  /* Redraw just the picker inside `root`. */
  function refresh(root, st) {
    var host = root.querySelector('.pk');
    if (host) host.outerHTML = html(st);
  }

  window.dhaddaPick = { start: start, html: html, click: click, refresh: refresh, flat: flat, pick: pick };
})();
