# Decisione CATALOG-MULTISELECT-KEEP-1A (L) — «Aggiungi selezionati» dopo un rifiuto

Livello L, ChatGPT xhigh, revisore Opus, esecutore Opus 5.5 high. Base 79cc48ca.

## Punti
1. ACCOLTO (A, ChatGPT H1, Opus 4): la selezione inviata si fotografa una volta all'inizio di `ProcessSelezioneMultipla` (`CaptureCatalogMultiSelectState`) e si riapplica nel legame della scheda dopo l'override della quantita del carrello (`articoli.aspx.vb:1735`), con chiave `articolo|TCId` letta con le STESSE funzioni del POST (`GetArticoloIdFromContainer`/`GetTCIdFromContainer` sull'elemento appena legato; TCId <= 0 → -1), non `model.TCId` (con `inpromo` preferisce `PromotionTCId`, `:4312-4316`). Prova: ItemDataBound gira dopo il DataBind dell'elemento, quindi `hfID`/`hfTCId` in linea sono gia valorizzati.
2. ACCOLTO (Opus c2): due proprieta nuove di ProductCard usate solo in `SyncLegacyServerControls` (`LegacyQuantityOverride`, `LegacyMultiSelectChecked`); `QuantityText` resta quella del carrello (alimenta i pulsanti Acquista, `ProductCard.ascx.vb:271-286`). Spunta solo se `Purchasable`.
3. ACCOLTO (B, Opus 3, H4 limitata; SCARTATA H3): nel ramo del batch fallito si segue la regola gia in `cart_add.aspx.vb:239-252`. Annullamento certo = `Not Succeeded`, `Items.Count = 0`, `FailureKind` `Commercial`/`StockInsufficient` (prova: arrivano solo da rollback confermato `CartMutationService.vb:439`+`:947-950` o dal rifiuto prima della transazione `:265`): `AbandonIntent` e poi nuovo `CartMutationIdempotencyService.ForgetAbandonedIntent`, che toglie la voce SOLO se ancora `pending` (stesso id riusabile, registro non cresce, saturazione a 64 evitata). Altrimenti `MarkCurrentIntentIndeterminate(..., True)` e il messaggio di `cart_add` («Non è stato possibile confermare l'aggiornamento. Aggiorna il carrello e riprova.»), selezione NON ripristinata (esito ignoto). Nessun rinnovo su `Collision` (ChatGPT/Opus BLOCCANTE). Messaggio per giacenza insufficiente come `cart_add`.
4. ACCOLTO: con `Completed` («Carrello già aggiornato») la selezione non si ripristina (ChatGPT H1). Gli altri rifiuti (dati non validi, gia presenti, nessuna selezione, collisione, in corso) la ripristinano.
5. ACCOLTO (BLOCCANTE oracolo): confronto esatto per articolo|quantita, vero reinvio dei byte del POST (FormData catturato al submit, `fetch` con gli stessi cookie), righe del carrello esatte; `Test-SitePerf2A` passo 4 ora esige il ripristino (99999 → 9999).
6. RIMANDATO (Opus CONSIGLIATO): Invio nella quantita attiva `btnSearch` dell'intestazione (primo submit di `form1`, `06-stable.txt`): ricerca vuota, filtro perso, nulla aggiunto. Causa diversa (pulsante predefinito); `Panel DefaultButton` scartato qui perche `WebForm_FireDefaultButton` non esclude i `<button>` delle schede (Invio su «+»/Acquista sarebbe dirottato). Nuova riga CATALOG-QTY-ENTER-1A. La meta «lettere bloccano l'invio» della riga: non riprodotta col percorso reale (blur, `03-stable.txt` A).
7. RIMANDATO (OPZIONALE): messaggio invisibile con lista vuota (`:1443-1445`); stesso blocco in `AddToCartFromItem` (non collegato); doppio clic → «già aggiornato» con id vecchio (non misurato). Annotati nel registro.
8. SMENTITO nel pacchetto: `03` caso B non partiva da carrello vuoto (cnt 2, ChatGPT). «Ritentare non serve mai»: vale per contenuti diversi (ChatGPT).

## Manifest
`articoli.aspx.vb`, `Public/ui/controls/ProductCard.ascx.vb`, `App_Code/CartMutationIdempotencyService.vb`, nuovo `Tools/Test-CatalogMultiselectKeep.ps1`, `Tools/Test-SitePerf2A.ps1`, documenti (registro, Masterplan, `docs/decisioni/`).

## Oracolo
Sorgente S01-S04 con mutanti: senza ripristino; ripristino prima dell'override del carrello; chiave `model.TCId`; Forget anche per `Technical`; Forget di ogni stato; ripristino dopo `Completed`; spunta senza `Purchasable`. LAB su `?st=11&disponibile=1` e `?q=cavo&disponibile=1`: rifiuto per giacenza → messaggio, carrello invariato, spunte e quantita (anche riga non spuntata) uguali per articolo; nuovo tentativo valido → redirect e carrello esatto; reinvio dei byte del POST rifiutato e di quello riuscito → carrello invariato; quantita 99999 → «dati non validi» e selezione con 9999. Rosso sulla stable.

## Criterio e limiti
Successo: test verde, Test-SitePerf2A/2C3/CatalogUnavailableBuy -Lab verdi, CI verde. Limite: `Indeterminate`/`Technical` provati solo sul sorgente (non riproducibili sul LAB).

## Esito
A, SOURCE. Test-CatalogMultiselectKeep (sorgente 8 mutanti; LAB 2 pagine: selezione conservata per articolo, nuovo tentativo aggiunto, reinvii senza effetto), rosso sulla stable; Test-SitePerf2A aggiornato e verde; SitePerf2C3, CatalogUnavailableBuy -Lab verdi; correlati senza nuovi fallimenti. Resti in CATALOG-QTY-ENTER-1A.
