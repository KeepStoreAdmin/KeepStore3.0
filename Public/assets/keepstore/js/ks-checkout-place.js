/* CHECKOUT-STEPS-1A: nel passo "Spedizione e pagamento" ogni scelta (vettore, pagamento, indirizzo) ricarica la
   pagina. Prima della ricarica si ricorda quale controllo e stato scelto e a che distanza dall'alto dello schermo era;
   dopo la ricarica lo si rimette allo stesso posto, senza animazione, e gli si da il fuoco (mai ai campi di testo, per non
   aprire la tastiera). Il ripristino nativo di ASP.NET usa lo scorrimento animato del tema e a volte si interrompe. */
(function () {
  'use strict';
  var KEY = 'ks-checkout-place';
  var MAX_AGE_MS = 30000;
  var SCOPE_ID = 'MainContent_tOrdine';

  function storage() {
    try { return window.sessionStorage; } catch (e) { return null; }
  }

  function isTracked(el) {
    if (!el || !el.id || !el.closest || !el.closest('#' + SCOPE_ID)) return false;
    var tag = el.tagName.toLowerCase();
    return (tag === 'input' && el.type === 'radio') || tag === 'select';
  }

  function remember(ev) {
    var el = ev.target;
    if (!isTracked(el)) return;
    var s = storage();
    if (!s) return;
    try {
      s.setItem(KEY, JSON.stringify({ id: el.id, top: Math.round(el.getBoundingClientRect().top), t: Date.now(), p: location.pathname }));
    } catch (e) { }
  }

  document.addEventListener('click', remember, true);
  document.addEventListener('change', remember, true);

  function restore() {
    var s = storage();
    if (!s) return;
    var raw = null;
    try { raw = s.getItem(KEY); s.removeItem(KEY); } catch (e) { return; }
    if (!raw) return;
    var saved = null;
    try { saved = JSON.parse(raw); } catch (e) { return; }
    if (!saved || saved.p !== location.pathname || !(Date.now() - saved.t < MAX_AGE_MS)) return;
    var el = document.getElementById(saved.id);
    if (!el || !el.getClientRects().length) return;
    var active = document.activeElement;
    // un fuoco messo dal server (errore, avviso) ha la precedenza: la pagina resta dove l'ha portata il server
    if (active && active !== document.body && active !== document.documentElement) return;

    var root = document.documentElement;
    var touched = false;
    var stop = function () { touched = true; };
    ['wheel', 'touchstart', 'keydown', 'pointerdown'].forEach(function (n) { window.addEventListener(n, stop, { passive: true, once: true }); });

    var place = function () {
      if (touched) return;
      var delta = el.getBoundingClientRect().top - saved.top;
      if (Math.abs(delta) > 1) window.scrollTo(0, window.pageYOffset + delta);
    };
    var previous = root.style.scrollBehavior;
    root.style.scrollBehavior = 'auto';
    place();
    try { el.focus({ preventScroll: true }); } catch (e) { }
    window.setTimeout(place, 150);
    window.setTimeout(function () { place(); root.style.scrollBehavior = previous; }, 500);
  }

  if (document.readyState === 'complete') restore();
  else window.addEventListener('load', restore);
})();
