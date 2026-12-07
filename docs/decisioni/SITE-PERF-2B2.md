# Decisione SITE-PERF-2B2 — elenchi «Ambito di ricerca» e carrello laterale fuori dal ViewState (L)

livello L | ChatGPT xhigh eseguita | revisore Opus eseguito | esecutore Opus 5.5 high

## Punti
- A (elenchi legati in OnInit a ogni richiesta, `EnableViewState="false"` su `product_cat` e `product_cat_mobile`): ACCOLTO. ChatGPT CONFERMATO con condizioni, Opus CONFERMATO. Prova: `Cerca` (Page.master.vb:2404-2436) legge `SelectedValue` dopo LoadPostData; le voci create in OnInit esistono prima di LoadPostData, quindi la scelta inviata si applica. Premessa del pacchetto «il valore non e letto dal server» SMENTITA (vale solo per il percorso con JS).
- B (`EnableViewState="false"` sul MiniCart in Page.master:109): ACCOLTO. MiniCart si ricostruisce in PreRender; `catalog_cart_async.aspx.vb:276` cerca il controllo per ID e le tre pagine asincrone hanno gia il ViewState spento a livello pagina.
- Menu letto una sola volta per richiesta (Opus CONSIGLIATO): ACCOLTO. Campo privato con il menu di LoadCatalogMenuCached, usato da OnInit, BindHeaderData e PreRender.
- Try/Catch nel legame (Opus OPZIONALE): SCARTATO. L'esposizione e quella di oggi (il PreRender dei postback legge gia lo stesso menu).
- BaseUrl non vincolato (ChatGPT BLOCCANTE): gia risolto nel test (LAB_ONLY, solo `https://www.taikun.it:18843/`). Opus SMENTITO sul file attuale.
- Payload del carrello laterale cieco (ChatGPT BLOCCANTE): gia risolto. Si normalizzano solo `requestId=`, `rowId=` e `ksMiniQty_`; operazione, articolo e quantita restano nel confronto.
- Tre righe non garantite (ChatGPT CONSIGLIATO): gia risolto con L00, che vuole tre articoli a quantita 1.
- Mutanti (ChatGPT e Opus): ACCOLTO. M06 era rotto; ora inserisce di nuovo `BindSearchCategories(catalogMenu)` in BindHeaderData. Aggiunto M07, legame nel Page_Load.
- Sanita della fotografia (Opus): ACCOLTO. In cattura si vuole `elenchi == 2` sulla HOME, cosi la stable prova che il controllo L01 morde.
- Contatti e promozione dopo un postback (Opus): ACCOLTO. Si salvano href e testo di `hlSupportPhoneTop`, `hlSupportEmailHeader` e `litFreeShippingTop` dopo il postback e si confrontano con la stable. Restano legati al GET e conservati dal ViewState dell'intestazione, che non si spegne.
- Fixture di `Tools/Test-MobileSearchReachability.cjs` (Opus): ACCOLTO. La fixture legava gli elenchi nel Load solo al GET; ora li lega in `Handles Me.Init` come il codice reale, altrimenti dopo la modifica il postback desktop perde st/ct.

## Menu cambiato fra GET e POST
Se l'ambito scelto non esiste piu nel menu, la ricerca di riserva non va su un URL vecchio. Usa l'ambito della pagina corrente, cioe la voce selezionata dalla query in OnInit, oppure «Tutti i settori», e conserva il testo. EventValidation resta invariata. Una pagina con ViewState spento a livello di pagina ora conserva l'ambito scelto: e un miglioramento.

## Piano
1. SiteHeader.ascx: `EnableViewState="false"` sui due elenchi.
2. SiteHeader.ascx.vb: `OnInit` con `BindSearchCategories(HeaderCatalogMenu())` poi `MyBase.OnInit(e)`; la chiamata si toglie da BindHeaderData.
3. Page.master:109: MiniCart con ViewState spento.

Manifest: questi 3 file, `Tools/Test-SitePerf2B2.ps1`, `Tools/Test-MobileSearchReachability.cjs` e i documenti.

## Oracolo
- Sorgente: S01-S03 e 7 mutanti.
- LAB: L00-L08, con la fotografia della stable presa prima di copiare i file.
- Prima della modifica, sulla stable: L01 e L02 rossi.
- Dopo: tutto verde.
- Mutanti sul LAB: elenchi di nuovo con ViewState (L01 rosso); legame solo al GET (L06/L07 rossi).

## Criterio di successo
- HOME senza carrello: almeno -18 KB di ViewState.
- Crescita per riga del carrello sotto 200 caratteri.
- Elenchi, carrello laterale, ricerca e contatti identici alla stable.

## Limiti
- Il punto 1 (compressione) resta nella riga del registro.
- Prova a 1280 px sul LAB; la ricerca del telefono e provata con l'URL GET.
- `Test-MobileSearchReachability.cjs` non gira su questa macchina: manca il modulo playwright, e con uno stub fallisce gia sulla stable (`BASELINE_MASTER_RENDER_FAILED`). La fixture e corretta ma non provata in esecuzione.
- HEADER-SEARCH-BUTTON-1A va DIFFERITO: senza JS la ricerca dal computer non fa nulla (misurato) e il valore e basso.
