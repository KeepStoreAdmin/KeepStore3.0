# Assistenza tecnica: script della lavorazione (GESTIONALE-ASSISTENZA-2B)

Passo 2 della fase 2 dell'[assistenza tecnica](KEEPSTORE_GESTIONALE_ASSISTENZA_TECNICA.md): lavori, ricambi e spese in un solo elenco. Si esegue **dopo** gli [script della fase 1](ASSISTENZA_DB_SCRIPTS.md), una volta sola, prima del rilascio del gestionale con la schermata nuova. Le maschere di oggi continuano a funzionare.

**Stato:** provato sul LAB con `Tools/Test-AssistenzaLavoraDb.ps1`. **Da eseguire** su `taikun`.

## 1. Come si esegue

1. Chiudere i gestionali su tutti i PC.
2. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`**, mai `ADMINROOT`. Attivare «Halt on error».
3. Eseguire, uno alla volta e nell'ordine: **preflight** (sola lettura), **forward**, **routine**, **verify** (sola lettura). Ognuno finisce con `ASSISTENZA_LAVORA_..._OK`; con `STOP` o un errore `KEEPSTORE_STOP...` fermarsi e mandare a Claude quello che si vede.
4. Gli altri database si allineano da `taikun` col programma di allineamento.

Il **rollback** rimette tutto com'era, ma si rifiuta se la lavorazione nuova e gia stata usata.

## 2. Campi nuovi (dichiarazione)

| Tabella | Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|---|
| `schedadocumenti` | `Tipo` | `tinyint` | `0` | no | 0 riga del programma di prima, 1 lavoro, 2 ricambio, 3 spesa. |
| `schedadocumenti` | `CostoInterno` | `decimal(10,2)` | `NULL` | si | Quanto costa a noi; non va mai al cliente. |
| `schedadocumenti` | `Minuti` | `int` | `NULL` | si | Minuti di lavoro. |
| `schedadocumenti` | `Data` | `datetime` | `NULL` | si | Quando la riga e stata scritta. |
| `schedadocumenti` | `OperatoriId` | `int` | `0` | no | Chi l ha scritta. |
| `schedelavorazione` | `NotaInterna` | `varchar(255)` | `NULL` | si | Nota per il laboratorio: non va nel riepilogo per il cliente (quella per il cliente resta in Motivazione). |
| `schedeinterventoin` | `Collaudo` | `text` | `NULL` | si | Esito dei controlli fatti prima di segnare pronta. |

In `schedadocumenti` le righe nuove (`Tipo` maggiore di 0) hanno in `Importo` il **totale della riga, IVA compresa**, arrotondato al centesimo. `schedatipobenevoci.Gruppo` ha due valori in piu: 3 controllo del collaudo, 4 frase pronta.

## 3. La routine

`AssistenzaLavora` scrive un gesto alla volta: `RIGA` (lavoro, ricambio, spesa), `ANNULLA` (toglie solo l'ultima riga nuova; quello che il cliente avrebbe letto diventa nota interna), `STATO` (in lavorazione, attesa ricambi, pronta, attesa cliente, rifiutata; con `parImporto` registra l'importo accettato dal cliente). Blocca la riparazione, controlla azienda e versione, rifiuta quelle consegnate, aggiunge il passo con operatore e ora e rende la versione nuova. Va chiamata fuori da una transazione.

## 20261227_ASSISTENZA_DB_2B_preflight.sql

```sql
-- GESTIONALE-ASSISTENZA-2B (preflight, SOLA LETTURA). Esito atteso: ASSISTENZA_LAVORA_PREFLIGHT_OK. Con STOP fermarsi e mandare a Claude quello che si vede.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'ASSISTENZA_LAVORA_PREFLIGHT_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, @ks_prima AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_rn AS RoutineNuova;
```

## 20261227_ASSISTENZA_DB_2B_forward.sql

```sql
-- GESTIONALE-ASSISTENZA-2B (forward): sette colonne nuove. Ripetibile. Esito atteso: ASSISTENZA_LAVORA_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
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
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Tipo tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 2, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN CostoInterno decimal(10,2) NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 3, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Minuti int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 4, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Data datetime NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 5, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN OperatoriId int NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 6, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN NotaInterna varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 7, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN Collaudo text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '1111111', 'ASSISTENZA_LAVORA_FORWARD_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, @ks_prima AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_rn AS RoutineNuova;
```

## 20261227_ASSISTENZA_DB_2B_routine.sql

```sql
-- GESTIONALE-ASSISTENZA-2B (routine): crea AssistenzaLavora. Da eseguire DOPO il forward, con Halt on error attivo. Ripetibile. Esito atteso: ASSISTENZA_LAVORA_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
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
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '1111111', 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_g = '1111111', 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS AssistenzaLavora;
DELIMITER $$
CREATE PROCEDURE AssistenzaLavora(IN parSchedaId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parAzione varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parStato int, IN parTipo int, IN parRigaId int, IN parArticoliId int, IN parDescrizione varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parQnt decimal(12,3), IN parPrezzo decimal(12,2), IN parCostoInterno decimal(10,2), IN parMinuti int, IN parNotaCliente varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNotaInterna varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parImporto decimal(12,2), IN parCollaudo text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vAccordo INT DEFAULT 0;
  DECLARE vTipoBene INT DEFAULT NULL;
  DECLARE vPrima DECIMAL(15,2) DEFAULT 0;
  DECLARE vE INT DEFAULT 0;
  DECLARE vStato INT DEFAULT -1;
  DECLARE vNuovo INT DEFAULT NULL;
  DECLARE vRiga INT DEFAULT NULL;
  DECLARE vQuando DATETIME DEFAULT NULL;
  DECLARE vScritta DATETIME DEFAULT NULL;
  DECLARE vPasso INT DEFAULT NULL;
  DECLARE vTesto VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vCliente VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vInterna VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  SET vAttesa = @@SESSION.innodb_lock_wait_timeout;
  SET vTesto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDescrizione USING latin1) USING utf8mb4), '')), '');
  SET vCliente = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaCliente USING latin1) USING utf8mb4), '')), '');
  SET vInterna = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaInterna USING latin1) USING utf8mb4), '')), '');
  IF parAzione IS NULL OR parAzione NOT IN ('RIGA', 'ANNULLA', 'STATO') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'RIGA' AND (parTipo IS NULL OR parTipo NOT IN (1, 2, 3)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'RIGA' AND vTesto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_LA_DESCRIZIONE';
  END IF;
  IF parAzione = 'RIGA' AND (parQnt IS NULL OR parQnt <= 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_QUANTITA_NON_VALIDA';
  END IF;
  IF COALESCE(parPrezzo, 0) < 0 OR COALESCE(parCostoInterno, 0) < 0 OR COALESCE(parMinuti, 0) < 0 OR COALESCE(parImporto, 0) < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF parAzione = 'STATO' AND (parStato IS NULL OR parStato NOT IN (1, 2, 3, 4, 5) OR (parImporto IS NOT NULL AND parStato <> 1)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  BEGIN
    DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
    SELECT MAX(s.AziendeId), MAX(s.Versione), MAX(s.TipoAccordo), MAX(s.MaxSpesa), MAX(s.TipoBeneId), COUNT(*) INTO vAzienda, vVersione, vAccordo, vPrima, vTipoBene, vE FROM schedeinterventoin s WHERE s.id = parSchedaId FOR UPDATE NOWAIT;
  END;
  IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.StatoInterventoId = -2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
  END IF;
  IF NOT (vVersione <=> parVersione) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
  END IF;
  SELECT GREATEST(NOW(), COALESCE(MAX(l.Data), NOW())) INTO vQuando FROM schedelavorazione l WHERE l.SchedaId = parSchedaId;
  SET vStato = COALESCE((SELECT l.StatoInterventoId FROM schedelavorazione l WHERE l.SchedaId = parSchedaId ORDER BY DATE_FORMAT(l.Data, '%Y%m%d%H%i') DESC, l.id DESC LIMIT 1), -1);
  IF parAzione = 'RIGA' THEN
    INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, Minuti, Data, OperatoriId)
    VALUES (parSchedaId, IF(COALESCE(parArticoliId, 0) > 0, parArticoliId, -1), vTesto, parQnt, ROUND(parQnt * COALESCE(parPrezzo, 0), 2), parTipo, parCostoInterno, parMinuti, vQuando, COALESCE(parOperatoriId, 0));
    SET vNuovo = IF(vStato IN (4, 5), vStato, 1);
    IF parTipo = 1 AND vCliente IS NULL THEN
      SET vCliente = LEFT(vTesto, 150);
    END IF;
  ELSEIF parAzione = 'ANNULLA' THEN
    SELECT MAX(d.id) INTO vRiga FROM schedadocumenti d WHERE d.SchedaId = parSchedaId AND d.Tipo > 0;
    IF vRiga IS NULL OR NOT (vRiga <=> parRigaId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIGA_NON_ULTIMA';
    END IF;
    SELECT d.Descrizione, d.Data INTO vTesto, vScritta FROM schedadocumenti d WHERE d.id = vRiga;
    DELETE FROM schedadocumenti WHERE id = vRiga AND SchedaId = parSchedaId;
    SELECT MAX(l.id) INTO vPasso FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.Data = vScritta AND l.Motivazione IS NOT NULL;
    UPDATE schedelavorazione SET NotaInterna = LEFT(CONCAT_WS(' / ', NotaInterna, Motivazione), 255), Motivazione = NULL WHERE id = vPasso;
    SET vNuovo = vStato;
    SET vCliente = NULL;
    SET vInterna = LEFT(CONCAT('Tolto: ', COALESCE(vTesto, '')), 255);
  ELSE
    IF parStato = 3 AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCollaudo USING latin1) USING utf8mb4), '')), '') IS NULL AND EXISTS (SELECT 1 FROM schedatipobenevoci c WHERE c.TipoBeneId = vTipoBene AND c.Gruppo = 3 AND c.Abilitato <> 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_COLLAUDO';
    END IF;
    SET vNuovo = parStato;
    IF parStato = 3 THEN
      UPDATE schedeinterventoin SET Collaudo = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCollaudo USING latin1) USING utf8mb4), '')), '') WHERE id = parSchedaId;
    END IF;
    IF parImporto IS NOT NULL THEN
      UPDATE schedeinterventoin SET MaxSpesa = parImporto, TipoAccordo = IF(vAccordo = 2, 2, 1), Garanzia = IF(vAccordo = 4, 0, Garanzia) WHERE id = parSchedaId;
      SET vInterna = LEFT(CONCAT_WS(' ', CONCAT('Il cliente accetta ', REPLACE(FORMAT(parImporto, 2, 'it_IT'), '.', ''), ' (prima ', REPLACE(FORMAT(COALESCE(vPrima, 0), 2, 'it_IT'), '.', ''), ').'), vInterna), 255);
    END IF;
  END IF;
  INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Motivazione, Costo, NotaInterna)
  VALUES (parSchedaId, vNuovo, vQuando, COALESCE(parOperatoriId, 0), 1, vCliente, 0, vInterna);
  UPDATE schedeinterventoin SET Versione = vVersione + 1 WHERE id = parSchedaId;
  COMMIT;
  SET vTrn = 0;
  SET SESSION innodb_lock_wait_timeout = vAttesa;
  SET parRetVal = vVersione + 1;
END$$
DELIMITER ;
SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_rn = 1, 'ASSISTENZA_LAVORA_ROUTINE_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, @ks_prima AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_rn AS RoutineNuova;
```

## 20261227_ASSISTENZA_DB_2B_verify.sql

```sql
-- GESTIONALE-ASSISTENZA-2B (verify, SOLA LETTURA). Esito atteso: ASSISTENZA_LAVORA_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '1111111' AND @ks_rn = 1, 'ASSISTENZA_LAVORA_VERIFY_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, @ks_prima AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_rn AS RoutineNuova;
```

## 20261227_ASSISTENZA_DB_2B_rollback.sql

```sql
-- GESTIONALE-ASSISTENZA-2B (rollback): toglie AssistenzaLavora e le sette colonne. Si rifiuta se la lavorazione nuova e gia stata usata: i dati andrebbero persi.
-- Prima, nella stessa finestra:  SET @KeepStoreConfirmAssistenzaLavoraRollback = 1;
-- Esito atteso: ASSISTENZA_LAVORA_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SET @ks_usate = 0;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 1, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedadocumenti WHERE Tipo <> 0', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 6, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedelavorazione WHERE NotaInterna IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 7, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE Collaudo IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1 AND @ks_pre = 1 AND @ks_usate = 0, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_usate = 0, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP PROCEDURE IF EXISTS AssistenzaLavora;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 1, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Tipo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 2, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN CostoInterno', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 3, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Minuti', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 4, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Data', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 5, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN OperatoriId', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 6, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN NotaInterna', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaLavoraRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 7, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN Collaudo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('id', 'AziendeId', 'Versione', 'TipoAccordo', 'MaxSpesa', 'TipoBeneId', 'Garanzia')) OR (TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('id', 'SchedaId', 'ArticoliId', 'Descrizione', 'Qnt', 'Importo')) OR (TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME IN ('id', 'SchedaId', 'StatoInterventoId', 'Data', 'OperatoriId', 'InSede', 'Motivazione', 'Costo')) OR (TABLE_NAME = 'schedatipobenevoci' AND COLUMN_NAME IN ('TipoBeneId', 'Gruppo', 'Abilitato'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaSalva' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoin', 'schedelavorazione', 'schedadocumenti') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Tipo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'CostoInterno' AND COLUMN_TYPE = 'decimal(10,2)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Minuti' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'NotaInterna' AND COLUMN_TYPE = 'varchar(255)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'Collaudo' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'));
SET @ks_rn = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AssistenzaLavora' AND r.ROUTINE_TYPE = 'PROCEDURE' AND (SELECT COUNT(*) FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = DATABASE() AND p.SPECIFIC_NAME = 'AssistenzaLavora') = 19);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 24 AND @ks_prima = 1 AND @ks_eng = 3 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_c = '0000000' AND @ks_rn = 0, 'ASSISTENZA_LAVORA_ROLLBACK_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 24 AND @ks_eng = 3, 1, 0) AS TabelleDiPartenzaOk, @ks_prima AS PrimoScriptOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_rn AS RoutineNuova;
SET @KeepStoreConfirmAssistenzaLavoraRollback = NULL;
```
