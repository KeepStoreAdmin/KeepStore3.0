# Carta Banca Sella: l'ordine nasce solo dopo il pagamento (BANCASELLA-PAY-FIRST-1A)

Progetto del 16/12/2026, richiesto dal PO. **Nessun codice scritto. Stato: in attesa delle risposte della banca** (sezione 6); le decisioni del PO sono prese (sezione 7). Revisioni: ChatGPT xhigh e revisore Claude Opus.

## 1. Situazione di oggi

- Il pay-first della carta **non esiste**. L'ordine e l'e-mail nascono in `ordine.aspx` prima di andare in banca.
- Con `ConfermaOrdinePrimaPagamento = 0` sul metodo carta il sito non crea l'ordine e chiede un altro metodo (`KeepStoreOrderBeforePaymentPolicy`). **Non mettere il flag a 0 sulla carta.**
- Il sito usa della banca solo `Encrypt` e `Decrypt` (pagina ospitata GestPay): non sa incassare, annullare ne leggere una transazione.
- Avvio, conferma della banca e tabella `bancasella_tentativi` presuppongono un documento esistente.

## 2. La banca lo permette?

Banca Sella dichiara che un'autorizzazione si puo incassare o cancellare entro 25 giorni e offre i servizi «S2S movimentazione e cancellazione» e «S2S interrogazione e stato transazione» ([pagina e-commerce](https://www.sella.it/banca-on-line/aziende/incassi-e-pagamenti/e-commerce)); il web service `WSs2s` ha `callSettleS2S`, `callDeleteS2S`, `callReadTrxS2S`, `callRefundS2S`. **Non verificato:** che la pagina ospitata usata dal sito rispetti la contabilizzazione separata, costi e attivazione dei servizi, autenticazione di WSs2s, durata reale dell'autorizzazione.

## 3. Disegno proposto

**Autorizza, crea l'ordine, incassa** (come PayPal).

1. «Conferma ordine» salva un **tentativo durevole** (nessun documento, nessun numero) e apre la pagina della banca con il riferimento del tentativo (`PF-<id>`), l'importo della bozza e **il solo metodo carta** (oggi il sito chiede tutti i metodi del negozio: altri metodi potrebbero incassare subito).
2. Al ritorno il sito decifra la risposta della banca e registra `AUTORIZZATO` (anche dalla notifica server-to-server, senza effetti doppi). Salva il `BankTransactionID`, oggi solo scritto nel registro.
3. L'ordine nasce in `ordine.aspx` con la sessione del cliente e la bozza, legato al tentativo nella stessa transazione.
4. Subito dopo il commit il sito incassa (`callSettleS2S`); solo allora `Pagato = 1`, riga E-Pay per il gestionale ed e-mail.
5. Ordine non creato (giacenza finita, carrello cambiato, sessione scaduta, cliente che non torna): **annullo** (`callDeleteS2S`), mai se non si sa se l'ordine esiste. Esiti incerti: `callReadTrxS2S`, nessun nuovo incasso alla cieca.

**Negozio GestPay dedicato al pay-first (raccomandato):** un secondo codice negozio per azienda con contabilizzazione separata e **annullo automatico**. Cosi un errore o un blocco del sito non addebita mai un cliente senza ordine, e gli indirizzi di ritorno del nuovo negozio puntano alla nuova pagina; il negozio di oggi (ordine prima, «Paga adesso», ordini del gestionale) resta identico. Serve una colonna di ruolo nella configurazione: oggi due negozi attivi sullo stesso metodo bloccano l'avvio.

**Se la banca non concede il secondo negozio:** un solo negozio, contabilizzazione separata con **incasso automatico** dopo 2-3 giorni (il percorso di oggi continua a incassare), incasso esplicito nel pay-first e un recupero che annulla le autorizzazioni abbandonate. Rischio: un annullo mancato diventa un addebito da rimborsare a mano.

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

## 6. Domande per Banca Sella (le invia il PO o Enzo)

1. La pagina ospitata (WSCryptDecrypt) rispetta la contabilizzazione separata del negozio?
2. Possiamo avere un secondo codice negozio con contabilizzazione separata e annullo automatico? Con quali costi e indirizzi di ritorno?
3. Servizi S2S «movimentazione e cancellazione» e «interrogazione»: attivazione, costo, autenticazione (IP autorizzato o chiave)?
4. Per quanti giorni e garantita l'autorizzazione sui circuiti usati?

## 7. Decisioni del PO

1. **Deciso (16/12/2026): accettato.** In un caso raro (incasso rifiutato dopo l'autorizzazione) puo restare un ordine **non pagato**, da annullare a mano; vale anche per PayPal.
2. **Deciso (16/12/2026): va bene.** Se il cliente paga e chiude la pagina prima di tornare, **nessun ordine** e autorizzazione annullata: l'ordine non nasce dalla notifica server-to-server. L'importo resta bloccato sulla carta fino all'annullo.
