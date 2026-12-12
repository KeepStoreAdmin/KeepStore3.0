# Decisione BANCASELLA-ATTEMPTS-1A — tentativi della carta in una tabella

Livello L (pagamenti); ChatGPT xhigh; revisore Opus; esecutore Opus 5.5. Base stable d2696e33.

Gate di certezza: PASS con limiti dichiarati (sotto). Punti aperti del revisore chiusi con misure di CODE.

## Punti
- Parser terza parte (ChatGPT, Opus) ACCOLTO: `tentativo=<id>`; 4+ parti = rifiuto; terza parte malformata = id -1 (non legacy).
- Monotonia (BLOCCANTE, entrambi) ACCOLTO: OK finale; KO solo da AVVIATO; KO dopo incasso registrato = nessuna scrittura.
- OK con tentativo malformato/non trovato (Opus, contro ChatGPT) ACCOLTO Opus: la risposta e autentica (decifrata col negozio): si registra l'incasso e il documento va a verifica (StatoPagamentoWeb=1, Pagato=0, esito «BancaSella incasso da verificare»); «Paga adesso» resta chiuso da RpSella. Rifiutarlo perderebbe l'incasso.
- OK con importo o valuta diversi dal tentativo ACCOLTO: stessa verifica manuale, mai «pagato». Senza tentativo (avvii vecchi) resta la regola di oggi (A34) per non lasciare non pagato un ordine pagato.
- Rilascio per id (ChatGPT BLOCCANTE, Opus CONSIGLIATO) ACCOLTO: aggiornamento condizionato a id+documento+AVVIATO; il testo del documento torna indietro solo senza altri AVVIATO.
- Gestionale (fatto 5 SMENTITO) ACCOLTO: `frmDocumento2` legge `bancasella_ordini_pagati` (E-Pay) e RISCRIVE StatoPagamentoWeb/Data/Esito letti all'apertura (righe 5144-5150, 5214-5216, 5924-5926: misurato via gh api). Per questo la guardia autorevole e la tabella, che il gestionale non tocca; il testo sul documento resta per compatibilita.
- Guardia PayPal/«Paga adesso» sulla tabella (Opus CONSIGLIATO) ACCOLTO: query separata in LoadFacts (1146 = nessun tentativo, altro errore = fatti assenti = chiuso), non dentro FactsSql.
- Incasso gia registrato all'avvio (Opus) ACCOLTO: controllato nella transazione di avvio (il percorso di lancio salta CanPayNow).
- Ordine dei lock ACCOLTO: documenti FOR UPDATE, poi bancasella_tentativi, poi bancasella_ordini_pagati; banca sempre fuori transazione.
- Tabella assente ACCOLTO: avvio carta rifiutato (fail-closed); conferme dei vecchi avvii invariate.
- Intestazione «non riuscito» durante un nuovo avvio RIMANDATO (difetto preesistente, task a parte).
- Controllo PayPal fuori dal lock RIMANDATO (preesistente, OPZIONALE).
- `ShopLogin VARCHAR(20)` SCARTATO come difetto: la colonna d'origine e varchar(20).

## Piano
1. Tabella `bancasella_tentativi` (InnoDB, nessuna FK) con script preflight/forward/verify/rollback per taikun/ks_taikun in `docs/BANCASELLA_TENTATIVI_DB_SCRIPTS.md`.
2. `BancaSellaCallback.vb`: parser con tentativo, fatti del tentativo, Decide con RecordForReview/AttemptOnly, StartAttempt/ReleaseAttempt transazionali (stringa di connessione dal chiamante).
3. `KeepStoreRemotePaymentStore.vb`: StartSellaAttempt/ReleaseSellaAttempt (log, errore = 0), SellaOpenAttempt nei fatti; tolte MarkSellaStarted/ReleaseSellaStart e i due SQL.
4. `KeepStoreRemotePayment.vb`: proprieta SellaOpenAttempt e regola in SellaMayBeInFlight.
5. `bancasella.aspx.vb`: avvio con id del tentativo, customInfo con `*P1*tentativo=<id>`, rilascio per id.

## Oracolo
- Unita (Test-BancaSellaCallback): parser P12-P18, Decide con tentativo (OK uguale/diverso/malformato, KO vecchio con B aperto, KO dopo OK, KO poi OK), A34 legacy invariato.
- LAB (harness): avvio concorrente (uno solo), avvio con incasso o con AVVIATO rifiutato, rilascio per id, KO di A con B aperto non fallisce il documento, OK importo diverso = 0/1 con riga, KO poi OK stesso tentativo = pagato.
- Statici (Test-BancaSellaStart, Test-OrderRemotePayment) sui nuovi nomi.
- Mutazioni: filtro id nel rilascio, KO da qualunque stato, confronto importo tolto, controllo AVVIATO all'avvio tolto, guardia tabella in SellaMayBeInFlight tolta.

## Limiti
- Lunghezza massima di customInfo e durata della pagina della banca NON verificate (circa 75 caratteri inviati).
- Tornare ai file vecchi: le conferme con tre parti verrebbero rifiutate (incasso visibile solo nel back office della banca): rollback dei file solo senza pagamenti carta avviati di recente.
- Altri database: finche il programma di Enzo non crea la tabella, la carta su quei siti non si avvia.

## Esito
A, SOURCE (13/12/2026). Test-BancaSellaCallback rosso prima del codice (RecordForReview/AttemptOnly assenti), verde dopo: 61 mutanti, LAB 41 controlli, 10 mutazioni del livello dati rosse. Test-BancaSellaStart 11 mutanti, Test-OrderRemotePayment con LAB 50 mutanti. Script della tabella provati sul LAB (forward ripetibile, verify, rollback con e senza conferma, arresto su database sbagliato). Non pubblicato: prima gli script su taikun (ks_taikun), poi i quattro file.
