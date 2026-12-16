# Carta Banca Sella: l'ordine nasce solo dopo il pagamento (BANCASELLA-PAY-FIRST-1A)

> **Aggiornamento 17/12/2026:** realizzato in forma semplice da `BANCASELLA-PAY-FIRST-S2S-1A` (l'ordine nasce dalla conferma della banca, incasso immediato, nessun secondo negozio): vedi [lo script e l'ordine di attivazione](BANCASELLA_PAY_FIRST_DB_SCRIPTS.md). Il testo seguente e storico.

Progetto del 16/12/2026, richiesto dal PO. **SOSPESO il 16/12/2026: il PO lo ha giudicato «troppo complesso e costoso»; al suo posto il compromesso [conferma d'ordine solo a pagamento riuscito](BANCASELLA_EMAIL_DOPO_PAGAMENTO.md). Nessun preventivo da chiedere alla banca.** Il testo resta come riferimento. Revisioni del progetto: ChatGPT xhigh e revisore Claude Opus.

## 1. Situazione di oggi

- Il pay-first della carta **non esiste**. L'ordine e l'e-mail nascono in `ordine.aspx` prima di andare in banca.
- Con `ConfermaOrdinePrimaPagamento = 0` sul metodo carta il sito non crea l'ordine e chiede un altro metodo (`KeepStoreOrderBeforePaymentPolicy`). **Non mettere il flag a 0 sulla carta.**
- Il sito usa della banca solo `Encrypt` e `Decrypt` (pagina ospitata GestPay): non sa incassare, annullare ne leggere una transazione.
- Avvio, conferma della banca e tabella `bancasella_tentativi` presuppongono un documento esistente.

## 2. La banca lo permette?

Documentazione pubblica letta il 16/12/2026; **nulla e stato provato sul gateway**.

- Il negozio si configura in **Configurazione > Ambiente > Servizio Pos Virtuale M.O.T.O.**: «Contestualita» (addebito subito) o «Separato» (solo autorizzazione, poi incasso o annullo entro 25 giorni). Alla scadenza parte l'azione predefinita, incasso o annullo ([FAQ Banca Sella](https://www.sella.it/web/helpcenter/ecommerce/faq), [configurazione](https://docs.fabrick.com/payment-hub-and-orchestra/ecommerce/introduction/getting-started/)). La vecchia documentazione GestPay (copia d'archivio) dice che vale anche per la pagina di pagamento ospitata.
- La scelta vale per codice negozio e metodo di pagamento; `Encrypt` non ha un campo per la singola transazione.
- Incasso e annullo, da `WSs2s` o dalla Dashboard, richiedono il servizio POS Virtuale/M.O.T.O. e, via S2S, l'autorizzazione della banca. Autenticazione con IP autorizzato, API key o entrambi (Configurazione > Sicurezza).
- L'annullo sblocca l'importo, ma quando il cliente lo rivede disponibile dipende dalla sua banca.
- MyBank non ha l'incasso separato: il pay-first resta solo carta.
- **Non verificato:** costi del secondo codice e dei servizi S2S, comportamento e formato della risposta della pagina ospitata con negozio «Separato».

## 3. Disegno proposto

**Autorizza, crea l'ordine, incassa** (come PayPal).

1. «Conferma ordine» salva un **tentativo durevole** (nessun documento, nessun numero) e apre la pagina della banca con il riferimento del tentativo (`PF-<id>`), l'importo della bozza e **il solo metodo carta** (oggi il sito chiede tutti i metodi del negozio: altri metodi potrebbero incassare subito).
2. Al ritorno il sito decifra la risposta della banca e registra `AUTORIZZATO` (anche dalla notifica server-to-server, senza effetti doppi). Salva il `BankTransactionID`, oggi solo scritto nel registro.
3. L'ordine nasce in `ordine.aspx` con la sessione del cliente e la bozza, legato al tentativo nella stessa transazione.
4. Subito dopo il commit il sito incassa (`callSettleS2S`); solo allora `Pagato = 1`, riga E-Pay per il gestionale ed e-mail.
5. Ordine non creato (giacenza finita, carrello cambiato, sessione scaduta, cliente che non torna): **annullo** (`callDeleteS2S`), mai se non si sa se l'ordine esiste. Esiti incerti: `callReadTrxS2S`, nessun nuovo incasso alla cieca.

**Negozio GestPay dedicato al pay-first (raccomandato):** un secondo codice negozio per azienda con contabilizzazione separata e **annullo automatico**. Cosi un errore o un blocco del sito non addebita mai un cliente senza ordine, e gli indirizzi di ritorno del nuovo negozio puntano alla nuova pagina; il negozio di oggi (ordine prima, «Paga adesso», ordini del gestionale) resta identico. Serve una colonna di ruolo nella configurazione: oggi due negozi attivi sullo stesso metodo bloccano l'avvio.

**Se la banca non concede il secondo negozio:** un solo negozio, contabilizzazione separata con **incasso automatico** dopo 2-3 giorni (il percorso di oggi continua a incassare), incasso esplicito nel pay-first e un recupero che annulla le autorizzazioni abbandonate. Rischio: un annullo mancato diventa un addebito da rimborsare a mano.

**Scadenza dell'annullo automatico:** breve, indicativamente 2 giorni (il limite di American Express); il sito incassa subito dopo l'ordine.

**Se i servizi S2S costano troppo:** secondo codice con annullo automatico e incasso a mano dalla Dashboard (Visa entro 7 giorni, American Express entro 2). Nessun client S2S, ma l'ordine resta «non pagato» finche l'operatore non incassa e lo segna nel gestionale; un incasso dimenticato viene annullato.

**Scartati:** ordine creato dalla notifica server-to-server (duplica il checkout, si puo riprendere dopo); incasso immediato e ordine dopo (un problema diventa un rimborso a mano).

## 4. Condizioni da rispettare nel codice

- «Paga adesso» non deve partire su un documento con un tentativo carta pay-first (oggi la guardia conta solo PayPal): altrimenti doppio addebito.
- Tabella nuova (`bancasella_checkout_tentativi`), non estensione di `bancasella_tentativi`; transizioni condizionate con blocco della riga; chiamate alla banca fuori dai blocchi.
- Riga E-Pay (`bancasella_ordini_pagati`) solo dopo l'incasso riuscito; il gestionale la legge come «incassato».
- Coupon e preventivi restano sul percorso di oggi.
- Spegnere il flag ferma i nuovi avvii e lascia chiudere i tentativi aperti.

## 5. Fasi

1. Client `WSs2s` (incasso, annullo, lettura) provato con una banca simulata, inerte.
2. Tabella dei tentativi (script su `taikun` come `ks_taikun`) e macchina a stati.
3. Checkout, ritorno, recupero; il flag a 1 non cambia nulla.
4. Attivazione su una sola azienda, con prove reali di importo minimo del PO.

Prove senza banca vera: banca simulata, doppio ritorno, ritorno e notifica in ordine qualsiasi, arresto prima e dopo il commit e la risposta della banca; mutazioni su correlazione, annullo contro legame, incasso ripetuto, `Pagato` su sola autorizzazione, «Paga adesso» durante l'incasso.

## 6. Risposta di Banca Sella (16/12/2026)

1. Il negozio di oggi e in «Contestualita». La separazione si imposta da Configurazione > Ambiente > MOTO.
2. Si puo avere un **secondo codice esercente** con contabilizzazione separata, cancellazione automatica e indirizzi di risposta propri.
3. Servizi S2S da richiedere. Autenticazione: con API SOAP (quelle del sito) IP autorizzato o API key secondo il livello di sicurezza del codice; con API REST la API key e obbligatoria.
4. Incasso entro 25 giorni al massimo, meno per alcuni circuiti: **Visa 7, American Express 2**.

**Aperto:** condizioni economiche di secondo codice e S2S, da chiedere al referente commerciale o in succursale. La risposta non entra nel dettaglio della pagina ospitata: si conferma in prova.

## 7. Decisioni del PO

1. **Deciso (16/12/2026): accettato.** In un caso raro (incasso rifiutato dopo l'autorizzazione) puo restare un ordine **non pagato**, da annullare a mano; vale anche per PayPal.
2. **Deciso (16/12/2026): va bene.** Se il cliente paga e chiude la pagina prima di tornare, **nessun ordine** e autorizzazione annullata: l'ordine non nasce dalla notifica server-to-server. L'importo resta bloccato sulla carta fino all'annullo e poi secondo i tempi della banca del cliente.

## 8. Cosa controllare nel pannello (sola lettura)

Accesso: [dashboard.fabrick.com](https://dashboard.fabrick.com/login), Configurazione > Impostazioni > «Accedi alle configurazioni». In alto a destra si vede il codice negozio in uso.

1. Configurazione > Ambiente > M.O.T.O.: la banca conferma «Contestualita» sul negozio di oggi. **Non cambiarlo sul negozio di oggi:** in «Separato» i pagamenti resterebbero solo autorizzati e il sito non li sa incassare.
2. Menu in alto a destra: quanti codici negozio ci sono.
3. Configurazione > Sicurezza: controllo per IP, API key o entrambi, **senza mostrare le chiavi**.
4. Metodi di pagamento attivi.

Non servono le schermate dei pagamenti, che contengono dati dei clienti.
