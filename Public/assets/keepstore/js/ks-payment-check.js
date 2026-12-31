/* SITE-STALLED-PAYMENTS-1A: chiede al sito di controllare i pagamenti rimasti fermi, al massimo ogni 5 minuti per browser e solo da poche pagine
   (non dal catalogo, il piu visitato dai robot). Nessun dato inviato, nessuna risposta attesa: la navigazione non cambia. Solo ASCII. */
(function () {
    'use strict';
    var script = document.currentScript;
    var endpoint = script ? script.getAttribute('data-endpoint') : '';
    var pages = ['', 'default.aspx', 'carrello.aspx', 'login.aspx', 'myaccount.aspx', 'documenti.aspx', 'documentidettaglio.aspx'];
    var key = 'ks_payment_check';
    if (!endpoint || !navigator.sendBeacon || navigator.webdriver) { return; }
    if (pages.indexOf(window.location.pathname.split('/').pop().toLowerCase()) < 0) { return; }

    function send() {
        try {
            var last = Number(window.localStorage.getItem(key)) || 0;
            var now = new Date().getTime();
            if (now >= last && now - last < 300000) { return; }
            window.localStorage.setItem(key, String(now));
        } catch (e) { /* memoria del browser non disponibile: decide il freno del server */ }
        try { navigator.sendBeacon(endpoint); } catch (e) { /* mai toccare la navigazione */ }
    }

    if (document.readyState === 'complete') { send(); }
    else { window.addEventListener('load', send, false); }
}());
