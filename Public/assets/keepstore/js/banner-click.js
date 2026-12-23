/* SITE-BANNER-CLICK-1A (progetto BANNER-UNICO-1A): conta i click sui banner del gestionale (HOME e carrello).
   Un solo ascoltatore su document: conta solo un collegamento (a[href]) dentro un elemento con data-ks-banner-id, se il click
   non e stato annullato (Swiper annulla il click dopo un trascinamento), tasto sinistro (click) o centrale (auxclick).
   navigator.sendBeacon: il cliente non aspetta nulla e il collegamento resta un href normale; senza sendBeacon non si conta.
   L'indirizzo del gestore arriva dal tag script (data-endpoint). Solo ASCII. */
(function () {
    'use strict';
    var script = document.currentScript;
    var endpoint = script ? script.getAttribute('data-endpoint') : '';
    if (!endpoint || !navigator.sendBeacon || !window.URLSearchParams || !document.addEventListener) {
        return;
    }
    var validId = /^[1-9][0-9]{0,8}$/;

    function handle(event) {
        if (event.defaultPrevented) {
            return;
        }
        if (event.type === 'click' && event.button !== 0) {
            return;
        }
        if (event.type === 'auxclick' && event.button !== 1) {
            return;
        }
        var target = event.target;
        if (!target || typeof target.closest !== 'function') {
            return;
        }
        var link = target.closest('a[href]');
        if (!link) {
            return;
        }
        var box = link.closest('[data-ks-banner-id]');
        if (!box) {
            return;
        }
        var id = box.getAttribute('data-ks-banner-id') || '';
        if (!validId.test(id)) {
            return;
        }
        try {
            var body = new URLSearchParams();
            body.append('id', id);
            navigator.sendBeacon(endpoint, body);
        } catch (e) {
            /* il conteggio non deve mai toccare la navigazione */
        }
    }

    document.addEventListener('click', handle, false);
    document.addEventListener('auxclick', handle, false);
}());
