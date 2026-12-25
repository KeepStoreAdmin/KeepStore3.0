# Contratto GESTIONALE-UTENTI-MASCHERA-1A — Clienti e Fornitori, maschera nuova (P2)

Livello L. ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh, esecutore Fable 5.2. Data: 24/12/2026. Bozza v6 approvata dal PO il 23/12/2026.
**Passi 2a, 2b, 2c, 2d e 2e FATTI, con l'invito al cliente** (gestionale `KeepStoreRepo` `master` `0385664`, non rilasciato). Passo 2f NON AVVIATO e non ancora autorizzato: passa dalla catena completa.

## Come è fatta (passo 2a)
- `frmListaUtenti2` resta la finestra aperta dal menu; col profilo «Clienti e Fornitori» ospita `ElencoClientiFornitori` (pannello). Agenti, Operatori e Corrispettivi restano sulla maschera di prima; `frmUtente` non è toccata.
- `frmClienteScheda` (finestra propria, DESIGN TIME) si apre solo con `Apri(proprietario, famiglia, id, idSalvato)`: id -1 = nuovo; prende e lascia il blocco; torna Vero se c'è da rileggere l'elenco.
- `ClientiFornitori.vb`: permessi, letture, regole per paese, controlli, doppioni, salvataggio in una transazione (`Salva` torna Salvato, Rifiutato o Incerto).
- Permessi: quelli di `frmListaUtenti2` per l'elenco (negato, sola lettura), `frmUtente` diverso da negato per «Nuovo»; un errore di lettura dei permessi vale negato.
- Lingua, EORI e `Sospesa` si leggono e si scrivono solo se la tabella e la routine li hanno (script di P1); senza, la scheda funziona con lo schema di oggi.
- Azienda: scelta obbligatoria in «Nuovo», mai presa dal valore globale. «Nessuna esenzione» = -1.
- Paesi: ricerca del CAP solo per Italia e San Marino; SDI `XXXXXXX` per l'estero, `2R4GTO8` per San Marino, tolto quando la nazione torna Italia; VIES solo nell'Unione Europea, riempie solo i campi vuoti, scarta le risposte arrivate tardi.
- Concorrenza: prima di `ModUtenti` la riga si rilegge e si confronta con quella aperta; dal passo 2b anche tutte le sedi si rileggono e si bloccano quando una sede cambia o la principale segue; dal passo 2c anche le banche, dal passo 2d rapporto e agenti e dal passo 2e l'accesso al sito, quando sono toccati.

## Passi che restano
| Passo | Che cosa | Note |
|---|---|---|
| 2b | **FATTO** (`GESTIONALE-UTENTI-SEDI-1A`, 24/12/2026): Sedi «elenco e scheda», sede principale che segue l'Anagrafica | decisione del PO «Chiedi prima»: se la sede principale è in un documento o ha un altro nome il programma chiede Aggiorna la sede, Crea una sede nuova o Annulla; sede principale = l'unica sede con indirizzo, CAP e città uguali all'Anagrafica; una sede usata nei documenti non si elimina. **«Non usare più» (`Sospesa`) passa a P3**, insieme al filtro nei documenti e sul sito, alla protezione nel database contro i documenti con una sede appena eliminata e al sito che cambia l'Anagrafica senza toccare la sede |
| 2c | **FATTO** (`GESTIONALE-UTENTI-BANCHE-1A`, 24/12/2026): Banche «elenco e scheda», controllo dell'IBAN | decisione del PO «Rifiuta l'IBAN sbagliato»: vale per un IBAN nuovo, cambiato o di una banca che diventa predefinita; una sola predefinita. **Passano a P3:** `StampaDocumento3` che prende una sola banca, `CC` più largo per i conti esteri senza IBAN, banche storiche senza predefinita. L'IBAN a 34 caratteri è già in P1 |
| 2d | **FATTO** (`GESTIONALE-UTENTI-RAPPORTO-1A`, 25/12/2026): Rapporto e Agenti a campi | decisioni del PO: agenti solo per i clienti; pagamento obbligatorio solo per una scheda nuova o se il Rapporto cambia. La regola dello sconto extra e la fine di `ConOfferta` restano in P4, il sub agente in P5. **Passano a P3:** pulizia dei rapporti doppi e chiave unica su `utentirapporto.UtenteId`, documento che tiene il pagamento del cliente precedente |
| 2e | **FATTO** (`GESTIONALE-UTENTI-ACCESSO-1A`, 25/12/2026): Accesso web (solo clienti) e Situazione | l'invito **lo spedisce il sito** (scelta del PO del 25/12/2026), **FATTO** con `UTENTI-INVITO-ACCESSO-1A`: il messaggio riporta il nome utente; niente invito con nome utente di più accessi dell'azienda, più accessi, accesso spento, anagrafica disabilitata, listino 0 o e-mail mancante. **Passano a P3:** nomi utente doppi (17 gruppi nel LAB), clienti con più accessi (4) e chiave unica |
| 2f | Permessi per azione dalla maschera dei permessi | oggi i tasti dell'elenco nuovo non sono impostabili uno per uno |

## Dati
- I 34 valori storici del campo `Msn` (che diventa «Referente») si svuotano con uno script dei dati su `taikun` come `ks_taikun`, coi valori di prima salvati per il ritorno indietro (decisione del PO 24/12/2026 «Sì, svuotali»): si consegna con gli script di P3, non è stato eseguito.

## Prove e limiti
- Banco sul LAB (`.ai-review`, locale): classe e maschere, schema di oggi e dopo P1, base e candidato, mutazioni; dati del LAB identici alla fine.
- Non provati: profili veri delle griglie (archivio centrale), VIES e accesso al sito veri, stampa ed esportazione dell'elenco, Designer di Visual Studio. Il PO prova la maschera col programma vero prima del rilascio.
