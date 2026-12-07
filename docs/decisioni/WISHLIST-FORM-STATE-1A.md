# Decisione WISHLIST-FORM-STATE-1A (livello L, alzato da M)

Livello: L (ChatGPT e Opus concordi: decide quali spunte e quantita partono nel prossimo invio al carrello; AGENTS.md Livelli). ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5 high.

## Punti
1. Valori postati disponibili a LoadComplete (GridView1 con ViewState acceso, nessun DataBind prima, i gestori gia li leggono :286, :406): ACCOLTO (Opus, misura L01: il gestore legge 9999). `Request.Form` non serve.
2. Ripristino nel ramo acquistabile del RowDataBound, prima del `Return` di :370 (dopo sarebbe irraggiungibile): ACCOLTO (entrambi).
3. Id che compare due volte: escluso del tutto, non «primo vince»: ACCOLTO (ChatGPT).
4. Mappa valida per entrambi i DataBind (:122 e :136): ACCOLTO (Opus C2), controllo di sorgente.
5. Nessun ripristino dopo esito Unconfirmed, come il catalogo (`articoli.aspx.vb:2236-2237`): ACCOLTO (Opus C1). Verificato: la stessa richiesta riusa lo stesso id (progressivo per impronta, `CartMutationIdempotencyService.vb:257-272`), protetta solo finche l'intento indeterminato non scade; dopo, spunte ripristinate = possibile doppia aggiunta. Il flag si mette nei due gestori sull'esito (copre anche il ramo eccezione, che non passa da ResolveWishlistFailure).
6. Messaggio in un `phFeedback` fuori da `phTable`, prima di `phEmpty`: ACCOLTO (entrambi).
7. `MaintainScrollPositionOnPostback="true"` (wishlist.aspx:1) lascia il messaggio fuori schermo: ACCOLTO (Opus C4), `MaintainScrollPositionOnPostBack = False` quando si mostra il messaggio; misura sul LAB con il messaggio dentro la finestra.
8. Pager e righe per pagina: regola di azzeramento SCARTATA. Chiave = articolo, si rimette solo cio che il cliente ha scritto per quello stesso articolo; nessun ripristino compra nulla da solo (Opus).
9. Varianti: il fatto 6 del pacchetto era impreciso (una riga variante si compra come TCId -1, `IsWishlistRowPurchasable` non guarda TCid): preesistente, gia in coda (Masterplan, «wishlist.TCid ignorato dal carrello»), RIMANDATO; il ripristino non lo peggiora.
10. Successo = redirect, scelte delle altre righe perse (PRG come oggi): ACCOLTO come limite dichiarato, non decisione commerciale.
11. Troncare il testo ripristinato (Opus O1): SCARTATO, il TextBox codifica `value` e il cliente deve vedere cosa ha scritto.
12. Oracolo (entrambi BLOCCANTE/CONSIGLIATO): ACCOLTI parte sorgente con mutazioni e uscita 1 a zero controlli; ripristino fedele della wishlist di PROVA (misurato: 3 colonne `id_wishlist,id_utente,id_articolo`, nessun trigger; il test si ferma se le colonne cambiano e reinserisce con lo stesso `id_wishlist`, L05 confronta righe intere); X sulla prima riga (14147) cosi 20063 cambia posizione; 21959 spenta riaccesa e spuntata via JS prima dell'invio; carrello confrontato dopo ogni POST; L04b pagina vecchia con righe, wishlist svuotata nel DB, clic senza spunte.

## Piano
`wishlist.aspx`: `asp:PlaceHolder phFeedback` prima di `phEmpty`. `wishlist.aspx.vb`: campi `_wishlistPostedState` (Dictionary id -> (testo, spunta)) e `_wishlistKeepPostedState`; `CaptureWishlistPostedState()` in `BindWishlistDeterministically` prima del primo DataBind, solo su postback; ripristino in RowDataBound nel ramo acquistabile; `ForgetWishlistPostedState()` sugli esiti Unconfirmed; `ShowWishlistFeedback` scrive in `phFeedback` e spegne lo scroll.

## Oracolo e mutazioni
`Tools/Test-WishlistFormState.ps1`: sorgente S01-S06; mutanti: ripristino su tutte le righe, messaggio in phTable, cattura dopo il DataBind, nessun azzeramento su Unconfirmed, mappa svuotata dopo il primo bind, duplicati non esclusi, scroll mantenuto. LAB 1280/390 L01-L04, L04b, L05.

## Successo e limiti
Successo: test verde su LAB e copia pulita, rosso sulla stable, mutanti uccisi, test correlati wishlist verdi. Limiti: Chromium; varianti non sul LAB; esito Unconfirmed non riproducibile sul LAB (solo sorgente).
