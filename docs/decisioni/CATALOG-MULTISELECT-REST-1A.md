scelte: livello L (id di idempotenza del carrello dal catalogo), ChatGPT xhigh, revisore Opus, esecutore Opus 5.5 high.

# CATALOG-MULTISELECT-REST-1A - decisione

## Fatto (LAB, stable 3fbfdba0)
Doppio clic (100-300 ms) su «Aggiungi selezionati»: il secondo POST ha delta 0 (obiettivo meno carrello, `articoli.aspx.vb:2516`), esce senza redirect (`:2191-2197`) e la pagina ridisegnata conserva l'id gia `completed`. Ogni aggiunta successiva da quella pagina: `Collision` → «Non è stato possibile aggiornare il carrello. Riprova.», oppure (stesso delta, per esempio A da 1 a 2) `Completed` → «Carrello già aggiornato.» e nulla aggiunto, fino alla scadenza della voce (15 minuti, `CartMutationIdempotencyService.vb:28`). Messaggio con lista vuota: il pannello `ksMultiFooter` si nasconde (`:1454-1456`) e con lui l'etichetta (`articoli.aspx:509`).

## Punti
- A (rinnovo dell'id gia speso): ACCOLTO da tutti. In `Page_PreRender` (gira su ogni ridisegno, anche l'errore del prezzo `:2887`; non gira dopo il successo, `Me.Visible = False` `:2299`), prima del controllo del prezzo: se l'id del campo e `completed`, nuovo id. Solo `completed`: `pending` (dimenticato dopo un rifiuto certo), `processing`, `indeterminate` invariati (ChatGPT D3, Opus C6; regola di KEEP-1A confermata, nessuna decisione PO aperta). Nessuna condizione `IsPostBack` (mutante equivalente, ChatGPT/Opus).
- Opus c1 + CONSIGLIATO 3, ChatGPT CONSIGLIATO: ACCOLTO. Nuova `CartMutationIdempotencyService.IsCompletedIntent` di sola lettura: `NormalizeRequestId`, `GetRegistry(session, False)`, `State = "completed"`; senza `IsUsableContext` (verificato `:696-697`: `ResolveForMutation`, query e cookie a ogni postback), senza `Prune`, senza impronta.
- B: il rinnovo dopo una `Collision` su voce completata avviene gia con A (il POST rifiutato non viene rieseguito). Nessun rinnovo dentro `RegisterCatalogCartIntent` (mutante).
- C con `lblMultiSelectFeedback.Visible`: SCARTATA (ChatGPT, Opus: `Visible` del figlio e False col padre nascosto; ViewState). Opus BLOCCANTE 2 ACCOLTO: campo `multiSelectFeedbackShown` impostato in `ShowMultiSelectFeedback`; `ksMultiFooter.Visible = hasItems OrElse multiSelectFeedbackShown`; titolo, testo e passi in un `PlaceHolder` server `phMultiFooterIntro` e `btnAggiungiSelezionati` visibili solo con risultati; etichetta fuori dal PlaceHolder. Spostare l'etichetta fuori dal pannello: SCARTATO (cambia la resa normale).
- Opus CONSIGLIATO 4: ACCOLTO, `EnableViewState="false"` sull'etichetta (un messaggio vecchio non torna dopo un altro postback).
- Oracolo del reinvio vuoto (BLOCCANTE di entrambi): ACCOLTO. Dopo il doppio clic e la seconda riga, A portato a 2 con un'aggiunta nuova, poi reinvio dei byte del primo POST (A=1, id vecchio, delta -1): carrello invariato (`Collision`). Un mutante che toglie la voce o rinnova dentro il registro lo farebbe scendere a 1. Variante di Opus (rimozione con utente collegato) non necessaria: stessa forza, nessun login.
- Prova che il secondo POST arriva: messaggio «già presenti nel carrello» nella pagina finale (ChatGPT CONSIGLIATO).
- Opus c4 (avviso del POST1 nel ridisegno del POST2) e C5 (messaggio a 390 px con lista vuota): MISURATI nell'implementazione, riportati nell'esito.
- Opus c3: `Test-CatalogMultiselectKeep` S03 resta verde (rinnovo fuori da `ProcessSelezioneMultipla`); `FailCatalogQuantityOnePrices` non cambia (test RangeFacetAlias/VariantQty1Parity intatti).
- `btnSearch` dell'intestazione, `enterkeyhint`, `AddToCartFromItem` (codice morto, Fatto 5), link di ricarica dopo `indeterminate` (Opus OPZIONALE 7): RIMANDATI, nuova riga HEADER-SEARCH-BUTTON-1A per i primi due.

## Manifest
`articoli.aspx` (PlaceHolder, Visible del pulsante, EnableViewState), `articoli.aspx.vb`, `App_Code/CartMutationIdempotencyService.vb`, nuovo `Tools/Test-CatalogMultiselectRest.ps1`, documenti (registro, Masterplan, `docs/decisioni/`).

## Oracolo (rosso sulla stable)
Sorgente con mutanti: senza rinnovo; rinnovo anche di `indeterminate`/`pending`; `IsCompletedIntent` con `IsUsableContext`, `Prune` o `GetRegistry(..., True)`; pannello legato a `lblMultiSelectFeedback.Visible`; pulsante visibile senza risultati; etichetta con ViewState. LAB `?st=11&disponibile=1` 1280 px: doppio clic a 150 ms → `Ax1`, «già presenti», id nuovo; seconda riga → `Ax1,Bx1` senza «Riprova»; A a 2; reinvio del primo POST → invariato; POST a ricerca vuota → messaggio presente, nessun pulsante; carrello invariato.

## Successo e limiti
Successo: test verde, rosso sulla stable, Test-CatalogMultiselectKeep, SitePerf2C3, CatalogUnavailableBuy -Lab verdi, CI verde. Limiti: la protezione dei vecchi POST dura quanto la voce (15 minuti / 64 voci, invariato); dopo `indeterminate` la pagina resta bloccata come oggi; lista resa invisibile prima del suo PreRender (`:4831`) non ricalcola il pannello (caso limite).

## Esito
A, SOURCE. `Tools/Test-CatalogMultiselectRest.ps1` rosso sulla stable (sorgente + 6 casi LAB), verde dopo (sorgente, 8 mutanti, 8 casi LAB); mutante LAB «la lettura toglie la voce» intercettato dal reinvio (21733 da 2 a 1). Misure di Opus: c4 nessun avviso del primo POST nel ridisegno (solo «già presenti», vero); C5 a 390 px il messaggio con lista vuota sta 154 px sotto lo schermo, sotto «Non abbiamo trovato prodotti» (come nel caso normale sta sotto la lista): limite dichiarato. Correlati: CatalogMultiselectKeep, SitePerf2A, SitePerf2C3 (un ritardo sopra soglia al primo giro, verde al secondo), CatalogUnavailableBuy, CatalogQtyEnter -Lab verdi; VariantQty1Parity e CatalogSearchFacetState verdi; CatalogRangeFacetAlias fallimento noto. Non pubblicato: `articoli.aspx`, `articoli.aspx.vb`, `App_Code/CartMutationIdempotencyService.vb`.
