# Script `BANNER-UNICO-DB-1A`: database della gestione unica dei banner

Richiesta del PO del 21/12/2026: una sola maschera del gestionale per tutti i banner del sito. Il progetto è in [docs/decisioni/BANNER-UNICO-1A.md](decisioni/BANNER-UNICO-1A.md); questo documento contiene gli script del database, che vengono **per primi** (poi il sito, poi la maschera nuova).

**Che cosa fa.**

| Oggetto | Tipo | A che cosa serve |
| --- | --- | --- |
| `bannerv2` | sei colonne nuove, in fondo | acceso/spento, periodo, sottotitolo, testo del pulsante |
| `bannerv2_click` | tabella nuova | click per banner e per giorno (nessun dato personale) |
| `vbannersito` | vista | i banner con lo stato già calcolato (`attivo`, `programmato`, `scaduto`, `disabilitato`) |
| `vbannersitoclick` | vista | click degli ultimi 7 e 30 giorni e totale, per la maschera |
| `NewBannerSito`, `ModBannerSito` | routine | salvataggio dalla maschera nuova |
| `BannerSitoClick` | routine | il sito registra un click |
| `sysparametristored` | righe | parametri delle due routine di salvataggio, per il gestionale |

**Colonne nuove di `bannerv2`.**

| Nome | Tipo | Lunghezza | Predefinito | NULL | Significato |
| --- | --- | --- | --- | --- | --- |
| `Abilitato` | tinyint | 1 | 1 | no | 1 = il banner può uscire, 0 = spento |
| `DataInizio` | date | - | NULL | sì | primo giorno in cui esce (vuoto = subito) |
| `DataFine` | date | - | NULL | sì | ultimo giorno in cui esce (vuoto = senza scadenza) |
| `ImmagineMobile` | varchar | 300 | NULL | sì | riservata alla posizione 5 (oggi spenta): resta vuota |
| `Sottotitolo` | varchar | 300 | NULL | sì | riga di testo sotto il titolo |
| `TestoPulsante` | varchar | 60 | NULL | sì | testo del pulsante (la maschera ne accetta 30; vuoto = testo calcolato dal sito) |

**Set di caratteri (correzione del 21/12/2026, `BANNER-UNICO-DB-1B`).** Le tre colonne di testo (`ImmagineMobile`, `Sottotitolo`, `TestoPulsante`) sono `utf8mb4` con collation `utf8mb4_0900_ai_ci`, come `Descrizione`: accettano accenti, simboli (per esempio la freccia) ed emoji. La prima versione dello script le creava senza dichiararlo e prendevano `latin1` dalla tabella: un simbolo faceva fallire il salvataggio (errore 1366). Ora il forward le crea giuste e **converte quelle già create** (stesso tipo, stessa posizione, nessun valore perso); i parametri di testo di `NewBannerSito` e `ModBannerSito` sono dichiarati `utf8mb4`; il verify controlla entrambe le cose. **Dove lo script è già stato eseguito (`taikun`, 21/12/2026) si rilanciano forward, routine e verify**, poi si chiude e si riapre il gestionale. Il preflight mostra quante colonne sono da convertire (`ColonneDiTestoDaConvertire`), la collation di `Descrizione` e quante righe hanno già un testo nuovo.

**Che cosa non fa.** Non cambia nessun dato esistente: i banner di oggi restano accesi (`Abilitato` = 1, senza date). Non tocca le routine `NewbannerV2`, `ModbannerV2`, `DelbannerV2` né le tabelle `banner`, `slideshows`, `slideshows_parts`, `slideshow_new`, `pubblicita*`. Il sito e la maschera di oggi continuano a funzionare come prima.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo ed eseguendo ogni blocco per intero. Servono MySQL 8.4 e, a `ks_taikun`, i privilegi `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `ALTER`, `DROP`, `CREATE VIEW`, `CREATE ROUTINE` sullo schema: il preflight li controlla (`VersioneOk`, `PrivilegiOk`) e dice STOP se manca qualcosa; non ripiegare su `ADMINROOT`, avvisare Claude.

**Protezione.** Ogni blocco confronta in modo esatto database e account con i due parametri in testa. Se non coincidono, i blocchi che scrivono mettono la **sessione in sola lettura** e poi si fermano con l'errore `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI`: da quel momento MySQL rifiuta ogni scrittura (errore 1792), anche le routine, che non possono passare da `PREPARE`. Lo stesso accade se le precondizioni non tornano o se manca la conferma del rollback. Se dopo uno STOP la stessa finestra di SQLyog rifiuta una scrittura con l'errore 1792, basta chiudere e riaprire la connessione.

**Ordine:** preflight (sola lettura, esito `BANNER_UNICO_DB_PREFLIGHT_OK`) → forward (`BANNER_UNICO_DB_FORWARD_OK`) → routine (`BANNER_UNICO_DB_ROUTINE_OK`) → verify (`BANNER_UNICO_DB_VERIFY_OK`) → chiudere e riaprire il gestionale. Il forward aggiunge le colonne con `lock_wait_timeout = 10`: se in quel momento una transazione tiene la tabella si ferma da solo in circa 10 secondi invece di mettere in coda le pagine del sito; in quel caso si rilancia, ciò che è già fatto non si rifà.

**Prima di `taikun`.** Gli script sono provati sul LAB (MySQL 8.4.13) da `Tools/Test-BannerUnicoDb.ps1`. Il banco del gestionale sul LAB con la maschera di oggi sullo schema esteso è passato il 21/12/2026 (88 controlli: apertura della griglia con le sei colonne in più, nuovo, modifica, modifica senza cambiamenti, elimina, `NewBannerSito` e `ModBannerSito` col connettore del gestionale).

**Ritorno indietro.** Il rollback toglie routine nuove, righe del registro, viste, tabella dei click e le sei colonne: click, date, sottotitoli e testi dei pulsanti si perdono. Serve la conferma `SET @KeepStoreConfirmBannerUnicoRollback = 1;` eseguita prima nella stessa sessione. Attenzione all'ordine: senza la vista il sito legge come oggi e **ignora acceso/spento e date**, quindi i banner spenti, scaduti o programmati della posizione 3 tornano visibili. Lo script li conta all'inizio (`BannerPosizione3CheTornerannoVisibili`): prima del rollback vanno cancellati o spostati.

**Altri database (Enzo).** Gli stessi script, cambiando soltanto le due righe dei parametri; oppure il programma di allineamento, con queste attenzioni:
- **`taikun` è la partenza, mai la destinazione** di un allineamento (conferma del PO, 22/12/2026: «Taikun è sempre il db di partenza»): il programma (MySqlSchemaAligner) prepara un `DROP` per ogni oggetto presente solo nella destinazione, e i `DROP` sono attivi se non si spunta «Commenta le istruzioni DROP (distruttive)», che all'apertura è vuota. Il 22/12/2026 su `taikun` mancavano `NewBannerSito`, `ModBannerSito` e `BannerSitoClick`, presenti al verify del 21/12; il PO le ha ricreate col blocco routine qui sopra. Causa non accertata: non un allineamento (taikun è sempre la partenza) né il gestionale (nessun suo programma cancella routine con questi nomi). Il blocco routine fa prima `DROP` e poi `CREATE`: se si ferma fra i due, le routine restano cancellate e solo il verify lo dice. **Dopo ogni blocco leggere l'Esito finale**: se non è quello atteso, rieseguire il blocco. Spuntare quella casella e cancellare a mano solo ciò che si vuole davvero togliere;
- le routine si **copiano** da `taikun`, non si rigenerano dalle colonne: `NewbannerV2` e `ModbannerV2` devono restare con i parametri di oggi, perché la maschera di oggi passa quelli. Il programma di allineamento le copia già così come sono; **non lanciare a mano `AutoStoredProcedure` su `bannerv2`**, che le rigenererebbe con le colonne nuove;
- le righe di `sysparametristored` le riscrive il gestionale da solo al primo avvio (`AggiornaDb`), anche per `BannerSitoClick`;
- le tre routine nuove hanno `sql_mode` fissata dallo script (testo troppo lungo o data non valida = errore, mai troncamento): il verify la controlla;
- se una colonna con lo stesso nome esiste già ma è diversa (tipo, NULL, predefinito) il preflight dice STOP; una colonna di testo giusta ma in un altro set di caratteri viene convertita dal forward (STOP se ha un commento o altri attributi che la conversione perderebbe);
- il programma di allineamento confronta la collation delle colonne e il testo delle routine: copiando da `taikun` dopo questa correzione porta negli altri database le tre colonne in `utf8mb4_0900_ai_ci` e le due routine con i parametri `utf8mb4`;
- cancellando un banner dalla maschera di oggi i suoi click restano nella tabella, invisibili (la vista parte dai banner esistenti): non danno fastidio;
- lo stato dei banner usa la data del server (`CURDATE()`); il set di caratteri predefinito della tabella `bannerv2` e la colonna `Html` restano `latin1` come oggi (non fanno parte del progetto): **ogni nuova colonna di testo di `bannerv2` va dichiarata con `CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci`**;
- all'account del sito servono `SELECT` sulle due viste ed `EXECUTE` su `BannerSitoClick` (si verifica alla pubblicazione del sito).

## 20261221_BANNER_UNICO_DB_1A_preflight.sql

```sql
-- BANNER-UNICO-DB-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e BANNER_UNICO_DB_PREFLIGHT_OK. Con l'errore KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI: fermarsi.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_tab = 1 AND @ks_reg = 1 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_c5 = 0 OR @ks_g5 = 1) AND (@ks_c6 = 0 OR @ks_g6 = 1) AND (@ks_c4 = 0 OR @ks_t4 = 1 OR @ks_m4 = 1) AND (@ks_c5 = 0 OR @ks_t5 = 1 OR @ks_m5 = 1) AND (@ks_c6 = 0 OR @ks_t6 = 1 OR @ks_m6 = 1) AND (@ks_tclick = 0 OR @ks_gclick = 1) AND (@ks_v1 = 0 OR @ks_gv1 = 1) AND (@ks_v2 = 0 OR @ks_gv2 = 1) AND (@ks_r1 = 0 OR @ks_gr1 = 1) AND (@ks_r2 = 0 OR @ks_gr2 = 1) AND (@ks_r3 = 0 OR @ks_gr3 = 1), 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 9, 1, 0) AS PrivilegiOk, @ks_tab AS TabellaBanner_su_1, @ks_reg AS RegistroRoutine_su_1,
       CONCAT(@ks_c1, @ks_c2, @ks_c3, @ks_c4, @ks_c5, @ks_c6) AS ColonneGiaPresenti, CONCAT(@ks_g1, @ks_g2, @ks_g3, @ks_g4, @ks_g5, @ks_g6) AS ColonneGiaGiuste,
       CONCAT(@ks_tclick, @ks_v1, @ks_v2) AS TabellaClickEVisteGiaPresenti, CONCAT(@ks_r1, @ks_r2, @ks_r3) AS RoutineGiaPresenti,
       (@ks_c4 - @ks_t4) + (@ks_c5 - @ks_t5) + (@ks_c6 - @ks_t6) AS ColonneDiTestoDaConvertire,
       (SELECT COALESCE(MAX(COLLATION_NAME), '-') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Descrizione') AS CollationDescrizione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'BANNER_UNICO_DB_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT AziendeId, Posizione, COUNT(*) AS Banner FROM bannerv2 GROUP BY AziendeId, Posizione ORDER BY AziendeId, Posizione;
SET @ks_s = IF(@ks_c4 + @ks_c5 + @ks_c6 = 3, 'SELECT COUNT(*) AS RigheConTestiNuovi FROM bannerv2 WHERE ImmagineMobile IS NOT NULL OR Sottotitolo IS NOT NULL OR TestoPulsante IS NOT NULL', 'SELECT 0 AS RigheConTestiNuovi');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261221_BANNER_UNICO_DB_1A_forward.sql

```sql
-- BANNER-UNICO-DB-1A (forward): sei colonne in fondo a bannerv2 (le tre di testo in utf8mb4, convertite se nate in un altro set di caratteri), tabella bannerv2_click, viste vbannersito e vbannersitoclick.
-- Nessuna istruzione USE, nessun DEFINER, nessuna routine; ripetibile. Ogni istruzione che scrive ricontrolla database e account.
-- Non cambia nessun dato esistente. Esito atteso: BANNER_UNICO_DB_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_tab = 1 AND @ks_reg = 1 AND (@ks_c1 = 0 OR @ks_g1 = 1) AND (@ks_c2 = 0 OR @ks_g2 = 1) AND (@ks_c3 = 0 OR @ks_g3 = 1) AND (@ks_c4 = 0 OR @ks_g4 = 1) AND (@ks_c5 = 0 OR @ks_g5 = 1) AND (@ks_c6 = 0 OR @ks_g6 = 1) AND (@ks_c4 = 0 OR @ks_t4 = 1 OR @ks_m4 = 1) AND (@ks_c5 = 0 OR @ks_t5 = 1 OR @ks_m5 = 1) AND (@ks_c6 = 0 OR @ks_t6 = 1 OR @ks_m6 = 1) AND (@ks_tclick = 0 OR @ks_gclick = 1) AND (@ks_v1 = 0 OR @ks_gv1 = 1) AND (@ks_v2 = 0 OR @ks_gv2 = 1) AND (@ks_r1 = 0 OR @ks_gr1 = 1) AND (@ks_r2 = 0 OR @ks_gr2 = 1) AND (@ks_r3 = 0 OR @ks_gr3 = 1), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;

-- colonna Abilitato
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c1 = 0, 'ALTER TABLE bannerv2 ADD COLUMN Abilitato tinyint(1) NOT NULL DEFAULT 1', 'SELECT ''Abilitato: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonna DataInizio
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c2 = 0, 'ALTER TABLE bannerv2 ADD COLUMN DataInizio date NULL', 'SELECT ''DataInizio: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonna DataFine
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c3 = 0, 'ALTER TABLE bannerv2 ADD COLUMN DataFine date NULL', 'SELECT ''DataFine: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonna ImmagineMobile
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c4 = 0, 'ALTER TABLE bannerv2 ADD COLUMN ImmagineMobile varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'SELECT ''ImmagineMobile: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c4 = 1 AND @ks_t4 = 0, 'ALTER TABLE bannerv2 MODIFY COLUMN ImmagineMobile varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'SELECT ''ImmagineMobile: set di caratteri gia giusto'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonna Sottotitolo
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c5 = 0, 'ALTER TABLE bannerv2 ADD COLUMN Sottotitolo varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'SELECT ''Sottotitolo: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c5 = 1 AND @ks_t5 = 0, 'ALTER TABLE bannerv2 MODIFY COLUMN Sottotitolo varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'SELECT ''Sottotitolo: set di caratteri gia giusto'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- colonna TestoPulsante
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c6 = 0, 'ALTER TABLE bannerv2 ADD COLUMN TestoPulsante varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'SELECT ''TestoPulsante: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c6 = 1 AND @ks_t6 = 0, 'ALTER TABLE bannerv2 MODIFY COLUMN TestoPulsante varchar(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'SELECT ''TestoPulsante: set di caratteri gia giusto'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- tabella dei click
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_tclick = 0, 'CREATE TABLE bannerv2_click (BannerId int NOT NULL, Giorno date NOT NULL, Click int NOT NULL DEFAULT 0, PRIMARY KEY (BannerId, Giorno)) ENGINE=InnoDB', 'SELECT ''bannerv2_click: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- viste
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vbannersito AS SELECT b.ID AS ID, b.AziendeId AS AziendeId, b.Posizione AS Posizione, COALESCE(b.Ordinamento, 0) AS Ordinamento, b.Descrizione AS Descrizione, b.Immagine AS Immagine, b.ImmagineMobile AS ImmagineMobile, b.Sottotitolo AS Sottotitolo, b.TestoPulsante AS TestoPulsante, b.Link AS Link, b.Target AS Target, b.Abilitato AS Abilitato, b.DataInizio AS DataInizio, b.DataFine AS DataFine, CASE WHEN b.Abilitato = 0 THEN ''disabilitato'' WHEN b.DataFine IS NOT NULL AND (b.DataFine < CURDATE() OR (b.DataInizio IS NOT NULL AND b.DataFine < b.DataInizio)) THEN ''scaduto'' WHEN b.DataInizio IS NOT NULL AND b.DataInizio > CURDATE() THEN ''programmato'' ELSE ''attivo'' END AS Stato, CASE WHEN b.Abilitato <> 0 AND (b.DataInizio IS NULL OR b.DataInizio <= CURDATE()) AND (b.DataFine IS NULL OR (b.DataFine >= CURDATE() AND (b.DataInizio IS NULL OR b.DataFine >= b.DataInizio))) THEN 1 ELSE 0 END AS Visibile FROM bannerv2 b', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'CREATE OR REPLACE VIEW vbannersitoclick AS SELECT b.ID AS BannerId, COALESCE(SUM(CASE WHEN c.Giorno BETWEEN CURDATE() - INTERVAL 6 DAY AND CURDATE() THEN c.Click ELSE 0 END), 0) AS Click7, COALESCE(SUM(CASE WHEN c.Giorno BETWEEN CURDATE() - INTERVAL 29 DAY AND CURDATE() THEN c.Click ELSE 0 END), 0) AS Click30, COALESCE(SUM(c.Click), 0) AS ClickTotale FROM bannerv2 b LEFT JOIN bannerv2_click c ON c.BannerId = b.ID GROUP BY b.ID', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- controllo finale
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_g5 = 1 AND @ks_g6 = 1 AND @ks_t4 = 1 AND @ks_t5 = 1 AND @ks_t6 = 1 AND @ks_gclick = 1 AND @ks_gv1 = 1 AND @ks_gv2 = 1, 'BANNER_UNICO_DB_FORWARD_OK', 'STOP: schema non completo') AS Esito,
       (SELECT COUNT(*) FROM bannerv2) AS Banner, (SELECT COUNT(*) FROM vbannersito WHERE Visibile = 1) AS BannerVisibili;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261221_BANNER_UNICO_DB_1A_routine.sql

```sql
-- BANNER-UNICO-DB-1A (routine): NewBannerSito, ModBannerSito, BannerSitoClick e le loro righe in sysparametristored.
-- Nessuna istruzione USE, nessun DEFINER (il proprietario e chi esegue). Da eseguire DOPO il forward. Ripetibile.
-- MySQL non accetta CREATE PROCEDURE e DROP PROCEDURE dentro PREPARE (errore 1295): queste istruzioni sono protette dalla sessione,
-- che il controllo qui sotto mette in SOLA LETTURA quando database, account o precondizioni non sono quelli attesi. Tenere comunque
-- attivo "Halt on error". Le routine NewbannerV2, ModbannerV2 e DelbannerV2 NON vengono toccate. Esito atteso: BANNER_UNICO_DB_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 9 AND @ks_reg = 1 AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_g5 = 1 AND @ks_g6 = 1 AND @ks_t4 = 1 AND @ks_t5 = 1 AND @ks_t6 = 1 AND @ks_gclick = 1 AND @ks_gv1 = 1 AND @ks_gv2 = 1 AND (@ks_r1 = 0 OR @ks_gr1 = 1) AND (@ks_r2 = 0 OR @ks_gr2 = 1) AND (@ks_r3 = 0 OR @ks_gr3 = 1), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- sql_mode delle routine: fissata qui, uguale su ogni database (testo troppo lungo o data non valida = errore, mai troncamento)
SET @ks_sql_mode_prima = @@SESSION.sql_mode;
SET SESSION sql_mode = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION';

DROP PROCEDURE IF EXISTS NewBannerSito;
DROP PROCEDURE IF EXISTS ModBannerSito;
DROP PROCEDURE IF EXISTS BannerSitoClick;
DELIMITER $$
CREATE PROCEDURE NewBannerSito(IN parAziendeId double, IN parPosizione double, IN parOrdinamento double, IN parDescrizione varchar(300) CHARACTER SET utf8mb4, IN parImmagine varchar(300) CHARACTER SET utf8mb4, IN parLink varchar(300) CHARACTER SET utf8mb4, IN parTarget varchar(300) CHARACTER SET utf8mb4, IN parAbilitato double, IN parDataInizio date, IN parDataFine date, IN parImmagineMobile varchar(300) CHARACTER SET utf8mb4, IN parSottotitolo varchar(300) CHARACTER SET utf8mb4, IN parTestoPulsante varchar(60) CHARACTER SET utf8mb4, OUT parRetVal int)
BEGIN
  INSERT INTO bannerv2 SET AziendeId = parAziendeId, Posizione = parPosizione, Ordinamento = parOrdinamento, Descrizione = parDescrizione, Immagine = parImmagine, Link = parLink, Target = parTarget, Abilitato = IF(COALESCE(parAbilitato, 1) = 0, 0, 1), DataInizio = parDataInizio, DataFine = parDataFine, ImmagineMobile = NULLIF(TRIM(parImmagineMobile), ''), Sottotitolo = NULLIF(TRIM(parSottotitolo), ''), TestoPulsante = NULLIF(TRIM(parTestoPulsante), '');
  SET parRetVal = LAST_INSERT_ID();
  DELETE FROM bannerv2_click WHERE BannerId = parRetVal;
END$$
CREATE PROCEDURE ModBannerSito(IN parAziendeId double, IN parPosizione double, IN parOrdinamento double, IN parDescrizione varchar(300) CHARACTER SET utf8mb4, IN parImmagine varchar(300) CHARACTER SET utf8mb4, IN parLink varchar(300) CHARACTER SET utf8mb4, IN parTarget varchar(300) CHARACTER SET utf8mb4, IN parAbilitato double, IN parDataInizio date, IN parDataFine date, IN parImmagineMobile varchar(300) CHARACTER SET utf8mb4, IN parSottotitolo varchar(300) CHARACTER SET utf8mb4, IN parTestoPulsante varchar(60) CHARACTER SET utf8mb4, IN parId double, OUT parRetVal int)
BEGIN
  DELETE FROM bannerv2_click WHERE BannerId = parId AND EXISTS (SELECT 1 FROM bannerv2 b WHERE b.ID = parId AND NOT (b.AziendeId <=> parAziendeId));
  UPDATE bannerv2 SET AziendeId = parAziendeId, Posizione = parPosizione, Ordinamento = parOrdinamento, Descrizione = parDescrizione, Immagine = parImmagine, Link = parLink, Target = parTarget, Abilitato = IF(COALESCE(parAbilitato, 1) = 0, 0, 1), DataInizio = parDataInizio, DataFine = parDataFine, ImmagineMobile = NULLIF(TRIM(parImmagineMobile), ''), Sottotitolo = NULLIF(TRIM(parSottotitolo), ''), TestoPulsante = NULLIF(TRIM(parTestoPulsante), '') WHERE ID = parId;
  SET parRetVal = parId;
END$$
CREATE PROCEDURE BannerSitoClick(IN parId int, IN parAziendeId int)
BEGIN
  INSERT INTO bannerv2_click (BannerId, Giorno, Click) SELECT v.ID, CURDATE(), 1 FROM vbannersito v WHERE v.ID = parId AND v.AziendeId = parAziendeId AND parAziendeId > 0 AND v.Visibile = 1 ON DUPLICATE KEY UPDATE Click = bannerv2_click.Click + 1;
END$$
DELIMITER ;
SET SESSION sql_mode = @ks_sql_mode_prima;

-- registro del gestionale: stesse regole di AggiornaDb (tipo, cifre della lunghezza oppure -1, direzione), nell'ordine dei parametri
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'DELETE FROM sysparametristored WHERE NomeStore IN (''NewBannerSito'', ''ModBannerSito'')', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'INSERT INTO sysparametristored (NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) SELECT p.SPECIFIC_NAME, p.PARAMETER_NAME, p.DATA_TYPE, IF(LOCATE(''('', p.DTD_IDENTIFIER) > 0, CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(p.DTD_IDENTIFIER, ''('', -1), '')'', 1) AS DECIMAL(15,3)), -1), p.PARAMETER_MODE FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.ROUTINE_TYPE = ''PROCEDURE'' AND p.SPECIFIC_NAME = ''NewBannerSito'' ORDER BY p.ORDINAL_POSITION', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(1 = 1, 'INSERT INTO sysparametristored (NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) SELECT p.SPECIFIC_NAME, p.PARAMETER_NAME, p.DATA_TYPE, IF(LOCATE(''('', p.DTD_IDENTIFIER) > 0, CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(p.DTD_IDENTIFIER, ''('', -1), '')'', 1) AS DECIMAL(15,3)), -1), p.PARAMETER_MODE FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.ROUTINE_TYPE = ''PROCEDURE'' AND p.SPECIFIC_NAME = ''ModBannerSito'' ORDER BY p.ORDINAL_POSITION', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- controllo finale: firma delle routine e registro confrontati con il contratto
SET @ks_sig1 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', IF(DATA_TYPE IN ('int', 'double'), DATA_TYPE, DTD_IDENTIFIER)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME = 'NewBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar(300),IN parImmagine varchar(300),IN parLink varchar(300),IN parTarget varchar(300),IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar(300),IN parSottotitolo varchar(300),IN parTestoPulsante varchar(60),OUT parRetVal int', 1, 0);
SET @ks_sig2 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', IF(DATA_TYPE IN ('int', 'double'), DATA_TYPE, DTD_IDENTIFIER)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME = 'ModBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar(300),IN parImmagine varchar(300),IN parLink varchar(300),IN parTarget varchar(300),IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar(300),IN parSottotitolo varchar(300),IN parTestoPulsante varchar(60),IN parId double,OUT parRetVal int', 1, 0);
SET @ks_sig3 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', IF(DATA_TYPE IN ('int', 'double'), DATA_TYPE, DTD_IDENTIFIER)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME = 'BannerSitoClick'), '') = 'IN parId int,IN parAziendeId int', 1, 0);
SET @ks_regok1 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(Direzione, ' ', NomeParametro, ' ', Tipo) ORDER BY id SEPARATOR ',') FROM sysparametristored WHERE NomeStore = 'NewBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar,IN parImmagine varchar,IN parLink varchar,IN parTarget varchar,IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar,IN parSottotitolo varchar,IN parTestoPulsante varchar,OUT parRetVal int', 1, 0);
SET @ks_regok2 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(Direzione, ' ', NomeParametro, ' ', Tipo) ORDER BY id SEPARATOR ',') FROM sysparametristored WHERE NomeStore = 'ModBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar,IN parImmagine varchar,IN parLink varchar,IN parTarget varchar,IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar,IN parSottotitolo varchar,IN parTestoPulsante varchar,IN parId double,OUT parRetVal int', 1, 0);
SET @ks_parcs = IF((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME IN ('NewBannerSito', 'ModBannerSito') AND DATA_TYPE = 'varchar' AND CHARACTER_SET_NAME = 'utf8mb4') = 14, 1, 0);
SET @ks_modeok = IF((SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick') AND SQL_MODE = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION') = 3, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_sig1 = 1 AND @ks_sig2 = 1 AND @ks_sig3 = 1 AND @ks_regok1 = 1 AND @ks_regok2 = 1 AND @ks_modeok = 1 AND @ks_parcs = 1, 'BANNER_UNICO_DB_ROUTINE_OK', 'STOP: firma, registro o sql_mode diversi dal contratto') AS Esito,
       @ks_sig1 AS FirmaNew, @ks_sig2 AS FirmaMod, @ks_sig3 AS FirmaClick, @ks_regok1 AS RegistroNew, @ks_regok2 AS RegistroMod, @ks_modeok AS SqlModeOk, @ks_parcs AS ParametriUtf8mb4;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261221_BANNER_UNICO_DB_1A_verify.sql

```sql
-- BANNER-UNICO-DB-1A (verify, SOLA LETTURA). Esito atteso: BANNER_UNICO_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_t6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_0900_ai_ci');
SET @ks_m6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_sig1 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', IF(DATA_TYPE IN ('int', 'double'), DATA_TYPE, DTD_IDENTIFIER)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME = 'NewBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar(300),IN parImmagine varchar(300),IN parLink varchar(300),IN parTarget varchar(300),IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar(300),IN parSottotitolo varchar(300),IN parTestoPulsante varchar(60),OUT parRetVal int', 1, 0);
SET @ks_sig2 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', IF(DATA_TYPE IN ('int', 'double'), DATA_TYPE, DTD_IDENTIFIER)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME = 'ModBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar(300),IN parImmagine varchar(300),IN parLink varchar(300),IN parTarget varchar(300),IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar(300),IN parSottotitolo varchar(300),IN parTestoPulsante varchar(60),IN parId double,OUT parRetVal int', 1, 0);
SET @ks_sig3 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', IF(DATA_TYPE IN ('int', 'double'), DATA_TYPE, DTD_IDENTIFIER)) ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME = 'BannerSitoClick'), '') = 'IN parId int,IN parAziendeId int', 1, 0);
SET @ks_regok1 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(Direzione, ' ', NomeParametro, ' ', Tipo) ORDER BY id SEPARATOR ',') FROM sysparametristored WHERE NomeStore = 'NewBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar,IN parImmagine varchar,IN parLink varchar,IN parTarget varchar,IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar,IN parSottotitolo varchar,IN parTestoPulsante varchar,OUT parRetVal int', 1, 0);
SET @ks_regok2 = IF(COALESCE((SELECT GROUP_CONCAT(CONCAT(Direzione, ' ', NomeParametro, ' ', Tipo) ORDER BY id SEPARATOR ',') FROM sysparametristored WHERE NomeStore = 'ModBannerSito'), '') = 'IN parAziendeId double,IN parPosizione double,IN parOrdinamento double,IN parDescrizione varchar,IN parImmagine varchar,IN parLink varchar,IN parTarget varchar,IN parAbilitato double,IN parDataInizio date,IN parDataFine date,IN parImmagineMobile varchar,IN parSottotitolo varchar,IN parTestoPulsante varchar,IN parId double,OUT parRetVal int', 1, 0);
SET @ks_parcs = IF((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND SPECIFIC_NAME IN ('NewBannerSito', 'ModBannerSito') AND DATA_TYPE = 'varchar' AND CHARACTER_SET_NAME = 'utf8mb4') = 14, 1, 0);
SET @ks_modeok = IF((SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick') AND SQL_MODE = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION') = 3, 1, 0);
SELECT CONCAT(@ks_g1, @ks_g2, @ks_g3, @ks_g4, @ks_g5, @ks_g6) AS Colonne_111111, @ks_gclick AS TabellaClick_su_1, CONCAT(@ks_gv1, @ks_gv2) AS Viste_11,
       CONCAT(@ks_sig1, @ks_sig2, @ks_sig3) AS FirmeRoutine_111, CONCAT(@ks_regok1, @ks_regok2) AS Registro_11, @ks_modeok AS SqlMode_su_1, CONCAT(@ks_t4, @ks_t5, @ks_t6) AS TestiUtf8mb4_111, @ks_parcs AS ParametriUtf8mb4_su_1,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewbannerV2', 'ModbannerV2', 'DelbannerV2')) AS RoutineVecchie_su_3;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_g1 = 1 AND @ks_g2 = 1 AND @ks_g3 = 1 AND @ks_g4 = 1 AND @ks_g5 = 1 AND @ks_g6 = 1 AND @ks_t4 = 1 AND @ks_t5 = 1 AND @ks_t6 = 1 AND @ks_gclick = 1 AND @ks_gv1 = 1 AND @ks_gv2 = 1 AND @ks_sig1 = 1 AND @ks_sig2 = 1 AND @ks_sig3 = 1 AND @ks_regok1 = 1 AND @ks_regok2 = 1 AND @ks_modeok = 1 AND @ks_parcs = 1
          AND (SELECT COUNT(*) FROM bannerv2) = (SELECT COUNT(*) FROM vbannersito) AND (SELECT COUNT(*) FROM bannerv2) = (SELECT COUNT(*) FROM vbannersitoclick),
          'BANNER_UNICO_DB_VERIFY_OK', 'STOP: schema, routine o registro non completi') AS Esito;
SELECT AziendeId, Posizione, Stato, COUNT(*) AS Banner FROM vbannersito GROUP BY AziendeId, Posizione, Stato ORDER BY AziendeId, Posizione, Stato;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261221_BANNER_UNICO_DB_1A_rollback.sql

```sql
-- BANNER-UNICO-DB-1A (rollback). Toglie routine nuove, righe del registro, viste, tabella dei click e le sei colonne: i click e i valori
-- delle colonne nuove si PERDONO. Senza la vista il sito legge come prima e IGNORA Abilitato e le date: i banner disabilitati, scaduti o
-- programmati di posizione 3 tornano visibili (lo script li conta prima). Serve la conferma, eseguita prima nella stessa sessione:
--   SET @KeepStoreConfirmBannerUnicoRollback = 1;
-- Esito atteso: BANNER_UNICO_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: nessuna istruzione successiva puo scrivere, anche se lo strumento prosegue dopo l'errore.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(@ks_gv1 = 1, 'SELECT COUNT(*) AS BannerPosizione3CheTornerannoVisibili FROM vbannersito WHERE Posizione = 3 AND Visibile = 0', 'SELECT 0 AS BannerPosizione3CheTornerannoVisibili');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

DROP PROCEDURE IF EXISTS NewBannerSito;
DROP PROCEDURE IF EXISTS ModBannerSito;
DROP PROCEDURE IF EXISTS BannerSitoClick;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_reg = 1, 'DELETE FROM sysparametristored WHERE NomeStore IN (''NewBannerSito'', ''ModBannerSito'', ''BannerSitoClick'')', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_gv2 = 1, 'DROP VIEW vbannersitoclick', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_gv1 = 1, 'DROP VIEW vbannersito', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_gclick = 1, 'DROP TABLE bannerv2_click', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_g1 = 1, 'ALTER TABLE bannerv2 DROP COLUMN Abilitato', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_g2 = 1, 'ALTER TABLE bannerv2 DROP COLUMN DataInizio', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_g3 = 1, 'ALTER TABLE bannerv2 DROP COLUMN DataFine', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_g4 = 1, 'ALTER TABLE bannerv2 DROP COLUMN ImmagineMobile', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_g5 = 1, 'ALTER TABLE bannerv2 DROP COLUMN Sottotitolo', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1, IF(@ks_g6 = 1, 'ALTER TABLE bannerv2 DROP COLUMN TestoPulsante', 'SELECT ''-'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE', 'ALTER', 'DROP', 'CREATE VIEW', 'CREATE ROUTINE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ID' AND COLUMN_KEY = 'PRI' AND DATA_TYPE = 'int');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato');
SET @ks_g1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Abilitato' AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '1');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio');
SET @ks_g2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataInizio' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine');
SET @ks_g3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'DataFine' AND COLUMN_TYPE = 'date' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile');
SET @ks_g4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'ImmagineMobile' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo');
SET @ks_g5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'Sottotitolo' AND COLUMN_TYPE = 'varchar(300)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_c6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante');
SET @ks_g6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2' AND COLUMN_NAME = 'TestoPulsante' AND COLUMN_TYPE = 'varchar(60)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL);
SET @ks_tclick = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click');
SET @ks_gclick = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND TABLE_TYPE = 'BASE TABLE') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2_click' AND ((COLUMN_NAME = 'BannerId' AND COLUMN_TYPE = 'int' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Giorno' AND COLUMN_TYPE = 'date' AND COLUMN_KEY = 'PRI') OR (COLUMN_NAME = 'Click' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'))) = 3, 1, 0);
SET @ks_v1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito');
SET @ks_gv1 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersito' AND TABLE_TYPE = 'VIEW');
SET @ks_v2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick');
SET @ks_gv2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vbannersitoclick' AND TABLE_TYPE = 'VIEW');
SET @ks_reg = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored' AND COLUMN_NAME = 'NomeStore');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito');
SET @ks_gr1 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito');
SET @ks_gr2 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'ModBannerSito' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick');
SET @ks_gr3 = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'BannerSitoClick' AND ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmBannerUnicoRollback, 0) = 1 AND @ks_c1 + @ks_c2 + @ks_c3 + @ks_c4 + @ks_c5 + @ks_c6 + @ks_tclick + @ks_v1 + @ks_v2 + @ks_r1 + @ks_r2 + @ks_r3 = 0, 'BANNER_UNICO_DB_ROLLBACK_OK', 'STOP: conferma mancante oppure restano oggetti') AS Esito;
SET @KeepStoreConfirmBannerUnicoRollback = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```


# Script `BANNER-UNICO-DATI-ZERO-1A`: tabella dei banner vuota, per ripartire da zero

Richiesta del PO del 21/12/2026: «Prepara lo script per pulire i campi nella tabella, così parto tutto ex-novo» (prima: «posso fare tutto da zero senza problemi, non preoccuparti di salvare»). Dopo la pubblicazione del sito i banner vecchi, senza più il file dell'immagine, uscivano con l'immagine neutra: questi tre blocchi li tolgono tutti.

**Che cosa fa.** Cancella tutte le righe di `bannerv2` (azienda 1 e azienda 2, tutte le posizioni, anche quelle spente) e tutti i click di `bannerv2_click`. Tabelle, colonne, viste e routine restano come sono; nessuna copia (decisione del PO). Gli ID dei banner nuovi proseguono dal numero attuale: per il sito e il gestionale non cambia nulla. Le tabelle `slideshows` non si toccano.

**Come si esegue** (su `taikun`, collegati come `ks_taikun`, un blocco alla volta, con «Halt on error» di SQLyog acceso):
1. **conteggio**: annotare `BannerDaCancellare`; deve dare `DatabaseOk = 1`, `AccountOk = 1`, `PrivilegioDelete = 1` e `AziendaSconosciuta = 0` (se no, fermarsi e chiedere).
2. **dati**: nelle due righe della conferma scrivere `CANCELLA_TUTTI_I_BANNER` fra gli apici e il numero annotato al posto di `0`, poi eseguire. Senza la parola esatta, con un numero diverso dai banner presenti o su un altro database o account, non cancella nulla. Esito `BANNER_UNICO_DATI_ZERO_OK`.
3. **verify**: esito `BANNER_UNICO_DATI_ZERO_VERIFY_OK`.

**Dopo.** La HOME resta senza slide finché non si carica un banner nuovo. I banner nuovi si caricano con la maschera nuova (KeepStoreRepo#17): la vecchia `frmBannerV2` con l'elenco vuoto può dare errore. Le copie leggere in `Public/assets/images/banner/light/` sul server restano (si possono cancellare a mano: il gestionale le rifà).

## 20261221_BANNER_UNICO_DATI_ZERO_1A_conteggio.sql

```sql
-- BANNER-UNICO-DATI-ZERO-1A (conteggio, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Mostra che cosa cancellerebbe il blocco dati. Esito atteso: DatabaseOk = 1, AccountOk = 1, PrivilegioDelete = 1, AziendaSconosciuta = 0.
-- Annotare BannerDaCancellare: il blocco dati lo chiede come conferma.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SELECT b.AziendeId, COALESCE(a.RagioneSociale, '-') AS Azienda, b.Posizione, COUNT(*) AS Banner, SUM(b.Abilitato = 1) AS Accesi
  FROM bannerv2 b LEFT JOIN aziende a ON a.id = b.AziendeId
 GROUP BY b.AziendeId, a.RagioneSociale, b.Posizione ORDER BY b.AziendeId, b.Posizione;
SELECT (SELECT COUNT(*) FROM bannerv2) AS BannerDaCancellare,
       (SELECT COUNT(*) FROM bannerv2_click) AS ClickDaCancellare,
       (SELECT COUNT(*) FROM bannerv2 b LEFT JOIN aziende a ON a.id = b.AziendeId WHERE a.id IS NULL) AS AziendaSconosciuta,
       IF((SELECT COUNT(*) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee
                                 UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()
                                 UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.TABLE_PRIVILEGES WHERE GRANTEE = @ks_grantee AND TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bannerv2') p
           WHERE p.PRIVILEGE_TYPE = 'DELETE') > 0, 1, 0) AS PrivilegioDelete;
SET @ks_s = NULL;
SET @ks_grantee = NULL;
```

## 20261221_BANNER_UNICO_DATI_ZERO_1A_dati.sql

```sql
-- BANNER-UNICO-DATI-ZERO-1A (dati). Cancella TUTTI i banner di bannerv2 (tutte le aziende, tutte le posizioni, anche spenti) e tutti i loro click
-- (bannerv2_click). Nessuna copia: il PO ha deciso di ripartire da zero. Prima eseguire il blocco conteggio. Esito atteso: BANNER_UNICO_DATI_ZERO_OK.
-- Tabelle, viste e routine restano. Se il blocco si ferma a meta (click gia cancellati, banner no) basta rieseguirlo con la conferma.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- CONFERMA (obbligatoria): fra gli apici scrivere CANCELLA_TUTTI_I_BANNER e al posto di 0 il numero BannerDaCancellare appena letto dal blocco
-- conteggio. Se il numero di banner nel frattempo cambia, il blocco non cancella nulla. Alla fine il blocco azzera la conferma.
SET @KeepStoreConfirmBannerZero = '';
SET @KeepStoreBannerDaCancellare = 0;
SET @ks_ok = IF(CAST(COALESCE(@KeepStoreConfirmBannerZero, '') AS BINARY) = CAST('CANCELLA_TUTTI_I_BANNER' AS BINARY) AND @KeepStoreBannerDaCancellare = (SELECT COUNT(*) FROM bannerv2), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ok = 1, 'DELETE FROM bannerv2_click WHERE BannerId > 0', 'SELECT ''CONFERMA_MANCANTE_NESSUNA_RIGA_CANCELLATA'' AS Esito'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ok = 1, 'DELETE FROM bannerv2 WHERE ID > 0', 'SELECT ''CONFERMA_MANCANTE_NESSUNA_RIGA_CANCELLATA'' AS Esito'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @KeepStoreConfirmBannerZero = NULL;
SET @KeepStoreBannerDaCancellare = NULL;
SET @ks_ok = NULL;
SET @ks_s = NULL;
SELECT IF((SELECT COUNT(*) FROM bannerv2) = 0 AND (SELECT COUNT(*) FROM bannerv2_click) = 0, 'BANNER_UNICO_DATI_ZERO_OK', 'STOP: banner o click rimasti, leggere il messaggio sopra') AS Esito,
       (SELECT COUNT(*) FROM bannerv2) AS BannerRimasti, (SELECT COUNT(*) FROM bannerv2_click) AS ClickRimasti;
```

## 20261221_BANNER_UNICO_DATI_ZERO_1A_verify.sql

```sql
-- BANNER-UNICO-DATI-ZERO-1A (verify, SOLA LETTURA). Esito atteso: BANNER_UNICO_DATI_ZERO_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM bannerv2) AS Banner, (SELECT COUNT(*) FROM bannerv2_click) AS Click,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vbannersito', 'vbannersitoclick')) AS Viste_su_2,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick')) AS Routine_su_3,
       IF((SELECT COUNT(*) FROM bannerv2) = 0 AND (SELECT COUNT(*) FROM bannerv2_click) = 0
          AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vbannersito', 'vbannersitoclick')) = 2
          AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewBannerSito', 'ModBannerSito', 'BannerSitoClick')) = 3,
          'BANNER_UNICO_DATI_ZERO_VERIFY_OK', 'STOP: controllare') AS Esito;
SET @ks_s = NULL;
```
