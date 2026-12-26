# Script `SITE-SALES-MODE-1A`: le impostazioni del sito nel database

Richieste del PO del 25/12/2026: il colore del sito e le regole per privati (B2C) e aziende (B2B) si scelgono dal gestionale. Tutto nella tabella `aziende_ecommerce`, che esiste dal 20/12/2026 ([script](AZIENDE_ECOMMERCE_DB_SCRIPTS.md)). Questo gruppo **sostituisce** quello di `SITE-CONTROL-PANEL-1A` (solo colore): funziona sia se quello e gia stato eseguito, sia se non lo e.

| Campo | Tipo | Predefinito | Significato |
| --- | --- | --- | --- |
| `ColoreAccento` | `varchar(7)` | NULL | colore del negozio, cancelletto e sei cifre. NULL = non scelto |
| `VenditaA` | `tinyint` | NULL | 1 solo privati, 2 privati e aziende, 3 solo aziende. NULL = come sempre: si registrano tutti, senza controlli nuovi |
| `PrezziSoloDopoAccesso` | `tinyint(1)`, non NULL | 0 | 1 = prezzi solo dopo l'accesso. Lo usa SITE-HIDDEN-PRICES-1A |
| `TestoPrezziNascosti` | `varchar(200)` | NULL | scritta al posto del prezzo. Lo usa SITE-HIDDEN-PRICES-1A |
| `ListinoNuovaAzienda` | `int` | NULL | listino di chi si registra come azienda o Pubblica Amministrazione. NULL = `aziende.ListinoUser` |
| `IvaNuovaAzienda` | `tinyint` | NULL | 1 prezzi senza IVA, 2 prezzi con IVA. NULL = `aziende.IvaTipo` |
| `OrdinaNuovaAzienda` | `tinyint` | NULL | 1 ordina subito, 0 solo dopo il vostro si nella scheda del cliente. NULL = `aziende.CanOrder` |

Listino del visitatore, listino del nuovo iscritto, IVA e permesso di ordinare dei **privati** restano dove sono, nella tabella `aziende` (`ListinoDefault`, `ListinoUser`, `IvaTipo`, `CanOrder`): una sola fonte. I clienti gia iscritti non cambiano mai.

**Quando eseguirli.** In qualunque momento, prima o dopo la pubblicazione del sito: finche non si sceglie nulla la registrazione resta com'e. Ordine: `preflight`, `forward`, `verify`; `dati` per scegliere prima che ci sia la schermata del gestionale. Solo su `taikun`, collegati come `ks_taikun`, con «Halt on error» attivo. Gli altri database li allinea Enzo: le colonne arrivano non scelte.

**Colore.** Il sito lo prende dal database, poi da `appSettings.config` del server, poi dal foglio `tenant-accent.css`; cambia in circa 2 minuti. Le regole di registrazione valgono dalla registrazione successiva.

**Script del 20/12/2026.** Dopo il `forward` quegli script si fermano da soli («tabella DIVERSA»): e voluto, cosi il loro rollback non puo cancellare le scelte.

**Colonne aggiunte dopo (26/12/2026).** Il recesso online aggiunge cinque colonne in coda ([script](RECESSO_DB_SCRIPTS.md)): `preflight`, `forward`, `verify` e `dati` funzionano lo stesso e non le toccano. Il `rollback` invece si ferma con «TABELLA_DIVERSA», e voluto: il recesso ha bisogno delle colonne del Pannello. Si puo fare solo dopo il rollback del recesso, che a sua volta e possibile solo senza recessi salvati. Per spegnere il recesso basta il suo script `dati` con `@ks_attivo = 0`.

Prova: `Tools/Test-PannelloSito.ps1` (MySQL privato e temporaneo, mai il LAB condiviso).

## 20261225_SITE_SALES_MODE_1A_preflight.sql

```sql
-- SITE-SALES-MODE-1A, impostazioni del sito in aziende_ecommerce (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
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
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa (anche con altre colonne dopo la dodicesima), 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol >= 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SET @ks_s = IF(@ks_stato = 12, 'SELECT COUNT(*), COALESCE(SUM(VenditaA IS NOT NULL OR PrezziSoloDopoAccesso <> 0 OR TestoPrezziNascosti IS NOT NULL OR ListinoNuovaAzienda IS NOT NULL OR IvaNuovaAzienda IS NOT NULL OR OrdinaNuovaAzienda IS NOT NULL), 0), COALESCE(SUM((ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')) OR COALESCE(VenditaA, 1) NOT IN (1, 2, 3) OR PrezziSoloDopoAccesso NOT IN (0, 1) OR COALESCE(ListinoNuovaAzienda, 1) < 1 OR COALESCE(IvaNuovaAzienda, 1) NOT IN (1, 2) OR COALESCE(OrdinaNuovaAzienda, 1) NOT IN (0, 1)), 0) INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', IF(@ks_stato IN (5, 6), 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'SELECT', 'INSERT', 'UPDATE'));
SELECT @ks_stato AS Struttura, @ks_righe AS Righe, @ks_scelte AS RigheConScelte, IF(@ks_priv = 4, 1, 0) AS PrivilegiOk,
       IF(@ks_stato = 5, 'sette colonne da aggiungere', IF(@ks_stato = 6, 'sei colonne da aggiungere', IF(@ks_stato = 12, 'gia completa', 'tabella aziende_ecommerce assente o DIVERSA: non procedere, avvisare Claude'))) AS Colonne,
       IF(@ks_stato IN (5, 6, 12) AND @ks_priv = 4, 'PANNELLO_SITO_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT id, RagioneSociale, URL1, ListinoDefault, ListinoUser, IvaTipo, CanOrder FROM aziende ORDER BY id;
SET @ks_s = IF(@ks_stato = 12, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.ColoreAccento, e.VenditaA, e.PrezziSoloDopoAccesso, e.TestoPrezziNascosti, e.ListinoNuovaAzienda, e.IvaNuovaAzienda, e.OrdinaNuovaAzienda, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', IF(@ks_stato IN (5, 6), 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente o diversa'' AS Righe'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_nuove = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_scelte = NULL;
SET @ks_sbagliate = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
```

## 20261225_SITE_SALES_MODE_1A_forward.sql

```sql
-- SITE-SALES-MODE-1A, impostazioni del sito in aziende_ecommerce (forward). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Aggiunge in fondo le colonne che mancano (sette, o sei se ColoreAccento c'e gia), tutte non scelte. Se ci sono gia non fa nulla; se la tabella e diversa si ferma.
-- Esito atteso: PANNELLO_SITO_FORWARD_OK.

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
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa (anche con altre colonne dopo la dodicesima), 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol >= 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'SELECT'));
SET @ks_pre = IF(@ks_priv = 2 AND @ks_stato IN (5, 6, 12), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TABELLA_DIVERSA_O_PRIVILEGI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 5, 'ALTER TABLE aziende_ecommerce ADD COLUMN ColoreAccento VARCHAR(7) NULL DEFAULT NULL COMMENT ''Colore del negozio, cancelletto e sei cifre. NULL = non scelto'', ADD COLUMN VenditaA TINYINT NULL DEFAULT NULL COMMENT ''1 solo privati, 2 privati e aziende, 3 solo aziende, NULL come sempre'', ADD COLUMN PrezziSoloDopoAccesso TINYINT(1) NOT NULL DEFAULT 0 COMMENT ''1 prezzi visibili solo dopo l accesso, 0 prezzi visibili a tutti'', ADD COLUMN TestoPrezziNascosti VARCHAR(200) NULL DEFAULT NULL COMMENT ''Scritta al posto del prezzo prima dell accesso, NULL testo standard'', ADD COLUMN ListinoNuovaAzienda INT NULL DEFAULT NULL COMMENT ''Listino di chi si registra come azienda, NULL quello del nuovo iscritto'', ADD COLUMN IvaNuovaAzienda TINYINT NULL DEFAULT NULL COMMENT ''1 prezzi senza IVA, 2 prezzi con IVA per la nuova azienda, NULL come il nuovo iscritto'', ADD COLUMN OrdinaNuovaAzienda TINYINT NULL DEFAULT NULL COMMENT ''1 la nuova azienda ordina subito, 0 dopo approvazione, NULL come il nuovo iscritto''', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''passo per cinque colonne non necessario'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 6, 'ALTER TABLE aziende_ecommerce ADD COLUMN VenditaA TINYINT NULL DEFAULT NULL COMMENT ''1 solo privati, 2 privati e aziende, 3 solo aziende, NULL come sempre'', ADD COLUMN PrezziSoloDopoAccesso TINYINT(1) NOT NULL DEFAULT 0 COMMENT ''1 prezzi visibili solo dopo l accesso, 0 prezzi visibili a tutti'', ADD COLUMN TestoPrezziNascosti VARCHAR(200) NULL DEFAULT NULL COMMENT ''Scritta al posto del prezzo prima dell accesso, NULL testo standard'', ADD COLUMN ListinoNuovaAzienda INT NULL DEFAULT NULL COMMENT ''Listino di chi si registra come azienda, NULL quello del nuovo iscritto'', ADD COLUMN IvaNuovaAzienda TINYINT NULL DEFAULT NULL COMMENT ''1 prezzi senza IVA, 2 prezzi con IVA per la nuova azienda, NULL come il nuovo iscritto'', ADD COLUMN OrdinaNuovaAzienda TINYINT NULL DEFAULT NULL COMMENT ''1 la nuova azienda ordina subito, 0 dopo approvazione, NULL come il nuovo iscritto''', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''passo per sei colonne non necessario'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa (anche con altre colonne dopo la dodicesima), 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol >= 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SET @ks_s = IF(@ks_stato = 12, 'SELECT COUNT(*), COALESCE(SUM(VenditaA IS NOT NULL OR PrezziSoloDopoAccesso <> 0 OR TestoPrezziNascosti IS NOT NULL OR ListinoNuovaAzienda IS NOT NULL OR IvaNuovaAzienda IS NOT NULL OR OrdinaNuovaAzienda IS NOT NULL), 0), COALESCE(SUM((ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')) OR COALESCE(VenditaA, 1) NOT IN (1, 2, 3) OR PrezziSoloDopoAccesso NOT IN (0, 1) OR COALESCE(ListinoNuovaAzienda, 1) < 1 OR COALESCE(IvaNuovaAzienda, 1) NOT IN (1, 2) OR COALESCE(OrdinaNuovaAzienda, 1) NOT IN (0, 1)), 0) INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', IF(@ks_stato IN (5, 6), 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_stato AS Struttura, @ks_righe AS Righe, @ks_scelte AS RigheConScelte, IF(@ks_stato = 12, 'PANNELLO_SITO_FORWARD_OK', 'STOP: controllare') AS Esito;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_nuove = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_scelte = NULL;
SET @ks_sbagliate = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
```

## 20261225_SITE_SALES_MODE_1A_verify.sql

```sql
-- SITE-SALES-MODE-1A, impostazioni del sito in aziende_ecommerce (verify, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: Struttura = 12, RigheNonValide = 0 e PANNELLO_SITO_VERIFY_OK.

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
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa (anche con altre colonne dopo la dodicesima), 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol >= 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SET @ks_s = IF(@ks_stato = 12, 'SELECT COUNT(*), COALESCE(SUM(VenditaA IS NOT NULL OR PrezziSoloDopoAccesso <> 0 OR TestoPrezziNascosti IS NOT NULL OR ListinoNuovaAzienda IS NOT NULL OR IvaNuovaAzienda IS NOT NULL OR OrdinaNuovaAzienda IS NOT NULL), 0), COALESCE(SUM((ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')) OR COALESCE(VenditaA, 1) NOT IN (1, 2, 3) OR PrezziSoloDopoAccesso NOT IN (0, 1) OR COALESCE(ListinoNuovaAzienda, 1) < 1 OR COALESCE(IvaNuovaAzienda, 1) NOT IN (1, 2) OR COALESCE(OrdinaNuovaAzienda, 1) NOT IN (0, 1)), 0) INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', IF(@ks_stato IN (5, 6), 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_stato AS Struttura, @ks_righe AS Righe, @ks_scelte AS RigheConScelte, @ks_sbagliate AS RigheNonValide, IF(@ks_stato = 12 AND @ks_sbagliate = 0, 'PANNELLO_SITO_VERIFY_OK', 'STOP: controllare') AS Esito;
SET @ks_s = IF(@ks_stato = 12, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.ColoreAccento, e.VenditaA, e.PrezziSoloDopoAccesso, e.TestoPrezziNascosti, e.ListinoNuovaAzienda, e.IvaNuovaAzienda, e.OrdinaNuovaAzienda, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', IF(@ks_stato IN (5, 6), 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente o diversa'' AS Righe'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_nuove = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_scelte = NULL;
SET @ks_sbagliate = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
```

## 20261225_SITE_SALES_MODE_1A_dati.sql

```sql
-- SITE-SALES-MODE-1A, impostazioni del sito in aziende_ecommerce (dati: scelte di UNA azienda). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Serve finche la schermata del gestionale non e pubblicata. Esito atteso: PANNELLO_SITO_DATI_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- Si scrivono l'azienda (id mostrato dal preflight) e SOLO le voci da cambiare: 'NON TOCCARE' lascia il valore che c'e, '' toglie la scelta.
SET @ks_azienda_id = 0;
SET @ks_colore = 'NON TOCCARE';             -- cancelletto e sei cifre, per esempio '#1F5FA8'
SET @ks_vendita = 'NON TOCCARE';            -- '1' solo privati, '2' privati e aziende, '3' solo aziende, '' come sempre
SET @ks_listino_azienda = 'NON TOCCARE';    -- numero del listino di chi si registra come azienda, '' quello del nuovo iscritto
SET @ks_iva_azienda = 'NON TOCCARE';        -- '1' prezzi senza IVA, '2' prezzi con IVA, '' come il nuovo iscritto
SET @ks_ordina_azienda = 'NON TOCCARE';     -- '1' ordina subito, '0' dopo il vostro si, '' come il nuovo iscritto
-- Le due voci qui sotto le usa la consegna successiva del sito: fino ad allora salvarle non cambia nulla.
SET @ks_prezzi_dopo_accesso = 'NON TOCCARE'; -- '1' prezzi solo dopo l'accesso, '0' prezzi visibili a tutti
SET @ks_testo_prezzi = 'NON TOCCARE';       -- scritta al posto del prezzo, al massimo 200 caratteri, '' testo standard
SET @ks_ecommerce = 'NON TOCCARE';          -- '1' o '0': obbligatorio solo se l'azienda non ha ancora una riga (1 = ha il sito)
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa (anche con altre colonne dopo la dodicesima), 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol >= 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('INSERT', 'UPDATE', 'SELECT'));
SET @ks_idok = IF(CAST(COALESCE(@ks_azienda_id, '') AS CHAR) REGEXP '^[0-9]{1,9}$', 1, 0);
SET @ks_naz = IF(@ks_idok = 1, (SELECT COUNT(*) FROM aziende WHERE id = CAST(@ks_azienda_id AS UNSIGNED)), 0);
SET @ks_valide = IF(COALESCE(@ks_colore, '?') = 'NON TOCCARE' OR COALESCE(@ks_colore, '?') = '' OR COALESCE(@ks_colore, '?') REGEXP '^#[0-9A-Fa-f]{6}$', 1, 0) + IF(COALESCE(@ks_vendita, '?') = 'NON TOCCARE' OR COALESCE(@ks_vendita, '?') = '' OR COALESCE(@ks_vendita, '?') REGEXP '^[123]$', 1, 0) + IF(COALESCE(@ks_listino_azienda, '?') = 'NON TOCCARE' OR COALESCE(@ks_listino_azienda, '?') = '' OR COALESCE(@ks_listino_azienda, '?') REGEXP '^[1-9][0-9]{0,4}$', 1, 0) + IF(COALESCE(@ks_iva_azienda, '?') = 'NON TOCCARE' OR COALESCE(@ks_iva_azienda, '?') = '' OR COALESCE(@ks_iva_azienda, '?') REGEXP '^[12]$', 1, 0) + IF(COALESCE(@ks_ordina_azienda, '?') = 'NON TOCCARE' OR COALESCE(@ks_ordina_azienda, '?') = '' OR COALESCE(@ks_ordina_azienda, '?') REGEXP '^[01]$', 1, 0) + IF(COALESCE(@ks_prezzi_dopo_accesso, '?') = 'NON TOCCARE' OR COALESCE(@ks_prezzi_dopo_accesso, '?') REGEXP '^[01]$', 1, 0) + IF(COALESCE(@ks_ecommerce, '?') = 'NON TOCCARE' OR COALESCE(@ks_ecommerce, '?') REGEXP '^[01]$', 1, 0) + IF(@ks_testo_prezzi IS NOT NULL AND CHAR_LENGTH(@ks_testo_prezzi) <= 200, 1, 0);
SET @ks_nulla = IF(@ks_colore = 'NON TOCCARE' AND @ks_vendita = 'NON TOCCARE' AND @ks_listino_azienda = 'NON TOCCARE' AND @ks_iva_azienda = 'NON TOCCARE' AND @ks_ordina_azienda = 'NON TOCCARE' AND @ks_prezzi_dopo_accesso = 'NON TOCCARE' AND @ks_testo_prezzi = 'NON TOCCARE' AND @ks_ecommerce = 'NON TOCCARE', 1, 0);
-- Un listino senza nemmeno un prezzo non si accetta: chi si registra come azienda non vedrebbe i prezzi.
SET @ks_lisok = IF(@ks_valide = 8 AND @ks_listino_azienda NOT IN ('NON TOCCARE', ''), (SELECT EXISTS (SELECT 1 FROM articoli_listini WHERE NListino = CAST(@ks_listino_azienda AS UNSIGNED) AND Prezzo > 0)), 1);
SET @ks_riga = 0;
SET @ks_s = IF(@ks_stato = 12 AND @ks_idok = 1, 'SELECT COUNT(*) INTO @ks_riga FROM aziende_ecommerce WHERE AziendeId = CAST(@ks_azienda_id AS UNSIGNED)', 'SELECT 0 INTO @ks_riga');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT id, RagioneSociale, URL1 FROM aziende WHERE @ks_idok = 1 AND id = CAST(@ks_azienda_id AS UNSIGNED);
SELECT @ks_stato AS Struttura, IF(@ks_priv = 3, 1, 0) AS PrivilegiOk, @ks_naz AS AziendeConQuestoId, IF(@ks_valide = 8, 1, 0) AS ValoriOk, @ks_lisok AS ListinoConPrezzi, @ks_nulla AS NienteDaCambiare, @ks_riga AS RigaPresente;
SET @ks_pre = IF(@ks_stato = 12 AND @ks_priv = 3 AND @ks_naz = 1 AND @ks_valide = 8 AND @ks_lisok = 1 AND @ks_nulla = 0 AND (@ks_riga = 1 OR @ks_ecommerce <> 'NON TOCCARE'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PANNELLO_DATI_NON_VALIDI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_riga = 0, 'INSERT INTO aziende_ecommerce (AziendeId, EcommerceAbilitato) VALUES (CAST(@ks_azienda_id AS UNSIGNED), @ks_ecommerce)', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''riga gia presente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND 1 = 1, 'UPDATE aziende_ecommerce SET ColoreAccento = IF(@ks_colore = ''NON TOCCARE'', ColoreAccento, NULLIF(UPPER(@ks_colore), '''')), VenditaA = IF(@ks_vendita = ''NON TOCCARE'', VenditaA, NULLIF(@ks_vendita, '''')), ListinoNuovaAzienda = IF(@ks_listino_azienda = ''NON TOCCARE'', ListinoNuovaAzienda, NULLIF(@ks_listino_azienda, '''')), IvaNuovaAzienda = IF(@ks_iva_azienda = ''NON TOCCARE'', IvaNuovaAzienda, NULLIF(@ks_iva_azienda, '''')), OrdinaNuovaAzienda = IF(@ks_ordina_azienda = ''NON TOCCARE'', OrdinaNuovaAzienda, NULLIF(@ks_ordina_azienda, '''')), PrezziSoloDopoAccesso = IF(@ks_prezzi_dopo_accesso = ''NON TOCCARE'', PrezziSoloDopoAccesso, @ks_prezzi_dopo_accesso), TestoPrezziNascosti = IF(@ks_testo_prezzi = ''NON TOCCARE'', TestoPrezziNascosti, NULLIF(TRIM(@ks_testo_prezzi), '''')), EcommerceAbilitato = IF(@ks_ecommerce = ''NON TOCCARE'', EcommerceAbilitato, @ks_ecommerce) WHERE AziendeId = CAST(@ks_azienda_id AS UNSIGNED)', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''nessun cambio'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ok = 0;
SET @ks_s = IF(@ks_pre = 1, 'SELECT COUNT(*) INTO @ks_ok FROM aziende_ecommerce WHERE AziendeId = CAST(@ks_azienda_id AS UNSIGNED) AND (@ks_colore = ''NON TOCCARE'' OR CAST(COALESCE(ColoreAccento, '''') AS BINARY) = CAST(UPPER(@ks_colore) AS BINARY)) AND (@ks_vendita = ''NON TOCCARE'' OR CAST(COALESCE(VenditaA, '''') AS BINARY) = CAST(@ks_vendita AS BINARY)) AND (@ks_listino_azienda = ''NON TOCCARE'' OR CAST(COALESCE(ListinoNuovaAzienda, '''') AS BINARY) = CAST(@ks_listino_azienda AS BINARY)) AND (@ks_iva_azienda = ''NON TOCCARE'' OR CAST(COALESCE(IvaNuovaAzienda, '''') AS BINARY) = CAST(@ks_iva_azienda AS BINARY)) AND (@ks_ordina_azienda = ''NON TOCCARE'' OR CAST(COALESCE(OrdinaNuovaAzienda, '''') AS BINARY) = CAST(@ks_ordina_azienda AS BINARY)) AND (@ks_prezzi_dopo_accesso = ''NON TOCCARE'' OR PrezziSoloDopoAccesso = @ks_prezzi_dopo_accesso) AND (@ks_testo_prezzi = ''NON TOCCARE'' OR CAST(CONVERT(COALESCE(TestoPrezziNascosti, '''') USING utf8mb4) AS BINARY) = CAST(CONVERT(TRIM(@ks_testo_prezzi) USING utf8mb4) AS BINARY)) AND (@ks_ecommerce = ''NON TOCCARE'' OR EcommerceAbilitato = @ks_ecommerce)', 'SELECT 0 INTO @ks_ok');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(@ks_ok = 1, 'PANNELLO_SITO_DATI_OK', 'STOP: controllare') AS Esito;
SET @ks_s = IF(@ks_stato = 12, 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.ColoreAccento, e.VenditaA, e.PrezziSoloDopoAccesso, e.TestoPrezziNascosti, e.ListinoNuovaAzienda, e.IvaNuovaAzienda, e.OrdinaNuovaAzienda, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', IF(@ks_stato IN (5, 6), 'SELECT e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente o diversa'' AS Righe'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_nuove = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_scelte = NULL;
SET @ks_sbagliate = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
SET @ks_azienda_id = NULL;
SET @ks_colore = NULL;
SET @ks_vendita = NULL;
SET @ks_listino_azienda = NULL;
SET @ks_iva_azienda = NULL;
SET @ks_ordina_azienda = NULL;
SET @ks_prezzi_dopo_accesso = NULL;
SET @ks_testo_prezzi = NULL;
SET @ks_ecommerce = NULL;
SET @ks_idok = NULL;
SET @ks_naz = NULL;
SET @ks_valide = NULL;
SET @ks_nulla = NULL;
SET @ks_lisok = NULL;
SET @ks_riga = NULL;
SET @ks_ok = NULL;
```

## 20261225_SITE_SALES_MODE_1A_rollback.sql

```sql
-- SITE-SALES-MODE-1A, impostazioni del sito in aziende_ecommerce (rollback). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Toglie SOLO le sei colonne nuove: il colore, la riga e EcommerceAbilitato restano. La registrazione torna come sempre.
-- Prima, nella stessa finestra: SET @KeepStoreConfirmPannelloRollback = 1;
-- Se ci sono scelte salvate anche: SET @KeepStoreConfirmPannelloScelte = <il numero RigheCheSiPerderebbero>;   Esito atteso: PANNELLO_SITO_ROLLBACK_OK.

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
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa, 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol = 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SET @ks_s = IF(@ks_stato = 12, 'SELECT COUNT(*), COALESCE(SUM(VenditaA IS NOT NULL OR PrezziSoloDopoAccesso <> 0 OR TestoPrezziNascosti IS NOT NULL OR ListinoNuovaAzienda IS NOT NULL OR IvaNuovaAzienda IS NOT NULL OR OrdinaNuovaAzienda IS NOT NULL), 0), COALESCE(SUM((ColoreAccento IS NOT NULL AND NOT (CHAR_LENGTH(ColoreAccento) = 7 AND ColoreAccento REGEXP ''^#[0-9A-Fa-f]{6}$'')) OR COALESCE(VenditaA, 1) NOT IN (1, 2, 3) OR PrezziSoloDopoAccesso NOT IN (0, 1) OR COALESCE(ListinoNuovaAzienda, 1) < 1 OR COALESCE(IvaNuovaAzienda, 1) NOT IN (1, 2) OR COALESCE(OrdinaNuovaAzienda, 1) NOT IN (0, 1)), 0) INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', IF(@ks_stato IN (5, 6), 'SELECT COUNT(*), 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate FROM aziende_ecommerce', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_scelte, @ks_sbagliate'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'SELECT'));
SELECT @ks_stato AS Struttura, @ks_scelte AS RigheCheSiPerderebbero, COALESCE(@KeepStoreConfirmPannelloRollback, 0) AS Conferma;
SET @ks_pre = IF(COALESCE(@KeepStoreConfirmPannelloRollback, 0) = 1 AND @ks_priv = 2 AND (@ks_stato IN (5, 6) OR (@ks_stato = 12 AND (@ks_scelte = 0 OR CAST(COALESCE(@KeepStoreConfirmPannelloScelte, -1) AS CHAR) = CAST(@ks_scelte AS CHAR)))), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ROLLBACK_NON_CONFERMATO_O_TABELLA_DIVERSA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 12, 'ALTER TABLE aziende_ecommerce DROP COLUMN VenditaA, DROP COLUMN PrezziSoloDopoAccesso, DROP COLUMN TestoPrezziNascosti, DROP COLUMN ListinoNuovaAzienda, DROP COLUMN IvaNuovaAzienda, DROP COLUMN OrdinaNuovaAzienda', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''colonne gia assenti, nessun cambio'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura: 5 = tabella del 20/12/2026, 6 = con ColoreAccento, 12 = completa, 0 = diversa o assente.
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
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND (
  (COLUMN_NAME = 'VenditaA' AND ORDINAL_POSITION = 7 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'PrezziSoloDopoAccesso' AND ORDINAL_POSITION = 8 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0')
  OR (COLUMN_NAME = 'TestoPrezziNascosti' AND ORDINAL_POSITION = 9 AND COLUMN_TYPE = 'varchar(200)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND COLLATION_NAME = 'utf8mb4_unicode_ci')
  OR (COLUMN_NAME = 'ListinoNuovaAzienda' AND ORDINAL_POSITION = 10 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'IvaNuovaAzienda' AND ORDINAL_POSITION = 11 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)
  OR (COLUMN_NAME = 'OrdinaNuovaAzienda' AND ORDINAL_POSITION = 12 AND DATA_TYPE = 'tinyint' AND COLUMN_TYPE NOT IN ('tinyint(1)', 'tinyint unsigned') AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL)));
SET @ks_stato = IF(@ks_base = 5 AND @ks_coll = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY), IF(@ks_ncol = 5, 5, IF(@ks_ncol = 6 AND @ks_col = 1, 6, IF(@ks_ncol = 12 AND @ks_col = 1 AND @ks_nuove = 6, 12, 0))), 0);
SELECT @ks_stato AS Struttura, IF(@ks_stato IN (5, 6) AND @ks_pre = 1, 'PANNELLO_SITO_ROLLBACK_OK', 'STOP: controllare') AS Esito;
SET @ks_s = NULL;
SET @ks_ncol = NULL;
SET @ks_base = NULL;
SET @ks_col = NULL;
SET @ks_ix = NULL;
SET @ks_coll = NULL;
SET @ks_nuove = NULL;
SET @ks_stato = NULL;
SET @ks_righe = NULL;
SET @ks_scelte = NULL;
SET @ks_sbagliate = NULL;
SET @ks_grantee = NULL;
SET @ks_priv = NULL;
SET @ks_pre = NULL;
SET @KeepStoreConfirmPannelloRollback = NULL;
SET @KeepStoreConfirmPannelloScelte = NULL;
```
