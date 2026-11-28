# GOOGLE_CUSTOMER_REVIEWS_ATTIVAZIONE - attivazione del sondaggio di Recensioni dei clienti su Google

Task `GCR-OPTIN-1A` (27/11/2026). Stato: **SOURCE, nulla pubblicato**. Il badge e fuori da questo task. Le regole di Google citate sono quelle lette il 27/11/2026 (Aiuto di Merchant Center: «Integrazione del modulo di attivazione del sondaggio»).

## Che cosa faceva prima (due difetti)

1. **Non veniva mai mostrata.** La pagina `documentidettaglio.aspx.vb` la mostrava solo se la sessione conteneva `GCR_ShowOptIn_DocId`, ma quel valore non e scritto da nessuna parte dal 21/2/2026 (lo scriveva `pagamento.aspx.vb`, tolto da una riscrittura).
2. **La CSP del sito la bloccava.** L'intestazione `Content-Security-Policy` ammette solo il sito stesso: lo script `https://apis.google.com/js/platform.js` e la finestra `https://www.google.com/shopping/customerreviews/optin` venivano rifiutati dal browser (misurato in un browser vero il 27/11/2026).

## Come funziona ora

- Il checkout, subito dopo la creazione di un **ordine** (tipo 4, mai un preventivo), scrive nella sessione un marcatore `azienda:utente:documento` (`KeepStore:GCR:Pending`, al massimo 20).
- Lo snippet compare in due punti, solo con il marcatore per quel documento, quell'utente e quell'azienda: la **ricevuta di `ordine.aspx`** (bonifico, contrassegno, PayPal con pagamento anticipato) e **`documentidettaglio.aspx` al ritorno da PayPal o Banca Sella** (`payreturn=ok`: il parametro da solo non basta, serve il marcatore). **Dal task `META-PIXEL-1D`** le pagine caricano i dati dal database e li depositano soltanto: lo snippet lo emette il solo `Page.master` (consenso, CSP, risposta finale GET 200, azienda dell'host) e **il marcatore si toglie solo dopo che lo snippet e assegnato e la CSP e impostata**: una ricarica non riapre la finestra e un errore non spreca l'occasione. Vedi la sezione in fondo.
- La CSP si allarga **solo su quella pagina** (composta dal master insieme agli altri terzi), con `script-src` (stesse fonti di prima piu `https://apis.google.com`) e `frame-src` (`'self' data: blob:` piu `https://www.google.com`); le altre pagine hanno la CSP di sempre, identica. Codice in `App_Code/KeepStoreContentSecurityPolicy.vb`.
- Dati: ID Merchant da `aziende.google_merchant_id` dell'**azienda del documento** (solo cifre, fino a 20); e-mail dell'acquirente; paese `utentiindirizzi.NazioneA` (due lettere ISO; se manca o non e valido **non si emette nulla**); data di consegna stimata = data del documento + 5 giorni. Senza ID, e-mail o paese validi, niente snippet e niente cambio di CSP. Nessuna tabella nuova, nessuna migrazione.

## Da fare quando si pubblica (per il PO)

1. Copiare sul server, dal GitHub aggiornato: `App_Code/KeepStoreContentSecurityPolicy.vb`, `App_Code/KeepStoreGoogleCustomerReviews.vb`, `App_Code/KeepStoreSecurity.vb`, `ordine.aspx`, `ordine.aspx.vb`, `documentidettaglio.aspx.vb` (i file nuovi prima degli altri). Con `META-PIXEL-1D` l'elenco completo e in fondo.
2. In Merchant Center: **Recensioni dei clienti su Google**, integrazione di attivazione: dopo un ordine vero con un cliente che accetta, Google la riconosce e il pannello smette di chiederla. L'**ID Merchant** per azienda e gia nel database (taikun 5522591374; webaffare ha il suo, di 8 cifre: va attivato nel suo Merchant Center).
3. **Prova con un ordine vero** (bonifico o contrassegno): sulla pagina «Ordine ricevuto» deve comparire la finestra di Google; sul sorgente della pagina c'e lo script. Con la console del browser aperta non devono esserci messaggi «violates the following Content Security Policy». Poi un ordine con PayPal o carta e il ritorno sul documento.
4. **Privacy (decide il PO):** lo snippet carica una finestra di Google che riceve l'e-mail dell'acquirente quando la pagina si apre, prima che il cliente scelga; il sondaggio parte solo se il cliente accetta. L'informativa privacy va aggiornata di conseguenza.

## Il widget del negozio (ex badge) - GCR-BADGE-1A

Task `GCR-BADGE-1A` (28/11/2026). Stato: **SOURCE, nulla pubblicato, SPENTO di default.** Mostra il widget di Google con la valutazione del negozio (programma «Qualita del negozio» di Merchant Center) sulle pagine pubbliche.

**Come si accende.** Nel `web.config` dell'applicazione, in `appSettings`, la riga `<add key="KeepStore.GoogleStoreWidget.Enabled" value="true" />` (assente o diversa da `true` = spento, come `KeepStore.StaySignedIn.Enabled`). Va accesa solo dopo la decisione su consenso e informativa (vedi sotto). Si spegne togliendo la riga. Vale per tutta l'applicazione IIS (se taikun.it e webaffare.it sono la stessa applicazione, per entrambe); l'ID Merchant e per azienda (`aziende.google_merchant_id`): senza ID quell'azienda non mostra il widget.

**Dove compare (e dove no).** Solo `default.aspx` (HOME) e `articoli.aspx` (catalogo e ricerca), solo per i **visitatori che non hanno fatto l'accesso** (lo script gira nell'origine della pagina e leggerebbe nome ed e-mail di chi e autenticato), solo con una risposta GET finale con stato 200 (mai su una redirect, un 404, un 421 o un errore). **Non** sulla scheda prodotto (c'e la barra d'acquisto fissa sul cellulare), ne su carrello, checkout, login, registrazione, account, documenti. Posizione: in basso a **sinistra** (a destra ci sono WhatsApp, la notifica del carrello e «torna su»); a destra solo se WhatsApp e a sinistra. Sul cellulare Google lo mostra al centro in basso.

**Cosa cambia nella sicurezza.** Solo sulle pagine che lo mostrano la CSP aggiunge `script-src ... https://www.gstatic.com` e `frame-src 'self' data: blob: https://www.google.com` (misurato in un browser vero: bastano queste due). Se la risposta non ha gia una CSP (webaffare.it oggi risponde senza) non si aggiunge nulla e il widget non parte.

**Cose da sapere prima di accenderlo (decide il PO).**
1. **Consenso.** Dal task `META-PIXEL-1D` il widget parte solo con il consenso del visitatore (ambito `w`, vedi in fondo). Il widget fa contattare Google (`www.gstatic.com`, `www.google.com`) a ogni visitatore anonimo di HOME e catalogo, e Google dichiara di raccogliere dati aggregati su visualizzazioni e clic.
2. **Cookie di Google.** La finestra del widget e un iframe di `www.google.com`: puo ricevere i cookie Google del visitatore, quindi la visita al negozio puo essere collegata al suo account Google.
3. **`google_merchant_id` accende anche il sondaggio?** Prima di `META-PIXEL-1D` si (nessun interruttore proprio). Ora il sondaggio ha il suo interruttore `KeepStore.GoogleSurvey.Enabled` e il suo consenso (vedi in fondo): compilare l'ID da solo non fa piu partire nulla.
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

## Consenso e interruttori - META-PIXEL-1D

Task `META-PIXEL-1D` (28/11/2026). Stato: **SOURCE, nulla pubblicato.** Il widget e il sondaggio di Google dipendono dal consenso del visitatore, come il pixel di Meta (guida [META_PIXEL_CONSENSO](META_PIXEL_CONSENSO.md)).

- **Tre ambiti di consenso**, registrati nel cookie `__Host-KeepStoreConsent` (`v2:m1:<ambiti>:<epoca>`): `m` pixel di Meta, `w` widget del negozio, `s` sondaggio. Una scelta vale per una finalita solo se l'ambito registrato la contiene (anche un rifiuto): se il PO accende un nuovo terzo, il banner **ricompare** a chi aveva scelto prima. I cookie `v1` (solo Meta) non valgono piu: chi aveva scelto con il banner solo-Meta rivede il banner.
- **Interruttori in `appSettings`** (assente o diverso da `true` = spento): `KeepStore.MetaPixel.Enabled`, `KeepStore.GoogleStoreWidget.Enabled`, **`KeepStore.GoogleSurvey.Enabled` (nuovo: il sondaggio non parte piu con il solo ID Merchant)**. `consent.aspx` risponde se almeno uno e acceso.
- **Banner:** compare per l'insieme degli ambiti attivi per l'azienda dell'host (pixel con ID valido; widget e sondaggio con interruttore acceso e ID Merchant valido), con una frase per ciascuno. Il sondaggio dichiara che **l'e-mail e i dati dell'ordine vanno a Google**.
- **Sondaggio:** parte solo con interruttore, ID Merchant, consenso `s`, pagina della ricevuta o del dettaglio documento, risposta GET finale 200, azienda del documento = azienda dell'host. **Il banner non compare sulle pagine d'ordine**: il sondaggio parte solo se il visitatore ha gia dato il consenso su un'altra pagina (HOME, catalogo, scheda, carrello). Senza consenso il marcatore resta in sessione (al massimo 20 voci) e non c'e altro tentativo (se il cliente accetta dopo e riapre il dettaglio con `payreturn=ok` sul proprio ordine, il sondaggio parte in ritardo: e la sua e-mail, il suo ordine).
- **Senza una CSP di base** nella risposta (oggi webaffare.it) il sondaggio non parte (prima la pagina la impostava da sola). **`consent.aspx`** scrive gli ambiti inviati dal banner senza confrontarli con quelli attivi sul server (un POST costruito a mano dallo stesso sito registra ambiti mai mostrati e tocca solo il visitatore stesso).
- **ID Merchant per il banner:** si usa il controllo del widget (da 1 a 16 cifre, senza zero iniziale, fino a 2^53-1). Un ID che il sondaggio accetterebbe ma il widget no (zero iniziale o oltre 16 cifre) non fa mostrare il banner `s` e quindi non fa partire il sondaggio (fallisce chiuso).
- **Limiti:** i cookie di Google (widget e sondaggio) sono su domini di terzi e il sito non li puo azzerare alla revoca (si ferma solo il caricamento alla navigazione successiva); nessuna prova con widget o sondaggio veri di Google; niente percorso senza JavaScript per cambiare scelta (come per Meta); l'informativa privacy e la cookie policy sono del PO.
- **File da copiare sul server** (nell'ordine; non c'e nessun file nuovo): `App_Code/KeepStoreConsent.vb`, `App_Code/KeepStoreGoogleCustomerReviews.vb`, `App_Code/KeepStoreSecurity.vb`, poi `Page.master`, `Page.master.vb`, `consent.aspx.vb`, `ordine.aspx`, `ordine.aspx.vb`, `documentidettaglio.aspx`, `documentidettaglio.aspx.vb`.

CONSEGNA SERVER SOSPESA.
