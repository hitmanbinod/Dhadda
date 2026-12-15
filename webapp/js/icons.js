/* Glyphs come from the phone. It sends the code points it draws (in its own
   Material icon font, served at /fonts/MaterialIcons-Regular.otf) and the
   emoji it shows, in the 'glyphs' settings row; nothing is guessed here.
   Only the drag grip and remove dash, which the phone has no glyph for, are
   inline. */
(function () {
  'use strict';

  var INLINE = {
    grip: '<g fill="currentColor" stroke="none"><circle cx="9" cy="6" r="1.3"/><circle cx="15" cy="6" r="1.3"/><circle cx="9" cy="12" r="1.3"/><circle cx="15" cy="12" r="1.3"/><circle cx="9" cy="18" r="1.3"/><circle cx="15" cy="18" r="1.3"/></g>',
    minus: '<path d="M5 12h14"/>'
  };
  /* icon() name -> key in glyphs.ui */
  var UI = {
    plus: 'add', search: 'search', sync: 'sync', close: 'close', trash: 'delete',
    check: 'check', 'chevron-left': 'chevronLeft', 'chevron-right': 'chevronRight',
    'chevron-down': 'chevronDown', 'chevron-up': 'chevronUp', bank: 'accountAll',
    edit: 'edit', eye: 'visible', calendar: 'calendar', filter: 'filter',
    back: 'back', refresh: 'refresh'
  };

  function glyphs() { return window.DhaddaStats.load().glyphs; }

  function cp(code, size) {
    return '<span class="mi" style="font-size:' + size + 'px" aria-hidden="true">' +
      String.fromCodePoint(code) + '</span>';
  }

  /* A stroke SVG from the phone, tinted with the text colour. */
  function svgMask(path, size) {
    return '<i class="nav-ico" style="width:' + size + 'px;height:' + size + 'px;--m:url(\'' + path + '\')" aria-hidden="true"></i>';
  }

  /* Chrome icon by name, e.g. icon('search', 20). */
  function icon(name, size) {
    size = size || 20;
    if (INLINE[name]) {
      return '<svg width="' + size + '" height="' + size + '" viewBox="0 0 24 24" fill="none" ' +
        'stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" ' +
        'aria-hidden="true">' + INLINE[name] + '</svg>';
    }
    var code = glyphs().ui[UI[name] || name];
    /* An SVG path (All Accounts) is masked like the nav icons. */
    if (typeof code === 'string') {
      return svgMask(code, size);
    }
    return typeof code === 'number' ? cp(code, size) : '<span style="width:' + size + 'px;height:' + size + 'px;display:inline-block"></span>';
  }

  /* The phone's own nav SVG (stroke-only), tinted with the text colour. */
  function navIcon(name, size) {
    var path = glyphs().nav[name];
    if (!path) return '';
    size = size || 22;
    return '<i class="nav-ico" style="width:' + size + 'px;height:' + size + 'px;--m:url(\'' + path + '\')" aria-hidden="true"></i>';
  }

  /* Inside of a tile: emoji, currency symbol or font glyph, as on the phone. */
  function glyph(kind, id, size, fallbackName) {
    var g = glyphs()[kind] && glyphs()[kind][id];
    if (!g) {
      var letter = (fallbackName || '?').trim().charAt(0).toUpperCase();
      return '<span class="sym" style="font-size:' + Math.round(size * 0.8) + 'px">' + letter + '</span>';
    }
    if (g.emoji) return '<span class="emo" style="font-size:' + Math.round(size * 0.9) + 'px">' + g.emoji + '</span>';
    if (g.symbol) return '<span class="sym" style="font-size:' + Math.round(size * 0.78) + 'px">' + g.symbol + '</span>';
    if (g.svg) return svgMask(g.svg, size);
    return cp(g.cp, size);
  }

  /* A payment method's glyph (Cash, Bank, Card, E-wallet, ...): the phone's
     renderPaymentIcon per method type, sent in glyphs.payment. */
  function payment(type, size, name) {
    var map = glyphs().payment || {};
    var code = map[type === 'ewallet' ? 'wallet' : type];
    if (typeof code === 'number') return cp(code, size);
    return '<span class="sym" style="font-size:' + Math.round(size * 0.8) + 'px">' +
      (name || '?').trim().charAt(0).toUpperCase() + '</span>';
  }

  /* A tinted tile for a category / event / account, size in px (36 default). */
  function tile(kind, id, record, box) {
    box = box || 36;
    var color = kind === 'accounts' ? '' : '--c:' + window.DhaddaStats.colorOf(kind, id, record) + ';';
    var inner = Math.round(box * 0.56);
    return '<span class="tile" style="' + color + (box !== 36 ? 'width:' + box + 'px;height:' + box + 'px;flex-basis:' + box + 'px;' : '') + '">' +
      glyph(kind, id, inner, record && record.name) + '</span>';
  }

  window.icon = icon;
  window.iconSvg = svgMask;
  window.navIcon = navIcon;
  window.glyphTile = tile;
  window.glyphHtml = glyph;
  window.paymentGlyph = payment;
})();
