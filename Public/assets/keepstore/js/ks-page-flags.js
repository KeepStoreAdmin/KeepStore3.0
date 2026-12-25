(function () {
  'use strict';

  var COOKIE_NAME = 'ks_recent';
  var LOCAL_KEY = 'ks_recent_items';
  var SESSION_KEY = 'ks_recent_session';
  var MAX_RECENT = 100;
  var SEARCH_ENDPOINT = '/search_suggest.aspx';
  var SUGGEST_TIMEOUT_MS = 4200;
  var SUBMIT_LOOKUP_TIMEOUT_MS = 900;
  var RANK_PREFIX = 'ks_search_rank_';
  var STYLE_ID = 'ks-page-flags-step135-style';
  var BOUND_ATTR = 'data-ks-suggest-bound';
  var HEADER_SEARCH_ROOT = '[data-ks-search-form="desktop"],[data-ks-search-form="mobile"]';
  var searchNavigationGeneration = 0;
  var searchPopupSequence = 0;

  function onReady(fn) {
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', fn);
    else fn();
  }
  function q(root, selector) { return (root || document).querySelector(selector); }
  function all(root, selector) { return Array.prototype.slice.call((root || document).querySelectorAll(selector)); }
  function esc(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, function (c) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c];
    });
  }
  function txt(node) { return String(node && node.textContent || '').replace(/\s+/g, ' ').trim(); }
  function readCookie(name) {
    var escaped = String(name || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
    var match = document.cookie.match(new RegExp('(?:^|; )' + escaped + '=([^;]*)'));
    return match ? decodeURIComponent(match[1]) : '';
  }
  function parseIds(raw) {
    return String(raw || '').split(',').map(function (item) { return parseInt(item, 10); }).filter(function (id) {
      return Number.isFinite(id) && id > 0;
    });
  }
  function readSessionRecent() {
    try { return parseIds(window.sessionStorage.getItem(SESSION_KEY) || ''); } catch (err) { return []; }
  }
  function writeSessionRecent(list) {
    try { window.sessionStorage.setItem(SESSION_KEY, (list || []).join(',')); } catch (err) {}
  }
  function readLocalRecent() {
    try { return parseIds(window.localStorage.getItem(LOCAL_KEY) || ''); } catch (err) { return []; }
  }
  function writeLocalRecent(list) {
    try { window.localStorage.setItem(LOCAL_KEY, (list || []).join(',')); } catch (err) {}
  }
  function readMergedRecent() {
    var seen = Object.create(null), out = [];
    [readSessionRecent(), readLocalRecent(), parseIds(readCookie(COOKIE_NAME))].forEach(function (list) {
      (list || []).forEach(function (id) {
        if (!id || seen[id]) return;
        seen[id] = 1;
        out.push(id);
      });
    });
    return out.slice(0, MAX_RECENT);
  }
  function updateRecent(id) {
    if (!id || id <= 0) return;
    var next = [id].concat(readMergedRecent().filter(function (n) { return n !== id; })).slice(0, MAX_RECENT);
    writeLocalRecent(next);
    writeSessionRecent(next);
  }
  function pathIsHome() {
    var path = (window.location.pathname || '/').toLowerCase();
    return path === '/' || /\/default\.aspx$/i.test(path);
  }
  function pathIsArticle() { return /\/articolo\.aspx$/i.test(window.location.pathname || ''); }
  function pathIsCatalog() { return /\/articoli\.aspx$/i.test(window.location.pathname || ''); }
  function parseArticleId(href) {
    var match = String(href || '').match(/[?&]id=(\d+)/i);
    return match ? parseInt(match[1], 10) || 0 : 0;
  }
  function detectArticleId() {
    try {
      var direct = parseInt((new URLSearchParams(window.location.search || '')).get('id'), 10);
      if (Number.isFinite(direct) && direct > 0) return direct;
    } catch (err) {}
    var canonical = q(document, 'link[rel="canonical"]');
    var fromCanonical = canonical ? parseArticleId(canonical.getAttribute('href')) : 0;
    if (fromCanonical) return fromCanonical;
    var link = q(document, 'a[href*="articolo.aspx?id="]');
    return link ? parseArticleId(link.getAttribute('href')) : 0;
  }

  function ensureStepStyle() {
    if (document.getElementById(STYLE_ID)) return;
    var st = document.createElement('style');
    st.id = STYLE_ID;
    st.textContent = [
      '.tf-header,.tf-header .inner-header,.tf-header .header-center,.ks-header-ui,.ks-header-ui .container{overflow:visible!important;}',
      '.ks-header-ui{position:relative;z-index:1045;}@media (max-width:991.98px){.ks-header-ui{position:sticky;}.ks-header-ui[style*=unset]{top:0!important;}.ks-header-ui:has(.ks-search-host :focus){top:0!important;}}',
      '.ks-search-host{position:relative!important;}',
      '.ks-header-ui .logo-site img,.tf-header .logo-site img{max-height:54px;max-width:176px;object-fit:contain;display:block;}',
      '.ks-header-ui .logo-site{min-width:150px;display:flex;align-items:center;}',
      '.ks-search-host input[type="text"],.ks-search-host input[type="search"]{outline:none;}',
      '.ks-suggest{position:absolute;left:0;right:0;top:calc(100% + 9px);z-index:6000;background:#fff;border:1px solid #edf1f5;border-radius:18px;box-shadow:0 22px 54px rgba(15,23,42,.18);padding:8px;display:none;max-height:520px;overflow:auto;text-align:left;}',
      '.ks-suggest{overscroll-behavior:contain;}',
      '.ks-suggest.is-open{display:block;}',
      '.ks-suggest-head{display:flex;justify-content:space-between;align-items:baseline;gap:12px;padding:9px 12px 6px;font-size:12px;font-weight:800;color:#111827;}',
      '.ks-suggest-scope{display:flex;flex-wrap:wrap;align-items:center;gap:6px;padding:2px 12px 8px;}',
      '.ks-suggest-scope-label{font-size:11px;font-weight:800;color:#64748b;text-transform:uppercase;letter-spacing:.04em;margin-right:2px;}',
      '.ks-suggest-chip{display:inline-flex;align-items:center;gap:4px;min-height:32px;padding:4px 12px;border:1px solid #d9dee5;border-radius:999px;background:#fff;color:#1f2933;font-size:13px;font-weight:700;line-height:1.2;text-decoration:none;cursor:pointer;}',
      '.ks-suggest-chip:hover{background:#f8fafc;border-color:#aeb7c1;color:#111827;}',
      '.ks-suggest-chip.is-active{background:#111827;border-color:#111827;color:#fff;}',
      '.ks-suggest-chip:focus-visible,.ks-suggest-all:focus-visible,.ks-suggest-note a:focus-visible{outline:3px solid #d80027;outline-offset:2px;}',
      '.ks-suggest-list{list-style:none;margin:0;padding:0;display:grid;gap:4px;}',
      '.ks-suggest-item{display:grid;grid-template-columns:58px minmax(0,1fr) auto;gap:12px;align-items:center;padding:10px 12px;border-radius:14px;text-decoration:none;color:#111827;}',
      '.ks-suggest-item.is-active,.ks-suggest-item:hover{background:#f8fafc;color:#111827;}',
      '.ks-suggest-thumb{width:58px;height:58px;border-radius:13px;background:#f4f6f8;display:flex;align-items:center;justify-content:center;overflow:hidden;}',
      '.ks-suggest-thumb img{max-width:100%;max-height:100%;object-fit:contain;display:block;}',
      '.ks-suggest-meta{min-width:0;display:grid;gap:4px;}',
      '.ks-suggest-title{font-size:13px;line-height:1.28;font-weight:800;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;}',
      '.ks-suggest-sub{font-size:11px;line-height:1.3;color:#5b6573;display:flex;gap:4px 8px;flex-wrap:wrap;align-items:center;}',
      '.ks-suggest-sub b{font-weight:900;color:#111827;}',
      '.ks-suggest-tag{padding:1px 8px;border-radius:999px;background:#fff3cd;color:#7a5b00;font-weight:800;}',
      '.ks-suggest-side{display:grid;justify-items:end;align-content:center;gap:4px;}',
      '.ks-suggest-price{font-size:15px;font-weight:900;color:var(--ks-price-normal,#000);white-space:nowrap;}',
      '.ks-suggest-price.ks-price-reserved{font-size:12px;font-weight:700;white-space:normal;text-align:right;max-width:120px;}',
      '.ks-suggest-badge{display:inline-block;padding:2px 8px;border-radius:999px;background:#eef1f4;color:#475569;font-size:11px;font-weight:800;line-height:1.4;white-space:nowrap;}',
      '.ks-suggest-badge.is-promo{background:#fde8ec;color:#b0001f;}',
      '.ks-suggest-badge.is-ok{background:#e4f5ea;color:#116533;}',
      '.ks-suggest-badge.is-low{background:#fff7ed;color:#b45309;}',
      '.ks-suggest-foot{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 14px;padding:10px 12px 6px;border-top:1px solid #edf1f5;margin-top:6px;font-size:12px;color:#5b6573;}',
      '.ks-suggest-all{display:inline-flex;align-items:center;justify-content:center;min-height:44px;padding:0 18px;border-radius:999px;background:#d80027;color:#fff;font-size:14px;font-weight:800;text-decoration:none;}',
      '.ks-suggest-all:hover{background:#b0001f;color:#fff;}',
      '.ks-suggest-note a{color:#b0001f;font-weight:800;text-decoration:underline;}',
      '.ks-suggest-empty{padding:14px;color:#475569;font-size:13px;display:grid;gap:4px;}',
      '.ks-suggest-empty strong{color:#111827;font-size:14px;}',
      '.ks-suggest-skel{display:grid;gap:4px;padding:0 4px 4px;}',
      '.ks-suggest-skel-row{display:grid;grid-template-columns:58px minmax(0,1fr);gap:12px;align-items:center;padding:8px 12px;}',
      '.ks-suggest-skel-thumb{width:58px;height:58px;border-radius:13px;background:#eef1f4;}',
      '.ks-suggest-skel-lines{display:grid;gap:8px;}',
      '.ks-suggest-skel-lines i{display:block;height:11px;border-radius:6px;background:#eef1f4;}',
      '.ks-suggest-skel-lines i+i{width:60%;}',
      '@media (prefers-reduced-motion:no-preference){.ks-suggest-skel-thumb,.ks-suggest-skel-lines i{animation:ksSuggestPulse 1.2s ease-in-out infinite;}@keyframes ksSuggestPulse{0%,100%{opacity:1}50%{opacity:.45}}}',
      '@media (max-width:767.98px){.ks-suggest-item{grid-template-columns:52px minmax(0,1fr) auto;gap:10px;padding:10px 8px;}.ks-suggest-thumb{width:52px;height:52px;}.ks-suggest-foot{display:grid;}.ks-suggest-all{width:100%;}}',
      '.ks-header-catalog-item.is-open>.sub-menu-container,.ks-header-catalog-item:focus-within>.sub-menu-container{transform:translateY(0)!important;opacity:1!important;visibility:visible!important;pointer-events:auto!important;}',
      '.ks-header-catalog-item.is-open>.item-link .icon{transform:rotate(180deg);color:var(--primary);}',
      '.ks-market135{margin:26px 0 34px;}',
      '.ks-market135 .ks-market-wrap{display:grid;grid-template-columns:280px minmax(0,1fr);gap:18px;align-items:stretch;}',
      '.ks-market135-panel{border-radius:18px;padding:18px;color:#fff;background:radial-gradient(circle at 0% 0%,rgba(239,68,68,.55),transparent 35%),linear-gradient(145deg,#111827 0%,#1f2937 55%,#5b1f2e 100%);box-shadow:0 18px 40px rgba(15,23,42,.14);}',
      '.ks-market135-kicker{display:block;margin-bottom:5px;text-transform:uppercase;letter-spacing:.08em;font-size:10px;font-weight:900;color:#fecaca;}',
      '.ks-market135-panel h3{margin:0 0 7px;font-size:22px;line-height:1.08;color:#fff;}',
      '.ks-market135-panel p{margin:0 0 14px;color:rgba(255,255,255,.76);font-size:12px;line-height:1.45;}',
      '.ks-market135-search{display:grid;grid-template-columns:minmax(0,1fr) auto;gap:8px;margin-bottom:10px;}',
      '.ks-market135-search input,.ks-market135-budget input,.ks-market135-sort select{border:0;border-radius:999px;min-height:39px;padding:0 13px;background:rgba(255,255,255,.96);color:#111827;font-size:12px;}',
      '.ks-market135-search button,.ks-market135-card .ks-market135-btn,.ks-market135-open{border:0;border-radius:999px;background:#ef4444;color:#fff;font-weight:900;min-height:38px;padding:0 14px;text-decoration:none;display:inline-flex;align-items:center;justify-content:center;font-size:12px;}',
      '.ks-market135-tools{display:grid;gap:9px;margin:10px 0;}',
      '.ks-market135-row{display:grid;grid-template-columns:1fr 1fr;gap:8px;}',
      '.ks-market135-checks{display:flex;gap:8px;flex-wrap:wrap;}',
      '.ks-market135-check{display:flex;gap:6px;align-items:center;font-size:11px;color:rgba(255,255,255,.86);}',
      '.ks-market135-check input{accent-color:#ef4444;}',
      '.ks-market135-chips{display:flex;gap:6px;flex-wrap:wrap;margin:11px 0;}',
      '.ks-market135-chips button{border:1px solid rgba(255,255,255,.15);background:rgba(255,255,255,.08);color:#fff;border-radius:999px;padding:6px 9px;font-size:11px;}',
      '.ks-market135-ai{margin-top:12px;padding:12px;border-radius:14px;background:rgba(255,255,255,.08);font-size:11px;line-height:1.45;color:rgba(255,255,255,.82);}',
      '.ks-market135-results{border-radius:18px;padding:16px;background:#fff;box-shadow:0 16px 36px rgba(15,23,42,.07);}',
      '.ks-market135-head{display:flex;align-items:flex-start;justify-content:space-between;gap:14px;margin-bottom:12px;}',
      '.ks-market135-head h4{margin:0;font-size:18px;}',
      '.ks-market135-count{font-size:11px;font-weight:900;color:#ef4444;text-transform:uppercase;white-space:nowrap;}',
      '.ks-market135-facets{display:flex;gap:7px;flex-wrap:wrap;margin-bottom:13px;}',
      '.ks-market135-facets button{border:1px solid #edf1f5;background:#f8fafc;border-radius:999px;padding:5px 9px;font-size:11px;font-weight:800;color:#475569;}',
      '.ks-market135-grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px;}',
      '.ks-market135-card{position:relative;display:grid;grid-template-rows:118px 18px minmax(44px,auto) 18px 28px;border:1px solid #edf1f5;border-radius:14px;padding:10px;background:#fff;min-width:0;}',
      '.ks-market135-media{height:118px;border-radius:11px;background:#f7f8fb;display:flex;align-items:center;justify-content:center;overflow:hidden;}',
      '.ks-market135-media img{max-width:100%;max-height:100%;object-fit:contain;display:block;}',
      '.ks-market135-card h5{margin:0;font-size:12px;line-height:1.23;display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden;text-transform:uppercase;}',
      '.ks-market135-card h5 a{color:#005aa7;text-decoration:none;}',
      '.ks-market135-meta{font-size:10px;color:#64748b;display:flex;gap:5px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;}',
      '.ks-market135-price{font-size:13px;font-weight:900;color:#ef4444;}',
      '.ks-market135-badges{position:absolute;top:7px;left:7px;display:flex;gap:4px;flex-wrap:wrap;}',
      '.ks-market135-badges span{background:#ef4444;color:#fff;border-radius:999px;font-size:9px;font-weight:900;padding:3px 5px;}',
      '.ks-market135-card .ks-market135-btn{min-height:28px;padding:0 10px;}',
      '.ks-market135-actions{display:flex;gap:7px;align-items:center;justify-content:space-between;}',
      '.ks-market135-compare{border:1px solid #edf1f5;background:#f8fafc;border-radius:999px;min-height:28px;padding:0 9px;font-size:11px;font-weight:800;color:#475569;}',
      '.ks-market135-reason{display:none;}',
      '@media (max-width:1199.98px){.ks-market135 .ks-market-wrap{grid-template-columns:1fr}.ks-market135-grid{grid-template-columns:repeat(3,minmax(0,1fr));}}',
      '@media (max-width:767.98px){.ks-market135-grid{grid-template-columns:repeat(2,minmax(0,1fr));}.ks-market135-row{grid-template-columns:1fr}.ks-market135-head{display:grid}.ks-suggest{left:-8px;right:-8px;}}',
      '@media (max-width:480px){.ks-market135-grid{grid-template-columns:1fr}.ks-market135-card{grid-template-rows:150px auto auto auto auto}.ks-market135-media{height:150px;}}'
    ].join('');
    (document.head || document.documentElement).appendChild(st);
  }

  function fetchJson(url, signal) {
    var options = { credentials: 'same-origin', headers: { 'X-Requested-With': 'XMLHttpRequest' } };
    if (signal) options.signal = signal;
    return fetch(url, options).then(function (r) {
      if (!r.ok) throw new Error('HTTP ' + r.status);
      return r.json();
    });
  }
  function fetchJsonTimed(url, timeoutMs, ctrl) {
    var done = false, timer = 0, signal = null;
    if (!ctrl && window.AbortController) ctrl = new AbortController();
    if (ctrl && ctrl.signal) signal = ctrl.signal;
    return new Promise(function (resolve, reject) {
      timer = window.setTimeout(function () {
        if (done) return;
        done = true;
        try { if (ctrl && ctrl.abort) ctrl.abort(); } catch (err) {}
        reject(new Error('timeout'));
      }, timeoutMs || SUGGEST_TIMEOUT_MS);
      fetchJson(url, signal).then(function (data) {
        if (done) return;
        done = true;
        window.clearTimeout(timer);
        resolve(data);
      }).catch(function (err) {
        if (done) return;
        done = true;
        window.clearTimeout(timer);
        reject(err);
      });
    });
  }
  function isSearchInput(input) {
    if (!input || input.disabled || input.type === 'hidden' || input.type === 'email' || input.type === 'password') return false;
    var raw = [input.id, input.name, input.placeholder, input.getAttribute('aria-label')].join(' ').toLowerCase();
    return /cerca|search|prodot|codic|ean|catalog/.test(raw);
  }
  function searchRoots() {
    return all(document, HEADER_SEARCH_ROOT).filter(function (root) { return !!inputFromRoot(root); });
  }
  function inputFromRoot(root) { return all(root, 'input[type="text"],input[type="search"],input:not([type])').filter(isSearchInput)[0] || null; }
  function selectFromRoot(root) { return q(root, 'select.dropdown_product_cat,select'); }
  // Solo i pulsanti di invio della ricerca: i chip e i collegamenti del pannello dei suggerimenti non lo sono (il pannello e dentro root).
  function buttonsFromRoot(root) {
    return all(root, 'button,.btn-submit-form,[role="button"].btn-submit-form,input[type="submit"]').filter(function (button) { return !button.closest('.ks-suggest'); });
  }
  function searchValue(root) {
    var input = inputFromRoot(root);
    return String(input && input.value || '').replace(/\s+/g, ' ').trim();
  }
  function selectedUrlParams(root) {
    var sel = selectFromRoot(root), params = {};
    if (!sel) return params;
    var val = String(sel.value || '').trim();
    if (!val) return params;
    try {
      var u = selectedCatalogBase(root);
      u.searchParams.forEach(function (v, k) { if (v) params[k] = v; });
    } catch (err) {}
    return params;
  }
  function selectedCatalogBase(root) {
    var sel = selectFromRoot(root);
    var safe = sel && safeSearchUrl(sel.value, '/articoli.aspx');
    return new URL(safe || '/articoli.aspx', window.location.href);
  }
  function buildSuggestUrl(root, query, limit, recent) {
    var u = new URL(SEARCH_ENDPOINT, window.location.href);
    var params = selectedUrlParams(root);
    Object.keys(params).forEach(function (k) { u.searchParams.set(k, params[k]); });
    u.searchParams.delete('q');
    if (query) u.searchParams.set('q', query);
    if (recent) {
      var ids = readMergedRecent();
      if (ids.length) u.searchParams.set('recent', ids.slice(0, 24).join(','));
    }
    u.searchParams.set('limit', String(limit || 10));
    u.searchParams.set('mode', 'marketplace');
    return u.toString();
  }
  function buildCatalogUrl(root) {
    var u = selectedCatalogBase(root);
    var params = selectedUrlParams(root);
    Object.keys(params).forEach(function (k) { u.searchParams.set(k, params[k]); });
    var val = searchValue(root);
    u.searchParams.delete('q');
    if (val) u.searchParams.set('q', val);
    return u;
  }
  function resizeSearchCategory(root) {
    var sel = selectFromRoot(root);
    if (!root || !sel) return;
    var text = '';
    try {
      text = sel.options && sel.selectedIndex >= 0 ? sel.options[sel.selectedIndex].text : '';
    } catch (err) {}
    text = String(text || 'Tutti i settori').replace(/\s+/g, ' ').trim();
    var px = Math.max(128, Math.min(260, 42 + (text.length * 7.4)));
    root.style.setProperty('--ks-search-category-width', Math.round(px) + 'px');
  }
  function looksLikeDirectCode(query) {
    var value = String(query || '').replace(/\s+/g, ' ').trim();
    if (!value || value.length < 3 || value.length > 48) return false;
    if (/^\d{8,14}$/.test(value)) return true;
    return /^[a-z0-9][a-z0-9._\-\/]{2,47}$/i.test(value);
  }
  function state(root) {
    if (!root.__ksSearch135) root.__ksSearch135 = {
      box: null, items: [], active: -1, generation: 0, intent: '', phase: 'closed',
      renderedGeneration: -1, timer: 0, ctrl: null, lookupCtrl: null,
      suggestPromise: null, submit: null, boundInput: null, boundSelect: null, composing: false
    };
    return root.__ksSearch135;
  }
  function searchIntent(root) {
    var select = selectFromRoot(root);
    return searchValue(root) + '\n' + String(select && select.value || '').trim();
  }
  function currentSearch(root, generation, intent) {
    var s = state(root), input = inputFromRoot(root);
    return s.generation === generation && searchIntent(root) === intent &&
      !!input && !input.disabled && (!s.boundInput || s.boundInput === input) &&
      document.documentElement.contains(root);
  }
  function safeSearchUrl(value, path) {
    if (typeof value !== 'string' || !value || /[\\\s\u0000-\u001f\u007f]/.test(value) ||
        value.indexOf('//') === 0 || /(?:^|\/)(?:\.|%2e){1,2}(?:\/|$)/i.test(value.split(/[?#]/)[0])) return '';
    try {
      var url = new URL(value, window.location.href);
      if (!/^https?:$/.test(url.protocol) || url.origin !== window.location.origin ||
          url.username || url.password || url.hash || url.pathname.toLowerCase() !== path) return '';
      if (path === '/articolo.aspx') {
        var ids = [], variants = [];
        url.searchParams.forEach(function (v, k) {
          if (k.toLowerCase() === 'id') ids.push(v);
          if (k.toLowerCase() === 'tcid') variants.push(v);
        });
        if (ids.length !== 1 || !/^[1-9]\d*$/.test(ids[0]) || Number(ids[0]) > 2147483647) return '';
        if (variants.length > 1 || (variants.length &&
            (!/^-?\d+$/.test(variants[0]) || Number(variants[0]) < -1 || Number(variants[0]) > 2147483647))) return '';
      }
      return url.toString();
    } catch (err) { return ''; }
  }
  function searchItems(data) {
    if (!data || data.ok !== true || !Array.isArray(data.suggestions)) return null;
    var items = data.suggestions.slice(0, 10);
    var valid = items.every(function (item) {
      if (!item || typeof item.id !== 'number' || !Number.isInteger(item.id) || item.id <= 0 ||
          typeof item.title !== 'string' || !item.title.trim()) return false;
      var url = safeSearchUrl(item.url, '/articolo.aspx');
      if (!url || Number(new URL(url).searchParams.get('id')) !== item.id) return false;
      if (Object.prototype.hasOwnProperty.call(item, 'TCId')) {
        var tc = new URL(url).searchParams.get('TCId');
        if (!Number.isInteger(item.TCId) || item.TCId === 0 || item.TCId < -1 ||
            item.TCId !== (tc === null ? -1 : Number(tc))) return false;
      }
      return true;
    });
    return valid ? items : null;
  }
  function abortSearch(ctrl) { try { if (ctrl && ctrl.abort) ctrl.abort(); } catch (err) {} }
  function newSearchController() { return window.AbortController ? new window.AbortController() : null; }
  function clearSearchSelection(root) {
    var s = state(root), input = inputFromRoot(root);
    s.items = [];
    s.active = -1;
    s.renderedGeneration = -1;
    if (input) input.removeAttribute('aria-activedescendant');
  }
  function invalidateSearch(root, keepNavigation) {
    var s = state(root), input = inputFromRoot(root);
    s.generation += 1;
    if (!keepNavigation) searchNavigationGeneration += 1;
    window.clearTimeout(s.timer);
    s.timer = 0;
    abortSearch(s.ctrl);
    abortSearch(s.lookupCtrl);
    s.ctrl = s.lookupCtrl = null;
    s.suggestPromise = s.submit = null;
    s.intent = searchIntent(root);
    s.phase = 'closed';
    clearSearchSelection(root);
    if (input) {
      input.setAttribute('aria-expanded', 'false');
      input.setAttribute('aria-busy', 'false');
    }
    if (s.box) {
      s.box.innerHTML = emptySearchList(s.box);
      s.box.classList.remove('is-open');
      s.box.setAttribute('aria-hidden', 'true');
      s.box.setAttribute('aria-busy', 'false');
    }
    return s.generation;
  }
  function emptySearchList(box) {
    return '<ul class="ks-suggest-list" role="listbox" id="' + esc(box.id + '-list') + '" aria-label="Prodotti suggeriti" hidden></ul>';
  }
  function ensureSuggest(root) {
    var s = state(root);
    if (s.box && s.box.parentNode) return s.box;
    root.classList.add('ks-search-host');
    var old = q(root, '.ks-search-suggest');
    var box = old || document.createElement('div');
    box.className = 'ks-suggest ks-search-suggest';
    if (!box.id) box.id = 'ks-header-search-popup-' + (++searchPopupSequence);
    box.setAttribute('aria-hidden', 'true');
    box.setAttribute('aria-live', 'polite');
    box.innerHTML = emptySearchList(box);
    if (!old) root.appendChild(box);
    box.addEventListener('mousedown', function (e) { e.preventDefault(); });
    box.addEventListener('pointerdown', function (e) {
      if (e.target.closest && e.target.closest('a')) e.preventDefault();
    });
    s.box = box;
    return box;
  }
  function showSuggest(root) {
    var b = ensureSuggest(root);
    b.classList.add('is-open');
    b.setAttribute('aria-hidden', 'false');
    var input = inputFromRoot(root);
    if (input) input.setAttribute('aria-expanded', state(root).items.length ? 'true' : 'false');
  }
  function hideSuggest(root, keepNavigation) {
    var s = state(root);
    if (s.phase !== 'closed' || s.timer || s.ctrl || s.lookupCtrl || s.submit) invalidateSearch(root, keepNavigation);
  }
  function setActive(root, idx) {
    var s = state(root), nodes = all(s.box, '.ks-suggest-item');
    if (s.phase !== 'results' || s.renderedGeneration !== s.generation ||
        !currentSearch(root, s.generation, s.intent) || !nodes.length) { clearSearchSelection(root); return; }
    if (idx < 0) idx = nodes.length - 1;
    if (idx >= nodes.length) idx = 0;
    s.active = idx;
    nodes.forEach(function (n, i) {
      n.classList.toggle('is-active', i === idx);
      n.setAttribute('aria-selected', i === idx ? 'true' : 'false');
    });
    var input = inputFromRoot(root);
    if (input) input.setAttribute('aria-activedescendant', nodes[idx].id);
    try { nodes[idx].scrollIntoView({ block: 'nearest' }); } catch (err) {}
  }
  function openActive(root, idx, generation) {
    var s = state(root), item = s.items[idx >= 0 ? idx : s.active];
    if (s.phase !== 'results' || s.renderedGeneration !== s.generation ||
        (generation !== undefined && generation !== s.generation) ||
        !currentSearch(root, s.generation, s.intent) || !item) return false;
    var url = safeSearchUrl(item.url, '/articolo.aspx');
    if (!url) return false;
    invalidateSearch(root);
    s.submit = { intent: s.intent, generation: s.generation, navigation: searchNavigationGeneration, finished: true };
    window.location.href = url;
    return true;
  }
  function priceText(value) { return value ? esc(value) : ''; }
  // Etichette leggibili del tipo di corrispondenza (il server restituisce codici tecnici come "exact-code").
  var MATCH_LABELS = { 'exact-code': 'Codice esatto', 'exact-ean': 'EAN esatto', 'prefix-code': 'Codice', 'prefix-ean': 'EAN' };
  function matchLabel(kind) { return MATCH_LABELS[String(kind || '')] || ''; }
  // Telefono dell'assistenza preso dalla pagina (nessun numero scritto nel codice).
  function supportPhone() {
    var link = q(document, 'a[href^="tel:"]');
    var href = link ? String(link.getAttribute('href') || '') : '';
    if (!/^tel:\+?[0-9][0-9 ().\-]{4,24}$/.test(href)) return null;
    return { tel: href.slice(4), text: txt(link) || href.slice(4) };
  }
  // Reparti reali: le opzioni del selettore dell'intestazione (valore = pagina del catalogo con st=N).
  function departmentOptions(root) {
    var sel = selectFromRoot(root), out = [];
    if (!sel || !sel.options) return out;
    for (var i = 0; i < sel.options.length; i++) {
      var option = sel.options[i], url = safeSearchUrl(String(option.value || ''), '/articoli.aspx'), label = txt(option), st = '';
      if (!url || !label) continue;
      var params = null;
      try { params = new URL(url).searchParams; st = params.get('st') || ''; } catch (err) { st = ''; }
      // Solo reparti (st=N): le voci di categoria o marca del selettore hanno anche ct, tp, gr, sg o mr.
      if (!/^[1-9]\d*$/.test(st) || ['ct', 'tp', 'gr', 'sg', 'mr'].some(function (k) { return params.has(k); })) continue;
      out.push({ label: label, value: String(option.value), url: url, key: label.toLowerCase() });
    }
    return out;
  }
  function scopeActive(root) {
    var sel = selectFromRoot(root);
    return !!(sel && /[?&]st=[1-9]/.test(String(sel.value || '')));
  }
  function catalogLinkHtml(root, label) {
    return '<a class="ks-suggest-catalog ks-suggest-all" href="' + esc(buildCatalogUrl(root).toString()) + '">' + esc(label) + '</a>';
  }
  // Restringe la ricerca a un reparto che compare davvero nei risultati; con un reparto attivo mostra come toglierlo.
  function scopeChipsHtml(root, items) {
    var sel = selectFromRoot(root);
    if (scopeActive(root)) {
      var current = sel && sel.selectedIndex >= 0 ? txt(sel.options[sel.selectedIndex]) : '';
      return current ? '<div class="ks-suggest-scope" role="group" aria-label="Reparto della ricerca"><span class="ks-suggest-scope-label">Reparto</span>' +
        '<button type="button" class="ks-suggest-chip is-active" data-ks-scope-reset="1">' + esc(current) + ' <span aria-hidden="true">\u00d7</span><span class="visually-hidden">: cerca in tutti i reparti</span></button></div>' : '';
    }
    var options = departmentOptions(root), byKey = {}, seen = {}, chips = [];
    if (options.length < 2) return '';
    options.forEach(function (o) { byKey[o.key] = o; });
    items.forEach(function (item) {
      var key = String(item && item.department || '').replace(/\s+/g, ' ').trim().toLowerCase();
      if (!key || seen[key] || !byKey[key]) return;
      seen[key] = 1;
      chips.push(byKey[key]);
    });
    if (chips.length < 2) return '';
    return '<div class="ks-suggest-scope" role="group" aria-label="Restringi la ricerca a un reparto"><span class="ks-suggest-scope-label">Reparto</span>' +
      chips.slice(0, 4).map(function (o) {
        return '<button type="button" class="ks-suggest-chip" data-ks-scope="' + esc(o.value) + '">' + esc(o.label) + '</button>';
      }).join('') + '</div>';
  }
  function badgesHtml(item) {
    var out = [];
    (Array.isArray(item && item.badges) ? item.badges : []).forEach(function (badge) {
      var label = String(badge || '');
      if (!label || label === 'Catalogo' || label === 'Budget ok' || out.length >= 2) return;
      out.push('<span class="ks-suggest-badge' + (label === 'Promo' ? ' is-promo' : (label === 'Disponibile' ? ' is-ok' : (label === 'Pochi pezzi' ? ' is-low' : ''))) + '">' + esc(label) + '</span>');
    });
    return out.join('');
  }
  function skeletonHtml(message, rows) {
    var html = '<div class="ks-suggest-empty ks-suggest-pending" role="status">' + esc(message) + '</div>';
    if (rows) {
      html += '<div class="ks-suggest-skel" aria-hidden="true">';
      for (var i = 0; i < rows; i++) html += '<div class="ks-suggest-skel-row"><span class="ks-suggest-skel-thumb"></span><span class="ks-suggest-skel-lines"><i></i><i></i></span></div>';
      html += '</div>';
    }
    return html;
  }
  function browseChipsHtml(root, label) {
    var options = departmentOptions(root);
    if (!options.length) return '';
    return '<div class="ks-suggest-scope" role="group" aria-label="' + esc(label) + '"><span class="ks-suggest-scope-label">' + esc(label) + '</span>' +
      options.slice(0, 12).map(function (o) {
        return '<a class="ks-suggest-chip ks-suggest-browse" href="' + esc(o.url) + '">' + esc(o.label) + '</a>';
      }).join('') + '</div>';
  }
  // Nessun prodotto: invece di un vicolo cieco, reparti reali, il catalogo e il telefono dell'assistenza.
  function zeroResultHtml(root, query) {
    var phone = supportPhone();
    return '<div class="ks-suggest-empty ks-suggest-zero" role="status"><strong>Nessun prodotto per \u00ab' + esc(query) + '\u00bb</strong>' +
      '<span>Controlla l\u2019ortografia o prova un termine pi\u00f9 generico: tipo di prodotto, marca o codice.</span></div>' +
      (scopeActive(root) ? scopeChipsHtml(root, []) : '') + browseChipsHtml(root, 'Sfoglia un reparto') +
      '<div class="ks-suggest-foot">' + catalogLinkHtml(root, 'Cerca \u00ab' + query + '\u00bb nel catalogo') +
      (phone ? '<span class="ks-suggest-note">Serve aiuto? <a href="tel:' + esc(phone.tel) + '">' + esc(phone.text) + '</a></span>' : '') + '</div>';
  }
  // Campo vuoto e nessun articolo recente: invita a cercare e mostra i reparti.
  function idleHtml(root) {
    return '<div class="ks-suggest-empty ks-suggest-idle" role="status"><strong>Cosa stai cercando?</strong>' +
      '<span>Scrivi almeno 2 caratteri: prodotto, marca, codice o EAN.</span></div>' +
      browseChipsHtml(root, 'Sfoglia un reparto') +
      '<div class="ks-suggest-foot">' + catalogLinkHtml(root, 'Vai al catalogo') + '</div>';
  }
  function navigateSuggestLink(root, anchor) {
    var s = state(root), generation = s.generation, intent = s.intent;
    if (!currentSearch(root, generation, intent)) return;
    var url = safeSearchUrl(String(anchor.getAttribute('href') || ''), '/articoli.aspx') || buildCatalogUrl(root).toString();
    invalidateSearch(root);
    window.location.href = url;
  }
  // Riporta il focus nel campo senza riaprire i suggerimenti (il gestore di focus del campo li aprirebbe di nuovo).
  function focusFieldQuietly(root) {
    var field = inputFromRoot(root), s = state(root);
    if (!field || document.activeElement === field) return;
    s.suppressFocusOpen = true;
    try { field.focus(); } finally { s.suppressFocusOpen = false; }
  }
  function bindSuggestLinks(root, box) {
    if (!box.__ksEscapeBound) {
      box.__ksEscapeBound = true;
      box.addEventListener('keydown', function (e) {
        if (e.key !== 'Escape') return;
        e.preventDefault();
        hideSuggest(root);
        focusFieldQuietly(root);
      });
    }
    all(box, '.ks-suggest-catalog').forEach(function (a) {
      a.addEventListener('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        navigateSuggestLink(root, a);
      });
    });
    all(box, '[data-ks-scope],[data-ks-scope-reset]').forEach(function (chip) {
      chip.addEventListener('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        var sel = selectFromRoot(root), target = -1, i;
        if (!sel) return;
        if (chip.hasAttribute('data-ks-scope-reset')) {
          for (i = 0; i < sel.options.length && target < 0; i++) if (!/[?&]st=[1-9]/.test(String(sel.options[i].value || ''))) target = i;
        } else {
          var wanted = chip.getAttribute('data-ks-scope');
          for (i = 0; i < sel.options.length && target < 0; i++) if (String(sel.options[i].value) === wanted) target = i;
        }
        if (target < 0) return;
        sel.selectedIndex = target;
        sel.dispatchEvent(new Event('change', { bubbles: true }));
        focusFieldQuietly(root);
      });
    });
  }
  function renderSuggestMessage(root, message, phase) {
    var s = state(root), box = ensureSuggest(root), input = inputFromRoot(root);
    clearSearchSelection(root);
    s.phase = phase || 'error';
    var pending = s.phase === 'pending', query = searchValue(root), html;
    box.setAttribute('aria-busy', pending ? 'true' : 'false');
    if (input) input.setAttribute('aria-busy', pending ? 'true' : 'false');
    if (pending) html = skeletonHtml(message, query.length >= 2 ? 3 : 0) + (query.length >= 2 ? '<div class="ks-suggest-foot">' + catalogLinkHtml(root, 'Vai al catalogo') + '</div>' : '');
    else if (s.phase === 'empty') html = query.length >= 2 ? zeroResultHtml(root, query) : idleHtml(root);
    else html = '<div class="ks-suggest-empty" role="status">' + esc(message) + '</div><div class="ks-suggest-foot">' + catalogLinkHtml(root, 'Vai al catalogo') + '</div>';
    box.innerHTML = html + emptySearchList(box);
    bindSuggestLinks(root, box);
    showSuggest(root);
  }
  function renderSuggest(root, data) {
    var s = state(root), box = ensureSuggest(root), items = searchItems(data);
    if (items === null) {
      renderSuggestMessage(root, 'Suggerimenti non disponibili ora. Premi Invio per cercare nel catalogo.', 'invalid');
      return false;
    }
    s.items = items;
    s.active = -1;
    if (!items.length) {
      renderSuggestMessage(root, '', 'empty');
      return true;
    }
    s.phase = 'results';
    s.renderedGeneration = s.generation;
    box.setAttribute('aria-busy', 'false');
    var input = inputFromRoot(root);
    if (input) input.setAttribute('aria-busy', 'false');
    var recent = !!(data && data.recent), query = searchValue(root);
    var head = recent ? 'Visti di recente' : 'Prodotti per \u00ab' + query + '\u00bb';
    var html = ['<div class="ks-suggest-head"><span class="ks-suggest-head-title">' + esc(head) + '</span></div>'];
    if (!recent) html.push(scopeChipsHtml(root, items));
    html.push('<ul class="ks-suggest-list" role="listbox" aria-label="Prodotti suggeriti" id="' + esc(box.id + '-list') + '">');
    items.forEach(function (item, i) {
      var img = item.image || item.image_fallback || item.imageUrl || '';
      var kind = String(item.matchKind || ''), label = matchLabel(kind), meta = [];
      if (item.brand) meta.push('<span><b>' + esc(item.brand) + '</b></span>');
      if (item.category) meta.push('<span>' + esc(item.category) + '</span>');
      if (item.code) meta.push('<span>Cod. ' + esc(item.code) + '</span>');
      if (item.ean && /ean/.test(kind)) meta.push('<span>EAN ' + esc(item.ean) + '</span>');
      if (label) meta.push('<span class="ks-suggest-tag">' + esc(label) + '</span>');
      html.push('<li role="presentation"><a class="ks-suggest-item" role="option" aria-selected="false" tabindex="-1" id="' + esc(box.id + '-option-' + i) + '" href="' + esc(safeSearchUrl(item.url, '/articolo.aspx')) + '" data-idx="' + i + '">' +
        '<span class="ks-suggest-thumb">' + (img ? '<img src="' + esc(img) + '" alt="" loading="lazy">' : '') + '</span>' +
        '<span class="ks-suggest-meta"><span class="ks-suggest-title">' + esc(item.title || '') + '</span><span class="ks-suggest-sub">' + meta.join('') + '</span></span>' +
        '<span class="ks-suggest-side"><span class="ks-suggest-price' + (item.priceReserved ? ' ks-price-reserved' : '') + '">' + priceText(item.price) + '</span>' + badgesHtml(item) + '</span></a></li>');
    });
    var catalog = safeSearchUrl(data && data.catalogUrl, '/articoli.aspx') || buildCatalogUrl(root).toString();
    var note = data && typeof data.displayLabel === 'string' ? data.displayLabel : '';
    html.push('</ul><div class="ks-suggest-foot"><a class="ks-suggest-catalog ks-suggest-all" href="' + esc(catalog) + '">' + (recent ? 'Vai al catalogo' : 'Vedi tutti i risultati') + '</a>' +
      (note ? '<span class="ks-suggest-note">' + esc(note) + '</span>' : '') + '</div>');
    box.innerHTML = html.join('');
    var generation = s.generation;
    all(box, '.ks-suggest-item').forEach(function (a) {
      a.addEventListener('mouseenter', function () {
        if (generation === s.generation) setActive(root, parseInt(a.getAttribute('data-idx') || '-1', 10));
      });
      a.addEventListener('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        openActive(root, parseInt(a.getAttribute('data-idx'), 10), generation);
      });
    });
    bindSuggestLinks(root, box);
    showSuggest(root);
    return true;
  }
  function pendingMessage(root) { return searchValue(root).length >= 2 ? 'Cerco i prodotti\u2026' : 'Carico i suggerimenti\u2026'; }
  function requestSuggest(root, forceRecent, generation) {
    var s = state(root);
    if (generation === undefined) generation = invalidateSearch(root);
    var intent = s.intent;
    if (!currentSearch(root, generation, intent)) return Promise.resolve(false);
    window.clearTimeout(s.timer);
    s.timer = 0;
    var query = searchValue(root), recent = forceRecent || query.length < 2;
    renderSuggestMessage(root, pendingMessage(root), 'pending');
    s.ctrl = newSearchController();
    s.suggestPromise = fetchJsonTimed(buildSuggestUrl(root, query, recent ? 8 : 10, recent), SUGGEST_TIMEOUT_MS, s.ctrl).then(function (data) {
      if (!currentSearch(root, generation, intent)) return false;
      s.ctrl = null;
      return renderSuggest(root, data);
    }).catch(function (err) {
      if (!currentSearch(root, generation, intent)) return false;
      s.ctrl = null;
      var timeout = err && err.message === 'timeout';
      renderSuggestMessage(root, timeout ? 'Ricerca non completata in tempo. Premi Invio per cercare nel catalogo.' :
        'Suggerimenti non disponibili ora. Premi Invio per cercare nel catalogo.', timeout ? 'timeout' : 'error');
      return false;
    });
    return s.suggestPromise;
  }
  function readRank(key) {
    try { return JSON.parse(sessionStorage.getItem(RANK_PREFIX + key) || 'null'); } catch (err) { return null; }
  }
  function resolveSearch(root) {
    var s = state(root), intent = searchIntent(root), previous = s.submit;
    if (previous && previous.intent === intent && previous.generation === s.generation &&
        previous.navigation === searchNavigationGeneration) return previous.promise;
    var generation = invalidateSearch(root), navigation = searchNavigationGeneration;
    var fallback = buildCatalogUrl(root).toString(), query = searchValue(root);
    var submission = { intent: s.intent, generation: generation, navigation: navigation, finished: false, promise: null };
    s.submit = submission;
    function navigate(url) {
      if (s.submit !== submission || submission.finished || navigation !== searchNavigationGeneration ||
          !currentSearch(root, generation, intent)) return;
      submission.finished = true;
      s.lookupCtrl = null;
      window.location.href = url;
    }
    if (!query || !looksLikeDirectCode(query)) {
      navigate(fallback);
      return;
    }
    s.lookupCtrl = newSearchController();
    submission.promise = fetchJsonTimed(buildSuggestUrl(root, query, 3, false), SUBMIT_LOOKUP_TIMEOUT_MS, s.lookupCtrl).then(function (data) {
      var items = searchItems(data), target = fallback;
      if (items !== null) {
        var strong = data.strong, direct = strong && strong.canRedirect === true && safeSearchUrl(strong.redirectUrl, '/articolo.aspx');
        if (direct && items.some(function (item) { return safeSearchUrl(item.url, '/articolo.aspx') === direct; })) target = direct;
        else target = safeSearchUrl(data.catalogUrl, '/articoli.aspx') || fallback;
      }
      navigate(target);
    }).catch(function () { navigate(fallback); });
    return submission.promise;
  }
  function queueSearch(root, recent) {
    var generation = invalidateSearch(root), s = state(root);
    renderSuggestMessage(root, pendingMessage(root), 'pending');
    s.timer = window.setTimeout(function () { requestSuggest(root, recent, generation); }, 220);
  }
  function moveSearchSelection(root, step) {
    var s = state(root);
    if (s.phase === 'results') { setActive(root, s.active < 0 ? (step > 0 ? 0 : -1) : s.active + step); return; }
    if (s.phase !== 'closed' && s.phase !== 'pending') return;
    var promise = s.suggestPromise || requestSuggest(root, searchValue(root).length < 2, s.timer ? s.generation : undefined);
    var generation = s.generation, intent = s.intent;
    promise.then(function (valid) {
      if (valid && currentSearch(root, generation, intent) && s.phase === 'results') {
        setActive(root, s.active < 0 ? (step > 0 ? 0 : -1) : s.active + step);
      }
    });
  }
  function bindHeaderSearch() {
    ensureStepStyle();
    searchRoots().forEach(function (root) {
      root.setAttribute(BOUND_ATTR, '135');
      ensureSuggest(root);
      var s = state(root), input = inputFromRoot(root);
      if (input) input.setAttribute('aria-controls', s.box.id + '-list');
      resizeSearchCategory(root);
      var select = selectFromRoot(root);
      if (s.boundSelect !== select) {
        if (s.boundSelect) invalidateSearch(root);
        s.boundSelect = select;
        if (select) select.addEventListener('change', function () {
          if (selectFromRoot(root) !== select) return;
          resizeSearchCategory(root);
          if (searchValue(root) || document.activeElement === inputFromRoot(root)) queueSearch(root, false);
          else invalidateSearch(root);
        });
      }
      if (input && s.boundInput !== input) {
        if (s.boundInput) invalidateSearch(root);
        s.boundInput = input;
        input.setAttribute('autocomplete', 'off');
        input.setAttribute('role', 'combobox');
        input.setAttribute('aria-haspopup', 'listbox');
        input.setAttribute('aria-autocomplete', 'list');
        input.setAttribute('aria-controls', s.box.id + '-list');
        input.setAttribute('aria-expanded', 'false');
        input.addEventListener('focus', function () { if (!s.suppressFocusOpen && inputFromRoot(root) === input) queueSearch(root, true); });
        input.addEventListener('input', function (e) {
          if (inputFromRoot(root) !== input) return;
          if (s.composing || e.isComposing) invalidateSearch(root);
          else queueSearch(root, false);
        });
        input.addEventListener('compositionstart', function () { s.composing = true; invalidateSearch(root); });
        input.addEventListener('compositionend', function () { s.composing = false; queueSearch(root, false); });
        input.addEventListener('blur', function (e) {
          // Moving to the same search button must not turn Enter + click into two lookups.
          if (s.submit && e.relatedTarget && buttonsFromRoot(root).indexOf(e.relatedTarget) >= 0) return;
          // Tab verso il pulsante Cerca, il reparto o le azioni del pannello: il pannello resta aperto (chiude focusin fuori dalla ricerca).
          if (e.relatedTarget && root.contains(e.relatedTarget)) return;
          hideSuggest(root);
        });
        input.addEventListener('keydown', function (e) {
          if (inputFromRoot(root) !== input || e.isComposing || s.composing || e.keyCode === 229) return;
          var open = s.box && s.box.classList.contains('is-open');
          if (e.key === 'ArrowDown') {
            e.preventDefault();
            moveSearchSelection(root, 1);
            return;
          }
          if (e.key === 'ArrowUp') {
            e.preventDefault();
            moveSearchSelection(root, -1);
            return;
          }
          if (e.key === 'Escape') { e.preventDefault(); hideSuggest(root); return; }
          if (e.key === 'Enter') {
            e.preventDefault();
            e.stopPropagation();
            if (!(open && s.active >= 0 && openActive(root, s.active))) resolveSearch(root);
          }
        }, true);
      }
      buttonsFromRoot(root).forEach(function (button) {
        if (button.__ksHeaderSearchRoot === root) return;
        button.__ksHeaderSearchRoot = root;
        button.addEventListener('click', function (e) {
          e.preventDefault();
          e.stopPropagation();
          resolveSearch(root);
        }, true);
      });
    });
  }
  function bindGlobalSubmitGuard() {
    if (document.__ksSearchSubmitGuard135) return;
    document.__ksSearchSubmitGuard135 = true;
    document.addEventListener('submit', function (e) {
      var target = e.target;
      var active = document.activeElement;
      var submitter = e.submitter || null;
      var root = submitter && submitter.closest ? submitter.closest(HEADER_SEARCH_ROOT) : null;
      if (submitter && !root) return;
      if (!root && active && active.closest) root = active.closest(HEADER_SEARCH_ROOT);
      if (!root && target && target.matches && target.matches(HEADER_SEARCH_ROOT)) root = target;
      if (!root || !inputFromRoot(root)) return;
      var form = inputFromRoot(root).form || root.closest('form');
      if (target !== form && target !== root) return;
      e.preventDefault();
      e.stopPropagation();
      resolveSearch(root);
    }, true);
    function closeOutside(e) {
      searchRoots().forEach(function (root) {
        if (!root.contains(e.target)) hideSuggest(root, true);
      });
    }
    document.addEventListener('pointerdown', closeOutside, true);
    document.addEventListener('mousedown', closeOutside, true);
    document.addEventListener('click', closeOutside);
    document.addEventListener('focusin', closeOutside);
  }

  function bindCatalogNavigation() {
    var desktopItems = all(document, '.ks-header-catalog-item');
    desktopItems.forEach(function (item) {
      if (item.getAttribute('data-ks-catalog-bound') === '1') return;
      item.setAttribute('data-ks-catalog-bound', '1');
      var trigger = q(item, ':scope > .item-link') || q(item, '.item-link');
      var panel = q(item, ':scope > .sub-menu-container') || q(item, '.sub-menu-container');
      if (!trigger || !panel) return;
      trigger.setAttribute('aria-haspopup', 'true');
      trigger.setAttribute('aria-expanded', 'false');
      function setOpen(open) {
        item.classList.toggle('is-open', open);
        trigger.setAttribute('aria-expanded', open ? 'true' : 'false');
      }
      item.addEventListener('mouseenter', function () {
        desktopItems.forEach(function (other) { if (other !== item) other.classList.remove('is-open'); });
        setOpen(true);
      });
      trigger.addEventListener('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        desktopItems.forEach(function (other) { if (other !== item) other.classList.remove('is-open'); });
        setOpen(true);
      }, true);
      item.addEventListener('mouseleave', function () { setOpen(false); });
    });

    if (!document.__ksCatalogCloseBound135) {
      document.__ksCatalogCloseBound135 = true;
      document.addEventListener('click', function (e) {
        if (e.target && e.target.closest && e.target.closest('.ks-header-catalog-item')) return;
        all(document, '.ks-header-catalog-item').forEach(function (item) {
          item.classList.remove('is-open');
          var trigger = q(item, ':scope > .item-link') || q(item, '.item-link');
          if (trigger) trigger.setAttribute('aria-expanded', 'false');
        });
      });
    }
  }
  // SITE-PERF-2B: pannelli del menu Catalogo del computer da catalog-menu.ashx (una volta, poi dalla cache del browser).
  // Solo da 1200 px (sotto il menu del computer non si vede): in quiete dopo il caricamento o al primo passaggio sul menu.
  // Le voci dei settori sono gia nella pagina, quindi il menu resta utilizzabile anche prima dell'arrivo o se fallisce.
  function bindDesktopMegaMenuLoader() {
    var host = document.getElementById('ksDesktopCategoryMenu');
    if (!host || host.__ksMenuLoaderBound || !window.fetch || !window.matchMedia) return;
    var src = host.getAttribute('data-ks-menu-src');
    if (!src) return;
    host.__ksMenuLoaderBound = true;
    var wide = window.matchMedia('(min-width: 1200px)');
    var state = 0;
    function setPath(link, current) {
      link.setAttribute('data-ks-current-path', current ? 'current' : 'ancestor');
      if (current) link.setAttribute('aria-current', 'location');
    }
    function markPath() {
      var sector = host.getAttribute('data-ks-scope-sector'), category = host.getAttribute('data-ks-scope-category');
      var tipology = host.getAttribute('data-ks-scope-tipology');
      if (!/^\d+$/.test(sector || '') || !/^\d+$/.test(category || '')) return;
      var item = q(host, '.ks-header-catalog-sector[data-sector-id="' + sector + '"]');
      var link = item && q(item, ':scope > .ks-header-sector-panel a[data-ks-category-id="' + category + '"]');
      if (!link) return;
      var hasTipology = /^\d+$/.test(tipology || '');
      setPath(link, !hasTipology);
      if (!hasTipology) return;
      var block = link.closest('.ks-header-catalog-category-block');
      var tip = block && q(block, 'a[data-ks-tipology-id="' + tipology + '"]');
      if (tip) setPath(tip, true);
    }
    function insert(html) {
      var tpl = document.createElement('template');
      tpl.innerHTML = html;
      all(tpl.content, '.ks-header-sector-panel[data-sector-id]').forEach(function (panel) {
        var id = panel.getAttribute('data-sector-id');
        if (!/^\d+$/.test(id || '')) return;
        var item = q(host, '.ks-header-catalog-sector[data-sector-id="' + id + '"]');
        if (item && !q(item, ':scope > .ks-header-sector-panel')) item.appendChild(panel);
      });
      markPath();
      host.setAttribute('data-ks-menu-loaded', '1');
    }
    function load() {
      if (state !== 0 || !wide.matches) return;
      state = 1;
      window.fetch(src, { credentials: 'same-origin' }).then(function (response) {
        if (!response.ok) throw new Error('menu ' + response.status);
        return response.text();
      }).then(function (html) { insert(html); state = 2; }, function () { state = 0; });
    }
    function schedule() {
      if (!wide.matches) return;
      if (window.requestIdleCallback) window.requestIdleCallback(load, { timeout: 3000 });
      else window.setTimeout(load, 1200);
    }
    var item = host.closest('.ks-header-catalog-item');
    if (item) {
      item.addEventListener('mouseenter', load);
      item.addEventListener('focusin', load);
    }
    if (wide.addEventListener) wide.addEventListener('change', schedule);
    else if (wide.addListener) wide.addListener(schedule);
    if (document.readyState === 'complete') schedule();
    else window.addEventListener('load', schedule);
  }
  // SITE-PERF-2B3: below 1200 px the whole phone catalog tree comes from catalog-menu.ashx?m=1 (cacheable, own version),
  // when idle or when the drawer opens. STOREFRONT-PHONE-MENU-1A: it waits, parsed, outside the page and enters it only when
  // the drawer opens (most pages never open it). It replaces the sector links in one step, only if it is a valid tree; the
  // current path is marked with the same rule as the server (MobilePathState); then the panels are bound. On failure the links stay.
  function bindMobileMenuLoader() {
    var drawer = document.getElementById('mobileMenu');
    var root = drawer && q(drawer, '#ks-mobile-catalog-root');
    var list = root && q(root, ':scope > ul[data-ks-menu-src]');
    if (!list || root.__ksMenuLoaderBound || !window.fetch || !window.matchMedia) return;
    var src = list.getAttribute('data-ks-menu-src');
    if (!src) return;
    root.__ksMenuLoaderBound = true;
    var narrow = window.matchMedia('(max-width: 1199px)');
    var state = 0;   // 0 to ask, 1 on its way, 2 ready outside the page, 3 in the page
    var ready = null, opened = false, touching = false;
    var scope = { s: list.getAttribute('data-ks-scope-sector'), c: list.getAttribute('data-ks-scope-category'),
      t: list.getAttribute('data-ks-scope-tipology') };
    function num(v) { return /^\d+$/.test(v || '') ? v : null; }
    function pathState(key) {
      var p = String(key || '').split(':'), s = num(scope.s), c = num(scope.c), t = num(scope.t);
      if (p.length !== 4 || !s) return '';
      var onPath = false, atEnd = false;
      if (p[0] === 's') { onPath = p[1] === s; atEnd = !c; }
      else if (p[0] === 'c') { onPath = !!c && p[1] === c && p[2] === s; atEnd = !t; }
      else if (p[0] === 't') { onPath = !!c && !!t && p[1] === t && p[2] === c; atEnd = true; }
      if (!onPath) return '';
      if (p[3] === 'branch') return 'ancestor';
      return atEnd ? 'current' : '';
    }
    function markPath(tree) {
      all(tree, '[data-ks-path]').forEach(function (node) {
        var st = pathState(node.getAttribute('data-ks-path'));
        if (!st) return;
        node.setAttribute('data-ks-current-path', st);
        if (st === 'current') node.setAttribute('aria-current', 'location');
      });
    }
    function apply() {
      // Arrived with the drawer open and a finger or the focus on the list: nothing moves, used at the next opening.
      if (drawer.classList.contains('show') && (touching || root.contains(document.activeElement))) return;
      if (!ready || !list.parentNode) return;
      var tree = ready;
      ready = null;
      markPath(tree);
      list.parentNode.replaceChild(tree, list);
      root.setAttribute('data-ks-menu-loaded', '1');
      state = 3;
      bindMobileCatalogPanels();
    }
    function load() {
      if (state !== 0 || !narrow.matches) return;
      state = 1;
      window.fetch(src, { credentials: 'same-origin' }).then(function (response) {
        if (!response.ok) throw new Error('menu ' + response.status);
        return response.text();
      }).then(function (html) {
        try {
          var tpl = document.createElement('template');
          tpl.innerHTML = html;
          var tree = tpl.content.firstElementChild;
          if (!tree || tree.nextElementSibling || !tree.matches('ul.ks-mobile-catalog-list[data-ks-mobile-tree]') ||
              !q(tree, ':scope > li.ks-mobile-sector-item')) { state = 0; return; }
          ready = tree;
          state = 2;
          if (opened) apply();
        } catch (err) { state = 0; }
      }, function () { state = 0; });
    }
    function schedule() {
      if (!narrow.matches) return;
      if (window.requestIdleCallback) window.requestIdleCallback(load, { timeout: 3000 });
      else window.setTimeout(load, 1200);
    }
    drawer.addEventListener('show.bs.offcanvas', function () {
      opened = true;
      if (state === 2) apply(); else load();
    });
    drawer.addEventListener('hide.bs.offcanvas', function () { opened = false; });
    root.addEventListener('pointerdown', function () { touching = true; });
    ['pointerup', 'pointercancel'].forEach(function (name) {
      document.addEventListener(name, function () { if (touching) window.setTimeout(function () { touching = false; }, 300); });
    });
    if (narrow.addEventListener) narrow.addEventListener('change', schedule);
    else if (narrow.addListener) narrow.addListener(schedule);
    if (document.readyState === 'complete') schedule();
    else window.addEventListener('load', schedule);
  }
  function bindMobileCatalogPanels() {
    var drawer = document.getElementById('mobileMenu');
    if (!drawer || drawer.__ksPanelsBound || !window.bootstrap || !bootstrap.Collapse) return;
    if (!window.matchMedia || !window.matchMedia('(max-width: 1199px)').matches) return;
    var root = q(drawer, '#ks-mobile-catalog-root'), body = q(drawer, '.mb-body');
    // SITE-PERF-2B3: the page carries only the sector links; the panels are bound once, after the whole tree has arrived.
    var lazyList = root && q(root, ':scope > ul[data-ks-menu-src]');
    if (lazyList && root.getAttribute('data-ks-menu-loaded') !== '1') return;
    var toolbar = q(drawer, '.ks-mobile-catalog-toolbar');
    var back = q(toolbar, '.ks-mobile-catalog-back'), title = q(toolbar, '.ks-mobile-catalog-title');
    if (!root || !body || !toolbar || !back || !title) return;
    var records = Object.create(null), nodes = [root].concat(all(root, '.collapse'));
    var current, pending = null, busy = false, returning = false, reopenFocus = null;
    var stage = document.createElement('div');
    stage.className = 'ks-mobile-catalog-stage';
    // Capture ancestry before moving the existing panels; never clone the tree.
    for (var i = 0; i < nodes.length; i++) {
      var panel = nodes[i], trigger = panel.parentNode.querySelector(':scope > button[data-bs-toggle="collapse"]');
      var parent = trigger && trigger.closest('.collapse');
      if (!panel.id || records[panel.id] || !trigger || (panel !== root && !parent)) return;
      var label = q(trigger, '.ks-mobile-nav-label') || q(trigger, 'span');
      records[panel.id] = { panel: panel, trigger: trigger, parentId: parent ? parent.id : null,
        title: panel === root ? 'Catalogo' : txt(label), scroll: 0, focus: null,
        origin: panel.parentNode, sibling: panel.nextSibling };
    }
    current = records[root.id];
    function api(record) { return bootstrap.Collapse.getOrCreateInstance(record.panel, { toggle: false }); }
    function focus(node) {
      if (!node || !drawer.classList.contains('show')) return;
      try { node.focus({ preventScroll: true }); } catch (err) { node.focus(); }
    }
    function paint() {
      nodes.forEach(function (panel) {
        panel.hidden = panel !== current.panel;
        panel.setAttribute('aria-hidden', panel === current.panel ? 'false' : 'true');
      });
      var parent = records[current.parentId];
      back.hidden = !parent;
      // Never disabled while a level changes (the click checks "busy"): a disabled button cannot take the focus and it was lost.
      back.setAttribute('aria-label', parent ? 'Torna a ' + parent.title : 'Torna ai settori');
      title.textContent = parent && parent.parentId ? parent.title + ' / ' + current.title : current.title;
      // STOREFRONT-PHONE-MENU-1A: Home, Contatti, currency and language only at the first level.
      drawer.classList.toggle('ks-mobile-sublevel', !!parent);
    }
    function restore() {
      window.requestAnimationFrame(function () {
        focus(current.focus || (current.parentId ? back : title));
        body.scrollTop = current.scroll;
      });
    }
    function fallback() {
      drawer.classList.remove('ks-mobile-panels-ready', 'ks-mobile-sublevel');
      toolbar.hidden = true;
      nodes.slice().reverse().forEach(function (panel) {
        var record = records[panel.id];
        panel.hidden = false;
        panel.removeAttribute('aria-hidden');
        record.origin.insertBefore(panel, record.sibling && record.sibling.parentNode === record.origin ? record.sibling : null);
      });
      if (stage.parentNode) stage.parentNode.removeChild(stage);
      drawer.__ksPanelsBound = 'fallback';
      try { api(records[root.id]).show(); } catch (err) { /* Existing tree remains readable; Bootstrap may be unavailable. */ }
    }
    try {
      root.parentNode.insertBefore(stage, root);
      nodes.forEach(function (panel) { stage.appendChild(panel); });
      api(current);
      drawer.classList.add('ks-mobile-panels-ready');
      toolbar.hidden = false;
      paint();
    } catch (err) { fallback(); return; }
    drawer.__ksPanelsBound = true;
    stage.addEventListener('show.bs.collapse', function (event) {
      if (drawer.__ksPanelsBound !== true) return;
      var next = records[event.target.id];
      if (!next || event.target !== next.panel || next === current || event.defaultPrevented) return;
      if (busy || (!returning && next.parentId !== current.panel.id)) { event.preventDefault(); return; }
      current.scroll = body.scrollTop;
      if (!returning) current.focus = next.trigger;
      pending = { next: next, previous: current, restore: returning };
      busy = true;
      returning = false;
      // Leave the old level visible until Bootstrap confirms the new one.
      Promise.resolve().then(function () {
        if (event.defaultPrevented && pending && pending.next === next) {
          pending = null; busy = false;
        }
      });
    });
    stage.addEventListener('shown.bs.collapse', function (event) {
      if (!pending || event.target !== pending.next.panel) return;
      var transition = pending;
      current = transition.next;
      if (!transition.restore) { current.scroll = 0; current.focus = null; }
      api(transition.previous).hide();
      if (transition.previous.panel.classList.contains('show')) { pending = null; fallback(); return; }
      paint();
      restore();
    });
    stage.addEventListener('hidden.bs.collapse', function (event) {
      if (!pending || event.target !== pending.previous.panel) return;
      pending = null; busy = false;
    });
    back.addEventListener('click', function () {
      var parent = records[current.parentId];
      if (!parent || busy || drawer.__ksPanelsBound !== true) return;
      current.scroll = body.scrollTop;
      returning = true;
      api(parent).show();
    });
    drawer.addEventListener('hide.bs.offcanvas', function (event) {
      if (event.target !== drawer || drawer.__ksPanelsBound !== true) return;
      current.scroll = body.scrollTop;
      reopenFocus = drawer.contains(document.activeElement) ? document.activeElement : null;
    });
    drawer.addEventListener('shown.bs.offcanvas', function (event) {
      if (event.target !== drawer || drawer.__ksPanelsBound !== true) return;
      window.requestAnimationFrame(function () {
        focus(reopenFocus && !reopenFocus.closest('[hidden]') ? reopenFocus : (current.focus || (current.parentId ? back : title)));
        body.scrollTop = current.scroll;
      });
    });
  }
  function applyRankingOnCatalog() {
    if (!pathIsCatalog()) return;
    var params = new URLSearchParams(window.location.search || ''), key = params.get('ksrk') || '', cached = readRank(key);
    if (!cached || !cached.ids || !cached.ids.length) return;
    var links = all(document, 'a[href*="articolo.aspx?id="]'), cards = [], seen = Object.create(null);
    links.forEach(function (a) {
      if (a.closest('header,footer,.ks-suggest')) return;
      var id = parseArticleId(a.getAttribute('href'));
      if (!id || seen[id]) return;
      var node = a.closest('.card-product,.product-item,.col,.grid-item,li,.swiper-slide,article') || a;
      if (node && node.parentNode) { seen[id] = 1; cards.push({ id: id, node: node, parent: node.parentNode }); }
    });
    if (!cards.length) return;
    var container = cards[0].parent, best = 0;
    cards.forEach(function (c) {
      var count = cards.filter(function (x) { return x.parent === c.parent; }).length;
      if (count > best) { best = count; container = c.parent; }
    });
    var map = Object.create(null);
    cards.forEach(function (c) { if (c.parent === container) map[c.id] = c.node; });
    cached.ids.forEach(function (id) { if (map[id]) container.appendChild(map[id]); });
  }

  function initHomeMarketplace() {
    return;
  }

  function boot() {
    if (pathIsArticle()) updateRecent(detectArticleId());
    if (pathIsHome() && document.body) document.body.classList.add('ks-page-home');
    bindHeaderSearch();
    bindGlobalSubmitGuard();
    bindCatalogNavigation();
    bindDesktopMegaMenuLoader();
    bindMobileMenuLoader();
    bindMobileCatalogPanels();
    applyRankingOnCatalog();
    initHomeMarketplace();
  }

  window.KSRecent = { read: readMergedRecent, push: updateRecent };
  window.KSMarketplaceSearch = { endpoint: SEARCH_ENDPOINT, refresh: function () { bindHeaderSearch(); initHomeMarketplace(); } };
  onReady(boot);
  window.setTimeout(function () { try { bindHeaderSearch(); bindCatalogNavigation(); bindDesktopMegaMenuLoader(); bindMobileMenuLoader(); bindMobileCatalogPanels(); initHomeMarketplace(); } catch (err) {} }, 700);
  if (window.matchMedia) {
    var mobileCatalogViewport = window.matchMedia('(max-width: 1199px)');
    if (mobileCatalogViewport.addEventListener) mobileCatalogViewport.addEventListener('change', bindMobileCatalogPanels);
  }
})();
