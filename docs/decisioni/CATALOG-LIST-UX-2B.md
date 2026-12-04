# Decisione CATALOG-LIST-UX-2B (04/12/2026, base e4b442f6, livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Misure CODE (LAB, sola lettura): barra 230-284 px a 320/390, 122 a 768, 68 a 1280; icona di Filtri vuota (`icon-filter` senza regola). Verificati sul codice: `d-flex` Bootstrap `!important` (`articoli.aspx:238`), `min-width:204px` su ordinamento (`catalog-ui.css:440`, `styles.css:6111`), lotto che toglie solo `onchange` ma cambia `checked/selectedIndex` dei controlli nativi (`catalog-ui.js:410-425`) -> un postback di «Mostra» con lotto sporco invia lo stato parziale; `active` contiene `q=` e `ordinamento=` (`articoli.aspx.vb:2991,3026`); nessuna classe js precoce, precedente `<noscript><style>` (`Page.master:45`).

| Punto | Esito | Prova / motivo |
| --- | --- | --- |
| A riga unica (O SMENTITO, C correzioni) | ACCOLTO con correzioni | sotto 1200: `display:contents !important` sui due contenitori, `#filterShop` + ordinamento `flex:1; min-width:0` sulla riga 1, conteggio `flex-basis:100%` riga 2; selettori `#ksCatalogPage #ksCatalogResults ...` (C c2) |
| Punto di passaggio 1199.98 (C, aperto per il PO) | ACCOLTO da CODE, dichiarato | il dialogo dei filtri esiste solo sotto 1200 (`catalog-ui.js:362`): viste e «Mostra» possono stare nel pannello solo li; su tablet la barra era gia su 2 righe |
| B spostare i nodi, non copiarli (O+C) | ACCOLTO | stesso `select` (nome, ViewState, EventValidation), viste trovate in `#ksCatalogPage` (`catalog-product-flow.js:136`); segnaposto e ritorno sopra 1200 |
| B stili persi (O+C) | ACCOLTO | contenitore nel pannello con classe `tf-control-view`; nascondimento limitato a `#ksCatalogResults` |
| Guida nel pannello (C, aperto per il PO) | ACCOLTO da CODE, dichiarato | descrizione PO: «restano visibili solo Filtri e Ordina piu il numero dei risultati» |
| E Guida senza JS (O BLOCCANTE, C CONSIGLIATO) | ACCOLTO | CSS la nasconde nella barra fin dal primo disegno (niente CLS); `<noscript><style>` in `HeadContent` la rimostra |
| C «Mostra» con lotto sporco (O+C BLOCCANTE, C c1) | ACCOLTO | select disabilitata mentre il lotto e sporco, messaggio `aria-describedby` come il Prezzo, ripristino in `stopBatch` (unico punto per X/Annulla/Escape/sfondo/larghezza); select cercata a `startBatch`, non in cache |
| Ordine di init / robustezza (O+C) | ACCOLTO | spostamento prima di `setupCatalogFilterDialog`, in `try`, tollera nodi assenti (fixture del lotto) |
| D icona + numero (O+C) | ACCOLTO | SVG proprio `aria-hidden`; numero = `active` senza `q=` e `ordinamento=`, nome accessibile «Filtri, 2 filtri attivi» senza doppioni |
| Due Guide omonime (O) | ACCOLTO | selettori partono da `#ksCatalogResults`; lo stato vuoto non si tocca |
| Oracolo 24 prodotti (O+C) | ACCOLTO | `min(24, totale)` su URL con piu di 24 risultati |
| Test della Guida rotto (O) | SCARTATO come gate | gia in `known-baseline-failures.txt:27` (C) |
| Test-CatalogSortSignals (O+C) | SCARTATO come oracolo | confronto storico col dump (righe 16-20) |
| Guida bloccata col lotto sporco (O CONSIGLIATO, C OPZIONALE) | SCARTATO | uscita esplicita come «Reset filtri» |
| «Ordina:» nascosto sotto 380 (C OPZIONALE) | ACCOLTO | valore leggibile a 320; testo intero gia in `aria-label` |
| Semantica tab delle viste (O+C) | RIMANDATO | preesistente, fuori meccanismo |

**Manifest.** `articoli.aspx`, `articoli.aspx.vb` (solo `litFilterCount`), `Public/assets/keepstore/css/catalog-ui.css`, `Public/assets/keepstore/js/catalog-ui.js`, versioni; test nuovo `Tools/Test-CatalogListUx2B.ps1`; test che fissano le versioni; documenti.
**Oracolo e mutazioni.** Sorgente + LAB 320/390/768/1199/1280: Filtri e Ordina stessa riga, barra <= 100 px, nessun overflow; viste/Mostra/Guida nascoste nella barra e visibili nel pannello; Mostra 24 -> `min(24,totale)` prodotti; lotto sporco -> Mostra disabilitata e messaggio, Annulla la riabilita; 1280 barra invariata (68 px, ordinamento a destra), sezione assente; 390 -> 1280 nodi di nuovo nella barra; nessun layout-shift con sorgente nella barra; «Filtri» con numero = chip senza ricerca e ordinamento. Mutazioni: classe `tf-control-view` tolta dallo slot; blocco di Mostra tolto; `display:contents` tolto; `q=` contato; ritorno a desktop tolto; `noscript` tolto.
**Successo.** Sul telefono una riga Filtri + Ordina e il conteggio, il resto nel pannello senza perdere funzioni. **Limiti:** LAB dati 26/11, iOS non provato, telefono senza JS: pannello irraggiungibile (preesistente, CATALOG-FILTERS-NOJS-1A).
