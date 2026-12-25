// CATALOG-FILTERS-LIVE-1A. Filtri del catalogo senza ricarica.
// Ogni filtro del catalogo e gia un indirizzo GET scritto dal server (link dei facet, chip, paginatore) oppure un postback
// che il server trasforma in un GET con lo stato nella query (ordinamento, taglia, colore, "Solo disponibili", prezzo).
// Qui il browser chiede quello stesso GET e sostituisce soltanto la sezione del catalogo, senza calcolare nulla:
// prezzi, promozioni, disponibilita e conteggi restano del server. Insieme alla sezione si copiano dalla stessa risposta
// i campi di ASP.NET del form, l'id di richiesta del carrello e il ReturnUrl del carrello nativo, cosi i postback successivi
// (Aggiungi selezionati, carrello della vista rapida) lavorano sulla griglia che il cliente vede.
// Qualunque risposta inattesa porta alla navigazione normale; senza JavaScript la pagina funziona come prima.
(function () {
  'use strict';

  var section0 = document.getElementById('ksCatalogPage');
  var form0 = document.getElementById('form1');
  if (!section0 || !form0 || !window.fetch || !window.DOMParser || !window.URL || !window.history || !history.pushState) return;
  if (window.KeepStoreCatalogLive) return;

  var catalogPath = location.pathname.toLowerCase();
  var api = window.KeepStoreCatalogLive = { busy: false, updates: 0, navigate: navigate, load: load, show: show };
  var generation = 0;
  var controller = null;
  var TIMEOUT_MS = 15000;
  var postbackControls = ['$Drop_Ordinamento', '$Drop_Filtra_Taglia', '$Drop_Filtra_Colore', '$CheckBox_Disponibile'];
  var postbackParams = { '$Drop_Ordinamento': 'ordinamento', '$Drop_Filtra_Taglia': 'taglia', '$Drop_Filtra_Colore': 'colore', '$CheckBox_Disponibile': 'disponibile' };

  var announcer = document.createElement('div');
  announcer.id = 'ksCatalogLiveStatus';
  announcer.className = 'visually-hidden';
  announcer.setAttribute('role', 'status');
  announcer.setAttribute('aria-live', 'polite');
  announcer.setAttribute('aria-atomic', 'true');
  document.body.appendChild(announcer);

  var style = document.createElement('style');
  style.textContent = '#ksCatalogPage.ks-live-busy article.card-product,#ksCatalogPage.ks-live-busy .ks-catalog-pager-wrap{opacity:.5;transition:opacity .15s}' +
    '@media (prefers-reduced-motion: reduce){#ksCatalogPage.ks-live-busy article.card-product{transition:none}}';
  document.head.appendChild(style);

  try { history.replaceState(stateFor(window.scrollY), '', location.href); } catch (e) { }

  function stateFor(y) {
    var s = {};
    var old = history.state;
    if (old && typeof old === 'object') for (var k in old) if (Object.prototype.hasOwnProperty.call(old, k)) s[k] = old[k];
    s.ksCatalogLive = 1;
    s.ksY = Math.round(y || 0);
    return s;
  }

  function isCatalogUrl(url) {
    return url.origin === location.origin && url.pathname.toLowerCase() === catalogPath && !url.searchParams.has('ksrk');
  }

  function fields(form) {
    return Array.prototype.filter.call(form.querySelectorAll('input[type=hidden][name^="__"]'), function (input) {
      return !input.closest('#ksCatalogPage');
    });
  }

  function fieldValue(form, name) {
    var list = fields(form);
    for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i].value;
    return null;
  }

  // La risposta e usabile solo se e la stessa pagina con lo stesso albero di controlli.
  function usable(doc) {
    var form = doc.getElementById('form1');
    if (!form || doc.querySelectorAll('#ksCatalogPage').length !== 1) return false;
    if (fieldValue(form, '__VIEWSTATE') === null) return false;
    if (fieldValue(form, '__VIEWSTATEGENERATOR') !== fieldValue(form0, '__VIEWSTATEGENERATOR')) return false;
    if (!!document.getElementById('ksNativeCartForm') !== !!doc.getElementById('ksNativeCartForm')) return false;
    if (!!document.getElementById('MainContent_hfCartMutationRequestId') !== !!doc.getElementById('MainContent_hfCartMutationRequestId')) return false;
    return true;
  }

  // GET della pagina del server; risolve con { doc, url } oppure rifiuta (errore, tempo scaduto, pagina diversa).
  function load(href, signal) {
    var url = new URL(href, location.href);
    url.hash = '';
    var local = window.AbortController ? new AbortController() : null;
    var timer = local ? window.setTimeout(function () { local.abort(); }, TIMEOUT_MS) : 0;
    if (signal && local) {
      if (signal.aborted) local.abort();
      else signal.addEventListener('abort', function () { local.abort(); });
    }
    return fetch(url.href, { credentials: 'same-origin', cache: 'no-store', signal: local ? local.signal : undefined })
      .then(function (response) {
        if (response.status === 503) {
          var busy = new Error('ks-live-busy');
          busy.ksRetryMs = Math.min(10, Math.max(1, parseInt(response.headers.get('Retry-After'), 10) || 5)) * 1000;
          throw busy;
        }
        var finalUrl = new URL(response.url || url.href, location.href);
        if (response.status !== 200 || !isCatalogUrl(finalUrl)) throw new Error('ks-live-response');
        return response.text().then(function (text) {
          var doc = new DOMParser().parseFromString(text, 'text/html');
          if (!usable(doc)) throw new Error('ks-live-page');
          finalUrl.hash = '';
          return { doc: doc, url: finalUrl.href };
        });
      })
      .then(function (result) { window.clearTimeout(timer); return result; },
        function (error) { window.clearTimeout(timer); throw error; });
  }

  // Catalogo occupato (503): aspetta quanto chiede il server e riprova una volta; poi vale il ripiego di chi chiama.
  function loadPatient(href, signal) {
    return load(href, signal).then(null, function (error) {
      if (!error || !error.ksRetryMs || (signal && signal.aborted)) throw error;
      announcer.textContent = 'Catalogo molto richiesto, riprovo tra pochi secondi.';
      return new Promise(function (resolve) { window.setTimeout(resolve, error.ksRetryMs); }).then(function () {
        if (signal && signal.aborted) throw error;
        return load(href, signal);
      });
    });
  }

  function setBusy(on) {
    api.busy = on;
    var section = document.getElementById('ksCatalogPage');
    if (!section) return;
    section.classList.toggle('ks-live-busy', on);
    if (on) section.setAttribute('aria-busy', 'true'); else section.removeAttribute('aria-busy');
  }

  function navigate(href, push) {
    var url = new URL(href, location.href);
    url.hash = '';
    if (!isCatalogUrl(url)) { location.assign(href); return; }
    var gen = ++generation;
    if (controller) controller.abort();
    controller = window.AbortController ? new AbortController() : null;
    setBusy(true);
    loadPatient(url.href, controller ? controller.signal : null).then(function (result) {
      if (gen !== generation) return;
      show(result, push !== false);
      setBusy(false);
    }, function () {
      if (gen !== generation) return;
      location.assign(url.href);
    });
  }

  function copyFormFields(doc) {
    var form = doc.getElementById('form1');
    form0.setAttribute('action', form.getAttribute('action') || '');
    var current = fields(form0), next = fields(form), seen = {};
    var host = current.length ? current[0].parentNode : form0;
    next.forEach(function (input) {
      seen[input.name] = true;
      var mine = null;
      for (var i = 0; i < current.length; i++) if (current[i].name === input.name) { mine = current[i]; break; }
      if (!mine) {
        mine = document.createElement('input');
        mine.type = 'hidden';
        mine.name = input.name;
        if (input.id) mine.id = input.id;
        host.appendChild(mine);
      }
      mine.value = input.value;
    });
    current.forEach(function (input) { if (!seen[input.name]) input.parentNode.removeChild(input); });
    var hf = document.getElementById('MainContent_hfCartMutationRequestId');
    var nextHf = doc.getElementById('MainContent_hfCartMutationRequestId');
    if (hf && nextHf) hf.value = nextHf.value;
  }

  function copyNativeCartForm(doc) {
    var mine = document.getElementById('ksNativeCartForm');
    var next = doc.getElementById('ksNativeCartForm');
    if (mine && next) mine.innerHTML = next.innerHTML;
  }

  function replaceById(doc, id) {
    var mine = document.getElementById(id);
    var next = doc.getElementById(id);
    if (mine && next) mine.parentNode.replaceChild(document.importNode(next, true), mine);
  }

  function replaceFirst(doc, selector) {
    var mine = document.querySelector(selector);
    var next = doc.querySelector(selector);
    if (mine && next) mine.parentNode.replaceChild(document.importNode(next, true), mine);
  }

  // Stato a vista del pannello che il server non conosce: sezioni aperte, "Mostra tutte", testo cercato nell'elenco.
  function summaryKey(details) {
    var s = details.querySelector('summary');
    return s ? String(s.textContent || '').replace(/\s+/g, ' ').trim() : '';
  }
  function saveViewState(section) {
    var state = { details: {}, more: {}, search: {} };
    section.querySelectorAll('#ksCatalogFiltersPanel details').forEach(function (d) { var k = summaryKey(d); if (k) state.details[k] = d.open; });
    section.querySelectorAll('#ksCatalogFiltersPanel .ks-facet-more').forEach(function (b) {
      var d = b.closest('details'), k = d ? summaryKey(d) : '';
      if (k && b.getAttribute('aria-expanded') === 'true') state.more[k] = true;
    });
    section.querySelectorAll('#ksCatalogFiltersPanel input.ks-facet-search').forEach(function (i) {
      var d = i.closest('details'), k = d ? summaryKey(d) : '';
      if (k && i.value) state.search[k] = i.value;
    });
    return state;
  }
  function restoreViewState(section, state) {
    section.querySelectorAll('#ksCatalogFiltersPanel details').forEach(function (d) {
      var k = summaryKey(d);
      if (Object.prototype.hasOwnProperty.call(state.details, k)) d.open = state.details[k];
      var more = d.querySelector('.ks-facet-more');
      if (more && state.more[k] && more.getAttribute('aria-expanded') !== 'true') more.click();
      var search = d.querySelector('input.ks-facet-search');
      if (search && state.search[k]) { search.value = state.search[k]; search.dispatchEvent(new Event('input', { bubbles: true })); }
    });
  }

  function describeFocus(section) {
    var el = document.activeElement;
    if (!el || !section.contains(el)) return null;
    if (el.id) return { id: el.id };
    if (el.tagName === 'A' && el.getAttribute('data-ks-batch-key')) return { key: el.getAttribute('data-ks-batch-key'), value: el.getAttribute('data-ks-batch-value') };
    return { fallback: true };
  }
  function restoreFocus(section, info) {
    if (!info) return;
    var el = null;
    if (info.id) el = document.getElementById(info.id);
    else if (info.key) el = section.querySelector('a[data-ks-batch-key="' + info.key + '"][data-ks-batch-value="' + String(info.value || '').replace(/"/g, '') + '"]');
    if (!el || !section.contains(el) || !el.getClientRects().length) el = document.getElementById('ksCatalogResults');
    if (!el) return;
    if (!el.hasAttribute('tabindex') && !/^(A|BUTTON|INPUT|SELECT|TEXTAREA)$/.test(el.tagName)) el.setAttribute('tabindex', '-1');
    try { el.focus({ preventScroll: true }); } catch (e) { el.focus(); }
  }

  function reinitialize() {
    try { if (window.KeepStoreCatalogUi && window.KeepStoreCatalogUi.init) window.KeepStoreCatalogUi.init(); } catch (e) { }
    try { if (window.KeepStoreCatalogProductFlow && window.KeepStoreCatalogProductFlow.init) window.KeepStoreCatalogProductFlow.init(); } catch (e) { }
    try { if (window.KeepStoreCartBadges && window.KeepStoreCartBadges.refresh) window.KeepStoreCartBadges.refresh(); } catch (e) { }
  }

  function announce(section) {
    var summary = section.querySelector('.ks-catalog-result-summary');
    var text = summary ? String(summary.textContent || '').replace(/\s+/g, ' ').trim() : '';
    announcer.textContent = '';
    window.setTimeout(function () { announcer.textContent = text ? 'Risultati aggiornati: ' + text : 'Risultati aggiornati'; }, 50);
  }

  // Mostra una risposta gia ricevuta (anche l'anteprima del pannello del telefono).
  function show(result, push) {
    var doc = result.doc;
    var oldSection = document.getElementById('ksCatalogPage');
    if (!oldSection || !usable(doc)) { location.assign(result.url); return; }
    var y = window.scrollY;
    var view = saveViewState(oldSection);
    var focusInfo = describeFocus(oldSection);
    if (window.__ksCatalogFilterDialog && window.__ksCatalogFilterDialog.close) { try { window.__ksCatalogFilterDialog.close(false); } catch (e) { } }

    var newSection = document.importNode(doc.getElementById('ksCatalogPage'), true);
    // "Visti di recente" non dipende dai filtri: resta il nodo gia avviato (carosello compreso).
    var oldRecent = oldSection.querySelector('#ksRecentlyViewedBlock');
    var newRecent = newSection.querySelector('#ksRecentlyViewedBlock');
    if (oldRecent && newRecent) newRecent.parentNode.replaceChild(oldRecent, newRecent);
    oldSection.parentNode.replaceChild(newSection, oldSection);

    copyFormFields(doc);
    copyNativeCartForm(doc);
    replaceById(doc, 'MainContent_ksPageTitle');
    replaceFirst(doc, '.ks-breadcrumb');
    if (doc.title) document.title = doc.title;

    if (push) {
      try { history.replaceState(stateFor(y), '', location.href); } catch (e) { }
      history.pushState(stateFor(y), '', result.url);
    } else {
      try { history.replaceState(stateFor(y), '', result.url); } catch (e) { }
    }

    reinitialize();
    restoreViewState(newSection, view);
    var max = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
    window.scrollTo(0, Math.min(y, max));
    restoreFocus(newSection, focusInfo);
    announce(newSection);
    api.updates++;
    try { document.dispatchEvent(new CustomEvent('ks:catalog-updated', { detail: { url: result.url } })); } catch (e) { }
  }

  function inSection(node) {
    var section = document.getElementById('ksCatalogPage');
    return !!(section && node && section.contains(node));
  }

  // Pannello del telefono aperto: le scelte sono del lotto di catalog-ui.js ("Mostra N risultati"), non si naviga a ogni tocco.
  function inOpenPanel(node) {
    var panel = document.getElementById('ksCatalogFiltersPanel');
    return !!(panel && node && panel.contains(node) && document.body.classList.contains('ks-catalog-filters-open'));
  }

  function controlKey(el) {
    var name = el && el.name ? String(el.name) : '';
    for (var i = 0; i < postbackControls.length; i++) {
      var suffix = postbackControls[i];
      if (name.length >= suffix.length && name.substring(name.length - suffix.length) === suffix) return suffix;
    }
    return '';
  }

  // Stessa regola di changeUrlGetParam lato server: imposta o toglie il parametro, poi toglie page, pg, p e rimuovi.
  function urlWith(param, value) {
    var url = new URL(location.href);
    url.hash = '';
    if (value) url.searchParams.set(param, value); else url.searchParams.delete(param);
    ['page', 'pg', 'p', 'rimuovi'].forEach(function (k) { url.searchParams.delete(k); });
    return url.href;
  }

  // Stessa regola di NormalizeCatalogPriceBound e TryNormalizeCatalogPriceRange; null = non valido (decide il server).
  function priceBound(raw) {
    raw = String(raw || '').trim();
    if (!raw) return '';
    if (raw.length > 64 || !/^[0-9]+(?:[.,][0-9]+)?$/.test(raw)) return null;
    var value = Number(raw.replace(',', '.'));
    if (!(value > 0) || !isFinite(value)) return null;
    return String(value);
  }
  function priceRangeUrl() {
    var min = document.getElementById('txtCatalogPriceMin');
    var max = document.getElementById('txtCatalogPriceMax');
    if (!min || !max) return null;
    var a = priceBound(min.value), b = priceBound(max.value);
    if (a === null || b === null) return null;
    if (a && b && Number(a) > Number(b)) return null;
    var url = new URL(location.href);
    url.hash = '';
    url.searchParams.delete('pmin'); url.searchParams.delete('pmax');
    if (a) url.searchParams.set('pmin', a);
    if (b) url.searchParams.set('pmax', b);
    ['pg', 'page', 'p', 'rimuovi'].forEach(function (k) { url.searchParams.delete(k); });
    return url.href;
  }
  api.priceBound = priceBound;

  function plainClick(ev) {
    return ev.button === 0 && !ev.metaKey && !ev.ctrlKey && !ev.shiftKey && !ev.altKey;
  }

  // Cattura: precede l'onclick in linea di AutoPostBack; i controlli del lotto del telefono li ferma prima catalog-ui.js.
  document.addEventListener('click', function (ev) {
    if (ev.defaultPrevented || !plainClick(ev)) return;
    var target = ev.target;
    if (!target || !target.closest || !inSection(target) || inOpenPanel(target)) return;

    // "Solo disponibili": il postback e nell'onclick in linea; qui la casella e gia cambiata.
    var box = target.closest('input[type=checkbox]');
    if (box && controlKey(box) === '$CheckBox_Disponibile') {
      ev.stopImmediatePropagation();
      navigate(urlWith('disponibile', box.checked ? '1' : ''), true);
      return;
    }

    var priceButton = target.closest('.ks-catalog-price-apply');
    if (priceButton) {
      var priceUrl = priceRangeUrl();
      if (priceUrl === null) return; // valore non valido: postback normale con il messaggio del server
      ev.preventDefault();
      ev.stopImmediatePropagation();
      navigate(priceUrl, true);
      return;
    }

    var link = target.closest('a[href]');
    if (!link || (link.target && link.target !== '_self') || link.hasAttribute('download')) return;
    var raw = link.getAttribute('href') || '';
    if (!raw || raw.charAt(0) === '#' || /^javascript:/i.test(raw)) return;
    var url;
    try { url = new URL(link.href, location.href); } catch (e) { return; }
    if (!isCatalogUrl(url)) return;
    var here = new URL(location.href);
    if (url.search === here.search && url.hash) return;
    ev.preventDefault();
    navigate(url.href, true);
  }, true);

  // Ordinamento, taglia, colore: il postback e nell'onchange in linea; la cattura lo precede e lo ferma.
  document.addEventListener('change', function (ev) {
    var el = ev.target;
    if (!el || el.tagName !== 'SELECT' || !inSection(el) || inOpenPanel(el)) return;
    var key = controlKey(el);
    if (!key || key === '$CheckBox_Disponibile') return;
    ev.stopImmediatePropagation();
    var value = el.value ? el.selectedIndex + '|' + el.value : '';
    navigate(urlWith(postbackParams[key], value), true);
  }, true);

  window.addEventListener('popstate', function (ev) {
    if (!ev.state || !ev.state.ksCatalogLive) return;
    var y = ev.state.ksY || 0;
    var gen = ++generation;
    if (controller) controller.abort();
    controller = window.AbortController ? new AbortController() : null;
    setBusy(true);
    loadPatient(location.href, controller ? controller.signal : null).then(function (result) {
      if (gen !== generation) return;
      show(result, false);
      window.scrollTo(0, Math.min(y, Math.max(0, document.documentElement.scrollHeight - window.innerHeight)));
      setBusy(false);
    }, function () {
      if (gen !== generation) return;
      location.reload();
    });
  });
})();
