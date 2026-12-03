# Decisione REFURB-BADGE-IMAGE-1A (03/12/2026)

Livello M (salito da S: HOME, catalogo e pagina prodotto; ChatGPT e Opus concordi), ChatGPT xhigh, revisore Opus, esecutore Opus 5.5. Base a87ef3fd.

| Punto | Esito | Prova |
| --- | --- | --- |
| Cerchio rosso con testo tagliato = bollino «orrendo» | CONFERMATO | `ProductCard.ascx:64-68`, `styles.css:8032-8055`, screenshot catalogo |
| Immagine nuova (128x128, disegno 24-103) gia nel file del PO | ACCOLTO | versionata in questa PR; HOME e pagina prodotto la leggono gia |
| `styles.css:5051` stira ogni img della card al 100% cover | ACCOLTO (BLOCCANTE di entrambi) | selettore `#ksCatalogPage article.card-product .card-product-wrapper > .ks-refurb-badge img` (1,3,2) > (0,2,1), `object-fit: contain` |
| Ordine promo/ricondizionato diverso fra card e riserva | ACCOLTO (BLOCCANTE) | `ProductCard.ascx:58-68` contro `articoli.aspx:404-411`: riserva spostata dopo la promo, regola `.box-sale-wrap ~ .ks-refurb-badge` |
| Hover: `.img-hover` z-index 1 copre i bollini | ACCOLTO | `styles.css:5062-5067`; z-index 3 al nuovo bollino e anche al cerchio promo (cambia la promo: oggi sparisce in hover) |
| Tocco sulla foto | ACCOLTO | `pointer-events: none` come la HOME (`theme-overrides.css:2535`) |
| Riquadro bianco per foto scure | ACCOLTO | stesso stile della HOME, 44 px (38 sotto 576 px) |
| Cache-buster immagine e CSS | ACCOLTO | `?v=20261203` sugli URL mostrati (ProductCard, articoli, Default.aspx.vb, articolo.aspx); `catalog-ui.css` e `product-ui.css` con nuova versione |
| URL in `articolo.aspx.vb:1518` e `ProductDetailView.ascx.vb:201` | SCARTATO dal manifest | mai mostrati (`ProductDetailView.ascx:54-55` solo testo) |
| Pagina prodotto: alt e dimensione | ACCOLTO | `alt=""` (testo accanto), 40 px (disegno 25 px) |
| `initRefurbBadge` | LASCIATO | nessun effetto oggi (selettore assente); test negativo sullo span |
| Pillola «Ricondizionato» nei suggerimenti di ricerca | ESCLUSA (decisione di CODE) | etichetta testuale grigia in una lista, non il cerchio; nessuna domanda al PO, dichiarata nel report |
| Euristica HOME su stato 34 e descrizioni | invariata, dichiarata | `Default.aspx.vb:3110-3115` |
| Cache CDN/server | limite | `web.config` non letto; `?v=` copre i browser |

Piano: `ProductCard.ascx` e riserva in `articoli.aspx` = `<div class="ks-refurb-badge"><img src=".../refurbished.png?v=20261203" alt="Ricondizionato" width="44" height="44" decoding="async"></div>` dopo la promo; CSS in `catalog-ui.css` (dentro `#ksCatalogPage`); `?v=` in `Default.aspx.vb:2881` e `articolo.aspx:159` (`alt=""`), `product-ui.css` 40 px.

Manifest: `Public/assets/images/img/refurbished.png`, `Public/ui/controls/ProductCard.ascx`, `articoli.aspx`, `Public/assets/keepstore/css/catalog-ui.css`, `Default.aspx.vb`, `articolo.aspx`, `Public/assets/keepstore/css/product-ui.css`, `Tools/Test-RefurbBadgeImage.ps1`, registro, Masterplan, decisione.

Oracolo `Tools/Test-RefurbBadgeImage.ps1`:
- sorgente: markup, ordine, selettori, z-index, pointer-events, contain, `?v=` sui 4 file mostrati, versioni CSS, nessun `ks-badge-refurb` testuale; 6 mutanti (senza z-index, senza pointer-events, senza `#ksCatalogPage`, riserva invertita, `?v=` mancante, card col vecchio testo);
- LAB: catalogo `?ricondizionato=1` a 1280/390/360 e nei 4 layout: almeno 1 card con promo e 1 senza (altrimenti NON ESEGUITO); per ogni bollino immagine caricata con SHA256 uguale al file, 44/38 px, dentro la card, senza intersezione con la promo, z-index > 1, `elementFromPoint` al centro = il link della foto; ricerca «benq» con lo stesso numero di bollini di prima (1); pagina prodotto 16483 con l'immagine 40 px e hash uguale, nessuno span testuale; HOME con fixture LAB (articoli 20132 e 22075 `Ricondizionato=1`, ripristinati) con l'immagine nuova nella pila.

Criterio di successo: sorgente e LAB verdi, mutanti scoperti, test correlati senza nuovi fallimenti, precompilazione. Limiti: foto vere scure non provate (LAB senza immagini), cache del server.

Esito: sorgente verde (6 mutanti scoperti); LAB verde: catalogo «Ricondizionati» a 1280, 390 e 360 px nei 4 layout (12 bollini, 8 con promo), immagine nuova con hash uguale al file, 44/38 px, sotto la promo senza sovrapposizione, sopra la foto, tocco sul link; ricerca «benq» 1 bollino su 7 card come prima; pagina prodotto 40 px alt vuoto, nessuno span testuale; HOME con fixture LAB (ripristinata) con l'immagine nuova.
