/* KeepStore - barra fissa del carrello sul telefono e sul tablet (CART-PAGE-CLARITY-1A).
   Mostra il "Totale articoli" e la "Spedizione stimata" (copiati dal riepilogo della pagina, solo visualizzazione: nessun
   calcolo, nessuna somma, nessun annuncio in piu; senza stima la riga non c'e) e un pulsante "Continua" che NON
   fa nessuna azione propria: preme il pulsante vero "Continua con spedizione e pagamento" (btCompleta), quindi la guardia
   dell'attesa quantita di checkout-ui.js, il passo e il server restano quelli del pulsante vero.
   Solo nel passo carrello, mai col messaggio di accesso o con l'ordine non consentito; compare quando il pulsante vero non e
   nel viewport. Durante il salvataggio di una quantita resta visibile e non attiva (il pulsante vero e disabilitato).
   Un tocco alla volta: dopo il primo la barra resta bloccata finche la pagina non torna (pageshow). Senza JavaScript non c'e. */
(function () {
  'use strict';

  var page = document.querySelector('.ks-cart-page.ks-cart-step-cart');
  var main = document.getElementById('MainContent_btCompleta');
  var source = document.querySelector('.ks-cart-subtotal-value');
  var shipping = document.querySelector('[data-ks-cart-shipping]');
  var shippingAmount = shipping && shipping.querySelector('[data-ks-cart-shipping-amount]');
  if (!page || !main || !source || !window.matchMedia) { return; }
  if (document.getElementById('pnlLoginRequired')) { return; }
  if (document.getElementById('MainContent_canorder')) { return; }

  var narrow = window.matchMedia('(max-width: 1199.98px)');
  var bar = null;
  var cta = null;
  var totalEl = null;
  var shippingEl = null;
  var locked = false;
  var lastHeight = -1;

  function clean(node) {
    return node ? node.textContent.replace(/\s+/g, ' ').trim() : '';
  }

  function mainUsable() {
    return !main.disabled && main.getAttribute('aria-disabled') !== 'true';
  }

  function build() {
    bar = document.createElement('div');
    bar.id = 'ksCartBar';
    bar.className = 'ks-cart-bar';
    bar.setAttribute('role', 'region');
    bar.setAttribute('aria-label', 'Totale e prosecuzione dell\'ordine');
    bar.hidden = true;

    var summary = document.createElement('div');
    summary.className = 'ks-cart-bar__summary';
    var label = document.createElement('span');
    label.className = 'ks-cart-bar__label';
    label.textContent = 'Totale articoli';
    totalEl = document.createElement('span');
    totalEl.className = 'ks-cart-bar__total';
    summary.appendChild(label);
    summary.appendChild(totalEl);
    shippingEl = document.createElement('span');
    shippingEl.className = 'ks-cart-bar__shipping';
    shippingEl.hidden = true;
    summary.appendChild(shippingEl);

    cta = document.createElement('button');
    cta.type = 'button';
    cta.className = 'ks-cart-bar__cta';
    cta.textContent = 'Continua';
    cta.setAttribute('aria-label', clean(main) || main.value || 'Continua');

    bar.appendChild(summary);
    bar.appendChild(cta);
    document.body.appendChild(bar);
    if (window.ResizeObserver) { new window.ResizeObserver(syncHeight).observe(bar); }

    cta.addEventListener('click', function () {
      if (locked) { return; }
      if (!narrow.matches || !mainUsable()) { update(); return; }
      locked = true;
      cta.setAttribute('aria-disabled', 'true');
      main.click();
    });
  }

  // il pulsante vero conta "in vista" solo sopra la fascia in basso dove tornano contatti e "torna su" (circa 128 px misurati),
  // altrimenti alla scomparsa della barra il pulsante dei contatti coprirebbe la parte destra di "Continua"
  var FLOAT_ZONE = 140;

  function mainInView() {
    var r = main.getBoundingClientRect();
    var vh = window.innerHeight || document.documentElement.clientHeight;
    return r.bottom > 0 && r.bottom <= vh - FLOAT_ZONE;
  }

  function syncTotal() {
    if (!totalEl) { return; }
    var text = clean(source);
    if (totalEl.textContent !== text) { totalEl.textContent = text; }
  }

  // Il testo si rilegge sempre dal riquadro della pagina (checkout-ui.js: "…" durante il salvataggio, poi l'importo del server).
  // Dopo un errore definitivo il riquadro resta occupato per sempre: li la riga sparisce invece di promettere un'attesa.
  function shippingText() {
    if (!shipping || shipping.hidden) { return ''; }
    if (shipping.getAttribute('aria-busy') === 'true' && !page.classList.contains('ks-cart-quantity-async-ready')) { return ''; }
    var amount = clean(shippingAmount);
    return amount ? 'Spedizione stimata ' + amount : '';
  }

  function syncShipping() {
    var text = shippingText();
    if (shippingEl.textContent !== text) { shippingEl.textContent = text; }
    shippingEl.hidden = !text;
  }

  function syncState() {
    if (!cta) { return; }
    if (locked || !mainUsable()) { cta.setAttribute('aria-disabled', 'true'); } else { cta.removeAttribute('aria-disabled'); }
  }

  function syncHeight() {
    if (bar.hidden) { return; }
    var h = bar.offsetHeight;
    if (h !== lastHeight) {
      lastHeight = h;
      document.documentElement.style.setProperty('--ks-cart-bar-h', h + 'px');
    }
  }

  function update() {
    var show = narrow.matches && main.getClientRects().length > 0 && !mainInView() && clean(source) !== '';
    if (show && !bar) { build(); }
    if (!bar) { return; }
    syncTotal();
    syncShipping();
    syncState();
    if (show === !bar.hidden) {
      if (show) { syncHeight(); }
      return;
    }
    if (!show && bar.contains(document.activeElement)) { main.focus({ preventScroll: true }); }
    bar.hidden = !show;
    document.body.classList.toggle('ks-cart-bar-on', show);
    if (show) { syncHeight(); }
  }

  window.addEventListener('scroll', update, { passive: true });
  window.addEventListener('resize', update);
  window.addEventListener('orientationchange', update);
  window.addEventListener('load', update);
  window.addEventListener('pageshow', function () { locked = false; update(); });
  if (window.visualViewport) { window.visualViewport.addEventListener('resize', update); }
  if (narrow.addEventListener) { narrow.addEventListener('change', update); }
  if (window.MutationObserver) {
    var observer = new window.MutationObserver(update);
    observer.observe(source, { childList: true, characterData: true, subtree: true });
    if (shipping) {
      observer.observe(shipping, { attributes: true, attributeFilter: ['hidden', 'aria-busy'], childList: true, characterData: true, subtree: true });
    }
    new window.MutationObserver(update).observe(main, { attributes: true, attributeFilter: ['disabled', 'aria-disabled', 'class'] });
  }
  update();
})();
