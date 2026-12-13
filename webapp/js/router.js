/* Hash router for the four shell pages. Page modules register a render
   function with dhaddaRouter.register(name, fn); fn receives the #screen
   element and the route name. No reload: only location.hash changes. */
(function () {
  'use strict';

  var ROUTES = ['home', 'history', 'insights', 'ledger'];
  var renderers = {};
  var current = null;

  function parse(hash) {
    var match = /^#\/([A-Za-z]+)$/.exec(hash || '');
    return match && ROUTES.indexOf(match[1]) >= 0 ? match[1] : null;
  }

  function render() {
    var name = parse(location.hash);
    if (!name) {
      name = 'home';
      if (location.hash !== '#/home') { location.hash = '#/home'; return; }
    }
    current = name;
    var screen = document.getElementById('screen');
    if (screen) {
      screen.setAttribute('data-route', name);
      var fn = renderers[name];
      if (typeof fn === 'function') fn(screen, name);
    }
    window.dispatchEvent(new CustomEvent('dhadda:route', { detail: { route: name } }));
  }

  function navigate(name) {
    if (ROUTES.indexOf(name) < 0) name = 'home';
    if (location.hash === '#/' + name) { render(); return; }
    location.hash = '#/' + name;
  }

  function start() {
    window.addEventListener('hashchange', render);
    render();
  }

  window.dhaddaRouter = {
    routes: ROUTES.slice(),
    register: function (name, fn) {
      if (ROUTES.indexOf(name) < 0 || typeof fn !== 'function') return;
      renderers[name] = fn;
      if (name === current) render();
    },
    unregister: function (name) { delete renderers[name]; },
    navigate: navigate,
    start: start,
    render: render,
    current: function () { return current; }
  };
})();
