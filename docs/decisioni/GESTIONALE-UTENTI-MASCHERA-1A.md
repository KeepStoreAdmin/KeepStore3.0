# Contratto GESTIONALE-UTENTI-MASCHERA-1A — Clienti e Fornitori, maschera nuova (P2)

Livello L. ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh, esecutore Fable 5.2. Data: 24/12/2026. Bozza v6 approvata dal PO il 23/12/2026.
**Passo 2a FATTO** (gestionale `KeepStoreRepo` `master` `b6e681f`, non rilasciato). Passi 2b-2f NON AVVIATI: ognuno passa dalla catena completa.

## Come è fatta (passo 2a)
- `frmListaUtenti2` resta la finestra aperta dal menu; col profilo «Clienti e Fornitori» ospita `ElencoClientiFornitori` (pannello). Agenti, Operatori e Corrispettivi restano sulla maschera di prima; `frmUtente` non è toccata.
- `frmClienteScheda` (finestra propria, DESIGN TIME) si apre solo con `Apri(proprietario, famiglia, id, idSalvato)`: id -1 = nuovo; prende e lascia il blocco; torna Vero se c'è da rileggere l'elenco.
- `ClientiFornitori.vb`: permessi, letture, regole per paese, controlli, doppioni, salvataggio in una transazione (`Salva` torna Salvato, Rifiutato o Incerto).
- Permessi: quelli di `frmListaUtenti2` per l'elenco (negato, sola lettura), `frmUtente` diverso da negato per «Nuovo»; un errore di lettura dei permessi vale negato.
- Lingua, EORI e `Sospesa` si leggono e si scrivono solo se la tabella e la routine li hanno (script di P1); senza, la scheda funziona con lo schema di oggi.
- Azienda: scelta obbligatoria in «Nuovo», mai presa dal valore globale. «Nessuna esenzione» = -1.
- Paesi: ricerca del CAP solo per Italia e San Marino; SDI `XXXXXXX` per l'estero, `2R4GTO8` per San Marino, tolto quando la nazione torna Italia; VIES solo nell'Unione Europea, riempie solo i campi vuoti, scarta le risposte arrivate tardi.
- Concorrenza: prima di `ModUtenti` la riga si rilegge e si confronta con quella aperta; le tabelle collegate no (limite dichiarato fino al passo 2b).

## Passi che restano
| Passo | Che cosa | Note |
|---|---|---|
| 2b | Sedi «elenco e scheda», «Non usare più» (`Sospesa`), sede principale che segue l'anagrafica | decisione del PO aperta: seguire da sola con avviso, oppure chiedere quando la sede è già in un documento (23.361 documenti citano 2.492 sedi) |
| 2c | Banche «elenco e scheda», controllo dell'IBAN | |
| 2d | Rapporto e Agenti a campi | con P4 (sconto extra, fine di `ConOfferta`) e P5 (sub agente); decisione del PO aperta: agenti anche per i fornitori |
| 2e | Accesso web e Situazione | unicità delle credenziali e invito: oggi `NewLogin` resta com'è |
| 2f | Permessi per azione dalla maschera dei permessi | oggi i tasti dell'elenco nuovo non sono impostabili uno per uno |

## Dati
- I 34 valori storici del campo `Msn` (che diventa «Referente») si svuotano con uno script dei dati su `taikun` come `ks_taikun`, coi valori di prima salvati per il ritorno indietro (decisione del PO 24/12/2026 «Sì, svuotali»): si consegna con gli script di P3, non è stato eseguito.

## Prove e limiti
- Banco sul LAB (`.ai-review`, locale): classe e maschere, schema di oggi e dopo P1, base e candidato, mutazioni; dati del LAB identici alla fine.
- Non provati: profili veri delle griglie (archivio centrale), VIES e accesso al sito veri, stampa ed esportazione dell'elenco, Designer di Visual Studio. Il PO prova la maschera col programma vero prima del rilascio.
