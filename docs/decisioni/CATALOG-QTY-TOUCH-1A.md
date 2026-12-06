scelte: livello M, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5.

# CATALOG-QTY-TOUCH-1A - decisione

## Fatti decisivi (misurati)
- Pulsanti «−»/«+» 23-27 x 46 in ogni vista e larghezza (`01/02-stable.txt`): il campo ha `Width="70"` in linea (`ProductCard.ascx:62`) con massimo 70 (`catalog-ui.css:1411`), i pulsanti 2/2,25rem, tutto compresso nel gruppo da 108 px (`:2292`).
- Sotto 1200 px il selettore delle viste e nascosto (`catalog-ui.css:2858`): su telefono e tablet si vede solo la griglia predefinita `tabgrid-1`. «Seleziona» misura 86 px in `tabgrid-1`, 114 nelle altre tre viste (`03-stable.txt`).

## Punti
- ChatGPT «A non e sufficiente» (colonne 108/44, campo con massimo 70): ACCOLTO; campo con `flex:1 1 0; max-width:none` e due ID (Opus: con un ID perde contro (1,6,0)).
- ChatGPT/Opus «altezza +0 contraddittoria» e Opus «etichetta da 114 sopra il carrello»: ACCOLTI, chiusi riducendo il perimetro alla sola `tabgrid-1` sotto 1200 px (la vista dei telefoni). Li l'altezza resta identica: due righe 44+46 diventano 46+44; una riga resta 46. Le altre viste e il computer sopra 1200 (mouse) restano identici: RIMANDATI con la riga CATALOG-QTY-TOUCH-1B.
- Opus «soglia 304 con `minmax(88px,1fr) minmax(132px,160px) 44px`»: ACCOLTO per `tabgrid-1` (etichetta 86); nessuna scheda cambia numero di righe. Il gruppo elastico porta il campo a 60 nello stato verde (Opus CONSIGLIATO «9999» verde).
- Opus domanda 2: disposizione `"quantity quantity" "selection buy"` (carrello ultimo nel DOM e ultimo a vista): ACCOLTO, nessun cambio del markup, nessun tabindex.
- 320 px: la progressione di AGENTS.md parte da 360; si misura dopo l'implementazione e si dichiara il risultato.
- Ripiego `.ks-catalog-card-actions`: escluso (selettori su `article.card-product .ks-card-purchase-actions`), ACCOLTO.
- `touch-action: manipulation` sui pulsanti (OPZIONALE Opus): ACCOLTO, nessun effetto sul layout.
- Rilievi di ChatGPT sulla bozza del test: altezze ora confrontate con la fotografia della stable per scheda, contenimento su due assi, «9999» misurato col font effettivo, stato verde sulla stessa scheda, controlli di sorgente con mutanti (accolti); ripristino del carrello: il LAB usa un carrello anonimo nuovo per ogni browser, nessun dato reale.

## Piano
Regole nuove in `catalog-product-flow.css` (foglio della quantita, caricato dopo `catalog-ui.css`), dentro `@media (max-width:1199.98px)`, selettori `#ksCatalogPage #gridLayout.layout-tabgrid-1 article.card-product ...`: griglia a due righe con aree nuove e colonne `minmax(0,1fr) 44px`; `@container ks-card-purchase-panel (min-width:304px)` una riga `minmax(88px,1fr) minmax(132px,160px) 44px`; gruppo `width:100%`; pulsanti `flex:0 0 44px; width:44px; touch-action:manipulation`; campo `flex:1 1 0; width:auto; min-width:0; max-width:none`. Nuova versione di `catalog-product-flow.css` in `articoli.aspx:14`; regex di `Test-FocusVisible.ps1:69`.

## Manifest
`Public/assets/keepstore/css/catalog-product-flow.css`, `articoli.aspx` (versione), `Tools/Test-FocusVisible.ps1` (regex), `Tools/Test-CatalogQtyTouch.ps1` (nuovo), documenti.

## Oracolo
Sorgente con mutanti (campo di nuovo a 70, gruppo 108, aree vecchie, regola fuori dal media, selettore senza `tabgrid-1`, versione). LAB a 340/360/375/390/414/576/720/768/992: `tabgrid-1` pulsanti >= 44x44, campo >= 40 e «9999» intero col font effettivo, carrello 44x44, nessuna sovrapposizione, tutto dentro riquadro e scheda; per ogni vista e larghezza (anche 1280) altezze del riquadro e della scheda uguali alla fotografia della stable; schede non disponibili spente e intere; «+»/«−» col clic; stato verde sulla prima scheda. Rosso sulla stable.

## Limiti
Solo Chromium con emulazione. Altre viste e computer sopra 1200 invariati (riga 1B). 320 px dichiarato secondo la misura.

## Esito
A, SOURCE. `Tools/Test-CatalogQtyTouch.ps1` rosso sulla stable (22 fallimenti), verde dopo su 44 combinazioni (anche 320 px, stato verde compreso), altezze identiche alla fotografia della stable; test correlati senza nuovi fallimenti. Non pubblicato: `Public/assets/keepstore/css/catalog-product-flow.css`, `articoli.aspx`.
