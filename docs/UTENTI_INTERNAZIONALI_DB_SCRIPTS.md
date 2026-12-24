# Script `GESTIONALE-UTENTI-DB-1B` (revisione `1C`): database dell'anagrafica internazionale di clienti e fornitori

Richiesta del PO del 23/12/2026 (bozza «Clienti e Fornitori» approvata) e direttiva del 24/12/2026: **nessuna tabella nuova**; si usano e si allargano le tabelle che esistono, e si aggiungono solo le tre colonne che non hanno alternativa («Tre colonne subito»). Questo documento sostituisce la versione 1A (due tabelle collegate, PR 982), che **non è mai stata eseguita** su nessun database. Sono gli script del **primo dei cinque passi** (poi la maschera nuova, poi documenti, stampe e ordine del sito con gli indirizzi esteri, poi sconto extra, poi sub agente).

**Revisione 1C del 24/12/2026: usare solo i blocchi con `_1C_` nel nome.** La prima versione, lanciata su `taikun` il 24/12/2026, si è fermata da sola senza scrivere nulla: su `taikun` le due routine dei documenti (`Newdocumenti`, `Moddocumenti`) hanno un **modo SQL** diverso dalle altre otto (sono «rigorose»: un valore che non sta nella colonna dà errore invece di essere tagliato), mentre nella copia di prova tutte e dieci risultavano uguali, perché il backup fatto con SQLyog non conserva il modo di ogni routine. Lo stop è stato giusto: quella versione avrebbe ricreato anche le due routine dei documenti nel modo non rigoroso. Ora **ogni routine viene ricreata nel modo che ha oggi su `taikun`**, in avanti e nel ritorno indietro, e il ritorno indietro non restringe le colonne se una routine non è tornata.

**NON ESEGUIRE ANCORA SU `taikun`.** Questi script si eseguono **insieme a quelli del passo 3** (documenti e ordine del sito), non ancora pronti: la routine dell'ordine del sito (`Carrello_Documento`) taglia ancora il CAP della sede a 6 caratteri e la destinazione a 255. Finché nessun programma scrive valori più lunghi di oggi non cambia nulla, ma la maschera nuova li scriverà. Stato per ambiente nel [registro](KEEPSTORE_TASK_REGISTER.md).

**Che cosa fa.**

| Oggetto | Tipo | A che cosa serve |
| --- | --- | --- |
| `utenti.Lingua`, `utenti.Eori` | colonne nuove in coda a `utenti` | lingua dei documenti e delle e-mail; codice EORI per le dogane |
| `utentiindirizzi.Sospesa` | colonna nuova in coda a `utentiindirizzi` | sede da non usare più nei documenti nuovi |
| `utentiindirizzi.Zona` | colonna allargata a 100 | quartiere, distretto o frazione della sede (oggi 50) |
| `utenti.Piva`, `documenti.Piva` | colonne allargate a 20 | partita IVA o codice fiscale estero (oggi 12 e 11) |
| `utentiindirizzi.CapA`, `documentidestinazioni.CapA` | colonne allargate a 10 | CAP estero delle sedi (oggi 7) |
| `utenticontabili.Iban` | colonna allargata a 34 | IBAN estero (oggi 27, la misura italiana) |
| dieci routine | stessi nomi; parametri allargati e, in quattro, i parametri delle colonne nuove | `ControllaUtente`, `Newutenti`, `Modutenti`, `Newutentiindirizzi`, `Modutentiindirizzi`, `Newutenticontabili`, `Modutenticontabili`, `Newdocumenti`, `Moddocumenti`, `utente` |

**Campi nuovi** (dichiarazione completa).

| Tabella | Nome | Tipo | Lunghezza | Predefinito | NULL | Posizione | Significato |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `utenti` | `Lingua` | varchar (`utf8mb4_0900_ai_ci`) | 5 | NULL | sì | dopo `Esigibilita` (ultima) | lingua dei documenti e delle e-mail, per esempio `it`, `en`, `de`; vuota = italiano |
| `utenti` | `Eori` | varchar (`utf8mb4_0900_ai_ci`) | 17 | NULL | sì | dopo `Lingua` | codice EORI per le dogane |
| `utentiindirizzi` | `Sospesa` | int | - | 0 | no | dopo `NazioneA` (ultima) | 1 = sede da non usare più (non proposta nei documenti nuovi), 0 = attiva |

**Campi che esistono già e si riusano, senza toccare il database:** il referente del cliente va in `utenti.Msn` (50 caratteri; oggi è vuoto quasi ovunque, 34 clienti hanno un valore storico che si guarda nel passo 2); la seconda riga dell'indirizzo sta nello stesso campo dell'indirizzo, a capo (`utenti.Indirizzo` e `utentiindirizzi.IndirizzoA`, 200 caratteri); il quartiere della sede legale sta nell'indirizzo, quello delle altre sedi in `Zona`. Le etichette le cambia la maschera nuova (passo 2).

**Colonne allargate** (stesso set di caratteri `utf8mb4_0900_ai_ci`, stesso NULL, stesso predefinito: cambia solo la lunghezza).

| Tabella | Colonna | Prima | Dopo |
| --- | --- | --- | --- |
| `utenti` | `Piva` | 12 | 20 |
| `documenti` | `Piva` | 11 | 20 |
| `utenticontabili` | `Iban` | 27 | 34 |
| `utentiindirizzi` | `CapA` | 7 | 10 |
| `documentidestinazioni` | `CapA` | 7 | 10 |
| `utentiindirizzi` | `Zona` | 50 | 100 |

**Perché le colonne nuove stanno in coda e le routine cambiano nello stesso script.** Il gestionale salva clienti e sedi passando alle routine i valori **nell'ordine delle colonne** della tabella (`HelpMe.AggiornaDati`), con i nomi presi dal registro `sysparametristored`, che riscrive da solo a ogni avvio leggendo le routine. Per questo: le tre colonne sono le ultime; `Newutenti` e `Modutenti` ricevono `parLingua` e `parEori`, `Newutentiindirizzi` e `Modutentiindirizzi` ricevono `parSospesa`, nella stessa posizione (subito prima di `parId` / `parRetVal`); la routine `utente`, che apre la scheda del cliente, restituisce anche `Lingua` ed `Eori`. Così **le versioni del gestionale già installate continuano a salvare** senza essere aggiornate: conservano lingua, EORI e sede sospesa che trovano e non li cambiano. Lo script si ferma da solo se l'ordine delle colonne non è quello atteso.

**Le altre modifiche alle routine**, come nella versione 1A: dodici parametri più larghi (partita IVA 20, codice fiscale 20 in `ControllaUtente`, CAP della sede 10, zona 100, IBAN 34); ogni parametro di testo dichiarato `utf8mb4` con collation `utf8mb4_0900_ai_ci`, la stessa delle colonne; `Newutenti`, `Newutentiindirizzi` e `Newutenticontabili` restituiscono l'id della riga appena inserita (`LAST_INSERT_ID()`) invece del più alto della tabella.

**Che cosa non fa.** Non crea tabelle né trigger. Non cambia nessun dato esistente. Non tocca il registro `sysparametristored` (lo riscrive il gestionale), la routine dell'ordine del sito `Carrello_Documento` né le stampe: sono il passo 3.

**Ordine di rilascio (vincolante).**

1. **Prima il sito.** La registrazione del sito (`registrazione.aspx.vb`) chiama `Newutenti` e `Newutentiindirizzi`: la versione di questo task passa sempre i tre parametri nuovi e funziona sia con le routine di oggi sia con quelle nuove (provato). Va pubblicata su **tutti** i siti prima dello script. Un sito non aggiornato, dopo lo script, rifiuta le registrazioni (errore, nessun dato scritto) finché non viene aggiornato.
2. **Poi lo script**, insieme a quello del passo 3, con **tutti i gestionali chiusi**: preflight → forward → routine → verify. Forward e routine partono **solo con la conferma di rilascio**, eseguita prima nella stessa finestra di SQLyog: `SET @KeepStoreConfirmUtentiInternazionaliRilascio = 1;`. Vale per il forward e per il blocco routine eseguito subito dopo; alla fine del blocco routine si azzera da sola, quindi per rieseguire va data di nuovo. Con quella riga si dichiara che la registrazione aggiornata è su tutti i siti, che gli script del passo 3 sono pronti e che tutti i gestionali sono chiusi. Senza, i due blocchi si fermano con `KEEPSTORE_STOP_CONFERMA_MANCANTE` e non scrivono nulla; il preflight e il verify, che leggono soltanto, si possono eseguire sempre.
3. **Poi si riaprono i gestionali.** All'avvio ogni gestionale rilegge le routine e riscrive il registro. Un gestionale rimasto aperto durante lo script **rifiuta i salvataggi di clienti e sedi** (messaggio di errore, nessun dato scritto) finché non viene chiuso e riaperto; lo stesso vale per una scheda cliente rimasta aperta da prima: va chiusa e riaperta.
4. Rieseguire il verify dopo il primo avvio: `RoutineColRegistroAllineato_su_10` deve essere 10.
5. La maschera nuova (passo 2) scrive lingua, EORI e sede sospesa **solo se** il registro del database contiene i parametri nuovi.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo (in SQLyog: Tools → Preferences → scheda General → «Halt Execution of Queries on Error») ed eseguendo ogni blocco per intero. Servono MySQL 8.4 e, a `ks_taikun`, i privilegi `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER`, `DROP`, `CREATE ROUTINE`, `ALTER ROUTINE` sullo schema: il preflight li controlla (`VersioneOk`, `PrivilegiOk`). In più il forward, **prima di toccare un oggetto vero**, crea, modifica e cancella una tabella di prova (`keepstore_prova_utenti`): se il server non lo permette si ferma lì, senza aver cambiato nulla. In quel caso non ripiegare su `ADMINROOT`: avvisare Claude.

**Protezione.** Ogni blocco confronta in modo esatto database e account con i due parametri in testa. Se non coincidono, i blocchi che scrivono mettono la **sessione in sola lettura** e poi si fermano con l'errore `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI`: da quel momento MySQL rifiuta ogni scrittura (errore 1792), anche le routine, che non possono passare da `PREPARE`. Lo stesso accade se le precondizioni non tornano (`KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE`), se la prova dei permessi fallisce (`KEEPSTORE_STOP_PERMESSI_NON_SUFFICIENTI`) o se manca la conferma del rollback (`KEEPSTORE_STOP_CONFERMA_MANCANTE`). Dopo uno STOP, o dopo un qualunque errore a metà di un blocco, **chiudere e riaprire la connessione** di SQLyog prima di rieseguire: la finestra resta in sola lettura e può restare con il modo SQL dell'ultima routine.

**Le routine di partenza.** Gli script partono solo se le dieci routine sono quelle lette da `taikun` il 23/12/2026 (impronta di modo SQL, tipo di sicurezza, parametri e corpo) oppure già quelle nuove, e se le colonne di `utenti` e `utentiindirizzi` sono nell'ordine atteso. Se `ks_taikun` non può leggere il corpo di una routine creata da un altro account, vale la firma dei parametri più la data: la routine non deve essere stata modificata dopo il giorno scritto nel parametro `@ks_corpi_letti_fino_al`. Il preflight mostra, routine per routine, se il modo SQL e il tipo di sicurezza sono quelli attesi (`ModoOk`, `SicurezzaOk`) e se la routine è riconosciuta (`partenza`, `nuova` o `DIVERSA`). Se il preflight dice STOP, mandare a Claude le tabelle che mostra.

**Il modo SQL di ogni routine.** Dentro una routine MySQL applica il modo SQL con cui la routine è stata **creata**, non quello di chi la chiama. Su `taikun` (preflight del 24/12/2026) `Newdocumenti` e `Moddocumenti` sono in modo rigoroso (`STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION`), le altre otto in `NO_AUTO_VALUE_ON_ZERO`. Gli script impostano il modo giusto davanti a ogni routine e alla fine rimettono quello della finestra; un database in cui una delle dieci routine ha un modo diverso viene rifiutato dal preflight, senza scritture. Renderle tutte rigorose o tutte non rigorose cambierebbe il comportamento dei salvataggi: non è compito di questo script.

**Durata e blocchi.** Le colonne nuove e cinque delle sei colonne allargate non ricostruiscono le tabelle. `utentiindirizzi.Zona` da 50 a 100 **ricostruisce la tabella** (MySQL non lo fa in altro modo: errore 1846 con `INPLACE`): sul LAB, con 16.896 sedi, meno di un secondo, durante il quale le scritture sulle sedi aspettano. Con `lock_wait_timeout = 10` il forward si ferma da solo in circa 10 secondi se una transazione tiene una tabella; si rilancia. Il blocco routine fa prima `DROP` e poi `CREATE`: **dopo ogni blocco leggere l'Esito finale**; se non è quello atteso, rieseguire il blocco (riparte anche da una routine rimasta cancellata).

**Prima di `taikun`.** Gli script sono provati sul LAB (MySQL 8.4.13, copia di `taikun` del 23/12/2026) da `Tools/Test-UtentiInternazionaliDb.ps1`: parametri sbagliati senza nessuna scrittura; forward, routine, verify; i salvataggi del gestionale installato imitati con la sua stessa logica (`Tools/UtentiInternazionaliGestionaleHarness.vb`: cliente nuovo con la sua sede, modifica del cliente, sedi dalla scheda, dall'elenco e dal documento) con il registro riscritto come all'avvio, con il registro vecchio (tutto rifiutato, niente scritto) e nello stato a metà fra forward e routine; la registrazione del sito con i parametri letti dal sorgente (`Tools/UtentiInternazionaliSitoHarness.vb`) sulle routine di oggi e su quelle nuove; valori oltre misura; rollback rifiutato, rollback interrotto a metà e ripreso, rollback identico alla partenza; il LAB viene messo prima nei modi SQL di `taikun` e si controlla che ogni routine conservi il suo, anche con una provvigione fuori misura che nei documenti deve dare errore. **Non provato sul LAB, perché lì non si può:** i privilegi reali di `ks_taikun`, il log binario (sul LAB è spento), la lettura dei corpi delle routine da un account che non le ha create, il set di caratteri della connessione di SQLyog (MySQL lo annota nella routine; i corpi sono solo ASCII), il gestionale vero (la prova ne imita il salvataggio, non apre le maschere).

**Permessi sulle singole routine.** `DROP PROCEDURE` toglie i permessi dati a un account su quella singola routine (`GRANT EXECUTE ON PROCEDURE ...`); chi ha `EXECUTE` su tutto il database non è toccato. `ks_taikun` non può leggere i permessi degli altri account, quindi lo script non li può controllare. Prova indiretta: l'11/12/2026 tutte e dieci le routine sono già state cancellate e ricreate su `taikun` (correzione del proprietario) e da allora gestionale e sito hanno continuato a salvare documenti e clienti. Il preflight mostra se `ks_taikun` ha `EXECUTE` sul database (`EseguireSulloSchema`). Se dopo lo script un programma desse l'errore 1370 su una di queste routine, va riassegnato il permesso a quell'account (Enzo).

**Limiti dichiarati.** (1) Un valore più lungo della misura dà errore solo se la connessione è in modo rigoroso; altrimenti MySQL lo taglia, come già oggi: i limiti li applicano il sito e la maschera. (2) Se due persone salvano la stessa sede, vince l'ultima, come oggi per ogni altro campo: una scheda aperta prima che un collega segni la sede come sospesa, salvata dopo, la riporta attiva. (3) Lo stato a metà (colonne nuove, routine vecchie) è sicuro solo finché `Sospesa` vale 0 ovunque, cioè finché non è in uso la maschera nuova: per questo forward e routine si eseguono uno dopo l'altro e ogni database si verifica prima di aprirvi il gestionale nuovo.

**Ritorno indietro.** Il rollback rimette le dieci routine di prima (ognuna nel suo modo SQL), poi, **solo se tutte e dieci sono tornate**, restringe le sei colonne e toglie le tre colonne nuove; se si interrompe, si riesegue lo stesso blocco. Serve la conferma `SET @KeepStoreConfirmUtentiInternazionaliRollback = 1;` eseguita prima nella stessa sessione, con i gestionali chiusi. **Si rifiuta da solo, senza scrivere nulla,** se nel frattempo è stato salvato un valore che non sta nelle misure di prima (una partita IVA di 15 caratteri, un CAP di 8, una zona di 60, un IBAN di 30) o se le colonne nuove contengono dati: mostra i conteggi e si ferma. **Dopo un rollback vanno riavviati i siti (riciclo dell'applicazione) e i gestionali:** fino ad allora la registrazione del sito e i salvataggi di clienti e sedi danno errore, senza scrivere nulla (il programma ricorda i parametri nuovi).

**Altri database (Enzo).** Li allinea il programma di allineamento partendo da `taikun` (che è sempre la partenza, mai la destinazione), con queste attenzioni:
- **modo SQL delle routine:** dal 24/12/2026 (`GESTIONALE-ALLINEATORE-SQLMODE-1A`, gestionale `master` `392cfc9`) il programma di allineamento, **una volta ricompilato**, ricrea ogni routine col modo SQL che ha su `taikun` e segnala come «Differente» quelle con lo stesso testo e modo diverso: sugli altri database le due routine dei documenti diventano rigorose come su `taikun`. Con il programma compilato prima di quella data le routine ricreate restano tutte non rigorose (`NO_AUTO_VALUE_ON_ZERO`);
- **ordine dei trigger di `utenti`:** dal 24/12/2026 (`GESTIONALE-ALLINEATORE-TRIGGER-1A`, gestionale `master` `9da4771`) il programma, **una volta ricompilato**, ricrea i trigger nell'ordine in cui scattano su `taikun` (controllo dell'anagrafica prima, newsletter dopo) e col loro modo SQL; con il programma compilato prima un trigger ricreato finiva per ultimo nel suo gruppo;
- **tabelle e routine insieme, a gestionali chiusi:** un database con le colonne nuove e le routine vecchie (o il contrario) rifiuta le modifiche di clienti e sedi; il blocco verify, che è di sola lettura, dice se il database è completo (`UTENTI_INTERNAZIONALI_DB_VERIFY_OK`);
- le tre colonne nuove devono restare **le ultime** delle due tabelle, nell'ordine `Lingua`, `Eori` e `Sospesa`: il programma di allineamento le aggiunge dopo la colonna precedente, come su `taikun`; non spostarle e non aggiungerne altre in mezzo;
- le routine si **copiano** da `taikun`, non si rigenerano dalle colonne: i parametri di testo devono restare dichiarati con `CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci`; **non lanciare a mano `AutoStoredProcedure`** su `utenti`, `utentiindirizzi`, `utenticontabili` o `documenti`;
- le colonne di testo, nuove o allargate, vanno dichiarate per intero (`varchar(N) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci`): le tabelle hanno ancora `latin1` come predefinito e una colonna dichiarata senza set di caratteri lo prenderebbe, rovinando i testi non latini;
- le righe di `sysparametristored` delle dieci routine le riscrive il gestionale da solo al primo avvio (`AggiornaDb`), oppure con F12;
- finché non è eseguito anche il passo 3, non inserire CAP di sede più lunghi di 6 caratteri in clienti che ordinano dal sito.

## 20261224_UTENTI_INTERNAZIONALI_DB_1C_preflight.sql

```sql
-- GESTIONALE-UTENTI-DB-1C (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK. Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle dieci routine sono stati letti da taikun (copia del 23/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 9, 1, 0) AS PrivilegiOk, IF(@ks_base = 2 AND @ks_eng = 5, 1, 0) AS TabelleDiPartenzaOk,
       CONCAT(@ks_ord1, @ks_ord2) AS OrdineDelleColonneOk, CONCAT(@ks_o1, @ks_o2, @ks_o3, @ks_o4, @ks_o5, @ks_o6) AS ColonneAncoraStrette, CONCAT(@ks_n1, @ks_n2, @ks_n3, @ks_n4, @ks_n5, @ks_n6) AS ColonneGiaLarghe,
       CONCAT(@ks_x1, @ks_x2, @ks_x3) AS ColonneNuovePresenti, CONCAT(@ks_a1, @ks_a2, @ks_a3) AS ColonneNuoveGiuste,
       @ks_rp AS RoutinePresenti_su_10, @ks_ro AS RoutineDiPartenza, @ks_rn AS RoutineNuove,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT r.ROUTINE_NAME AS Routine, r.ROUTINE_TYPE AS Tipo, r.LAST_ALTERED AS UltimaModifica, IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 0, 1) AS CorpoLeggibile, r.SQL_MODE AS Modo,
       IF(CAST(r.SQL_MODE AS BINARY) = CAST(IF(r.ROUTINE_NAME IN ('Moddocumenti', 'Newdocumenti'), 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION', 'NO_AUTO_VALUE_ON_ZERO') AS BINARY), 1, 0) AS ModoOk, r.SECURITY_TYPE AS Sicurezza, IF(r.SECURITY_TYPE = 'DEFINER', 1, 0) AS SicurezzaOk,
       IF(r.DEFINER = CURRENT_USER(), 1, 0) AS ProprietarioSonoIo, r.CHARACTER_SET_CLIENT AS SetDiCaratteriAllaCreazione, r.COLLATION_CONNECTION AS CollationDellaConnessione, r.DATABASE_COLLATION AS CollationAllaCreazione,
       IF(CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'), 'partenza', IF(CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'), 'nuova', 'DIVERSA')) AS Riconosciuta,
       CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) AS Impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') ORDER BY r.ROUTINE_NAME;
SELECT @@global.log_bin AS LogBinario, @@collation_database AS CollationDelDatabase, @@session.sql_mode AS ModoDellaSessione, @@automatic_sp_privileges AS PermessiAutomaticiSulleRoutine,
       (SELECT IF(COUNT(*) > 0, 1, 0) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE = 'EXECUTE') AS EseguireSulloSchema;
SELECT (SELECT COUNT(*) FROM utenti WHERE CHAR_LENGTH(Piva) > 11) AS ClientiConPartitaIvaOltre11, (SELECT COUNT(*) FROM utentiindirizzi WHERE CHAR_LENGTH(CapA) > 5) AS SediConCapOltre5,
       (SELECT COUNT(*) FROM utenticontabili WHERE CHAR_LENGTH(Iban) > 0) AS IbanPresenti, (SELECT COUNT(*) FROM utenti WHERE CHAR_LENGTH(Msn) > 0) AS ClientiConMsnCompilato,
       (SELECT COUNT(*) FROM utentiindirizzi WHERE CHAR_LENGTH(Zona) > 0) AS SediConZonaCompilata;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_conf = NULL;
```

## 20261224_UTENTI_INTERNAZIONALI_DB_1C_forward.sql

```sql
-- GESTIONALE-UTENTI-DB-1C (forward): prova dei permessi con una tabella di prova, tre colonne nuove in coda alle tabelle esistenti
-- (utenti.Lingua, utenti.Eori, utentiindirizzi.Sospesa), sei colonne allargate. Nessuna tabella nuova, nessun trigger, nessuna istruzione USE,
-- nessun DEFINER, nessuna routine. Ripetibile: cio che e gia fatto non si rifa. Non cambia nessun dato esistente. Esito atteso: UTENTI_INTERNAZIONALI_DB_FORWARD_OK.
-- SUBITO DOPO eseguire il blocco routine: tabelle e routine di salvataggio cambiano insieme.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle dieci routine sono stati letti da taikun (copia del 23/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
-- conferma di rilascio, eseguita prima nella stessa finestra:  SET @KeepStoreConfirmUtentiInternazionaliRilascio = 1;
-- vuol dire: registrazione aggiornata pubblicata su TUTTI i siti, script del passo 3 pronti, TUTTI i gestionali chiusi. Senza, nessuna scrittura.
SET @ks_conf = IF(COALESCE(@KeepStoreConfirmUtentiInternazionaliRilascio, 0) = 1, 1, 0);
SET @ks_pre = IF(@ks_pre = 1 AND @ks_conf = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conf = 1, 'SELECT ''CONFERMA_DI_RILASCIO_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;

-- PASSO 1, prova dei permessi PRIMA di toccare un oggetto vero: creare, allargare, aggiungere una colonna, cancellare. Poi tutto si cancella.
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DROP TABLE IF EXISTS keepstore_prova_utenti', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE TABLE keepstore_prova_utenti (Id int NOT NULL, Valore varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT '''', PRIMARY KEY (Id)) ENGINE=InnoDB', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'INSERT INTO keepstore_prova_utenti (Id, Valore) VALUES (1, ''prova'')', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'ALTER TABLE keepstore_prova_utenti ADD COLUMN Nuova int NOT NULL DEFAULT 0 AFTER Valore', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'ALTER TABLE keepstore_prova_utenti MODIFY COLUMN Valore varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT ''''', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_prova = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'SELECT IF(COUNT(*) = 2 AND (SELECT COUNT(*) FROM keepstore_prova_utenti WHERE Id = 1 AND Valore = ''prova'' AND Nuova = 0) = 1, 1, 0) INTO @ks_prova FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ''keepstore_prova_utenti'' AND ((COLUMN_NAME = ''Valore'' AND COLUMN_TYPE = ''varchar(100)'') OR (COLUMN_NAME = ''Nuova'' AND ORDINAL_POSITION = 3))', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DROP TABLE IF EXISTS keepstore_prova_utenti', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_pre = IF(@ks_pre = 1 AND COALESCE(@ks_prova, 0) = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PROVA_DEI_PERMESSI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PERMESSI_NON_SUFFICIENTI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 2, colonne nuove IN CODA (il gestionale passa i valori alle routine nell ordine delle colonne)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_x1 = 0, 'ALTER TABLE utenti ADD COLUMN Lingua varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL AFTER Esigibilita', 'SELECT ''utenti.Lingua: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_x2 = 0, 'ALTER TABLE utenti ADD COLUMN Eori varchar(17) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL AFTER Lingua', 'SELECT ''utenti.Eori: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_x3 = 0, 'ALTER TABLE utentiindirizzi ADD COLUMN Sospesa int NOT NULL DEFAULT 0 AFTER NazioneA', 'SELECT ''utentiindirizzi.Sospesa: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 3, colonne allargate (definizione completa: stesso set di caratteri, stesso NULL, stesso predefinito)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_o1 = 1, 'ALTER TABLE utenti MODIFY COLUMN Piva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, ALGORITHM=INPLACE, LOCK=NONE', 'SELECT ''utenti.Piva: gia a 20'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_o2 = 1, 'ALTER TABLE documenti MODIFY COLUMN Piva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, ALGORITHM=INPLACE, LOCK=NONE', 'SELECT ''documenti.Piva: gia a 20'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_o3 = 1, 'ALTER TABLE utenticontabili MODIFY COLUMN Iban varchar(34) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, ALGORITHM=INPLACE, LOCK=NONE', 'SELECT ''utenticontabili.Iban: gia a 34'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_o4 = 1, 'ALTER TABLE utentiindirizzi MODIFY COLUMN CapA varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, ALGORITHM=INPLACE, LOCK=NONE', 'SELECT ''utentiindirizzi.CapA: gia a 10'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_o5 = 1, 'ALTER TABLE documentidestinazioni MODIFY COLUMN CapA varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL, ALGORITHM=INPLACE, LOCK=NONE', 'SELECT ''documentidestinazioni.CapA: gia a 10'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_o6 = 1, 'ALTER TABLE utentiindirizzi MODIFY COLUMN Zona varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT ''''', 'SELECT ''utentiindirizzi.Zona: gia a 100'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_conf = 1 AND @ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1, 'UTENTI_INTERNAZIONALI_DB_FORWARD_OK', 'STOP: schema non completo') AS Esito,
       CONCAT(@ks_n1, @ks_n2, @ks_n3, @ks_n4, @ks_n5, @ks_n6) AS ColonneLarghe, CONCAT(@ks_a1, @ks_a2, @ks_a3) AS ColonneNuoveGiuste;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_conf = NULL;
```

## 20261224_UTENTI_INTERNAZIONALI_DB_1C_routine.sql

```sql
-- GESTIONALE-UTENTI-DB-1C (routine): le dieci routine dell anagrafica con i parametri allargati e i parametri delle colonne nuove
-- (parLingua e parEori in Newutenti e Modutenti, parSospesa in Newutentiindirizzi e Modutentiindirizzi, Lingua ed Eori nella routine utente).
-- I parametri nuovi stanno nella stessa posizione delle colonne nuove: subito prima di parId / parRetVal. Newutenti, Newutentiindirizzi e
-- Newutenticontabili restituiscono l id appena inserito (LAST_INSERT_ID) invece del piu alto della tabella. Nessuna istruzione USE, nessun DEFINER.
-- Da eseguire SUBITO DOPO il forward, con i gestionali chiusi. Ripetibile. Esito atteso: UTENTI_INTERNAZIONALI_DB_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: MySQL rifiuta DROP e CREATE (errore 1792), che non possono passare da PREPARE.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle dieci routine sono stati letti da taikun (copia del 23/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SET @ks_pre = IF(@ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1, 1, 0);
-- conferma di rilascio, eseguita prima nella stessa finestra:  SET @KeepStoreConfirmUtentiInternazionaliRilascio = 1;
-- vuol dire: registrazione aggiornata pubblicata su TUTTI i siti, script del passo 3 pronti, TUTTI i gestionali chiusi. Senza, nessuna scrittura.
SET @ks_conf = IF(COALESCE(@KeepStoreConfirmUtentiInternazionaliRilascio, 0) = 1, 1, 0);
SET @ks_pre = IF(@ks_pre = 1 AND @ks_conf = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conf = 1, 'SELECT ''CONFERMA_DI_RILASCIO_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
-- ogni routine e ricreata con il SUO modo SQL (quello che ha oggi su taikun): dentro il corpo vale il modo di creazione

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS ControllaUtente;
DELIMITER $$
CREATE PROCEDURE ControllaUtente(IN pPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN pCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN pUtenteTipoId int, OUT xVal int)
BEGIN
    Declare xTipoUtente varchar(4);
    set xVal=0;

    select concat(Clienti,Fornitori,Operatori,Agenti) INTO xTipoUtente
    from utentitipo
    where id=pUtenteTipoId;

    if xTipoUtente='1000' then
        if ifnull(pPiva,'')<>'' then
            SELECT u.id into xVal
            FROM utenti U
            inner join utentitipo T on u.utentitipoid=t.id
            WHERE (u.piva=pPiva) and t.clienti=1 limit 1;
        end if;
        If ifnull(pCodiceFiscale,'')<>'' then
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.clienti=1 LIMIT 1;
        end if;
    end if;

    IF xTipoUtente='0100' THEN
        IF IFNULL(pPiva,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.piva=pPiva) AND t.fornitori=1 LIMIT 1;
        END IF;
        IF IFNULL(pCodiceFiscale,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.fornitori=1 LIMIT 1;
        END IF;
    END IF;

    IF xTipoUtente='0010' THEN
        IF IFNULL(pPiva,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.piva=pPiva) AND t.operatori=1 LIMIT 1;
        END IF;
        IF IFNULL(pCodiceFiscale,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.operatori=1 LIMIT 1;
        END IF;
    END IF;

    IF xTipoUtente='0001' THEN
        IF IFNULL(pPiva,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.piva=pPiva) AND t.agenti=1 LIMIT 1;
        END IF;
        IF IFNULL(pCodiceFiscale,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.agenti=1 LIMIT 1;
        END IF;
    END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newutenti;
DELIMITER $$
CREATE PROCEDURE Newutenti(IN parAziendeId int, IN parCodice int, IN parUtentiTipoId int, IN parRagioneSociale varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCognomeNome varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzo varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCitta varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvincia varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCap varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTelefono varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulare varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parMsn varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSkype varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFax varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEmail varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parListino int, IN parUrl varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPrivacy int, IN parAbilitato int, IN parCanOrder int, IN parIvaTipo int, IN parMagazziniID int, IN parInfoNote varchar(250) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paridEsenzioneIva int, IN pargenera_html_mail int, IN parNewsLetter int, IN pargenera_html_ebay int, IN parContiId int, IN parAbilitatoIvaReverseCharge int, IN parNazione varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paremail_pec varchar(256) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parcodice_sdi varchar(7) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parprivato int, IN parEsigibilita varchar(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parLingua varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEori varchar(17) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  Insert into utenti set
    AziendeId=parAziendeId,
    Codice=parCodice,
    UtentiTipoId=parUtentiTipoId,
    RagioneSociale=parRagioneSociale,
    CognomeNome=parCognomeNome,
    Piva=parPiva,
    Indirizzo=parIndirizzo,
    Citta=parCitta,
    Provincia=parProvincia,
    Cap=parCap,
    CodiceFiscale=parCodiceFiscale,
    Telefono=parTelefono,
    Cellulare=parCellulare,
    Msn=parMsn,
    Skype=parSkype,
    Fax=parFax,
    Email=parEmail,
    Listino=parListino,
    Url=parUrl,
    Privacy=parPrivacy,
    Abilitato=parAbilitato,
    CanOrder=parCanOrder,
    IvaTipo=parIvaTipo,
    MagazziniID=parMagazziniID,
    InfoNote=parInfoNote,
    idEsenzioneIva=paridEsenzioneIva,
    genera_html_mail=pargenera_html_mail,
    NewsLetter=parNewsLetter,
    genera_html_ebay=pargenera_html_ebay,
    ContiId=parContiId,
    AbilitatoIvaReverseCharge=parAbilitatoIvaReverseCharge,
    Nazione=parNazione,
    email_pec=paremail_pec,
    codice_sdi=parcodice_sdi,
    privato=parprivato,
    Esigibilita=parEsigibilita,
    Lingua=parLingua,
    Eori=parEori;
SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Modutenti;
DELIMITER $$
CREATE PROCEDURE Modutenti(IN parAziendeId int, IN parCodice int, IN parUtentiTipoId int, IN parRagioneSociale varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCognomeNome varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzo varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCitta varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvincia varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCap varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTelefono varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulare varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parMsn varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSkype varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFax varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEmail varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parListino int, IN parUrl varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPrivacy int, IN parAbilitato int, IN parCanOrder int, IN parIvaTipo int, IN parMagazziniID int, IN parInfoNote varchar(250) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paridEsenzioneIva int, IN pargenera_html_mail int, IN parNewsLetter int, IN pargenera_html_ebay int, IN parContiId int, IN parAbilitatoIvaReverseCharge int, IN parNazione varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paremail_pec varchar(256) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parcodice_sdi varchar(7) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parprivato int, IN parEsigibilita varchar(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parLingua varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEori varchar(17) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parId int, OUT parRetVal int)
BEGIN
  Update utenti set
    AziendeId=parAziendeId,
    Codice=parCodice,
    UtentiTipoId=parUtentiTipoId,
    RagioneSociale=parRagioneSociale,
    CognomeNome=parCognomeNome,
    Piva=parPiva,
    Indirizzo=parIndirizzo,
    Citta=parCitta,
    Provincia=parProvincia,
    Cap=parCap,
    CodiceFiscale=parCodiceFiscale,
    Telefono=parTelefono,
    Cellulare=parCellulare,
    Msn=parMsn,
    Skype=parSkype,
    Fax=parFax,
    Email=parEmail,
    Listino=parListino,
    Url=parUrl,
    Privacy=parPrivacy,
    Abilitato=parAbilitato,
    CanOrder=parCanOrder,
    IvaTipo=parIvaTipo,
    MagazziniID=parMagazziniID,
    InfoNote=parInfoNote,
    idEsenzioneIva=paridEsenzioneIva,
    genera_html_mail=pargenera_html_mail,
    NewsLetter=parNewsLetter,
    genera_html_ebay=pargenera_html_ebay,
    ContiId=parContiId,
    AbilitatoIvaReverseCharge=parAbilitatoIvaReverseCharge,
    Nazione=parNazione,
    email_pec=paremail_pec,
    codice_sdi=parcodice_sdi,
    privato=parprivato,
    Esigibilita=parEsigibilita,
    Lingua=parLingua,
    Eori=parEori
Where Id=parID;
set parRetVal=parID;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newutentiindirizzi;
DELIMITER $$
CREATE PROCEDURE Newutentiindirizzi(IN parUtenteId int, IN parRagioneSocialeA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNomeA varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzoA varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCittaA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCapA varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvinciaA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parZona varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNote varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPredefinito int, IN parTelefonoA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFaxA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulareA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNazioneA varchar(2) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSospesa int, OUT parRetVal int)
BEGIN
  IF parPredefinito=1 then
    update utentiindirizzi set predefinito=0 where utenteid=parUtenteId;
  end if;
  Insert into utentiindirizzi set
    UtenteId=parUtenteId,
    RagioneSocialeA=parRagioneSocialeA,
    NomeA=parNomeA,
    IndirizzoA=parIndirizzoA,
    CittaA=parCittaA,
    CapA=parCapA,
    ProvinciaA=parProvinciaA,
    Zona=parZona,
    Note=parNote,
    Predefinito=parPredefinito,
    TelefonoA=parTelefonoA,
    FaxA=parFaxA,
    CellulareA=parCellulareA,
    NazioneA=parNazioneA,
    Sospesa=IFNULL(parSospesa,0);
SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Modutentiindirizzi;
DELIMITER $$
CREATE PROCEDURE Modutentiindirizzi(IN parUtenteId int, IN parRagioneSocialeA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNomeA varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzoA varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCittaA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCapA varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvinciaA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parZona varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNote varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPredefinito int, IN parTelefonoA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFaxA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulareA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNazioneA varchar(2) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSospesa int, IN parId int, OUT parRetVal int)
BEGIN
  DECLARE nRows INT(11);
  IF parPredefinito=1 THEN
    UPDATE utentiindirizzi SET predefinito=0 WHERE utenteid=parUtenteId;
  END IF;

  Update utentiindirizzi set
    UtenteId=parUtenteId,
    RagioneSocialeA=parRagioneSocialeA,
    NomeA=parNomeA,
    IndirizzoA=parIndirizzoA,
    CittaA=parCittaA,
    CapA=parCapA,
    ProvinciaA=parProvinciaA,
    Zona=parZona,
    Note=parNote,
    Predefinito=parPredefinito,
    TelefonoA=parTelefonoA,
    FaxA=parFaxA,
    CellulareA=parCellulareA,
    NazioneA=parNazioneA,
    Sospesa=IFNULL(parSospesa,0)
Where Id=parID;
SET parRetVal=parID;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newutenticontabili;
DELIMITER $$
CREATE PROCEDURE Newutenticontabili(IN parUtenteId int, IN parIban varchar(34) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAbi varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCab varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCC varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCin varchar(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSwift varchar(11) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNumeroControllo int, IN parSiglaInt varchar(2) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAgenzia varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parBanca varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPredefinito int, OUT parRetVal int)
BEGIN
  Insert into utenticontabili set
    UtenteId=parUtenteId,
    Iban=parIban,
    Abi=parAbi,
    Cab=parCab,
    CC=parCC,
    Cin=parCin,
    Swift=parSwift,
    NumeroControllo=parNumeroControllo,
    SiglaInt=parSiglaInt,
    Agenzia=parAgenzia,
    Banca=parBanca,
    Predefinito=parPredefinito;
SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Modutenticontabili;
DELIMITER $$
CREATE PROCEDURE Modutenticontabili(IN parUtenteId int, IN parIban varchar(34) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAbi varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCab varchar(5) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCC varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCin varchar(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSwift varchar(11) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNumeroControllo int, IN parSiglaInt varchar(2) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAgenzia varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parBanca varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPredefinito int, IN parId int, OUT parRetVal int)
BEGIN
  Update utenticontabili set
    UtenteId=parUtenteId,
    Iban=parIban,
    Abi=parAbi,
    Cab=parCab,
    CC=parCC,
    Cin=parCin,
    Swift=parSwift,
    NumeroControllo=parNumeroControllo,
    SiglaInt=parSiglaInt,
    Agenzia=parAgenzia,
    Banca=parBanca,
    Predefinito=parPredefinito
Where Id=parID;
set parRetVal=parID;
END$$
DELIMITER ;

SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';
DROP PROCEDURE IF EXISTS Newdocumenti;
DELIMITER $$
CREATE PROCEDURE Newdocumenti(IN parAziendeId int, IN parTipoDocumentiId int, IN parNDocumento int, IN parBis int, IN parDataDocumento date, IN parUtentiId int, IN parUtente varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAgentiId int, IN parProvvigione double, IN parSubAgentiId int, IN parProvvigione2 double, IN parSedeLegale varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDestinazioneMerci varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parScontoExtra double, IN parFido double, IN parPagamentiTipoId int, IN parListino int, IN parPunti int, IN parNoteInterne text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNoteEsterne text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNProtocollo varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDataProtocollo date, IN parStatiId int, IN parPagato int, IN parIdTransazione varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTracking varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parOrdine_Web int, IN parCoupon_IdCoupon int, IN parCoupon_NumeroOpzione int, IN parCoupon_CodControllo varchar(40) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parArrotondamento double, IN parCodiceBuonoSconto varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parValoreBuonoSconto double, IN parAnno year, IN parUtentiIndirizziId int, IN parStatoPagamentoWeb tinyint, IN parDataStatoPagamentoWeb datetime, IN parUltimoEsitoPagamentoWeb varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
    INSERT INTO `documenti` SET
        `AziendeId` = parAziendeId,
        `TipoDocumentiId` = parTipoDocumentiId,
        `NDocumento` = parNDocumento,
        `Bis` = parBis,
        `DataDocumento` = parDataDocumento,
        `UtentiId` = parUtentiId,
        `Utente` = parUtente,
        `AgentiId` = parAgentiId,
        `Provvigione` = parProvvigione,
        `SubAgentiId` = parSubAgentiId,
        `Provvigione2` = parProvvigione2,
        `SedeLegale` = parSedeLegale,
        `DestinazioneMerci` = parDestinazioneMerci,
        `Piva` = parPiva,
        `CodiceFiscale` = parCodiceFiscale,
        `ScontoExtra` = parScontoExtra,
        `Fido` = parFido,
        `PagamentiTipoId` = parPagamentiTipoId,
        `Listino` = parListino,
        `Punti` = parPunti,
        `NoteInterne` = parNoteInterne,
        `NoteEsterne` = parNoteEsterne,
        `NProtocollo` = parNProtocollo,
        `DataProtocollo` = parDataProtocollo,
        `StatiId` = parStatiId,
        `Pagato` = parPagato,
        `IdTransazione` = parIdTransazione,
        `Tracking` = parTracking,
        `Ordine_Web` = parOrdine_Web,
        `Coupon_IdCoupon` = parCoupon_IdCoupon,
        `Coupon_NumeroOpzione` = parCoupon_NumeroOpzione,
        `Coupon_CodControllo` = parCoupon_CodControllo,
        `Arrotondamento` = parArrotondamento,
        `CodiceBuonoSconto` = parCodiceBuonoSconto,
        `ValoreBuonoSconto` = parValoreBuonoSconto,
        `Anno` = parAnno,
        `UtentiIndirizziId` = parUtentiIndirizziId,
        `StatoPagamentoWeb` = parStatoPagamentoWeb,
        `DataStatoPagamentoWeb` = parDataStatoPagamentoWeb,
        `UltimoEsitoPagamentoWeb` = parUltimoEsitoPagamentoWeb;
    SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';
DROP PROCEDURE IF EXISTS Moddocumenti;
DELIMITER $$
CREATE PROCEDURE Moddocumenti(IN parAziendeId int, IN parTipoDocumentiId int, IN parNDocumento int, IN parBis int, IN parDataDocumento date, IN parUtentiId int, IN parUtente varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAgentiId int, IN parProvvigione double, IN parSubAgentiId int, IN parProvvigione2 double, IN parSedeLegale varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDestinazioneMerci varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parScontoExtra double, IN parFido double, IN parPagamentiTipoId int, IN parListino int, IN parPunti int, IN parNoteInterne text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNoteEsterne text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNProtocollo varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDataProtocollo date, IN parStatiId int, IN parPagato int, IN parIdTransazione varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTracking varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parOrdine_Web int, IN parCoupon_IdCoupon int, IN parCoupon_NumeroOpzione int, IN parCoupon_CodControllo varchar(40) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parArrotondamento double, IN parCodiceBuonoSconto varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parValoreBuonoSconto double, IN parAnno year, IN parUtentiIndirizziId int, IN parStatoPagamentoWeb tinyint, IN parDataStatoPagamentoWeb datetime, IN parUltimoEsitoPagamentoWeb varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parid int, OUT parRetVal int)
BEGIN
    UPDATE `documenti` SET `AziendeId` = parAziendeId, `TipoDocumentiId` = parTipoDocumentiId, `NDocumento` = parNDocumento, `Bis` = parBis, `DataDocumento` = parDataDocumento, `UtentiId` = parUtentiId, `Utente` = parUtente, `AgentiId` = parAgentiId, `Provvigione` = parProvvigione, `SubAgentiId` = parSubAgentiId, `Provvigione2` = parProvvigione2, `SedeLegale` = parSedeLegale, `DestinazioneMerci` = parDestinazioneMerci, `Piva` = parPiva, `CodiceFiscale` = parCodiceFiscale, `ScontoExtra` = parScontoExtra, `Fido` = parFido, `PagamentiTipoId` = parPagamentiTipoId, `Listino` = parListino, `Punti` = parPunti, `NoteInterne` = parNoteInterne, `NoteEsterne` = parNoteEsterne, `NProtocollo` = parNProtocollo, `DataProtocollo` = parDataProtocollo, `StatiId` = parStatiId, `Pagato` = parPagato, `IdTransazione` = parIdTransazione, `Tracking` = parTracking, `Ordine_Web` = parOrdine_Web, `Coupon_IdCoupon` = parCoupon_IdCoupon, `Coupon_NumeroOpzione` = parCoupon_NumeroOpzione, `Coupon_CodControllo` = parCoupon_CodControllo, `Arrotondamento` = parArrotondamento, `CodiceBuonoSconto` = parCodiceBuonoSconto, `ValoreBuonoSconto` = parValoreBuonoSconto, `Anno` = parAnno, `UtentiIndirizziId` = parUtentiIndirizziId, `StatoPagamentoWeb` = parStatoPagamentoWeb, `DataStatoPagamentoWeb` = parDataStatoPagamentoWeb, `UltimoEsitoPagamentoWeb` = parUltimoEsitoPagamentoWeb WHERE `id` = parid;
    SET parRetVal = parid;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS utente;
DELIMITER $$
CREATE PROCEDURE utente(IN idUtente int)
BEGIN
SELECT
    Id
    , AziendeId
    , Codice
    , UtentiTipoId
    , RagioneSociale
    , CognomeNome
    , Piva
    , Indirizzo
    , Citta
    , Provincia
    , Cap
    , CodiceFiscale
    , Telefono
    , Cellulare
    , MSN
    , Skype
    , Fax
    , Email
    , Listino
    , Url
    , Privacy
    , Abilitato
    , CanOrder
    , IvaTipo
    , MagazziniID
    , InfoNote
    , idEsenzioneIva
    , genera_html_mail
    , NewsLetter
    , genera_html_ebay
    ,ContiId
    ,AbilitatoIvaReverseCharge
    ,Nazione
    ,email_pec
    ,codice_sdi
    ,privato
    ,Esigibilita
    ,Lingua
    ,Eori
FROM utenti
WHERE Id=IdUtente;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_conf = 1 AND @ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1 AND @ks_rn = 10, 'UTENTI_INTERNAZIONALI_DB_ROUTINE_OK', 'STOP: routine non complete, rieseguire questo blocco') AS Esito,
       @ks_rn AS RoutineNuove_su_10;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_conf = NULL;
SET @KeepStoreConfirmUtentiInternazionaliRilascio = NULL;
```

## 20261224_UTENTI_INTERNAZIONALI_DB_1C_verify.sql

```sql
-- GESTIONALE-UTENTI-DB-1C (verify, SOLA LETTURA). Esito atteso: UTENTI_INTERNAZIONALI_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle dieci routine sono stati letti da taikun (copia del 23/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 9, 1, 0) AS PrivilegiOk, IF(@ks_base = 2 AND @ks_eng = 5, 1, 0) AS TabelleDiPartenzaOk,
       CONCAT(@ks_ord1, @ks_ord2) AS OrdineDelleColonneOk, CONCAT(@ks_o1, @ks_o2, @ks_o3, @ks_o4, @ks_o5, @ks_o6) AS ColonneAncoraStrette, CONCAT(@ks_n1, @ks_n2, @ks_n3, @ks_n4, @ks_n5, @ks_n6) AS ColonneGiaLarghe,
       CONCAT(@ks_x1, @ks_x2, @ks_x3) AS ColonneNuovePresenti, CONCAT(@ks_a1, @ks_a2, @ks_a3) AS ColonneNuoveGiuste,
       @ks_rp AS RoutinePresenti_su_10, @ks_ro AS RoutineDiPartenza, @ks_rn AS RoutineNuove,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1 AND @ks_rn = 10, 'UTENTI_INTERNAZIONALI_DB_VERIFY_OK', 'STOP: schema non completo') AS Esito;
SELECT (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND p.ORDINAL_POSITION > 0) AS ParametriDelleDieciRoutine,
       (SELECT COUNT(*) FROM sysparametristored WHERE NomeStore IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente')) AS RigheNelRegistroDelGestionale,
       (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.LAST_ALTERED >= (SELECT LastProcedureUpdate FROM sysappversion LIMIT 1)) AS RoutineCheIlGestionaleRileggeAlProssimoAvvio,
       (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND (SELECT COALESCE(GROUP_CONCAT(LOWER(CONVERT(p.PARAMETER_NAME USING utf8mb4)) ORDER BY p.ORDINAL_POSITION SEPARATOR ','), '') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0) = (SELECT COALESCE(GROUP_CONCAT(LOWER(CONVERT(s.NomeParametro USING utf8mb4)) ORDER BY s.id SEPARATOR ','), '') FROM sysparametristored s WHERE LOWER(CONVERT(s.NomeStore USING utf8mb4)) = LOWER(CONVERT(r.ROUTINE_NAME USING utf8mb4)))) AS RoutineColRegistroAllineato_su_10;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_conf = NULL;
```

## 20261224_UTENTI_INTERNAZIONALI_DB_1C_rollback.sql

```sql
-- GESTIONALE-UTENTI-DB-1C (rollback): rimette le dieci routine di prima, restringe le sei colonne, toglie le tre colonne nuove.
-- Serve la conferma, eseguita prima nella stessa sessione:  SET @KeepStoreConfirmUtentiInternazionaliRollback = 1;
-- Si rifiuta (STOP, nessuna scrittura) se un valore non sta piu nelle misure di prima o se le colonne nuove contengono dati.
-- Con i gestionali chiusi. Esito atteso: UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- o manca la conferma, mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle dieci routine sono stati letti da taikun (copia del 23/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-24 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SET @ks_lunghi = (SELECT COUNT(*) FROM utenti WHERE CHAR_LENGTH(Piva) > 12) + (SELECT COUNT(*) FROM documenti WHERE CHAR_LENGTH(Piva) > 11) + (SELECT COUNT(*) FROM utenticontabili WHERE CHAR_LENGTH(Iban) > 27)
               + (SELECT COUNT(*) FROM utentiindirizzi WHERE CHAR_LENGTH(CapA) > 7) + (SELECT COUNT(*) FROM documentidestinazioni WHERE CHAR_LENGTH(CapA) > 7)
               + (SELECT COUNT(*) FROM utentiindirizzi WHERE CHAR_LENGTH(Zona) > 50);
SET @ks_d1 = 0;
SET @ks_d2 = 0;
SET @ks_d3 = 0;
SET @ks_s = IF(@ks_x1 = 1, 'SELECT COUNT(*) INTO @ks_d1 FROM utenti WHERE COALESCE(Lingua, '''') <> ''''', 'SELECT 0 INTO @ks_d1');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_x2 = 1, 'SELECT COUNT(*) INTO @ks_d2 FROM utenti WHERE COALESCE(Eori, '''') <> ''''', 'SELECT 0 INTO @ks_d2');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_x3 = 1, 'SELECT COUNT(*) INTO @ks_d3 FROM utentiindirizzi WHERE Sospesa <> 0', 'SELECT 0 INTO @ks_d3');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_lunghi AS ValoriCheNonStannoNelleMisureDiPrima, @ks_d1 AS ClientiConLingua, @ks_d2 AS ClientiConEori, @ks_d3 AS SediSospese;
SET @ks_pre = IF(@ks_pre = 1 AND @ks_lunghi = 0 AND @ks_d1 = 0 AND @ks_d2 = 0 AND @ks_d3 = 0, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_sql_mode_prima = @@session.sql_mode;

-- routine di prima, ognuna con il suo modo SQL

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS utente;
DELIMITER $$
CREATE PROCEDURE utente(IN idUtente int)
BEGIN
SELECT
    Id
    , AziendeId
    , Codice
    , UtentiTipoId
    , RagioneSociale
    , CognomeNome
    , Piva
    , Indirizzo
    , Citta
    , Provincia
    , Cap
    , CodiceFiscale
    , Telefono
    , Cellulare
    , MSN
    , Skype
    , Fax
    , Email
    , Listino
    , Url
    , Privacy
    , Abilitato
    , CanOrder
    , IvaTipo
    , MagazziniID
    , InfoNote
    , idEsenzioneIva
    , genera_html_mail
    , NewsLetter
    , genera_html_ebay
    ,ContiId
    ,AbilitatoIvaReverseCharge
    ,Nazione
    ,email_pec
    ,codice_sdi
    ,privato
    ,Esigibilita
FROM utenti
WHERE Id=IdUtente;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS ControllaUtente;
DELIMITER $$
CREATE PROCEDURE ControllaUtente(IN pPiva varchar(11), IN pCodiceFiscale varchar(16), IN pUtenteTipoId int, OUT xVal int)
BEGIN
    Declare xTipoUtente varchar(4);
    set xVal=0;

    select concat(Clienti,Fornitori,Operatori,Agenti) INTO xTipoUtente
    from utentitipo
    where id=pUtenteTipoId;

    if xTipoUtente='1000' then
        if ifnull(pPiva,'')<>'' then
            SELECT u.id into xVal
            FROM utenti U
            inner join utentitipo T on u.utentitipoid=t.id
            WHERE (u.piva=pPiva) and t.clienti=1 limit 1;
        end if;
        If ifnull(pCodiceFiscale,'')<>'' then
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.clienti=1 LIMIT 1;
        end if;
    end if;

    IF xTipoUtente='0100' THEN
        IF IFNULL(pPiva,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.piva=pPiva) AND t.fornitori=1 LIMIT 1;
        END IF;
        IF IFNULL(pCodiceFiscale,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.fornitori=1 LIMIT 1;
        END IF;
    END IF;

    IF xTipoUtente='0010' THEN
        IF IFNULL(pPiva,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.piva=pPiva) AND t.operatori=1 LIMIT 1;
        END IF;
        IF IFNULL(pCodiceFiscale,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.operatori=1 LIMIT 1;
        END IF;
    END IF;

    IF xTipoUtente='0001' THEN
        IF IFNULL(pPiva,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.piva=pPiva) AND t.agenti=1 LIMIT 1;
        END IF;
        IF IFNULL(pCodiceFiscale,'')<>'' THEN
            SELECT u.id INTO xVal
            FROM utenti U
            INNER JOIN utentitipo T ON u.utentitipoid=t.id
            WHERE (u.codicefiscale=pCodicefiscale) AND t.agenti=1 LIMIT 1;
        END IF;
    END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newutenti;
DELIMITER $$
CREATE PROCEDURE Newutenti(IN parAziendeId int, IN parCodice int, IN parUtentiTipoId int, IN parRagioneSociale varchar(200), IN parCognomeNome varchar(150), IN parPiva varchar(12), IN parIndirizzo varchar(200), IN parCitta varchar(150), IN parProvincia varchar(20), IN parCap varchar(10), IN parCodiceFiscale varchar(20), IN parTelefono varchar(50), IN parCellulare varchar(50), IN parMsn varchar(50), IN parSkype varchar(50), IN parFax varchar(50), IN parEmail varchar(50), IN parListino int, IN parUrl varchar(100), IN parPrivacy int, IN parAbilitato int, IN parCanOrder int, IN parIvaTipo int, IN parMagazziniID int, IN parInfoNote varchar(250), IN paridEsenzioneIva int, IN pargenera_html_mail int, IN parNewsLetter int, IN pargenera_html_ebay int, IN parContiId int, IN parAbilitatoIvaReverseCharge int, IN parNazione varchar(20), IN paremail_pec varchar(256), IN parcodice_sdi varchar(7), IN parprivato int, IN parEsigibilita varchar(1), OUT parRetVal int)
BEGIN
  Insert into utenti set
    AziendeId=parAziendeId,
    Codice=parCodice,
    UtentiTipoId=parUtentiTipoId,
    RagioneSociale=parRagioneSociale,
    CognomeNome=parCognomeNome,
    Piva=parPiva,
    Indirizzo=parIndirizzo,
    Citta=parCitta,
    Provincia=parProvincia,
    Cap=parCap,
    CodiceFiscale=parCodiceFiscale,
    Telefono=parTelefono,
    Cellulare=parCellulare,
    Msn=parMsn,
    Skype=parSkype,
    Fax=parFax,
    Email=parEmail,
    Listino=parListino,
    Url=parUrl,
    Privacy=parPrivacy,
    Abilitato=parAbilitato,
    CanOrder=parCanOrder,
    IvaTipo=parIvaTipo,
    MagazziniID=parMagazziniID,
    InfoNote=parInfoNote,
    idEsenzioneIva=paridEsenzioneIva,
    genera_html_mail=pargenera_html_mail,
    NewsLetter=parNewsLetter,
    genera_html_ebay=pargenera_html_ebay,
    ContiId=parContiId,
    AbilitatoIvaReverseCharge=parAbilitatoIvaReverseCharge,
    Nazione=parNazione,
    email_pec=paremail_pec,
    codice_sdi=parcodice_sdi,
    privato=parprivato,
    Esigibilita=parEsigibilita;
Select max(id) into parRetVal from utenti;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Modutenti;
DELIMITER $$
CREATE PROCEDURE Modutenti(IN parAziendeId int, IN parCodice int, IN parUtentiTipoId int, IN parRagioneSociale varchar(200), IN parCognomeNome varchar(150), IN parPiva varchar(12), IN parIndirizzo varchar(200), IN parCitta varchar(150), IN parProvincia varchar(20), IN parCap varchar(10), IN parCodiceFiscale varchar(20), IN parTelefono varchar(50), IN parCellulare varchar(50), IN parMsn varchar(50), IN parSkype varchar(50), IN parFax varchar(50), IN parEmail varchar(50), IN parListino int, IN parUrl varchar(100), IN parPrivacy int, IN parAbilitato int, IN parCanOrder int, IN parIvaTipo int, IN parMagazziniID int, IN parInfoNote varchar(250), IN paridEsenzioneIva int, IN pargenera_html_mail int, IN parNewsLetter int, IN pargenera_html_ebay int, IN parContiId int, IN parAbilitatoIvaReverseCharge int, IN parNazione varchar(20), IN paremail_pec varchar(256), IN parcodice_sdi varchar(7), IN parprivato int, IN parEsigibilita varchar(1), IN parId int, OUT parRetVal int)
BEGIN
  Update utenti set
    AziendeId=parAziendeId,
    Codice=parCodice,
    UtentiTipoId=parUtentiTipoId,
    RagioneSociale=parRagioneSociale,
    CognomeNome=parCognomeNome,
    Piva=parPiva,
    Indirizzo=parIndirizzo,
    Citta=parCitta,
    Provincia=parProvincia,
    Cap=parCap,
    CodiceFiscale=parCodiceFiscale,
    Telefono=parTelefono,
    Cellulare=parCellulare,
    Msn=parMsn,
    Skype=parSkype,
    Fax=parFax,
    Email=parEmail,
    Listino=parListino,
    Url=parUrl,
    Privacy=parPrivacy,
    Abilitato=parAbilitato,
    CanOrder=parCanOrder,
    IvaTipo=parIvaTipo,
    MagazziniID=parMagazziniID,
    InfoNote=parInfoNote,
    idEsenzioneIva=paridEsenzioneIva,
    genera_html_mail=pargenera_html_mail,
    NewsLetter=parNewsLetter,
    genera_html_ebay=pargenera_html_ebay,
    ContiId=parContiId,
    AbilitatoIvaReverseCharge=parAbilitatoIvaReverseCharge,
    Nazione=parNazione,
    email_pec=paremail_pec,
    codice_sdi=parcodice_sdi,
    privato=parprivato,
    Esigibilita=parEsigibilita
Where Id=parID;
set parRetVal=parID;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newutentiindirizzi;
DELIMITER $$
CREATE PROCEDURE Newutentiindirizzi(IN parUtenteId int, IN parRagioneSocialeA varchar(100), IN parNomeA varchar(50), IN parIndirizzoA varchar(255), IN parCittaA varchar(100), IN parCapA varchar(7), IN parProvinciaA varchar(20), IN parZona varchar(50), IN parNote varchar(255), IN parPredefinito int, IN parTelefonoA varchar(20), IN parFaxA varchar(20), IN parCellulareA varchar(20), IN parNazioneA varchar(2), OUT parRetVal int)
BEGIN
  IF parPredefinito=1 then
    update utentiindirizzi set predefinito=0 where utenteid=parUtenteId;
  end if;
  Insert into utentiindirizzi set
    UtenteId=parUtenteId,
    RagioneSocialeA=parRagioneSocialeA,
    NomeA=parNomeA,
    IndirizzoA=parIndirizzoA,
    CittaA=parCittaA,
    CapA=parCapA,
    ProvinciaA=parProvinciaA,
    Zona=parZona,
    Note=parNote,
    Predefinito=parPredefinito,
    TelefonoA=parTelefonoA,
    FaxA=parFaxA,
    CellulareA=parCellulareA,
    NazioneA=parNazioneA;
Select max(id) into parRetVal from utentiindirizzi;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Modutentiindirizzi;
DELIMITER $$
CREATE PROCEDURE Modutentiindirizzi(IN parUtenteId int, IN parRagioneSocialeA varchar(100), IN parNomeA varchar(50), IN parIndirizzoA varchar(255), IN parCittaA varchar(100), IN parCapA varchar(7), IN parProvinciaA varchar(20), IN parZona varchar(50), IN parNote varchar(255), IN parPredefinito int, IN parTelefonoA varchar(20), IN parFaxA varchar(20), IN parCellulareA varchar(20), IN parNazioneA varchar(2), IN parId int, OUT parRetVal int)
BEGIN
  DECLARE nRows INT(11);
  IF parPredefinito=1 THEN
    UPDATE utentiindirizzi SET predefinito=0 WHERE utenteid=parUtenteId;
  END IF;

  Update utentiindirizzi set
    UtenteId=parUtenteId,
    RagioneSocialeA=parRagioneSocialeA,
    NomeA=parNomeA,
    IndirizzoA=parIndirizzoA,
    CittaA=parCittaA,
    CapA=parCapA,
    ProvinciaA=parProvinciaA,
    Zona=parZona,
    Note=parNote,
    Predefinito=parPredefinito,
    TelefonoA=parTelefonoA,
    FaxA=parFaxA,
    CellulareA=parCellulareA,
    NazioneA=parNazioneA
Where Id=parID;
SET parRetVal=parID;
/*
IF parPredefinito=0 THEN

    select count(*) from utentiindirizzi where predefinito=1 and utenteid=parUtenteId into nRows;
    if nRows=0 then
        UPDATE utentiindirizzi SET Predefinito=1 WHERE id IN (SELECT MAX(id) FROM utentiindirizzi WHERE utenteid=parUtenteId) ;
    end if;
end if;
*/
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Newutenticontabili;
DELIMITER $$
CREATE PROCEDURE Newutenticontabili(IN parUtenteId int, IN parIban varchar(27), IN parAbi varchar(5), IN parCab varchar(5), IN parCC varchar(12), IN parCin varchar(1), IN parSwift varchar(11), IN parNumeroControllo int, IN parSiglaInt varchar(2), IN parAgenzia varchar(100), IN parBanca varchar(100), IN parPredefinito int, OUT parRetVal int)
BEGIN
  Insert into utenticontabili set
    UtenteId=parUtenteId,
    Iban=parIban,
    Abi=parAbi,
    Cab=parCab,
    CC=parCC,
    Cin=parCin,
    Swift=parSwift,
    NumeroControllo=parNumeroControllo,
    SiglaInt=parSiglaInt,
    Agenzia=parAgenzia,
    Banca=parBanca,
    Predefinito=parPredefinito;
Select max(id) into parRetVal from utenticontabili;
END$$
DELIMITER ;

SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS Modutenticontabili;
DELIMITER $$
CREATE PROCEDURE Modutenticontabili(IN parUtenteId int, IN parIban varchar(27), IN parAbi varchar(5), IN parCab varchar(5), IN parCC varchar(12), IN parCin varchar(1), IN parSwift varchar(11), IN parNumeroControllo int, IN parSiglaInt varchar(2), IN parAgenzia varchar(100), IN parBanca varchar(100), IN parPredefinito int, IN parId int, OUT parRetVal int)
BEGIN
  Update utenticontabili set
    UtenteId=parUtenteId,
    Iban=parIban,
    Abi=parAbi,
    Cab=parCab,
    CC=parCC,
    Cin=parCin,
    Swift=parSwift,
    NumeroControllo=parNumeroControllo,
    SiglaInt=parSiglaInt,
    Agenzia=parAgenzia,
    Banca=parBanca,
    Predefinito=parPredefinito
Where Id=parID;
set parRetVal=parID;
END$$
DELIMITER ;

SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';
DROP PROCEDURE IF EXISTS Newdocumenti;
DELIMITER $$
CREATE PROCEDURE Newdocumenti(IN parAziendeId int, IN parTipoDocumentiId int, IN parNDocumento int, IN parBis int, IN parDataDocumento date, IN parUtentiId int, IN parUtente varchar(255), IN parAgentiId int, IN parProvvigione double, IN parSubAgentiId int, IN parProvvigione2 double, IN parSedeLegale varchar(255), IN parDestinazioneMerci varchar(255), IN parPiva varchar(11), IN parCodiceFiscale varchar(20), IN parScontoExtra double, IN parFido double, IN parPagamentiTipoId int, IN parListino int, IN parPunti int, IN parNoteInterne text, IN parNoteEsterne text, IN parNProtocollo varchar(20), IN parDataProtocollo date, IN parStatiId int, IN parPagato int, IN parIdTransazione varchar(150), IN parTracking varchar(300), IN parOrdine_Web int, IN parCoupon_IdCoupon int, IN parCoupon_NumeroOpzione int, IN parCoupon_CodControllo varchar(40), IN parArrotondamento double, IN parCodiceBuonoSconto varchar(20), IN parValoreBuonoSconto double, IN parAnno year, IN parUtentiIndirizziId int, IN parStatoPagamentoWeb tinyint, IN parDataStatoPagamentoWeb datetime, IN parUltimoEsitoPagamentoWeb varchar(255), OUT parRetVal int)
BEGIN
    INSERT INTO `documenti` SET
        `AziendeId` = parAziendeId,
        `TipoDocumentiId` = parTipoDocumentiId,
        `NDocumento` = parNDocumento,
        `Bis` = parBis,
        `DataDocumento` = parDataDocumento,
        `UtentiId` = parUtentiId,
        `Utente` = parUtente,
        `AgentiId` = parAgentiId,
        `Provvigione` = parProvvigione,
        `SubAgentiId` = parSubAgentiId,
        `Provvigione2` = parProvvigione2,
        `SedeLegale` = parSedeLegale,
        `DestinazioneMerci` = parDestinazioneMerci,
        `Piva` = parPiva,
        `CodiceFiscale` = parCodiceFiscale,
        `ScontoExtra` = parScontoExtra,
        `Fido` = parFido,
        `PagamentiTipoId` = parPagamentiTipoId,
        `Listino` = parListino,
        `Punti` = parPunti,
        `NoteInterne` = parNoteInterne,
        `NoteEsterne` = parNoteEsterne,
        `NProtocollo` = parNProtocollo,
        `DataProtocollo` = parDataProtocollo,
        `StatiId` = parStatiId,
        `Pagato` = parPagato,
        `IdTransazione` = parIdTransazione,
        `Tracking` = parTracking,
        `Ordine_Web` = parOrdine_Web,
        `Coupon_IdCoupon` = parCoupon_IdCoupon,
        `Coupon_NumeroOpzione` = parCoupon_NumeroOpzione,
        `Coupon_CodControllo` = parCoupon_CodControllo,
        `Arrotondamento` = parArrotondamento,
        `CodiceBuonoSconto` = parCodiceBuonoSconto,
        `ValoreBuonoSconto` = parValoreBuonoSconto,
        `Anno` = parAnno,
        `UtentiIndirizziId` = parUtentiIndirizziId,
        `StatoPagamentoWeb` = parStatoPagamentoWeb,
        `DataStatoPagamentoWeb` = parDataStatoPagamentoWeb,
        `UltimoEsitoPagamentoWeb` = parUltimoEsitoPagamentoWeb;
    SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';
DROP PROCEDURE IF EXISTS Moddocumenti;
DELIMITER $$
CREATE PROCEDURE Moddocumenti(IN parAziendeId int, IN parTipoDocumentiId int, IN parNDocumento int, IN parBis int, IN parDataDocumento date, IN parUtentiId int, IN parUtente varchar(255), IN parAgentiId int, IN parProvvigione double, IN parSubAgentiId int, IN parProvvigione2 double, IN parSedeLegale varchar(255), IN parDestinazioneMerci varchar(255), IN parPiva varchar(11), IN parCodiceFiscale varchar(20), IN parScontoExtra double, IN parFido double, IN parPagamentiTipoId int, IN parListino int, IN parPunti int, IN parNoteInterne text, IN parNoteEsterne text, IN parNProtocollo varchar(20), IN parDataProtocollo date, IN parStatiId int, IN parPagato int, IN parIdTransazione varchar(150), IN parTracking varchar(300), IN parOrdine_Web int, IN parCoupon_IdCoupon int, IN parCoupon_NumeroOpzione int, IN parCoupon_CodControllo varchar(40), IN parArrotondamento double, IN parCodiceBuonoSconto varchar(20), IN parValoreBuonoSconto double, IN parAnno year, IN parUtentiIndirizziId int, IN parStatoPagamentoWeb tinyint, IN parDataStatoPagamentoWeb datetime, IN parUltimoEsitoPagamentoWeb varchar(255), IN parid int, OUT parRetVal int)
BEGIN
    UPDATE `documenti` SET `AziendeId` = parAziendeId, `TipoDocumentiId` = parTipoDocumentiId, `NDocumento` = parNDocumento, `Bis` = parBis, `DataDocumento` = parDataDocumento, `UtentiId` = parUtentiId, `Utente` = parUtente, `AgentiId` = parAgentiId, `Provvigione` = parProvvigione, `SubAgentiId` = parSubAgentiId, `Provvigione2` = parProvvigione2, `SedeLegale` = parSedeLegale, `DestinazioneMerci` = parDestinazioneMerci, `Piva` = parPiva, `CodiceFiscale` = parCodiceFiscale, `ScontoExtra` = parScontoExtra, `Fido` = parFido, `PagamentiTipoId` = parPagamentiTipoId, `Listino` = parListino, `Punti` = parPunti, `NoteInterne` = parNoteInterne, `NoteEsterne` = parNoteEsterne, `NProtocollo` = parNProtocollo, `DataProtocollo` = parDataProtocollo, `StatiId` = parStatiId, `Pagato` = parPagato, `IdTransazione` = parIdTransazione, `Tracking` = parTracking, `Ordine_Web` = parOrdine_Web, `Coupon_IdCoupon` = parCoupon_IdCoupon, `Coupon_NumeroOpzione` = parCoupon_NumeroOpzione, `Coupon_CodControllo` = parCoupon_CodControllo, `Arrotondamento` = parArrotondamento, `CodiceBuonoSconto` = parCodiceBuonoSconto, `ValoreBuonoSconto` = parValoreBuonoSconto, `Anno` = parAnno, `UtentiIndirizziId` = parUtentiIndirizziId, `StatoPagamentoWeb` = parStatoPagamentoWeb, `DataStatoPagamentoWeb` = parDataStatoPagamentoWeb, `UltimoEsitoPagamentoWeb` = parUltimoEsitoPagamentoWeb WHERE `id` = parid;
    SET parRetVal = parid;
END$$
DELIMITER ;

-- le colonne tornano alle misure di prima SOLO se tutte e dieci le routine di prima sono tornate (altrimenti: rieseguire il blocco)
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb'));
SET @ks_pre = IF(@ks_pre = 1 AND @ks_ro = 10, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonne alle misure di prima (modo rigoroso: un valore troppo lungo da errore, non viene tagliato)
SET SESSION sql_mode = 'STRICT_TRANS_TABLES';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_n1 = 1, 'ALTER TABLE utenti MODIFY COLUMN Piva varchar(12) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''utenti.Piva: gia a 12'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_n2 = 1, 'ALTER TABLE documenti MODIFY COLUMN Piva varchar(11) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''documenti.Piva: gia a 11'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_n3 = 1, 'ALTER TABLE utenticontabili MODIFY COLUMN Iban varchar(27) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''utenticontabili.Iban: gia a 27'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_n4 = 1, 'ALTER TABLE utentiindirizzi MODIFY COLUMN CapA varchar(7) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''utentiindirizzi.CapA: gia a 7'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_n5 = 1, 'ALTER TABLE documentidestinazioni MODIFY COLUMN CapA varchar(7) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'SELECT ''documentidestinazioni.CapA: gia a 7'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_n6 = 1, 'ALTER TABLE utentiindirizzi MODIFY COLUMN Zona varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT ''''', 'SELECT ''utentiindirizzi.Zona: gia a 50'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonne nuove
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_a3 = 1, 'ALTER TABLE utentiindirizzi DROP COLUMN Sospesa', 'SELECT ''utentiindirizzi.Sospesa: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_a2 = 1, 'ALTER TABLE utenti DROP COLUMN Eori', 'SELECT ''utenti.Eori: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_a1 = 1, 'ALTER TABLE utenti DROP COLUMN Lingua', 'SELECT ''utenti.Lingua: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE ROUTINE', 'ALTER ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int' AND ORDINAL_POSITION = 1);
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ord1 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utenti') IN ('3840596d78ece59408c6eba52bf7868e1462e61b28613baa78a020c238d62b38', '0240847b21d482fc98704075f36a536447f3c7ac14464a387cc69a4b79203265', '00d847adf49e72910a2c370577e561d417f4b2f0d3b4493a6fd12b4c606d5344'), 1, 0);
SET @ks_ord2 = IF((SELECT SHA2(GROUP_CONCAT(LOWER(c.COLUMN_NAME) ORDER BY c.ORDINAL_POSITION SEPARATOR ','), 256) FROM information_schema.COLUMNS c WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'utentiindirizzi') IN ('bf22b113223905c405474b5697733cb72cdded75321859530e81d57e66dbaf1e', '80bcb1d49bf74d8ecd2ac3f3abb92f6de8a996ec9abc2145c7694820d9e87a89'), 1, 0);
SET @ks_o1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(11)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME = 'Piva' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(27)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenticontabili' AND COLUMN_NAME = 'Iban' AND COLUMN_TYPE = 'varchar(34)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documentidestinazioni' AND COLUMN_NAME = 'CapA' AND COLUMN_TYPE = 'varchar(10)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_o6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_n6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Zona' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT = '' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_x1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua');
SET @ks_a1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori');
SET @ks_a2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci' AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_x3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa');
SET @ks_a3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0' AND COLLATION_NAME IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '' AND COLUMN_KEY = '');
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|e8a9ae45248a729f2048caac9f1aaab66c6cf59e257c0b3db45a15b4f228c18c', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|bd971d826f27812b800da7219002d007107e830cee30ecaeee96af42d96daf35', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|bc0a2187f480d3f61d6f8597b4f74c14f2c52166e5020a407908c2f4b777188a|nascosto', 'Newutenti|02d116193eee33a0bf5b776b2d52df00efb4683960a3c87470147480703194b7|nascosto', 'Modutenti|b429677e189e3890f1cd89502af552a324700a7c9654137e27e5a18110c71fc3|nascosto', 'Newutentiindirizzi|f864128cb68c547514f31075c451a29c8c504903dee8a8e56623521fb3bb7e6a|nascosto', 'Modutentiindirizzi|afc0aa77993622f3b593abcdf4d8388b62e103587e83d18fef2ca5c58387901c|nascosto', 'Newutenticontabili|9277f4b42c573272bbe4b780b2bacf53f3c881576956febcf9c175e9f9c20321|nascosto', 'Modutenticontabili|b5bca225bb0eeb5e1cd3df7aeef27da34e6fd13db974babf43c85b8bc9bbe86a|nascosto', 'Newdocumenti|f84752a921b54d2d6c818cf3c6d9c2eb4212756ded48b1757b588836e7948d0e|nascosto', 'Moddocumenti|adb2450374ee9c7c61b34a80da9e27a41923a49285597fda80c6110c5be879fe|nascosto', 'utente|eab26704d0200b47ed9742e00393caf4267777d643e96ba1322feb69981172f5|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti', 'utente') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|3b6327b9aad2c2e1878c08a43bc74c8245ccdbb692b146cebb6ba06fec009237|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|21bc442666b57666ad8072c695f7f7885b30eec32950039b9a75cbf6e3b91680|49120a6ffe58ed9e77ca55f20c52f801e76ba6f0ec410080db3b0848591e7b60', 'Modutenti|ffd52c0f36709204936df637d3986e351b1eb2c5613d54c7ce947c51025d1df7|e7c5d78507554151c8b011b24647859271aa2080ddd00837f3d2237e77d178d1', 'Newutentiindirizzi|fec174255cc88394e0ddd1658c9eb2cae030e4e83442a5e2d866c27277f4d0da|82b12c0dac757de414145662b954f54d2f6bc9573e2522952ff448a3a22206a4', 'Modutentiindirizzi|1c27338345a47486c46e9834ed077ea0d1e6461fefaaf7aa0eeed1cb77abc407|9ca5dc9138c0064bcd79893003f0a0ce1b437f085b7ffbe3a08c2ac78b30c131', 'Newutenticontabili|794fb41e296e9bfda8a5d95fd8f6c518fdfe42eb16530bea752feca9cf69abbb|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|2de929f53371a2c45321c32572066e6c36328d0033f903972d6b51aa0978c4a1|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|165f7a119133654232bf36ddcba7aae81bc5233e229ab56475b574886844eb5b|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|e356adb0752365c283c220369f30a45814d979c2d1b8b15e8508789d31333492|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7', 'utente|a559e7d594717a45feff99786486f2256146cc0b9ca4b903b5fbea68024ee8ed|0fe6bdc65dfa64d7d495ba646bf564e72f1c1d10ddb71b75567de2b0d1151d6e'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ord1 = 1 AND @ks_ord2 = 1 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND @ks_o6 + @ks_n6 = 1 AND @ks_x1 = @ks_a1 AND @ks_x2 = @ks_a2 AND @ks_x3 = @ks_a3 AND (@ks_rp = 10 OR (@ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_n6 = 1 AND @ks_a1 = 1 AND @ks_a2 = 1 AND @ks_a3 = 1)) AND @ks_ro + @ks_rn = @ks_rp, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1 AND @ks_pre = 1 AND @ks_o1 = 1 AND @ks_o2 = 1 AND @ks_o3 = 1 AND @ks_o4 = 1 AND @ks_o5 = 1 AND @ks_o6 = 1 AND @ks_x1 = 0 AND @ks_x2 = 0 AND @ks_x3 = 0 AND @ks_ro = 10, 'UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK', 'STOP: ritorno non completo, rieseguire questo blocco') AS Esito,
       CONCAT(@ks_o1, @ks_o2, @ks_o3, @ks_o4, @ks_o5, @ks_o6) AS ColonneAlleMisureDiPrima, CONCAT(@ks_x1, @ks_x2, @ks_x3) AS ColonneNuoveRimaste, @ks_ro AS RoutineDiPrima_su_10;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_conf = NULL;
SET @KeepStoreConfirmUtentiInternazionaliRollback = NULL;
```
