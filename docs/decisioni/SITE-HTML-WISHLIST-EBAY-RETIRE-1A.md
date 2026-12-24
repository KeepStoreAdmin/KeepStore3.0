scelte: livello L (accesso, ripresa dell'accesso, registrazione), ChatGPT GPT-6.3 Astra xhigh, revisore Opus 5.5 xhigh, esecutore Fable 5.2.

# SITE-HTML-WISHLIST-EBAY-RETIRE-1A - decisione e manuale del ritiro

Decisione del PO (23/12/2026): i campi «HTML wishlist» (`utenti.genera_html_mail`), «Codice HTML eBay» (`utenti.genera_html_ebay`) e `utentirapporto.ConOfferta` non servono piu e si ritirano. Il ritiro ha tre fasi, in quest'ordine: (1) questo task, il sito non usa piu i campi, poi pubblicazione del PO; (2) il gestionale, con le sue routine e viste; (3) solo alla fine, con un task a parte e il si del PO, lo script su `taikun` eseguito come `ks_taikun` che cancella le colonne.

## ATTENZIONE: che cosa si rompe se l'ordine non e rispettato

- **Colonne cancellate prima che questo task sia pubblicato su OGNI sito di OGNI database allineato**: l'accesso si ferma (la pagina di accesso e il modulo della master leggono il campo da `vlogin`, fuori da ogni controllo), la ripresa dell'accesso «Resta collegato» viene annullata, la registrazione si ferma se le routine non sono state riscritte. Vale anche per un ritorno indietro del sito a una versione precedente a questo task: questo SHA e la versione minima.
- **Colonna cancellata prima di ricreare la vista `vlogin`**: MySQL 8.4 risponde `ERROR 1356` a OGNI lettura di `vlogin`, anche a quelle che non nominano la colonna. `vlogin` e letta a ogni richiesta di un utente collegato, dal checkout, dagli ordini, dal recupero della password e dalle e-mail dei pagamenti: si ferma tutto il sito per gli utenti collegati, non solo l'accesso.
- **Parametri tolti dalla firma di `Newutenti` o `Newutentirapporto`** mentre il sito e acceso: la registrazione risponde «Incorrect number of arguments» a ogni tentativo, finche l'applicazione non viene riavviata (il connettore del sito tiene in memoria la firma vecchia).

## Fatti misurati (LAB, MySQL 8.4.13)

- `vlogin` (63 colonne) nomina `genera_html_mail`; `vlistautentiattivi` nomina i due campi HTML (il sito non la usa); `Newutenti` (37 parametri, n.27 e n.29), `Modutenti` (38), `Newutentirapporto` (9, n.3), `Modutentirapporto` (10) e `utente` li nominano. Nessun trigger. Dati: `genera_html_mail=1` su 29 utenti su 15.994.
- Sonda sulla vista: dopo `DROP COLUMN`, `SELECT id, nome` e `SELECT *` dalla vista danno `ERROR 1356`; la routine che scrive la colonna da `ERROR 1054`; con la vista ricreata senza la colonna tutto torna a funzionare.
- Sonda sul connettore del sito (MySql.Data 8.0.33, legame dei parametri per nome): un parametro dichiarato dalla routine e non passato e un errore; un parametro passato e non piu dichiarato e ignorato solo dopo un riavvio dell'applicazione.
- Nel sito nessun lettore usa le posizioni delle colonne di `vlogin` o di `utenti`: togliere una colonna non sposta nessuna lettura.

## Che cosa cambia nel sito

- Accesso (`login.aspx.vb`, modulo di accesso di `Page.master.vb`): non si legge piu il campo e non si scrive piu la chiave di sessione.
- Ripresa dell'accesso (`App_Code/KeepStoreStaySignedIn.vb`, `Page.master.vb`): il campo esce dalla lettura del profilo; data della password e «puo ordinare» restano al loro posto.
- Chiavi di sessione: la chiave esce dall'elenco dell'uscita (`Page.master.vb`) e da quello del rinnovo della sessione (`App_Code/KeepStoreSignInSessionRenew.vb`).
- Wishlist (`wishlist.aspx`, `wishlist.aspx.vb`): il tasto «Crea HTML» e il suo gestore spariscono (portava a `mail_html_entropic.aspx`, pagina che non esiste).
- Registrazione (`registrazione.aspx.vb`): **nessun cambio di comportamento**. I tre parametri restano, a valore fisso (0, 0, NULL), perche la firma delle routine li dichiara; un commento lo spiega.

## Contratto per le fasi 2 e 3

1. Le colonne si cancellano solo quando ogni sito di ogni database allineato ha almeno questo SHA.
2. Ordine sul database: prima `vlogin` e `vlistautentiattivi` ricreate senza i campi e le cinque routine riscritte senza le colonne nel corpo, poi le colonne. Mai l'inverso. Il programma di allineamento parte da `taikun`: l'ordine che applica agli altri database (tabelle, viste, routine) va provato prima su due schemi di prova.
3. `Newutenti` e `Newutentirapporto` (e, per il gestionale, `Modutenti` e `Modutentirapporto`) **tengono la firma di oggi**: i parametri restano e il corpo li ignora. Non rigenerarle con `AutoStoredProcedure`, che toglierebbe i parametri. Se si decide di toglierli: sito e routine cambiano insieme e l'applicazione va riavviata su ogni sito.
4. `ConOfferta`: oggi la registrazione del sito scrive NULL; se la routine smette di scriverla prima della cancellazione, le righe nuove prendono il valore predefinito 0. Da valutare nel gestionale (`frmNewSpeedSearch.vb` la nomina).
5. `docs/UTENTI_INTERNAZIONALI_DB_SCRIPTS.md` (`GESTIONALE-UTENTI-DB-1B`, non ancora eseguito su `taikun`) riscrive `Newutenti` e `Modutenti`: tiene i due parametri HTML e scrive ancora le due colonne. Lo script che cancella le colonne parte da quelle versioni, non da quelle di oggi.
6. Prima delle fasi 2 e 3: `Tools\Test-HtmlWishlistEbayRetire.ps1 -Lab` (confronta la firma delle due routine del LAB con i parametri passati dal sito) e la lettura di `information_schema.PARAMETERS` su `taikun`. Il controllo non gira da solo nella CI.

## Pubblicazione (quando il PO la riapre)

File da copiare, **in quest'ordine** (un ordine diverso puo dare un errore di compilazione su tutte le pagine per il tempo della copia):

1. `Page.master.vb`, `login.aspx.vb`, `wishlist.aspx.vb`, `registrazione.aspx.vb`
2. `wishlist.aspx`
3. `App_Code/KeepStoreStaySignedIn.vb`, `App_Code/KeepStoreSignInSessionRenew.vb`

Nessuna modifica al database, nessuna configurazione. Ritorno indietro: gli stessi file della versione precedente, in ordine inverso (possibile solo finche le colonne esistono). La copia riavvia l'applicazione: gli utenti collegati senza «Resta collegato» rifanno l'accesso; una wishlist gia aperta va ricaricata.

## Esito

A, SOURCE (23/12/2026). `Tools/Test-HtmlWishlistEbayRetire.ps1`: rosso sulla stable `c83e5d61` (20 errori: 16 di sorgente, 4 di comportamento sul LAB, fra cui la lettura del profilo che da l'errore 1054 senza la colonna); verde dopo, sul LAB ricaricato dal `taikun` del 23/12/2026: sorgenti S00-S05, vista ombra senza la colonna (L01, L02), modulo vero di «Resta collegato» compilato e provato con la colonna presente e assente (L03, 10 controlli per giro), firma delle due routine uguale ai parametri del sito (L04); 9 mutazioni bocciate. Precompilazione PASS. Test correlati: nessun fallimento nuovo (`Test-LoginPostOriginGuard` e `Test-LoginSessionRenew` erano gia nei fallimenti noti).

Revisioni: ChatGPT GPT-6.3 Astra xhigh, eseguita: accolti la protezione delle sonde nel test versionato e la prova sulla vista ridotta; smentiti con la lettura del codice il blocco sul biglietto di rinnovo (l'elenco delle chiavi e un filtro) e sui lettori per posizione (non ce ne sono; ora lo vieta S05); rimandato al task del database l'ordine di cancellazione fra piu aziende. Revisore Opus 5.5 xhigh, eseguita, SICURO: accolti l'ordine di copia dei file, il divieto di rigenerare le routine, il controllo `-Lab` obbligatorio prima delle fasi 2 e 3, la versione minima del sito. Gate di certezza: PASS.

Limiti: il legame dei parametri per nome sul server e dedotto (configurazione non letta), non misurato; una wishlist aperta durante la copia va ricaricata.
