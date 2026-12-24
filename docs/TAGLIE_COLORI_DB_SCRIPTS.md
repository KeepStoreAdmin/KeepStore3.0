# Taglie e colori: script del database (GESTIONALE-TAGLIE-COLORI-BASE-1A)

Serve al gestionale con taglie e colori attivi: il codice a barre della variante viene riconosciuto (banco e documenti) e l'inventario tiene un conteggio per ogni variante. Con taglie e colori spenti non cambia niente.

**Stato:** provato sul LAB (copia di `taikun` del 23/12/2026), andata, ripetizione e ritorno. **Eseguito su `taikun` dal PO il 25/12/2026** (verify OK riferito dal PO); altri database allineati lo stesso giorno (riferito dal PO).

## 1. Che cosa cambia

| Oggetto | Prima | Dopo |
|---|---|---|
| `articoli_inventariati` | un conteggio per articolo | un conteggio per articolo e variante (campo nuovo `TCid`); i conteggi di oggi restano dove sono |
| `vlistainventario_tc` | mancavano gli articoli senza varianti | li comprende, una riga per variante e magazzino, con in piu `TCid` |
| `vlistainventario_std`, `vlistainventario` | conteggio unito per articolo | conteggio unito per articolo e variante; stesse colonne |
| `cercaarticolo` | errore sul codice a barre della variante | la trova; stesso nome, stessi parametri, stesse colonne |
| `articoli_tagliecolori` | le varianti nuove partivano da numeri gia citati da documenti del 2017-2019 | partono dopo ogni numero gia usato |

## 2. Campo nuovo (dichiarazione)

| Tabella | Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|---|
| `articoli_inventariati` | `TCid` | int | -1 | no | numero della variante (`articoli_tagliecolori.id`); -1 = articolo senza taglia e colore |

La chiave unica `Articolo` passa da (`ArticoliId`) a (`ArticoliId`, `TCid`).

## 3. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
2. Eseguire, uno alla volta: **preflight** (sola lettura), **forward**, **routine**, **verify** (sola lettura). Ogni blocco finisce con un esito `TAGLIE_COLORI_DB_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
3. Lanciare l'allineamento di Enzo per gli altri database.
4. Installare la versione nuova del gestionale su tutte le postazioni e **solo dopo** accendere «taglie e colori» per un'azienda.

L'ordine fra script e programma nuovo e libero finche taglie e colori sono spenti. **Non accendere taglie e colori con il programma vecchio**: salvando l'inventario scriverebbe lo stesso conteggio su tutte le varianti e la vendita al banco le scaricherebbe tutte.

Ogni blocco controlla da solo database e utente (confronto esatto) e si ferma se tabella, viste o routine non sono quelle attese. I blocchi sono ripetibili. Il **rollback** chiede la conferma `SET @KeepStoreConfirmTaglieColoriRollback = 1;` e si rifiuta se esistono gia conteggi per variante.

## 4. Limiti dichiarati

- Il conteggio resta uno per articolo o variante, non per magazzino: con la stessa merce in due magazzini «Aggiorna tutte» salta quelle righe e lo dice; si scrive il conteggio sulla riga del magazzino giusto.
- La numerazione delle varianti e un valore del singolo database: su un database nuovo e vuoto non serve.

## 20261224_TAGLIE_COLORI_1A_preflight.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-BASE-1A (preflight, SOLA LETTURA). Esito atteso: TAGLIE_COLORI_DB_PREFLIGHT_OK.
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_10, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_16, @ks_tab AS TabellaInventario, @ks_v1 AS VistaGenerale, @ks_v2 AS VistaSenzaTaglie, @ks_v3 AS VistaTaglie, @ks_rou AS RoutineCerca, @ks_modo AS ModoSql;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'TAGLIE_COLORI_DB_PREFLIGHT_OK', 'STOP: precondizioni non soddisfatte') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_col = NULL;
SET @ks_colok = NULL;
SET @ks_idx = NULL;
SET @ks_tab = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @ks_v3 = NULL;
SET @ks_rou = NULL;
SET @ks_modo = NULL;
SET @ks_next = NULL;
```

## 20261224_TAGLIE_COLORI_1A_forward.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-BASE-1A (forward): conteggio d'inventario per variante, tre viste, numerazione delle varianti nuove.
-- Ripetibile. Nessun dato cambia. Esito atteso: TAGLIE_COLORI_DB_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SET SESSION lock_wait_timeout = 10;

-- PASSO 1, colonna e chiave insieme: la chiave Articolo serve al legame con articoli, da sola non si puo togliere (errore 1553)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_tab = 'VECCHIA', 'ALTER TABLE articoli_inventariati ADD COLUMN TCid int NOT NULL DEFAULT -1, DROP INDEX Articolo, ADD UNIQUE INDEX Articolo (ArticoliId, TCid)', 'SELECT ''articoli_inventariati: gia aggiornata'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 2, viste
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW vlistainventario AS select settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, s.id AS id, s.Codice AS Codice, s.Ean AS Ean, s.Descrizione1 AS Descrizione1, g.MagazziniId AS MagazziniId, magazzini.Descrizione AS Magazzino, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.InOrdine, 0) AS InOrdine, ifnull(g.Impegnata, 0) AS Impegnata, ifnull(tc.TagliaColore, '''') AS TagliaColore, ifnull(tc.id, -1) AS TCid, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s join articoli_giacenze g on g.ArticoliId = s.id join vtagliecolori tc on g.TCid = tc.id left join magazzini on g.MagazziniId = magazzini.id left join articoli_inventariati inv on inv.ArticoliId = s.id and inv.TCid = g.TCid left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id union select settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, s.id AS id, s.Codice AS Codice, s.Ean AS Ean, s.Descrizione1 AS Descrizione1, g.MagazziniId AS MagazziniId, magazzini.Descrizione AS Magazzino, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.InOrdine, 0) AS InOrdine, ifnull(g.Impegnata, 0) AS Impegnata, '''' AS TagliaColore, -1 AS TCid, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s join articoli_giacenze g on g.ArticoliId = s.id and g.TCid = -1 left join magazzini on g.MagazziniId = magazzini.id left join articoli_inventariati inv on inv.ArticoliId = s.id and inv.TCid = -1 left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id where g.ArticoliId in (select a.id from articoli a join articoli_giacenze x on a.id = x.ArticoliId join vtagliecolori on x.TCid = vtagliecolori.id) is false', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW vlistainventario_std AS select settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, s.id AS id, s.Codice AS Codice, s.Ean AS Ean, s.Descrizione1 AS Descrizione1, g.MagazziniId AS MagazziniId, magazzini.Descrizione AS Magazzino, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.InOrdine, 0) AS InOrdine, ifnull(g.Impegnata, 0) AS Impegnata, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s left join articoli_giacenze g on g.ArticoliId = s.id left join magazzini on g.MagazziniId = magazzini.id left join articoli_inventariati inv on inv.ArticoliId = s.id and inv.TCid = ifnull(g.TCid, -1) left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW vlistainventario_tc AS select s.id AS id, s.Codice AS Codice, s.Descrizione1 AS Descrizione1, settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, coalesce(convert(v.Barcode using utf8mb4), s.Ean) AS Barcode, coalesce(v.Sku, ''NOSKU'') AS Sku, coalesce(v.TagliaId, -1) AS Taglia, coalesce(v.ColoreId, -1) AS Colore, ifnull(v.MagazziniId, g.MagazziniId) AS MagazziniId, ifnull(ifnull(v.Giacenza, g.Giacenza), 0) AS Giacenza, ifnull(ifnull(v.Inordine, g.InOrdine), 0) AS InOrdine, ifnull(ifnull(v.Impegnata, g.Impegnata), 0) AS Impegnata, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato, ifnull(v.id, -1) AS TCid from articoli s left join varticoli_tagliacolore_giacenza v on v.ArticoliId = s.id left join articoli_giacenze g on v.id is null and g.ArticoliId = s.id and g.TCid = -1 left join articoli_inventariati inv on inv.ArticoliId = s.id and inv.TCid = ifnull(v.id, -1) left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id where s.Abilitato = 1', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 3, le varianti nuove partono dopo ogni numero gia citato da documenti, movimenti e carrelli
SET @ks_next = 1 + GREATEST((SELECT COALESCE(MAX(id), 0) FROM articoli_tagliecolori), (SELECT COALESCE(MAX(TCid), 0) FROM articoli_giacenze), (SELECT COALESCE(MAX(TCid), 0) FROM documentirighe), (SELECT COALESCE(MAX(TCid), 0) FROM logmovimentiarticoli), (SELECT COALESCE(MAX(TCid), 0) FROM movimentimagazzino), (SELECT COALESCE(MAX(TCid), 0) FROM carrello), (SELECT COALESCE(MAX(TCid), 0) FROM offertedettaglio), (SELECT COALESCE(MAX(TCid), 0) FROM articoli_arrivi), (SELECT COALESCE(MAX(TCid), 0) FROM articoli_listini));
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, CONCAT('ALTER TABLE articoli_tagliecolori AUTO_INCREMENT = ', @ks_next), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_10, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_16, @ks_tab AS TabellaInventario, @ks_v1 AS VistaGenerale, @ks_v2 AS VistaSenzaTaglie, @ks_v3 AS VistaTaglie, @ks_rou AS RoutineCerca, @ks_modo AS ModoSql;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tab = 'NUOVA' AND @ks_v1 = 'NUOVA' AND @ks_v2 = 'NUOVA' AND @ks_v3 = 'NUOVA', 'TAGLIE_COLORI_DB_FORWARD_OK', 'STOP: aggiornamento incompleto') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_col = NULL;
SET @ks_colok = NULL;
SET @ks_idx = NULL;
SET @ks_tab = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @ks_v3 = NULL;
SET @ks_rou = NULL;
SET @ks_modo = NULL;
SET @ks_next = NULL;
```

## 20261224_TAGLIE_COLORI_1A_routine.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-BASE-1A (routine): cercaarticolo trova il codice a barre della variante. Stesso nome, stessi parametri, stesse colonne.
-- Ripetibile. Esito atteso: TAGLIE_COLORI_DB_ROUTINE_OK.
-- MySQL non accetta DROP e CREATE PROCEDURE in PREPARE: se il controllo non passa la sessione resta in SOLA LETTURA e MySQL li rifiuta (errore 1792).

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND 1 = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
-- la routine resta nel modo SQL che ha gia su questo database
SET SESSION sql_mode = @ks_modo;

DROP PROCEDURE IF EXISTS cercaarticolo;
DELIMITER $$
CREATE PROCEDURE cercaarticolo(IN pCode VARCHAR(100),in pRicXCodice int)
root:BEGIN
	DECLARE trovato INT;

	if pCode like '.serv%' then
		SELECT (FLOOR(RAND() * (-1 -10000000 + 1)) + -1) as id,pCode as codice,pCode as ean,-1 as tagliacoloreid,
		'' as descrizione1,'' as descrizione2,0 as peso,
		(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al) as iva,
		(select Codice from iva where id=(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) as CodiceIva,
		(SELECT Valore FROM iva WHERE id=(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS ValoreIva,
		(SELECT Descrizione FROM iva WHERE id=(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS DescrIva,
		(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al) AS IvaAcq,
		(SELECT Codice FROM iva WHERE id=(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS CodiceIvaAcq,
		(SELECT Valore FROM iva WHERE id=(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS ValoreIvaAcq,
		(SELECT Descrizione FROM iva WHERE id=(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS DescrIvaAcq,
		0, 'PZ', 'SERV' AS retcode;
		LEAVE root;
	end if;

	if pRicXCodice>0 then
		SELECT COUNT(id) INTO trovato FROM articoli WHERE ean=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice as CodiceIva,
			iva.Valore as ValoreIva,
			iva.Descrizione as DescrIva,
			IvaAcq,
			acq.Codice as CodiceIvaAcq,
			acq.Valore as ValoreIvaAcq,
			acq.Descrizione as DescrIvaAcq,
			IdIvaReverseCharge, umid, 'EAN' AS retcode
			FROM articoli
			Left join iva on articoli.iva=iva.id
			left join iva Acq on articoli.IvaAcq=Acq.id
			WHERE ean=pcode and articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(id) INTO trovato FROM articoli WHERE codice=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid, 'CODICE' AS retcode
			FROM articoli
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE articoli.codice=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(*) INTO trovato FROM vArticoli_TagliaColore_Giacenza WHERE barcode=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT DISTINCT articoli.id, pCode as Ean, articoli_tagliecolori.Sku AS codice,articoli_tagliecolori.id AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'BARCODE' AS retcode
			FROM articoli
			LEFT JOIN vArticoli_TagliaColore_Giacenza as articoli_tagliecolori ON articoli_tagliecolori.ArticoliId=articoli.id
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE Barcode=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(Id) INTO trovato FROM vArticoli_TagliaColore_Giacenza WHERE sku=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT distinct articoli.id, vtc.barcode AS Ean,
			vtc.Sku AS Codice,
			vtc.id AS TagliaColoreId,
			Descrizione1,
			Descrizione2,
			peso,
			articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'SKU' AS retcode
			FROM articoli
				INNER JOIN vArticoli_TagliaColore_Giacenza vTC ON articoli.id=vTC.ArticoliId
				LEFT JOIN iva ON articoli.iva=iva.id
				LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE vtc.sku=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
	else
		SELECT COUNT(id) INTO trovato FROM articoli WHERE codice=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid, 'CODICE' AS retcode
			FROM articoli
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE articoli.codice=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(id) INTO trovato FROM articoli WHERE ean=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid, 'EAN' AS retcode
			FROM articoli
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE ean=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(*) INTO trovato FROM vArticoli_TagliaColore_Giacenza WHERE barcode=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT DISTINCT articoli.id, pCode AS Ean, articoli_tagliecolori.Sku AS codice,articoli_tagliecolori.id AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'BARCODE' AS retcode
			FROM articoli
			LEFT JOIN vArticoli_TagliaColore_Giacenza AS articoli_tagliecolori ON articoli_tagliecolori.ArticoliId=articoli.id
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE Barcode=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(Id) INTO trovato FROM vArticoli_TagliaColore_Giacenza WHERE sku=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT distinct articoli.id, vtc.barcode AS Ean,
			vtc.Sku AS Codice,
			vtc.id AS TagliaColoreId,
			Descrizione1,
			Descrizione2,
			peso,
			articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'SKU' AS retcode
			FROM articoli
				INNER JOIN vArticoli_TagliaColore_Giacenza vTC ON articoli.id=vTC.ArticoliId
				LEFT JOIN iva ON articoli.iva=iva.id
				LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE vtc.sku=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
	end if;
    END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;

SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_rou = 'NUOVA', 'TAGLIE_COLORI_DB_ROUTINE_OK', 'STOP: routine non aggiornata') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_col = NULL;
SET @ks_colok = NULL;
SET @ks_idx = NULL;
SET @ks_tab = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @ks_v3 = NULL;
SET @ks_rou = NULL;
SET @ks_modo = NULL;
SET @ks_next = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261224_TAGLIE_COLORI_1A_verify.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-BASE-1A (verify, SOLA LETTURA). Esito atteso: TAGLIE_COLORI_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_10, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_16, @ks_tab AS TabellaInventario, @ks_v1 AS VistaGenerale, @ks_v2 AS VistaSenzaTaglie, @ks_v3 AS VistaTaglie, @ks_rou AS RoutineCerca, @ks_modo AS ModoSql;
SET @ks_dop = (SELECT COUNT(*) - COUNT(DISTINCT id, TCid, IFNULL(MagazziniId, 0)) FROM vlistainventario_tc);
SET @ks_std = (SELECT COUNT(*) FROM vlistainventario_std) - (SELECT COUNT(*) FROM articoli a LEFT JOIN articoli_giacenze x ON x.ArticoliId = a.id);
SELECT @ks_dop AS RigheDoppieTaglie, @ks_std AS RigheInPiuSenzaTaglie, (SELECT COUNT(*) FROM articoli_inventariati) AS Conteggi, (SELECT COUNT(*) FROM articoli_inventariati WHERE TCid <> -1) AS ConteggiPerVariante;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tab = 'NUOVA' AND @ks_v1 = 'NUOVA' AND @ks_v2 = 'NUOVA' AND @ks_v3 = 'NUOVA' AND @ks_rou = 'NUOVA' AND @ks_dop = 0 AND @ks_std = 0, 'TAGLIE_COLORI_DB_VERIFY_OK', 'STOP: mandare a Claude le tabelle mostrate') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_col = NULL;
SET @ks_colok = NULL;
SET @ks_idx = NULL;
SET @ks_tab = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @ks_v3 = NULL;
SET @ks_rou = NULL;
SET @ks_modo = NULL;
SET @ks_next = NULL;
SET @ks_dop = NULL;
SET @ks_std = NULL;
```

## 20261224_TAGLIE_COLORI_1A_rollback.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-BASE-1A (rollback): rimette routine, viste e chiave com erano. Prima rimettere il programma vecchio o tenere spento taglia e colore.
-- Si rifiuta se esistono conteggi per variante, che andrebbero persi. Serve la conferma, eseguita prima nella stessa sessione:  SET @KeepStoreConfirmTaglieColoriRollback = 1;
-- La numerazione delle varianti resta dov e. Esito atteso: TAGLIE_COLORI_DB_ROLLBACK_OK.
-- MySQL non accetta DROP e CREATE PROCEDURE in PREPARE: se il controllo non passa la sessione resta in SOLA LETTURA e MySQL li rifiuta (errore 1792).

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SET @ks_perv = 0;
-- con la tabella gia vecchia la colonna non esiste e non c e niente da contare
SET @ks_s = IF(@ks_col = 1, 'SELECT COUNT(*) INTO @ks_perv FROM articoli_inventariati WHERE TCid <> -1', 'SELECT 0 INTO @ks_perv');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_perv = 0, 'SELECT ''NESSUN_CONTEGGIO_PER_VARIANTE'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONTEGGI_PER_VARIANTE_PRESENTI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_perv = 0 AND COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1 AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
-- la routine resta nel modo SQL che ha gia su questo database
SET SESSION sql_mode = @ks_modo;

DROP PROCEDURE IF EXISTS cercaarticolo;
DELIMITER $$
CREATE PROCEDURE cercaarticolo(IN pCode VARCHAR(100),in pRicXCodice int)
root:BEGIN
	DECLARE trovato INT;

	if pCode like '.serv%' then
		SELECT (FLOOR(RAND() * (-1 -10000000 + 1)) + -1) as id,pCode as codice,pCode as ean,-1 as tagliacoloreid,
		'' as descrizione1,'' as descrizione2,0 as peso,
		(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al) as iva,
		(select Codice from iva where id=(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) as CodiceIva,
		(SELECT Valore FROM iva WHERE id=(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS ValoreIva,
		(SELECT Descrizione FROM iva WHERE id=(SELECT ivavid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS DescrIva,
		(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al) AS IvaAcq,
		(SELECT Codice FROM iva WHERE id=(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS CodiceIvaAcq,
		(SELECT Valore FROM iva WHERE id=(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS ValoreIvaAcq,
		(SELECT Descrizione FROM iva WHERE id=(SELECT ivaaid FROM ivadefault WHERE CURDATE() BETWEEN dal AND al)) AS DescrIvaAcq,
		0, 'PZ', 'SERV' AS retcode;
		LEAVE root;
	end if;

	if pRicXCodice>0 then
		SELECT COUNT(id) INTO trovato FROM articoli WHERE ean=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice as CodiceIva,
			iva.Valore as ValoreIva,
			iva.Descrizione as DescrIva,
			IvaAcq,
			acq.Codice as CodiceIvaAcq,
			acq.Valore as ValoreIvaAcq,
			acq.Descrizione as DescrIvaAcq,
			IdIvaReverseCharge, umid, 'EAN' AS retcode
			FROM articoli
			Left join iva on articoli.iva=iva.id
			left join iva Acq on articoli.IvaAcq=Acq.id
			WHERE ean=pcode and articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(id) INTO trovato FROM articoli WHERE codice=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid, 'CODICE' AS retcode
			FROM articoli
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE articoli.codice=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(Id) INTO trovato FROM articoli_tagliecolori WHERE barcode=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, pCode as Ean, articoli_tagliecolori.Sku AS codice,articoli_tagliecolori.id AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'BARCODE' AS retcode
			FROM articoli
			LEFT JOIN vArticoli_TagliaColore_Giacenza as articoli_tagliecolori ON articoli_tagliecolori.ArticoliId=articoli.id
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE Barcode=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(Id) INTO trovato FROM vArticoli_TagliaColore_Giacenza WHERE sku=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT distinct articoli.id, vtc.barcode AS Ean,
			vtc.Sku AS Codice,
			vtc.id AS TagliaColoreId,
			Descrizione1,
			Descrizione2,
			peso,
			articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'SKU' AS retcode
			FROM articoli
				INNER JOIN vArticoli_TagliaColore_Giacenza vTC ON articoli.id=vTC.ArticoliId
				LEFT JOIN iva ON articoli.iva=iva.id
				LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE vtc.sku=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
	else
		SELECT COUNT(id) INTO trovato FROM articoli WHERE codice=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid, 'CODICE' AS retcode
			FROM articoli
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE articoli.codice=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(id) INTO trovato FROM articoli WHERE ean=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, Ean, articoli.Codice,-1 AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid, 'EAN' AS retcode
			FROM articoli
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE ean=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
		SELECT COUNT(Id) INTO trovato FROM articoli_tagliecolori WHERE barcode=pCode AND articoli.`Abilitato`=1;
		IF trovato<>0 THEN
			SELECT articoli.id, pCode AS Ean, articoli_tagliecolori.Sku AS codice,articoli_tagliecolori.id AS TagliaColoreId, Descrizione1, Descrizione2, peso, articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'BARCODE' AS retcode
			FROM articoli
			LEFT JOIN vArticoli_TagliaColore_Giacenza AS articoli_tagliecolori ON articoli_tagliecolori.ArticoliId=articoli.id
			LEFT JOIN iva ON articoli.iva=iva.id
			LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE Barcode=pcode AND articoli.`Abilitato`=1;
		END IF;
		SELECT COUNT(Id) INTO trovato FROM vArticoli_TagliaColore_Giacenza WHERE sku=pCode AND Abilitato=1;
		IF trovato<>0 THEN
			SELECT distinct articoli.id, vtc.barcode AS Ean,
			vtc.Sku AS Codice,
			vtc.id AS TagliaColoreId,
			Descrizione1,
			Descrizione2,
			peso,
			articoli.iva,
			iva.Codice AS CodiceIva,
			iva.Valore AS ValoreIva,
			iva.Descrizione AS DescrIva,
			IvaAcq,
			acq.Codice AS CodiceIvaAcq,
			acq.Valore AS ValoreIvaAcq,
			acq.Descrizione AS DescrIvaAcq,
			IdIvaReverseCharge, umid,'SKU' AS retcode
			FROM articoli
				INNER JOIN vArticoli_TagliaColore_Giacenza vTC ON articoli.id=vTC.ArticoliId
				LEFT JOIN iva ON articoli.iva=iva.id
				LEFT JOIN iva Acq ON articoli.IvaAcq=Acq.id
			WHERE vtc.sku=pcode AND articoli.`Abilitato`=1;
			LEAVE root;
		END IF;
	end if;
    END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_perv = 0 AND COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1, 'CREATE OR REPLACE VIEW vlistainventario AS select settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, s.id AS id, s.Codice AS Codice, s.Ean AS Ean, s.Descrizione1 AS Descrizione1, g.MagazziniId AS MagazziniId, magazzini.Descrizione AS Magazzino, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.InOrdine, 0) AS InOrdine, ifnull(g.Impegnata, 0) AS Impegnata, ifnull(tc.TagliaColore, '''') AS TagliaColore, ifnull(tc.id, -1) AS TCid, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s join articoli_giacenze g on g.ArticoliId = s.id join vtagliecolori tc on g.TCid = tc.id left join magazzini on g.MagazziniId = magazzini.id left join articoli_inventariati inv on inv.ArticoliId = s.id left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id union select settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, s.id AS id, s.Codice AS Codice, s.Ean AS Ean, s.Descrizione1 AS Descrizione1, g.MagazziniId AS MagazziniId, magazzini.Descrizione AS Magazzino, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.InOrdine, 0) AS InOrdine, ifnull(g.Impegnata, 0) AS Impegnata, '''' AS TagliaColore, -1 AS TCid, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s join articoli_giacenze g on g.ArticoliId = s.id and g.TCid = -1 left join magazzini on g.MagazziniId = magazzini.id left join articoli_inventariati inv on inv.ArticoliId = s.id left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id where g.ArticoliId in (select a.id from articoli a join articoli_giacenze x on a.id = x.ArticoliId join vtagliecolori on x.TCid = vtagliecolori.id) is false', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_perv = 0 AND COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1, 'CREATE OR REPLACE VIEW vlistainventario_std AS select settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, s.id AS id, s.Codice AS Codice, s.Ean AS Ean, s.Descrizione1 AS Descrizione1, g.MagazziniId AS MagazziniId, magazzini.Descrizione AS Magazzino, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.InOrdine, 0) AS InOrdine, ifnull(g.Impegnata, 0) AS Impegnata, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s left join articoli_giacenze g on g.ArticoliId = s.id left join magazzini on g.MagazziniId = magazzini.id left join articoli_inventariati inv on inv.ArticoliId = s.id left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_perv = 0 AND COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1, 'CREATE OR REPLACE VIEW vlistainventario_tc AS select distinct s.id AS id, s.Codice AS Codice, s.Descrizione1 AS Descrizione1, settori.Descrizione AS Settore, categorie.Descrizione AS Categoria, tipologie.Descrizione AS Tipologia, gruppi.Descrizione AS Gruppo, sottogruppi.Descrizione AS Sottogruppo, coalesce(convert(v.Barcode using utf8mb4), s.Ean) AS Barcode, coalesce(v.Sku, ''NOSKU'') AS Sku, coalesce(v.TagliaId, -1) AS Taglia, coalesce(v.ColoreId, -1) AS Colore, v.MagazziniId AS MagazziniId, coalesce(v.Giacenza, 0) AS Giacenza, ifnull(ag.InOrdine, 0) AS InOrdine, ifnull(ag.Impegnata, 0) AS Impegnata, ifnull(inv.Sede, 0) AS Sede, ifnull(inv.Deposito, 0) AS Deposito, ifnull(inv.Somma, 0) AS Somma, inv.DataInventario AS datainventario, s.Abilitato AS Abilitato from articoli s left join varticoli_tagliacolore_giacenza v on s.id = v.ArticoliId left join articoli_giacenze ag on v.ArticoliId = ag.ArticoliId and ag.TCid = v.id left join articoli_inventariati inv on s.id = inv.ArticoliId left join settori on s.SettoriId = settori.id left join categorie on s.CategorieId = categorie.id left join tipologie on s.TipologieId = tipologie.id left join gruppi on s.GruppiId = gruppi.id left join sottogruppi on s.SottoGruppiId = sottogruppi.id where s.Abilitato = 1 and v.MagazziniId is not null', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_perv = 0 AND COALESCE(@KeepStoreConfirmTaglieColoriRollback, 0) = 1, IF(@ks_tab = 'NUOVA', 'ALTER TABLE articoli_inventariati DROP INDEX Articolo, ADD UNIQUE INDEX Articolo (ArticoliId), DROP COLUMN TCid', 'SELECT ''articoli_inventariati: gia com era'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'ALTER', 'CREATE', 'DROP', 'CREATE VIEW', 'SHOW VIEW', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid')) OR (TABLE_NAME = 'varticoli_tagliacolore_giacenza' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Barcode', 'Sku', 'MagazziniId', 'Abilitato')) OR (TABLE_NAME IN ('documentirighe', 'logmovimentiarticoli', 'carrello', 'offertedettaglio', 'movimentimagazzino', 'articoli_arrivi', 'articoli_listini') AND COLUMN_NAME = 'TCid')));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid');
SET @ks_colok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND COLUMN_NAME = 'TCid' AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '-1');
SET @ks_idx = (SELECT GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY SEQ_IN_INDEX SEPARATOR ',') FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_inventariati' AND INDEX_NAME = 'Articolo' AND NON_UNIQUE = 0);
SET @ks_tab = CASE WHEN @ks_col = 0 AND @ks_idx = 'articoliid' THEN 'VECCHIA' WHEN @ks_colok = 1 AND @ks_idx = 'articoliid,tcid' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_v1 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,TagliaColore,TCid,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std'), '') <> 'Settore,Categoria,Tipologia,Gruppo,Sottogruppo,id,Codice,Ean,Descrizione1,MagazziniId,Magazzino,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'ALTRA' WHEN (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_std' AND VIEW_DEFINITION LIKE '%inv`.`TCid%') = 1 THEN 'NUOVA' ELSE 'VECCHIA' END;
SET @ks_v3 = CASE (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistainventario_tc') WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato,TCid' THEN 'NUOVA' WHEN 'id,Codice,Descrizione1,Settore,Categoria,Tipologia,Gruppo,Sottogruppo,Barcode,Sku,Taglia,Colore,MagazziniId,Giacenza,InOrdine,Impegnata,Sede,Deposito,Somma,datainventario,Abilitato' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_rou = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('4d785d088a95de10c35e72cc34abb5783fb7e058bf93f850350c8ed450a02f58' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('5454284ff0cf9b7dd37013fbe691d1b2d2f3e2b7b52c1f9754ede7a81199f4f1' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'cercaarticolo' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_pre = IF(@ks_priv = 10 AND @ks_verok = 1 AND @ks_base = 16 AND @ks_tab <> 'ALTRA' AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA' AND @ks_v3 <> 'ALTRA' AND @ks_rou <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_10, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_16, @ks_tab AS TabellaInventario, @ks_v1 AS VistaGenerale, @ks_v2 AS VistaSenzaTaglie, @ks_v3 AS VistaTaglie, @ks_rou AS RoutineCerca, @ks_modo AS ModoSql;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_tab = 'VECCHIA' AND @ks_v1 = 'VECCHIA' AND @ks_v2 = 'VECCHIA' AND @ks_v3 = 'VECCHIA' AND @ks_rou = 'VECCHIA', 'TAGLIE_COLORI_DB_ROLLBACK_OK', 'STOP: ripristino incompleto') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_col = NULL;
SET @ks_colok = NULL;
SET @ks_idx = NULL;
SET @ks_tab = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @ks_v3 = NULL;
SET @ks_rou = NULL;
SET @ks_modo = NULL;
SET @ks_next = NULL;
SET @ks_perv = NULL;
SET @ks_sql_mode_prima = NULL;
SET @KeepStoreConfirmTaglieColoriRollback = NULL;
```
