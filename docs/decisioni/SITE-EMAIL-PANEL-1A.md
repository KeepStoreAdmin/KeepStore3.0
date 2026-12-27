# E-mail del sito: perché si fermano e pannello per gestirle (APPROVATO)

Task `SITE-EMAIL-PANEL-1A`, richiesta del PO del 27/12/2026 («facciamo pannello di controllo e tutto quello che occorre»). **Stato: approvato dal PO il 27/12/2026 («si costruisci adesso A»). Parte sito, script e pagina del gestionale (`master` `0e31f8c`) in sorgente, non pubblicati.** Decisione successiva alla bozza: la password sta **cifrata nel database del negozio** (`dpapi-v2`), nessuna cartella sul server; dove il testo sotto dice «mai nel database» vale questa. Contratto: [script e chiamata](../POSTA_NEGOZIO_DB_SCRIPTS.md). Base letta: sito `386916bd`, gestionale `e926835`, LAB copia del 23/12/2026. Bozza disegnata col kit, «STILE CONFORME», cinque stati misurati a 1280×720.

![Bozza della pagina E-mail, dati d'esempio](site-email-panel-1a-bozza.png)

## 1. Perché le e-mail non partono

- **Tutte le e-mail.** La password della posta è cifrata sul server e legata a indirizzo, porta e nome del database. Nei dati il riferimento corrisponde allo stesso server e allo stesso database, ma a **un'altra porta**: col passaggio a MySQL 8.4 (13/12/2026) il sito non la riconosce più e si ferma prima di contattare la posta (`PROFILE_CREDENTIAL_MISSING`). Nel database il profilo resta «attivo» e «verificato»: nessuno viene avvisato. Fermi: conferme d'ordine, iscrizioni, password dimenticata, inviti, Contattaci, newsletter, recesso.
- **Solo il recesso.** Un secondo difetto nel codice ferma le sue due e-mail anche con la password giusta: corretto con `EMAIL-RECIPIENT-NAME-1A`.
- **Limite.** La causa è misurata sui dati copiati, non sul server: la conferma il controllo in sola lettura [consegnato al PO](../EMAIL_SITO_RIPRISTINO.md). Le conferme d'ordine non partite non si rispediscono da sole.

## 2. La pagina «E-mail» nel Pannello del sito

Nessuna maschera nuova: una pagina in `frmPannelloSito`, stessi permessi, stesse regole di salvataggio (solo i campi cambiati, conflitto detto).

- **Casella che spedisce:** accese o spente, posta di (Aruba, Gmail, un altro server), server e porta, protezione, nome utente, password. Microsoft non si propone: chiede un accesso (OAuth2) che il sito non ha.
- **Chi scrive e chi riceve:** nome e indirizzo del mittente, casella del negozio (copia degli ordini, messaggi di Contattaci, risposte dei clienti).
- **Come va adesso:** partono o sono ferme, col motivo in parole; ultima verifica, ultima partita, quante non partite; tabella di chi riceve che cosa.
- **Tasti:** «Verifica» (entra nella posta, non spedisce nulla) e «Invia e-mail di prova» (la spedisce il sito alla casella del negozio, con la strada delle conferme d'ordine).

## 3. Come arriva la password al server

La cifratura funziona solo sul server del sito: il gestionale, dagli uffici, non può farla.

| Strada | A favore | Contro |
| --- | --- | --- |
| **A. Il gestionale la manda al sito, che la cifra (consigliata)** | si fa tutto dal pannello; stessa strada dell'invito al cliente, già integrata; mai nel database | un indirizzo del sito in più da proteggere |
| B. Cifrata nel gestionale con una chiave pubblica del server, passando dal database | niente password in rete | chiavi da creare, custodire e cambiare; chi scrive nel database può scambiare la chiave |
| C. Solo lo strumento di oggi, sul server | funziona già | serve entrare sul server ogni volta; resta come riserva |
| D. Pagina di amministrazione sul sito | comoda | espone a internet una pagina che cambia la posta |

**Regole della strada A.** (1) Il gestionale lascia nel database l'impronta di un biglietto casuale, valido pochi minuti e una volta sola, legato al negozio. (2) Spedisce biglietto e password al sito solo in HTTPS con certificato valido; altrimenti si ferma. (3) Il sito consuma il biglietto, prova la password contro la posta e **solo se funziona** la cifra e la salva insieme a server e utente; se non funziona resta tutto com'era. (4) La password non torna mai indietro, non finisce nel database, nei registri o nei messaggi. (5) Cambiando server, porta o utente va riscritta; la password salvata vale solo per quel server e quell'utente, così chi modifica il database non può farla spedire altrove. (6) Tentativi limitati. (7) Limite onesto: chi ha già i permessi di scrittura sul database può creare un biglietto e cambiare la casella, come oggi; non può leggere la password.

## 4. Per non accorgersene mai più dopo due settimane

- Il sito scrive ultima e-mail partita, ultima non partita col motivo, e quante di fila; il pannello avvisa in rosso, nella pagina e in «Controlli».
- Riferimento non riconosciuto (database spostato) = «password da reinserire», detto subito all'apertura del pannello.
- Dati: colonne nuove in `aziende_email_transport`, nessuna tabella nuova: `LastSentAtUtc`, `LastFailureAtUtc`, `LastFailureCode`, `FailuresSinceLastSent`, `PanelTicketHash`, `PanelTicketExpiresAtUtc`. Uno script su `taikun`, poi l'allineamento. Un errore nello scriverle non ferma mai un'e-mail.

## 5. Ordine del lavoro, dopo il sì

1. Script e sito: indirizzo riservato, cifratura, verifica, prova, stato (livello L).
2. Gestionale: pagina «E-mail» (sessione del gestionale, sezioni 6 e 7 di `KEEPSTORE_GESTIONALE_SCHERMATE.md`, DESIGN TIME).
3. Prove solo sul LAB con posta finta; poi il PO pubblica nell'ordine script, sito, gestionale.

`SITE-CONTROL-PANEL-3A`, parte 4 (avvisi di iscrizione e approvazione), resta com'è: usa questa casella, non ne aggiunge un'altra.

## 6. Decisioni del PO

1. Strada A per la password.
2. Bozza della pagina.
3. Conferme d'ordine non partite: proposta di **non** rispedirle in automatico; a chi ha già ricevuto la merce confonderebbero.
