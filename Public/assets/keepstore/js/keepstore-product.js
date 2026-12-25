/* KeepStore – Product Detail helpers
 * Obiettivi:
 *  - gallery Swiper coerente con il markup del frontend KeepStore
 *  - zoom prodotto stabile (Drift già caricato dal master)
 *  - niente duplicazione artificiale delle immagini
 *  - qty +/- compatibile con input server WebForms
 */

(function () {
  'use strict';

  function domReady(fn) {
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', fn);
    } else {
      fn();
    }
  }

  function qsa(sel, root) {
    return Array.prototype.slice.call((root || document).querySelectorAll(sel));
  }

  function isDesktopZoom() {
    if (window.matchMedia) {
      return window.matchMedia('(min-width: 1200px)').matches;
    }
    return window.innerWidth >= 1200;
  }

  // Numero intero da 1 a 9999 scritto con sole cifre (come App_Code/CartQuantityRule.vb), altrimenti 0.
  function parseWholeQty(value) {
    var text = String(value === null || value === undefined ? '' : value).trim();
    return /^[0-9]{1,4}$/.test(text) ? parseInt(text, 10) : 0;
  }

  function initQtyButtons() {
    qsa('.wg-quantity input').forEach(function (input) {
      input.setAttribute('inputmode', 'numeric');
      // Si riscrive solo una quantita valida. Un testo diverso ("1,5") resta com'e: il server lo rifiuta e spiega, senza toccare
      // il carrello. Niente pattern: il modulo e lo stesso del carrello laterale e bloccherebbe anche gli altri pulsanti.
      input.addEventListener('blur', function () {
        var value = parseWholeQty(input.value);
        if (value > 0) input.value = String(value);
      });
    });

    document.addEventListener('click', function (ev) {
      var btn = ev.target && ev.target.closest ? ev.target.closest('[data-ks-qty]') : null;
      if (!btn) return;

      var wrap = btn.closest ? btn.closest('.wg-quantity') : null;
      if (!wrap) return;

      var input = wrap.querySelector('input');
      if (!input) return;

      var value = parseInt(input.value, 10);
      if (!isFinite(value) || value <= 0) value = 1;

      var mode = btn.getAttribute('data-ks-qty');
      if (mode === 'plus') value += 1;
      if (mode === 'minus') value = Math.max(1, value - 1);
      if (value > 9999) value = 9999;

      input.value = String(value);
    });
  }

  function getGallerySlideCount(main) {
    return qsa('.swiper-wrapper .swiper-slide', main).length;
  }

  function syncThumbsVisibility(main) {
    var thumbsWrap = document.getElementById('ks-product-thumbs-wrap');
    if (!thumbsWrap || !main) return;

    var count = getGallerySlideCount(main);
    thumbsWrap.style.display = count > 1 ? '' : 'none';
  }

  function setupDriftForImage(img, pane) {
    if (!img || !pane || typeof window.Drift === 'undefined') return;

    var zoomUrl = img.getAttribute('data-zoom') || img.getAttribute('data-src') || img.getAttribute('src') || '';
    if (!zoomUrl) return;

    img.setAttribute('data-zoom', zoomUrl);

    if (img._ksDrift) {
      try {
        if (typeof img._ksDrift.enable === 'function') img._ksDrift.enable();
      } catch (e) {
        // ignore
      }
      return;
    }

    try {
      img._ksDrift = new window.Drift(img, {
        paneContainer: pane,
        inlinePane: false,
        hoverBoundingBox: true,
        handleTouch: false,
        sourceAttribute: 'data-zoom'
      });
    } catch (e) {
      if (window.console && console.warn) console.warn('keepstore-product zoom init error', e);
    }
  }

  function setZoomMode() {
    var gallery = document.getElementById('gallery-swiper-started');
    var pane = document.querySelector('.tf-zoom-main');
    if (!gallery || !pane) return;

    var enabled = typeof window.Drift !== 'undefined' && isDesktopZoom();
    pane.style.display = enabled ? '' : 'none';

    qsa('.tf-image-zoom', gallery).forEach(function (img) {
      if (enabled) {
        setupDriftForImage(img, pane);
      } else if (img._ksDrift) {
        try {
          if (typeof img._ksDrift.disable === 'function') img._ksDrift.disable();
        } catch (e) {
          // ignore
        }
      }
    });
  }

  function initSwiperGallery() {
    var main = document.getElementById('gallery-swiper-started');
    var thumbs = document.getElementById('thumbs-swiper-started');
    if (!main) return;

    syncThumbsVisibility(main);
    setZoomMode();

    if (typeof window.Swiper === 'undefined') return;

    try {
      if (main.swiper && typeof main.swiper.destroy === 'function') {
        main.swiper.destroy(true, true);
      }
    } catch (e) {
      // ignore
    }

    try {
      if (thumbs && thumbs.swiper && typeof thumbs.swiper.destroy === 'function') {
        thumbs.swiper.destroy(true, true);
      }
    } catch (e2) {
      // ignore
    }

    var slideCount = getGallerySlideCount(main);
    var thumbsSwiper = null;

    if (thumbs && slideCount > 1) {
      thumbsSwiper = new window.Swiper('#thumbs-swiper-started', {
        slidesPerView: Math.min(4, slideCount),
        spaceBetween: 12,
        freeMode: true,
        watchSlidesProgress: true,
        watchOverflow: true,
        observer: true,
        observeParents: true,
        breakpoints: {
          0: { slidesPerView: Math.min(4, slideCount) },
          768: { slidesPerView: Math.min(5, slideCount) },
          1200: { slidesPerView: Math.min(6, slideCount) }
        }
      });
    }

    new window.Swiper('#gallery-swiper-started', {
      slidesPerView: 1,
      spaceBetween: 10,
      watchOverflow: true,
      observer: true,
      observeParents: true,
      thumbs: thumbsSwiper ? { swiper: thumbsSwiper } : undefined,
      on: {
        init: function () {
          syncThumbsVisibility(main);
          setZoomMode();
        },
        slideChangeTransitionEnd: function () {
          setZoomMode();
        }
      }
    });
  }

  function setupPhotoSwipe(LightboxCtor, PhotoSwipeModule) {
    if (typeof LightboxCtor === 'undefined' || typeof PhotoSwipeModule === 'undefined') return;
    try {
      if (window._ksProductLightbox && typeof window._ksProductLightbox.destroy === 'function') {
        window._ksProductLightbox.destroy();
      }

      window._ksProductLightbox = new LightboxCtor({
        gallery: '#gallery-swiper-started',
        children: 'a',
        pswpModule: PhotoSwipeModule
      });
      window._ksProductLightbox.init();
    } catch (e) {
      if (window.console && console.warn) console.warn('keepstore-product PhotoSwipe init error', e);
    }
  }

  function initPhotoSwipe() {
    if (typeof window.PhotoSwipeLightbox !== 'undefined' && typeof window.PhotoSwipe !== 'undefined') {
      setupPhotoSwipe(window.PhotoSwipeLightbox, window.PhotoSwipe);
      return;
    }

    if (typeof window.Promise === 'undefined') return;

    try {
      if (!window._ksPhotoSwipeModulesPromise) {
        window._ksPhotoSwipeModulesPromise = Promise.all([
          import('./photoswipe-lightbox.esm.min.js'),
          import('./photoswipe.esm.min.js')
        ]);
      }

      window._ksPhotoSwipeModulesPromise.then(function (mods) {
        var LightboxCtor = mods && mods[0] ? (mods[0].default || mods[0].PhotoSwipeLightbox) : null;
        var PhotoSwipeModule = mods && mods[1] ? (mods[1].default || mods[1].PhotoSwipe) : null;
        setupPhotoSwipe(LightboxCtor, PhotoSwipeModule);
      }).catch(function (e) {
        if (window.console && console.warn) console.warn('keepstore-product PhotoSwipe module load error', e);
      });
    } catch (e2) {
      if (window.console && console.warn) console.warn('keepstore-product PhotoSwipe import error', e2);
    }
  }

  function initRefurbBadge() {
    try {
      var isRefurb = false;
      if (typeof window.URLSearchParams !== 'undefined') {
        var params = new URLSearchParams(window.location.search || '');
        var st = params.get('st');
        if (st === '34') isRefurb = true;
      }

      if (!isRefurb) {
        var bodyText = (document.body && document.body.innerText ? document.body.innerText : '').toLowerCase();
        if (bodyText.indexOf('ricondiz') !== -1) isRefurb = true;
      }

      if (!isRefurb) return;

      var name = document.querySelector('.tf-product-info-name');
      if (!name) return;
      if (document.querySelector('.ks-badge-refurb-main')) return;

      var badge = document.createElement('span');
      badge.className = 'ks-badge-refurb-main';
      badge.textContent = 'Ricondizionato';
      name.insertAdjacentElement('afterend', badge);
    } catch (e) {
      // ignore
    }
  }

  // SITE-HIDDEN-PRICES-1A: il server dichiara che questo visitatore non riceve prezzi; anche il confronto conservato nel browser non li mostra.
  function pricesNeedLogin() {
    return !!document.body && document.body.getAttribute('data-ks-prices-login') === '1';
  }

  function loginUrlFor(url) {
    var path = '/articoli.aspx';
    try {
      var target = new URL(url || '', window.location.href);
      if (target.origin === window.location.origin) path = target.pathname + target.search;
    } catch (err) { /* indirizzo non leggibile: si torna al catalogo */ }
    return '/login.aspx?ReturnUrl=' + encodeURIComponent(path);
  }

  function readActionItem(link) {
    if (!link) return null;
    return {
      id: link.getAttribute('data-ks-id') || '',
      tcid: link.getAttribute('data-ks-tcid') || '',
      title: link.getAttribute('data-ks-title') || '',
      brand: link.getAttribute('data-ks-brand') || '',
      category: link.getAttribute('data-ks-category') || '',
      code: link.getAttribute('data-ks-code') || '',
      url: link.getAttribute('data-ks-url') || link.getAttribute('href') || '',
      image: link.getAttribute('data-ks-img') || '',
      price: link.getAttribute('data-ks-price') || '',
      oldPrice: link.getAttribute('data-ks-old-price') || '',
      available: link.getAttribute('data-ks-available') || '',
      cartUrl: link.getAttribute('data-ks-cart-url') || '',
      description: link.getAttribute('data-ks-description') || '',
      purchasable: link.getAttribute('data-ks-purchasable') !== '0',
      login: link.getAttribute('data-ks-purchasable') === 'login',
      choose: link.getAttribute('data-ks-choose') === '1'
    };
  }

  function stopTemplateDemoHandlers(ev) {
    if (!ev) return;
    ev.preventDefault();
    ev.stopPropagation();
    if (ev.stopImmediatePropagation) ev.stopImmediatePropagation();
  }

  function navigateKeepStore(url) {
    if (!url || url === '#') return;
    window.location.assign(url);
  }

  // Testo non valido = quantita di ripiego (quella gia nel carrello, o 1): mai pezzi aggiunti o tolti per una virgola.
  function normalizeQty(value, fallback) {
    return parseWholeQty(value) || fallback || 1;
  }

  function normalizeExistingQty(value) {
    var qty = parseInt(value || '0', 10);
    if (!isFinite(qty) || qty <= 0) qty = 0;
    if (qty > 9999) qty = 9999;
    return qty;
  }

  function getCartUrlQty(link) {
    var url = link ? (link.getAttribute('href') || link.getAttribute('data-ks-cart-url') || '') : '';
    var match = /[?&]qty=([^&#]*)/i.exec(url);
    return normalizeQty(match ? decodeURIComponent(match[1].replace(/\+/g, ' ')) : '1');
  }

  function findCardQty(link) {
    var card = link && link.closest ? link.closest('.card-product') : null;
    var input = card ? card.querySelector('input.ks-qty') : null;
    if (!input) return 1;
    var qty = normalizeQty(input.value, normalizeExistingQty(input.getAttribute('data-ks-existing-cart-qty')));
    input.value = String(qty);
    return qty;
  }

  function findCardQtyToAdd(link) {
    var card = link && link.closest ? link.closest('.card-product') : null;
    var input = card ? card.querySelector('input.ks-qty') : null;
    if (!input) return getCartUrlQty(link);

    var existingQty = normalizeExistingQty(input.getAttribute('data-ks-existing-cart-qty') || link.getAttribute('data-ks-existing-cart-qty'));
    var desiredQty = normalizeQty(input.value, existingQty);
    input.value = String(desiredQty);

    if (existingQty <= 0) return desiredQty;

    return desiredQty - existingQty;
  }

  function setUrlParam(url, key, value) {
    if (!url || url === '#') return url;
    var hash = '';
    var hashIdx = url.indexOf('#');
    if (hashIdx >= 0) {
      hash = url.substring(hashIdx);
      url = url.substring(0, hashIdx);
    }

    var re = new RegExp('([?&])' + key + '=[^&]*', 'i');
    if (re.test(url)) {
      url = url.replace(re, '$1' + key + '=' + encodeURIComponent(value));
    } else {
      url += (url.indexOf('?') >= 0 ? '&' : '?') + key + '=' + encodeURIComponent(value);
    }

    return url + hash;
  }

  function getUrlParam(url, key) {
    if (!url) return '';
    var match = new RegExp('[?&]' + key + '=([^&#]*)', 'i').exec(url);
    return match ? decodeURIComponent(match[1].replace(/\+/g, ' ')) : '';
  }

  function normalizeTcid(value) {
    var parsed = parseInt(String(value || '-1').replace(/[^\d-]/g, ''), 10);
    return (!isFinite(parsed) || parsed <= 0) ? '-1' : String(parsed);
  }

  function formatCartQuantity(value) {
    var quantity = parseFloat(String(value || '0').replace(',', '.'));
    if (!isFinite(quantity) || quantity < 0) quantity = 0;
    return Math.floor(quantity) === quantity ? String(quantity) : String(Math.round(quantity * 100) / 100).replace('.', ',');
  }

  function newCartRequestId() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') return window.crypto.randomUUID();
    var bytes = new Uint8Array(16);
    if (window.crypto && typeof window.crypto.getRandomValues === 'function') {
      window.crypto.getRandomValues(bytes);
      bytes[6] = (bytes[6] & 15) | 64;
      bytes[8] = (bytes[8] & 63) | 128;
      var hex = Array.prototype.map.call(bytes, function (value) { return ('0' + value.toString(16)).slice(-2); }).join('');
      return hex.substring(0, 8) + '-' + hex.substring(8, 12) + '-' + hex.substring(12, 16) + '-' + hex.substring(16, 20) + '-' + hex.substring(20);
    }
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, function (char) {
      var random = Math.floor(Math.random() * 16);
      return (char === 'x' ? random : ((random & 3) | 8)).toString(16);
    });
  }

  function catalogAsyncConfig(link) {
    var page = link && link.closest ? link.closest('[data-ks-async-cart-endpoint]') : null;
    if (page === document.body) page = null;
    if (!page || typeof window.fetch !== 'function') return null;
    var endpoint = page.getAttribute('data-ks-async-cart-endpoint') || '';
    var token = page.getAttribute('data-ks-async-cart-token') || '';
    return endpoint && token ? { page: page, endpoint: endpoint, token: token } : null;
  }

  function setCatalogCartStatus(config, message, showVisibleError) {
    var status = config && config.page ? config.page.querySelector('[data-ks-async-cart-status], #ksCatalogCartStatus') : null;
    if (!status) return;

    status.textContent = message || '';
    if (!status.hasAttribute('data-ks-async-cart-status')) return;

    if (showVisibleError && message) {
      status.classList.remove('visually-hidden');
      status.classList.add('container', 'alert', 'alert-danger', 'mt-3');
    } else {
      status.classList.add('visually-hidden');
      status.classList.remove('container', 'alert', 'alert-danger', 'mt-3');
    }
  }

  function setCatalogCartBusy(link, busy) {
    if (!link) return;
    if (busy) {
      link.setAttribute('data-ks-cart-busy', '1');
      link.setAttribute('aria-busy', 'true');
      link.setAttribute('aria-disabled', 'true');
      link.classList.add('disabled');
    } else {
      link.removeAttribute('data-ks-cart-busy');
      link.removeAttribute('aria-busy');
      link.removeAttribute('aria-disabled');
      link.classList.remove('disabled');
    }
  }

  function cartLinkIdentity(link) {
    var href = link ? (link.getAttribute('href') || link.getAttribute('data-ks-cart-url') || '') : '';
    return {
      id: String((link && link.getAttribute('data-ks-id')) || getUrlParam(href, 'id') || '').replace(/\D/g, ''),
      tcid: normalizeTcid((link && link.getAttribute('data-ks-tcid')) || getUrlParam(href, 'TCid') || '-1')
    };
  }

  function cartIntentFingerprint(identity, qtyToAdd) {
    return 'cart-add|' + identity.id + '|' + identity.tcid + '|' + String(qtyToAdd);
  }

  function requestIdForIntent(link, identity, qtyToAdd) {
    var fingerprint = cartIntentFingerprint(identity, qtyToAdd);
    var currentFingerprint = link.getAttribute('data-ks-request-fingerprint') || '';
    var requestId = link.getAttribute('data-ks-request-id') || '';
    if (requestId && (!currentFingerprint || currentFingerprint === fingerprint)) {
      link.setAttribute('data-ks-request-fingerprint', fingerprint);
      return requestId;
    }

    requestId = newCartRequestId();
    link.setAttribute('data-ks-request-id', requestId);
    link.setAttribute('data-ks-request-fingerprint', fingerprint);
    return requestId;
  }

  function clearCartIntent(link, identity, qtyToAdd) {
    if (!link) return;
    if ((link.getAttribute('data-ks-request-fingerprint') || '') !== cartIntentFingerprint(identity, qtyToAdd)) return;
    link.removeAttribute('data-ks-request-id');
    link.removeAttribute('data-ks-request-fingerprint');
  }

  function nativeCartActionValue(identity, qtyToAdd, requestId) {
    return formEncode({
      id: identity.id,
      tcid: identity.tcid,
      qty: qtyToAdd,
      requestId: requestId,
      operation: 'cart-add'
    });
  }

  function prepareNativeCartSubmit(link, identity, qtyToAdd) {
    var requestId = requestIdForIntent(link, identity, qtyToAdd);
    link.setAttribute('form', 'ksNativeCartForm');
    link.setAttribute('name', 'ksCartAction');
    link.setAttribute('value', nativeCartActionValue(identity, qtyToAdd, requestId));
    return requestId;
  }

  function replaceCartAnchor(anchor) {
    if (!anchor || String(anchor.tagName).toLowerCase() !== 'a') return anchor;
    var button = document.createElement('button');
    Array.prototype.forEach.call(anchor.attributes || [], function (attribute) {
      if (String(attribute.name).toLowerCase() === 'href') return;
      button.setAttribute(attribute.name, attribute.value);
    });
    button.type = 'submit';
    button.setAttribute('form', 'ksNativeCartForm');
    button.setAttribute('name', 'ksCartAction');
    button.setAttribute('data-ks-cart-url', anchor.getAttribute('href') || anchor.getAttribute('data-ks-cart-url') || 'cart_add.aspx');
    button.innerHTML = anchor.innerHTML;
    anchor.parentNode.replaceChild(button, anchor);
    return button;
  }

  function normalizeCartActionElements(root) {
    var scope = root && root.querySelectorAll ? root : document;
    qsa('a.js-ks-cart-link', scope).forEach(replaceCartAnchor);
  }

  function observeDynamicCartActions() {
    if (!window.MutationObserver || !document.body) return;
    var observer = new MutationObserver(function (mutations) {
      mutations.forEach(function (mutation) {
        Array.prototype.forEach.call(mutation.addedNodes || [], function (node) {
          if (!node || node.nodeType !== 1) return;
          if (node.matches && node.matches('a.js-ks-cart-link')) replaceCartAnchor(node);
          normalizeCartActionElements(node);
        });
      });
    });
    observer.observe(document.body, { childList: true, subtree: true });
  }

  function formEncode(values) {
    return Object.keys(values).map(function (key) {
      return encodeURIComponent(key) + '=' + encodeURIComponent(values[key]);
    }).join('&');
  }

  function updateCatalogCardState(config, identity, quantity) {
    var quantityText = formatCartQuantity(quantity);
    qsa('.js-ks-cart-link', config.page).forEach(function (candidate) {
      var candidateIdentity = cartLinkIdentity(candidate);
      if (candidateIdentity.id !== identity.id || candidateIdentity.tcid !== identity.tcid) return;

      candidate.setAttribute('data-ks-existing-cart-qty', quantityText);
      var card = candidate.closest ? candidate.closest('.card-product') : null;
      if (!card) return;
      card.classList.add('ks-card-in-cart');

      qsa('input.ks-qty', card).forEach(function (input) {
        input.value = quantityText;
        input.setAttribute('data-ks-existing-cart-qty', quantityText);
        input.classList.add('ks-cart-qty-input-present');

        var qtyWrap = input.closest ? input.closest('.ks-qty-wrap') : null;
        if (qtyWrap) qtyWrap.classList.add('ks-cart-qty-present');
        var actionRow = qtyWrap ? qtyWrap.parentElement : input.parentElement;
        if (actionRow) {
          actionRow.classList.add('ks-cart-qty-present');
          actionRow.setAttribute('title', 'Nel carrello: ' + quantityText);
          actionRow.setAttribute('aria-label', 'Nel carrello: ' + quantityText);
        }
      });
    });
  }

  function updateCartHeader(count) {
    var countText = formatCartQuantity(count);
    qsa('[data-ks-cart-count]').forEach(function (node) {
      node.textContent = countText;
    });
    qsa('[data-bs-target="#ksMiniCartCanvas"]').forEach(function (link) {
      link.setAttribute('aria-label', 'Apri carrello, ' + countText + ' articoli');
    });
  }

  function updateMiniCart(html) {
    if (!html) return false;
    var holder = document.createElement('div');
    holder.innerHTML = html;
    var sourceContent = holder.querySelector('#ksMiniCartCanvas .ks-mini-cart-content');
    var targetCanvas = document.getElementById('ksMiniCartCanvas');
    var targetContent = targetCanvas ? targetCanvas.querySelector('.ks-mini-cart-content') : null;
    if (!sourceContent || !targetContent) return false;
    targetContent.innerHTML = sourceContent.innerHTML;
    return true;
  }

  var asyncMiniCartFocusTarget = null;
  var asyncMiniCartFocusBound = false;

  function bindAsyncMiniCartFocus(canvas) {
    if (asyncMiniCartFocusBound) return;
    asyncMiniCartFocusBound = true;
    canvas.addEventListener('shown.bs.offcanvas', function () {
      if (!asyncMiniCartFocusTarget) return;
      var close = canvas.querySelector('.ks-mini-cart-close');
      if (close) close.focus();
    });
    canvas.addEventListener('hidden.bs.offcanvas', function () {
      var target = asyncMiniCartFocusTarget;
      asyncMiniCartFocusTarget = null;
      if (target && target.isConnected && !target.disabled && typeof target.focus === 'function') {
        target.focus({ preventScroll: true });
      }
    });
  }

  function openMiniCart(origin) {
    var canvas = document.getElementById('ksMiniCartCanvas');
    if (!canvas || !window.bootstrap || !window.bootstrap.Offcanvas) return;
    bindAsyncMiniCartFocus(canvas);
    asyncMiniCartFocusTarget = origin && origin.isConnected ? origin : null;
    window.bootstrap.Offcanvas.getOrCreateInstance(canvas).show();
    if (canvas.classList.contains('show') && asyncMiniCartFocusTarget) {
      var close = canvas.querySelector('.ks-mini-cart-close');
      if (close) close.focus();
    }
  }

  function applyCatalogCartResponse(config, link, identity, data) {
    var product = data && data.product ? data.product : {};
    var cart = data && data.cart ? data.cart : {};
    var productIdentity = {
      id: String(product.id || identity.id),
      tcid: normalizeTcid(product.tcid || identity.tcid)
    };

    var miniCartUpdated = updateMiniCart(data.miniCartHtml || '');
    window.KeepStoreCartState = { items: Array.isArray(cart.items) ? cart.items : [] };
    updateCatalogCardState(config, productIdentity, product.qty || 0);
    updateCartHeader(cart.count || 0);
    if (window.KeepStoreCartBadges && typeof window.KeepStoreCartBadges.refresh === 'function') {
      window.KeepStoreCartBadges.refresh();
    }
    if (!miniCartUpdated) {
      var content = document.querySelector('#ksMiniCartCanvas .ks-mini-cart-content');
      if (content) {
        content.textContent = '';
        var notice = document.createElement('p');
        notice.className = 'p-4 mb-0';
        notice.textContent = 'Anteprima non disponibile. Apri il carrello per vedere il contenuto aggiornato.';
        content.appendChild(notice);
      }
      setCatalogCartStatus(config, 'Prodotto aggiunto. Apri il carrello per verificare il contenuto.', true);
      return;
    }
    setCatalogCartStatus(config, data.message || 'Prodotto aggiunto al carrello.');
    openMiniCart(link);
  }

  function submitCatalogCart(config, link, qtyToAdd) {
    if (link.getAttribute('data-ks-cart-busy') === '1') return;

    var identity = cartLinkIdentity(link);
    if (!identity.id) {
      setCatalogCartStatus(config, 'Prodotto non valido. Riprova.', true);
      return;
    }

    var requestId = prepareNativeCartSubmit(link, identity, qtyToAdd);
    var body = formEncode({
      id: identity.id,
      tcid: identity.tcid,
      qty: qtyToAdd,
      requestId: requestId,
      csrfToken: config.token
    });

    setCatalogCartBusy(link, true);
    setCatalogCartStatus(config, 'Aggiornamento carrello in corso.');

    window.fetch(config.endpoint, {
      method: 'POST',
      credentials: 'same-origin',
      cache: 'no-store',
      redirect: 'error',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'X-Requested-With': 'XMLHttpRequest'
      },
      body: body
    }).then(function (response) {
      return response.text().then(function (text) {
        var data = null;
        try { data = JSON.parse(text); } catch (e) {}
        if (data && !data.ok && data.productUrl) navigateKeepStore(data.productUrl);
        if (!response.ok || !data || !data.ok) {
          var responseError = new Error(data && data.message ? data.message : 'Non e\' stato possibile aggiornare il carrello. Riprova.');
          responseError.ksRefreshRequired = !!(data && data.refreshRequired);
          responseError.ksTerminal = response.status >= 400 && response.status < 500 && !responseError.ksRefreshRequired;
          throw responseError;
        }
        return data;
      });
    }).then(function (data) {
      applyCatalogCartResponse(config, link, identity, data);
      clearCartIntent(link, identity, qtyToAdd);
    }).catch(function (error) {
      if (error && error.ksTerminal) clearCartIntent(link, identity, qtyToAdd);
      var message = error && error.message ? error.message : 'Risposta del carrello non disponibile. Verifica il carrello prima di riprovare.';
      setCatalogCartStatus(config, message, true);
    }).then(function () {
      setCatalogCartBusy(link, false);
    });
  }

  function initCardActionLinks() {
    document.addEventListener('click', function (ev) {
      var cartLink = ev.target && ev.target.closest ? ev.target.closest('.js-ks-cart-link') : null;
      if (cartLink && (cartLink.disabled || cartLink.getAttribute('aria-disabled') === 'true')) {
        // Articolo non acquistabile: nessuna aggiunta, nessun messaggio.
        ev.preventDefault();
        return;
      }
      if (cartLink && cartLink.getAttribute('data-ks-choose-url')) {
        // Articolo con varianti: si sceglie nella scheda, nessuna aggiunta da qui.
        stopTemplateDemoHandlers(ev);
        navigateKeepStore(cartLink.getAttribute('data-ks-choose-url'));
        return;
      }
      if (cartLink) {
        var asyncConfig = catalogAsyncConfig(cartLink);
        if (asyncConfig) {
          stopTemplateDemoHandlers(ev);
          if (cartLink.getAttribute('data-ks-cart-busy') === '1') return;
          var asyncQtyToAdd = findCardQtyToAdd(cartLink);
          if (asyncQtyToAdd === 0) {
            var unchangedQty = findCardQty(cartLink);
            setCatalogCartStatus(asyncConfig, 'Nel carrello sono già presenti ' + unchangedQty + (unchangedQty === 1 ? ' pezzo.' : ' pezzi.'));
            return;
          }
          submitCatalogCart(asyncConfig, cartLink, asyncQtyToAdd);
          return;
        }

        var qtyToAdd = findCardQtyToAdd(cartLink);
        var identity = cartLinkIdentity(cartLink);
        if (!identity.id) {
          stopTemplateDemoHandlers(ev);
          return;
        }
        prepareNativeCartSubmit(cartLink, identity, qtyToAdd);
        if (qtyToAdd === 0) {
          stopTemplateDemoHandlers(ev);
          return;
        }
        return;
      }

      var wishlistLink = ev.target && ev.target.closest ? ev.target.closest('.js-ks-wishlist-link') : null;
      if (wishlistLink) {
        stopTemplateDemoHandlers(ev);
        navigateKeepStore(wishlistLink.getAttribute('href'));
      }
    }, true);
  }

  function setText(id, value) {
    var el = document.getElementById(id);
    if (el) el.textContent = value || '';
  }

  function setHref(id, value) {
    var el = document.getElementById(id);
    if (el && value) el.setAttribute('href', value);
  }

  // Stato del pulsante dell'anteprima riscritto a ogni apertura: "Non disponibile" senza invio solo quando la scheda
  // del catalogo lo dichiara (data-ks-purchasable="0"); altrimenti il pulsante di sempre.
  function setCartButtonState(button, purchasable) {
    var label = button.querySelector('span');
    button.disabled = !purchasable;
    button.classList.toggle('ks-card-buy-unavailable', !purchasable);
    if (label) label.textContent = purchasable ? 'Aggiungi al carrello' : 'Non disponibile';
    if (purchasable) {
      button.removeAttribute('aria-disabled');
      return;
    }
    button.setAttribute('aria-disabled', 'true');
    button.removeAttribute('form');
    button.removeAttribute('name');
    button.removeAttribute('value');
  }

  function setCartButton(id, item, qtyToAdd) {
    var button = document.getElementById(id);
    if (!button || !item) return;
    button.removeAttribute('data-ks-choose-url');
    setCartButtonState(button, item.purchasable !== false);
    if (item.purchasable === false) return;
    if (item.login) {
      var loginLabel = button.querySelector('span');
      if (loginLabel) loginLabel.textContent = 'Accedi o registrati';
      ['form', 'name', 'value'].forEach(function (name) { button.removeAttribute(name); });
      button.setAttribute('data-ks-choose-url', loginUrlFor(item.url));
      return;
    }
    if (item.choose) {
      var chooseLabel = button.querySelector('span');
      if (chooseLabel) chooseLabel.textContent = 'Scegli taglia e colore';
      ['form', 'name', 'value'].forEach(function (name) { button.removeAttribute(name); });
      button.setAttribute('data-ks-choose-url', item.url);
      return;
    }
    var identity = {
      id: String(item.id || getUrlParam(item.cartUrl, 'id') || '').replace(/\D/g, ''),
      tcid: normalizeTcid(item.tcid || getUrlParam(item.cartUrl, 'TCid') || '-1')
    };
    button.setAttribute('data-ks-id', identity.id);
    button.setAttribute('data-ks-tcid', identity.tcid);
    button.setAttribute('data-ks-cart-url', item.cartUrl || 'cart_add.aspx');
    prepareNativeCartSubmit(button, identity, qtyToAdd);
  }

  function setQuickViewImage(item) {
    var img = document.getElementById('ksQuickViewMainImage');
    if (!img || !item || !item.image) return;
    img.setAttribute('src', item.image);
    img.setAttribute('data-src', item.image);
    img.setAttribute('alt', item.title || 'Prodotto');
  }

  // Stato del prezzo nell'anteprima: lo stesso della scheda da cui si apre. Il browser non calcola importi: il prezzo precedente
  // arriva dal server (data-ks-old-price) solo quando la scheda mostra lo sconto. Lo stato e riscritto per intero a ogni apertura.
  var PRICE_ON_REQUEST = 'Prezzo su richiesta';

  function setQuickViewPrice(item) {
    var price = document.getElementById('ksQuickViewPrice');
    if (!price) return;
    var wrap = document.getElementById('ksQuickViewOldPriceWrap');
    var old = document.getElementById('ksQuickViewOldPrice');
    var text = item.price || PRICE_ON_REQUEST;
    var state = 'normal';
    if (text === PRICE_ON_REQUEST || item.login) state = 'ask';
    else if (item.oldPrice && wrap && old) state = 'sale';
    price.textContent = text;
    price.className = 'ks-price-state--' + state;
    if (old) old.textContent = state === 'sale' ? item.oldPrice : '';
    if (wrap) wrap.hidden = state !== 'sale';
  }

  function initQuickViewActions() {
    document.addEventListener('click', function (ev) {
      var link = ev.target && ev.target.closest ? ev.target.closest('.js-ks-quickview') : null;
      if (!link) return;

      stopTemplateDemoHandlers(ev);
      var item = readActionItem(link);
      if (!item) return;
      var quickViewQtyToAdd = findCardQtyToAdd(link);
      item.cartUrl = quickViewQtyToAdd > 0 ? setUrlParam(item.cartUrl || item.url, 'qty', quickViewQtyToAdd) : '#';

      setText('ksQuickViewMeta', item.category || item.brand || 'Prodotto');
      var title = document.getElementById('ksQuickViewTitle');
      if (title) {
        title.textContent = item.title || 'Prodotto';
        if (item.url) title.setAttribute('href', item.url);
      }
      setText('ksQuickViewSold', item.brand ? 'Marca: ' + item.brand : 'Scheda prodotto');
      setText('ksQuickViewAvailable', item.available || '');
      setQuickViewPrice(item);
      setText('ksQuickViewDescription', item.description || item.category || '');
      setQuickViewImage(item);
      setHref('ksQuickViewImageLink', item.url);
      setHref('ksQuickViewOpenLink', item.url);
      setCartButton('ksQuickViewCartLink', item, quickViewQtyToAdd);
      showQuickViewModal(link);
    }, true);
  }

  function showQuickViewModal(trigger) {
    var modal = document.getElementById('quickView');
    if (!modal) return;

    if (!modal.ksQuickViewFocus) {
      var state = modal.ksQuickViewFocus = { trigger: null, leaving: false };
      modal.addEventListener('shown.bs.modal', function () {
        if (!state.leaving && !modal.contains(document.activeElement)) modal.focus();
      });
      modal.addEventListener('hidden.bs.modal', function () {
        var opener = state.trigger;
        state.trigger = null;
        if (state.leaving || document.visibilityState !== 'visible' ||
            document.querySelector('.modal.show, .offcanvas.show')) return;
        var active = document.activeElement;
        if (active !== document.body && active !== document.documentElement && !modal.contains(active)) return;
        if (!opener || !opener.isConnected || opener.disabled || opener.getAttribute('aria-disabled') === 'true') {
          if (modal.contains(active)) active.blur();
          return;
        }
        var style = window.getComputedStyle(opener);
        if (style.visibility !== 'visible' && opener.closest('#ksCatalogPage #gridLayout article.card-product')) {
          var card = opener.closest('#ksCatalogPage #gridLayout article.card-product');
          var entry = card.querySelector('.product-img');
          if (entry) entry.focus({ preventScroll: true });
          style = window.getComputedStyle(opener);
        }
        if (!opener.getClientRects().length || style.visibility !== 'visible' || style.opacity === '0') {
          if (modal.contains(active)) active.blur();
          return;
        }
        opener.focus({ preventScroll: true });
      });
      modal.addEventListener('click', function (event) {
        var link = event.target.closest ? event.target.closest('a[href]') : null;
        if (!link || !modal.contains(link) || !link.getAttribute('href') || link.getAttribute('href').charAt(0) === '#') return;
        Promise.resolve().then(function () { if (!event.defaultPrevented) state.leaving = true; });
      });
      var cartForm = document.getElementById('ksNativeCartForm');
      if (cartForm) cartForm.addEventListener('submit', function (event) {
        if (!event.submitter || !modal.contains(event.submitter)) return;
        Promise.resolve().then(function () { if (!event.defaultPrevented) state.leaving = true; });
      });
    }
    modal.ksQuickViewFocus.trigger = trigger;
    modal.ksQuickViewFocus.leaving = false;

    if (window.bootstrap && bootstrap.Modal) {
      bootstrap.Modal.getOrCreateInstance(modal).show(trigger);
      return;
    }

    modal.classList.add('show');
    modal.style.display = 'block';
    modal.removeAttribute('aria-hidden');
    modal.setAttribute('aria-modal', 'true');
    document.body.classList.add('modal-open');
  }

  function compareList() {
    try { return JSON.parse(localStorage.getItem('ks_compare_products') || '[]') || []; } catch (err) { return []; }
  }

  function saveCompare(list) {
    try { localStorage.setItem('ks_compare_products', JSON.stringify((list || []).slice(0, 12))); } catch (err) {}
    var count = document.getElementById('ksCompareCount');
    if (count) count.textContent = String((list || []).length);
    renderComparePage();
  }

  function renderCompareDrawer() {
    var wrap = document.getElementById('ksCompareDrawerWrap');
    if (!wrap) return;

    var list = compareList();
    var empty = document.querySelector('.mini-compare-empty');
    var buttons = document.querySelector('#compare .tf-compare-buttons');
    wrap.innerHTML = list.map(function (item, idx) {
      return '<div class="tf-compare-item" data-idx="' + idx + '">' +
        '<a class="image" href="' + escapeHtml(item.url || '#') + '">' +
        (item.image ? '<img src="' + escapeHtml(item.image) + '" alt="' + escapeHtml(item.title || '') + '">' : '') +
        '</a>' +
        '<div class="content">' +
        '<a class="link text-secondary body-md-2 fw-semibold" href="' + escapeHtml(item.url || '#') + '">' + escapeHtml(item.title || '') + '</a>' +
        '<p class="price-wrap fw-medium">' + escapeHtml(pricesNeedLogin() ? '' : item.price || '') + '</p>' +
        '</div>' +
        '<button type="button" class="remove link" data-ks-remove-compare="' + idx + '" aria-label="' + escapeHtml('Rimuovi ' + (item.title || 'prodotto')) + '"><i class="icon icon-close"></i></button>' +
        '</div>';
    }).join('');

    if (empty) empty.style.display = list.length ? 'none' : '';
    if (buttons) buttons.classList.toggle('d-none', !list.length);
    wrap.style.display = list.length ? '' : 'none';
  }

  var compareCommercialSignature = null;
  var compareCommercialVersion = 0;
  var compareCommercialCancel = null;

  function comparePageEntries() {
    var stored = compareList();
    if (!Array.isArray(stored)) return [];
    return stored.slice(0, 12).map(function (item, idx) {
      if (!item || typeof item !== 'object') return null;
      var id = String(item.id || '');
      var tc = item.tcid == null || item.tcid === '' ? '-1' : String(item.tcid);
      var valid = /^[1-9][0-9]*$/.test(id) && Number(id) <= 2147483647 &&
        /^(?:-1|0|[1-9][0-9]*)$/.test(tc) && Number(tc) <= 2147483647;
      return { id: valid ? Number(id) : null, TCId: valid ? (Number(tc) === 0 ? -1 : Number(tc)) : null,
        choose: item.choose === true, idx: idx, title: item.title || item.name || 'Prodotto', brand: item.brand, code: item.code,
        category: item.category, url: item.url, image: item.image };
    }).filter(Boolean);
  }

  function compareCommercialKey(id, tc) { return String(id) + ':' + String(tc); }

  function readCompareSnapshot(data, requested) {
    if (!data || data.ok !== true || data.state !== 'Ready' || !Array.isArray(data.items) ||
        !data.vat || (data.vat.mode !== 1 && data.vat.mode !== 2) ||
        typeof data.vat.label !== 'string' || !data.vat.label.trim() || data.items.length !== requested.length) throw new Error('Invalid snapshot');
    var reserved = data.pricesReserved === true;
    var reservedText = reserved && typeof data.reservedText === 'string' ? data.reservedText : '';
    var expected = Object.create(null);
    requested.forEach(function (item) { expected[compareCommercialKey(item.id, item.TCId)] = true; });
    var result = Object.create(null);
    data.items.forEach(function (item) {
      if (!item || !Number.isInteger(item.id) || !Number.isInteger(item.TCId)) throw new Error('Invalid identity');
      var key = compareCommercialKey(item.id, item.TCId);
      if (!expected[key] || result[key] || typeof item.verified !== 'boolean') throw new Error('Unexpected identity');
      if (item.verified && ((reserved ? item.price !== null : typeof item.price !== 'number' || !isFinite(item.price) || item.price <= 0) ||
          !item.availability || typeof item.availability.available !== 'boolean' ||
          typeof item.availability.text !== 'string' || !item.availability.text.trim())) throw new Error('Invalid commercial data');
      result[key] = item.verified ? { price: item.price, reserved: reserved, reservedText: reservedText, availability: item.availability, vat: data.vat.label } : null;
      // Mark NotVerified identities as consumed without accepting their commercial fields.
      delete expected[key];
    });
    if (Object.keys(expected).length) throw new Error('Missing identity');
    return result;
  }

  function captureComparePageFocus(grid, shell, becomingEmpty) {
    var active = document.activeElement;
    var state = { scrollLeft: grid.scrollLeft };
    if (!grid.contains(active) && !(becomingEmpty && shell && shell.contains(active))) return state;

    state.active = active;
    var card = active.closest ? active.closest('.ks-compare-page-card') : null;
    if (!card || !grid.contains(card)) return state;
    state.position = qsa('.ks-compare-page-card', grid).indexOf(card);
    var productLink = card.querySelector('.content > a');
    state.url = productLink ? productLink.getAttribute('href') : null;
    state.action = active.matches('[data-ks-remove-compare]') ? '[data-ks-remove-compare]' :
      active.matches('.js-ks-cart-link') ? '.js-ks-cart-link' :
      active.matches('a.image') ? 'a.image' : active.matches('.content > a') ? '.content > a' : '.content .tf-btn[href]';
    return state;
  }

  function restoreComparePageFocus(grid, state, becomingEmpty) {
    if (state.active && document.visibilityState === 'visible') {
      var active = document.activeElement;
      if (active === state.active || active === document.body || active === document.documentElement) {
        var target;
        if (becomingEmpty) {
          target = document.getElementById('ksCompareEmptyCatalogLink');
        } else if (state.position !== undefined) {
          var cards = qsa('.ks-compare-page-card', grid);
          var card = cards[state.position];
          function sameProduct(candidate) {
            var link = candidate && candidate.querySelector('.content > a');
            return link && link.getAttribute('href') === state.url;
          }
          if (!sameProduct(card)) card = cards.filter(sameProduct)[0];
          if (!card) card = cards[Math.min(state.position, cards.length - 1)];
          if (card) target = card.querySelector(state.action) || card.querySelector('.content > a');
        }
        if (!target && !becomingEmpty) target = grid;
        if (target) target.focus({ preventScroll: true });
      }
    }
    grid.scrollLeft = state.scrollLeft;
  }

  function renderCompareCards(list, snapshot, loading) {
    var grid = document.getElementById('ksCompareGrid');
    if (!grid) return;

    var shell = document.getElementById('ksCompareShell');
    var empty = document.getElementById('ksCompareEmptyState');
    var status = document.getElementById('ksCompareCommercialStatus');
    var focus = captureComparePageFocus(grid, shell, !list.length);
    grid.setAttribute('aria-busy', loading ? 'true' : 'false');
    if (status) status.textContent = !list.length ? '' : loading ? 'Verifica prezzi e disponibilità in corso…' :
      list.every(function (item) { return snapshot && snapshot[compareCommercialKey(item.id, item.TCId)]; }) ?
        (pricesNeedLogin() ? 'Disponibilità verificata dal server.' : 'Prezzi e disponibilità verificati dal server.') : 'Dati non verificabili per alcuni prodotti. Apri la scheda prodotto per verificarli.';

    if (!list.length) {
      grid.innerHTML = '';
      if (shell) shell.classList.add('d-none');
      if (empty) empty.classList.remove('d-none');
      restoreComparePageFocus(grid, focus, true);
      return;
    }

    if (empty) empty.classList.add('d-none');
    if (shell) shell.classList.remove('d-none');

    grid.innerHTML = list.map(function (item) {
      var title = item.title || item.name || 'Prodotto';
      var meta = [item.brand, item.code ? 'Cod. ' + item.code : ''].filter(Boolean).join(' - ');
      var current = snapshot && snapshot[compareCommercialKey(item.id, item.TCId)];
      var availability = current ? current.availability.text : loading ? 'Verifica in corso…' : 'Dati non verificabili';
      var cartUrl = 'cart_add.aspx?id=' + encodeURIComponent(item.id) + '&TCid=' + encodeURIComponent(item.TCId) + '&qty=1';
      return '<div class="tf-compare-item ks-compare-page-card" data-idx="' + item.idx + '">' +
        '<a class="image" href="' + escapeHtml(item.url || '#') + '">' +
          (item.image ? '<img src="' + escapeHtml(item.image) + '" alt="' + escapeHtml(title) + '">' : '') +
        '</a>' +
        '<div class="content">' +
          '<p class="caption text-main-2 mb-1">' + escapeHtml(item.category || 'Prodotto') + '</p>' +
          '<a class="link text-secondary body-md-2 fw-semibold" href="' + escapeHtml(item.url || '#') + '">' + escapeHtml(title) + '</a>' +
          (meta ? '<p class="caption text-main-2 mt-1">' + escapeHtml(meta) + '</p>' : '') +
          (current && current.reserved ? '<p class="price-wrap fw-medium mt-2 ks-price-state--ask">' + escapeHtml(current.reservedText) + '</p>' :
            current ? '<p class="caption text-main-2 mt-2">' + escapeHtml(current.vat) + '</p>' +
            '<p class="price-wrap fw-medium">' + escapeHtml(current.price.toLocaleString('it-IT', { minimumFractionDigits: 2, maximumFractionDigits: 2 })) + '</p>' : '') +
          '<p class="caption text-main-2">' + escapeHtml(availability) + '</p>' +
          '<div class="d-flex gap-2 mt-3 flex-wrap">' +
            '<a class="tf-btn btn-line" href="' + escapeHtml(item.url || '#') + '"><span>Vedi prodotto</span></a>' +
            (current && current.reserved ? '<a class="tf-btn btn-fill" rel="nofollow" href="' + escapeHtml(loginUrlFor(item.url)) + '"><span>Accedi o registrati</span></a>' :
              current && current.availability.available ? item.choose ?
              '<a class="tf-btn btn-fill" href="' + escapeHtml(item.url || '#') + '"><span>Scegli taglia e colore</span></a>' : '<button type="submit" form="ksNativeCartForm" name="ksCartAction" class="tf-btn btn-fill js-ks-cart-link" data-ks-cart-url="' + escapeHtml(cartUrl) + '" data-ks-id="' + escapeHtml(item.id) + '" data-ks-tcid="' + escapeHtml(item.TCId) + '"><span>Aggiungi</span></button>' : '') +
          '</div>' +
        '</div>' +
        '<button type="button" class="remove link" data-ks-remove-compare="' + item.idx + '" aria-label="' + escapeHtml('Rimuovi ' + title) + '"><i class="icon icon-close"></i></button>' +
      '</div>';
    }).join('');
    restoreComparePageFocus(grid, focus, false);
  }

  function renderComparePage() {
    var shell = document.getElementById('ksCompareShell');
    if (!shell || !document.getElementById('ksCompareGrid')) return;
    var list = comparePageEntries();
    var signature = JSON.stringify(list);
    if (signature === compareCommercialSignature) return;
    compareCommercialSignature = signature;
    var version = ++compareCommercialVersion;
    if (compareCommercialCancel) compareCommercialCancel();
    compareCommercialCancel = null;
    renderCompareCards(list, null, !!list.length);
    if (!list.length) return;
    var requested = [];
    var seen = Object.create(null);
    list.forEach(function (item) {
      if (item.id === null) return;
      var key = compareCommercialKey(item.id, item.TCId);
      if (!seen[key]) { seen[key] = true; requested.push({ id: item.id, TCId: item.TCId }); }
    });
    var token = document.body.getAttribute('data-ks-async-cart-token');
    var endpoint = shell.getAttribute('data-ks-commercial-endpoint');
    if (!requested.length || !token || !endpoint || typeof window.fetch !== 'function') {
      renderCompareCards(list, null, false);
      return;
    }
    var controller = typeof window.AbortController === 'function' ? new window.AbortController() : null;
    var finished = false;
    var timer;
    function finish(snapshot) {
      if (finished) return;
      finished = true;
      window.clearTimeout(timer);
      if (version !== compareCommercialVersion) return;
      if (signature !== JSON.stringify(comparePageEntries())) { renderComparePage(); return; }
      compareCommercialCancel = null;
      renderCompareCards(list, snapshot, false);
    }
    compareCommercialCancel = function () {
      finished = true;
      window.clearTimeout(timer);
      if (controller) controller.abort();
    };
    timer = window.setTimeout(function () { finish(null); if (controller) controller.abort(); }, 10000);
    try {
      window.fetch(endpoint, { method: 'POST', credentials: 'same-origin', cache: 'no-store',
        headers: { 'Content-Type': 'application/json', 'X-Requested-With': 'XMLHttpRequest', 'X-KeepStore-CSRF': token },
        body: JSON.stringify({ products: requested }), signal: controller ? controller.signal : undefined
      }).then(function (response) {
        if (!response.ok || !(response.headers.get('Content-Type') || '').toLowerCase().includes('application/json')) throw new Error('Snapshot unavailable');
        return response.json();
      }).then(function (data) { if (!finished) finish(readCompareSnapshot(data, requested)); }).catch(function () { finish(null); });
    } catch (err) { finish(null); }
  }

  function escapeHtml(value) {
    return String(value || '').replace(/[&<>"']/g, function (ch) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[ch];
    });
  }

  function addCompareItem(item) {
    if (!item || !item.id) return;
    var list = compareList();
    var key = String(item.id) + ':' + String(item.tcid || '');
    var exists = list.some(function (x) { return String(x.key || (String(x.id) + ':' + String(x.tcid || ''))) === key; });
    if (!exists) {
      list.unshift({
        key: key,
        id: item.id,
        tcid: item.tcid,
        choose: item.choose === true,
        title: item.title,
        brand: item.brand,
        category: item.category,
        code: item.code,
        available: item.available,
        cartUrl: item.cartUrl,
        url: item.url,
        image: item.image,
        price: item.login ? '' : item.price
      });
    }
    saveCompare(list);
    renderCompareDrawer();
    renderComparePage();
  }

  function initCompareActions() {
    renderCompareDrawer();
    renderComparePage();
    window.addEventListener('storage', function (ev) {
      if (ev.key === 'ks_compare_products' || ev.key === null) { renderCompareDrawer(); renderComparePage(); }
    });
    window.addEventListener('pageshow', function (ev) {
      if (ev.persisted) { compareCommercialSignature = null; renderComparePage(); }
    });

    document.addEventListener('click', function (ev) {
      var compareLink = ev.target && ev.target.closest ? ev.target.closest('.js-ks-compare') : null;
      if (compareLink) {
        stopTemplateDemoHandlers(ev);
        var item = readActionItem(compareLink);
        addCompareItem(item);
        openCompareDrawer();
        return;
      }

      var removeBtn = ev.target && ev.target.closest ? ev.target.closest('[data-ks-remove-compare]') : null;
      if (removeBtn) {
        ev.preventDefault();
        var idx = parseInt(removeBtn.getAttribute('data-ks-remove-compare') || '-1', 10);
        var list = compareList();
        if (idx >= 0 && idx < list.length) {
          list.splice(idx, 1);
          saveCompare(list);
          renderCompareDrawer();
          renderComparePage();
        }
      }
    }, true);

    qsa('#ksCompareClearDrawer,.tf-compapre-button-clear-all').forEach(function (btn) {
      if (btn.getAttribute('data-ks-compare-clear-bound') === '1') return;
      btn.setAttribute('data-ks-compare-clear-bound', '1');
      btn.addEventListener('click', function () {
        saveCompare([]);
        renderCompareDrawer();
        renderComparePage();
      }, true);
    });
  }

  function openCompareDrawer() {
    var canvas = document.getElementById('compare');
    if (!canvas) return;

    if (window.bootstrap && bootstrap.Offcanvas) {
      try {
        bootstrap.Offcanvas.getOrCreateInstance(canvas).show();
        return;
      } catch (err) {
        // Fallback to the theme's CSS-driven drawer if Bootstrap cannot own this element.
      }
    }

    canvas.classList.add('show');
    canvas.style.visibility = 'visible';
    canvas.removeAttribute('aria-hidden');
    canvas.setAttribute('aria-modal', 'true');
    canvas.setAttribute('role', 'dialog');
    document.body.classList.add('offcanvas-open');
  }

  function debounce(fn, wait) {
    var timer = null;
    return function () {
      var args = arguments;
      clearTimeout(timer);
      timer = setTimeout(function () {
        fn.apply(null, args);
      }, wait || 120);
    };
  }

  function initLocalReviews() {
    // Le recensioni prodotto sono persistite lato KeepStore/MySQL tramite WebForms.
    // Questa funzione resta no-op per compatibilita con vecchie pagine cacheate.
  }

  domReady(function () {
    normalizeCartActionElements(document);
    observeDynamicCartActions();
    initQtyButtons();
    initRefurbBadge();
    initCardActionLinks();
    initQuickViewActions();
    initCompareActions();
    initLocalReviews();
    initSwiperGallery();
    initPhotoSwipe();

    window.addEventListener('resize', debounce(function () {
      setZoomMode();
      syncThumbsVisibility(document.getElementById('gallery-swiper-started'));
    }, 150));
  });

})();
