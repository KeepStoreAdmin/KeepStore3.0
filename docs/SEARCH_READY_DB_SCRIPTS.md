# Script `SITE-SEARCH-LEARNING-1A`: risultati pronti e registro delle ricerche del sito

Task `SITE-SEARCH-LEARNING-1A` (richiesta del PO del 16/12/2026: una ricerca che impara da sola, senza pannelli). Due tabelle nuove, nessuna tabella esistente cambia:

- `ks_ricerche_pronte`: per ogni frase cercata e listino, una riga con l'elenco degli articoli trovati e le sole chiavi testuali della pertinenza. La seconda ricerca della stessa frase legge questa riga invece di rifare la ricerca nel testo di tutti gli articoli (sul LAB 0,3 s in meno). La riga vale solo finche il catalogo non cambia: il sito confronta una firma di testi, abilitazioni, livelli e listini, ricalcolata al massimo ogni minuto. Prezzi, giacenze, offerte e listino restano letti dal vivo.
- `ks_ricerche`: registro compatto, una riga per azienda e frase con il numero di ricerche (una per sessione), gli articoli trovati l'ultima volta e le date. Niente frasi con «@». Si cancellano da sole le ricerche ferme da 180 giorni e i risultati pronti piu vecchi di 2 giorni. `query_string` non si tocca.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo. Gli altri database li allinea Enzo con il suo programma. L'utente del sito deve poter fare `SELECT`, `INSERT`, `UPDATE` e `DELETE` sulle due tabelle (lo stesso dei carrelli).

**Ordine:** preflight (sola lettura) -> forward -> verify. Ritorno indietro: rollback (chiede una conferma). Finche le tabelle non ci sono, il sito cerca come prima: nessun errore. Il sito si puo anche fermare senza toccare il database: `KeepStoreSearchReadyEnabled` = `false` in appSettings.

## 20261217_SITE_SEARCH_LEARNING_1A_preflight.sql

```sql
-- SITE-SEARCH-LEARNING-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Un solo testo per ogni database KeepStore; i soli valori da controllare sono i due parametri qui sotto.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e SEARCH_READY_PREFLIGHT_OK. Serve MySQL 8.0.4 o successivo (JSON_TABLE).

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80004, 1, 0);
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_ricerche_pronte', 'ks_ricerche')) AS TabelleGiaPresenti, @ks_ck_version AS VersioneOk,
       IF(@ks_ck_version = 1, 'SEARCH_READY_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261217_SITE_SEARCH_LEARNING_1A_forward.sql

```sql
-- SITE-SEARCH-LEARNING-1A (forward). Nessuna istruzione USE; un solo testo per ogni database; nessuna routine, nessun DEFINER. Ripetibile.
-- Crea due tabelle nuove (se mancano): ks_ricerche_pronte (risultati pronti della ricerca, una riga per frase e listino) e ks_ricerche
-- (registro compatto, una riga per azienda e frase). Nessuna tabella esistente cambia. Ogni istruzione che scrive ricontrolla database e account
-- al momento in cui parte. Esito atteso: SEARCH_READY_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80004, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_version = 1, 'CREATE TABLE IF NOT EXISTS ks_ricerche_pronte (Chiave char(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT ''Sha256_versione_listino_frase'', NListino int NOT NULL COMMENT ''Listino_del_calcolo'', Firma char(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT ''Firma_del_catalogo_al_calcolo'', Articoli int NOT NULL COMMENT ''Numero_articoli_trovati'', Risultati mediumtext CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT ''Elenco_json_id_e_chiavi_testuali'', DataCalcolo datetime NOT NULL COMMENT ''Data_del_calcolo'', PRIMARY KEY (Chiave), KEY ix_ks_ricerche_pronte_data (DataCalcolo)) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = ''Risultati_pronti_della_ricerca_del_sito''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SEARCH_READY_PRECONDITION'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_version = 1, 'CREATE TABLE IF NOT EXISTS ks_ricerche (AziendeId int NOT NULL COMMENT ''Id_azienda'', Chiave char(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT ''Sha256_della_frase'', Frase varchar(120) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL COMMENT ''Frase_cercata_in_minuscolo'', Conteggio int NOT NULL DEFAULT 0 COMMENT ''Ricerche_una_per_sessione'', UltimiRisultati int NOT NULL DEFAULT -1 COMMENT ''Articoli_trovati_ultima_volta_meno_uno_se_ignoto'', PrimaData datetime NOT NULL COMMENT ''Prima_ricerca'', UltimaData datetime NOT NULL COMMENT ''Ultima_ricerca'', PRIMARY KEY (AziendeId, Chiave), KEY ix_ks_ricerche_ultima (UltimaData)) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = ''Registro_compatto_delle_ricerche_del_sito''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SEARCH_READY_PRECONDITION'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_ricerche_pronte', 'ks_ricerche')) = 2, 'SEARCH_READY_FORWARD_OK', 'STOP: tabelle mancanti') AS Esito;
SET @ks_s = NULL;
```

## 20261217_SITE_SEARCH_LEARNING_1A_verify.sql

```sql
-- SITE-SEARCH-LEARNING-1A (verify, SOLA LETTURA). Solo struttura e conteggi, nessuna frase mostrata. Esito atteso: SEARCH_READY_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_cols = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche_pronte' AND COLUMN_NAME = 'Chiave' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche_pronte' AND COLUMN_NAME = 'NListino' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche_pronte' AND COLUMN_NAME = 'Firma' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche_pronte' AND COLUMN_NAME = 'Articoli' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche_pronte' AND COLUMN_NAME = 'Risultati' AND COLUMN_TYPE = 'mediumtext' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche_pronte' AND COLUMN_NAME = 'DataCalcolo' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'AziendeId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'Chiave' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'Frase' AND COLUMN_TYPE = 'varchar(120)' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'Conteggio' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'UltimiRisultati' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'PrimaData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'NO') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ricerche' AND COLUMN_NAME = 'UltimaData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'NO');
SET @ks_pk = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'ks_ricerche_pronte' AND INDEX_NAME = 'PRIMARY' AND COLUMN_NAME = 'Chiave') OR (TABLE_NAME = 'ks_ricerche' AND INDEX_NAME = 'PRIMARY' AND COLUMN_NAME IN ('AziendeId', 'Chiave'))));
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_ricerche_pronte', 'ks_ricerche')) AS Tabelle_su_2, @ks_cols AS Colonne_su_13, @ks_pk AS ChiaviPrimarie_su_3,
       IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_ricerche_pronte', 'ks_ricerche')) = 2 AND @ks_cols = 13 AND @ks_pk = 3, 'SEARCH_READY_VERIFY_OK', 'STOP: struttura diversa') AS Esito;
SET @ks_cols = NULL;
SET @ks_pk = NULL;
SET @ks_s = NULL;
```

## 20261217_SITE_SEARCH_LEARNING_1A_rollback.sql

```sql
-- SITE-SEARCH-LEARNING-1A (rollback). Cancella le due tabelle: il sito torna da solo alla ricerca di sempre (nessun errore) e il registro delle
-- ricerche si perde. Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmDropSearchReady = 1; la conferma vale una volta sola.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmDropSearchReady, 0);
SET @KeepStoreConfirmDropSearchReady = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1, 'DROP TABLE IF EXISTS ks_ricerche_pronte', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SEARCH_READY_NESSUNA_CONFERMA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1, 'DROP TABLE IF EXISTS ks_ricerche', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SEARCH_READY_NESSUNA_CONFERMA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_conferma = NULL;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_ricerche_pronte', 'ks_ricerche')) = 0, 'SEARCH_READY_ROLLBACK_OK', 'STOP: tabelle ancora presenti') AS Esito;
SET @ks_s = NULL;
```
