# Decisione CATALOG-UNAVAILABLE-BUY-1A (05/12/2026)

Livello L (pulsanti del carrello e selezione multipla del catalogo), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base b3b0b2bb. Misure: `01-misure.txt` (18 pulsanti attivi su schede «Non disponibile»), `02-click.txt` («Disponibilità insufficiente»), `03-multi.txt` (lotto rifiutato), `04-sostituzione.txt`, `05-qv-recent.txt` (recenti e anteprima rapida attivi, clic -> «Prodotto non aggiunto»).

| Punto | Esito | Prova |
| --- | --- | --- |
| Anteprima rapida acquistabile (entrambi BLOCCANTE) | ACCOLTO | `05-qv-recent.txt`; dati solo dai `data-*` del link (`keepstore-product.js:268-284,785-810`), `setCartButton` non disabilita (`:745-756`). `data-ks-purchasable="0"` solo dal catalogo; `setCartButton` applica e ripristina a ogni apertura (stato, `aria-disabled`, testo). Senza attributo (HOME, scheda, confronto) invariato |
| «Visti di recente» del catalogo (entrambi BLOCCANTE) | ACCOLTO | `articoli.aspx:560-586`, query con `Giacenza`/`Impegnata` (`articoli.aspx.vb:3893-3901`): stessa regola sui due pulsanti |
| Identita della variante (entrambi BLOCCANTE) | ACCOLTO, misurato + regola universale | LAB (copia di taikun): `articoli_tagliecolori` 0 righe, 0 righe con TCid vuoto e variante predefinita. Per le altre aziende: le due query proiettano `StockIdentityExact` = `TCid` della vista > 0 o nessuna variante predefinita; solo con identita esatta la scheda si spegne, altrimenti resta il pulsante di oggi (decide il server). Nessun cambio al database |
| Soglia netto >= 1, non `IsAvailable` (entrambi) | ACCOLTO | `AvailabilityDisplayHelper.vb:241`; stesso calcolo `OrderInventoryAvailabilityService.CalculateNetAvailableQuantity` |
| «Modello assente» (Opus c2) | ACCOLTO | nel catalogo non esiste: regola solo se la riga ha `Giacenza`, `Impegnata` e `StockIdentityExact`; senza colonne `Purchasable` = vero (pulsante di oggi) |
| Selezione multipla (entrambi) | ACCOLTO | il server legge la casella della scheda per suffisso da `Request.Form` (`articoli.aspx.vb:2424-2431`): casella e quantita `Enabled = False` non vengono inviate; un invio forgiato resta rifiutato dal lotto (`CartMutationService.vb:379`): `disabled` non e una sicurezza |
| `js-ks-cart-link` (ChatGPT, H1) | MODIFICATO (Opus c1) | i CSS di geometria lo usano (`theme-overrides.css:2614-2629`, `catalog-product-flow.css:18-21`): resta; pulsante `type=button disabled` senza `form`/`name`/`value`, marcatore `ks-card-buy-unavailable`, guardia `disabled` nel gestore dei clic (`keepstore-product.js:697`) |
| − e + generati su input disabilitati (entrambi) | ACCOLTO | `catalog-product-flow.js:20-79`: pulsanti `disabled` come l'input e nessun cambio di valore |
| Hover e colore che vincono la cascata (entrambi) | ACCOLTO | nuovo `ks-catalog-unavailable.css` con selettori piu specifici di `#ksCatalogPage article.card-product .ks-compact-buy-cta:hover` e `!important` (`theme-overrides.css:2157-2175`, `tenant-accent.css:112-137`) |
| Versioni degli script (Opus c3) | ACCOLTO | `keepstore-product.js` nelle 4 pagine (`Test-PriceStatesSurfaces` fissa la versione), `catalog-product-flow.js` in `articoli.aspx` |
| Quantita gia nel carrello (Opus c5) | ACCOLTO | come la scheda prodotto (UNAVAILABLE-BUY-BUTTON-1A): si cambia dal carrello |
| Scheda in linea | SCARTATO | `UseNewCatalogProductCard` costante vera (`:41`), visibile solo in anteprime locali di debug; i controlli restano come ancore del postback |
| Correlati/simili/recenti della scheda prodotto | RIMANDATO | `articolo.aspx.vb:733-736` non filtra: nuova riga di registro PDP-RELATED-UNAVAILABLE-BUY-1A |
| «Verifica disponibilita» nell'anteprima | RIMANDATO | OPZIONALE (Opus) |

Piano: `articoli.aspx.vb` (`StockIdentityExact` nelle due query, `CatalogPurchasable`, `Purchasable` alla scheda, attributi e testi dei recenti, `data-ks-purchasable`), `articoli.aspx` (recenti, CSS, versioni), `ProductCard.ascx(.vb)` (`Purchasable`, due pulsanti, casella e quantita), `keepstore-product.js` (anteprima, guardia), `catalog-product-flow.js` (− e +), nuovo `ks-catalog-unavailable.css`, versione in `Default.aspx`, `articolo.aspx`, `compare.aspx`.
Manifest: questi file, `Tools/Test-CatalogUnavailableBuy.ps1` (nuovo), `Tools/Test-PriceStatesSurfaces.ps1`, registro, Masterplan, `docs/decisioni/CATALOG-UNAVAILABLE-BUY-1A.md`.
Oracolo: sorgente + LAB (390 e 1280, `articoli.aspx?q=cavo flat`, anonimo): schede «Non disponibile» con i due pulsanti disabilitati senza invio, nome «Non disponibile», clic veri senza messaggio e senza navigazione, casella e quantita disabilitate, − e + generati disabilitati e valore invariato; anteprima di una non disponibile -> pulsante disabilitato, poi di una disponibile -> riattivato; recenti con 12229 disabilitato; «Aggiungi selezionati» con una scheda «Disponibile» certa riesce; aggiunta asincrona di una disponibile riesce; hover senza cambio di sfondo.
Mutazioni: M01 soglia `IsAvailable`, M02 `StockIdentityExact` ignorato, M03 casella attiva, M04 anteprima non ripristinata, M05 − e + attivi.
Limiti: LAB azienda 1 senza varianti, nessun lettore di schermo vero, modalita numerica (utente autenticato) non provata.

## Esito

A, SOURCE (05/12/2026). `Tools/Test-CatalogUnavailableBuy.ps1` rosso sulla stable b3b0b2bb (8 controlli di sorgente), verde dopo: 13 controlli di sorgente con 5 mutanti, 38 nel LAB a 1280 e 390. Aspetto controllato con uno screenshot a 390 (carrello grigio, quantita attenuata, schede disponibili invariate). Non pubblicato: file `articoli.aspx`, `articoli.aspx.vb`, `Public/ui/controls/ProductCard.ascx`, `Public/ui/controls/ProductCard.ascx.vb`, `Public/assets/keepstore/js/keepstore-product.js`, `Public/assets/keepstore/js/catalog-product-flow.js`, `Public/assets/keepstore/css/ks-catalog-unavailable.css` (nuovo), `Default.aspx`, `articolo.aspx`, `compare.aspx`.
