# Newsletter: cosa deve fare Enzo, passo per passo

Task `NEWSLETTER-TABLE-1A` (29/11/2026). Richiesta del PO: una tabella per gestire la newsletter, alimentata dall'e-mail e dal flag «NewsLetter» dei clienti, gli script e la schermata del gestionale, **integrando cio che esiste prima di creare maschere nuove**. Questa guida e una proposta: nel repository del gestionale non e stato scritto nulla. Script: [NEWSLETTER_DB_SCRIPTS](NEWSLETTER_DB_SCRIPTS.md).

## Le regole che non si discutono
1. **La tabella `utenti` non cambia colonne.** Il gestionale salva la scheda passando tutte le colonne per posizione (`AggiornaDati` in HelpMe.vb): una colonna in piu romperebbe `NewUtenti` e `ModUtenti`. La migrazione aggiunge a `utenti` solo un **indice** e **cinque trigger** nuovi; i trigger `ControllaUtenti_*` restano com'erano.
2. **Le regole stanno nel database.** Lo stato della newsletter lo calcola il database (trigger e routine); il gestionale e il sito chiamano la routine `NewsletterImposta`, non scrivono a mano nella tabella.
3. **Una disiscrizione vale per l'azienda** (negozio) da cui il cliente si disiscrive (decisione del PO).

## Chi fa che cosa, in quale ordine
| Fase | Chi | Cosa |
| --- | --- | --- |
| 1 | PO | Su `taikun`: preflight, forward, verify (script nel documento; fatto il 29/11/2026). Poi gli script di [NEWSLETTER_VIEWS_DB_SCRIPTS](NEWSLETTER_VIEWS_DB_SCRIPTS.md) (preflight, forward, verify): elenchi per le campagne separati per azienda e listino al posto delle viste di prova `1_pubblico` ... `10_webaffare`, che si tolgono, e correzione del trigger `NewsletterUtenti_au`. Poi riavvia il gestionale (il registro dei parametri si legge all'avvio). |
| 2 | Enzo | Il tab «Iscritti newsletter» in `frmListaMailing` (sotto) e il collaudo su `taikun`. |
| 3 | Enzo | Ogni altro database: il programma di confronto porta la struttura (tabella, indice su `utenti`, funzione, due routine, cinque trigger, vista), poi si esegue lo script **dati**, poi **verify**. |
| 4 | Sito | `NEWSLETTER-WEB-1B` (casella «Voglio ricevere la newsletter» alla registrazione): dopo la fase 1. |
| 5 | PO, poi Enzo | `NEWSLETTER-DOUBLE-OPTIN-1A`: la casella spuntata manda un'e-mail con un link valido 7 giorni e il consenso nasce solo quando il cliente conferma dalla pagina del link. Script in [NEWSLETTER_OPTIN_DB_SCRIPTS](NEWSLETTER_OPTIN_DB_SCRIPTS.md) (tabella `newsletter_conferme`, tre routine `NewsletterConfermaRichiedi`, `NewsletterConfermaAnnulla`, `NewsletterConfermaEsegui`): il PO su `taikun`, poi il programma di confronto sugli altri database. Il gestionale non le usa: nessuna maschera da cambiare. |

## Fase 1 - Database (lo fa il PO, tu aspetti)
Il forward crea tutto e importa gli indirizzi dei clienti di oggi: una riga per azienda e indirizzo valido, **iscritto** se almeno un cliente con quell'indirizzo ha `NewsLetter = 1` e tipo diverso da 5 (come le viste `1_pubblico` ... `10_webaffare`), con **consenso non verificato** (oggi l'iscrizione e automatica). Le campagne di oggi non cambiano (decisione del PO: l'elenco contiene tutti gli iscritti, con la colonna del consenso).

## Fase 2 - Gestionale: nessuna maschera nuova

### 2.1 Scheda cliente (`frmUtente`, `frmListaUtenti2`): nessuna modifica
Il campo «NewsLetter» che gia c'e alimenta da solo la tabella: spunta = iscritto, tolta = disiscritto (data registrata dal database), **salvo un indirizzo iscritto direttamente** (`IscrittoDiretto = 1`: iscrizione esplicita dal tab 2.2 o dal sito con la casella «Voglio ricevere la newsletter», `NEWSLETTER-WEB-1B`): in quel caso togliere la spunta non basta, l'indirizzo resta iscritto finche non si usa «Disiscrivi» del tab 2.2 (`NewsletterImposta` con 0). Il default della scheda nuova resta 1 (decisione del PO). **Da sapere:** se l'indirizzo e stato **disiscritto esplicitamente** (dal tab 2.2 o dal sito), il database rimette a 0 la spunta anche se la scheda la salva a 1: e voluto (una scheda aperta da prima non deve reiscrivere chi si e tolto). Dopo il salvataggio conviene ricaricare la riga dalla tabella, cosi la griglia mostra il valore vero. Per reiscrivere un disiscritto si usa il tab 2.2.

### 2.2 Tab «Iscritti newsletter» in `frmListaMailing` (accanto all'elenco dei mailing)
```
+-- Lista Mailing ------------------------------------------------------------------+
| [ Mailing ] [ Iscritti newsletter ]                                               |
| Azienda [ v ]  Stato [Iscritti v]  Consenso [Tutti v]  Listino [Tutti v]  [Aggiorna]|
| +-------------------------------+---------------------+--------+---------+-------+ |
| | Email                         | Cliente             | Listino| Iscritto|Consenso| |
| | mario.rossi@example.com       | ROSSI MARIO         |   1    |   Si    |  No    | |
| +-------------------------------+---------------------+--------+---------+-------+ |
| [ Nuovo indirizzo ] [ Iscrivi ] [ Disiscrivi ] [ Esporta CSV ]   Totale: 11.776   |
+-----------------------------------------------------------------------------------+
```
- **Origine dei dati:** la vista `vnewsletter_iscritti`, SEMPRE filtrata per l'azienda scelta, con parametro: `SELECT * FROM vnewsletter_iscritti WHERE AziendeId = ?` (mai il valore concatenato nel testo). Profilo griglia nuovo in `sysimpostazionigriglia` (per esempio `ListaIscrittiNewsletter`) con le colonne e didascalie dell'Appendice A; `UtentiId` nascosta.
- **Filtri:** Stato (Tutti / Iscritti `Iscritto = 1` / Disiscritti `Iscritto = 0`), Consenso (Tutti / Verificato / Non verificato), Listino (Tutti / un listino / Senza listino). Il filtro Listino **non** usa la colonna `Listino` di `vnewsletter_iscritti` (e quella del solo cliente collegato, il piu recente: un indirizzo con piu clienti finirebbe nel listino sbagliato, misurati 39 casi su `taikun`), ma la vista `vnewsletter_destinatari`: `... WHERE AziendeId = ? AND Email IN (SELECT Email FROM vnewsletter_destinatari WHERE AziendeId = ? AND Listino = ?)` (per «Senza listino»: `Listino IS NULL`). Le colonne Cliente e Listino della griglia restano quelle del cliente collegato, solo da leggere.
- **Iscrivi** (riga selezionata o indirizzo nuovo): chiede «Il cliente ha dato il consenso esplicito? Si / No» e chiama `NewsletterImposta(azienda, email, 1, 'gestionale', 1 se Si altrimenti 0, @RetVal)`. Toglie anche un'eventuale disiscrizione esplicita e mette `NewsLetter = 1` a tutti i clienti di quell'azienda con quell'indirizzo.
- **Disiscrivi:** conferma, poi `NewsletterImposta(azienda, email, 0, 'gestionale', 0, @RetVal)`: disiscrizione esplicita (la spunta della scheda non la annulla) e `NewsLetter = 0` a tutti i clienti dell'azienda con quell'indirizzo.
- **Nuovo indirizzo:** per chi non e cliente (per esempio chi chiede di iscriversi in negozio): campo e-mail + domanda sul consenso, poi Iscrivi.
- **Esito della routine:** `@RetVal` = Id della riga; `-1` = e-mail non valida (messaggio «Indirizzo e-mail non valido»). Si chiama come le altre routine col registro `sysparametristored` (le righe le crea lo script).
- **Esporta CSV:** dalla vista `vnewsletter_destinatari` (gia solo iscritti; un indirizzo compare nel listino di ogni suo cliente iscritto della stessa azienda, flag NewsLetter = 1 e tipo diverso da 5), SEMPRE con l'azienda: un listino `SELECT Email, Listino, ConsensoVerificato FROM vnewsletter_destinatari WHERE AziendeId = ? AND Listino = ?`; senza listino `... AND Listino IS NULL` (clienti iscritti senza listino e iscritti senza un cliente iscritto); tutti `SELECT Email, MAX(ConsensoVerificato) FROM vnewsletter_destinatari WHERE AziendeId = ? GROUP BY Email` (un indirizzo una volta sola). Colonne `Email;Listino;ConsensoVerificato` (nell'export «tutti» senza Listino); il totale mostrato e il numero di indirizzi diversi (`COUNT(DISTINCT Email)`). Testo UTF-8; un valore che inizia con `=`, `+`, `-` o `@` va preceduto da un apostrofo (protezione dei fogli di calcolo).
- **Permessi:** il tab lo vedono gli operatori che oggi aprono la Lista Mailing.

### 2.3 Dopo (facoltativo): destinatari nel mailing
Oggi `frmMailing` prepara solo la pagina HTML delle offerte (FTP), senza destinatari ne invio. Se in futuro serve, un tab «Destinatari» potra leggere `vnewsletter_destinatari` con gli stessi filtri dell'export: non fa parte di questo task.

### 2.4 Collaudo della fase 2 (su `taikun`, con indirizzi di prova)
1. Nuovo indirizzo `prova1@example.test` con consenso Si: compare iscritto, consenso Si.
2. Disiscrivi: Iscritto No. Apri un cliente con quell'indirizzo, spunta NewsLetter e salva: dopo la ricarica la spunta e tolta.
3. Iscrivi di nuovo: iscritto, spunta del cliente a 1.
4. Esporta CSV con il filtro di un listino: solo iscritti di quel listino e di quell'azienda, nessun cliente di tipo 5; un indirizzo con due clienti iscritti in due listini compare in tutti e due gli export; lo stesso indirizzo in Azienda 1 e Azienda 2 compare solo nell'export dell'azienda scelta.
5. Cancella gli indirizzi di prova.

## Fase 3 - Allineare ogni altro database (tu, con il programma di confronto)
Il programma deve portare: tabella `newsletter_iscritti` (con indici e vincolo), indice `ix_utenti_azienda_email` su `utenti`, funzione `NewsletterEmail`, routine `NewsletterRicalcola` e `NewsletterImposta`, i cinque trigger `NewsletterUtenti_*` su `utenti`, vista `vnewsletter_iscritti`. **Da confermare:** che porti anche trigger e indici (se non li porta, si esegue il forward su quel database invece del dati). Poi: script **dati** (carica gli indirizzi e il registro; si ferma senza scrivere se manca la struttura) e **verify** (deve dire `NEWSLETTER_DB_VERIFY_OK`). Poi, su ogni database, gli script di [NEWSLETTER_VIEWS_DB_SCRIPTS](NEWSLETTER_VIEWS_DB_SCRIPTS.md) (preflight, forward, verify): il preflight elenca le viste di prova che quel database ha (si riconoscono dal contenuto, non dal nome) e il forward le archivia e le toglie, crea `vnewsletter_destinatari` e corregge il trigger `NewsletterUtenti_au`. Poi la struttura delle conferme via e-mail (`NEWSLETTER-DOUBLE-OPTIN-1A`): tabella `newsletter_conferme` (con i suoi indici) e le tre routine `NewsletterConfermaRichiedi`, `NewsletterConfermaAnnulla`, `NewsletterConfermaEsegui`, poi il **verify** di [NEWSLETTER_OPTIN_DB_SCRIPTS](NEWSLETTER_OPTIN_DB_SCRIPTS.md) (`NEWSLETTER_OPTIN_VERIFY_OK`); l'account del sito su quel database deve poter eseguire (`EXECUTE`) le tre routine. La tabella contiene le prove dei consensi confermati: non va svuotata. **Da confermare:** che il programma di confronto non ricrei su un database le viste di prova tolte (o non le cancelli dove servono) e come tratta la tabella `newsletter_viste_archivio` (e solo un archivio per il ritorno indietro: non serve copiarla).

## Appendice A - Campi della tabella `newsletter_iscritti`
| Campo | Tipo | Null | Predefinito | Significato |
| --- | --- | --- | --- | --- |
| Id | int, auto | no | | identificativo |
| AziendeId | int | no | | azienda (negozio) |
| Email | varchar(254) ascii_bin | no | | indirizzo normalizzato (minuscole, senza spazi ai lati); unico con AziendeId |
| UtentiId | int | si | NULL | cliente collegato (il piu recente con quell'indirizzo), NULL se nessuno |
| Iscritto | int (0/1) | no | 0 | stato calcolato dal database |
| IscrittoDiretto | int (0/1) | no | 0 | iscrizione esplicita (tab o sito) |
| DisiscrittoEsplicito | int (0/1) | no | 0 | disiscrizione esplicita: la spunta della scheda non la annulla |
| ConsensoVerificato | int (0/1) | no | 0 | consenso esplicito registrato |
| Origine | varchar(30) ascii | no | utenti | dove e nata la riga, non cambia piu: quasi sempre `utenti` (la crea il database appena esiste un cliente) o `import_utenti`; `gestionale`, `registrazione_web`, `modulo_web` solo per un indirizzo senza cliente |
| DataIscrizione | datetime | si | NULL | ultima iscrizione (NULL per gli importati: data non nota) |
| DataDisiscrizione | datetime | si | NULL | ultima disiscrizione |
| DataConsenso | datetime | si | NULL | quando il consenso e stato registrato |
| DataModifica | timestamp | no | adesso, aggiornata | ultima modifica della riga |
| CodiceDisiscrizione | char(32) ascii_bin | no | casuale | per un futuro link «disiscriviti» (non mostrarlo) |
| Note | varchar(250) | si | NULL | nota libera |
| OrigineConsenso | varchar(30) ascii, collation ascii_general_ci | si | NULL | da dove e arrivato l'ultimo consenso (`registrazione_web` = link e-mail confermato, `gestionale` = tab «Iscritti newsletter», `modulo_web`); NULL = nessun consenso dopo `NEWSLETTER-ORIGIN-1A` o provenienza non nota. Lo scrive solo `NewsletterImposta` (con consenso = 1), insieme a `DataConsenso`; in coda alla tabella e alla vista `vnewsletter_iscritti`. Script: [NEWSLETTER_ORIGIN_DB_SCRIPTS](NEWSLETTER_ORIGIN_DB_SCRIPTS.md) |

**Campo nuovo `OrigineConsenso` (NEWSLETTER-ORIGIN-1A, 01/12/2026).** Sugli altri database il programma di allineamento aggiunge la colonna nella stessa posizione e porta la routine `NewsletterImposta` e la vista `vnewsletter_iscritti` nuove; dopo, ridare `EXECUTE` su `NewsletterImposta` agli account del sito e del gestionale se diversi da quello che ha creato la routine. Nel tab «Iscritti newsletter» la colonna si puo mostrare con didascalia «Provenienza consenso» (vuota = non nota).

## Appendice B - Difetti gia presenti, non toccati
- Le viste `1_pubblico` ... `10_webaffare` non filtravano per azienda (su `taikun` `10_webaffare` univa 6.602 iscritti di Azienda 2 e 13 di Azienda 1): **risolto** da `NEWSLETTER-VIEWS-1A` (viste tolte su decisione del PO, sostituite da `vnewsletter_destinatari`).
- `frmListaMailing` carica i mailing senza filtro per azienda.
- La disiscrizione oggi e solo un testo («scrivi al mittente», frmLoginUser): nessuna funzione la registrava.
