# Script `F9-BLOCCHI-1A`: chi tiene aperto un elemento, da quale PC e da che ora

Aggiunge a `locktable` tre campi vuoti. Non cancella e non cambia nessuna riga. **IN ATTESA: si esegue nella serata finale insieme agli altri, dopo il programma.**

| Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|
| `Postazione` | varchar(50) | NULL | si | nome del PC che tiene aperto l'elemento |
| `PresoIl` | datetime | NULL | si | da quando, ora del database |
| `Codice` | varchar(32) | NULL | si | codice di questa apertura: si toglie solo il blocco con quel codice |

Su `taikun`, collegati come `ks_taikun`, con «Halt Execution of Queries on Error» attivo e i gestionali chiusi: preflight, forward, verify. Negli altri database i campi arrivano con l'allineamento: nessun altro blocco da eseguire.

Programma nuovo senza script (provato): un operatore riprende il proprio blocco rimasto dopo una caduta, ma il messaggio non dice PC e ora e all'avvio non si toglie niente. Programma vecchio con lo script (letto nel codice): non usa i tre campi e lavora come prima, e operatori diversi restano separati. Resta scoperto solo lo stesso operatore collegato da due PC, uno col programma vecchio e uno col nuovo: per questo tutti i PC si aggiornano nella stessa serata.

## 20270101_F9_BLOCCHI_1A_preflight.sql

```sql
-- F9-BLOCCHI-1A (preflight, SOLA LETTURA). Esito atteso: BLOCCHI_PREFLIGHT_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable') AS Tabella_su_1, (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Postazione') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'PresoIl') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Codice') AS ColonneGiaPresenti_su_3, (SELECT COUNT(*) FROM locktable) AS BlocchiAdesso,
  IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable') = 1, 'BLOCCHI_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
```

## 20270101_F9_BLOCCHI_1A_forward.sql

```sql
-- F9-BLOCCHI-1A (forward). Aggiunge tre colonne vuote a locktable. Non cancella e non cambia nessuna riga. Ripetibile.
-- Esito atteso: BLOCCHI_FORWARD_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna Postazione
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Postazione') = 0, 'ALTER TABLE locktable ADD COLUMN Postazione varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL COMMENT ''Nome_del_PC''', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna PresoIl
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'PresoIl') = 0, 'ALTER TABLE locktable ADD COLUMN PresoIl datetime NULL DEFAULT NULL COMMENT ''Da_quando''', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna Codice
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Codice') = 0, 'ALTER TABLE locktable ADD COLUMN Codice varchar(32) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL COMMENT ''Codice_di_questa_apertura''', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Postazione') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'PresoIl') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Codice') = 3, 'BLOCCHI_FORWARD_OK', 'STOP: colonne mancanti') AS Esito;
```

## 20270101_F9_BLOCCHI_1A_verify.sql

```sql
-- F9-BLOCCHI-1A (verify, SOLA LETTURA). Esito atteso: BLOCCHI_VERIFY_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' ORDER BY ORDINAL_POSITION;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Postazione') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'PresoIl') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Codice') = 3, 'BLOCCHI_VERIFY_OK', 'STOP: colonne mancanti') AS Esito;
```

## 20270101_F9_BLOCCHI_1A_rollback.sql

```sql
-- F9-BLOCCHI-1A (rollback). Toglie le tre colonne. SOLO con tutti i gestionali chiusi: un programma aperto non riuscirebbe piu a togliere i suoi blocchi.
-- Esito atteso: BLOCCHI_ROLLBACK_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna Postazione
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Postazione') = 1, 'ALTER TABLE locktable DROP COLUMN Postazione', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna PresoIl
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'PresoIl') = 1, 'ALTER TABLE locktable DROP COLUMN PresoIl', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna Codice
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Codice') = 1, 'ALTER TABLE locktable DROP COLUMN Codice', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Postazione') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'PresoIl') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'locktable' AND COLUMN_NAME = 'Codice') = 0, 'BLOCCHI_ROLLBACK_OK', 'STOP: colonne ancora presenti') AS Esito;
```
