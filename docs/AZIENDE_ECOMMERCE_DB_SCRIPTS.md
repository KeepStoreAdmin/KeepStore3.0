# Script `DB-ECOMMERCE-IMPOSTAZIONI-1A`: tabella `aziende_ecommerce` (ecommerce attivo per azienda)

Richiesta del PO del 20/12/2026: una tabella nuova, invece di campi nuovi in `aziende` (Enzo: una tabella nuova non tocca le maschere del gestionale, un campo nuovo in una tabella esistente sì), con il campo `EcommerceAbilitato` e lo script da eseguire. Serve alle maschere del gestionale per mostrare colonne, numeri e tasti del sito solo alle aziende che hanno l'ecommerce.

**Che cosa fa.** Crea la tabella `aziende_ecommerce`, vuota, una riga per azienda:

| Campo | Tipo | Predefinito | NULL | Significato |
| --- | --- | --- | --- | --- |
| `id` | `int`, AUTO_INCREMENT | | no | chiave primaria (prima colonna, come vuole il salvataggio standard del gestionale) |
| `AziendeId` | `int` | | no | l'azienda (`aziende.id`); indice unico `UX_aziende_ecommerce_AziendeId`: al massimo una riga per azienda |
| `EcommerceAbilitato` | `tinyint(1)` | 0 | no | 1 = l'azienda ha il sito, 0 = non ce l'ha |
| `DataCreazione` | `datetime` | ora di inserimento | no | quando è stata scritta la riga |
| `DataModifica` | `datetime` | ora di inserimento, aggiornata da sola | no | ultima modifica |

Motore InnoDB, `utf8mb4_unicode_ci`, nomi e commenti solo ASCII. **Nessuna chiave esterna** verso `aziende`: la sua chiave primaria è `(id, IvaTipo)` e MySQL 8.4 rifiuta una chiave esterna verso una parte di una chiave (misura sul LAB del 20/12/2026); come `aziende_tiktok_pixel`, il verify conta le righe di un'azienda che non esiste più. Nessun vincolo CHECK: lo 0/1 lo controllano lo script `dati` e il verify.

**Che cosa NON fa.** Non sposta e non copia colonne di `aziende` (task successivo con Enzo: riscrive `ModAziende` e la lettura del sito); non scrive righe da sola: il valore per ogni azienda lo decide il PO con lo script `dati`. Finché nessuno la legge, la tabella non cambia nulla né nel sito né nel gestionale.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo. Servono a `ks_taikun` sullo schema: `CREATE` e `SELECT` per il forward, `INSERT`, `UPDATE` e `SELECT` per lo script dati, `DROP` e `SELECT` per il rollback; il preflight li mostra (`PrivilegiForwardOk`, `PrivilegiDatiOk`, `PrivilegiRollbackOk`) e gli script si fermano se ne manca uno: non ripiegare su `ADMINROOT`, avvisare Claude. Se una colonna mostra `NULL` (in SQLyog `\N`), un'istruzione precedente è andata in errore: girare l'errore a Claude.

**Ordine:** preflight (sola lettura, `ECOMMERCE_IMPOSTAZIONI_PREFLIGHT_OK`, mostra le aziende con id, ragione sociale e URL1) → forward (`ECOMMERCE_IMPOSTAZIONI_FORWARD_OK`) → verify (`ECOMMERCE_IMPOSTAZIONI_VERIFY_OK`) → script **dati** una volta per azienda, cambiando le due righe `SET @ks_azienda_id = ...;` e `SET @ks_ecommerce_abilitato = ...;` (1 se l'azienda ha il sito, 0 se no; `ECOMMERCE_IMPOSTAZIONI_DATI_OK`). Lo script dati si ferma se l'id non esiste o esiste due volte in `aziende`, o se il valore non è 0 o 1. Rilanciare il forward non cambia nulla; se trova una tabella `aziende_ecommerce` con un'altra struttura si ferma senza toccarla.

**Ritorno indietro.** `SET @KeepStoreConfirmEcommerceRollback = 1;` nella stessa sessione, poi il rollback (`ECOMMERCE_IMPOSTAZIONI_ROLLBACK_OK`). Se la tabella ha già righe si ferma e mostra quante (`RigheCheSiPerderebbero`): per toglierla lo stesso serve in più `SET @KeepStoreConfirmEcommerceRighe = <quel numero>;`. Una tabella con un'altra struttura non si tocca.

**Altri database (Enzo).** Gli stessi script, cambiando soltanto le due righe dei parametri in testa a ogni script, `SET @ks_database_atteso = 'taikun';` e `SET @ks_account_atteso = 'ks_taikun';`, con il nome del database e l'utente di quel database. Il programma di allineamento può creare la tabella confrontando gli schemi; i valori per azienda si scrivono con lo script `dati` su ogni database.

**Per chi legge il campo (gestionale e sito), regola confermata dal PO il 20/12/2026** («Ti Confermo la regola: riga assente come oggi, 0 nasconde, 1 mostra»): tabella assente o riga dell'azienda assente = comportamento di oggi; `EcommerceAbilitato = 1` = mostra le informazioni web; `0` = le nasconde. Un errore di lettura diverso da «tabella assente» (1146) = comportamento di oggi con un avviso.

**Stato su `taikun`:** forward eseguito dal PO il 20/12/2026 come `ks_taikun` (MySQL 8.4.13, `ECOMMERCE_IMPOSTAZIONI_FORWARD_OK`, tabella vuota); restano verify e lo script dati per ogni azienda.

**Dal 25/12/2026** gli script di questo documento non si usano piu dove e stata aggiunta la colonna del colore: si fermano da soli («tabella DIVERSA»). Valgono quelli di [PANNELLO_SITO_DB_SCRIPTS](PANNELLO_SITO_DB_SCRIPTS.md).

Prova: `Tools/Test-AziendeEcommerce.ps1` (regole degli script, mutanti, LAB MySQL 8.4 con ritorno identico).

## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_preflight.sql

```sql
-- DB-ECOMMERCE-IMPOSTAZIONI-1A, tabella aziende_ecommerce (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1, PrivilegiForwardOk = 1 e ECOMMERCE_IMPOSTAZIONI_PREFLIGHT_OK.
-- Mostra anche le aziende del database (id, ragione sociale, URL1): servono per lo script dati.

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
-- Struttura attesa, colonna per colonna e indice per indice (int e int(11) valgono entrambi, come su MySQL 8.0 e 8.4).
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE');
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_giusto = IF(@ks_tab = 1 AND @ks_ncol = 5 AND @ks_c1 = 1 AND @ks_c2 = 1 AND @ks_c3 = 1 AND @ks_c4 = 1 AND @ks_c5 = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY) AND @ks_coll = 1, 1, 0);
SET @ks_s = IF(@ks_tab = 1, 'SELECT COUNT(*), COALESCE(SUM(EcommerceAbilitato NOT IN (0, 1)), 0), COALESCE(SUM(NOT EXISTS (SELECT 1 FROM aziende a WHERE a.id = e.AziendeId)), 0) INTO @ks_righe, @ks_altri, @ks_orfani FROM aziende_ecommerce e', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_altri, @ks_orfani');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_privf = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('CREATE', 'SELECT'));
SET @ks_privd = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('INSERT', 'UPDATE', 'SELECT'));
SET @ks_privr = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('DROP', 'SELECT'));
SET @ks_pre = IF(@ks_privf = 2 AND (@ks_tab = 0 OR @ks_giusto = 1), 1, 0);
SELECT @ks_tab AS TabellaPresente, @ks_giusto AS StrutturaGiusta, @ks_righe AS Righe,
       IF(@ks_privf = 2, 1, 0) AS PrivilegiForwardOk, IF(@ks_privd = 3, 1, 0) AS PrivilegiDatiOk, IF(@ks_privr = 2, 1, 0) AS PrivilegiRollbackOk,
       IF(@ks_tab = 1 AND @ks_giusto = 0, 'tabella aziende_ecommerce DIVERSA: non procedere, avvisare Claude', IF(@ks_tab = 1, 'gia creata', 'da creare')) AS Tabella,
       IF(@ks_pre = 1, 'ECOMMERCE_IMPOSTAZIONI_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SELECT id, RagioneSociale, URL1 FROM aziende ORDER BY id;
SET @ks_s = IF(@ks_tab = 1, 'SELECT e.id, e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataCreazione, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente'' AS Righe');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_tab = NULL;
SET @ks_giusto = NULL;
SET @ks_pre = NULL;
SET @ks_righe = NULL;
SET @ks_altri = NULL;
SET @ks_orfani = NULL;
SET @ks_privf = NULL;
SET @ks_privd = NULL;
SET @ks_privr = NULL;
```

## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_forward.sql

```sql
-- DB-ECOMMERCE-IMPOSTAZIONI-1A, tabella aziende_ecommerce (forward). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Crea la tabella vuota, se non c'e. Se c'e gia con la stessa struttura non fa nulla; se c'e con una struttura diversa si ferma.
-- Nessuna riga: il valore per ogni azienda lo scrive lo script dati. Esito atteso: ECOMMERCE_IMPOSTAZIONI_FORWARD_OK.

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
-- Struttura attesa, colonna per colonna e indice per indice (int e int(11) valgono entrambi, come su MySQL 8.0 e 8.4).
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE');
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_giusto = IF(@ks_tab = 1 AND @ks_ncol = 5 AND @ks_c1 = 1 AND @ks_c2 = 1 AND @ks_c3 = 1 AND @ks_c4 = 1 AND @ks_c5 = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY) AND @ks_coll = 1, 1, 0);
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_privf = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('CREATE', 'SELECT'));
SET @ks_pre = IF(@ks_privf = 2 AND (@ks_tab = 0 OR @ks_giusto = 1), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ECOMMERCE_TABELLA_DIVERSA_O_PRIVILEGI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tab = 0, 'CREATE TABLE aziende_ecommerce (id INT NOT NULL AUTO_INCREMENT, AziendeId INT NOT NULL, EcommerceAbilitato TINYINT(1) NOT NULL DEFAULT 0, DataCreazione DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, DataModifica DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP, PRIMARY KEY (id), UNIQUE KEY UX_aziende_ecommerce_AziendeId (AziendeId)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci COMMENT=''Impostazioni ecommerce per azienda''', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''aziende_ecommerce: gia presente, nessun cambio'' AS Tabella', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura attesa, colonna per colonna e indice per indice (int e int(11) valgono entrambi, come su MySQL 8.0 e 8.4).
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE');
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_giusto = IF(@ks_tab = 1 AND @ks_ncol = 5 AND @ks_c1 = 1 AND @ks_c2 = 1 AND @ks_c3 = 1 AND @ks_c4 = 1 AND @ks_c5 = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY) AND @ks_coll = 1, 1, 0);
SET @ks_s = IF(@ks_tab = 1, 'SELECT COUNT(*), COALESCE(SUM(EcommerceAbilitato NOT IN (0, 1)), 0), COALESCE(SUM(NOT EXISTS (SELECT 1 FROM aziende a WHERE a.id = e.AziendeId)), 0) INTO @ks_righe, @ks_altri, @ks_orfani FROM aziende_ecommerce e', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_altri, @ks_orfani');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_tab AS TabellaPresente, @ks_giusto AS StrutturaGiusta, @ks_righe AS Righe,
       IF(@ks_giusto = 1, 'ECOMMERCE_IMPOSTAZIONI_FORWARD_OK', 'STOP: controllare') AS Esito;
SET @ks_s = NULL;
SET @ks_tab = NULL;
SET @ks_giusto = NULL;
SET @ks_pre = NULL;
SET @ks_righe = NULL;
SET @ks_altri = NULL;
SET @ks_orfani = NULL;
SET @ks_privf = NULL;
```

## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_verify.sql

```sql
-- DB-ECOMMERCE-IMPOSTAZIONI-1A, tabella aziende_ecommerce (verify, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: StrutturaGiusta = 1, ValoriDiversiDa01 = 0 e ECOMMERCE_IMPOSTAZIONI_VERIFY_OK.
-- AziendeInesistenti conta le righe di un'azienda che non c'e piu (solo informazione: nessuna chiave esterna).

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
-- Struttura attesa, colonna per colonna e indice per indice (int e int(11) valgono entrambi, come su MySQL 8.0 e 8.4).
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE');
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_giusto = IF(@ks_tab = 1 AND @ks_ncol = 5 AND @ks_c1 = 1 AND @ks_c2 = 1 AND @ks_c3 = 1 AND @ks_c4 = 1 AND @ks_c5 = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY) AND @ks_coll = 1, 1, 0);
SET @ks_s = IF(@ks_tab = 1, 'SELECT COUNT(*), COALESCE(SUM(EcommerceAbilitato NOT IN (0, 1)), 0), COALESCE(SUM(NOT EXISTS (SELECT 1 FROM aziende a WHERE a.id = e.AziendeId)), 0) INTO @ks_righe, @ks_altri, @ks_orfani FROM aziende_ecommerce e', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_altri, @ks_orfani');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_tab AS TabellaPresente, @ks_giusto AS StrutturaGiusta, @ks_righe AS Righe, @ks_altri AS ValoriDiversiDa01, @ks_orfani AS AziendeInesistenti,
       IF(@ks_giusto = 1 AND @ks_altri = 0, 'ECOMMERCE_IMPOSTAZIONI_VERIFY_OK', 'STOP: controllare') AS Esito;
SET @ks_s = IF(@ks_tab = 1, 'SELECT e.id, e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataCreazione, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente'' AS Righe');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_tab = NULL;
SET @ks_giusto = NULL;
SET @ks_pre = NULL;
SET @ks_righe = NULL;
SET @ks_altri = NULL;
SET @ks_orfani = NULL;
```

## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_dati.sql

```sql
-- DB-ECOMMERCE-IMPOSTAZIONI-1A, tabella aziende_ecommerce (dati: ecommerce attivo o spento per UNA azienda). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Prima si cambiano le due righe sotto: l'id dell'azienda (lo mostra il preflight) e 1 = ha il sito, 0 = non ha il sito.
-- Mostra l'azienda scelta, scrive o aggiorna la sua riga. Esito atteso: ECOMMERCE_IMPOSTAZIONI_DATI_OK. Si ripete per ogni azienda.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_azienda_id = 1;
SET @ks_ecommerce_abilitato = 1;
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Struttura attesa, colonna per colonna e indice per indice (int e int(11) valgono entrambi, come su MySQL 8.0 e 8.4).
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE');
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_giusto = IF(@ks_tab = 1 AND @ks_ncol = 5 AND @ks_c1 = 1 AND @ks_c2 = 1 AND @ks_c3 = 1 AND @ks_c4 = 1 AND @ks_c5 = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY) AND @ks_coll = 1, 1, 0);
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_privd = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('INSERT', 'UPDATE', 'SELECT'));
SET @ks_idok = IF(CAST(COALESCE(@ks_azienda_id, '') AS CHAR) REGEXP '^[0-9]{1,9}$', 1, 0);
SET @ks_naz = IF(@ks_idok = 1, (SELECT COUNT(*) FROM aziende WHERE id = CAST(@ks_azienda_id AS UNSIGNED)), 0);
SET @ks_valok = IF(CAST(COALESCE(@ks_ecommerce_abilitato, '') AS CHAR) IN ('0', '1'), 1, 0);
SELECT id, RagioneSociale, URL1, @ks_ecommerce_abilitato AS EcommerceDaScrivere FROM aziende WHERE @ks_idok = 1 AND id = CAST(@ks_azienda_id AS UNSIGNED);
SELECT @ks_giusto AS StrutturaGiusta, IF(@ks_privd = 3, 1, 0) AS PrivilegiOk, @ks_naz AS AziendeConQuestoId, @ks_valok AS ValoreOk;
SET @ks_pre = IF(@ks_giusto = 1 AND @ks_privd = 3 AND @ks_idok = 1 AND @ks_naz = 1 AND @ks_valok = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ECOMMERCE_DATI_NON_VALIDI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, CONCAT('INSERT INTO aziende_ecommerce (AziendeId, EcommerceAbilitato) VALUES (', CAST(@ks_azienda_id AS UNSIGNED), ', ', CAST(@ks_ecommerce_abilitato AS UNSIGNED), ') ON DUPLICATE KEY UPDATE EcommerceAbilitato = ', CAST(@ks_ecommerce_abilitato AS UNSIGNED)), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_pre = 1, CONCAT('SELECT COUNT(*) INTO @ks_scritto FROM aziende_ecommerce WHERE AziendeId = ', CAST(@ks_azienda_id AS UNSIGNED), ' AND EcommerceAbilitato = ', CAST(@ks_ecommerce_abilitato AS UNSIGNED)), 'SELECT 0 INTO @ks_scritto');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(@ks_pre = 1 AND @ks_scritto = 1, 'ECOMMERCE_IMPOSTAZIONI_DATI_OK', 'STOP: controllare') AS Esito;
SET @ks_s = IF(@ks_tab = 1, 'SELECT e.id, e.AziendeId, (SELECT MIN(a.RagioneSociale) FROM aziende a WHERE a.id = e.AziendeId) AS RagioneSociale, e.EcommerceAbilitato, e.DataCreazione, e.DataModifica FROM aziende_ecommerce e ORDER BY e.AziendeId', 'SELECT ''tabella aziende_ecommerce assente'' AS Righe');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_tab = NULL;
SET @ks_giusto = NULL;
SET @ks_pre = NULL;
SET @ks_righe = NULL;
SET @ks_altri = NULL;
SET @ks_orfani = NULL;
SET @ks_privd = NULL;
SET @ks_idok = NULL;
SET @ks_naz = NULL;
SET @ks_valok = NULL;
SET @ks_scritto = NULL;
```

## 20261220_DB_ECOMMERCE_IMPOSTAZIONI_1A_rollback.sql

```sql
-- DB-ECOMMERCE-IMPOSTAZIONI-1A, tabella aziende_ecommerce (rollback). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Toglie la tabella. Serve prima, nella stessa sessione: SET @KeepStoreConfirmEcommerceRollback = 1;
-- Se la tabella ha righe (impostazioni gia scritte) si ferma e mostra quante: per toglierla lo stesso serve in piu
-- SET @KeepStoreConfirmEcommerceRighe = <quel numero>; Una tabella con una struttura diversa non si tocca mai.
-- Esito atteso: ECOMMERCE_IMPOSTAZIONI_ROLLBACK_OK.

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
-- Struttura attesa, colonna per colonna e indice per indice (int e int(11) valgono entrambi, come su MySQL 8.0 e 8.4).
SET @ks_tab = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_TYPE = 'BASE TABLE');
SET @ks_ncol = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_c1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'id' AND ORDINAL_POSITION = 1 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND EXTRA LIKE '%auto_increment%');
SET @ks_c2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AziendeId' AND ORDINAL_POSITION = 2 AND DATA_TYPE = 'int' AND COLUMN_TYPE NOT LIKE '%unsigned%' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT IS NULL);
SET @ks_c3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'EcommerceAbilitato' AND ORDINAL_POSITION = 3 AND COLUMN_TYPE = 'tinyint(1)' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '0');
SET @ks_c4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataCreazione' AND ORDINAL_POSITION = 4 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA NOT LIKE '%on update%');
SET @ks_c5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'DataModifica' AND ORDINAL_POSITION = 5 AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT LIKE 'CURRENT_TIMESTAMP%' AND EXTRA LIKE '%on update CURRENT_TIMESTAMP%');
SET @ks_ix = (SELECT COALESCE(GROUP_CONCAT(CONCAT_WS(':', INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, NON_UNIQUE) ORDER BY INDEX_NAME, SEQ_IN_INDEX SEPARATOR ';'), '') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SET @ks_coll = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND TABLE_COLLATION = 'utf8mb4_unicode_ci' AND ENGINE = 'InnoDB');
SET @ks_giusto = IF(@ks_tab = 1 AND @ks_ncol = 5 AND @ks_c1 = 1 AND @ks_c2 = 1 AND @ks_c3 = 1 AND @ks_c4 = 1 AND @ks_c5 = 1 AND CAST(@ks_ix AS BINARY) = CAST('PRIMARY:1:id:0;UX_aziende_ecommerce_AziendeId:1:AziendeId:0' AS BINARY) AND @ks_coll = 1, 1, 0);
SET @ks_s = IF(@ks_tab = 1, 'SELECT COUNT(*), COALESCE(SUM(EcommerceAbilitato NOT IN (0, 1)), 0), COALESCE(SUM(NOT EXISTS (SELECT 1 FROM aziende a WHERE a.id = e.AziendeId)), 0) INTO @ks_righe, @ks_altri, @ks_orfani FROM aziende_ecommerce e', 'SELECT 0, 0, 0 INTO @ks_righe, @ks_altri, @ks_orfani');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_privr = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('DROP', 'SELECT'));
SET @ks_pre = IF(COALESCE(@KeepStoreConfirmEcommerceRollback, 0) = 1 AND @ks_privr = 2 AND (@ks_tab = 0 OR (@ks_giusto = 1 AND (@ks_righe = 0 OR CAST(COALESCE(@KeepStoreConfirmEcommerceRighe, -1) AS CHAR) = CAST(@ks_righe AS CHAR)))), 1, 0);
SELECT @ks_tab AS TabellaPresente, @ks_giusto AS StrutturaGiusta, @ks_righe AS RigheCheSiPerderebbero, IF(COALESCE(@KeepStoreConfirmEcommerceRollback, 0) = 1, 1, 0) AS Conferma, IF(@ks_privr = 2, 1, 0) AS PrivilegiOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ECOMMERCE_ROLLBACK_SENZA_CONFERMA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tab = 1, 'DROP TABLE aziende_ecommerce', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''aziende_ecommerce: gia assente'' AS Tabella', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_tab2 = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce');
SELECT IF(@ks_pre = 1 AND @ks_tab2 = 0, 'ECOMMERCE_IMPOSTAZIONI_ROLLBACK_OK', 'STOP: controllare') AS Esito;
SET @KeepStoreConfirmEcommerceRollback = NULL;
SET @KeepStoreConfirmEcommerceRighe = NULL;
SET @ks_tab2 = NULL;
SET @ks_s = NULL;
SET @ks_tab = NULL;
SET @ks_giusto = NULL;
SET @ks_pre = NULL;
SET @ks_righe = NULL;
SET @ks_altri = NULL;
SET @ks_orfani = NULL;
SET @ks_privr = NULL;
```
