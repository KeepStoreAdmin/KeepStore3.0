# Decisione WISHLIST-STOCK-DISPLAY-1A (06/12/2026)

Livello M (solo visualizzazione della disponibilita nella wishlist; nessuna regola del carrello cambia), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base c3ebbbc9. Difetto riprodotto sul LAB (PROVA, azienda 1, DispoTipo 2): colonna con la giacenza lorda in rosso e «In arrivo» come numero nudo (20063 «11» e «30», netto 4; 21959 «1» con pulsante «Non disponibile»). La scheda prodotto per lo stesso utente mostra gia «Disponibili 4 / Impegnati 7 / In arrivo 30 · Pochi pezzi».
Misure LAB (05-09): vista = riga magazzino 1 / TCId -1 su 4353 righe (0 differenze su Giacenza, Impegnata, InOrdine); 37 articoli doppi nella vista per offerte, giacenze identiche; 1 articolo senza riga canonica (16313, non in vetrina, non in wishlist); righe canoniche doppie impossibili (indice unico `idxTC`); `ScortaMinima` > 0 su 0 righe; nessuna variante.

| Punto | Esito | Prova |
| --- | --- | --- |
| Rendering dopo il ritorno anticipato di `RowDataBound` (entrambi BLOCCANTE) | ACCOLTO | `Literal` legato nel markup (`<%# WishlistAvailabilityHtml(Container.DataItem) %>`), valutato nel DataBinding della riga, indipendente da `:391` |
| `EnableViewState="false"` sul Literal (Opus) | ACCOLTO | rebind a ogni richiesta in `LoadComplete` (`:70-72`); misura ViewState prima/dopo |
| G, I, InOrdine dalla stessa identita del pulsante (entrambi CONSIGLIATO) | ACCOLTO | `SUM(Giacenza)`, `SUM(Impegnata)`, `SUM(InOrdine)` dentro `ks_g`; oggi uguali alla vista, cambia solo con varianti o magazzini |
| Identita assente o doppia: non inventare metriche (ChatGPT testo nuovo, Opus modo a parole) | ACCOLTO forma Opus | `BuildFromValuesExplicit(0,0,0,0,0,1)` = «Non disponibile» senza numeri; nessun testo o CSS nuovo |
| Soglia «Pochi pezzi»: `ScortaMinima` della vista come la scheda | ACCOLTO | `articolo.aspx.vb:1483`; catalogo senza `ScortaMinima` = divergenza preesistente (0 righe > 0), riga di registro |
| Togliere controlli legacy e ciclo del `PreRender` | ACCOLTO | unici usi nel `PreRender`; resta `lblLinee.Text` |
| S01 di `Test-WishlistUnavailableBuy` alla lettera (entrambi) | ACCOLTO | testo atteso aggiornato con conteggio, filtri e netto invariati; M7 resta |
| «Oracolo contraddittorio» (ChatGPT BLOCCANTE) | SCARTATO | L02 legge l'`aria-label` della sola cella stock; L04 tratta «In arrivo» come senza pezzi; nessun «mai 1» |
| Fatto 3 non verificabile (ChatGPT) | SCARTATO | `05-risultati.md` |
| Netto frazionario fra 0 e 1 | RIMANDATO | AVAILABILITY-FRACTION-TEXT-1A (0 giacenze frazionarie) |
| Layout a schede del telefono mai attivo, quantita/spunte dopo un rifiuto, messaggio con 0 righe | RIMANDATO | nuove righe WISHLIST-MOBILE-CARDS-1A e WISHLIST-FORM-STATE-1A |
| Gestionale | SCARTATO | sola lettura di colonne esistenti, nessuno schema o routine |

Piano: `wishlist.aspx.vb` (sottoquery `ks_g` con tre somme e tre colonne proiettate, funzione `WishlistAvailabilityHtml`, ciclo legacy del `PreRender` e campi `DispoTipo`/`DispoMinima` non piu usati tolti), `wishlist.aspx` (colonna con un solo Literal; dopo la misura nel browser, come chiesto da Opus, un blocco `<style id="ksWishlistStockStyles">` con `white-space: nowrap` su etichette e stato: con `overflow-wrap:anywhere` del blocco la colonna si stringeva a 102 px e le parole si spezzavano, righe fino a 312 px).
Manifest: questi due file, `Tools/Test-WishlistStockDisplay.ps1` (nuovo), `Tools/Test-WishlistUnavailableBuy.ps1` (S01), registro, Masterplan, `docs/decisioni/WISHLIST-STOCK-DISPLAY-1A.md`.
Oracolo: sorgente + LAB HTTP: blocchi attesi per 20063, 21959, 18503, 22070 nella cella stock; nessun `<font>` o pallino legacy; stato senza pezzi esattamente dove il pulsante e spento; stesso blocco della scheda prodotto. Browser 390/1024/1280: nessun contenuto fuori dalla cella, altezze delle righe e ViewState confrontati con la stable.
Mutazioni: M1 giacenza della vista, M2 impegnata a 0, M3 InOrdine della vista, M4 sottoquery senza magazzino, M5 Literal `Mode="Encode"` (anche nel browser), M6 modo numerico con identita assente, M7 ViewState attivo, M8 stato senza `nowrap` (anche nel browser).
Limiti: nessuna variante sul LAB (identita mista solo nel sorgente); parita con la scheda vale finche la scheda sceglie la stessa riga; layout del telefono invariato (tabella orizzontale).

## Esito

A, SOURCE (06/12/2026). `Tools/Test-WishlistStockDisplay.ps1` rosso sulla stable c3ebbbc9 (3 controlli di sorgente; LAB: 8, celle con «11», «1», «0» in rosso), verde dopo: 4 controlli di sorgente con 8 mutanti; LAB con 4 blocchi attesi, parita con il pulsante e con la scheda, ripristino; browser 390/1024/1280 con etichette su una riga, nulla fuori dalla cella, righe 132-134 px (stable 103-129); ViewState 44.012 -> 43.244 caratteri. Mutanti nel LAB: M5 (blocchi codificati due volte, righe fino a 1193 px) e M8 (parole spezzate, righe fino a 312 px) respinti. `Test-WishlistUnavailableBuy` S01 adeguato, verde con LAB. Test correlati senza fallimenti nuovi.
