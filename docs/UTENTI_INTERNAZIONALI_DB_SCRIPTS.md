# Script `GESTIONALE-UTENTI-DB-1A`: database dell'anagrafica internazionale di clienti e fornitori

Richiesta del PO del 23/12/2026 (bozza «Clienti e Fornitori» approvata): l'anagrafica deve accettare clienti e fornitori di ogni Paese, anche fuori dall'Unione Europea, restando compatibile con quelli italiani. Questo documento contiene gli script del database, che sono il **primo dei cinque passi** (poi la maschera nuova, poi documenti, stampe e ordine del sito con gli indirizzi esteri, poi sconto extra, poi sub agente).

**NON ESEGUIRE ANCORA SU `taikun`.** Questi script si eseguono **insieme a quelli del passo 3** (documenti e ordine del sito), che non sono ancora pronti: con questi soli, una sede con il CAP più lungo di 6 caratteri verrebbe accettata ma poi tagliata a 6 nell'ordine del sito, perché la routine dell'ordine (`Carrello_Documento`) usa ancora una misura corta. Stato per ambiente nel [registro](KEEPSTORE_TASK_REGISTER.md).

**Che cosa fa.**

| Oggetto | Tipo | A che cosa serve |
| --- | --- | --- |
| `utentidettagli` | tabella nuova, una riga per cliente o fornitore | referente, lingua, seconda riga dell'indirizzo, quartiere, codice EORI |
| `utentiindirizzidettagli` | tabella nuova, una riga per sede | seconda riga dell'indirizzo, quartiere, sede sospesa |
| `utenti.Piva`, `documenti.Piva` | colonne allargate a 20 | partita IVA o codice fiscale estero (oggi 12 e 11) |
| `utentiindirizzi.CapA`, `documentidestinazioni.CapA` | colonne allargate a 10 | CAP estero delle sedi (oggi 7) |
| `utenticontabili.Iban` | colonna allargata a 34 | IBAN estero (oggi 27, la misura italiana) |
| nove routine di salvataggio | stessi nomi e stessi parametri, misure allargate | `ControllaUtente`, `Newutenti`, `Modutenti`, `Newutentiindirizzi`, `Modutentiindirizzi`, `Newutenticontabili`, `Modutenticontabili`, `Newdocumenti`, `Moddocumenti` |
| `UtentiDettagli_au`, `UtentiIndirizziDettagli_au` | trigger | se l'indirizzo cambia davvero, seconda riga e quartiere si svuotano |

**Tabella nuova `utentidettagli`** (InnoDB, `utf8mb4`, collation `utf8mb4_0900_ai_ci`).

| Nome | Tipo | Lunghezza | Predefinito | NULL | Significato |
| --- | --- | --- | --- | --- | --- |
| `UtentiId` | int | - | nessuno | no | chiave primaria; è l'`Id` di `utenti` (chiave esterna `FK_utentidettagli_utenti`, cancellazione a cascata) |
| `Referente` | varchar | 100 | NULL | sì | persona di riferimento presso il cliente o il fornitore |
| `Lingua` | varchar | 5 | NULL | sì | lingua dei documenti e delle e-mail, per esempio `it`, `en`, `de` |
| `IndirizzoRiga2` | varchar | 200 | NULL | sì | seconda riga dell'indirizzo (interno, scala, edificio) |
| `Quartiere` | varchar | 100 | NULL | sì | quartiere, distretto o frazione, dove il Paese lo usa |
| `Eori` | varchar | 17 | NULL | sì | codice EORI per le dogane |

**Tabella nuova `utentiindirizzidettagli`** (InnoDB, `utf8mb4`, collation `utf8mb4_0900_ai_ci`).

| Nome | Tipo | Lunghezza | Predefinito | NULL | Significato |
| --- | --- | --- | --- | --- | --- |
| `UtentiIndirizziId` | int | - | nessuno | no | chiave primaria; è l'`id` di `utentiindirizzi` (chiave esterna `FK_utentiindirizzidettagli_utentiindirizzi`, cancellazione a cascata) |
| `IndirizzoRiga2A` | varchar | 200 | NULL | sì | seconda riga dell'indirizzo della sede |
| `QuartiereA` | varchar | 100 | NULL | sì | quartiere, distretto o frazione della sede |
| `Sospesa` | tinyint | 1 | 0 | no | 1 = sede sospesa (non proposta nei documenti nuovi), 0 = attiva |

**Colonne allargate** (stesso set di caratteri `utf8mb4_0900_ai_ci`, NULL ammesso, predefinito NULL: cambia solo la lunghezza).

| Tabella | Colonna | Prima | Dopo |
| --- | --- | --- | --- |
| `utenti` | `Piva` | 12 | 20 |
| `documenti` | `Piva` | 11 | 20 |
| `utenticontabili` | `Iban` | 27 | 34 |
| `utentiindirizzi` | `CapA` | 7 | 10 |
| `documentidestinazioni` | `CapA` | 7 | 10 |

**Routine.** Nomi, numero e ordine dei parametri non cambiano: il gestionale e il sito di oggi continuano a chiamarle come prima. Cambiano tre cose: (1) dieci parametri sono più larghi (partita IVA 20 in `ControllaUtente`, `Newutenti`, `Modutenti`, `Newdocumenti`, `Moddocumenti`; codice fiscale 20 in `ControllaUtente`, che era 16 mentre la colonna è già 20; CAP della sede 10; IBAN 34); (2) ogni parametro di testo è dichiarato `utf8mb4` con collation `utf8mb4_0900_ai_ci`, la stessa delle colonne, così il confronto di `ControllaUtente` non dipende dall'impostazione predefinita del database (su un database con un'altra collation predefinita la chiamata dà l'errore 1267: misurato sul LAB); (3) `Newutenti`, `Newutentiindirizzi` e `Newutenticontabili` restituiscono l'id della riga appena inserita (`LAST_INSERT_ID()`) invece del più alto della tabella, che con due salvataggi nello stesso momento poteva essere quello di un altro.

**Trigger.** Seconda riga e quartiere valgono per un indirizzo preciso. Il sito e la maschera di oggi non li conoscono: quando cambiano indirizzo, CAP, città o nazione di un cliente o di una sede (o il cliente di una sede), i due trigger svuotano seconda riga e quartiere, che altrimenti resterebbero quelli dell'indirizzo vecchio. Spazi in testa e in coda, maiuscole e minuscole e il passaggio da vuoto a NULL non contano come cambio. La maschera nuova scrive prima l'anagrafica e poi i dettagli.

**Che cosa non fa.** Non cambia nessun dato esistente. Non tocca `utenti.Cap` (già 10), `utenti.CodiceFiscale` (già 20), `utenti.Nazione`, il registro `sysparametristored` (lo riscrive il gestionale da solo al primo avvio, `AggiornaDb`), la routine dell'ordine del sito `Carrello_Documento` né le stampe: sono il passo 3. Non aggiunge colonne a `utenti` o a `utentiindirizzi`: le maschere e le routine di oggi restano valide.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo ed eseguendo ogni blocco per intero, **con tutti i gestionali chiusi** (il blocco routine cancella e ricrea le routine di salvataggio: per qualche secondo non esistono). Servono MySQL 8.4 e, a `ks_taikun`, i privilegi `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER`, `DROP`, `REFERENCES`, `CREATE ROUTINE`, `ALTER ROUTINE`, `TRIGGER` sullo schema: il preflight li controlla (`VersioneOk`, `PrivilegiOk`). In più il forward, **prima di toccare un oggetto vero**, crea e cancella due tabelle di prova con una chiave esterna e un trigger (`keepstore_prova_utenti`): se il server non lo permette (per esempio errore 1419, log binario attivo senza `log_bin_trust_function_creators`) si ferma lì, senza aver cambiato nulla. In quel caso non ripiegare su `ADMINROOT`: avvisare Claude.

**Protezione.** Ogni blocco confronta in modo esatto database e account con i due parametri in testa. Se non coincidono, i blocchi che scrivono mettono la **sessione in sola lettura** e poi si fermano con l'errore `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI`: da quel momento MySQL rifiuta ogni scrittura (errore 1792), anche routine e trigger, che non possono passare da `PREPARE`. Lo stesso accade se le precondizioni non tornano (`KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE`), se la prova dei permessi fallisce (`KEEPSTORE_STOP_PERMESSI_NON_SUFFICIENTI`) o se manca la conferma del rollback (`KEEPSTORE_STOP_CONFERMA_MANCANTE`). Dopo uno STOP, per scrivere di nuovo dalla stessa finestra di SQLyog basta chiudere e riaprire la connessione.

**Le routine di partenza.** Gli script partono solo se le nove routine sono quelle lette da `taikun` il 07/12/2026 (impronta di parametri e corpo) oppure già quelle nuove. Se `ks_taikun` non può leggere il corpo di una routine creata da un altro account, vale la firma dei parametri più la data: la routine non deve essere stata modificata dopo il giorno scritto nel parametro `@ks_corpi_letti_fino_al`. Se il preflight dice STOP con `RoutineDiPartenza` più `RoutineNuove` diverso da `RoutinePresenti_su_9`, qualcuno ha cambiato una routine: mandare a Claude la tabella delle impronte che il preflight mostra.

**Ordine:** preflight (sola lettura, esito `UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK`) → forward (`UTENTI_INTERNAZIONALI_DB_FORWARD_OK`) → routine (`UTENTI_INTERNAZIONALI_DB_ROUTINE_OK`) → verify (`UTENTI_INTERNAZIONALI_DB_VERIFY_OK`) → riaprire i gestionali. Ogni blocco è ripetibile: ciò che è già fatto non si rifà. Il forward allarga le colonne senza ricostruire le tabelle e con `lock_wait_timeout = 10`: se in quel momento una transazione tiene una tabella si ferma da solo in circa 10 secondi; si rilancia. Il blocco routine fa prima `DROP` e poi `CREATE`: **dopo ogni blocco leggere l'Esito finale**; se non è quello atteso, rieseguire il blocco (riparte anche da una routine rimasta cancellata).

**Prima di `taikun`.** Gli script sono provati sul LAB (MySQL 8.4.13, copia di `taikun` del 07/12/2026) da `Tools/Test-UtentiInternazionaliDb.ps1`: parametri sbagliati senza nessuna scrittura, forward, routine, verify, salvataggi veri con le misure nuove e con testo non latino, valori oltre misura rifiutati, trigger, cascata, ripresa a metà, rollback rifiutato e rollback identico alla partenza. **Non provato sul LAB, perché lì non si può:** i privilegi reali di `ks_taikun`, il log binario (sul LAB è spento) e la lettura dei corpi delle routine da un account che non le ha create; per questo esistono il preflight e la prova dei permessi. Due salvataggi nello stesso istante non si riproducono a comando: la correzione di `LAST_INSERT_ID()` è provata con un salvataggio alla volta e con una regola sul testo degli script.

**Ritorno indietro.** Il rollback toglie i due trigger, rimette le nove routine di prima, restringe le cinque colonne e toglie le due tabelle. Serve la conferma `SET @KeepStoreConfirmUtentiInternazionaliRollback = 1;` eseguita prima nella stessa sessione. **Si rifiuta da solo, senza scrivere nulla,** se nel frattempo è stato salvato un valore che non sta nelle misure di prima (una partita IVA di 15 caratteri, un CAP di 8, un IBAN di 30) o se le tabelle nuove contengono dati: mostra i tre conteggi e si ferma. Restringere le colonne ricostruisce le tabelle (qualche secondo su `documenti`).

**Altri database (Enzo).** Gli stessi script, cambiando soltanto le due righe dei parametri; oppure il programma di allineamento da `taikun` (che è sempre la partenza, mai la destinazione), con queste attenzioni:
- le routine si **copiano** da `taikun`, non si rigenerano dalle colonne: i parametri di testo devono restare dichiarati con `CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci`; **non lanciare a mano `AutoStoredProcedure`** su `utenti`, `utentiindirizzi`, `utenticontabili` o `documenti`;
- le due tabelle nuove hanno una **chiave esterna con cancellazione a cascata**: vanno create dopo `utenti` e `utentiindirizzi` e non si svuotano con `TRUNCATE` le tabelle madri (errore 1701);
- le colonne allargate vanno dichiarate per intero (`varchar(N) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL`): le tabelle hanno ancora `latin1` come predefinito e una colonna ridichiarata senza set di caratteri lo prenderebbe, rovinando i testi non latini;
- le righe di `sysparametristored` delle nove routine le riscrive il gestionale da solo al primo avvio (`AggiornaDb`);
- un valore più lungo della misura dà errore (1406) quando la connessione è in modo rigoroso, mai un taglio silenzioso: sono rifiutate una partita IVA di 21 caratteri, un CAP di sede di 11, un IBAN di 35;
- finché non è eseguito anche il passo 3, non inserire CAP di sede più lunghi di 6 caratteri in clienti che ordinano dal sito.

## 20261223_UTENTI_INTERNAZIONALI_DB_1A_preflight.sql

```sql
-- GESTIONALE-UTENTI-DB-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK. Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle nove routine sono stati letti da taikun (copia del 07/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-08 00:00:00';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 11, 1, 0) AS PrivilegiOk, IF(@ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9, 1, 0) AS TabelleDiPartenzaOk,
       CONCAT(@ks_o1, @ks_o2, @ks_o3, @ks_o4, @ks_o5) AS ColonneAncoraStrette, CONCAT(@ks_n1, @ks_n2, @ks_n3, @ks_n4, @ks_n5) AS ColonneGiaLarghe,
       CONCAT(@ks_t1, @ks_t2) AS TabelleNuovePresenti, CONCAT(@ks_gt1, @ks_gt2) AS TabelleNuoveGiuste,
       @ks_rp AS RoutinePresenti_su_9, @ks_ro AS RoutineDiPartenza, @ks_rn AS RoutineNuove, @ks_trx AS TriggerPresenti, @ks_tr AS TriggerGiusti,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'UTENTI_INTERNAZIONALI_DB_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT r.ROUTINE_NAME AS Routine, r.ROUTINE_TYPE AS Tipo, r.LAST_ALTERED AS UltimaModifica, IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 0, 1) AS CorpoLeggibile, r.SQL_MODE AS Modo, r.DATABASE_COLLATION AS CollationAllaCreazione,
       CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) AS Impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') ORDER BY r.ROUTINE_NAME;
SELECT @@global.log_bin AS LogBinario, @@global.log_bin_trust_function_creators AS TriggerSenzaSuper, @@collation_database AS CollationDelDatabase, @@session.sql_mode AS ModoDellaSessione;
SELECT (SELECT COUNT(*) FROM utenti WHERE CHAR_LENGTH(Piva) > 11) AS ClientiConPartitaIvaOltre11, (SELECT COUNT(*) FROM utentiindirizzi WHERE CHAR_LENGTH(CapA) > 5) AS SediConCapOltre5,
       (SELECT COUNT(*) FROM utenticontabili WHERE CHAR_LENGTH(Iban) > 0) AS IbanPresenti;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261223_UTENTI_INTERNAZIONALI_DB_1A_forward.sql

```sql
-- GESTIONALE-UTENTI-DB-1A (forward): prova dei permessi con oggetti di prova, due tabelle nuove (utentidettagli, utentiindirizzidettagli),
-- cinque colonne allargate senza ricostruire le tabelle (ALGORITHM=INPLACE, LOCK=NONE). Nessuna istruzione USE, nessun DEFINER, nessuna routine.
-- Ripetibile: cio che e gia fatto non si rifa. Non cambia nessun dato esistente. Esito atteso: UTENTI_INTERNAZIONALI_DB_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle nove routine sono stati letti da taikun (copia del 07/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-08 00:00:00';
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;

-- PASSO 1, prova dei permessi PRIMA di toccare un oggetto vero: tabella con chiave esterna (privilegio REFERENCES) e trigger
-- (privilegio TRIGGER; con il log binario attivo serve anche SUPER o log_bin_trust_function_creators, errore 1419). Poi tutto si cancella.
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DROP TABLE IF EXISTS keepstore_prova_utenti_figlia', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DROP TABLE IF EXISTS keepstore_prova_utenti', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE TABLE keepstore_prova_utenti (Id int NOT NULL, Valore varchar(20) NULL, PRIMARY KEY (Id)) ENGINE=InnoDB', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE TABLE keepstore_prova_utenti_figlia (Id int NOT NULL, PRIMARY KEY (Id), CONSTRAINT FK_keepstore_prova_utenti FOREIGN KEY (Id) REFERENCES keepstore_prova_utenti (Id) ON DELETE CASCADE) ENGINE=InnoDB', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
CREATE TRIGGER KeepStoreProvaUtenti_bu BEFORE UPDATE ON keepstore_prova_utenti FOR EACH ROW SET NEW.Valore = LOWER(NEW.Valore);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'INSERT INTO keepstore_prova_utenti (Id, Valore) VALUES (1, ''PROVA'')', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'INSERT INTO keepstore_prova_utenti_figlia (Id) VALUES (1)', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'UPDATE keepstore_prova_utenti SET Valore = ''PROVA'' WHERE Id = 1', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_prova = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'SELECT IF(CAST(Valore AS BINARY) = CAST(''prova'' AS BINARY), 1, 0) INTO @ks_prova FROM keepstore_prova_utenti WHERE Id = 1', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DELETE FROM keepstore_prova_utenti WHERE Id = 1', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'SELECT IF(@ks_prova = 1 AND COUNT(*) = 0, 1, 0) INTO @ks_prova FROM keepstore_prova_utenti_figlia', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DROP TABLE IF EXISTS keepstore_prova_utenti_figlia', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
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

-- PASSO 2, tabelle nuove (collegate uno a uno, cancellate insieme al cliente o alla sede)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_t1 = 0, 'CREATE TABLE utentidettagli (UtentiId int NOT NULL, Referente varchar(100) NULL, Lingua varchar(5) NULL, IndirizzoRiga2 varchar(200) NULL, Quartiere varchar(100) NULL, Eori varchar(17) NULL, PRIMARY KEY (UtentiId), CONSTRAINT FK_utentidettagli_utenti FOREIGN KEY (UtentiId) REFERENCES utenti (Id) ON DELETE CASCADE) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci', 'SELECT ''utentidettagli: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_t2 = 0, 'CREATE TABLE utentiindirizzidettagli (UtentiIndirizziId int NOT NULL, IndirizzoRiga2A varchar(200) NULL, QuartiereA varchar(100) NULL, Sospesa tinyint(1) NOT NULL DEFAULT 0, PRIMARY KEY (UtentiIndirizziId), CONSTRAINT FK_utentiindirizzidettagli_utentiindirizzi FOREIGN KEY (UtentiIndirizziId) REFERENCES utentiindirizzi (id) ON DELETE CASCADE) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci', 'SELECT ''utentiindirizzidettagli: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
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

-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_gt1 = 1 AND @ks_gt2 = 1, 'UTENTI_INTERNAZIONALI_DB_FORWARD_OK', 'STOP: schema non completo') AS Esito,
       CONCAT(@ks_n1, @ks_n2, @ks_n3, @ks_n4, @ks_n5) AS ColonneLarghe, CONCAT(@ks_gt1, @ks_gt2) AS TabelleNuoveGiuste;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261223_UTENTI_INTERNAZIONALI_DB_1A_routine.sql

```sql
-- GESTIONALE-UTENTI-DB-1A (routine): le nove routine di salvataggio con i parametri allargati e i due trigger della seconda riga.
-- Stessi nomi, stesso numero e stesso ordine dei parametri; corpo uguale, tranne Newutenti, Newutentiindirizzi e Newutenticontabili che
-- restituiscono l id appena inserito (LAST_INSERT_ID) invece del piu alto della tabella. Nessuna istruzione USE, nessun DEFINER.
-- Da eseguire DOPO il forward, con i gestionali chiusi. Ripetibile. Esito atteso: UTENTI_INTERNAZIONALI_DB_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: MySQL rifiuta DROP e CREATE (errore 1792), che non possono passare da PREPARE.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle nove routine sono stati letti da taikun (copia del 07/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-08 00:00:00';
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SET @ks_pre = IF(@ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_gt1 = 1 AND @ks_gt2 = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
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

DROP PROCEDURE IF EXISTS Newutenti;
DELIMITER $$
CREATE PROCEDURE Newutenti(IN parAziendeId int, IN parCodice int, IN parUtentiTipoId int, IN parRagioneSociale varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCognomeNome varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzo varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCitta varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvincia varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCap varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTelefono varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulare varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parMsn varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSkype varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFax varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEmail varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parListino int, IN parUrl varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPrivacy int, IN parAbilitato int, IN parCanOrder int, IN parIvaTipo int, IN parMagazziniID int, IN parInfoNote varchar(250) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paridEsenzioneIva int, IN pargenera_html_mail int, IN parNewsLetter int, IN pargenera_html_ebay int, IN parContiId int, IN parAbilitatoIvaReverseCharge int, IN parNazione varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paremail_pec varchar(256) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parcodice_sdi varchar(7) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parprivato int, IN parEsigibilita varchar(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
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
SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS Modutenti;
DELIMITER $$
CREATE PROCEDURE Modutenti(IN parAziendeId int, IN parCodice int, IN parUtentiTipoId int, IN parRagioneSociale varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCognomeNome varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzo varchar(200) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCitta varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvincia varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCap varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTelefono varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulare varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parMsn varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSkype varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFax varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEmail varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parListino int, IN parUrl varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPrivacy int, IN parAbilitato int, IN parCanOrder int, IN parIvaTipo int, IN parMagazziniID int, IN parInfoNote varchar(250) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paridEsenzioneIva int, IN pargenera_html_mail int, IN parNewsLetter int, IN pargenera_html_ebay int, IN parContiId int, IN parAbilitatoIvaReverseCharge int, IN parNazione varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN paremail_pec varchar(256) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parcodice_sdi varchar(7) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parprivato int, IN parEsigibilita varchar(1) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parId int, OUT parRetVal int)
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

DROP PROCEDURE IF EXISTS Newutentiindirizzi;
DELIMITER $$
CREATE PROCEDURE Newutentiindirizzi(IN parUtenteId int, IN parRagioneSocialeA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNomeA varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzoA varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCittaA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCapA varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvinciaA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parZona varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNote varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPredefinito int, IN parTelefonoA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFaxA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulareA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNazioneA varchar(2) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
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
SELECT LAST_INSERT_ID() INTO parRetVal;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS Modutentiindirizzi;
DELIMITER $$
CREATE PROCEDURE Modutentiindirizzi(IN parUtenteId int, IN parRagioneSocialeA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNomeA varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parIndirizzoA varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCittaA varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCapA varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProvinciaA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parZona varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNote varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPredefinito int, IN parTelefonoA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parFaxA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCellulareA varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNazioneA varchar(2) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parId int, OUT parRetVal int)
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

END$$
DELIMITER ;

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

DROP PROCEDURE IF EXISTS Moddocumenti;
DELIMITER $$
CREATE PROCEDURE Moddocumenti(IN parAziendeId int, IN parTipoDocumentiId int, IN parNDocumento int, IN parBis int, IN parDataDocumento date, IN parUtentiId int, IN parUtente varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parAgentiId int, IN parProvvigione double, IN parSubAgentiId int, IN parProvvigione2 double, IN parSedeLegale varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDestinazioneMerci varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parPiva varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parCodiceFiscale varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parScontoExtra double, IN parFido double, IN parPagamentiTipoId int, IN parListino int, IN parPunti int, IN parNoteInterne text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNoteEsterne text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNProtocollo varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDataProtocollo date, IN parStatiId int, IN parPagato int, IN parIdTransazione varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTracking varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parOrdine_Web int, IN parCoupon_IdCoupon int, IN parCoupon_NumeroOpzione int, IN parCoupon_CodControllo varchar(40) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parArrotondamento double, IN parCodiceBuonoSconto varchar(20) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parValoreBuonoSconto double, IN parAnno year, IN parUtentiIndirizziId int, IN parStatoPagamentoWeb tinyint, IN parDataStatoPagamentoWeb datetime, IN parUltimoEsitoPagamentoWeb varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parid int, OUT parRetVal int)
BEGIN
    UPDATE `documenti` SET `AziendeId` = parAziendeId, `TipoDocumentiId` = parTipoDocumentiId, `NDocumento` = parNDocumento, `Bis` = parBis, `DataDocumento` = parDataDocumento, `UtentiId` = parUtentiId, `Utente` = parUtente, `AgentiId` = parAgentiId, `Provvigione` = parProvvigione, `SubAgentiId` = parSubAgentiId, `Provvigione2` = parProvvigione2, `SedeLegale` = parSedeLegale, `DestinazioneMerci` = parDestinazioneMerci, `Piva` = parPiva, `CodiceFiscale` = parCodiceFiscale, `ScontoExtra` = parScontoExtra, `Fido` = parFido, `PagamentiTipoId` = parPagamentiTipoId, `Listino` = parListino, `Punti` = parPunti, `NoteInterne` = parNoteInterne, `NoteEsterne` = parNoteEsterne, `NProtocollo` = parNProtocollo, `DataProtocollo` = parDataProtocollo, `StatiId` = parStatiId, `Pagato` = parPagato, `IdTransazione` = parIdTransazione, `Tracking` = parTracking, `Ordine_Web` = parOrdine_Web, `Coupon_IdCoupon` = parCoupon_IdCoupon, `Coupon_NumeroOpzione` = parCoupon_NumeroOpzione, `Coupon_CodControllo` = parCoupon_CodControllo, `Arrotondamento` = parArrotondamento, `CodiceBuonoSconto` = parCodiceBuonoSconto, `ValoreBuonoSconto` = parValoreBuonoSconto, `Anno` = parAnno, `UtentiIndirizziId` = parUtentiIndirizziId, `StatoPagamentoWeb` = parStatoPagamentoWeb, `DataStatoPagamentoWeb` = parDataStatoPagamentoWeb, `UltimoEsitoPagamentoWeb` = parUltimoEsitoPagamentoWeb WHERE `id` = parid;
    SET parRetVal = parid;
END$$
DELIMITER ;

-- trigger: se indirizzo, CAP, citta o nazione cambiano davvero (non per soli spazi), seconda riga e quartiere si svuotano
DROP TRIGGER IF EXISTS UtentiDettagli_au;
DELIMITER $$
CREATE TRIGGER UtentiDettagli_au AFTER UPDATE ON utenti FOR EACH ROW
BEGIN
  IF TRIM(COALESCE(OLD.Indirizzo, '')) <> TRIM(COALESCE(NEW.Indirizzo, '')) OR TRIM(COALESCE(OLD.Cap, '')) <> TRIM(COALESCE(NEW.Cap, ''))
     OR TRIM(COALESCE(OLD.Citta, '')) <> TRIM(COALESCE(NEW.Citta, '')) OR TRIM(COALESCE(OLD.Nazione, '')) <> TRIM(COALESCE(NEW.Nazione, '')) THEN
    UPDATE utentidettagli SET IndirizzoRiga2 = NULL, Quartiere = NULL WHERE UtentiId = NEW.Id AND (IndirizzoRiga2 IS NOT NULL OR Quartiere IS NOT NULL);
  END IF;
END$$
DELIMITER ;
DROP TRIGGER IF EXISTS UtentiIndirizziDettagli_au;
DELIMITER $$
CREATE TRIGGER UtentiIndirizziDettagli_au AFTER UPDATE ON utentiindirizzi FOR EACH ROW
BEGIN
  IF NOT (OLD.UtenteId <=> NEW.UtenteId) OR TRIM(COALESCE(OLD.IndirizzoA, '')) <> TRIM(COALESCE(NEW.IndirizzoA, '')) OR TRIM(COALESCE(OLD.CapA, '')) <> TRIM(COALESCE(NEW.CapA, ''))
     OR TRIM(COALESCE(OLD.CittaA, '')) <> TRIM(COALESCE(NEW.CittaA, '')) OR TRIM(COALESCE(OLD.NazioneA, '')) <> TRIM(COALESCE(NEW.NazioneA, '')) THEN
    UPDATE utentiindirizzidettagli SET IndirizzoRiga2A = NULL, QuartiereA = NULL WHERE UtentiIndirizziId = NEW.id AND (IndirizzoRiga2A IS NOT NULL OR QuartiereA IS NOT NULL);
  END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_gt1 = 1 AND @ks_gt2 = 1 AND @ks_rn = 9 AND @ks_tr = 2, 'UTENTI_INTERNAZIONALI_DB_ROUTINE_OK', 'STOP: routine o trigger non completi, rieseguire questo blocco') AS Esito,
       @ks_rn AS RoutineNuove_su_9, @ks_tr AS Trigger_su_2;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261223_UTENTI_INTERNAZIONALI_DB_1A_verify.sql

```sql
-- GESTIONALE-UTENTI-DB-1A (verify, SOLA LETTURA). Esito atteso: UTENTI_INTERNAZIONALI_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle nove routine sono stati letti da taikun (copia del 07/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-08 00:00:00';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 11, 1, 0) AS PrivilegiOk, IF(@ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9, 1, 0) AS TabelleDiPartenzaOk,
       CONCAT(@ks_o1, @ks_o2, @ks_o3, @ks_o4, @ks_o5) AS ColonneAncoraStrette, CONCAT(@ks_n1, @ks_n2, @ks_n3, @ks_n4, @ks_n5) AS ColonneGiaLarghe,
       CONCAT(@ks_t1, @ks_t2) AS TabelleNuovePresenti, CONCAT(@ks_gt1, @ks_gt2) AS TabelleNuoveGiuste,
       @ks_rp AS RoutinePresenti_su_9, @ks_ro AS RoutineDiPartenza, @ks_rn AS RoutineNuove, @ks_trx AS TriggerPresenti, @ks_tr AS TriggerGiusti,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_n1 = 1 AND @ks_n2 = 1 AND @ks_n3 = 1 AND @ks_n4 = 1 AND @ks_n5 = 1 AND @ks_gt1 = 1 AND @ks_gt2 = 1 AND @ks_rn = 9 AND @ks_tr = 2, 'UTENTI_INTERNAZIONALI_DB_VERIFY_OK', 'STOP: schema non completo') AS Esito;
SELECT (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND p.ORDINAL_POSITION > 0) AS ParametriDelleNoveRoutine,
       (SELECT COUNT(*) FROM sysparametristored WHERE NomeStore IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti')) AS RigheNelRegistroDelGestionale;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261223_UTENTI_INTERNAZIONALI_DB_1A_rollback.sql

```sql
-- GESTIONALE-UTENTI-DB-1A (rollback): toglie i due trigger, rimette le nove routine di prima, restringe le cinque colonne, toglie le due tabelle.
-- Serve la conferma, eseguita prima nella stessa sessione:  SET @KeepStoreConfirmUtentiInternazionaliRollback = 1;
-- Si rifiuta (STOP, nessuna scrittura) se un valore non sta piu nelle misure di prima o se le tabelle nuove contengono dati.
-- Con i gestionali chiusi. Esito atteso: UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- o manca la conferma, mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Giorno fino al quale i corpi delle nove routine sono stati letti da taikun (copia del 07/12/2026): se il corpo non e leggibile
-- dall'account che esegue, la routine deve risultare non modificata da allora.
SET @ks_corpi_letti_fino_al = '2026-12-08 00:00:00';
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SET @ks_lunghi = (SELECT COUNT(*) FROM utenti WHERE CHAR_LENGTH(Piva) > 12) + (SELECT COUNT(*) FROM documenti WHERE CHAR_LENGTH(Piva) > 11) + (SELECT COUNT(*) FROM utenticontabili WHERE CHAR_LENGTH(Iban) > 27)
               + (SELECT COUNT(*) FROM utentiindirizzi WHERE CHAR_LENGTH(CapA) > 7) + (SELECT COUNT(*) FROM documentidestinazioni WHERE CHAR_LENGTH(CapA) > 7);
SET @ks_d1 = 0;
SET @ks_d2 = 0;
SET @ks_s = IF(@ks_gt1 = 1, 'SELECT COUNT(*) INTO @ks_d1 FROM utentidettagli WHERE COALESCE(Referente, '''') <> '''' OR COALESCE(Lingua, '''') <> '''' OR COALESCE(IndirizzoRiga2, '''') <> '''' OR COALESCE(Quartiere, '''') <> '''' OR COALESCE(Eori, '''') <> ''''', 'SELECT 0 INTO @ks_d1');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_gt2 = 1, 'SELECT COUNT(*) INTO @ks_d2 FROM utentiindirizzidettagli WHERE COALESCE(IndirizzoRiga2A, '''') <> '''' OR COALESCE(QuartiereA, '''') <> '''' OR Sospesa <> 0', 'SELECT 0 INTO @ks_d2');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_lunghi AS ValoriCheNonStannoNelleMisureDiPrima, @ks_d1 AS ClientiConDettagli, @ks_d2 AS SediConDettagli;
SET @ks_pre = IF(@ks_pre = 1 AND @ks_lunghi = 0 AND @ks_d1 = 0 AND @ks_d2 = 0, 1, 0);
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

-- trigger
DROP TRIGGER IF EXISTS UtentiDettagli_au;
DROP TRIGGER IF EXISTS UtentiIndirizziDettagli_au;

-- routine di prima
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

END$$
DELIMITER ;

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

DROP PROCEDURE IF EXISTS Moddocumenti;
DELIMITER $$
CREATE PROCEDURE Moddocumenti(IN parAziendeId int, IN parTipoDocumentiId int, IN parNDocumento int, IN parBis int, IN parDataDocumento date, IN parUtentiId int, IN parUtente varchar(255), IN parAgentiId int, IN parProvvigione double, IN parSubAgentiId int, IN parProvvigione2 double, IN parSedeLegale varchar(255), IN parDestinazioneMerci varchar(255), IN parPiva varchar(11), IN parCodiceFiscale varchar(20), IN parScontoExtra double, IN parFido double, IN parPagamentiTipoId int, IN parListino int, IN parPunti int, IN parNoteInterne text, IN parNoteEsterne text, IN parNProtocollo varchar(20), IN parDataProtocollo date, IN parStatiId int, IN parPagato int, IN parIdTransazione varchar(150), IN parTracking varchar(300), IN parOrdine_Web int, IN parCoupon_IdCoupon int, IN parCoupon_NumeroOpzione int, IN parCoupon_CodControllo varchar(40), IN parArrotondamento double, IN parCodiceBuonoSconto varchar(20), IN parValoreBuonoSconto double, IN parAnno year, IN parUtentiIndirizziId int, IN parStatoPagamentoWeb tinyint, IN parDataStatoPagamentoWeb datetime, IN parUltimoEsitoPagamentoWeb varchar(255), IN parid int, OUT parRetVal int)
BEGIN
    UPDATE `documenti` SET `AziendeId` = parAziendeId, `TipoDocumentiId` = parTipoDocumentiId, `NDocumento` = parNDocumento, `Bis` = parBis, `DataDocumento` = parDataDocumento, `UtentiId` = parUtentiId, `Utente` = parUtente, `AgentiId` = parAgentiId, `Provvigione` = parProvvigione, `SubAgentiId` = parSubAgentiId, `Provvigione2` = parProvvigione2, `SedeLegale` = parSedeLegale, `DestinazioneMerci` = parDestinazioneMerci, `Piva` = parPiva, `CodiceFiscale` = parCodiceFiscale, `ScontoExtra` = parScontoExtra, `Fido` = parFido, `PagamentiTipoId` = parPagamentiTipoId, `Listino` = parListino, `Punti` = parPunti, `NoteInterne` = parNoteInterne, `NoteEsterne` = parNoteEsterne, `NProtocollo` = parNProtocollo, `DataProtocollo` = parDataProtocollo, `StatiId` = parStatiId, `Pagato` = parPagato, `IdTransazione` = parIdTransazione, `Tracking` = parTracking, `Ordine_Web` = parOrdine_Web, `Coupon_IdCoupon` = parCoupon_IdCoupon, `Coupon_NumeroOpzione` = parCoupon_NumeroOpzione, `Coupon_CodControllo` = parCoupon_CodControllo, `Arrotondamento` = parArrotondamento, `CodiceBuonoSconto` = parCodiceBuonoSconto, `ValoreBuonoSconto` = parValoreBuonoSconto, `Anno` = parAnno, `UtentiIndirizziId` = parUtentiIndirizziId, `StatoPagamentoWeb` = parStatoPagamentoWeb, `DataStatoPagamentoWeb` = parDataStatoPagamentoWeb, `UltimoEsitoPagamentoWeb` = parUltimoEsitoPagamentoWeb WHERE `id` = parid;
    SET parRetVal = parid;
END$$
DELIMITER ;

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
-- tabelle nuove
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_gt2 = 1, 'DROP TABLE utentiindirizzidettagli', 'SELECT ''utentiindirizzidettagli: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1, IF(@ks_pre = 1, IF(@ks_gt1 = 1, 'DROP TABLE utentidettagli', 'SELECT ''utentidettagli: assente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'REFERENCES', 'CREATE ROUTINE', 'ALTER ROUTINE', 'TRIGGER'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi') AND LOWER(COLUMN_NAME) = 'id' AND COLUMN_KEY = 'PRI' AND COLUMN_TYPE = 'int');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'utentiindirizzi', 'utenticontabili', 'documenti', 'documentidestinazioni') AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB');
SET @ks_ind = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Indirizzo', 'Cap', 'Citta', 'Nazione')) OR (TABLE_NAME = 'utentiindirizzi' AND COLUMN_NAME IN ('UtenteId', 'IndirizzoA', 'CapA', 'CittaA', 'NazioneA'))));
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
SET @ks_t1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli');
SET @ks_gt1 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli') = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND ((COLUMN_NAME = 'UtentiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'Referente' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Lingua' AND COLUMN_TYPE = 'varchar(5)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'IndirizzoRiga2' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Quartiere' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Eori' AND COLUMN_TYPE = 'varchar(17)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci'))) = 6 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND COLUMN_NAME = 'UtentiId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND REFERENCED_TABLE_NAME = 'utenti' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentidettagli' AND CONSTRAINT_NAME = 'FK_utentidettagli_utenti' AND COLUMN_NAME = 'UtentiId' AND REFERENCED_TABLE_NAME = 'utenti' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_t2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli');
SET @ks_gt2 = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND TABLE_TYPE = 'BASE TABLE' AND ENGINE = 'InnoDB' AND TABLE_COLLATION = 'utf8mb4_0900_ai_ci') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli') = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND ((COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'IndirizzoRiga2A' AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'QuartiereA' AND COLUMN_TYPE = 'varchar(100)' AND IS_NULLABLE = 'YES' AND COLLATION_NAME = 'utf8mb4_0900_ai_ci') OR (COLUMN_NAME = 'Sospesa' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO'))) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND COLUMN_NAME = 'UtentiIndirizziId' AND COLUMN_KEY = 'PRI') = 1 AND (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND DELETE_RULE = 'CASCADE') = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'utentiindirizzidettagli' AND CONSTRAINT_NAME = 'FK_utentiindirizzidettagli_utentiindirizzi' AND COLUMN_NAME = 'UtentiIndirizziId' AND REFERENCED_TABLE_NAME = 'utentiindirizzi' AND LOWER(REFERENCED_COLUMN_NAME) = 'id') = 1, 1, 0);
SET @ks_rp = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti'));
SET @ks_ro = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND (CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|27655f29e57f142a0fcc7d762399124fbd513c74a40cfa2c8f43ad1566059465', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|00b9ca216c84b432c5e851c42fb74e3e47d669b9669321ab85a51b819443e5fd', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|ef472610ac0b97ec733ecb42583b459052320c752e342c9529bb70f1bf231f87', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7') OR (r.LAST_ALTERED < CAST(@ks_corpi_letti_fino_al AS DATETIME) AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|f44fd66d3c601564017c15cc731b1b4ff2433dc44d8fa8af87d9643d37f9cf3f|nascosto', 'Newutenti|d2dcb964c1b5c8640b7eb75560ce6ec6017166c1ffe403499c25e8e5e4cd028c|nascosto', 'Modutenti|6049a44ed1da0f78be81c81856a272f9c23af65774b057e43772e74171b79f9c|nascosto', 'Newutentiindirizzi|c1b3e6c849f53cc388fe7052c4f7489d25c0d416368254d523debdd06e888990|nascosto', 'Modutentiindirizzi|d00cc368bcbd80669c454bf61094bcf9e251b9ac40f62f3163aeba9dd914c70f|nascosto', 'Newutenticontabili|ea194175fc1c5b01084aa3885022e8ce43bc5078b5376e3a45442e9ec20cc4ca|nascosto', 'Modutenticontabili|be442adeb0ecbb377c25c963a7449292e79481008d9508afda1f2e2376b39464|nascosto', 'Newdocumenti|5509e52c8aa3ce3104348356762ad9e232def75c611a10aff208d379005a4e97|nascosto', 'Moddocumenti|4a60011025308c17d1ee64aae7c4a16b65e7f64dc08a39b4ce1044f8beb619dd|nascosto'))));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('ControllaUtente', 'Newutenti', 'Modutenti', 'Newutentiindirizzi', 'Modutentiindirizzi', 'Newutenticontabili', 'Modutenticontabili', 'Newdocumenti', 'Moddocumenti') AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) IN ('ControllaUtente|47a3598e44cde9e7f76a023fd040a2254e83e3e5be1ac286a079fe7b87834bc1|02d054644bc723f7ef593c04f967134fd6db7e4618e5064ae80dbcef6d857a80', 'Newutenti|ece8130751d5b9d89f315792c307db96a97f49fb6463b3b4d02f85aac6f69256|351662939412b73c2e2410167698c21a4cd76a47efbff62db312e04f57a4edd9', 'Modutenti|60802009ee265b8b54fda1bed3159755dc0a2493cbc48dbb6df1523acbf6f89e|348d0ebcf689e9437a41d2bb4b97a53026157347a44595eb3bf653a64dc65d94', 'Newutentiindirizzi|943fec57aa2d34d193a996e7f822eee16f33df5f956e7be7a0ff0a0828e9ccb7|3228d5546861b1fed013eac03a65cef2147821785a4edcdae14034231365bd7a', 'Modutentiindirizzi|d56634316df9af7a6f517e127499e96b0689e5c15077670c4346d8aae95b277e|8e2d5938fdd08ddb99de89e5f7d73c596d8b7030bea884a262fb41d17e8c3bcb', 'Newutenticontabili|c02a07c1cf8fa095bd538b671f8b1f67578ed675ccf34a9f3c7032eca482e8f7|6b3a2d2b4ac2ac4c2a847f7c02abf9b142ecbd7ddb910837821eaa5f4ebfad12', 'Modutenticontabili|18ee576b66071090eb96d52b0f2ed6dcd422d7ee75b89a67aa1b671e01932cce|c43b2e816304a2ed22261bdbb5b40c17a3a2326bd03c4410dcd2f0b1de055a6b', 'Newdocumenti|8e94e15f26bae33b9006e7c53b6c4537f136b273a70fe92f8f73f45a9294fb8c|ef017cd8992b2072ba925e6d8aafdae06fd2d7b77b654e9351dff8db94d59c17', 'Moddocumenti|dca39147245ea9b438e12f6755c233404687fa8bb2e5d62c171bf095a50344db|e14807bfb7574d604463a6c161d4d705e11488c3da306e0ef01fd7a7c681efd7'));
SET @ks_trx = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au'));
SET @ks_tr = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND t.TRIGGER_NAME IN ('UtentiDettagli_au', 'UtentiIndirizziDettagli_au') AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN ('UtentiDettagli_au|utenti|AFTER|UPDATE|b196fb89b1047ddc3d6c34ed0da759d125b9d41559313ddabf72b4bbb9a030be', 'UtentiIndirizziDettagli_au|utentiindirizzi|AFTER|UPDATE|c375774e6b56838cff84973892b13d7337e1c0a706af37a2acc4017ec589e53b'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 11 AND @ks_base = 2 AND @ks_eng = 5 AND @ks_ind = 9 AND @ks_o1 + @ks_n1 = 1 AND @ks_o2 + @ks_n2 = 1 AND @ks_o3 + @ks_n3 = 1 AND @ks_o4 + @ks_n4 = 1 AND @ks_o5 + @ks_n5 = 1 AND (@ks_t1 = 0 OR @ks_gt1 = 1) AND (@ks_t2 = 0 OR @ks_gt2 = 1) AND @ks_ro + @ks_rn = @ks_rp AND @ks_trx = @ks_tr, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmUtentiInternazionaliRollback, 0) = 1 AND @ks_pre = 1 AND @ks_o1 = 1 AND @ks_o2 = 1 AND @ks_o3 = 1 AND @ks_o4 = 1 AND @ks_o5 = 1 AND @ks_t1 = 0 AND @ks_t2 = 0 AND @ks_ro = 9 AND @ks_trx = 0, 'UTENTI_INTERNAZIONALI_DB_ROLLBACK_OK', 'STOP: ritorno non completo, rieseguire questo blocco') AS Esito,
       CONCAT(@ks_o1, @ks_o2, @ks_o3, @ks_o4, @ks_o5) AS ColonneAlleMisureDiPrima, @ks_ro AS RoutineDiPrima_su_9, @ks_trx AS TriggerRimasti;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_prova = NULL;
SET @ks_sql_mode_prima = NULL;
SET @KeepStoreConfirmUtentiInternazionaliRollback = NULL;
```
