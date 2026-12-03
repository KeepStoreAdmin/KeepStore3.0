/* VETRINA-INTERNA-REFRESH-1A. Vetrina per TV o totem: una scheda alla volta, la successiva ogni 10 secondi, in giro continuo.
   Passati 60 minuti, alla fine di un giro, controlla la pagina e la ricarica (prezzi e articoli aggiornati): ricarica su 200 e su 404
   (chiave revocata = niente piu prezzi riservati), resta com'e su errore di rete o del server (nessuno schermo nero). Nessuna libreria esterna. */
(function () {
    'use strict';
    var stage = document.getElementById('ksVetrina');
    if (!stage) { return; }
    var slides = stage.querySelectorAll('[data-ks-slide]');
    var counter = document.getElementById('ksVetrinaContatore');
    var bar = document.getElementById('ksVetrinaAvanzamento');
    var slideMs = 10000;
    var reloadMs = 3600000;
    var started = Date.now();
    var index = 0;

    function show(i) {
        for (var k = 0; k < slides.length; k++) {
            if (k === i) { slides[k].classList.add('ks-attiva'); } else { slides[k].classList.remove('ks-attiva'); }
        }
        index = i;
        if (counter) { counter.textContent = slides.length > 1 ? (i + 1) + ' / ' + slides.length : ''; }
        if (bar && slides.length > 1) {
            bar.classList.remove('ks-in-corso');
            bar.style.transitionDuration = '0s';
            void bar.offsetWidth;
            bar.style.transitionDuration = (slideMs / 1000) + 's';
            bar.classList.add('ks-in-corso');
        }
    }

    function tryReload() {
        if (!window.fetch) { window.location.reload(); return; }
        var controller = window.AbortController ? new AbortController() : null;
        var timer = window.setTimeout(function () { if (controller) { controller.abort(); } }, 15000);
        var options = { cache: 'no-store', credentials: 'same-origin' };
        if (controller) { options.signal = controller.signal; }
        window.fetch(window.location.href, options).then(function (response) {
            window.clearTimeout(timer);
            if (response.status === 200 || response.status === 404) { window.location.reload(); }
        }).catch(function () {
            window.clearTimeout(timer);
        });
    }

    stage.classList.add('ks-vetrina--rotazione');
    if (slides.length > 0) { show(0); }

    window.setInterval(function () {
        var next = slides.length > 0 ? (index + 1) % slides.length : 0;
        if (next === 0 && Date.now() - started >= reloadMs) { tryReload(); }
        if (slides.length > 1) { show(next); }
    }, slideMs);
})();
