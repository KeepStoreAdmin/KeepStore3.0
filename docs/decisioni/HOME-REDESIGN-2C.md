# Decisione HOME-REDESIGN-2C (04/12/2026, base 29383381, livello L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5)

Verificati sul codice: variante compatta gia pronta `RenderActionButtons(row, True)` (`Default.aspx.vb:2845-2846`, `flex-row`, niente `top-0 end-0`/`tooltip-left`); `.ks-deal-card { min-height: 628px }` (`theme-overrides.css:1227`); segnale «nel carrello» inserito prima dei soli controlli noti (`keepstore-cart-state.js:115`); timer con `data-labels` a 4 voci (`Default.aspx.vb:2624`); miniatura pretesa da `Test-HomePerfCaches.ps1:269`; regole inline `Default.aspx:115-120` e `:255`. Prototipo CODE sul LAB (azioni spostate e CSS iniettati): ogni scheda a griglia +72 px, pagina 390 da 4235 a 4439, 1280 da 4456 a 4584; scheda offerta senza miniature e senza min-height 789 -> 773 (serve il piede compatto).

| Punto | Esito | Prova / motivo |
| --- | --- | --- |
| Cascata da neutralizzare (C+O, BLOCCANTE) | ACCOLTO | nuova fila `div.ks-home-card-actions` sotto `body.ks-page-home #ksHomePage`: posizione statica, riga, sempre visibile (anche senza mouse a 1280), nessuna transizione; tolte le regole della colonna sulla foto (`:1114-1130`, `:1247-1256`, `:3680-3706`, `Default.aspx:115-120`) |
| Quattro azioni contro due (C BLOCCANTE, O decisione CODE) | DECISO: quattro | contratto invariato; mostrate per larghezza della fila (contenitore proprio): 4 da 200 px, 3 da 148 px, sotto carrello + preferiti; tutte 44 px |
| «Aggiungi» con testo (C+O) | SCARTATO | non sta a 360 (152 px contro 136 utili, O); carrello solo icona 44 px con `aria-label` invariato, nessuna lotta col limite `!important` di `:2441` |
| Variante compatta + involucro (O) | ACCOLTO | `RenderActionButtons(row, True)` dentro `div.ks-home-card-actions` scritto dal chiamante: corpo della funzione e payload invariati; guardia `HomeInformativeOnly` intatta |
| Segnale «nel carrello» sotto le azioni (O) | ACCOLTO | `.ks-home-card-actions` nel selettore di `keepstore-cart-state.js:115` + nuova versione dello script |
| Azione ultima anche dopo il piede (C) | ACCOLTO | griglia: dopo la disponibilita; offerta: dopo conto alla rovescia e barra |
| Miniature dell'offerta (C+O) | ACCOLTO | tolti markup, contenitore, riserve (`:255` inline, CSS) e `ProductGalleryImages` non piu usata; test aggiornati (PerfCaches, StorefrontProductImageSlots, VetrinaDesktop, MobileRails) |
| `min-height: 628px` (O) | ACCOLTO | tolta; foto dell'offerta 286 -> 240 px (telefono 220 -> 200) e riquadro non piu quadrato; obiettivo 1280 <= 700 px, telefono <= 650 px (da 640: misurato 637, margine per i dati) |
| Conto alla rovescia (C+O) | ACCOLTO | una riga compatta via CSS, `data-labels` sempre 4 voci; testo nascosto con la scadenza scritta dal server (oggi tutto `aria-hidden`) |
| Titolo quasi nero (C+O) | ACCOLTO | `#1F2933 !important` solo HOME, anche visited/hover/focus, sottolineato al passaggio (oggi diventa rosso); `3lh` intatto; deroga temporanea alla 3.2 registrata finche i task 6-7 non allineano catalogo e scheda |
| Pagina piu lunga sul telefono (O, punto per il PO) | DECISO da CODE | conseguenza diretta della scelta del PO «spostarli sotto»: ammesso +60 px per scheda a griglia; limiti dell'oracolo pagina 390 <= prima + 220, 1280 <= prima + 160; parzialmente compensato dall'offerta |
| Bollini con spazio per la colonna (O) | ACCOLTO | `max-width` del gruppo bollini a tutta la foto |
| Retry/errore/focus del mini carrello (C BLOCCANTE) | SCARTATO come bloccante (O) | gestori e attributi invariati; bastano aggiunta reale con e senza JS e valore decodificato |
| Selettori morti dei recenti (O, OPZIONALE) | RIMANDATO | fuori dal meccanismo |

| Colore del carrello (CODE) | DECISO | azione principale rossa (direzione 3.2), le altre contornate senza ombra; regole in un blocco proprio `KS-A04-HOME-REDESIGN-2C` dopo CARDS-1A (il test delle card limita quel blocco a griglia e recenti) |

**Piano.** (1) `Default.aspx.vb`: fila azioni compatta in fondo alle due schede, niente galleria, testo della scadenza; (2) `Default.aspx`: tolte le due regole inline; (3) CSS in place + fila azioni + titolo + piede compatto; (4) `keepstore-cart-state.js` selettore; (5) versioni in `Page.master`; (6) test.
**Manifest.** `Default.aspx`, `Default.aspx.vb`, `Page.master`, `theme-overrides.css`, `keepstore-cart-state.js`; test `Test-HomeRedesign2C.ps1` (nuovo) + test che fissano schede e versioni; documenti.
**Oracolo e mutazioni.** Sorgente: chiamata riportata nel riquadro della foto, `form` tolto, guardia informativa tolta, visibilita a 1280 tolta, titolo globale, galleria rimessa, versione invariata. LAB 320/360/390/430/744/820/1024/1280: nessuna azione sopra la foto (rettangoli + `elementFromPoint`), azioni >= 44 px visibili senza mouse e dentro la scheda, nessuno scorrimento orizzontale, titolo nero in HOME e blu nel catalogo, altezze offerta e pagina nei limiti, conto alla rovescia che avanza; aggiunta reale al carrello con JS e senza JS.
**Successo.** Foto pulite, titolo leggibile in 3 righe, offerta piu bassa, carrello invariato. **Limiti:** foto segnaposto sul LAB, iOS non provato, catalogo e scheda prodotto ancora col titolo blu.
