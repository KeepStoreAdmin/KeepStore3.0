scelte: livello L (carrello), ChatGPT xhigh, revisore Opus, esecutore Opus 5.5.

# WISHLIST-UNAVAILABLE-BUY-1A - decisione

Fatti misurati: LAB, PROVA (utente 5630, login 2154), 21959 G1 I1 -> netto 0, pulsante acceso, POST -> 200 senza messaggio, carrello invariato; 20063 con «1,5» -> riga carrello Qnt 1,5 (cancellata); `Decimal.Parse("1.5", Number, it-IT)` = 15; indice unico idxTC (MagazziniId, ArticoliId, TCid), 0 duplicati sul LAB; il carrello compra solo TCId -1 sul magazzino 1 (OrderInventoryAvailabilityService.vb:179-200).

Punti
- C1 ChatGPT/Opus identita canonica separata dalla riga del rank: ACCOLTO. Sottoquery aggregata su articoli_giacenze MagazziniId=1 AND TCId=-1 (limitata agli articoli della wishlist dell'utente) con COUNT, netto = GREATEST(0, G - I); acquistabile solo con COUNT = 1 e netto >= 1 (regola di cart_add e PR 770).
- C2 esito veritiero: ACCOLTO. ExecuteWishlistCartMutation/Batch restituiscono un esito: Aggiunto, StockInsufficient, Commercial (solo con Succeeded False: AbandonIntent come cart_add.aspx.vb:181-191), Non confermato (Indeterminate/Technical/Nothing/eccezione -> MarkCurrentIntentIndeterminate(ctx, True); decisione di idempotenza non Accepted -> nessuna mutazione, testo neutro). Smentita la frase di ChatGPT D4 «indeterminato gia protetto» (AbandonIntent riporta a pending, CartMutationIdempotencyService.vb:490, 608-611).
- C3 quantita intera lato server: ACCOLTO, anche nel batch. Integer.TryParse(Trim, NumberStyles.None, Invariant) 1..9999; «1.5», «1,5», «abc» -> messaggio, nessuna mutazione.
- C4 messaggio osservabile anche su quantita non valida: ACCOLTO; role="alert" sul validatore esistente (ShowWishlistBatchFeedback generalizzato).
- C5 testo visibile «Non disponibile» (non solo tooltip): ACCOLTO; pulsante, spunta e quantita disabilitati in RowDataBound.
- Contenitore fuori da phTable: RIMANDATO (OPZIONALE: phTable si nasconde solo con 0 righe, un rifiuto non toglie righe).
- D1 Enabled=False e POST forzato: NON VERIFICABILE a priori, non cambia il da farsi; l'oracolo pretende solo carrello invariato (200 o 500 di EventValidation accettati).
- Domanda aperta di Opus «decisione PO sul batch»: non e commerciale; stessa famiglia e stesso file -> ACCOLTO in questo task.
- Quantita digitata persa dopo un rifiuto: RIMANDATO (OPZIONALE). Colonna disponibilita con Giacenza grezza: nuova riga WISHLIST-STOCK-DISPLAY-1A.

Manifest: wishlist.aspx, wishlist.aspx.vb, Tools/Test-WishlistUnavailableBuy.ps1 (nuovo), documenti (registro, Masterplan, decisioni).

Oracolo (Tools/Test-WishlistUnavailableBuy.ps1)
- Sorgente: sottoquery canonica, soglia >= 1 con COUNT = 1, parse intero, MarkCurrentIntentIndeterminate, role alert, testo «Non disponibile». Mutanti: M1 soglia > 0, M2 netto dalla colonna Giacenza del rank, M3 parse Decimal Number, M4 indeterminato trattato con AbandonIntent, M5 nessun messaggio su StockInsufficient, M6 role tolto.
- LAB (-Lab, UUID e guardia controllati prima di ogni scrittura): wishlist con 21959 (netto 0), 18503 (scrittura di prova Impegnata 0,5 / 0 / 1), 20063 (controllo, netto 4). Spento: 21959, 18503 a 0,5; acceso: 18503 a 1, 20063. Pagina vecchia: GET con 18503 acceso, poi netto 0, clic -> messaggio di disponibilita con role alert, carrello invariato. POST forzato su 21959 -> carrello invariato. 20063 con «1.5», «1,5», «abc» -> messaggio quantita, carrello invariato; con «2» -> 302 e riga nuova Qnt esatta 2 TCId -1. Batch 20063+18503 (netto 0) -> messaggio e carrello invariato. Ripristino: riga 18503 intera, wishlist e carrello di PROVA (righe preesistenti confrontate).
- Mutanti nel LAB: M1 (18503 a 0,5 acceso), M3 («1.5» aggiunge 15), M5 (pagina vecchia senza messaggio).

Successo: rosso sulla stable, verde sul LAB e sul worktree pulito, mutanti respinti, CI verde.
Limiti: esito indeterminato non riproducibile via HTTP (solo sorgente); varianti positive assenti sul LAB (solo mutante M2).

## Esito

A, SOURCE (06/12/2026). `Tools/Test-WishlistUnavailableBuy.ps1` rosso sulla stable 9498d7b4 (6 controlli di sorgente, 11 nel LAB), verde dopo: 13 di sorgente con 7 mutanti, 17 nel LAB con giacenza, wishlist e carrello di PROVA ripristinati; mutanti M1 (soglia > 0), M3 (parse con migliaia), M5 (nessun messaggio) respinti nel LAB. Non pubblicato: file `wishlist.aspx`, `wishlist.aspx.vb`. Residui: WISHLIST-STOCK-DISPLAY-1A.
