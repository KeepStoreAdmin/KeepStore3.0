(function () {
  function onReady(fn) {
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', fn);
    else fn();
  }

  function isCatalogPage() {
    return /articoli\.aspx$/i.test(location.pathname || '');
  }

  // ----------------------------------------------------------
  // Query helpers (no URLSearchParams dependency)
  // ----------------------------------------------------------
  function parseQuery() {
    var out = {};
    var q = (location.search || '').replace(/^\?/, '');
    if (!q) return out;
    var parts = q.split('&');
    for (var i = 0; i < parts.length; i++) {
      var kv = parts[i].split('=');
      var k = decodeURIComponent((kv[0] || '').replace(/\+/g, ' ')).trim();
      if (!k) continue;
      var v = decodeURIComponent((kv[1] || '').replace(/\+/g, ' '));
      out[k] = v;
    }
    return out;
  }

  function buildQuery(obj) {
    var parts = [];
    for (var k in obj) {
      if (!Object.prototype.hasOwnProperty.call(obj, k)) continue;
      if (obj[k] === null || typeof obj[k] === 'undefined' || obj[k] === '') continue;
      parts.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(obj[k])));
    }
    return parts.join('&');
  }

  function buildResetUrl() {
    // Manteniamo solo i parametri "categoria" osservati sui menu:
    // es: ?ct=35&st=2&tp=249
    var q = parseQuery();
    var keep = {};
    var keys = ['ct', 'st', 'tp'];
    for (var i = 0; i < keys.length; i++) {
      var key = keys[i];
      if (q[key]) keep[key] = q[key];
    }
    var qs = buildQuery(keep);
    return (location.pathname || 'articoli.aspx') + (qs ? ('?' + qs) : '');
  }

  function ensureCss(href) {
    try {
      var links = document.querySelectorAll('link[rel="stylesheet"]');
      for (var i = 0; i < links.length; i++) {
        var h = links[i].getAttribute('href') || '';
        if (h.toLowerCase().indexOf(href.toLowerCase()) !== -1) return;
      }
      var link = document.createElement('link');
      link.rel = 'stylesheet';
      link.href = href;
      document.head.appendChild(link);
    } catch (e) { }
  }

  function addClassIf(el, cls) {
    if (!el || !el.classList) return;
    el.classList.add(cls);
  }

  function removeInlineStyle(el) {
    if (!el) return;
    try {
      if (el.hasAttribute('style')) el.removeAttribute('style');
    } catch (e) { }
  }

  function makeTitle(text) {
    var h = document.createElement('div');
    h.className = 'ks-filter-title';
    h.textContent = text;
    return h;
  }

  function wrapFilterBox(el, title) {
    if (!el || el.dataset.ksWrapped === '1') return;
    el.dataset.ksWrapped = '1';

    addClassIf(el, 'ks-filter-box');
    removeInlineStyle(el);

    if (title) {
      el.insertBefore(makeTitle(title), el.firstChild);
    }

    // normalize common input UI
    var selects = el.querySelectorAll('select');
    for (var s = 0; s < selects.length; s++) addClassIf(selects[s], 'form-select');

    var cbs = el.querySelectorAll('input[type=checkbox]');
    for (var i = 0; i < cbs.length; i++) addClassIf(cbs[i], 'form-check-input');

    // if lots of children -> add scroll wrapper (best-effort)
    var elementChildren = [];
    for (var k = 0; k < el.childNodes.length; k++) {
      var n = el.childNodes[k];
      if (n.nodeType === 1 && n.classList && n.classList.contains('ks-filter-title')) continue;
      elementChildren.push(n);
    }
    if (elementChildren.length > 10 && !el.querySelector('.ks-filter-scroll')) {
      var scroll = document.createElement('div');
      scroll.className = 'ks-filter-scroll';
      for (var j = 0; j < elementChildren.length; j++) scroll.appendChild(elementChildren[j]);
      el.appendChild(scroll);
    }
  }

  // ==========================================================
  // Active filters (chips)
  // ==========================================================
  function ensureActiveFiltersHost() {
    var host = document.getElementById('ksActiveFilters');
    if (host) return host;

    host = document.createElement('div');
    host.id = 'ksActiveFilters';
    host.className = 'ks-active-filters';

    // Insert after toolbar when possible; otherwise before the products grid.
    var toolbar = document.querySelector('.ks-catalog-toolbar');
    if (toolbar && toolbar.parentNode) {
      toolbar.insertAdjacentElement('afterend', host);
      return host;
    }

    var grid = document.getElementById('ksProductsGrid') || document.getElementById('GridView1');
    if (grid && grid.parentNode) {
      grid.parentNode.insertBefore(host, grid);
      return host;
    }

    var main = document.querySelector('main') || document.body;
    if (main.firstChild) main.insertBefore(host, main.firstChild);
    else main.appendChild(host);
    return host;
  }

  function getLabelForInput(input) {
    if (!input) return '';

    // Try explicit label[for]
    var id = input.getAttribute('id');
    if (id) {
      var lbl = document.querySelector('label[for="' + id.replace(/"/g, '') + '"]');
      if (lbl && lbl.textContent) return lbl.textContent.trim();
    }

    // Try parent label
    var p = input.parentElement;
    if (p && p.tagName && p.tagName.toLowerCase() === 'label') {
      return (p.textContent || '').trim();
    }

    // Try closest label
    if (input.closest) {
      var cl = input.closest('label');
      if (cl && cl.textContent) return cl.textContent.trim();
    }

    // Fallback: sibling text
    if (input.nextSibling && input.nextSibling.nodeType === 3) {
      var t = (input.nextSibling.nodeValue || '').trim();
      if (t) return t;
    }
    return '';
  }

  function addChip(host, text, removeFn) {
    if (!text) return;

    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'ks-chip';
    btn.setAttribute('aria-label', 'Rimuovi filtro: ' + text);
    btn.innerHTML = '<span class="ks-chip-label"></span><span class="ks-chip-x" aria-hidden="true">×</span>';
    btn.querySelector('.ks-chip-label').textContent = text;

    btn.addEventListener('click', function (ev) {
      ev.preventDefault();
      ev.stopPropagation();
      try { if (typeof removeFn === 'function') removeFn(); } catch (e) { }
    });

    host.appendChild(btn);
  }

  function normalizeSelectValue(sel) {
    if (!sel) return '';
    var v = sel.value;
    if (v === null || typeof v === 'undefined') return '';
    v = String(v);
    if (v === '' || v === '0' || v === '-1') return '';
    // Some legacy selects use "" for default
    if (sel.selectedIndex <= 0) return '';
    return v;
  }

  function setSelectToDefault(sel) {
    if (!sel) return;
    try {
      sel.selectedIndex = 0;
      if (typeof sel.onchange === 'function') sel.onchange();
      else triggerChange(sel);
    } catch (e) {
      try { sel.selectedIndex = 0; } catch (e2) { }
    }
  }

  function triggerChange(el) {
    if (!el) return;
    try {
      if (document.createEvent) {
        var evt = document.createEvent('HTMLEvents');
        evt.initEvent('change', true, false);
        el.dispatchEvent(evt);
        return;
      }
    } catch (e) { }

    try {
      if (el.fireEvent) {
        el.fireEvent('onchange');
      }
    } catch (e2) { }
  }

  function renderActiveFilters() {
    if (!isCatalogPage()) return;
    if (document.getElementById('ksCatalogPage')) return;
    var host = ensureActiveFiltersHost();
    if (!host) return;

    // Reset content
    host.innerHTML = '';

    // Left group: chips
    var chipsWrap = document.createElement('div');
    chipsWrap.className = 'ks-active-filters-chips';
    host.appendChild(chipsWrap);

    // Right group: actions
    var actions = document.createElement('div');
    actions.className = 'ks-active-filters-actions';
    host.appendChild(actions);

    // Build chips from known controls
    var cbDisp = document.querySelector('#CheckBox_Disponibile, input[type=checkbox][id*="CheckBox_Disponibile"]');
    if (cbDisp && cbDisp.checked) {
      addChip(chipsWrap, 'Disponibili', function () { try { cbDisp.click(); } catch (e) { } });
    }

    var selTaglia = document.querySelector('#Drop_Filtra_Taglia, select[id*="Drop_Filtra_Taglia"]');
    if (selTaglia && normalizeSelectValue(selTaglia)) {
      var txtT = (selTaglia.options[selTaglia.selectedIndex] && selTaglia.options[selTaglia.selectedIndex].text) ? selTaglia.options[selTaglia.selectedIndex].text.trim() : 'Selezionato';
      addChip(chipsWrap, 'Taglia: ' + txtT, function () { setSelectToDefault(selTaglia); });
    }

    var selColore = document.querySelector('#Drop_Filtra_Colore, select[id*="Drop_Filtra_Colore"]');
    if (selColore && normalizeSelectValue(selColore)) {
      var txtC = (selColore.options[selColore.selectedIndex] && selColore.options[selColore.selectedIndex].text) ? selColore.options[selColore.selectedIndex].text.trim() : 'Selezionato';
      addChip(chipsWrap, 'Colore: ' + txtC, function () { setSelectToDefault(selColore); });
    }

    // Advanced filters: checked checkboxes within filter boxes
    var boxes = ['filtersMr', 'filtersTp', 'filtersGr', 'filtersSg', 'filtritagliaecolore'];
    for (var b = 0; b < boxes.length; b++) {
      var box = document.getElementById(boxes[b]);
      if (!box) continue;

      var titleEl = box.querySelector('.ks-filter-title');
      var title = titleEl ? (titleEl.textContent || '').trim() : '';

      var checks = box.querySelectorAll('input[type=checkbox]:checked');
      for (var c = 0; c < checks.length; c++) {
        var chk = checks[c];
        // Skip the main "solo disponibili" (it's outside these blocks usually, but just in case)
        if (chk.id && chk.id.indexOf('CheckBox_Disponibile') !== -1) continue;

        var lbl = getLabelForInput(chk);
        if (!lbl) continue;
        // Remove common noise from label text
        lbl = lbl.replace(/\s{2,}/g, ' ').trim();
        var chipText = title ? (title + ': ' + lbl) : lbl;

        addChip(chipsWrap, chipText, (function (x) {
          return function () { try { x.click(); } catch (e) { } };
        })(chk));
      }
    }

    // If no chips, hide the host entirely (but keep in DOM for updates)
    var hasAny = chipsWrap.children && chipsWrap.children.length > 0;
    host.style.display = hasAny ? '' : 'none';

    // Actions: Reset filters
    var reset = document.createElement('a');
    reset.className = 'ks-filter-reset';
    reset.href = buildResetUrl();
    reset.textContent = 'Reset filtri';
    actions.appendChild(reset);

    // Optional: show results label if present
    var lblRes = document.getElementById('lblRisultati');
    if (lblRes && lblRes.textContent) {
      var small = document.createElement('div');
      small.className = 'ks-active-filters-meta';
      small.textContent = lblRes.textContent.trim();
      actions.appendChild(small);
    }
  }

  function normalizePager() {
    var candidates = document.querySelectorAll('.pagination-ys, .Pager, .pager, .pagination, .nav');
    for (var i = 0; i < candidates.length; i++) addClassIf(candidates[i], 'ks-pager');
  }

  function normalizeToolbar() {
    var ord = document.querySelector('select[id*="Drop_Ordinamento"], #Drop_Ordinamento');
    if (ord) addClassIf(ord, 'form-select');

    var righe = document.querySelector('select[id*="Drop_Righe"], #Drop_Righe');
    if (righe) addClassIf(righe, 'form-select');

    var taglia = document.querySelector('select[id*="Drop_Filtra_Taglia"], #Drop_Filtra_Taglia');
    if (taglia) addClassIf(taglia, 'form-select');

    var colore = document.querySelector('select[id*="Drop_Filtra_Colore"], #Drop_Filtra_Colore');
    if (colore) addClassIf(colore, 'form-select');

    // try to tag the closest container as toolbar (best effort)
    var toolbar = null;
    if (ord) toolbar = ord.closest('.ks-catalog-toolbar') || ord.parentElement;
    if (toolbar) addClassIf(toolbar, 'ks-catalog-toolbar');
  }

  // ==========================================================
  // Sotto 1200 px la barra sopra i prodotti tiene solo Filtri, Ordina e il numero dei risultati:
  // viste, "Mostra" e Guida passano nella sezione "Visualizzazione" del pannello. Stessi nodi (nessuna copia:
  // la select WebForms conserva nome, ViewState e postback), rimessi al loro posto sopra 1200.
  // ==========================================================
  function setupCatalogDisplayOptions() {
    var bar = document.getElementById('ksCatalogResults');
    var slot = document.querySelector('#ksCatalogFiltersPanel [data-ks-display-slot]');
    if (!bar || !slot) return;
    var previous = window.__ksCatalogDisplayOptions;
    if (previous && previous.slot === slot) { previous.place(); return; }
    if (previous && previous.dispose) previous.dispose();
    var hint = slot.querySelector('[data-ks-batch-display-hint]');
    var media = window.matchMedia('(max-width: 1199.98px)');
    var items = [bar.querySelector('.tf-control-layout'), bar.querySelector('.type-sort-quatity'), bar.querySelector('.ks-catalog-guide-link')]
      .filter(Boolean).map(function (node) {
        var mark = document.createComment('ks-display-slot');
        node.parentNode.insertBefore(mark, node);
        return { node: node, mark: mark };
      });
    if (!items.length) return;
    function place() {
      var inPanel = media.matches;
      items.forEach(function (item) {
        if (inPanel) slot.insertBefore(item.node, hint);
        else item.mark.parentNode.insertBefore(item.node, item.mark.nextSibling);
      });
      slot.hidden = !inPanel;
    }
    if (media.addEventListener) media.addEventListener('change', place);
    else media.addListener(place);
    window.__ksCatalogDisplayOptions = { slot: slot, place: place, dispose: function () {
      if (media.removeEventListener) media.removeEventListener('change', place); else media.removeListener(place);
    } };
    place();
  }

  // ==========================================================
  // Mobile offcanvas filters (no clone, no duplicate IDs)
  // ==========================================================
  function setupCatalogFilterDialog() {
    var panel = document.getElementById('ksCatalogFiltersPanel');
    var trigger = document.getElementById('filterShop');
    var overlay = document.getElementById('overlay-filter');
    if (!panel || !trigger || !overlay) return;
    var previous = window.__ksCatalogFilterDialog;
    if (previous && previous.panel === panel && previous.trigger === trigger && previous.overlay === overlay) {
      previous.sync();
      return;
    }
    if (previous) previous.dispose();

    var media = window.matchMedia('(max-width: 1199.98px)');
    var opened = false;
    var background = [];
    var batch = null;
    var batchBar = panel.querySelector('[data-ks-batch-actions]');
    var applyBatch = panel.querySelector('[data-ks-batch-apply]');
    var price = panel.querySelector('.ks-catalog-price-apply');
    var priceHint = panel.querySelector('[data-ks-batch-price-hint]');
    var batchStatus = panel.querySelector('#ksBatchStatus');
    var displayHint = panel.querySelector('[data-ks-batch-display-hint]');
    var keys = ['mr', 'tp', 'gr', 'sg', 'inpromo', 'ricondizionato', 'disponibile', 'taglia', 'colore', 'pmin', 'pmax'];
    var priceMin = panel.querySelector('#txtCatalogPriceMin');
    var priceMax = panel.querySelector('#txtCatalogPriceMax');
    // CATALOG-FILTERS-LIVE-1A: anteprima del numero di risultati del lotto (una richiesta alla volta, vince l'ultima).
    var preview = { timer: 0, gen: 0, url: '', result: null, pending: null, inFlight: false };
    var multi = ['mr', 'tp', 'gr', 'sg'];
    function signature(value, key) {
      if ((key === 'taglia' || key === 'colore') && value === '0|0') return '';
      return multi.indexOf(key) < 0 ? value : value.split('|').filter(Boolean).sort().join('|');
    }
    function changed(key) { return signature(batch.values[key], key) !== signature(batch.initial[key], key); }
    function dirty() { return keys.some(changed); }
    function priceInvalid() { return !!(batch && batch.priceInvalid); }
    function formatCount(n) { try { return Number(n).toLocaleString('it-IT'); } catch (e) { return String(n); } }
    function totalOf(doc) {
      var node = doc.querySelector('#ksCatalogPage .ks-catalog-result-summary [data-ks-result-total]');
      var raw = node ? node.getAttribute('data-ks-result-total') : '';
      return /^[0-9]+$/.test(raw || '') ? parseInt(raw, 10) : null;
    }
    function applyLabel(total) {
      applyBatch.disabled = false;
      if (priceInvalid()) { applyBatch.textContent = 'Controlla i prezzi'; applyBatch.disabled = true; return; }
      if (total === null || total === undefined) { applyBatch.textContent = 'Mostra risultati'; return; }
      if (total === 0) { applyBatch.textContent = 'Nessun risultato'; applyBatch.disabled = true; return; }
      applyBatch.textContent = 'Mostra ' + formatCount(total) + (total === 1 ? ' risultato' : ' risultati');
    }
    function pendingUrl() {
      var url = new URL(window.location.href);
      keys.forEach(function (key) {
        if (!changed(key)) return;
        if (batch.values[key]) url.searchParams.set(key, batch.values[key]); else url.searchParams.delete(key);
      });
      if (changed('inpromo') && !batch.values.inpromo) url.searchParams.delete('pid');
      ['pg', 'page', 'p', 'rimuovi'].forEach(function (key) { url.searchParams.delete(key); });
      url.hash = '';
      return url.href;
    }
    function runPreview() {
      var live = window.KeepStoreCatalogLive;
      if (!batch || !live || !live.load) return;
      if (preview.inFlight) { preview.pending = true; return; }
      var url = pendingUrl(), gen = ++preview.gen;
      preview.inFlight = true; preview.pending = false; preview.url = url; preview.result = null;
      preview.promise = live.load(url).then(function (result) {
        preview.inFlight = false;
        if (gen === preview.gen && batch) { preview.result = result; applyLabel(totalOf(result.doc)); paintSections(result.doc); }
        if (preview.pending && batch) runPreview();
        return result;
      }, function () {
        preview.inFlight = false;
        if (gen === preview.gen && batch) { applyLabel(null); setCounts('off'); }
        if (preview.pending && batch) runPreview();
        return null;
      });
    }
    function schedulePreview() {
      window.clearTimeout(preview.timer);
      if (!batch) return;
      // Una risposta gia partita non vale piu: dal tocco in poi conta solo quella delle scelte attuali.
      preview.gen++; preview.pending = false;
      if (!dirty()) { preview.url = ''; preview.result = null; keepInPlace(restoreSections); applyLabel(batch.currentTotal); return; }
      if (priceInvalid()) { applyLabel(null); setCounts('off'); return; }
      setCounts('wait');
      applyBatch.textContent = 'Mostra risultati';
      preview.timer = window.setTimeout(runPreview, 400);
    }
    // CATALOG-FILTERS-PANEL-COUNTS-1A: a ogni risposta i quattro elenchi del pannello (marca, tipo, caratteristiche, altre)
    // diventano quelli della pagina con le scelte del lotto: stesse voci, stesso ordine, stessi numeri. La risposta e quella
    // gia chiesta per "Mostra N risultati": si copia (importNode), non si modifica. Gli elenchi dell'apertura restano da parte
    // e tornano al loro posto con Annulla, chiusura, schermo largo o quando le scelte tornano quelle iniziali.
    function facetSection(root, key) { return root.querySelector('.ks-facet-list[data-ks-facet="' + key + '"]'); }
    function facetOptions(section) { return Array.prototype.slice.call(section.querySelectorAll('.ks-filter-option[data-ks-batch-value]')); }
    function facetOption(section, value) {
      return (section && facetOptions(section).filter(function (node) { return node.getAttribute('data-ks-batch-value') === value; })[0]) || null;
    }
    function facetSignature(section) {
      return facetOptions(section).map(function (node) {
        var context = node.querySelector('.ks-filter-context');
        return node.getAttribute('data-ks-batch-value') + (node.classList.contains('ks-filter-parent') ? 'p' : '') + (context ? context.textContent : '');
      }).join('|');
    }
    // 'wait': in attesa della risposta; 'off': numeri non disponibili (rete, nessun risultato); '': numeri buoni.
    function setCounts(state) {
      panel.classList.toggle('ks-counts-wait', state === 'wait');
      panel.classList.toggle('ks-counts-off', state === 'off');
    }
    function placeSection(node, key) {
      var host = panel.querySelector('[id$="ksFilters"]'), index = multi.indexOf(key), i, near;
      if (!host) return false;
      for (i = index + 1; i < multi.length; i++) if ((near = facetSection(panel, multi[i]))) { near.parentNode.insertBefore(node, near); return true; }
      for (i = index - 1; i >= 0; i--) if ((near = facetSection(panel, multi[i]))) { near.parentNode.insertBefore(node, near.nextSibling); return true; }
      host.insertBefore(node, host.firstChild);
      return true;
    }
    // Il valore appena toccato resta sotto il dito e il fuoco resta sulla stessa voce, anche se il suo elenco e nuovo.
    function keepInPlace(change) {
      var body = panel.querySelector('.canvas-body'), host = panel.querySelector('[id$="ksFilters"]');
      var last = batch.last, node = last ? facetOption(facetSection(panel, last.key), last.value) : null;
      var top = node ? node.getBoundingClientRect().top : 0;
      var active = document.activeElement, box = active && panel.contains(active) ? active.closest('.ks-facet-list') : null;
      var key = box ? box.getAttribute('data-ks-facet') : '', value = box ? active.getAttribute('data-ks-batch-value') : null;
      var field = !!(box && active.classList.contains('ks-facet-search'));
      if (host) host.style.minHeight = '';
      change();
      if (box && !panel.contains(active)) {
        box = facetSection(panel, key);
        var target = box && (value !== null ? facetOption(box, value) : (field && box.querySelector('.ks-facet-search')) || box.querySelector('summary'));
        (target || panel.querySelector('.close-filter') || panel).focus({ preventScroll: true });
      }
      node = last ? facetOption(facetSection(panel, last.key), last.value) : null;
      if (!node || !body) return;
      var delta = node.getBoundingClientRect().top - top;
      if (Math.abs(delta) < 1) return;
      body.scrollTop += delta;
      // Elenchi piu corti: senza spazio in fondo lo scorrimento non basterebbe a tenere fermo il valore.
      delta = node.getBoundingClientRect().top - top;
      if (delta < 0 || !host) return;
      host.style.minHeight = Math.ceil(host.getBoundingClientRect().height + delta) + 'px';
      body.scrollTop += delta;
    }
    function restoreSections() {
      var host = panel.querySelector('[id$="ksFilters"]');
      if (host) host.style.minHeight = '';
      batch.sections.forEach(function (saved) {
        var mine = facetSection(panel, saved.key);
        if (mine !== saved.node) {
          if (mine && saved.node) mine.parentNode.replaceChild(saved.node, mine);
          else if (mine) mine.parentNode.removeChild(mine);
          else placeSection(saved.node, saved.key);
        }
        saved.counts.forEach(function (pair) { if (pair[0].textContent !== pair[1]) pair[0].textContent = pair[1]; });
        batch.imported[saved.key] = [];
      });
      setCounts('');
    }
    function paintSection(key, next) {
      var mine = facetSection(panel, key);
      // Una scelta rimasta senza articoli nella pagina non c'e: qui resta, con 0, per poterla togliere.
      var kept = batch.values[key].split('|').filter(Boolean).filter(function (value) { return !facetOption(next, value) && facetOption(mine, value); })
        .map(function (value) {
          var item = facetOption(mine, value).closest('.fieldset-item').cloneNode(true), count = item.querySelector('small');
          item.classList.remove('ks-facet-item-hidden');
          if (count) count.textContent = '0';
          return item;
        });
      if (next && mine && !kept.length && facetSignature(next) === facetSignature(mine)) {
        var options = facetOptions(next);
        facetOptions(mine).forEach(function (node, index) {
          var count = node.querySelector('small'), text = options[index].querySelector('small').textContent;
          if (count && count.textContent !== text) count.textContent = text;
        });
        return;
      }
      if (!next && !mine) return;
      if (!next && !kept.length) { mine.parentNode.removeChild(mine); batch.imported[key] = []; return; }
      var section = document.importNode(next || mine, true), list = section.querySelector('.ks-filter-list');
      if (!next) {
        section.removeAttribute('data-ks-facet-ready');
        section.querySelectorAll('.ks-facet-search, .ks-facet-empty, .ks-facet-more').forEach(function (node) { node.parentNode.removeChild(node); });
        list.textContent = '';
      }
      kept.reverse().forEach(function (item) { list.insertBefore(item, list.firstChild); });
      var search = mine && mine.querySelector('.ks-facet-search'), more = mine && mine.querySelector('.ks-facet-more');
      if (mine) { section.open = mine.open; mine.parentNode.replaceChild(section, mine); }
      else if (!placeSection(section, key)) return;
      setupFacetList(section);
      var newSearch = section.querySelector('.ks-facet-search'), newMore = section.querySelector('.ks-facet-more');
      if (newMore && more && more.getAttribute('aria-expanded') === 'true') newMore.click();
      if (newSearch && search && search.value) { newSearch.value = search.value; newSearch.dispatchEvent(new Event('input')); }
      batch.imported[key] = facetOptions(section).map(function (node) { return { node: node }; });
    }
    function paintSections(doc) {
      var total = totalOf(doc), from = doc.getElementById('ksCatalogFiltersPanel');
      if (!total || !from || !multi.some(function (key) { return facetSection(from, key); })) { setCounts('off'); return; }
      keepInPlace(function () {
        multi.forEach(function (key) { paintSection(key, facetSection(from, key)); });
        paintOptions();
        paintFacetStates(batch.values);
      });
      setCounts('');
      if (batchStatus) batchStatus.textContent = batch.statusText + ' ' + formatCount(total) + (total === 1 ? ' risultato.' : ' risultati.');
    }
    function batchNodes() { return multi.reduce(function (all, key) { return all.concat(batch.imported[key]); }, batch.nodes); }
    function readPrice() {
      if (!batch || !priceMin || !priceMax) return;
      var live = window.KeepStoreCatalogLive;
      var bound = live && live.priceBound ? live.priceBound : function (raw) { raw = String(raw || '').trim(); return raw; };
      var a = bound(priceMin.value), c = bound(priceMax.value);
      batch.priceInvalid = a === null || c === null || (!!a && !!c && Number(a) > Number(c));
      if (!batch.priceInvalid) { batch.values.pmin = a; batch.values.pmax = c; }
    }
    function paintBatch() {
      var count = 0;
      keys.forEach(function (key) {
        if (key === 'pmin' || key === 'pmax') return;
        count += multi.indexOf(key) >= 0 ? batch.values[key].split('|').filter(Boolean).length : (signature(batch.values[key], key) ? 1 : 0);
      });
      if (changed('pmin') || changed('pmax') || (batch.values.pmin || batch.values.pmax)) count += 1;
      schedulePreview();
      paintOptions();
      if (priceHint) priceHint.hidden = true;
      // "Mostra" fa un postback che invierebbe solo parte delle scelte non applicate: bloccata finche il lotto e sporco.
      if (batch.rows) {
        batch.rows.disabled = batch.rowsDisabled || dirty();
        if (dirty()) batch.rows.setAttribute('aria-describedby', 'ksBatchDisplayHint');
        else if (batch.rowsDescription === null) batch.rows.removeAttribute('aria-describedby');
        else batch.rows.setAttribute('aria-describedby', batch.rowsDescription);
      }
      if (displayHint) displayHint.hidden = !dirty();
      batch.statusText = count + ' opzioni selezionate.' + (priceInvalid() ? ' Controlla i prezzi: numeri maggiori di zero, il minimo non oltre il massimo.' : '');
      if (batchStatus) batchStatus.textContent = batch.statusText;
      if (typeof paintFacetStates === 'function') paintFacetStates(batch.values);
    }
    function paintOptions() {
      batchNodes().forEach(function (item) {
        var node = item.node, key = node.getAttribute('data-ks-batch-key');
        if (node.tagName === 'A') {
          var value = node.getAttribute('data-ks-batch-value');
          var selected = multi.indexOf(key) >= 0 ? batch.values[key].split('|').indexOf(value) >= 0 : batch.values[key] === value;
          node.classList.toggle('active', selected);
          node.setAttribute('role', 'checkbox'); node.setAttribute('aria-checked', String(selected)); node.removeAttribute('aria-current');
          if (key === 'inpromo' || key === 'ricondizionato') {
            var label = node.querySelector('span'), badge = node.querySelector('small');
            if (label) node.setAttribute('aria-label', label.textContent.trim());
            if (badge) badge.hidden = !selected;
          }
        }
      });
    }
    function startBatch() {
      if (!batchBar || !applyBatch) return;
      var params = new URL(window.location.href).searchParams;
      batch = { initial: {}, values: {}, nodes: [], priceDisabled: price && price.disabled, priceDescription: price ? price.getAttribute('aria-describedby') : null };
      batch.rows = panel.querySelector('[data-ks-display-slot] select');
      batch.rowsDisabled = batch.rows ? batch.rows.disabled : false;
      batch.rowsDescription = batch.rows ? batch.rows.getAttribute('aria-describedby') : null;
      keys.forEach(function (key) { batch.initial[key] = batch.values[key] = params.get(key) || ''; });
      batch.currentTotal = totalOf(document);
      batch.priceInvalid = false;
      if (price) { batch.priceHidden = price.hidden; price.hidden = true; }
      panel.querySelectorAll('[data-ks-batch-key]').forEach(function (node) {
        if (keys.indexOf(node.getAttribute('data-ks-batch-key')) < 0) return;
        var wrapper = node;
        if (node.tagName === 'SPAN' && node.querySelector('input[type="checkbox"]')) {
          node = node.querySelector('input[type="checkbox"]');
          node.setAttribute('data-ks-batch-key', wrapper.getAttribute('data-ks-batch-key'));
          node.setAttribute('data-ks-batch-value', wrapper.getAttribute('data-ks-batch-value'));
        }
        var item = { node: node, cls: node.getAttribute('class'), role: node.getAttribute('role'), aria: node.getAttribute('aria-checked'), current: node.getAttribute('aria-current'), checked: node.checked, selected: node.selectedIndex, onclick: node.onclick, onchange: node.onchange, clickAttr: node.getAttribute('onclick'), changeAttr: node.getAttribute('onchange') };
        batch.nodes.push(item);
        item.label = node.getAttribute('aria-label');
        item.badge = node.tagName === 'A' && node.querySelector('small');
        item.badgeHidden = item.badge && item.badge.hidden;
        item.generatedMetadata = wrapper !== node;
        // WebForms inline AutoPostBack is suspended only on these batch controls.
        node.removeAttribute('onclick'); node.removeAttribute('onchange'); node.onclick = null; node.onchange = null;
      });
      batch.imported = {};
      batch.sections = multi.map(function (key) {
        var section = facetSection(panel, key);
        batch.imported[key] = [];
        return { key: key, node: section, counts: section ? facetOptions(section).map(function (node) { return node.querySelector('small'); }).filter(Boolean).map(function (node) { return [node, node.textContent]; }) : [] };
      });
      batchBar.hidden = false;
      paintBatch();
    }
    function stopBatch() {
      if (!batch) return;
      restoreSections();
      batch.nodes.forEach(function (item) {
        var node = item.node;
        [['class', item.cls], ['role', item.role], ['aria-checked', item.aria], ['aria-current', item.current], ['aria-label', item.label], ['onclick', item.clickAttr], ['onchange', item.changeAttr]].forEach(function (pair) {
          if (pair[1] === null) node.removeAttribute(pair[0]); else node.setAttribute(pair[0], pair[1]);
        });
        node.onclick = item.onclick; node.onchange = item.onchange;
        if (item.badge) item.badge.hidden = item.badgeHidden;
        if (typeof item.checked === 'boolean') node.checked = item.checked;
        if (typeof item.selected === 'number') node.selectedIndex = item.selected;
        if (item.generatedMetadata) { node.removeAttribute('data-ks-batch-key'); node.removeAttribute('data-ks-batch-value'); }
      });
      if (price) {
        price.disabled = batch.priceDisabled;
        price.hidden = !!batch.priceHidden;
        if (batch.priceDescription === null) price.removeAttribute('aria-describedby'); else price.setAttribute('aria-describedby', batch.priceDescription);
      }
      window.clearTimeout(preview.timer); preview.gen++; preview.result = null; preview.url = ''; preview.pending = false;
      applyBatch.disabled = false; applyBatch.textContent = 'Applica filtri';
      if (priceHint) priceHint.hidden = true;
      if (batch.rows) {
        batch.rows.disabled = batch.rowsDisabled;
        if (batch.rowsDescription === null) batch.rows.removeAttribute('aria-describedby'); else batch.rows.setAttribute('aria-describedby', batch.rowsDescription);
      }
      if (displayHint) displayHint.hidden = true;
      if (batchStatus) batchStatus.textContent = '';
      if (typeof restoreFacetStates === 'function') restoreFacetStates();
      batchBar.hidden = true; batch = null;
    }
    function batchControl(target) {
      var node = target.closest('[data-ks-batch-key]');
      return batch && opened && media.matches && node && batchNodes().some(function (item) { return item.node === node; }) ? node : null;
    }
    function batchPriceInput(ev) {
      if (!batch || !opened || !media.matches) return;
      if (ev.target !== priceMin && ev.target !== priceMax) return;
      readPrice();
      paintBatch();
    }
    function batchChange(ev) {
      if (batch && opened && media.matches && (ev.target === priceMin || ev.target === priceMax)) { ev.stopImmediatePropagation(); batchPriceInput(ev); return; }
      var node = batchControl(ev.target);
      if (!node) return;
      ev.stopImmediatePropagation();
      var key = node.getAttribute('data-ks-batch-key');
      if (node.tagName === 'SELECT') batch.values[key] = node.selectedIndex > 0 ? node.selectedIndex + '|' + node.value : '';
      else if (node.type === 'checkbox') batch.values[key] = node.checked ? node.getAttribute('data-ks-batch-value') : '';
      paintBatch();
    }
    function submitBatch() {
      if (!dirty()) { close(); return; }
      if (priceInvalid()) { if (priceMin) priceMin.focus(); return; }
      var target = pendingUrl();
      var live = window.KeepStoreCatalogLive;
      var ready = preview.url === target ? preview.result : null;
      var waiting = preview.url === target && preview.inFlight ? preview.promise : null;
      if (!live) {
        var url = new URL(target);
        url.hash = 'ksCatalogResults';
        window.location.assign(url.pathname + url.search + url.hash);
        return;
      }
      close();
      // Stessa risposta gia mostrata nel conteggio: nessuna seconda richiesta.
      if (ready) { live.show(ready, true); return; }
      if (waiting) { waiting.then(function (result) { if (result) live.show(result, true); else live.navigate(target, true); }); return; }
      live.navigate(target, true);
    }
    panel.setAttribute('data-ks-filter-dialog', '1');
    overlay.setAttribute('data-ks-filter-backdrop', '1');

    function focusable() {
      var nodes = panel.querySelectorAll('a[href], button, input, select, textarea, [tabindex]');
      return Array.prototype.filter.call(nodes, function (node) {
        return !node.disabled && node.tabIndex >= 0 && node.getClientRects().length &&
          window.getComputedStyle(node).visibility !== 'hidden';
      });
    }

    function isolateBackground() {
      var child = panel;
      while (child && child.parentElement) {
        var siblings = child.parentElement.children;
        for (var i = 0; i < siblings.length; i++) {
          var node = siblings[i];
          if (node === child || node === overlay || /^(SCRIPT|STYLE|LINK)$/.test(node.tagName)) continue;
          background.push({ node: node, inert: node.inert, hidden: node.getAttribute('aria-hidden') });
          node.inert = true;
          node.setAttribute('aria-hidden', 'true');
        }
        child = child.parentElement;
        if (child === document.body) break;
      }
    }

    function close(restoreFocus) {
      var wasOpen = opened;
      stopBatch();
      opened = false;
      panel.classList.remove('show');
      overlay.classList.remove('show');
      overlay.classList.remove('ks-catalog-filter-backdrop');
      document.body.classList.remove('ks-catalog-filters-open');
      for (var i = 0; i < background.length; i++) {
        var item = background[i];
        item.node.inert = item.inert;
        if (item.hidden === null) item.node.removeAttribute('aria-hidden');
        else item.node.setAttribute('aria-hidden', item.hidden);
      }
      background = [];
      trigger.setAttribute('aria-expanded', 'false');
      panel.removeAttribute('aria-modal');
      panel.inert = media.matches;
      if (media.matches) panel.setAttribute('aria-hidden', 'true');
      else panel.removeAttribute('aria-hidden');
      if (wasOpen && restoreFocus !== false) {
        var target = document.documentElement.contains(trigger) ? trigger : document.getElementById('filterShop');
        function usable(node) {
          return node && document.documentElement.contains(node) && !node.disabled &&
            node.getClientRects().length && window.getComputedStyle(node).visibility !== 'hidden' &&
            !node.closest('[inert], [aria-hidden="true"]');
        }
        if (!usable(target)) target = !media.matches ? focusable()[0] : null;
        if (!usable(target)) {
          target = document.getElementById('ksCatalogPage');
          if (usable(target)) {
            if (!target.hasAttribute('tabindex')) target.setAttribute('tabindex', '-1');
            target.focus();
          }
        } else target.focus();
      }
    }

    function sync() {
      if (!opened || !media.matches) close();
      if (media.matches) panel.setAttribute('role', 'dialog');
      else panel.removeAttribute('role');
    }

    // Il pannello si apre sempre dall'inizio (prima restava allo scorrimento della volta precedente).
    function resetPanelScroll() {
      var body = panel.querySelector('.canvas-body');
      if (body) body.scrollTop = 0;
      panel.scrollTop = 0;
    }
    function open() {
      if (!media.matches || opened) return;
      if (document.querySelector('.offcanvas.show, .modal.show')) return;
      panel.inert = false;
      panel.removeAttribute('aria-hidden');
      panel.setAttribute('aria-modal', 'true');
      panel.classList.add('show');
      overlay.classList.add('show');
      overlay.classList.add('ks-catalog-filter-backdrop');
      document.body.classList.add('ks-catalog-filters-open');
      trigger.setAttribute('aria-expanded', 'true');
      opened = true;
      resetPanelScroll();
      startBatch();
      isolateBackground();
      (focusable()[0] || panel).focus();
      // Some pointer/assistive input sequences finalize focus after the click.
      window.setTimeout(function () {
        if (opened && !panel.contains(document.activeElement)) (focusable()[0] || panel).focus();
      }, 0);
    }

    // Capture owns only presentation clicks; legacy theme toggles never run twice.
    function click(ev) {
      if (batch && opened && media.matches && panel.contains(ev.target)) {
        if (ev.target.closest('[data-ks-batch-apply]')) { ev.preventDefault(); ev.stopImmediatePropagation(); submitBatch(); return; }
        if (ev.target.closest('[data-ks-batch-cancel]')) { ev.preventDefault(); ev.stopImmediatePropagation(); close(); return; }
        // Invio nei prezzi (DefaultButton del pannello) o il loro pulsante: un solo invio per tutto il lotto.
        if (ev.target.closest('.ks-catalog-price-apply')) { ev.preventDefault(); ev.stopImmediatePropagation(); submitBatch(); return; }
        var node = batchControl(ev.target);
        if (node) {
          ev.stopImmediatePropagation();
          if (node.tagName === 'A') {
            ev.preventDefault();
            var key = node.getAttribute('data-ks-batch-key'), value = node.getAttribute('data-ks-batch-value');
            if (!value) return;
            batch.last = { key: key, value: value };
            if (multi.indexOf(key) >= 0) {
              var values = batch.values[key].split('|').filter(Boolean), index = values.indexOf(value);
              if (index < 0) values.push(value); else values.splice(index, 1);
              batch.values[key] = values.join('|');
            } else batch.values[key] = batch.values[key] === value ? '' : value;
            paintBatch();
          }
          return;
        }
      }
      var isTrigger = trigger.contains(ev.target);
      var isClose = panel.contains(ev.target) && ev.target.closest('.close-filter');
      if (media.matches && (isTrigger || isClose || ev.target === overlay)) {
        ev.preventDefault();
        ev.stopImmediatePropagation();
        if (isTrigger) open();
        else close();
      }
    }
    function keydown(ev) {
      if (!opened) return;
      var node = batchControl(ev.target);
      if (node && node.tagName === 'A' && (ev.key === ' ' || ev.key === 'Enter')) { ev.preventDefault(); ev.stopImmediatePropagation(); node.click(); return; }
      if (node && node.type === 'checkbox' && ev.key === 'Enter') { ev.preventDefault(); ev.stopImmediatePropagation(); node.click(); return; }
      if (ev.key === 'Escape') { ev.preventDefault(); ev.stopImmediatePropagation(); close(); }
      else if (ev.key === 'Tab') {
        var items = focusable();
        var first = items[0] || panel;
        var last = items[items.length - 1] || panel;
        if ((ev.shiftKey && document.activeElement === first) || (!ev.shiftKey && document.activeElement === last) || !panel.contains(document.activeElement)) {
          ev.preventDefault();
          (ev.shiftKey ? last : first).focus();
        }
      }
    }
    function focusin(ev) { if (opened && !panel.contains(ev.target)) (focusable()[0] || panel).focus(); }
    function afterTransition(ev) {
      if (ev.target === panel && ev.propertyName === 'transform' && opened && !panel.contains(document.activeElement)) {
        (focusable()[0] || panel).focus();
      }
    }
    function otherOverlay() { if (opened) close(false); }
    panel.addEventListener('transitionend', afterTransition);
    document.addEventListener('click', click, true);
    document.addEventListener('change', batchChange, true);
    document.addEventListener('input', batchPriceInput, true);
    document.addEventListener('keydown', keydown, true);
    document.addEventListener('focusin', focusin);
    document.addEventListener('show.bs.offcanvas', otherOverlay);
    document.addEventListener('show.bs.modal', otherOverlay);
    if (media.addEventListener) media.addEventListener('change', sync);
    else media.addListener(sync);
    window.__ksCatalogFilterDialog = { panel: panel, trigger: trigger, overlay: overlay, sync: sync, close: close, dispose: function () {
      close(false);
      panel.removeEventListener('transitionend', afterTransition);
      document.removeEventListener('click', click, true);
      document.removeEventListener('change', batchChange, true);
      document.removeEventListener('input', batchPriceInput, true);
      document.removeEventListener('keydown', keydown, true);
      document.removeEventListener('focusin', focusin);
      document.removeEventListener('show.bs.offcanvas', otherOverlay);
      document.removeEventListener('show.bs.modal', otherOverlay);
      if (media.removeEventListener) media.removeEventListener('change', sync);
      else media.removeListener(sync);
    } };
    sync();
  }

  function bindFilterTriggers() {
    var openFn = window.__ksFilterPanelOpen;
    if (typeof openFn !== 'function') return;

    // Prefer toolbar button if present
    var tb = document.getElementById('ksToolbarFiltersBtn');
    if (tb && tb.dataset && tb.dataset.ksBound !== '1') {
      tb.dataset.ksBound = '1';
      tb.addEventListener('click', function (ev) {
        try { ev.preventDefault(); } catch (e) { }
        openFn();
      });
    }

    // Fallback floating FAB (created only if toolbar trigger is missing)
    var fab = document.getElementById('ksFiltersFab');
    if (fab && fab.dataset && fab.dataset.ksBound !== '1') {
      fab.dataset.ksBound = '1';
      fab.addEventListener('click', function (ev) {
        try { ev.preventDefault(); } catch (e) { }
        openFn();
      });
    }
  }

  function setupMobileOffcanvasFilters() {
    if (!isCatalogPage()) return;
    if (document.getElementById('ksCatalogPage')) {
      setupCatalogFilterDialog();
      return;
    }

    var filterEls = [];
    // Include also the main "Disponibili" checkbox block (mobile)
    var ids = ['filtersDisp', 'filtersMr', 'filtersTp', 'filtersGr', 'filtersSg', 'filtritagliaecolore'];
    for (var i = 0; i < ids.length; i++) {
      var el = document.getElementById(ids[i]);
      if (el) filterEls.push(el);
    }
    if (filterEls.length === 0) return;

    // Already created: just ensure triggers are wired
    if (document.getElementById('ksFilterPanel')) {
      bindFilterTriggers();
      return;
    }

    // Append panels inside ASP.NET form to keep server controls functional (WebForms)
    var formHost = (document.forms && document.forms.length) ? document.forms[0] : document.body;

    // If a toolbar trigger exists, don't render floating FAB
    var toolbarBtn = document.getElementById('ksToolbarFiltersBtn');
    var useFab = !toolbarBtn;

    // Floating button (fallback)
    if (useFab) {
      var fab = document.createElement('button');
      fab.type = 'button';
      fab.className = 'ks-filter-fab';
      fab.id = 'ksFiltersFab';
      fab.innerHTML = '<span aria-hidden="true">☰</span><span>Filtri</span>';
      formHost.appendChild(fab);
    }

    // Overlay + panel
    var overlay = document.createElement('div');
    overlay.className = 'ks-filter-overlay';
    overlay.id = 'ksFilterOverlay';
    formHost.appendChild(overlay);

    var panel = document.createElement('div');
    panel.className = 'ks-filter-panel';
    panel.id = 'ksFilterPanel';
    panel.setAttribute('role', 'dialog');
    panel.setAttribute('aria-modal', 'true');
    panel.setAttribute('aria-label', 'Filtri');
    panel.innerHTML =
      '<div class="ks-filter-panel-header">' +
      '  <div class="ks-filter-panel-title">Filtri</div>' +
      '  <button type="button" class="ks-filter-panel-close" id="ksFilterClose">Chiudi</button>' +
      '</div>' +
      '<div class="ks-filter-panel-body" id="ksFilterBody"></div>' +
      '<div class="ks-filter-panel-footer">' +
      '  <a class="ks-filter-panel-btn ks-filter-panel-btn-link" id="ksFilterReset" href="#">Reset</a>' +
      '  <button type="button" class="ks-filter-panel-btn" id="ksFilterClose2">Chiudi</button>' +
      '  <button type="button" class="ks-filter-panel-btn ks-filter-panel-btn-primary" id="ksFilterApply">Applica</button>' +
      '</div>';
    formHost.appendChild(panel);

    var body = panel.querySelector('#ksFilterBody');

    // Placeholders for restoring original DOM positions
    var placeholders = [];
    for (var p = 0; p < filterEls.length; p++) {
      placeholders.push(document.createComment('ks-filter-placeholder'));
    }

    function open() {
      // move filters into offcanvas on mobile only
      if (window.matchMedia && window.matchMedia('(max-width: 991px)').matches) {
        for (var k = 0; k < filterEls.length; k++) {
          var el = filterEls[k];
          if (!el || el.parentNode === body) continue;
          // Insert placeholder where element was
          if (placeholders[k] && el.parentNode) {
            try { el.parentNode.insertBefore(placeholders[k], el); } catch (e) { }
          }
          body.appendChild(el);
        }
      }
      document.body.classList.add('ks-offcanvas-open');
    }

    function close() {
      document.body.classList.remove('ks-offcanvas-open');
      // restore filters back on desktop OR when closing
      for (var k = 0; k < filterEls.length; k++) {
        var el = filterEls[k];
        var ph = placeholders[k];
        if (!el || !ph || !ph.parentNode) continue;
        try {
          ph.parentNode.insertBefore(el, ph);
          ph.parentNode.removeChild(ph);
          // recreate placeholder for next open (we removed it)
          placeholders[k] = document.createComment('ks-filter-placeholder');
        } catch (e) { }
      }
    }

    function apply() {
      // In WebForms, many filter controls have AutoPostBack.
      // "Applica" just closes; eventual postback already happened.
      close();
    }

    // Reset goes to base catalog URL preserving category params
    try {
      var r = panel.querySelector('#ksFilterReset');
      if (r) r.href = buildResetUrl();
    } catch (e) { }

    // Persist handlers
    overlay.addEventListener('click', close);
    panel.querySelector('#ksFilterClose').addEventListener('click', close);
    panel.querySelector('#ksFilterClose2').addEventListener('click', close);
    panel.querySelector('#ksFilterApply').addEventListener('click', apply);

    // Expose for re-binding after UpdatePanel partial postback
    window.__ksFilterPanelOpen = open;
    window.__ksFilterPanelClose = close;

    // Bind triggers now (toolbar button or FAB)
    bindFilterTriggers();

    // Restore if switching to desktop while open
    window.addEventListener('resize', function () {
      if (!document.body.classList.contains('ks-offcanvas-open')) return;
      if (window.matchMedia && window.matchMedia('(min-width: 992px)').matches) {
        close();
      }
    });
  }

  // ==========================================================
  // Reset links already in markup (desktop sidebar)
  // ==========================================================
  function bindResetLinks() {
    var links = document.querySelectorAll('.js-ks-reset-filters');
    if (!links || links.length === 0) return;

    var url = buildResetUrl();
    for (var i = 0; i < links.length; i++) {
      var a = links[i];
      if (!a) continue;

      // ensure correct href (preserve ct/st/tp)
      try { a.setAttribute('href', url); } catch (e) { }

      if (a.dataset && a.dataset.ksResetBound === '1') continue;
      if (a.dataset) a.dataset.ksResetBound = '1';

      a.addEventListener('click', function (ev) {
        try { ev.preventDefault(); } catch (e) { }
        location.href = buildResetUrl();
      });
    }
  }

  // CATALOG-LIST-UX-2A: elenchi dei filtri lunghi accorciati (prime 8 voci piu scelte e genitori), "Mostra tutte (N)" e ricerca
  // dentro l'elenco. Senza JavaScript tutte le voci restano visibili; la casella non ha name e Invio non invia il modulo.
  var FACET_SHORT_LIMIT = 8;

  function facetListSections() {
    return Array.prototype.slice.call(document.querySelectorAll('#ksCatalogFiltersPanel .ks-facet-list[data-ks-facet]'));
  }

  function setupFacetList(section) {
    if (!section || section.getAttribute('data-ks-facet-ready') === '1') return;
    var items = Array.prototype.slice.call(section.querySelectorAll('.ks-filter-list .fieldset-item'));
    var body = section.querySelector('.box-fieldset-item');
    if (!body || items.length <= FACET_SHORT_LIMIT) return;
    section.setAttribute('data-ks-facet-ready', '1');

    var titleNode = section.querySelector('.facet-title');
    var title = titleNode ? String(titleNode.textContent || '').trim() : '';
    var search = document.createElement('input');
    search.type = 'search';
    search.className = 'ks-facet-search';
    search.autocomplete = 'off';
    search.placeholder = 'Cerca in ' + title;
    search.setAttribute('aria-label', 'Cerca in ' + title);
    var empty = document.createElement('p');
    empty.className = 'ks-facet-empty';
    empty.setAttribute('role', 'status');
    var more = document.createElement('button');
    more.type = 'button';
    more.className = 'ks-facet-more';
    var expanded = false;

    function keep(item) { return !!item.querySelector('.ks-filter-option.active, .ks-filter-option.ks-filter-parent'); }
    function render() {
      var q = String(search.value || '').trim().toLowerCase();
      var shown = 0;
      items.forEach(function (item, index) {
        var label = item.querySelector('.ks-filter-option span') || item; // il nome, non il numero accanto
        var visible = q ? String(label.textContent || '').toLowerCase().indexOf(q) >= 0 : (expanded || index < FACET_SHORT_LIMIT || keep(item));
        item.classList.toggle('ks-facet-item-hidden', !visible);
        if (visible) shown++;
      });
      empty.textContent = q && shown === 0 ? 'Nessuna voce trovata' : '';
      empty.hidden = !empty.textContent;
      more.hidden = !!q;
      more.textContent = expanded ? 'Mostra meno' : 'Mostra tutte (' + items.length + ')';
      more.setAttribute('aria-expanded', String(expanded));
    }

    search.addEventListener('input', render);
    search.addEventListener('keydown', function (ev) { if (ev.key === 'Enter') ev.preventDefault(); });
    more.addEventListener('click', function () { expanded = !expanded; render(); });
    body.parentNode.insertBefore(search, body);
    body.parentNode.insertBefore(empty, body.nextSibling);
    body.parentNode.insertBefore(more, empty.nextSibling);
    render();
  }

  function setupFacetLists() {
    facetListSections().forEach(setupFacetList);
  }

  function setFacetState(section, count, chosen, active) {
    var countNode = section.querySelector('[data-ks-facet-count]');
    var chosenNode = section.querySelector('[data-ks-facet-chosen]');
    if (countNode) { countNode.textContent = count > 0 ? '(' + count + ')' : ''; countNode.hidden = count <= 0; }
    if (chosenNode) { chosenNode.textContent = chosen; chosenNode.hidden = !chosen; }
    section.classList.toggle('ks-facet-active', !!active);
  }

  // Durante la scelta a lotti del telefono il titolo segue le voci spuntate; Annulla ripristina lo stato scritto dal server.
  function paintFacetStates(values) {
    facetListSections().forEach(function (section) {
      var key = section.getAttribute('data-ks-facet');
      var ids = String((values && values[key]) || '').split('|').filter(Boolean);
      var names = [];
      section.querySelectorAll('.ks-filter-option[data-ks-batch-value]').forEach(function (option) {
        if (ids.indexOf(option.getAttribute('data-ks-batch-value')) < 0) return;
        var label = option.querySelector('span');
        var text = label && label.firstChild ? String(label.firstChild.textContent || '').trim() : '';
        if (text) names.push(text);
      });
      setFacetState(section, ids.length, names.length ? 'Scelti: ' + names.join(', ') : '', ids.length > 0);
    });
  }

  function restoreFacetStates() {
    facetListSections().forEach(function (section) {
      var countNode = section.querySelector('[data-ks-facet-count]');
      var chosenNode = section.querySelector('[data-ks-facet-chosen]');
      var count = countNode ? String(countNode.getAttribute('data-ks-server') || '') : '';
      var chosen = chosenNode ? String(chosenNode.getAttribute('data-ks-server') || '') : '';
      if (countNode) { countNode.textContent = count; countNode.hidden = !count; }
      if (chosenNode) { chosenNode.textContent = chosen; chosenNode.hidden = !chosen; }
      section.classList.toggle('ks-facet-active', section.getAttribute('data-ks-server-active') === '1');
    });
  }

  function initCatalogUi() {
    if (!isCatalogPage()) return;

    ensureCss('/Public/assets/keepstore/css/catalog-filters-ui.css');

    // Prima di tutto e protetto: se qualcosa dopo va in errore, viste e "Mostra" restano raggiungibili nel pannello.
    try { setupCatalogDisplayOptions(); } catch (e) { }

    // Reset link in sidebar (preserve ct/st/tp)
    bindResetLinks();

    // wrap & normalize known filter blocks (if present)
    wrapFilterBox(document.getElementById('filtersMr'), 'Marche');
    wrapFilterBox(document.getElementById('filtersTp'), 'Tipologie');
    wrapFilterBox(document.getElementById('filtersGr'), 'Gruppi');
    wrapFilterBox(document.getElementById('filtersSg'), 'Sottogruppi');

    // size/color block (if present)
    wrapFilterBox(document.getElementById('filtritagliaecolore'), 'Taglia & Colore');


    normalizeToolbar();
    normalizePager();
    setupMobileOffcanvasFilters();
    renderActiveFilters();

    setupFacetLists();
  }

  function initAll() {
    initCatalogUi();
  }

  // CATALOG-FILTERS-LIVE-1A: dopo l'aggiornamento parziale della sezione (catalog-live.js) si riavvia sui nodi nuovi.
  window.KeepStoreCatalogUi = { init: initAll };

  onReady(initAll);

  // Re-apply after UpdatePanel partial postback if present
  onReady(function () {
    try {
      if (window.Sys && Sys.WebForms && Sys.WebForms.PageRequestManager) {
        var prm = Sys.WebForms.PageRequestManager.getInstance();
        if (prm && !window.__ksCatalogUiPrmHooked) {
          window.__ksCatalogUiPrmHooked = true;
          prm.add_beginRequest(function () {
            if (window.__ksCatalogFilterDialog) window.__ksCatalogFilterDialog.close(false);
          });
          prm.add_endRequest(function () { initAll(); });
        }
      }
    } catch (e) { }
  });

})();
