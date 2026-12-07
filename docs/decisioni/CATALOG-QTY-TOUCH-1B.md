# Decisione CATALOG-QTY-TOUCH-1B: «−», «+» e «Seleziona» da 44 px in ogni vista del catalogo sul telefono e al tocco (M)

livello M | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Fatti decisivi (misurati sul LAB, file uguali alla stable b1c6c6d0)
- Il fatto 2 del pacchetto e la premessa di 1A erano sbagliati (ChatGPT e Opus, verificato in `catalog-ui.js:352-378`). Sotto 1200 px il selettore delle viste passa nel pannello «Visualizzazione», quindi sul telefono si scelgono anche tabgrid-2, tablist-1 e tablist-2.
- In quelle viste, con il tocco emulato, i pulsanti «−»/«+» sono larghi 18 px (tabgrid-2 a 320), 23 px (tabgrid-2 a 360, tablist-1 a 320) e 26-27 px (`02-measure-touch.ps1`). «Seleziona» e alta 18 px. Sono sotto il minimo AA di 24 px.
- Sopra 1200 px, al tocco, tutte le viste sono a 27 px.
- Edge senza tocco ha `(hover:hover) and (pointer:fine)` vero. Con `Emulation.setTouchEmulationEnabled` diventano veri `hover:none` e `pointer:coarse`.

## Punti
- A, B e C (blocco unico `@media (max-width:1199.98px), (hover:none), (pointer:coarse)` su tutte le viste): ACCOLTO. Il computer col mouse sopra 1200 resta identico, come misurato col prototipo a 1280 e 1440.
- Portatili ibridi con il mouse come puntatore principale (ChatGPT e Opus, CONSIGLIATO `any-pointer`): SCARTATO. Restano compatti a 27 px, sopra il minimo AA, con la stessa condizione gia usata dal sito (`catalog-ui.css:1836`). Si scrive nei limiti.
- Specificita dell'etichetta (BLOCCANTE per entrambi; tabgrid-1 a 1366 al tocco restava alta 32): ACCOLTO. Selettore `#ksCatalogPage #gridLayout:is(.layout-tabgrid-1,...,.layout-tablist-2)`, specificita (2,4,x), vince per ordine dei fogli. Col prototipo l'etichetta e alta 44 a 1366.
- Larghezza stretta in tabgrid-2 (BLOCCANTE per entrambi): ACCOLTA la correzione minima di Opus. Con `@container (max-width:151.98px)` la riga di tabgrid-2 perde cornice e padding laterale e lo spazio fra le colonne scende a 4 px. Prototipo a 320: campo 44 contro i 39 che servono a «9999», nessuna sovrapposizione. SCARTATA la colonna unica sotto 375: cambia la vista e non serve.
- Test 1A, versione e altezze (BLOCCANTE per Opus): ACCOLTO. `Test-CatalogQtyTouch.ps1` diventa il test di 1B. Il blocco 1A si sostituisce col blocco 1B, che lo comprende.
- `width:auto` contro `Width="70"` in linea (ChatGPT): SMENTITO, vale `flex:1 1 0` come in 1A.
- Focus visibile della casella nelle altre viste e `z-index` (Opus): ACCOLTO.
- Schede non disponibili: etichetta attenuata e `cursor:not-allowed` (Opus CONSIGLIATO): ACCOLTO.
- Stato verde con «9999» a 16 px in grassetto (Opus): da provare nel test in tabgrid-2 a 320 e al tocco a 1366. Il riquadro verde conserva la propria cornice.
- Ordine di Tab: casella, «−», campo, «+», carrello, mentre a vista la quantita sta sopra. E gia cosi in 1A: si scrive nei limiti.

## Piano
`catalog-product-flow.css`: il blocco 1A (righe 211-247) e sostituito dal blocco 1B, con il prototipo provato:
- pulsanti `flex:0 0 44px`;
- campo `flex:1 1 0` con `max-width:none`;
- casella unica senza `::before`/`::after`, input in rilievo con `:focus-visible`;
- etichetta con `margin-left:-26px` e `padding:13px 0 13px 26px`;
- etichetta attenuata se la casella e disabilitata;
- due righe sotto 304 px, una riga sopra;
- tabgrid-2 senza cornice sotto 152 px, esclusa la riga verde.

In `articoli.aspx` cambia la versione del foglio; la regex di `Test-FocusVisible` segue.

Manifest:
- `Public/assets/keepstore/css/catalog-product-flow.css`;
- `articoli.aspx`;
- `Tools/Test-CatalogQtyTouch.ps1`;
- `Tools/Test-FocusVisible.ps1`;
- documenti.

## Oracolo
Sorgente, con mutanti:
- selettore senza `:is`;
- condizione del tocco tolta;
- condizione «sotto 1200» tolta;
- cornice di tabgrid-2 ripristinata;
- focus tolto;
- campo di nuovo a 70;
- versione del foglio.

LAB, mouse a 1280 e 1440: misure di ogni vista uguali alla fotografia della stable.

LAB, tocco:
- larghezze 320, 340, 360, 390, 768, 992 (mobile) e 1366;
- in ogni vista: pulsanti 44×44, «9999» intero, carrello 44×44, area di «Seleziona» alta almeno 44, nessuna sovrapposizione, tutto dentro;
- stato verde in tabgrid-2 a 320 e a 1366;
- schede non disponibili spente;
- il test e rosso sulla stable.

## Durante il test
- Stato verde in tabgrid-2 a 320: «9999» tagliato (campo 39 contro 43,6) e l'etichetta sopra il carrello. Corretto con la riga verde stretta a `padding-inline:2px` e `column-gap:4px` (cornice mantenuta), mutante M12.
- Mutante LAB «senza `:is`» preso: etichetta alta 32 a 1366 in tabgrid-1.

## Limiti
- Solo Chromium con tocco emulato.
- I portatili con il mouse principale restano compatti.
- Le schede crescono di circa 20 px in tabgrid-2 e nelle liste strette.
- Ordine di Tab invariato.
