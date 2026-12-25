# Script `SITE-CONTROL-PANEL-1A`: il colore del negozio nel database

Richiesta del PO del 25/12/2026: il colore del sito si sceglie dal gestionale. Una sola colonna nuova, nella tabella `aziende_ecommerce` che esiste dal 20/12/2026 ([script](AZIENDE_ECOMMERCE_DB_SCRIPTS.md)).

| Campo | Tipo | Predefinito | NULL | Significato |
| --- | --- | --- | --- | --- |
| `ColoreAccento` | `varchar(7)`, ultima colonna | NULL | si | colore di pulsanti, menu e collegamenti: cancelletto e sei cifre, per esempio `#1F5FA8`. NULL = non scelto |

**Ordine con cui il sito sceglie il colore:** database, poi `appSettings.config` del server, poi il foglio `tenant-accent.css`. Un colore non valido vale come assente. Dopo il salvataggio il sito cambia in circa 2 minuti, senza riavvii.

**Quando eseguirli.** In qualunque momento, prima o dopo la pubblicazione del sito: senza la colonna il sito resta com'e oggi, con la colonna vuota anche. Ordine: `preflight`, `forward`, `verify`; `dati` solo per scegliere un colore prima che ci sia la schermata del gestionale. Solo su `taikun`, collegati come `ks_taikun`, con «Halt on error» attivo. Gli altri database li allinea Enzo: la colonna arriva vuota, nella stessa posizione, e i loro colori restano quelli di oggi.

**Script del 20/12/2026.** Dopo il `forward` la tabella ha sei colonne e quegli script si fermano da soli («tabella DIVERSA»): e voluto, cosi il loro rollback non puo cancellare i colori. Per cambiare `EcommerceAbilitato` si usa lo script `dati` qui sotto.

Prova: `Tools/Test-PannelloSito.ps1` (MySQL privato e temporaneo, mai il LAB condiviso).

## 20261225_SITE_CONTROL_PANEL_1A_preflight.sql

```sql
-- SITE-CONTROL-PANEL-1A, colonna aziende_ecommerce.ColoreAccento (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e PANNELLO_SITO_PREFLIGHT_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SET @ks_s = IF(@ks_stato = 6, 'SELECT COUNT(*), COALESCE(SUM(ColoreAccento IS NOT NULL), 0), COALESCE(SUM(ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')), 0) INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', IF(@ks_stato = 5, 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'SELECT', 'INSERT', 'UPDATE'));
SELECT @ks_stato AS Struttura, @ks_righe AS Righe, @ks_colori AS ColoriSalvati, IF(@ks_priv = 4, 1, 0) AS PrivilegiOk,
       IF(@ks_stato = 5, 'colonna da aggiungere', IF(@ks_stato = 6, 'gia aggiunta', 'tabella aziende_ecommerce assente o DIVERSA: non procedere, avvisare Claude')) AS Colonna,
       IF(@ks_stato IN (5, 6) AND @ks_priv = 4, 'PANNELLO_SITO_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT id, RagioneSociale, URL1 FROM aziende ORDER BY id;
SET @ks_s = IF(@ks_stato = 6, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.ColoreAccento, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', IF(@ks_stato = 5, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente o diversa'' AS Righe'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_colori = NULL;
SET @ks_sbagliati = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
```

## 20261225_SITE_CONTROL_PANEL_1A_forward.sql

```sql
-- SITE-CONTROL-PANEL-1A, colonna aziende_ecommerce.ColoreAccento (forward). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Aggiunge la colonna vuota in fondo alla tabella. Se c'e gia non fa nulla; se la tabella e diversa si ferma. Esito atteso: PANNELLO_SITO_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'SELECT'));
SET @ks_pre = IF(@ks_priv = 2 AND @ks_stato IN (5, 6), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TABELLA_DIVERSA_O_PRIVILEGI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 5, 'ALTER TABLE aziende_ecommerce ADD COLUMN ColoreAccento VARCHAR(7) NULL DEFAULT NULL COMMENT ''Colore del negozio, cancelletto e sei cifre. NULL = non scelto''', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''ColoreAccento: gia presente, nessun cambio'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SET @ks_s = IF(@ks_stato = 6, 'SELECT COUNT(*), COALESCE(SUM(ColoreAccento IS NOT NULL), 0), COALESCE(SUM(ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')), 0) INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', IF(@ks_stato = 5, 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_stato AS Struttura, @ks_righe AS Righe, @ks_colori AS ColoriSalvati, IF(@ks_stato = 6, 'PANNELLO_SITO_FORWARD_OK', 'STOP: controllare') AS Esito;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_colori = NULL;
SET @ks_sbagliati = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
```

## 20261225_SITE_CONTROL_PANEL_1A_verify.sql

```sql
-- SITE-CONTROL-PANEL-1A, colonna aziende_ecommerce.ColoreAccento (verify, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: Struttura = 6, ColoriNonValidi = 0 e PANNELLO_SITO_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SET @ks_s = IF(@ks_stato = 6, 'SELECT COUNT(*), COALESCE(SUM(ColoreAccento IS NOT NULL), 0), COALESCE(SUM(ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')), 0) INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', IF(@ks_stato = 5, 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_stato AS Struttura, @ks_righe AS Righe, @ks_colori AS ColoriSalvati, @ks_sbagliati AS ColoriNonValidi, IF(@ks_stato = 6 AND @ks_sbagliati = 0, 'PANNELLO_SITO_VERIFY_OK', 'STOP: controllare') AS Esito;
SET @ks_s = IF(@ks_stato = 6, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.ColoreAccento, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', IF(@ks_stato = 5, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente o diversa'' AS Righe'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_colori = NULL;
SET @ks_sbagliati = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
```

## 20261225_SITE_CONTROL_PANEL_1A_dati.sql

```sql
-- SITE-CONTROL-PANEL-1A, colonna aziende_ecommerce.ColoreAccento (dati: colore di UNA azienda). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Serve finche la schermata del gestionale non e pubblicata. Esito atteso: PANNELLO_SITO_DATI_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Prima si scrivono i tre valori: finche restano cosi lo script si ferma e non scrive nulla.
--   azienda: l'id mostrato dal preflight.   colore: cancelletto e sei cifre, per esempio '#1F5FA8'; '' = toglie il colore scelto.
--   ecommerce: '' = non si tocca; '1' o '0' serve solo se l'azienda non ha ancora una riga (1 = ha il sito, 0 = non ce l'ha).
SET @ks_azienda_id = 0;
SET @ks_colore = 'DA SCRIVERE';
SET @ks_ecommerce = '';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('INSERT', 'UPDATE', 'SELECT'));
SET @ks_idok = IF(CAST(COALESCE(@ks_azienda_id, '') AS CHAR) REGEXP '^[0-9]{1,9}$', 1, 0);
SET @ks_naz = IF(@ks_idok = 1, (SELECT COUNT(*) FROM aziende WHERE id = CAST(@ks_azienda_id AS UNSIGNED)), 0);
SET @ks_colok = IF(COALESCE(@ks_colore, 'x') = '' OR (CHAR_LENGTH(COALESCE(@ks_colore, '')) = 7 AND COALESCE(@ks_colore, '') REGEXP '^#[0-9A-Fa-f]{6}$'), 1, 0);
SET @ks_ecook = IF(CAST(COALESCE(@ks_ecommerce, 'x') AS CHAR) IN ('', '0', '1'), 1, 0);
SET @ks_riga = 0;
SET @ks_s = IF(@ks_stato = 6 AND @ks_idok = 1, 'SELECT COUNT(*) INTO @ks_riga FROM aziende_ecommerce WHERE AziendeId = CAST(@ks_azienda_id AS UNSIGNED)', 'SELECT 0 INTO @ks_riga');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT id, RagioneSociale, URL1, @ks_colore AS ColoreDaScrivere FROM aziende WHERE @ks_idok = 1 AND id = CAST(@ks_azienda_id AS UNSIGNED);
SELECT @ks_stato AS Struttura, IF(@ks_priv = 3, 1, 0) AS PrivilegiOk, @ks_naz AS AziendeConQuestoId, @ks_colok AS ColoreOk, @ks_riga AS RigaPresente, IF(@ks_ecook = 1 AND (@ks_riga = 1 OR CAST(@ks_ecommerce AS CHAR) <> ''), 1, 0) AS EcommerceOk;
SET @ks_pre = IF(@ks_stato = 6 AND @ks_priv = 3 AND @ks_naz = 1 AND @ks_colok = 1 AND @ks_ecook = 1 AND (@ks_riga = 1 OR CAST(@ks_ecommerce AS CHAR) <> ''), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PANNELLO_DATI_NON_VALIDI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_riga = 0, 'INSERT INTO aziende_ecommerce (AziendeId, EcommerceAbilitato, ColoreAccento) VALUES (CAST(@ks_azienda_id AS UNSIGNED), CAST(@ks_ecommerce AS UNSIGNED), NULLIF(UPPER(@ks_colore), ''''))', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''riga gia presente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_riga = 1, 'UPDATE aziende_ecommerce SET ColoreAccento = NULLIF(UPPER(@ks_colore), ''''), EcommerceAbilitato = IF(CAST(@ks_ecommerce AS CHAR) = '''', EcommerceAbilitato, CAST(@ks_ecommerce AS UNSIGNED)) WHERE AziendeId = CAST(@ks_azienda_id AS UNSIGNED)', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''riga creata ora'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ok = 0;
SET @ks_s = IF(@ks_pre = 1, 'SELECT COUNT(*) INTO @ks_ok FROM aziende_ecommerce WHERE AziendeId = CAST(@ks_azienda_id AS UNSIGNED) AND CAST(COALESCE(ColoreAccento, '''') AS BINARY) = CAST(UPPER(@ks_colore) AS BINARY)', 'SELECT 0 INTO @ks_ok');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(@ks_ok = 1, 'PANNELLO_SITO_DATI_OK', 'STOP: controllare') AS Esito;
SET @ks_s = IF(@ks_stato = 6, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.ColoreAccento, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', IF(@ks_stato = 5, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente o diversa'' AS Righe'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_colori = NULL;
SET @ks_sbagliati = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
SET @ks_azienda_id = NULL;
SET @ks_colore = NULL;
SET @ks_ecommerce = NULL;
SET @ks_idok = NULL;
SET @ks_naz = NULL;
SET @ks_colok = NULL;
SET @ks_ecook = NULL;
SET @ks_riga = NULL;
SET @ks_ok = NULL;
```

## 20261225_SITE_CONTROL_PANEL_1A_rollback.sql

```sql
-- SITE-CONTROL-PANEL-1A, colonna aziende_ecommerce.ColoreAccento (rollback). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Toglie SOLO la colonna del colore: la tabella e il valore EcommerceAbilitato restano. Il sito torna al colore scritto sul server o nel foglio.
-- Prima, nella stessa finestra: SET @KeepStoreConfirmPannelloRollback = 1;
-- Se ci sono colori salvati anche: SET @KeepStoreConfirmPannelloColori = <il numero ColoriCheSiPerderebbero>;   Esito atteso: PANNELLO_SITO_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SET @ks_s = IF(@ks_stato = 6, 'SELECT COUNT(*), COALESCE(SUM(ColoreAccento IS NOT NULL), 0), COALESCE(SUM(ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')), 0) INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', IF(@ks_stato = 5, 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_colori, @ks_sbagliati'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'SELECT'));
SELECT @ks_stato AS Struttura, @ks_colori AS ColoriCheSiPerderebbero, COALESCE(@KeepStoreConfirmPannelloRollback, 0) AS Conferma;
SET @ks_pre = IF(COALESCE(@KeepStoreConfirmPannelloRollback, 0) = 1 AND @ks_priv = 2 AND (@ks_stato = 5 OR (@ks_stato = 6 AND (@ks_colori = 0 OR CAST(COALESCE(@KeepStoreConfirmPannelloColori, -1) AS CHAR) = CAST(@ks_colori AS CHAR)))), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ROLLBACK_NON_CONFERMATO_O_TABELLA_DIVERSA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 6, 'ALTER TABLE aziende_ecommerce DROP COLUMN ColoreAccento', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''ColoreAccento: gia assente, nessun cambio'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento in coda, 0 = diversa o assente.
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%')
  OR (COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%')
  OR (COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'ColoreAccento' AND ORDINAL_POSITION = 6 AND COLUMN_TYPE = 'varchar(7)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, 0)), 0);
SELECT @ks_stato AS Struttura, IF(@ks_stato = 5 AND @ks_pre = 1, 'PANNELLO_SITO_ROLLBACK_OK', 'STOP: controllare') AS Esito;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_colori = NULL;
SET @ks_sbagliati = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
SET @KeepStoreConfirmPannelloRollback = NULL;
SET @KeepStoreConfirmPannelloColori = NULL;
```
