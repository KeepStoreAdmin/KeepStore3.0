/* META-PIXEL-1A: banner del consenso. Il modulo funziona anche senza JavaScript (POST a consent.aspx); questo file solo riapre il banner da "Gestisci cookie"
   e ricarica la pagina se torna dalla cache di navigazione (cosi lo stato del consenso e quello vero). Nessun dato personale, nessuna rete. */
(function () {
    'use strict';
    var banner = document.getElementById('ks-consent');
    if (!banner) { return; }
    var title = document.getElementById('ks-consent-title');
    var openers = document.querySelectorAll('[data-ks-consent-open]');

    function refreshBodyClass() {
        if (banner.hidden) {
            document.body.classList.remove('ks-consent-on');
        } else {
            document.body.classList.add('ks-consent-on');
        }
    }

    function open() {
        banner.hidden = false;
        refreshBodyClass();
        if (title) {
            title.setAttribute('tabindex', '-1');
            title.focus();
        }
    }

    for (var i = 0; i < openers.length; i++) {
        openers[i].hidden = false;
        if (openers[i].parentNode && openers[i].parentNode.tagName === 'LI') { openers[i].parentNode.hidden = false; }
        openers[i].addEventListener('click', open);
    }

    window.addEventListener('pageshow', function (event) {
        if (event && event.persisted) { window.location.reload(); }
    });

    refreshBodyClass();
})();
