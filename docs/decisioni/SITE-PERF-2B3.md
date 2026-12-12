# Decisione SITE-PERF-2B3 (12/12/2026)
Livello M; ChatGPT xhigh (estratti 01-06); revisore Opus; esecutore Opus 5.5.

## Punti
- Variante: SOSTITUZIONE ATOMICA (Opus), non conversione settore per settore (pacchetto, SCARTATA: 5 BLOCCANTI). Nella pagina, dentro `#ks-mobile-catalog-root`, un solo `<ul class="sub-nav-menu ks-mobile-catalog-list">` con i settori come link diretti (`DefaultUrl`, immagine, nome, percorso del settore calcolato dal server) generato da `CatalogMegaMenuRenderer.RenderMobileSectorLinks`; l'albero completo con lo stesso markup di oggi arriva da `catalog-menu.ashx?m=1&v=<versione telefono>` (`RenderMobileTree`), con `data-ks-mobile-tree` e su ogni pulsante/link `data-ks-path='<s|c|t>:<id>:<padre>:<branch|all|leaf>'`.
- BLOCCANTE legame prematuro (ChatGPT+Opus, verificato `ks-page-flags.js:951,959,1009,1096,1104,1107`): ACCOLTO, `bindMobileCatalogPanels` esce se l'elenco ha `data-ks-menu-src` e la radice non ha `data-ks-menu-loaded="1"`.
- BLOCCANTE percorso di solo settore (verificato `CatalogMegaMenuRenderer.vb:206` vs `SiteHeader.ascx.vb:333-353`): ACCOLTO, `data-ks-scope-sector/category/tipology` scritti anche col solo settore; `markPath` del telefono riproduce `ResolveMobilePathState` (branch = ancestor; all/leaf = current a fine percorso); la regola server si sposta nel renderer (`MobilePathState`) e `SiteHeader.ResolveMobilePathState` la richiama.
- BLOCCANTE dati pubblici (ChatGPT): SCARTATO con prova: `CatalogMenuProvider.vb:120-214` ha come unico ingresso la connessione, filtra `Abilitato`, URL con soli id; la pagina stampa gia lo stesso albero a tutti.
- BLOCCANTE sostituzione a cassetto aperto: ACCOLTO, se il cassetto e aperto e il focus e dentro la radice si rimanda a `hidden.bs.offcanvas`.
- BLOCCANTE versione condivisa (Opus, da CONSIGLIATO): ACCOLTO, seconda cache e `MobileRendererVersion`; l'handler accetta `m` solo uguale a "1" (altro valore: 404 no-store); stesso handler per restare dentro la regola di compressione del web.config (`web.config.example:141-145`).
- BLOCCANTE frammento vuoto o diverso (Opus, `CatalogMenuProvider.vb:104-105`): ACCOLTO, si sostituisce solo con `ul[data-ks-mobile-tree]` con almeno un `.ks-mobile-sector-item`; altrimenti restano i link e si riprova.
- CONSIGLIATI: `try` in `insert` con `state=0` (ACCOLTO per il telefono; il computer RIMANDATO, fuori manifest), cambio di larghezza (ACCOLTO), postback PreRender (ACCOLTO: `BindMobileCatalog` resta chiamato), 6 test aggiornati (ACCOLTO), misura aderente (ACCOLTO). OPZIONALI (`sidebarMobile` in main.js, markup piu corto): RIMANDATI.

## Oracolo
- `Tools/Test-MobileMenuFragment.ps1` (nuovo, compila il renderer): link dei settori uguali al menu, percorso solo settore/categoria/tipologia, albero con pulsanti per settori con figli e link per quelli senza, `data-ks-path` corretti, versione diversa dal computer e che cambia se cambia solo il telefono, handler `m` diverso da 1 rifiutato. Mutazioni: versione condivisa, `m` ignorato, percorso solo settore omesso, settore senza figli reso come pulsante, guardia di legame tolta (controllo statico del JS).
- Test esistenti adattati: Test-SitePerf2B, Test-HomeDeadCodeC, Test-HomePerfCaches, Test-HeaderMenuMarkup, Test-MobileMenu (browser, attende `data-ks-menu-loaded`), Test-MobileSearchReachability.
- Smoke 8443: HOME HTML e gzip prima/dopo; a 390 px il cassetto mostra l'albero dopo il caricamento, Indietro/titolo funzionano, percorso segnato su `?st=` e `?ct=`.

## Successo e limiti
Successo: HTML gzip della HOME ~12 KB in meno, menu del telefono identico dopo l'arrivo, test e mutazioni come sopra, CI verde, merge FF. Limite: senza JavaScript il telefono vede solo i settori (link alla pagina del settore, dove ci sono i filtri).

## Esito (12/12/2026)
- Smoke 8443: HOME 57.274 -> 44.115 B gzip; albero ?m=1 176.699 B (~15,5 KB gzip), versione propria bfe057bd..., versione sbagliata = no-store; m=2 = 404.
- 390 px: albero caricato in quiete, 126 pannelli legati, percorso su ?st=2 e ?st=2&ct=35 uguale alla regola di prima; 1280 px: solo i pannelli del computer.
- Correzione in prova: `:scope` su un DocumentFragment non trova nulla, l'albero si prende da `tpl.content.firstElementChild` (controllato da Test-MobileMenuFragment).
- Test-MobileMenuFragment 36/36, 7 mutazioni rosse; Test-HomePerfCaches, Test-HomeDeadCodeC, Test-SearchPanel verdi sulla parte del task (fallimenti noti identici sulla stable pulita); Test-HeaderMenuMarkup (fallimento noto, confronto con un commit storico) e Test-MobileSearchReachability (stub innocui, node assente) non toccati; Test-MobileMenu adattato ma non eseguito (pool del LAB fermo).
