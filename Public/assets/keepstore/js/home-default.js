(function () {
  'use strict';

  window.KS_HOME_SERVER_RENDERED = true;

  function ready(fn) {
    if (document.readyState === 'loading') {
      document.addEventListener('DOMContentLoaded', fn, { once: true });
    } else {
      fn();
    }
  }

  function qs(sel, root) {
    return (root || document).querySelector(sel);
  }

  function qsa(sel, root) {
    return Array.prototype.slice.call((root || document).querySelectorAll(sel));
  }

  function isElement(value) {
    return !!value && value.nodeType === 1;
  }

  function hasSwiperStructure(el) {
    return isElement(el) && !!qs('.swiper-wrapper', el) && qsa('.swiper-slide', el).length > 0;
  }

  function removeEmptySwiperControls(options) {
    if (!options) return {};

    if (options.navigation) {
      if (!isElement(options.navigation.nextEl) || !isElement(options.navigation.prevEl)) {
        delete options.navigation;
      }
    }

    if (options.pagination && !isElement(options.pagination.el)) {
      delete options.pagination;
    }

    if (options.scrollbar && !isElement(options.scrollbar.el)) {
      delete options.scrollbar;
    }

    if (options.thumbs && !options.thumbs.swiper) {
      delete options.thumbs;
    }

    return options;
  }

  function isHome() {
    return !!document.body && (document.body.classList.contains('ks-page-home') || !!qs('.ks-home-hero-section'));
  }

  function initSwiper(el, options) {
    if (!hasSwiperStructure(el) || typeof window.Swiper === 'undefined') return null;
    if (el.swiper) {
      try { el.swiper.update(); } catch (ignore) {}
      return el.swiper;
    }
    try {
      return new window.Swiper(el, removeEmptySwiperControls(options || {}));
    } catch (err) {
      if (window.console && console.warn) console.warn('[KeepStore home] Swiper init error', err);
      return null;
    }
  }

  // HOME-HERO-ROTATION-1A. I banner in alto scorrono da soli ogni 6 s. Si fermano: col mouse sopra (pausa, riprende all'uscita), con il
  // focus su un link del banner, con il pulsante Pausa (stop: ne il mouse ne il cambio di scheda lo annullano), con frecce e punti e con un
  // tocco anche senza trascinamento. Con prefers-reduced-motion non partono. initHome gira a ogni resize e riusa l'istanza di Swiper:
  // i gestori si registrano una sola volta (data-ks-hero-bound), altrimenti un clic cambierebbe stato due volte.
  function initHeroSlider(el) {
    var multiple = qsa('.swiper-slide', el).length > 1;
    var reduce = multiple && !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
    var swiper = initSwiper(el, {
      slidesPerView: 1,
      loop: multiple,
      speed: reduce ? 0 : 650,
      lazyPreloadPrevNext: multiple ? 1 : 0,
      autoplay: { enabled: multiple && !reduce, delay: 6000, disableOnInteraction: true, pauseOnMouseEnter: true },
      navigation: {
        nextEl: qs('.ks-hero-next', el),
        prevEl: qs('.ks-hero-prev', el)
      },
      pagination: {
        el: qs('.ks-hero-pagination', el),
        clickable: true
      },
      a11y: { prevSlideMessage: 'Banner precedente', nextSlideMessage: 'Banner successivo', paginationBulletMessage: 'Vai al banner {{index}}' }
    });
    if (!swiper || !multiple || el.getAttribute('data-ks-hero-bound') === '1') return;
    el.setAttribute('data-ks-hero-bound', '1');
    var toggle = qs('.ks-hero-toggle', el);
    function sync() {
      if (!toggle) return;
      var running = !!swiper.autoplay.running;
      toggle.setAttribute('data-ks-hero-state', running ? 'running' : 'paused');
      toggle.setAttribute('aria-label', running ? 'Metti in pausa i banner' : 'Avvia i banner');
      var text = qs('.ks-hero-toggle-text', toggle);
      if (text) text.textContent = running ? 'Pausa' : 'Avvia';
    }
    swiper.on('autoplayStart', sync);
    swiper.on('autoplayStop', sync);
    // Un tocco (non il mouse, che ha la sua pausa) ferma lo scorrimento anche senza trascinare.
    swiper.on('touchStart', function (s, e) {
      if (e && e.pointerType !== 'mouse' && s.autoplay.running) s.autoplay.stop();
    });
    if (toggle) {
      toggle.addEventListener('click', function () {
        if (swiper.autoplay.running) {
          swiper.autoplay.stop();
        } else {
          swiper.autoplay.paused = false;
          swiper.autoplay.start();
          // Avviato col mouse sopra il banner: resta in pausa finche il mouse non esce, come al passaggio normale. Solo se Swiper ha
          // agganciato i gestori del mouse (avvio automatico attivo all'apertura): altrimenti nessuno toglierebbe la pausa.
          if (!reduce && el.matches && el.matches(':hover')) swiper.autoplay.pause();
        }
      });
    }
    el.addEventListener('focusin', function (e) {
      if (e.target !== toggle && swiper.autoplay.running && !swiper.autoplay.paused) swiper.autoplay.pause();
    });
    el.addEventListener('focusout', function (e) {
      if (el.contains(e.relatedTarget)) return;
      if (swiper.autoplay.running && swiper.autoplay.paused && (reduce || !(el.matches && el.matches(':hover')))) swiper.autoplay.resume();
    });
    sync();
  }

  function initHomeSwipers() {
    qsa('.ks-home-hero-slider').forEach(initHeroSlider);

    qsa('.tf-sw-iconbox').forEach(function (el) {
      initSwiper(el, {
        slidesPerView: 1,
        spaceBetween: 15,
        watchOverflow: true,
        pagination: { el: qs('.sw-pagination-iconbox', el), clickable: true },
        breakpoints: {
          576: { slidesPerView: 2, spaceBetween: 15 },
          992: { slidesPerView: 4, spaceBetween: 20 }
        }
      });
    });

    qsa('.ks-home-deals .tf-sw-products').forEach(function (el) {
      var section = el.closest('section');
      initSwiper(el, {
        slidesPerView: 1,
        spaceBetween: 15,
        watchOverflow: true,
        navigation: {
          nextEl: section ? qs('.nav-next-products', section) : null,
          prevEl: section ? qs('.nav-prev-products', section) : null
        },
        pagination: { el: qs('.sw-pagination-products', el), clickable: true },
        breakpoints: {
          576: { slidesPerView: 2, spaceBetween: 15 },
          992: { slidesPerView: 3, spaceBetween: 20 },
          1200: { slidesPerView: 4, spaceBetween: 30 }
        }
      });
    });

    qsa('.ks-home-best-section .tf-sw-products,.ks-home-recent-section .tf-sw-products,.ks-home-brands.swiper').forEach(function (el) {
      var section = el.closest('section') || document;
      var isBrand = el.classList.contains('ks-home-brands');
      initSwiper(el, {
        slidesPerView: isBrand ? 2 : 2,
        spaceBetween: 15,
        watchOverflow: true,
        navigation: {
          nextEl: qs('.nav-next-products', section),
          prevEl: qs('.nav-prev-products', section)
        },
        pagination: { el: qs('.sw-pagination-products,.ks-home-brands-pagination', section), clickable: true },
        breakpoints: {
          576: { slidesPerView: isBrand ? 3 : 3, spaceBetween: 15 },
          992: { slidesPerView: isBrand ? 4 : 4, spaceBetween: 20 },
          1200: { slidesPerView: isBrand ? 6 : 5, spaceBetween: 30 }
        }
      });
    });
  }

  function initDepartmentsMenu() {
    var root = qs('.ks-home-departments');
    if (!root || root.getAttribute('data-ks-home-menu-bound') === '1') return;
    root.setAttribute('data-ks-home-menu-bound', '1');

    function isDesktop() {
      return !window.matchMedia || window.matchMedia('(min-width: 1200px)').matches;
    }

    function closeItem(item) {
      if (!item) return;
      item.classList.remove('is-open', 'is-hover');
      item.setAttribute('data-ks-open', '0');
      var btn = qs('[data-ks-toggle="1"]', item);
      var sub = qs('[data-ks-submenu="1"]', item);
      if (btn) btn.setAttribute('aria-expanded', 'false');
      if (sub) {
        sub.setAttribute('aria-hidden', 'true');
        sub.setAttribute('data-ks-inline-state', 'closed');
      }
    }

    function openItem(item) {
      if (!item) return;
      qsa('[data-ks-menu-item="1"]', root).forEach(function (other) {
        if (other !== item) closeItem(other);
      });
      item.classList.add('is-open', 'is-hover');
      item.setAttribute('data-ks-open', '1');
      var btn = qs('[data-ks-toggle="1"]', item);
      var sub = qs('[data-ks-submenu="1"]', item);
      if (btn) btn.setAttribute('aria-expanded', 'true');
      if (sub) {
        sub.hidden = false;
        sub.setAttribute('aria-hidden', 'false');
        sub.setAttribute('data-ks-inline-state', 'open');
      }
    }

    qsa('[data-ks-menu-item="1"]', root).forEach(function (item) {
      item.addEventListener('mouseenter', function () {
        if (isDesktop()) openItem(item);
      });
      item.addEventListener('mouseleave', function () {
        if (isDesktop()) closeItem(item);
      });
      var btn = qs('[data-ks-toggle="1"]', item);
      if (btn) {
        btn.addEventListener('click', function (ev) {
          ev.preventDefault();
          if (item.classList.contains('is-open')) closeItem(item);
          else openItem(item);
        });
      }
    });

    document.addEventListener('click', function (ev) {
      if (!root.contains(ev.target)) {
        qsa('[data-ks-menu-item="1"]', root).forEach(closeItem);
      }
    });
  }

  // Page-scoped module; the surrounding HOME controllers remain independent.
  function initShoppingGuide() {
    var root = document.getElementById('KsLocalAiSearch130');
    try {
      if (window.KeepStoreShoppingGuide && typeof window.KeepStoreShoppingGuide.init === 'function') {
        window.KeepStoreShoppingGuide.init(root);
      }
    } catch (err) {
      if (window.console && console.warn) console.warn('[KeepStore home] guide init error', err);
    }
    // KS-A04-GUIDE-CLS-1A: finche la guida non e collegata (data-ks-guide-bound) il CSS di Default.aspx tiene lo spazio del modulo e nasconde la riserva per non spostare
    // la pagina; se non si e collegata (script assente, init fallita) questo segnale riporta la riserva visibile e toglie il modulo.
    if (root) {
      if (root.hasAttribute('data-ks-guide-bound')) root.removeAttribute('data-ks-guide-failed');
      else root.setAttribute('data-ks-guide-failed', '1');
    }
  }

  function initHome() {
    if (!isHome()) return;
    if (document.body) {
      document.body.classList.add('ks-home-main');
    }
    try {
      initHomeSwipers();
      initDepartmentsMenu();
    } finally {
      initShoppingGuide();
    }
    try {
      if (window.KeepStoreRecentlyViewed && typeof window.KeepStoreRecentlyViewed.render === 'function') {
        window.KeepStoreRecentlyViewed.render('HomeRecentlyViewedSection');
      }
    } catch (ignore) {}
  }

  ready(initHome);
  window.addEventListener('resize', function () {
    window.clearTimeout(window.__ksHomeResizeTimer);
    window.__ksHomeResizeTimer = window.setTimeout(initHome, 180);
  });
})();

// PHOTO-HOME-HOVER-SHARP-1A. Nelle schede della HOME la seconda immagine parte dalla miniatura; al PRIMO passaggio del mouse (o della
// penna) si precarica la foto piena indicata dal server in data-ks-hover-full e, solo se arriva, la si mostra aggiornando insieme src e
// data-src (cosi il caricamento differito non rimette la miniatura). Con il tocco non si carica nulla. Registrazione unica.
(function () {
  'use strict';

  if (window.__ksHomeHoverFullBound) return;
  window.__ksHomeHoverFullBound = true;

  function isLocalUrl(value) {
    return typeof value === 'string' && value.charAt(0) === '/' && value.charAt(1) !== '/';
  }

  document.addEventListener('pointerover', function (e) {
    if (e.pointerType !== 'mouse' && e.pointerType !== 'pen') return;
    var wrap = e.target && e.target.closest ? e.target.closest('.ks-grid-card .card-product-wrapper') : null;
    if (!wrap) return;
    var img = wrap.querySelector('img.img-hover[data-ks-hover-full]');
    if (!img || img.getAttribute('data-ks-hover-state')) return;
    var full = img.getAttribute('data-ks-hover-full');
    if (!isLocalUrl(full)) {
      img.setAttribute('data-ks-hover-state', 'blocked');
      return;
    }
    img.setAttribute('data-ks-hover-state', 'pending');
    var loader = new Image();
    img.__ksHoverLoader = loader;
    loader.onload = function () {
      img.setAttribute('data-src', full);
      img.src = full;
      img.setAttribute('data-ks-hover-state', 'done');
      img.__ksHoverLoader = null;
    };
    loader.onerror = function () {
      img.setAttribute('data-ks-hover-state', 'failed');
      img.__ksHoverLoader = null;
    };
    loader.src = full;
  }, true);
})();
