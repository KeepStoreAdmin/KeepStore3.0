/* KeepStore MiniCart: native cart-set plus a verified, server-backed snapshot. */
(function () {
  'use strict';

  var canvas;
  var nativeForm;
  var status;
  var busy = false;
  var blocked = false;
  var generation = 0;
  var controller = null;
  var lockedControls = [];
  // SIDECART-QTY-STEPPER-1B: i passi "-"/"+" sono type=button senza form, quindi vanno nominati qui per essere bloccati.
  var lockSelector = 'button[form="ksNativeCartForm"],[data-ks-mini-quantity-input],[data-ks-mini-step]';

  function quantity(value) {
    var text = String(value == null ? '' : value).trim();
    if (!/^[0-9]{1,4}$/.test(text)) return null;
    var number = Number(text);
    return number >= 1 && number <= 9999 ? number : null;
  }

  function identity(value, variant) {
    var text = String(value == null ? '' : value);
    if (variant && text === '-1') return text;
    if (!/^[1-9][0-9]*$/.test(text) || Number(text) > 2147483647) return null;
    return String(Number(text));
  }

  function showStatus(state, message) {
    if (!status) return;
    status.hidden = false;
    status.setAttribute('data-state', state);
    status.setAttribute('role', state === 'error' ? 'alert' : 'status');
    status.setAttribute('aria-live', state === 'error' ? 'assertive' : 'polite');
    status.textContent = message;
  }

  function lockControls() {
    var controls = canvas.querySelectorAll(lockSelector);
    Array.prototype.forEach.call(controls, function (control) {
      lockedControls.push({ node: control, disabled: control.disabled });
      control.disabled = true;
    });
    canvas.setAttribute('aria-busy', 'true');
  }

  function unlockControls() {
    lockedControls.forEach(function (original) {
      if (original.node.isConnected) original.node.disabled = original.disabled;
    });
    lockedControls = [];
    canvas.removeAttribute('aria-busy');
    if (blocked) {
      Array.prototype.forEach.call(canvas.querySelectorAll(lockSelector), function (control) {
        control.disabled = true;
      });
    }
  }

  // Un contenuto del cassetto ricreato da fuori (aggiunta da una scheda) durante l'invio o dopo un esito incerto arriva
  // con i controlli attivi: si bloccano anche quelli, ricordando lo stato d'origine per lo sblocco. Lo snapshot di questo
  // script arriva qui dopo busy = false (microtask), quindi non viene toccato.
  function lockReplacedControls() {
    if (!busy && !blocked) return;
    Array.prototype.forEach.call(canvas.querySelectorAll(lockSelector), function (control) {
      if (busy && !lockedControls.some(function (item) { return item.node === control; })) {
        lockedControls.push({ node: control, disabled: control.disabled });
      }
      control.disabled = true;
    });
    if (busy) canvas.setAttribute('aria-busy', 'true');
  }

  function sameOriginEndpoint(raw, filename) {
    try {
      var endpoint = new window.URL(raw, window.location.href);
      if (endpoint.origin !== window.location.origin || endpoint.search || endpoint.hash ||
          endpoint.username || endpoint.password ||
          endpoint.pathname.substring(endpoint.pathname.lastIndexOf('/') + 1).toLowerCase() !== filename) return null;
      return endpoint.href;
    } catch (ignore) { return null; }
  }

  function configuration() {
    var reconcile = document.getElementById('ksCartStateReconcile');
    var post = sameOriginEndpoint(nativeForm.getAttribute('action'), 'cart_add.aspx');
    var get = reconcile && sameOriginEndpoint(reconcile.getAttribute('data-ks-cart-state-endpoint'), 'cart_state_async.aspx');
    var csrfFields = nativeForm.querySelectorAll('input[name="csrfToken"]');
    if (!post || !get || nativeForm.method.toLowerCase() !== 'post' ||
        csrfFields.length !== 1 || !csrfFields[0].value) return null;
    var returnField = nativeForm.querySelector('input[name="ReturnUrl"]');
    return { post: post, get: get, csrf: csrfFields[0].value, returnUrl: returnField ? returnField.value : '' };
  }

  function targetFor(button) {
    var wrapper = button.closest('[data-ks-mini-quantity]');
    var input = wrapper && wrapper.querySelector('[data-ks-mini-quantity-input]');
    if (!wrapper || !input || input.form !== nativeForm || button.form !== nativeForm ||
        button.name !== 'ksCartAction' || !input.name ||
        !/^[A-Za-z0-9_$:-]{1,128}$/.test(input.name)) return null;
    var action = new window.URLSearchParams(button.value);
    var keys = ['id', 'tcid', 'qtyField', 'requestId', 'operation'];
    var keyCount = 0;
    action.forEach(function () { keyCount += 1; });
    if (keyCount !== keys.length || keys.some(function (key) { return action.getAll(key).length !== 1; }) ||
        action.get('operation') !== 'cart-set' || action.get('qtyField') !== input.name ||
        !/^(?:[0-9a-f]{32}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i.test(action.get('requestId'))) return null;
    var id = identity(action.get('id'), false);
    var tcid = identity(action.get('tcid'), true);
    var current = quantity(wrapper.getAttribute('data-ks-quantity'));
    if (!id || !tcid || current === null ||
        id !== identity(wrapper.getAttribute('data-ks-id'), false) ||
        tcid !== identity(wrapper.getAttribute('data-ks-tcid'), true)) return null;
    return { wrapper: wrapper, input: input, button: button, id: id, tcid: tcid,
      current: current, desired: quantity(input.value), action: button.value };
  }

  function viewState(target) {
    var body = canvas.querySelector('.offcanvas-body');
    var active = document.activeElement;
    return { scrollTop: body ? body.scrollTop : 0, scrollLeft: body ? body.scrollLeft : 0,
      active: active, inputFocused: active === target.input, buttonFocused: active === target.button,
      stepFocused: active && active.matches && active.matches('[data-ks-mini-step]') ? active.getAttribute('data-ks-mini-step') : null };
  }

  function restoreView(view, target, restoreFocus) {
    var body = canvas.querySelector('.offcanvas-body');
    if (restoreFocus && canvas.classList.contains('show')) {
      var wrappers = canvas.querySelectorAll('[data-ks-mini-quantity]');
      var focus = null;
      for (var i = 0; i < wrappers.length; i += 1) {
        if (identity(wrappers[i].getAttribute('data-ks-id'), false) !== target.id ||
            identity(wrappers[i].getAttribute('data-ks-tcid'), true) !== target.tcid) continue;
        if (view.stepFocused) {
          // Stesso passo della stessa riga; se ora e al limite (disabilitato), l'altro passo: mai il campo (tastiera).
          focus = wrappers[i].querySelector('[data-ks-mini-step="' + view.stepFocused + '"]');
          if (!focus || focus.disabled) focus = wrappers[i].querySelector('[data-ks-mini-step="' + (view.stepFocused === '1' ? '-1' : '1') + '"]');
        } else if (view.inputFocused) {
          focus = wrappers[i].querySelector('[data-ks-mini-quantity-input]');
        } else {
          focus = wrappers[i].querySelector('[data-ks-mini-update]');
          if (canvas.classList.contains('ks-mini-stepper-ready')) {
            focus = wrappers[i].querySelector('[data-ks-mini-step="1"]:not(:disabled)') ||
              wrappers[i].querySelector('[data-ks-mini-step="-1"]:not(:disabled)') || focus;
          }
        }
        break;
      }
      if (!focus || focus.disabled) focus = canvas.querySelector('[data-ks-cart-full-link]') || canvas.querySelector('[data-bs-dismiss="offcanvas"]');
      if (focus) {
        try { focus.focus({ preventScroll: true }); } catch (ignore) { focus.focus(); }
      }
    }
    if (body) { body.scrollTop = view.scrollTop; body.scrollLeft = view.scrollLeft; }
  }

  function requestedQuantityPresent(data, target) {
    if (!data || data.ok !== true || !data.cart || !Array.isArray(data.cart.items)) return false;
    var matches = data.cart.items.filter(function (item) {
      return item && identity(item.id, false) === target.id && identity(item.tcid, true) === target.tcid;
    });
    return matches.length === 1 && typeof matches[0].qty === 'number' && matches[0].qty === target.desired;
  }

  function request(endpoint, options, token, readBody) {
    controller = new window.AbortController();
    options.signal = controller.signal;
    var thisController = controller;
    var timer = window.setTimeout(function () { thisController.abort(); }, 10000);
    return window.fetch(endpoint, options).then(function (response) {
      if (token !== generation) throw new Error('Obsolete MiniCart request');
      return readBody ? readBody(response) : response;
    }).then(function (result) {
      window.clearTimeout(timer);
      return result;
    }, function (error) {
      window.clearTimeout(timer);
      throw error;
    });
  }

  function submit(button) {
    if (busy || blocked) return;
    var config = configuration();
    var target = targetFor(button);
    if (!config || !target) {
      blocked = true;
      showStatus('error', 'Aggiornamento non disponibile. Apri il carrello completo per verificare le quantità.');
      unlockControls();
      return;
    }
    if (target.desired === null) {
      target.input.setAttribute('aria-invalid', 'true');
      showStatus('error', 'Inserisci una quantità intera da 1 a 9999. Per eliminare l’articolo usa Rimuovi.');
      target.input.focus();
      return;
    }
    target.input.removeAttribute('aria-invalid');
    if (target.desired === target.current) {
      showStatus('idle', 'La quantità è già presente nel carrello.');
      return;
    }

    var view = viewState(target);
    var body = new window.URLSearchParams();
    body.set('csrfToken', config.csrf);
    body.set('ReturnUrl', config.returnUrl);
    body.set('ksCartAction', target.action);
    body.set(target.input.name, String(target.desired));
    var token = ++generation;
    busy = true;
    lockControls();
    showStatus('saving', 'Verifica della quantità in corso…');

    request(config.post, { method: 'POST', credentials: 'same-origin', cache: 'no-store', redirect: 'manual',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8' }, body: body.toString() }, token)
      .then(function (response) {
        return { accepted: response.type === 'opaqueredirect' || response.status === 303,
          denied: response.status >= 400 && response.status < 500 };
      }, function () { return { accepted: false, denied: false }; })
      .then(function (outcome) {
        if (token !== generation) return;
        return request(config.get, { method: 'GET', credentials: 'same-origin', cache: 'no-store', redirect: 'error',
          headers: { Accept: 'application/json' } }, token, function (response) {
          if (!response.ok) throw new Error('MiniCart snapshot unavailable');
          return response.json();
        }).then(function (data) {
          if (token !== generation) return;
          var matches = requestedQuantityPresent(data, target);
          var active = document.activeElement;
          var restoreFocus = (view.inputFocused || view.buttonFocused || view.stepFocused) &&
            (active === view.active || active === document.body || active === canvas);
          if (!window.KeepStoreCartStateApi.applyAuthoritativeResponse(data)) throw new Error('Invalid MiniCart snapshot');
          // The snapshot supplies fresh native action IDs. No POST is retried here.
          blocked = !outcome.accepted || outcome.denied;
          busy = false;
          unlockControls();
          restoreView(view, target, restoreFocus);
          if (outcome.accepted && !outcome.denied && matches) {
            showStatus('saved', 'Quantità verificata nel carrello.');
          } else if (outcome.denied) {
            showStatus('error', 'Aggiornamento rifiutato. Apri il carrello completo per verificare prima di riprovare.');
          } else if (!outcome.accepted) {
            showStatus('error', 'Esito dell’aggiornamento non confermato. Apri il carrello completo per verificare prima di riprovare.');
          } else {
            showStatus('error', 'Quantità non aggiornata. Controlla la quantità mostrata o apri il carrello completo.');
          }
        });
      }).catch(function () {
        if (token !== generation) return;
        var active = document.activeElement;
        var restoreFocus = (view.inputFocused || view.buttonFocused || view.stepFocused) &&
          (active === view.active || active === document.body || active === canvas);
        blocked = true;
        busy = false;
        unlockControls();
        restoreView(view, target, restoreFocus);
        showStatus('error', 'Non è possibile confermare il carrello. Apri il carrello completo per verificare prima di riprovare.');
      });
  }

  // Riga modificata: "Aggiorna" compare (CSS) solo se il numero scritto e diverso dalla quantita del carrello; i limiti
  // dei passi seguono il numero scritto se valido. Nessun salvataggio qui: solo Invio o "Aggiorna" salvano un numero
  // scritto, cosi un tocco successivo su "+" o "Rimuovi" non viene assorbito da un invio partito all'uscita dal campo.
  function syncRow(wrapper) {
    var input = wrapper && wrapper.querySelector('[data-ks-mini-quantity-input]');
    if (!input) return;
    var current = quantity(wrapper.getAttribute('data-ks-quantity'));
    var typed = quantity(input.value);
    var dirty = input.value.trim() !== String(current);
    wrapper.classList.toggle('ks-mini-quantity-dirty', dirty);
    if (busy || blocked) return;
    var base = typed === null ? current : typed;
    var minus = wrapper.querySelector('[data-ks-mini-step="-1"]');
    var plus = wrapper.querySelector('[data-ks-mini-step="1"]');
    if (minus && base !== null) minus.disabled = base <= 1;
    if (plus && base !== null) plus.disabled = base >= 9999;
  }

  // Un passo = numero scritto (se valido, altrimenti quello del carrello) +/- 1, inviato con la stessa azione cart-set di
  // "Aggiorna". Nessuna coda: durante un invio o dopo un esito incerto il tocco non cambia nulla.
  function stepQuantity(step) {
    if (busy || blocked || !step || step.disabled) return;
    var wrapper = step.closest('[data-ks-mini-quantity]');
    var input = wrapper && wrapper.querySelector('[data-ks-mini-quantity-input]');
    var update = wrapper && wrapper.querySelector('[data-ks-mini-update]');
    if (!input || !update) return;
    var delta = step.getAttribute('data-ks-mini-step') === '1' ? 1 : -1;
    var base = quantity(input.value);
    if (base === null) base = quantity(wrapper.getAttribute('data-ks-quantity'));
    if (base === null) return;
    var next = Math.min(9999, Math.max(1, base + delta));
    if (next === base) return;
    input.value = String(next);
    submit(update);
    if (!busy) syncRow(wrapper);
  }

  function initialize() {
    canvas = document.getElementById('ksMiniCartCanvas');
    nativeForm = document.getElementById('ksNativeCartForm');
    status = canvas && canvas.querySelector('[data-ks-mini-quantity-status]');
    if (!canvas || !nativeForm || !status || typeof window.fetch !== 'function' ||
        typeof window.URL !== 'function' || typeof window.URLSearchParams !== 'function' ||
        typeof window.AbortController !== 'function' || !window.KeepStoreCartStateApi ||
        typeof window.KeepStoreCartStateApi.applyAuthoritativeResponse !== 'function') return;

    canvas.addEventListener('click', function (event) {
      var step = event.target && event.target.closest ? event.target.closest('[data-ks-mini-step]') : null;
      if (step && canvas.contains(step)) {
        event.preventDefault();
        stepQuantity(step);
        return;
      }
      var button = event.target && event.target.closest ? event.target.closest('[data-ks-mini-update]') : null;
      if (!button || !canvas.contains(button)) return;
      event.preventDefault();
      submit(button);
    });
    canvas.addEventListener('input', function (event) {
      if (!event.target.matches || !event.target.matches('[data-ks-mini-quantity-input]')) return;
      syncRow(event.target.closest('[data-ks-mini-quantity]'));
    });
    canvas.addEventListener('keydown', function (event) {
      if (event.key !== 'Enter' || !event.target.matches('[data-ks-mini-quantity-input]')) return;
      var wrapper = event.target.closest('[data-ks-mini-quantity]');
      var button = wrapper && wrapper.querySelector('[data-ks-mini-update]');
      if (!button) return;
      event.preventDefault();
      submit(button);
    });
    nativeForm.addEventListener('submit', function (event) {
      var button = event.submitter;
      if (button && canvas.contains(button) && button.matches('[data-ks-mini-update]')) {
        event.preventDefault();
        submit(button);
      } else if ((busy || blocked) && button && canvas.contains(button)) {
        event.preventDefault();
      }
    });
    window.addEventListener('pagehide', function () {
      generation += 1;
      if (controller) controller.abort();
      controller = null;
      if (busy) {
        busy = false;
        blocked = true;
        unlockControls();
        showStatus('error', 'Esito dell’aggiornamento non confermato. Apri il carrello completo per verificare prima di riprovare.');
      }
    });
    var content = canvas.querySelector('.ks-mini-cart-content');
    if (content && typeof window.MutationObserver === 'function') {
      new window.MutationObserver(lockReplacedControls).observe(content, { childList: true });
    }
    // Solo con lo script pronto i passi compaiono e "Aggiorna" resta nascosto finche il numero non viene cambiato a mano;
    // senza script (o configurazione non valida) restano campo + "Aggiorna", il submit nativo.
    if (configuration()) canvas.classList.add('ks-mini-stepper-ready');
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', initialize);
  else initialize();
})();
