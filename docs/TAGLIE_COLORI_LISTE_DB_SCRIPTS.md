# Taglie e colori nelle ricerche: script del database (GESTIONALE-TAGLIE-COLORI-LISTE-1A)

Serve al gestionale con taglie e colori attivi: la ricerca articoli (F2) mostra ogni variante con la sua giacenza e anche gli articoli senza varianti; la storia articolo mostra ogni movimento una volta sola. Con taglie e colori spenti non cambia niente.

**Stato:** provato sul LAB (copia di `taikun`), andata, ripetizione e ritorno. **Eseguito su `taikun` dal PO il 25/12/2026** (verify OK riferito dal PO); altri database allineati lo stesso giorno (riferito dal PO).

## 1. Che cosa cambia

| Vista | Prima | Dopo |
|---|---|---|
| `vlistaricercarapidatc` | gli articoli senza varianti risultavano senza giacenza e senza magazzino; mancava l'azienda, quindi l'albero non poteva filtrare | una riga per variante e magazzino, articoli senza varianti compresi; stesse colonne, con in piu `Azienda` in fondo |
| `vlogmovimentiarticolitc` | con due varianti dello stesso articolo in un documento ogni movimento usciva due volte | una riga per movimento, con la sua variante; stesse colonne |

Nessuna tabella, nessun campo e nessun dato cambia.

## 2. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
2. Eseguire, uno alla volta: **preflight** (sola lettura), **forward**, **verify** (sola lettura). Ogni blocco finisce con un esito `TAGLIE_COLORI_LISTE_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
3. Lanciare l'allineamento di Enzo per gli altri database.
4. Installare la versione nuova del gestionale e **solo dopo** accendere «taglie e colori» per un'azienda.

L'ordine rispetto ai blocchi `TAGLIE_COLORI_1A` ([guida](TAGLIE_COLORI_DB_SCRIPTS.md)) e libero: servono tutti e due prima di accendere taglie e colori. Con il programma nuovo e queste viste non aggiornate l'albero della ricerca avvisa «Lettura degli articoli non riuscita».

Ogni blocco controlla da solo database e utente e si ferma se le viste non sono quelle attese. I blocchi sono ripetibili. Il **rollback** chiede la conferma `SET @KeepStoreConfirmTaglieColoriListeRollback = 1;`.

## 3. Fattura elettronica

Il campo `TCInFattura` dell'azienda (gia esistente) decide che cosa scrivere sulla riga: `0` niente, `1` «Lotto» e «Scadenza» come oggi, `2` «Taglia» e «Colore» (serve la versione nuova del gestionale). Per un cliente di abbigliamento si usa `2`. Lo script non lo tocca.

## 4. Limiti dichiarati

- Se un articolo con varianti ha ancora pezzi senza taglia e colore, quei pezzi non compaiono nella ricerca: vanno prima assegnati a una variante.
- I movimenti vecchi di varianti cancellate escono come `UNICA` / `UNICO`.

## 20261224_TAGLIE_COLORI_LISTE_1A_preflight.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-LISTE-1A (preflight, SOLA LETTURA). Esito atteso: TAGLIE_COLORI_LISTE_PREFLIGHT_OK.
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
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'MarcheId', 'SettoriId', 'CategorieId', 'TipologieId', 'GruppiId', 'Abilitato')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('id', 'ArticoliId', 'TagliaId', 'ColoreId', 'Barcode')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('ArticoliId', 'MagazziniId', 'TCid', 'Giacenza', 'Impegnata', 'InOrdine')) OR (TABLE_NAME = 'magazzini' AND COLUMN_NAME IN ('id', 'AziendeId')) OR (TABLE_NAME = 'taglie' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'colori' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('ArticoliId', 'TCId', 'DocumentiId', 'Qnt', 'Impegnato', 'Ordinato', 'Caricato', 'Scaricato', 'PrezzoAcquisto', 'PrezzoVendita', 'Utente', 'DataOperazione')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'TipoDocumentiId')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione'))));
SET @ks_v1 = CASE COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistaricercarapidatc'), '') WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid,Azienda' THEN 'NUOVA' WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') <> 'Codice,Ean,Descrizione1,Taglia,Colore,Qnt,Impegnato,Ordinato,Caricato,Scaricato,TipoDocumento,NDocumento,DataDocumento,PrezzoAcquisto,PrezzoVendita,Utente,DataOperazione' OR COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') = '' THEN 'ALTRA' WHEN COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') LIKE '%documentirighe%' THEN 'VECCHIA' ELSE 'NUOVA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_base = 46 AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_46, @ks_v1 AS VistaRicerca, @ks_v2 AS VistaStoria;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'TAGLIE_COLORI_LISTE_PREFLIGHT_OK', 'STOP: precondizioni non soddisfatte') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_base = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
```

## 20261224_TAGLIE_COLORI_LISTE_1A_forward.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-LISTE-1A (forward): due viste, nessun dato e nessuna tabella cambia. Ripetibile. Esito atteso: TAGLIE_COLORI_LISTE_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'MarcheId', 'SettoriId', 'CategorieId', 'TipologieId', 'GruppiId', 'Abilitato')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('id', 'ArticoliId', 'TagliaId', 'ColoreId', 'Barcode')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('ArticoliId', 'MagazziniId', 'TCid', 'Giacenza', 'Impegnata', 'InOrdine')) OR (TABLE_NAME = 'magazzini' AND COLUMN_NAME IN ('id', 'AziendeId')) OR (TABLE_NAME = 'taglie' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'colori' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('ArticoliId', 'TCId', 'DocumentiId', 'Qnt', 'Impegnato', 'Ordinato', 'Caricato', 'Scaricato', 'PrezzoAcquisto', 'PrezzoVendita', 'Utente', 'DataOperazione')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'TipoDocumentiId')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione'))));
SET @ks_v1 = CASE COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistaricercarapidatc'), '') WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid,Azienda' THEN 'NUOVA' WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') <> 'Codice,Ean,Descrizione1,Taglia,Colore,Qnt,Impegnato,Ordinato,Caricato,Scaricato,TipoDocumento,NDocumento,DataDocumento,PrezzoAcquisto,PrezzoVendita,Utente,DataOperazione' OR COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') = '' THEN 'ALTRA' WHEN COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') LIKE '%documentirighe%' THEN 'VECCHIA' ELSE 'NUOVA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_base = 46 AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA', 1, 0);
SET SESSION lock_wait_timeout = 10;

-- PASSO 1, ricerca articoli con taglia e colore
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW vlistaricercarapidatc AS select a.id AS id, a.Codice AS Codice, a.Ean AS Ean, ta.Descrizione AS Taglia, c.Descrizione AS Colore, t.TagliaId AS TagliaId, t.ColoreId AS ColoreId, t.Barcode AS Barcode, concat(convert(a.Codice using utf8mb4), convert(c.Descrizione using utf8mb4), convert(ta.Descrizione using utf8mb4)) AS Sku, ifnull(g.Giacenza, 0) AS Giacenza, ifnull(g.Impegnata, 0) AS Impegnato, ifnull(g.InOrdine, 0) AS InOrdine, a.Descrizione1 AS Descrizione, a.PrezzoAcquisto AS PrezzoAcquisto, a.MarcheId AS MarcheId, a.SettoriId AS SettoriId, a.CategorieId AS CategorieId, a.TipologieId AS TipologieId, a.GruppiId AS GruppiId, g.MagazziniId AS MagazziniId, a.Abilitato AS Abilitato, 0.00 AS Qnt, 0.00 AS prq, 0.00 AS scx, ifnull(t.id, -1) AS TCid, m.AziendeId AS Azienda from articoli a left join articoli_tagliecolori t on t.ArticoliId = a.id left join taglie ta on ta.id = t.TagliaId left join colori c on c.id = t.ColoreId left join articoli_giacenze g on g.ArticoliId = a.id and g.TCid = ifnull(t.id, -1) left join magazzini m on m.id = g.MagazziniId', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- PASSO 2, storia dei movimenti con taglia e colore
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW vlogmovimentiarticolitc AS select a.Codice AS Codice, a.Ean AS Ean, a.Descrizione1 AS Descrizione1, ifnull(ta.Descrizione, ''UNICA'') AS Taglia, ifnull(c.Descrizione, ''UNICO'') AS Colore, l.Qnt AS Qnt, l.Impegnato AS Impegnato, l.Ordinato AS Ordinato, l.Caricato AS Caricato, l.Scaricato AS Scaricato, td.Descrizione AS TipoDocumento, d.NDocumento AS NDocumento, d.DataDocumento AS DataDocumento, l.PrezzoAcquisto AS PrezzoAcquisto, l.PrezzoVendita AS PrezzoVendita, l.Utente AS Utente, l.DataOperazione AS DataOperazione from logmovimentiarticoli l join articoli a on a.id = l.ArticoliId left join documenti d on d.id = l.DocumentiId left join tipodocumenti td on td.id = d.TipoDocumentiId left join articoli_tagliecolori t on t.id = l.TCId left join taglie ta on ta.id = t.TagliaId left join colori c on c.id = t.ColoreId where l.DocumentiId > 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'MarcheId', 'SettoriId', 'CategorieId', 'TipologieId', 'GruppiId', 'Abilitato')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('id', 'ArticoliId', 'TagliaId', 'ColoreId', 'Barcode')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('ArticoliId', 'MagazziniId', 'TCid', 'Giacenza', 'Impegnata', 'InOrdine')) OR (TABLE_NAME = 'magazzini' AND COLUMN_NAME IN ('id', 'AziendeId')) OR (TABLE_NAME = 'taglie' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'colori' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('ArticoliId', 'TCId', 'DocumentiId', 'Qnt', 'Impegnato', 'Ordinato', 'Caricato', 'Scaricato', 'PrezzoAcquisto', 'PrezzoVendita', 'Utente', 'DataOperazione')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'TipoDocumentiId')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione'))));
SET @ks_v1 = CASE COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistaricercarapidatc'), '') WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid,Azienda' THEN 'NUOVA' WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') <> 'Codice,Ean,Descrizione1,Taglia,Colore,Qnt,Impegnato,Ordinato,Caricato,Scaricato,TipoDocumento,NDocumento,DataDocumento,PrezzoAcquisto,PrezzoVendita,Utente,DataOperazione' OR COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') = '' THEN 'ALTRA' WHEN COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') LIKE '%documentirighe%' THEN 'VECCHIA' ELSE 'NUOVA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_base = 46 AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_46, @ks_v1 AS VistaRicerca, @ks_v2 AS VistaStoria;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_v1 = 'NUOVA' AND @ks_v2 = 'NUOVA', 'TAGLIE_COLORI_LISTE_FORWARD_OK', 'STOP: aggiornamento incompleto') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_base = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
```

## 20261224_TAGLIE_COLORI_LISTE_1A_verify.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-LISTE-1A (verify, SOLA LETTURA). Esito atteso: TAGLIE_COLORI_LISTE_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'MarcheId', 'SettoriId', 'CategorieId', 'TipologieId', 'GruppiId', 'Abilitato')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('id', 'ArticoliId', 'TagliaId', 'ColoreId', 'Barcode')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('ArticoliId', 'MagazziniId', 'TCid', 'Giacenza', 'Impegnata', 'InOrdine')) OR (TABLE_NAME = 'magazzini' AND COLUMN_NAME IN ('id', 'AziendeId')) OR (TABLE_NAME = 'taglie' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'colori' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('ArticoliId', 'TCId', 'DocumentiId', 'Qnt', 'Impegnato', 'Ordinato', 'Caricato', 'Scaricato', 'PrezzoAcquisto', 'PrezzoVendita', 'Utente', 'DataOperazione')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'TipoDocumentiId')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione'))));
SET @ks_v1 = CASE COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistaricercarapidatc'), '') WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid,Azienda' THEN 'NUOVA' WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') <> 'Codice,Ean,Descrizione1,Taglia,Colore,Qnt,Impegnato,Ordinato,Caricato,Scaricato,TipoDocumento,NDocumento,DataDocumento,PrezzoAcquisto,PrezzoVendita,Utente,DataOperazione' OR COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') = '' THEN 'ALTRA' WHEN COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') LIKE '%documentirighe%' THEN 'VECCHIA' ELSE 'NUOVA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_base = 46 AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_46, @ks_v1 AS VistaRicerca, @ks_v2 AS VistaStoria;
SET @ks_righe = (SELECT COUNT(*) FROM vlistaricercarapidatc);
SET @ks_doppie = @ks_righe - (SELECT COUNT(DISTINCT id, TCid, IFNULL(MagazziniId, 0)) FROM vlistaricercarapidatc);
SET @ks_mancanti = (SELECT COUNT(*) FROM articoli) - (SELECT COUNT(DISTINCT id) FROM vlistaricercarapidatc);
SET @ks_storia = (SELECT COUNT(*) FROM vlogmovimentiarticolitc) - (SELECT COUNT(*) FROM logmovimentiarticoli l JOIN articoli a ON a.id = l.ArticoliId WHERE l.DocumentiId > 0);
SELECT @ks_righe AS RigheRicerca, @ks_doppie AS RigheDoppie, @ks_mancanti AS ArticoliMancanti, @ks_storia AS MovimentiInPiuOInMeno;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_v1 = 'NUOVA' AND @ks_v2 = 'NUOVA' AND @ks_doppie = 0 AND @ks_mancanti = 0 AND @ks_storia = 0, 'TAGLIE_COLORI_LISTE_VERIFY_OK', 'STOP: mandare a Claude le tabelle mostrate') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_base = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @ks_righe = NULL;
SET @ks_doppie = NULL;
SET @ks_mancanti = NULL;
SET @ks_storia = NULL;
```

## 20261224_TAGLIE_COLORI_LISTE_1A_rollback.sql

```sql
-- GESTIONALE-TAGLIE-COLORI-LISTE-1A (rollback): rimette le due viste com erano. Prima rimettere il programma vecchio o tenere spento taglia e colore.
-- Chiede la conferma: SET @KeepStoreConfirmTaglieColoriListeRollback = 1; Esito atteso: TAGLIE_COLORI_LISTE_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmTaglieColoriListeRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'MarcheId', 'SettoriId', 'CategorieId', 'TipologieId', 'GruppiId', 'Abilitato')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('id', 'ArticoliId', 'TagliaId', 'ColoreId', 'Barcode')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('ArticoliId', 'MagazziniId', 'TCid', 'Giacenza', 'Impegnata', 'InOrdine')) OR (TABLE_NAME = 'magazzini' AND COLUMN_NAME IN ('id', 'AziendeId')) OR (TABLE_NAME = 'taglie' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'colori' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('ArticoliId', 'TCId', 'DocumentiId', 'Qnt', 'Impegnato', 'Ordinato', 'Caricato', 'Scaricato', 'PrezzoAcquisto', 'PrezzoVendita', 'Utente', 'DataOperazione')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'TipoDocumentiId')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione'))));
SET @ks_v1 = CASE COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistaricercarapidatc'), '') WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid,Azienda' THEN 'NUOVA' WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') <> 'Codice,Ean,Descrizione1,Taglia,Colore,Qnt,Impegnato,Ordinato,Caricato,Scaricato,TipoDocumento,NDocumento,DataDocumento,PrezzoAcquisto,PrezzoVendita,Utente,DataOperazione' OR COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') = '' THEN 'ALTRA' WHEN COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') LIKE '%documentirighe%' THEN 'VECCHIA' ELSE 'NUOVA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_base = 46 AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA', 1, 0);
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND COALESCE(@KeepStoreConfirmTaglieColoriListeRollback, 0) = 1, 'CREATE OR REPLACE VIEW vlistaricercarapidatc AS select `a`.`id` AS `id`,`a`.`Codice` AS `Codice`,`a`.`Ean` AS `Ean`,`t`.`Descrizione` AS `Taglia`,`c`.`Descrizione` AS `Colore`,`vtc`.`TagliaId` AS `TagliaId`,`vtc`.`ColoreId` AS `ColoreId`,`vtc`.`Barcode` AS `Barcode`,`vtc`.`Sku` AS `Sku`,`vtc`.`Giacenza` AS `Giacenza`,`vtc`.`Impegnata` AS `Impegnato`,`vtc`.`Inordine` AS `InOrdine`,`a`.`Descrizione1` AS `Descrizione`,`a`.`PrezzoAcquisto` AS `PrezzoAcquisto`,`a`.`MarcheId` AS `MarcheId`,`a`.`SettoriId` AS `SettoriId`,`a`.`CategorieId` AS `CategorieId`,`a`.`TipologieId` AS `TipologieId`,`a`.`GruppiId` AS `GruppiId`,`vtc`.`MagazziniId` AS `MagazziniId`,`a`.`Abilitato` AS `Abilitato`,0.00 AS `Qnt`,0.00 AS `prq`,0.00 AS `scx`,`vtc`.`id` AS `TCid` from (((`articoli` `a` left join `varticoli_tagliacolore_giacenza` `vtc` on((`a`.`id` = `vtc`.`ArticoliId`))) left join `taglie` `t` on((`vtc`.`TagliaId` = `t`.`id`))) left join `colori` `c` on((`vtc`.`ColoreId` = `c`.`id`)))', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND COALESCE(@KeepStoreConfirmTaglieColoriListeRollback, 0) = 1, 'CREATE OR REPLACE VIEW vlogmovimentiarticolitc AS select `articoli`.`Codice` AS `Codice`,`articoli`.`Ean` AS `Ean`,`articoli`.`Descrizione1` AS `Descrizione1`,ifnull((case when (ifnull(`taglia1`.`id`,'''') = ifnull(`taglia2`.`id`,'''')) then `taglia1`.`Descrizione` else `taglia2`.`Descrizione` end),''UNICA'') AS `Taglia`,ifnull((case when (ifnull(`colore1`.`id`,11) = ifnull(`colore2`.`id`,'''')) then `colore1`.`Descrizione` else `colore2`.`Descrizione` end),''UNICO'') AS `Colore`,`logmovimentiarticoli`.`Qnt` AS `Qnt`,`logmovimentiarticoli`.`Impegnato` AS `Impegnato`,`logmovimentiarticoli`.`Ordinato` AS `Ordinato`,`logmovimentiarticoli`.`Caricato` AS `Caricato`,`logmovimentiarticoli`.`Scaricato` AS `Scaricato`,`tipodocumenti`.`Descrizione` AS `TipoDocumento`,`documenti`.`NDocumento` AS `NDocumento`,`documenti`.`DataDocumento` AS `DataDocumento`,`logmovimentiarticoli`.`PrezzoAcquisto` AS `PrezzoAcquisto`,`logmovimentiarticoli`.`PrezzoVendita` AS `PrezzoVendita`,`logmovimentiarticoli`.`Utente` AS `Utente`,`logmovimentiarticoli`.`DataOperazione` AS `DataOperazione` from ((((((((((`logmovimentiarticoli` join `articoli` on((`logmovimentiarticoli`.`ArticoliId` = `articoli`.`id`))) left join `documenti` on((`logmovimentiarticoli`.`DocumentiId` = `documenti`.`id`))) left join `tipodocumenti` on((`documenti`.`TipoDocumentiId` = `tipodocumenti`.`id`))) left join `documentirighe` `dr` on(((`dr`.`DocumentiId` = `documenti`.`id`) and (`dr`.`ArticoliId` = `logmovimentiarticoli`.`ArticoliId`)))) left join `articoli_tagliecolori` `tc1` on((`logmovimentiarticoli`.`TCId` = `tc1`.`id`))) left join `articoli_tagliecolori` `tc2` on((`dr`.`TCid` = `tc2`.`id`))) left join `taglie` `taglia1` on((`tc1`.`TagliaId` = `taglia1`.`id`))) left join `colori` `colore1` on((`tc1`.`ColoreId` = `colore1`.`id`))) left join `taglie` `taglia2` on((`tc2`.`TagliaId` = `taglia2`.`id`))) left join `colori` `colore2` on((`tc2`.`ColoreId` = `colore2`.`id`))) where (`logmovimentiarticoli`.`DocumentiId` > 0)', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'articoli' AND COLUMN_NAME IN ('id', 'Codice', 'Ean', 'Descrizione1', 'PrezzoAcquisto', 'MarcheId', 'SettoriId', 'CategorieId', 'TipologieId', 'GruppiId', 'Abilitato')) OR (TABLE_NAME = 'articoli_tagliecolori' AND COLUMN_NAME IN ('id', 'ArticoliId', 'TagliaId', 'ColoreId', 'Barcode')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('ArticoliId', 'MagazziniId', 'TCid', 'Giacenza', 'Impegnata', 'InOrdine')) OR (TABLE_NAME = 'magazzini' AND COLUMN_NAME IN ('id', 'AziendeId')) OR (TABLE_NAME = 'taglie' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'colori' AND COLUMN_NAME IN ('id', 'Descrizione')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('ArticoliId', 'TCId', 'DocumentiId', 'Qnt', 'Impegnato', 'Ordinato', 'Caricato', 'Scaricato', 'PrezzoAcquisto', 'PrezzoVendita', 'Utente', 'DataOperazione')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'NDocumento', 'DataDocumento', 'TipoDocumentiId')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Descrizione'))));
SET @ks_v1 = CASE COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlistaricercarapidatc'), '') WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid,Azienda' THEN 'NUOVA' WHEN 'id,Codice,Ean,Taglia,Colore,TagliaId,ColoreId,Barcode,Sku,Giacenza,Impegnato,InOrdine,Descrizione,PrezzoAcquisto,MarcheId,SettoriId,CategorieId,TipologieId,GruppiId,MagazziniId,Abilitato,Qnt,prq,scx,TCid' THEN 'VECCHIA' ELSE 'ALTRA' END;
SET @ks_v2 = CASE WHEN COALESCE((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') <> 'Codice,Ean,Descrizione1,Taglia,Colore,Qnt,Impegnato,Ordinato,Caricato,Scaricato,TipoDocumento,NDocumento,DataDocumento,PrezzoAcquisto,PrezzoVendita,Utente,DataOperazione' OR COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') = '' THEN 'ALTRA' WHEN COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vlogmovimentiarticolitc'), '') LIKE '%documentirighe%' THEN 'VECCHIA' ELSE 'NUOVA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_base = 46 AND @ks_v1 <> 'ALTRA' AND @ks_v2 <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_base AS Colonne_su_46, @ks_v1 AS VistaRicerca, @ks_v2 AS VistaStoria;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_v1 = 'VECCHIA' AND @ks_v2 = 'VECCHIA', 'TAGLIE_COLORI_LISTE_ROLLBACK_OK', 'STOP: ripristino incompleto') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_base = NULL;
SET @ks_v1 = NULL;
SET @ks_v2 = NULL;
SET @KeepStoreConfirmTaglieColoriListeRollback = NULL;
```
