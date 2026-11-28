# GOOGLE_CUSTOMER_REVIEWS_ATTIVAZIONE - attivazione del sondaggio di Recensioni dei clienti su Google

Task `GCR-OPTIN-1A` (27/11/2026). Stato: **SOURCE, nulla pubblicato**. Il badge e fuori da questo task. Le regole di Google citate sono quelle lette il 27/11/2026 (Aiuto di Merchant Center: «Integrazione del modulo di attivazione del sondaggio»).

## Che cosa faceva prima (due difetti)

1. **Non veniva mai mostrata.** La pagina `documentidettaglio.aspx.vb` la mostrava solo se la sessione conteneva `GCR_ShowOptIn_DocId`, ma quel valore non e scritto da nessuna parte dal 21/2/2026 (lo scriveva `pagamento.aspx.vb`, tolto da una riscrittura).
2. **La CSP del sito la bloccava.** L'intestazione `Content-Security-Policy` ammette solo il sito stesso: lo script `https://apis.google.com/js/platform.js` e la finestra `https://www.google.com/shopping/customerreviews/optin` venivano rifiutati dal browser (misurato in un browser vero il 27/11/2026).

## Come funziona ora

- Il checkout, subito dopo la creazione di un **ordine** (tipo 4, mai un preventivo), scrive nella sessione un marcatore `azienda:utente:documento` (`KeepStore:GCR:Pending`, al massimo 20).
- Lo snippet compare in due punti, solo con il marcatore per quel documento, quell'utente e quell'azienda: la **ricevuta di `ordine.aspx`** (bonifico, contrassegno, PayPal con pagamento anticipato) e **`documentidettaglio.aspx` al ritorno da PayPal o Banca Sella** (`payreturn=ok`: il parametro da solo non basta, serve il marcatore). Il marcatore si toglie dopo aver costruito lo snippet: una ricarica della pagina non riapre la finestra.
- La CSP si allarga **solo su quella pagina**, con `script-src` (stesse fonti di prima piu `https://apis.google.com`) e `frame-src` (`'self' data: blob:` piu `https://www.google.com`); le altre pagine hanno la CSP di sempre, identica. Codice in `App_Code/KeepStoreContentSecurityPolicy.vb`.
- Dati: ID Merchant da `aziende.google_merchant_id` dell'**azienda del documento** (solo cifre, fino a 20); e-mail dell'acquirente; paese `utentiindirizzi.NazioneA` (due lettere ISO; se manca o non e valido **non si emette nulla**); data di consegna stimata = data del documento + 5 giorni. Senza ID, e-mail o paese validi, niente snippet e niente cambio di CSP. Nessuna tabella nuova, nessuna migrazione.

## Da fare quando si pubblica (per il PO)

1. Copiare sul server, dal GitHub aggiornato: `App_Code/KeepStoreContentSecurityPolicy.vb`, `App_Code/KeepStoreGoogleCustomerReviews.vb`, `App_Code/KeepStoreSecurity.vb`, `ordine.aspx`, `ordine.aspx.vb`, `documentidettaglio.aspx.vb` (i file nuovi prima degli altri).
2. In Merchant Center: **Recensioni dei clienti su Google**, integrazione di attivazione: dopo un ordine vero con un cliente che accetta, Google la riconosce e il pannello smette di chiederla. L'**ID Merchant** per azienda e gia nel database (taikun 5522591374; webaffare ha il suo, di 8 cifre: va attivato nel suo Merchant Center).
3. **Prova con un ordine vero** (bonifico o contrassegno): sulla pagina «Ordine ricevuto» deve comparire la finestra di Google; sul sorgente della pagina c'e lo script. Con la console del browser aperta non devono esserci messaggi «violates the following Content Security Policy». Poi un ordine con PayPal o carta e il ritorno sul documento.
4. **Privacy (decide il PO):** lo snippet carica una finestra di Google che riceve l'e-mail dell'acquirente quando la pagina si apre, prima che il cliente scelga; il sondaggio parte solo se il cliente accetta. L'informativa privacy va aggiornata di conseguenza.

## Il widget del negozio (ex badge) - GCR-BADGE-1A

Task `GCR-BADGE-1A` (28/11/2026). Stato: **SOURCE, nulla pubblicato, SPENTO di default.** Mostra il widget di Google con la valutazione del negozio (programma «Qualita del negozio» di Merchant Center) sulle pagine pubbliche.

**Come si accende.** Nel `web.config` dell'applicazione, in `appSettings`, la riga `<add key="KeepStore.GoogleStoreWidget.Enabled" value="true" />` (assente o diversa da `true` = spento, come `KeepStore.StaySignedIn.Enabled`). Va accesa solo dopo la decisione su consenso e informativa (vedi sotto). Si spegne togliendo la riga. Vale per tutta l'applicazione IIS (se taikun.it e webaffare.it sono la stessa applicazione, per entrambe); l'ID Merchant e per azienda (`aziende.google_merchant_id`): senza ID quell'azienda non mostra il widget.

**Dove compare (e dove no).** Solo `default.aspx` (HOME) e `articoli.aspx` (catalogo e ricerca), solo per i **visitatori che non hanno fatto l'accesso** (lo script gira nell'origine della pagina e leggerebbe nome ed e-mail di chi e autenticato), solo con una risposta GET finale con stato 200 (mai su una redirect, un 404, un 421 o un errore). **Non** sulla scheda prodotto (c'e la barra d'acquisto fissa sul cellulare), ne su carrello, checkout, login, registrazione, account, documenti. Posizione: in basso a **sinistra** (a destra ci sono WhatsApp, la notifica del carrello e «torna su»); a destra solo se WhatsApp e a sinistra. Sul cellulare Google lo mostra al centro in basso.

**Cosa cambia nella sicurezza.** Solo sulle pagine che lo mostrano la CSP aggiunge `script-src ... https://www.gstatic.com` e `frame-src 'self' data: blob: https://www.google.com` (misurato in un browser vero: bastano queste due). Se la risposta non ha gia una CSP (webaffare.it oggi risponde senza) non si aggiunge nulla e il widget non parte.

**Cose da sapere prima di accenderlo (decide il PO).**
1. **Nessun consenso.** Oggi il sito non carica nessuno script di terzi (il pixel di Meta e nel codice di `aggiungi.aspx` e `ordine.aspx` ma la CSP lo blocca) e non ha un banner di consenso. Il widget fa contattare Google (`www.gstatic.com`, `www.google.com`) a ogni visitatore anonimo di HOME e catalogo, e Google dichiara di raccogliere dati aggregati su visualizzazioni e clic.
2. **Cookie di Google.** La finestra del widget e un iframe di `www.google.com`: puo ricevere i cookie Google del visitatore, quindi la visita al negozio puo essere collegata al suo account Google.
3. **`google_merchant_id` accende anche il sondaggio.** Compilare l'ID per avere il widget invia a Google anche l'e-mail di chi compra, dopo ogni ordine (la finestra del sondaggio); non c'e un interruttore proprio.
4. **Informativa privacy:** va aggiornata (widget del negozio e sondaggio di Google).
5. **Prova sul dominio verificato.** Il widget non si mostra su `localhost`: la vista reale (dimensioni, sovrapposizione con minicarrello, menu, filtri e notifiche sul cellulare) non e stata vista. Dopo averlo acceso guardare HOME e catalogo su cellulare e computer.
6. **Alla prima accensione** apri la console del browser su HOME e catalogo: non devono comparire messaggi «violates the following Content Security Policy». La CSP allarga solo script e finestra (iframe); se il widget caricasse nella pagina immagini o font di Google verrebbero bloccati: in quel caso rimetti l'interruttore su spento e dimmelo.
7. Su un sito senza CSP dal modulo (oggi webaffare.it) il widget compare solo dove la pagina imposta la CSP da sola (il catalogo) e non nella HOME: e sicuro, ma diverso.
8. Il widget dipende dal programma «Qualita del negozio»: senza dati Google mostra «Nessuna valutazione disponibile».

## Limiti

- La finestra visibile **non e stata vista su un ordine vero**: in un browser vero con la CSP nuova lo script parte e il frame si crea senza violazioni; Google non la mostra per un ordine finto su `localhost`.
- Un pagamento PayPal catturato in stato PENDING (esito `ko`) e un ritorno da Banca Sella su un altro host dell'azienda (altra sessione) non mostrano l'opt-in.
- Data di consegna fissa +5 giorni; `products` (GTIN) e badge non inclusi.
- Il marcatore resta in sessione anche per un ordine finito in `ko` (pagamento fallito): chi riscrive `payreturn=ok` sul proprio ordine appena creato, nella stessa sessione, vede la finestra (e il suo ordine, la sua sessione, al massimo 20 voci). Una data documento non valida ripiega su oggi.
- `www.webaffare.it` risponde senza `Content-Security-Policy` (versione diversa del sito o configurazione): su quel sito lo snippet non e bloccato; la causa non e stata verificata.
- Un paese ISO a due lettere ma non assegnato (`AA`) passa il controllo.

CONSEGNA SERVER SOSPESA.
