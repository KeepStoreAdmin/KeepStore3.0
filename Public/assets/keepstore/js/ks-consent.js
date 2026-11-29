/* META-PIXEL-1A, PRIVACY-COOKIE-BANNER-1A: banner del consenso. I moduli funzionano anche senza JavaScript (POST a consent.aspx) e "Gestisci cookie" e un link vero
   alla pagina di consent.aspx; questo file soltanto apre il banner nella stessa pagina quando si clicca il link e ricarica la pagina se torna dalla cache di
   navigazione (cosi lo stato del consenso e quello vero). Nessun dato personale, nessuna rete. */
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

    function open(event) {
        if (event) { event.preventDefault(); }
        banner.hidden = false;
        refreshBodyClass();
        if (title) {
            title.setAttribute('tabindex', '-1');
            title.focus();
        }
    }

    for (var i = 0; i < openers.length; i++) {
        openers[i].addEventListener('click', open);
    }

    window.addEventListener('pageshow', function (event) {
        if (event && event.persisted) { window.location.reload(); }
    });

    refreshBodyClass();
})();
