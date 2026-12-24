# Costo degli articoli: script del database (GESTIONALE-COSTI-ARTICOLI-1A)

«Valore Magazzino» e «Statistica Articoli» usano lo stesso ragionamento per il costo d'acquisto: la media di quanto pagato nel mese che finisce con l'ultimo acquisto. Le due statistiche (Articoli e Agenti) lo fanno già con la funzione `CostomedioAcquistoPeriodo`, che non cambia; questo script porta la stessa regola nella routine `AggiornaCostiArticoli`, che riempie `articoli_costi` per Valore Magazzino e per la Distinta base. Progetto: [Distinta base, sezione 5](decisioni/GESTIONALE-DISTINTA-BASE-1A.md).

**Stato:** provato sul LAB (copia di `taikun` del 23/12/2026) con `Tools/Test-CostiArticoliDb.ps1`. **ESEGUITO dal PO su `taikun` il 24/12/2026** (riferito dal PO, verify non riletto); gli altri database li allinea Enzo.

## 1. Che cosa cambia

| | Prima | Dopo |
|---|---|---|
| Periodo | media di 6 mesi, contati a ritroso da oggi | 1 mese, che finisce con l'ultimo acquisto |
| Data | data del documento | data di protocollo, come le statistiche |
| Costo usato | ultimo costo (uno qualsiasi, se nello stesso giorno ce n'è più d'uno) | media pesata sulle quantità |
| Prodotti con distinta | sovrascritti col costo d'acquisto | tengono il costo della distinta, rifatto sui costi nuovi |
| Articoli rimasti senza acquisti | tenevano il costo vecchio | nessun costo |
| Durata (LAB) | circa 6 secondi | meno di 1 secondo |

Nessuna tabella, colonna, vista o routine nuova: cambia solo il corpo di `AggiornaCostiArticoli`, con lo stesso nome e senza parametri. Contano le righe dei tipi di documento con «usa nel calcolo dei costi» (fatture d'acquisto immediate e differite), non in omaggio, con importo e quantità diversi da zero.

## 2. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
2. Eseguire, uno alla volta: **preflight** (sola lettura), **routine**, **verify** (sola lettura). Ogni blocco finisce con un esito `COSTI_ARTICOLI_DB_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
3. Aprire «Valore Magazzino» e aggiornare i costi: lo script non cambia nessun costo da solo.
4. Gli altri database li allinea Enzo col suo programma, partendo da `taikun`.

Ogni blocco controlla da solo database e utente (confronto esatto) e si ferma se la routine o la funzione delle statistiche non sono quelle lette da `taikun` il 23/12/2026. La routine resta nel modo SQL che ha già. I blocchi sono ripetibili. Il **rollback** rimette la routine di prima e chiede la conferma `SET @KeepStoreConfirmCostiArticoliRollback = 1;`.

## 3. Limiti dichiarati

- Un prodotto con distinta che è stato anche comprato in Statistica mostra il costo d'acquisto e in Valore Magazzino il costo della distinta; se non è mai stato comprato, tutte e due mostrano quello della distinta. Al 24/12/2026 non ne esiste nessuno.
- Gli articoli senza fatture d'acquisto restano senza costo in `articoli_costi`. In Valore Magazzino valgono il prezzo d'acquisto della scheda dopo lo script della sezione 4; in Statistica Articoli dalla versione del gestionale che contiene `Moduli/StatisticaVendite.vb`.
- La routine rifiuta di partire dentro un salvataggio aperto (errore 1568) e aspetta al massimo 10 secondi un altro calcolo (`KEEPSTORE_COSTI_OCCUPATI_RIPROVARE`). Se qualcosa va storto non scrive niente.

## 20261224_COSTI_ARTICOLI_1A_preflight.sql

```sql
-- GESTIONALE-COSTI-ARTICOLI-1A (preflight, SOLA LETTURA). Esito atteso: COSTI_ARTICOLI_DB_PREFLIGHT_OK.
-- Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_log = IF(@@global.log_bin = 0 OR @@global.binlog_format <> 'STATEMENT', 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'DataUltimoCosto', 'CostoValorizzazione', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'importo', 'qnt', 'omaggio')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME = 'DataProtocollo' AND DATA_TYPE = 'date') OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Usanelcalcolacosti'))));
SET @ks_chiave = (SELECT COUNT(*) FROM information_schema.STATISTICS s JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = s.TABLE_SCHEMA AND t.TABLE_NAME = s.TABLE_NAME AND t.ENGINE = 'InnoDB' WHERE s.TABLE_SCHEMA = DATABASE() AND s.TABLE_NAME = 'articoli_costi' AND s.INDEX_NAME = 'PRIMARY' AND s.COLUMN_NAME = 'ArticoliId' AND 1 = (SELECT COUNT(*) FROM information_schema.STATISTICS x WHERE x.TABLE_SCHEMA = DATABASE() AND x.TABLE_NAME = 'articoli_costi' AND x.INDEX_NAME = 'PRIMARY'));
SET @ks_distinta = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'DistintaBaseRicalcolaCosti' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- la funzione delle statistiche deve avere la regola a 1 mese letta da taikun il 23/12/2026: e la stessa che si mette nella routine
SET @ks_fun = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CostomedioAcquistoPeriodo' AND r.ROUTINE_TYPE = 'FUNCTION' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('fbd877497f8300d025f103b2538cec4996330e1b08ea9d974b92b87fd415eb26' USING utf8mb4));
SET @ks_stato = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('b3634065008d60b79c8946f59c50cb43445b1f5d4695b53f63f2bbd5e1a658f3' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('9f9fdc3d45ca65bee9636abf2645917a60d53f31f66a75758997996664c3ae5a' USING utf8mb4) THEN 'NUOVA' WHEN MAX(COALESCE(r.ROUTINE_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' ELSE 'DIVERSA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 7 AND @ks_verok = 1 AND @ks_log = 1 AND @ks_col = 18 AND @ks_chiave = 1 AND @ks_distinta = 1 AND @ks_fun = 1 AND @ks_stato IN ('ASSENTE', 'VECCHIA', 'NUOVA'), 1, 0);
SELECT @ks_priv AS Permessi_su_7, @ks_verok AS VersioneOk, @ks_log AS RegistroOk, @ks_col AS Colonne_su_18, @ks_chiave AS ChiaveOk, @ks_distinta AS DistintaOk, @ks_fun AS FunzioneStatisticheOk, @ks_stato AS RoutineCosti, @ks_modo AS ModoSql;
SELECT MAX(DataCalcolo) AS CostiCalcolatiIl, COUNT(*) AS Costi FROM articoli_costi WHERE DataUltimoCosto IS NOT NULL;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'COSTI_ARTICOLI_DB_PREFLIGHT_OK', 'STOP: precondizioni non soddisfatte') AS Esito, @ks_stato AS RoutineCosti, @ks_modo AS ModoSql;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_stato = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_COSTI_ARTICOLI_1A_routine.sql

```sql
-- GESTIONALE-COSTI-ARTICOLI-1A (routine): AggiornaCostiArticoli usa la stessa regola a 1 mese delle statistiche. Stesso nome, nessun parametro.
-- Non cambia nessun costo: li ricalcola il programma, da Valore Magazzino. Ripetibile. Esito atteso: COSTI_ARTICOLI_DB_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma in SOLA LETTURA:
-- MySQL rifiuta DROP e CREATE (errore 1792), che non possono passare da PREPARE.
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_log = IF(@@global.log_bin = 0 OR @@global.binlog_format <> 'STATEMENT', 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'DataUltimoCosto', 'CostoValorizzazione', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'importo', 'qnt', 'omaggio')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME = 'DataProtocollo' AND DATA_TYPE = 'date') OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Usanelcalcolacosti'))));
SET @ks_chiave = (SELECT COUNT(*) FROM information_schema.STATISTICS s JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = s.TABLE_SCHEMA AND t.TABLE_NAME = s.TABLE_NAME AND t.ENGINE = 'InnoDB' WHERE s.TABLE_SCHEMA = DATABASE() AND s.TABLE_NAME = 'articoli_costi' AND s.INDEX_NAME = 'PRIMARY' AND s.COLUMN_NAME = 'ArticoliId' AND 1 = (SELECT COUNT(*) FROM information_schema.STATISTICS x WHERE x.TABLE_SCHEMA = DATABASE() AND x.TABLE_NAME = 'articoli_costi' AND x.INDEX_NAME = 'PRIMARY'));
SET @ks_distinta = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'DistintaBaseRicalcolaCosti' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- la funzione delle statistiche deve avere la regola a 1 mese letta da taikun il 23/12/2026: e la stessa che si mette nella routine
SET @ks_fun = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CostomedioAcquistoPeriodo' AND r.ROUTINE_TYPE = 'FUNCTION' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('fbd877497f8300d025f103b2538cec4996330e1b08ea9d974b92b87fd415eb26' USING utf8mb4));
SET @ks_stato = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('b3634065008d60b79c8946f59c50cb43445b1f5d4695b53f63f2bbd5e1a658f3' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('9f9fdc3d45ca65bee9636abf2645917a60d53f31f66a75758997996664c3ae5a' USING utf8mb4) THEN 'NUOVA' WHEN MAX(COALESCE(r.ROUTINE_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' ELSE 'DIVERSA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 7 AND @ks_verok = 1 AND @ks_log = 1 AND @ks_col = 18 AND @ks_chiave = 1 AND @ks_distinta = 1 AND @ks_fun = 1 AND @ks_stato IN ('ASSENTE', 'VECCHIA', 'NUOVA'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
-- la routine resta nel modo SQL che ha gia su questo database
SET SESSION sql_mode = @ks_modo;

DROP PROCEDURE IF EXISTS AggiornaCostiArticoli;
DELIMITER $$
CREATE PROCEDURE AggiornaCostiArticoli()
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    IF vPreso = 1 THEN
      DO RELEASE_LOCK(vBlocco);
    END IF;
    RESIGNAL;
  END;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_COSTI_OCCUPATI_RIPROVARE';
  END IF;
  SET vPreso = 1;
  -- con una transazione gia aperta dal programma questa istruzione da errore 1568 e il lavoro altrui resta intatto
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  -- senza acquisti validi e senza distinta nuova non esiste un costo
  DELETE c FROM articoli_costi c
   WHERE NOT EXISTS (SELECT 1 FROM articoli_padcom p WHERE p.articoliid = c.ArticoliId AND p.TipoDistinta IS NOT NULL)
     AND NOT EXISTS (SELECT 1 FROM documentirighe r
                       JOIN documenti d ON d.id = r.DocumentiId
                       JOIN tipodocumenti t ON t.id = d.TipoDocumentiId AND t.Usanelcalcolacosti = 1
                      WHERE r.ArticoliId = c.ArticoliId AND r.importo <> 0 AND r.qnt <> 0 AND r.omaggio = 0 AND d.DataProtocollo IS NOT NULL);
  -- stessa regola di CostomedioAcquistoPeriodo (le statistiche): media delle righe di acquisto nel mese che finisce con ultimo acquisto
  INSERT INTO articoli_costi (ArticoliId, CostoMedio, UltimoCosto, DataUltimoCosto, CostoValorizzazione, DataCalcolo)
  SELECT n.ArticoliId, n.Costo, n.Ultimo, n.DataUltimo, n.Costo, CURDATE()
    FROM (SELECT p.ArticoliId, p.DataUltimo,
                 IFNULL(ROUND(SUM(IF(p.DataProtocollo >= DATE_SUB(p.DataUltimo, INTERVAL 1 MONTH), p.importo, 0)) / NULLIF(SUM(IF(p.DataProtocollo >= DATE_SUB(p.DataUltimo, INTERVAL 1 MONTH), p.qnt, 0)), 0), 5), 0) AS Costo,
                 IFNULL(ROUND(SUM(IF(p.DataProtocollo = p.DataUltimo, p.importo, 0)) / NULLIF(SUM(IF(p.DataProtocollo = p.DataUltimo, p.qnt, 0)), 0), 5), 0) AS Ultimo
            FROM (SELECT r.ArticoliId, r.importo, r.qnt, d.DataProtocollo, MAX(d.DataProtocollo) OVER (PARTITION BY r.ArticoliId) AS DataUltimo
                    FROM documentirighe r
                    JOIN documenti d ON d.id = r.DocumentiId
                    JOIN tipodocumenti t ON t.id = d.TipoDocumentiId AND t.Usanelcalcolacosti = 1
                   WHERE r.importo <> 0 AND r.qnt <> 0 AND r.omaggio = 0 AND d.DataProtocollo IS NOT NULL AND r.ArticoliId IS NOT NULL
                     AND NOT EXISTS (SELECT 1 FROM articoli_padcom q WHERE q.articoliid = r.ArticoliId AND q.TipoDistinta IS NOT NULL)) p
           GROUP BY p.ArticoliId, p.DataUltimo) n
  ON DUPLICATE KEY UPDATE CostoMedio = n.Costo, UltimoCosto = n.Ultimo, DataUltimoCosto = n.DataUltimo, CostoValorizzazione = n.Costo, DataCalcolo = CURDATE();
  -- i prodotti con distinta si rifanno sui costi nuovi, nella stessa transazione
  CALL DistintaBaseRicalcolaCosti();
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_log = IF(@@global.log_bin = 0 OR @@global.binlog_format <> 'STATEMENT', 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'DataUltimoCosto', 'CostoValorizzazione', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'importo', 'qnt', 'omaggio')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME = 'DataProtocollo' AND DATA_TYPE = 'date') OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Usanelcalcolacosti'))));
SET @ks_chiave = (SELECT COUNT(*) FROM information_schema.STATISTICS s JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = s.TABLE_SCHEMA AND t.TABLE_NAME = s.TABLE_NAME AND t.ENGINE = 'InnoDB' WHERE s.TABLE_SCHEMA = DATABASE() AND s.TABLE_NAME = 'articoli_costi' AND s.INDEX_NAME = 'PRIMARY' AND s.COLUMN_NAME = 'ArticoliId' AND 1 = (SELECT COUNT(*) FROM information_schema.STATISTICS x WHERE x.TABLE_SCHEMA = DATABASE() AND x.TABLE_NAME = 'articoli_costi' AND x.INDEX_NAME = 'PRIMARY'));
SET @ks_distinta = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'DistintaBaseRicalcolaCosti' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- la funzione delle statistiche deve avere la regola a 1 mese letta da taikun il 23/12/2026: e la stessa che si mette nella routine
SET @ks_fun = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CostomedioAcquistoPeriodo' AND r.ROUTINE_TYPE = 'FUNCTION' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('fbd877497f8300d025f103b2538cec4996330e1b08ea9d974b92b87fd415eb26' USING utf8mb4));
SET @ks_stato = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('b3634065008d60b79c8946f59c50cb43445b1f5d4695b53f63f2bbd5e1a658f3' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('9f9fdc3d45ca65bee9636abf2645917a60d53f31f66a75758997996664c3ae5a' USING utf8mb4) THEN 'NUOVA' WHEN MAX(COALESCE(r.ROUTINE_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' ELSE 'DIVERSA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 7 AND @ks_verok = 1 AND @ks_log = 1 AND @ks_col = 18 AND @ks_chiave = 1 AND @ks_distinta = 1 AND @ks_fun = 1 AND @ks_stato IN ('ASSENTE', 'VECCHIA', 'NUOVA'), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 'NUOVA', 'COSTI_ARTICOLI_DB_ROUTINE_OK', 'STOP: routine non aggiornata') AS Esito, @ks_stato AS RoutineCosti, @ks_modo AS ModoSql;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_stato = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_COSTI_ARTICOLI_1A_verify.sql

```sql
-- GESTIONALE-COSTI-ARTICOLI-1A (verify, SOLA LETTURA). Esito atteso: COSTI_ARTICOLI_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_log = IF(@@global.log_bin = 0 OR @@global.binlog_format <> 'STATEMENT', 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'DataUltimoCosto', 'CostoValorizzazione', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'importo', 'qnt', 'omaggio')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME = 'DataProtocollo' AND DATA_TYPE = 'date') OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Usanelcalcolacosti'))));
SET @ks_chiave = (SELECT COUNT(*) FROM information_schema.STATISTICS s JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = s.TABLE_SCHEMA AND t.TABLE_NAME = s.TABLE_NAME AND t.ENGINE = 'InnoDB' WHERE s.TABLE_SCHEMA = DATABASE() AND s.TABLE_NAME = 'articoli_costi' AND s.INDEX_NAME = 'PRIMARY' AND s.COLUMN_NAME = 'ArticoliId' AND 1 = (SELECT COUNT(*) FROM information_schema.STATISTICS x WHERE x.TABLE_SCHEMA = DATABASE() AND x.TABLE_NAME = 'articoli_costi' AND x.INDEX_NAME = 'PRIMARY'));
SET @ks_distinta = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'DistintaBaseRicalcolaCosti' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- la funzione delle statistiche deve avere la regola a 1 mese letta da taikun il 23/12/2026: e la stessa che si mette nella routine
SET @ks_fun = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CostomedioAcquistoPeriodo' AND r.ROUTINE_TYPE = 'FUNCTION' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('fbd877497f8300d025f103b2538cec4996330e1b08ea9d974b92b87fd415eb26' USING utf8mb4));
SET @ks_stato = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('b3634065008d60b79c8946f59c50cb43445b1f5d4695b53f63f2bbd5e1a658f3' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('9f9fdc3d45ca65bee9636abf2645917a60d53f31f66a75758997996664c3ae5a' USING utf8mb4) THEN 'NUOVA' WHEN MAX(COALESCE(r.ROUTINE_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' ELSE 'DIVERSA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 7 AND @ks_verok = 1 AND @ks_log = 1 AND @ks_col = 18 AND @ks_chiave = 1 AND @ks_distinta = 1 AND @ks_fun = 1 AND @ks_stato IN ('ASSENTE', 'VECCHIA', 'NUOVA'), 1, 0);
SELECT @ks_priv AS Permessi_su_7, @ks_verok AS VersioneOk, @ks_log AS RegistroOk, @ks_col AS Colonne_su_18, @ks_chiave AS ChiaveOk, @ks_distinta AS DistintaOk, @ks_fun AS FunzioneStatisticheOk, @ks_stato AS RoutineCosti, @ks_modo AS ModoSql;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 'NUOVA', 'COSTI_ARTICOLI_DB_VERIFY_OK', 'STOP: routine non aggiornata') AS Esito, @ks_stato AS RoutineCosti, @ks_modo AS ModoSql;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_stato = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_COSTI_ARTICOLI_1A_rollback.sql

```sql
-- GESTIONALE-COSTI-ARTICOLI-1A (rollback): rimette la routine com era (6 mesi, ultimo costo), senza i commenti. Non tocca i costi gia calcolati.
-- Serve la conferma, eseguita prima nella stessa sessione:  SET @KeepStoreConfirmCostiArticoliRollback = 1;
-- Esito atteso: COSTI_ARTICOLI_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma in SOLA LETTURA:
-- MySQL rifiuta DROP e CREATE (errore 1792), che non possono passare da PREPARE.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmCostiArticoliRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmCostiArticoliRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_log = IF(@@global.log_bin = 0 OR @@global.binlog_format <> 'STATEMENT', 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'DataUltimoCosto', 'CostoValorizzazione', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'importo', 'qnt', 'omaggio')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME = 'DataProtocollo' AND DATA_TYPE = 'date') OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Usanelcalcolacosti'))));
SET @ks_chiave = (SELECT COUNT(*) FROM information_schema.STATISTICS s JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = s.TABLE_SCHEMA AND t.TABLE_NAME = s.TABLE_NAME AND t.ENGINE = 'InnoDB' WHERE s.TABLE_SCHEMA = DATABASE() AND s.TABLE_NAME = 'articoli_costi' AND s.INDEX_NAME = 'PRIMARY' AND s.COLUMN_NAME = 'ArticoliId' AND 1 = (SELECT COUNT(*) FROM information_schema.STATISTICS x WHERE x.TABLE_SCHEMA = DATABASE() AND x.TABLE_NAME = 'articoli_costi' AND x.INDEX_NAME = 'PRIMARY'));
SET @ks_distinta = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'DistintaBaseRicalcolaCosti' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- la funzione delle statistiche deve avere la regola a 1 mese letta da taikun il 23/12/2026: e la stessa che si mette nella routine
SET @ks_fun = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CostomedioAcquistoPeriodo' AND r.ROUTINE_TYPE = 'FUNCTION' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('fbd877497f8300d025f103b2538cec4996330e1b08ea9d974b92b87fd415eb26' USING utf8mb4));
SET @ks_stato = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('b3634065008d60b79c8946f59c50cb43445b1f5d4695b53f63f2bbd5e1a658f3' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('9f9fdc3d45ca65bee9636abf2645917a60d53f31f66a75758997996664c3ae5a' USING utf8mb4) THEN 'NUOVA' WHEN MAX(COALESCE(r.ROUTINE_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' ELSE 'DIVERSA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 7 AND @ks_verok = 1 AND @ks_log = 1 AND @ks_col = 18 AND @ks_chiave = 1 AND @ks_distinta = 1 AND @ks_fun = 1 AND @ks_stato IN ('ASSENTE', 'VECCHIA', 'NUOVA'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmCostiArticoliRollback, 0) = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
-- la routine resta nel modo SQL che ha gia su questo database
SET SESSION sql_mode = @ks_modo;

DROP PROCEDURE IF EXISTS AggiornaCostiArticoli;
DELIMITER $$
CREATE PROCEDURE AggiornaCostiArticoli()
BEGIN
    REPLACE INTO articoli_costi (
        ArticoliId,
        CostoMedio,
        UltimoCosto,
        DataUltimoCosto,
        CostoValorizzazione,
        DataCalcolo
    )
WITH RECURSIVE
DateMin AS (
    SELECT
        r.ArticoliId,
        MIN(d.DataDocumento) AS DataMin
    FROM documentirighe r
    JOIN documenti d ON d.id = r.DocumentiId
    GROUP BY r.ArticoliId
),
Finestre AS (
    SELECT
        dm.ArticoliId,
        CURDATE() AS DataFine,
        DATE_SUB(CURDATE(), INTERVAL 6 MONTH) AS DataInizio,
        dm.DataMin
    FROM DateMin dm
    UNION ALL
    SELECT
        f.ArticoliId,
        f.DataInizio,
        DATE_SUB(f.DataInizio, INTERVAL 6 MONTH),
        f.DataMin
    FROM Finestre f
    WHERE f.DataInizio > f.DataMin
),
FinestreValide AS (
    SELECT
        f.ArticoliId,
        f.DataInizio,
        f.DataFine,
        ROW_NUMBER() OVER (
            PARTITION BY f.ArticoliId
            ORDER BY f.DataFine DESC
        ) AS rn
    FROM Finestre f
    WHERE EXISTS (
        SELECT 1
        FROM documentirighe r
        JOIN documenti d ON d.id = r.DocumentiId
        JOIN tipodocumenti t
            ON t.id = d.TipoDocumentiId
           AND t.Usanelcalcolacosti = 1
        WHERE r.ArticoliId = f.ArticoliId
          AND r.importo <> 0
          AND r.qnt <> 0
          AND r.omaggio = 0
          AND d.DataDocumento BETWEEN f.DataInizio AND f.DataFine
    )
)
    SELECT
        fv.ArticoliId,
        SUM(r.Importo) / SUM(r.qnt) AS CostoMedio,
        0 AS UltimoCosto,
        NULL AS DataUltimoCosto,
        SUM(r.Importo) / SUM(r.qnt) AS CostoValorizzazione,
        CURDATE() AS DataCalcolo
    FROM FinestreValide fv
    JOIN documentirighe r
        ON r.ArticoliId = fv.ArticoliId
    JOIN documenti d
        ON d.id = r.DocumentiId
    JOIN tipodocumenti t
        ON t.id = d.TipoDocumentiId
       AND t.Usanelcalcolacosti = 1
    WHERE fv.rn = 1
      AND r.importo <> 0
      AND r.qnt <> 0
      AND r.omaggio = 0
      AND d.DataDocumento BETWEEN fv.DataInizio AND fv.DataFine
    GROUP BY fv.ArticoliId;
    UPDATE articoli_costi ac
    JOIN (
        SELECT
            r.ArticoliId,
            r.Importo / r.qnt AS UltimoCosto,
            d.DataDocumento AS DataUltimoCosto
        FROM documentirighe r
        JOIN documenti d ON d.id = r.DocumentiId
        JOIN tipodocumenti t
            ON t.id = d.TipoDocumentiId
           AND t.Usanelcalcolacosti = 1
        WHERE r.importo <> 0
          AND r.qnt <> 0
          AND r.omaggio = 0
          AND (r.ArticoliId, d.DataDocumento) IN (
              SELECT
                  r2.ArticoliId,
                  MAX(d2.DataDocumento)
              FROM documentirighe r2
              JOIN documenti d2 ON d2.id = r2.DocumentiId
              JOIN tipodocumenti t2
                  ON t2.id = d2.TipoDocumentiId
                 AND t2.Usanelcalcolacosti = 1
              WHERE r2.importo <> 0
                AND r2.qnt <> 0
                AND r2.omaggio = 0
              GROUP BY r2.ArticoliId
          )
    ) x ON x.ArticoliId = ac.ArticoliId
    SET
        ac.UltimoCosto = x.UltimoCosto,
        ac.DataUltimoCosto = x.DataUltimoCosto;
    UPDATE articoli_costi
    SET CostoValorizzazione =
        CASE
            WHEN UltimoCosto > 0 THEN UltimoCosto
            ELSE CostoMedio
        END;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_log = IF(@@global.log_bin = 0 OR @@global.binlog_format <> 'STATEMENT', 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_costi' AND COLUMN_NAME IN ('ArticoliId', 'CostoMedio', 'UltimoCosto', 'DataUltimoCosto', 'CostoValorizzazione', 'DataCalcolo')) OR (TABLE_NAME = 'articoli_padcom' AND COLUMN_NAME IN ('articoliid', 'TipoDistinta')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'importo', 'qnt', 'omaggio')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME = 'DataProtocollo' AND DATA_TYPE = 'date') OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Usanelcalcolacosti'))));
SET @ks_chiave = (SELECT COUNT(*) FROM information_schema.STATISTICS s JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = s.TABLE_SCHEMA AND t.TABLE_NAME = s.TABLE_NAME AND t.ENGINE = 'InnoDB' WHERE s.TABLE_SCHEMA = DATABASE() AND s.TABLE_NAME = 'articoli_costi' AND s.INDEX_NAME = 'PRIMARY' AND s.COLUMN_NAME = 'ArticoliId' AND 1 = (SELECT COUNT(*) FROM information_schema.STATISTICS x WHERE x.TABLE_SCHEMA = DATABASE() AND x.TABLE_NAME = 'articoli_costi' AND x.INDEX_NAME = 'PRIMARY'));
SET @ks_distinta = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'DistintaBaseRicalcolaCosti' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- la funzione delle statistiche deve avere la regola a 1 mese letta da taikun il 23/12/2026: e la stessa che si mette nella routine
SET @ks_fun = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CostomedioAcquistoPeriodo' AND r.ROUTINE_TYPE = 'FUNCTION' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('fbd877497f8300d025f103b2538cec4996330e1b08ea9d974b92b87fd415eb26' USING utf8mb4));
SET @ks_stato = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('b3634065008d60b79c8946f59c50cb43445b1f5d4695b53f63f2bbd5e1a658f3' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('9f9fdc3d45ca65bee9636abf2645917a60d53f31f66a75758997996664c3ae5a' USING utf8mb4) THEN 'NUOVA' WHEN MAX(COALESCE(r.ROUTINE_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' ELSE 'DIVERSA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'AggiornaCostiArticoli' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 7 AND @ks_verok = 1 AND @ks_log = 1 AND @ks_col = 18 AND @ks_chiave = 1 AND @ks_distinta = 1 AND @ks_fun = 1 AND @ks_stato IN ('ASSENTE', 'VECCHIA', 'NUOVA'), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_stato = 'VECCHIA', 'COSTI_ARTICOLI_DB_ROLLBACK_OK', 'STOP: routine non ripristinata') AS Esito, @ks_stato AS RoutineCosti, @ks_modo AS ModoSql;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_stato = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
SET @KeepStoreConfirmCostiArticoliRollback = NULL;
```

## 4. Articoli in magazzino senza fatture, taglie e colori (GESTIONALE-VALORE-MAGAZZINO-PREZZO-1A e GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A)

Decisione del PO (24/12/2026): «Per i 121 articoli usa il prezzo d'acquisto della scheda». Le due viste di Valore Magazzino (`valoremagazzino`, `valoremagazzinotc`) danno a chi **non ha nessun costo calcolato** il «Prezzo acquisto» della scheda articolo. Il prezzo si legge al momento, senza copie: se cambia in scheda, il valore cambia; quando arriva la prima fattura e si aggiornano i costi, vince il costo a 1 mese. Non cambiano dati, routine o programma.

**Taglie e colori (blocchi `1B`).** La vista `valoremagazzinotc` moltiplicava i pezzi di ogni variante per il numero di righe di giacenza dell'articolo, lasciava fuori la giacenza «Unico» e gli articoli presenti solo nel secondo magazzino. Ora mostra una riga per ogni riga di giacenza, come la vista senza varianti: codice ed EAN della variante, o quelli dell'articolo per «Unico» e per le varianti cancellate. I blocchi `1B` **sostituiscono** gli `1A`: si eseguono anche se gli `1A` sono già stati eseguiti (la vista risulta `INTERMEDIA`), e per un'azienda senza taglie e colori non cambia nessun numero.

**Stato:** provato sul LAB con `Tools/Test-ValoreMagazzinoDb.ps1`. I blocchi `1A` sono già stati eseguiti dal PO su `taikun` (24/12/2026); i blocchi `1B` qui sotto: **ESEGUITI dal PO il 24/12/2026** (riferito dal PO, verify non riletto).

| Sul LAB (copia del 23/12/2026) | Prima | Dopo |
|---|---|---|
| Articoli in magazzino senza fatture | 121 a zero | 116 col prezzo della scheda, 5 a zero (nessun prezzo) |
| Valore del magazzino, costi ricalcolati | 100.514,29 | 105.877,69 |

**Come si riconoscono nella schermata:** «Costo medio» e «Ultimo costo» a zero, data del calcolo vuota, costo di valorizzazione pieno.

**Come si esegue:** come alla sezione 2, collegati come `ks_taikun`: **preflight**, **viste**, **verify**; poi «Valore Magazzino» e «Aggiorna». Ogni blocco si ferma se database, utente o testo delle viste non sono quelli attesi; se ci si ferma a metà si rilancia. Il **rollback** torna alle viste dei blocchi `1A` (prezzo della scheda sì, taglie e colori come prima) e chiede `SET @KeepStoreConfirmValoreMagazzinoRollback = 1;`.

**Limiti.** Finché i costi non vengono aggiornati, anche gli articoli con fatture ma senza costo calcolato (175 sulla copia) usano il prezzo della scheda. Un articolo comprato e poi stornato del tutto resta a zero. Il prezzo della scheda è quello scritto a mano: il programma non può sapere se è vecchio.

## 20261224_VALORE_MAGAZZINO_1B_preflight.sql

```sql
-- GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A (preflight, SOLA LETTURA). Esito atteso: VALORE_MAGAZZINO_DB_PREFLIGHT_OK.
-- Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'CREATE VIEW', 'SHOW VIEW', 'DROP'));
-- le viste di partenza devono essere quelle lette da taikun il 23/12/2026 (VECCHIA), quelle dei blocchi 1A (INTERMEDIA) o quelle nuove
SET @ks_vm = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('1b4f95e6fc94d51775c7e765ed0ec171a7a7e57f2105bfd97b061c9a9289c571' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('340264656f927d8ff79cb238702ec879ca7c2eb6ba105892aea8a21efc2d7f7f' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzino');
SET @ks_vt = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('ef6d5ae56b6ae9ac04432454e862e4ad31a2147a988eda023e5a91c932fae559' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('33edbea07b4b3077423cfe7005e12ea9afaed3c8f313079c64b31ae4ef57bc55' USING utf8mb4) THEN 'INTERMEDIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('01b6ff8155b78ec0bf5387dfe3f1c56d8daf89e05b4466e2f05d40f6e0e46460' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzinotc');
SET @ks_pre = IF(@ks_priv = 4 AND @ks_vm IN ('VECCHIA', 'NUOVA') AND @ks_vt IN ('VECCHIA', 'INTERMEDIA', 'NUOVA'), 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_vm AS VistaValoreMagazzino, @ks_vt AS VistaTaglieColori;
SELECT v.TABLE_NAME AS Vista, v.DEFINER AS Proprietario, v.SECURITY_TYPE AS Sicurezza FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME IN ('valoremagazzino', 'valoremagazzinotc');
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT COUNT(*) AS ArticoliInMagazzino, SUM(c.ArticoliId IS NULL AND a.PrezzoAcquisto > 0) AS SenzaCostoConPrezzoInScheda, ROUND(SUM(IF(c.ArticoliId IS NULL AND a.PrezzoAcquisto > 0, g.Giacenza * a.PrezzoAcquisto, 0)), 2) AS ValoreDaScheda, SUM(c.ArticoliId IS NULL AND COALESCE(a.PrezzoAcquisto, 0) <= 0) AS SenzaCostoESenzaPrezzo, (SELECT ROUND(SUM(m.TotaleMagazzino), 2) FROM valoremagazzino m WHERE m.Abilitato = 1) AS ValoreMostratoDallaSchermata FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id WHERE g.Giacenza > 0 AND a.Abilitato = 1', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'VALORE_MAGAZZINO_DB_PREFLIGHT_OK', 'STOP: precondizioni non soddisfatte') AS Esito, @ks_vm AS VistaValoreMagazzino, @ks_vt AS VistaTaglieColori;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_vm = NULL;
SET @ks_vt = NULL;
```

## 20261224_VALORE_MAGAZZINO_1B_viste.sql

```sql
-- GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A (viste): gli articoli in magazzino senza costo valgono il prezzo di acquisto della scheda, come nella Distinta base;
-- con taglie e colori ogni riga di giacenza conta una volta sola.
-- Cambia solo le due viste di Valore Magazzino; nessun dato. Ripetibile. Esito atteso: VALORE_MAGAZZINO_DB_VISTE_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'CREATE VIEW', 'SHOW VIEW', 'DROP'));
-- le viste di partenza devono essere quelle lette da taikun il 23/12/2026 (VECCHIA), quelle dei blocchi 1A (INTERMEDIA) o quelle nuove
SET @ks_vm = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('1b4f95e6fc94d51775c7e765ed0ec171a7a7e57f2105bfd97b061c9a9289c571' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('340264656f927d8ff79cb238702ec879ca7c2eb6ba105892aea8a21efc2d7f7f' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzino');
SET @ks_vt = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('ef6d5ae56b6ae9ac04432454e862e4ad31a2147a988eda023e5a91c932fae559' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('33edbea07b4b3077423cfe7005e12ea9afaed3c8f313079c64b31ae4ef57bc55' USING utf8mb4) THEN 'INTERMEDIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('01b6ff8155b78ec0bf5387dfe3f1c56d8daf89e05b4466e2f05d40f6e0e46460' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzinotc');
SET @ks_pre = IF(@ks_priv = 4 AND @ks_vm IN ('VECCHIA', 'NUOVA') AND @ks_vt IN ('VECCHIA', 'INTERMEDIA', 'NUOVA'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW valoremagazzino AS SELECT a.Codice AS Codice, a.Ean AS Ean, a.Descrizione1 AS Descrizione1, a.Abilitato AS Abilitato, a.MarcheId AS Marcheid, a.SettoriId AS Settoriid, a.CategorieId AS CategorieId, a.TipologieId AS Tipologieid, a.GruppiId AS GruppiId, a.SottoGruppiId AS SottogruppiId, g.Giacenza AS Giacenza, IFNULL(c.CostoMedio, 0) AS CostoMedio, IFNULL(c.UltimoCosto, 0) AS UltimoCosto, IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) AS CostoValorizzazione, c.DataCalcolo AS DataCalcolo, CASE WHEN g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) <= 0 THEN 0 ELSE g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) END AS TotaleMagazzino FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id WHERE g.Giacenza > 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW valoremagazzinotc AS SELECT COALESCE(CONCAT(CONVERT(a.Codice USING utf8mb4), CONVERT(k.Descrizione USING utf8mb4), CONVERT(l.Descrizione USING utf8mb4)), a.Codice) AS Codice, COALESCE(t.Barcode, a.Ean) AS Ean, a.Descrizione1 AS Descrizione1, a.Abilitato AS Abilitato, a.MarcheId AS Marcheid, a.SettoriId AS Settoriid, a.CategorieId AS CategorieId, a.TipologieId AS Tipologieid, a.GruppiId AS GruppiId, a.SottoGruppiId AS SottogruppiId, g.Giacenza AS Giacenza, IFNULL(c.CostoMedio, 0) AS CostoMedio, IFNULL(c.UltimoCosto, 0) AS UltimoCosto, IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) AS CostoValorizzazione, c.DataCalcolo AS DataCalcolo, CASE WHEN g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) <= 0 THEN 0 ELSE g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) END AS TotaleMagazzino FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id LEFT JOIN articoli_tagliecolori t ON t.id = g.TCid AND t.ArticoliId = g.ArticoliId LEFT JOIN colori k ON k.id = t.ColoreId LEFT JOIN taglie l ON l.id = t.TagliaId WHERE g.Giacenza > 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'CREATE VIEW', 'SHOW VIEW', 'DROP'));
-- le viste di partenza devono essere quelle lette da taikun il 23/12/2026 (VECCHIA), quelle dei blocchi 1A (INTERMEDIA) o quelle nuove
SET @ks_vm = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('1b4f95e6fc94d51775c7e765ed0ec171a7a7e57f2105bfd97b061c9a9289c571' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('340264656f927d8ff79cb238702ec879ca7c2eb6ba105892aea8a21efc2d7f7f' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzino');
SET @ks_vt = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('ef6d5ae56b6ae9ac04432454e862e4ad31a2147a988eda023e5a91c932fae559' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('33edbea07b4b3077423cfe7005e12ea9afaed3c8f313079c64b31ae4ef57bc55' USING utf8mb4) THEN 'INTERMEDIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('01b6ff8155b78ec0bf5387dfe3f1c56d8daf89e05b4466e2f05d40f6e0e46460' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzinotc');
SET @ks_pre = IF(@ks_priv = 4 AND @ks_vm IN ('VECCHIA', 'NUOVA') AND @ks_vt IN ('VECCHIA', 'INTERMEDIA', 'NUOVA'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT COUNT(*) AS ArticoliInMagazzino, SUM(c.ArticoliId IS NULL AND a.PrezzoAcquisto > 0) AS SenzaCostoConPrezzoInScheda, ROUND(SUM(IF(c.ArticoliId IS NULL AND a.PrezzoAcquisto > 0, g.Giacenza * a.PrezzoAcquisto, 0)), 2) AS ValoreDaScheda, SUM(c.ArticoliId IS NULL AND COALESCE(a.PrezzoAcquisto, 0) <= 0) AS SenzaCostoESenzaPrezzo, (SELECT ROUND(SUM(m.TotaleMagazzino), 2) FROM valoremagazzino m WHERE m.Abilitato = 1) AS ValoreMostratoDallaSchermata FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id WHERE g.Giacenza > 0 AND a.Abilitato = 1', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_vm = 'NUOVA' AND @ks_vt = 'NUOVA', 'VALORE_MAGAZZINO_DB_VISTE_OK', 'STOP: viste non aggiornate') AS Esito, @ks_vm AS VistaValoreMagazzino, @ks_vt AS VistaTaglieColori;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_vm = NULL;
SET @ks_vt = NULL;
```

## 20261224_VALORE_MAGAZZINO_1B_verify.sql

```sql
-- GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A (verify, SOLA LETTURA). Esito atteso: VALORE_MAGAZZINO_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'CREATE VIEW', 'SHOW VIEW', 'DROP'));
-- le viste di partenza devono essere quelle lette da taikun il 23/12/2026 (VECCHIA), quelle dei blocchi 1A (INTERMEDIA) o quelle nuove
SET @ks_vm = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('1b4f95e6fc94d51775c7e765ed0ec171a7a7e57f2105bfd97b061c9a9289c571' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('340264656f927d8ff79cb238702ec879ca7c2eb6ba105892aea8a21efc2d7f7f' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzino');
SET @ks_vt = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('ef6d5ae56b6ae9ac04432454e862e4ad31a2147a988eda023e5a91c932fae559' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('33edbea07b4b3077423cfe7005e12ea9afaed3c8f313079c64b31ae4ef57bc55' USING utf8mb4) THEN 'INTERMEDIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('01b6ff8155b78ec0bf5387dfe3f1c56d8daf89e05b4466e2f05d40f6e0e46460' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzinotc');
SET @ks_pre = IF(@ks_priv = 4 AND @ks_vm IN ('VECCHIA', 'NUOVA') AND @ks_vt IN ('VECCHIA', 'INTERMEDIA', 'NUOVA'), 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_vm AS VistaValoreMagazzino, @ks_vt AS VistaTaglieColori;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT COUNT(*) AS ArticoliInMagazzino, SUM(c.ArticoliId IS NULL AND a.PrezzoAcquisto > 0) AS SenzaCostoConPrezzoInScheda, ROUND(SUM(IF(c.ArticoliId IS NULL AND a.PrezzoAcquisto > 0, g.Giacenza * a.PrezzoAcquisto, 0)), 2) AS ValoreDaScheda, SUM(c.ArticoliId IS NULL AND COALESCE(a.PrezzoAcquisto, 0) <= 0) AS SenzaCostoESenzaPrezzo, (SELECT ROUND(SUM(m.TotaleMagazzino), 2) FROM valoremagazzino m WHERE m.Abilitato = 1) AS ValoreMostratoDallaSchermata FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id WHERE g.Giacenza > 0 AND a.Abilitato = 1', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_vm = 'NUOVA' AND @ks_vt = 'NUOVA', 'VALORE_MAGAZZINO_DB_VERIFY_OK', 'STOP: viste non aggiornate') AS Esito, @ks_vm AS VistaValoreMagazzino, @ks_vt AS VistaTaglieColori;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_vm = NULL;
SET @ks_vt = NULL;
```

## 20261224_VALORE_MAGAZZINO_1B_rollback.sql

```sql
-- GESTIONALE-COSTO-SCHEDA-E-TAGLIE-1A (rollback): rimette le due viste dei blocchi 1A (prezzo della scheda, taglie e colori come prima). Serve la conferma, eseguita prima nella stessa sessione:
--   SET @KeepStoreConfirmValoreMagazzinoRollback = 1;
-- Esito atteso: VALORE_MAGAZZINO_DB_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmValoreMagazzinoRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'CREATE VIEW', 'SHOW VIEW', 'DROP'));
-- le viste di partenza devono essere quelle lette da taikun il 23/12/2026 (VECCHIA), quelle dei blocchi 1A (INTERMEDIA) o quelle nuove
SET @ks_vm = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('1b4f95e6fc94d51775c7e765ed0ec171a7a7e57f2105bfd97b061c9a9289c571' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('340264656f927d8ff79cb238702ec879ca7c2eb6ba105892aea8a21efc2d7f7f' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzino');
SET @ks_vt = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('ef6d5ae56b6ae9ac04432454e862e4ad31a2147a988eda023e5a91c932fae559' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('33edbea07b4b3077423cfe7005e12ea9afaed3c8f313079c64b31ae4ef57bc55' USING utf8mb4) THEN 'INTERMEDIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('01b6ff8155b78ec0bf5387dfe3f1c56d8daf89e05b4466e2f05d40f6e0e46460' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzinotc');
SET @ks_pre = IF(@ks_priv = 4 AND @ks_vm IN ('VECCHIA', 'NUOVA') AND @ks_vt IN ('VECCHIA', 'INTERMEDIA', 'NUOVA'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmValoreMagazzinoRollback, 0) = 1, IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW valoremagazzino AS SELECT a.Codice AS Codice, a.Ean AS Ean, a.Descrizione1 AS Descrizione1, a.Abilitato AS Abilitato, a.MarcheId AS Marcheid, a.SettoriId AS Settoriid, a.CategorieId AS CategorieId, a.TipologieId AS Tipologieid, a.GruppiId AS GruppiId, a.SottoGruppiId AS SottogruppiId, g.Giacenza AS Giacenza, IFNULL(c.CostoMedio, 0) AS CostoMedio, IFNULL(c.UltimoCosto, 0) AS UltimoCosto, IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) AS CostoValorizzazione, c.DataCalcolo AS DataCalcolo, CASE WHEN g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) <= 0 THEN 0 ELSE g.Giacenza * IFNULL(c.CostoValorizzazione, IF(a.PrezzoAcquisto > 0, ROUND(CAST(a.PrezzoAcquisto AS DECIMAL(20,8)), 5), 0)) END AS TotaleMagazzino FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id LEFT JOIN articoli_costi c ON c.ArticoliId = a.id WHERE g.Giacenza > 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmValoreMagazzinoRollback, 0) = 1, IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW valoremagazzinotc AS SELECT v.Sku AS Codice, v.Barcode AS Ean, a.Descrizione1 AS Descrizione1, a.Abilitato AS Abilitato, a.MarcheId AS Marcheid, a.SettoriId AS Settoriid, a.CategorieId AS CategorieId, a.TipologieId AS Tipologieid, a.GruppiId AS GruppiId, a.SottoGruppiId AS SottogruppiId, SUM(v.Giacenza) AS Giacenza, IFNULL(c.CostoMedio, 0) AS CostoMedio, IFNULL(c.UltimoCosto, 0) AS UltimoCosto, IFNULL(c.CostoValorizzazione, IF(MAX(a.PrezzoAcquisto) > 0, ROUND(CAST(MAX(a.PrezzoAcquisto) AS DECIMAL(20,8)), 5), 0)) AS CostoValorizzazione, c.DataCalcolo AS DataCalcolo, CASE WHEN SUM(v.Giacenza) * IFNULL(c.CostoValorizzazione, IF(MAX(a.PrezzoAcquisto) > 0, ROUND(CAST(MAX(a.PrezzoAcquisto) AS DECIMAL(20,8)), 5), 0)) <= 0 THEN 0 ELSE SUM(v.Giacenza) * IFNULL(c.CostoValorizzazione, IF(MAX(a.PrezzoAcquisto) > 0, ROUND(CAST(MAX(a.PrezzoAcquisto) AS DECIMAL(20,8)), 5), 0)) END AS TotaleMagazzino FROM articoli a LEFT JOIN articoli_giacenze g ON a.id = g.ArticoliId LEFT JOIN articoli_costi c ON a.id = c.ArticoliId LEFT JOIN varticoli_tagliacolore_giacenza v ON a.id = v.ArticoliId WHERE g.MagazziniId = 1 GROUP BY v.Sku, v.Barcode, a.Descrizione1, a.Abilitato, a.MarcheId, a.SettoriId, a.CategorieId, a.TipologieId, a.GruppiId, a.SottoGruppiId, c.CostoMedio, c.UltimoCosto, c.CostoValorizzazione, c.DataCalcolo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'CREATE VIEW', 'SHOW VIEW', 'DROP'));
-- le viste di partenza devono essere quelle lette da taikun il 23/12/2026 (VECCHIA), quelle dei blocchi 1A (INTERMEDIA) o quelle nuove
SET @ks_vm = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('1b4f95e6fc94d51775c7e765ed0ec171a7a7e57f2105bfd97b061c9a9289c571' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('340264656f927d8ff79cb238702ec879ca7c2eb6ba105892aea8a21efc2d7f7f' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzino');
SET @ks_vt = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(COALESCE(v.VIEW_DEFINITION, '')) = '' THEN 'NON_LEGGIBILE' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('ef6d5ae56b6ae9ac04432454e862e4ad31a2147a988eda023e5a91c932fae559' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('33edbea07b4b3077423cfe7005e12ea9afaed3c8f313079c64b31ae4ef57bc55' USING utf8mb4) THEN 'INTERMEDIA' WHEN MAX(SHA2(LOWER(REGEXP_REPLACE(REPLACE(CONVERT(v.VIEW_DEFINITION USING utf8mb4), CONCAT('`', DATABASE(), '`.'), ''), '[[:space:]]+', '')), 256)) = CONVERT('01b6ff8155b78ec0bf5387dfe3f1c56d8daf89e05b4466e2f05d40f6e0e46460' USING utf8mb4) THEN 'NUOVA' ELSE 'DIVERSA' END FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME = 'valoremagazzinotc');
SET @ks_pre = IF(@ks_priv = 4 AND @ks_vm IN ('VECCHIA', 'NUOVA') AND @ks_vt IN ('VECCHIA', 'INTERMEDIA', 'NUOVA'), 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_vm = 'NUOVA' AND @ks_vt = 'INTERMEDIA', 'VALORE_MAGAZZINO_DB_ROLLBACK_OK', 'STOP: viste non ripristinate') AS Esito, @ks_vm AS VistaValoreMagazzino, @ks_vt AS VistaTaglieColori;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_vm = NULL;
SET @ks_vt = NULL;
SET @KeepStoreConfirmValoreMagazzinoRollback = NULL;
```
