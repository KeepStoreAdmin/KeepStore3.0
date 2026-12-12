# Decisione BANCASELLA-START-CONFIG-1A — avvio della carta: negozio giusto, niente dettagli tecnici al cliente

Livello L; ChatGPT xhigh; revisore Opus; esecutore Opus 5.5. Base stable 60e778eb.

## Misura che chiude il punto aperto di Opus (LAB, copia di taikun 07/12)
`Attivo` e `tinyint(1)`, `shopLogin` `varchar(20)`; 2 righe (az. 1 metodo 46, az. 2 metodo 47), attive. Ordini carta dal 2025: 45, di cui **15 del gestionale (OrigineOrdine NULL) con il metodo carta dell'ALTRA azienda** (az. 2 con 46: 8; az. 1 con 47: 7; nessuno pagato). Oggi pagherebbero («Paga adesso») col negozio della loro azienda (`rows(0)` per azienda), ed e il negozio che la conferma della banca richiede (`BancaSellaCallback.Decide`: login dell'azienda del documento). Un filtro rigido sul metodo li bloccherebbe: SCARTATO.

## Punti
- Regola del negozio (ChatGPT/Opus BLOCCANTE 2, riformulato sulla misura): righe dell'azienda del documento con login valido (trim, `^[A-Za-z0-9_-]+$`, non `GESPAY`, distinti con `SameLogin`). Se esistono righe per il metodo del documento, decidono loro: un solo login attivo = quello, altrimenti rifiuto (anche se tutte spente: negozio spento rispettato). Se nessuna riga per quel metodo: l'unico login attivo dell'azienda, altrimenti rifiuto. Funzione pura `BancaSellaCallback.SelectStartLogin`. ACCOLTO.
- Configurazione dopo `Consume` e fuori dal Try (BLOCCANTE 1, entrambi): selezione dopo i controlli del documento e PRIMA di `Consume` e di `MarkSellaStarted`, con Try/Catch proprio (log, messaggio generico). ACCOLTO.
- Messaggi tecnici al cliente (:55, :74, :94, :177, :190, :217, :226): un solo testo «Pagamento con carta non disponibile in questo momento. Riprova piu tardi o contatta il negozio.»; resta il testo di «gia avviato» senza promettere un pagamento in corso. ACCOLTO.
- Valori grezzi della querystring verso la banca (Opus, nessuno l'aveva visto): `idDocumento`, `amount` (`0.00`), `shopTransactionId`, valuta dai valori gia controllati. ACCOLTO.
- «sito»: host della richiesta se e un host dell'azienda del documento (`ChooseReturnHost`), poi `Session("AziendaUrl")` validato allo stesso modo, poi vuoto; mai la querystring. ACCOLTO.
- Token vuoto (OPZIONALE): rifiutato prima del redirect. ACCOLTO.
- Callback invariata (conferme tardive di negozi spenti): ACCOLTO.
- Pie di pagina (commento falso, una riga per azienda): RIMANDATO, resta piu severo e quindi sicuro; riga nel registro.
- Tentativi sovrapposti / KO vecchio: fuori, resta BANCASELLA-ATTEMPTS-1A.

## Manifest e oracolo
`App_Code/BancaSellaCallback.vb` (classe riga + `IsValidStartLogin`, `SelectStartLogin`, `LoadStartRows`), `bancasella.aspx.vb`, `Tools/Test-BancaSellaStart.ps1` (nuovo). Test: funzione compilata su altra azienda, altro metodo, spenta, NULL, spazi, maiuscole, GESPAY, due login, ordine invertito, ripiego; statico: ordine selezione < Consume < MarkSellaStarted, Try attorno alla selezione, nessun valore della querystring nell'Encrypt, nessun `ex.Message`/codice al cliente. Mutazioni: senza filtro azienda, senza Attivo, prima riga sull'ambiguita, ripiego anche con riga del metodo spenta, sito dalla querystring, selezione dopo Consume. Correlati: Test-BancaSellaCallback, Test-OrderRemotePayment, Test-PayPalOrderOriginAndAttempts.

## Limiti
Nessuna prova con la banca vera (servizio esterno). Dominio del cookie non verificato (web.config non letto).

## Esito
A, SOURCE (13/12/2026). Test-BancaSellaStart rosso sulla stable 60e778eb (A00 e B01-B09), verde dopo; 7 mutazioni rosse. Correlati verdi (4). Pagina compilata sul LAB (rifiuto di un documento non valido, 200). Non pubblicato.
