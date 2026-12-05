# Decisione SIDECART-FEEDBACK-1A (05/12/2026)

Livello L (esito delle mutazioni del carrello), ChatGPT xhigh, revisore Opus completo, esecutore Opus 5.5. Base 75f548b6. Difetto riprodotto sul LAB (`01-misure-lab.txt`): dopo «−» nel cassetto e dopo «Acquista» con numero uguale o minore la pagina dice «Prodotto aggiunto al carrello».

| Punto | Esito | Prova |
| --- | --- | --- |
| A quantita precedente dal servizio (entrambi) | ACCOLTO | `CartMutationService.vb:503-504,535` gia filtra e somma `existing` nella transazione; nuova `PreviousQuantity` nel risultato del ramo set e del ramo batch (`SumQuantities(plan.ExistingRows)`); `catalog_cart_async` serializza un dizionario (`:156-189`), nessun contratto cambia |
| Fatto 7 «solo aggiunte» (entrambi) | SMENTITO, corretto | `aggiungi.aspx.vb:86-91`: diminuzione con ritorno alla scheda = riga `ks_pdp_cart_quantity_update` sotto la quantita (`articolo.aspx.vb:3073-3094`, «Quantità aggiornata: N pezzi nel carrello.») |
| Un solo modo per la diminuzione sulla scheda (Opus c1) | ACCOLTO | `cart_add` scrive la stessa chiave quando torna a `articolo.aspx` dello stesso articolo (id dalla URL di ritorno); la scheda la gia mostra e controlla articolo/variante; `articolo.aspx.vb` non cambia |
| Diminuzione altrove (cassetto senza script) | ACCOLTO | toast tipo `updated`: «Quantità aggiornata» / «<nome>: quantità aggiornata nel carrello.» + stato di oggi |
| Quantita uguale: «aggiornata» e falso (entrambi) | ACCOLTO | tipo `unchanged`: «Già nel carrello» / «<nome> è già nel carrello con questa quantità.» |
| Ramo `Else` del master = `multi` (entrambi) | ACCOLTO | `updated`/`unchanged` passano dal ramo per articolo di `single`, cambiano solo titolo e messaggio |
| Messaggio differito del cassetto anche dopo «+» (Opus c2, ChatGPT E) | ACCOLTO | il cassetto invia con `fetch` = `Sec-Fetch-Mode: cors`, l'invio nativo = `navigate`: `cart_add` non salva messaggi se l'intestazione c'e e non vale `navigate` (il cassetto mostra gia l'esito); senza intestazione (browser vecchi) come oggi; JS invariato. E il caso da cui nasce il task |
| Messaggio vecchio accanto a «non aggiunto» (Opus c3) | ACCOLTO | dopo `TryAcquireIntent` riuscito si svuotano i sei campi e la chiave della scheda, come `aggiungi.aspx.vb:271` |
| `cart-add` con quantita negativa = «aggiunto» (Opus c4) | ACCOLTO | stesso confronto `Quantity` vs `PreviousQuantity` per `cart-add` e `cart-set` |
| Replay completato non scrive (domanda 5) | CONFERMATO | `cart_add.aspx.vb:269-276` |
| `aria-live` presente al caricamento (domanda 6) | LIMITE | gia prima, uguale per tutti i testi; non decide il task |
| «Nel carrello attivo» con TCId -1 = somma delle varianti (Opus c6) | LIMITE | `Page.master.vb:2289-2293`, invariato |
| M05 sopravvive, prove senza controlli (entrambi, BLOCCANTE oracolo) | ACCOLTO | `cart-add` nativo con script disattivati (`Emulation.setScriptExecutionDisabled`) su un pulsante nativo; tempo scaduto = errore; pulizia nel `finally` |
| Varianti e righe duplicate 2+3->4 | RIMANDATO (prova) | il LAB anonimo non permette di creare righe duplicate dal sito; la somma e la stessa usata dal controllo di giacenza (`:535`) e dallo snapshot (`CartStateSnapshotProvider.vb:103`); dichiarato fra i limiti |

Piano: `CartMutationService.vb` (proprieta `PreviousQuantity`, due assegnazioni); `cart_add.aspx.vb` (svuota il messaggio dopo l'intento, filtro `Sec-Fetch-Mode`, scelta single/updated/unchanged/riga della scheda); `Page.master.vb` (`updated`/`unchanged` nel ramo per articolo).
Manifest: i tre file, `Tools/Test-CartFeedbackKind.ps1` (nuovo), registro, Masterplan, `docs/decisioni/SIDECART-FEEDBACK-1A.md`.
Oracolo (`Test-CartFeedbackKind.ps1`): sorgente con mutanti M01 `PreviousQuantity` non valorizzata, M02 uguale trattato come aumento, M03 master che scarta `updated`, M04 filtro `Sec-Fetch-Mode` tolto, M05 `cart-add` sempre `updated`; LAB (server vero, controlli con quantita dal server): cassetto con script «+» e «−» poi pagina nuova = nessun messaggio; script disattivati: `cart-add` nativo = «Prodotto aggiunto», «Aggiorna» del cassetto in diminuzione = «Quantità aggiornata», uguale = «Già nel carrello»; scheda 1->3 «aggiunto», 3->3 «Già nel carrello», 3->1 riga «Quantità aggiornata: 1 pezzo nel carrello.» senza toast; cassetto «+» poi «Acquista» oltre la giacenza = nessun toast «aggiunto».
Successo: test nuovo verde (rosso prima), CI e precompilazione verdi, test correlati del carrello verdi. Limiti: LAB azienda 1, anonimo, nessun lettore di schermo, duplicati non provati dal sito.

## Esito

A, SOURCE non pubblicato. Test nuovo rosso prima (9 fallimenti sul codice di 75f548b6), poi verde: sorgente con 5 mutanti presi, LAB 22 controlli con il server vero. Correlati: nessun fallimento nuovo; `Test-SideCartQtyStepper` fissava la vecchia chiamata e ora fissa `StoreStandardFeedback`; tre test che richiedono parametri non passati dal runner registrati fra i fallimenti noti (uno verificato su un worktree pulito della stable). Limiti: LAB azienda 1, anonimo, nessun lettore di schermo, righe duplicate non create dal sito.
