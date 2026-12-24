# Ordine web con giacenza in due magazzini: script del database (ORDINE-WEB-DUE-MAGAZZINI-1A)

Quando un articolo ha una riga di giacenza in due magazzini, il carrello del sito lo conta due volte: il totale raddoppia e l'ordine viene rifiutato. Con la carta pagata prima dell'ordine il cliente pagherebbe il doppio senza ricevere l'ordine. Dopo questo script il sito guarda sempre e solo il magazzino 1, quello da cui vende già oggi.

**Stato:** provato sul LAB (copia di `taikun`), andata, ripetizione e ritorno. **Eseguito su `taikun` dal PO il 25/12/2026** (verify OK riferito dal PO); altri database allineati lo stesso giorno (riferito dal PO).

## 1. Che cosa cambia

Una sola vista, `varticoligiacenze`: stesse colonne, con le sole righe del magazzino 1. Nessuna tabella, nessun dato, nessuna pagina del sito e nessuna maschera cambia. Con un solo magazzino il risultato è identico a prima.

## 2. Quando eseguirlo

**Prima di accendere taglie e colori.** Con taglie e colori accesi, un documento del gestionale sul magazzino 2 crea da solo la seconda riga di giacenza della variante, e da quel momento l'ordine web di quella variante fallirebbe. Senza taglie e colori il caso nasce dalla rettifica d'inventario sul magazzino 2.

## 3. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
2. Eseguire, uno alla volta: **preflight** (sola lettura), **forward**, **verify** (sola lettura). Ogni blocco finisce con un esito `ORDINE_DUE_MAGAZZINI_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
3. Lanciare l'allineamento di Enzo per gli altri database.

L'ordine rispetto agli altri script di taglie e colori è libero. Ogni blocco controlla da solo database e utente, e si ferma se la vista non è esattamente quella attesa. I blocchi sono ripetibili. Il **rollback** chiede la conferma `SET @KeepStoreConfirmOrdineDueMagazziniRollback = 1;`.

## 4. Limiti dichiarati

- Il sito non vende la merce che sta solo nel magazzino 2: era così anche prima. Per venderla serve una decisione del PO.
- Nel gestionale, «Esporta struttura articoli» non mostra un articolo che ha giacenza solo nel magazzino 2. Oggi non ce n'è nessuno (misura sul LAB); il preflight li conta in `ArticoliAbilitatiSoloInAltriMagazzini`.

## 20261224_ORDINE_DUE_MAGAZZINI_1A_preflight.sql

```sql
-- ORDINE-WEB-DUE-MAGAZZINI-1A (preflight, SOLA LETTURA). Esito atteso: ORDINE_DUE_MAGAZZINI_PREFLIGHT_OK.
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
SET @ks_chiave = (SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND NON_UNIQUE = 0 GROUP BY INDEX_NAME HAVING LOWER(GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) = 'magazziniid,articoliid,tcid') k);
SET @ks_def = REPLACE(COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze'), ''), CONCAT('`', DATABASE(), '`.'), '');
SET @ks_vista = CASE SHA2(@ks_def, 256) WHEN 'fef964df2dc96864df8c669f0fa687ffa692d8afefa0f148981de729e2363168' THEN 'VECCHIA' WHEN '941c8d706b260ed89dd08b158d0a7363e45522dffcc9d6c7eae10659ca76b95b' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_chiave = 1 AND @ks_vista <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_chiave AS ChiaveGiacenzeOk, @ks_vista AS Vista, SHA2(@ks_def, 256) AS Impronta, (SELECT CONCAT(DEFINER, ' ', SECURITY_TYPE) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze') AS Proprietario;
SET @ks_righe = (SELECT COUNT(*) FROM varticoligiacenze);
SET @ks_doppie = @ks_righe - (SELECT COUNT(DISTINCT id, IFNULL(TCid, -1)) FROM varticoligiacenze);
SET @ks_attese = (SELECT COUNT(*) FROM varticolibase v JOIN articoli_giacenze g ON g.ArticoliId = v.id WHERE g.MagazziniId = 1);
SET @ks_altrove = (SELECT COUNT(DISTINCT a.id) FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id WHERE a.Abilitato = 1 AND NOT EXISTS (SELECT 1 FROM articoli_giacenze h WHERE h.ArticoliId = g.ArticoliId AND h.TCid = g.TCid AND h.MagazziniId = 1));
SELECT @ks_righe AS RigheVista, @ks_doppie AS RigheDoppie, @ks_attese AS RigheMagazzino1, @ks_altrove AS ArticoliAbilitatiSoloInAltriMagazzini;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'ORDINE_DUE_MAGAZZINI_PREFLIGHT_OK', 'STOP: precondizioni non soddisfatte') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_chiave = NULL;
SET @ks_def = NULL;
SET @ks_vista = NULL;
SET @ks_righe = NULL;
SET @ks_doppie = NULL;
SET @ks_attese = NULL;
SET @ks_altrove = NULL;
```

## 20261224_ORDINE_DUE_MAGAZZINI_1A_forward.sql

```sql
-- ORDINE-WEB-DUE-MAGAZZINI-1A (forward): una vista, nessun dato e nessuna tabella cambia. Ripetibile. Esito atteso: ORDINE_DUE_MAGAZZINI_FORWARD_OK.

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
SET @ks_chiave = (SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND NON_UNIQUE = 0 GROUP BY INDEX_NAME HAVING LOWER(GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) = 'magazziniid,articoliid,tcid') k);
SET @ks_def = REPLACE(COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze'), ''), CONCAT('`', DATABASE(), '`.'), '');
SET @ks_vista = CASE SHA2(@ks_def, 256) WHEN 'fef964df2dc96864df8c669f0fa687ffa692d8afefa0f148981de729e2363168' THEN 'VECCHIA' WHEN '941c8d706b260ed89dd08b158d0a7363e45522dffcc9d6c7eae10659ca76b95b' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_chiave = 1 AND @ks_vista <> 'ALTRA', 1, 0);
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'CREATE OR REPLACE VIEW varticoligiacenze AS select `varticolibase`.`id` AS `id`,`varticolibase`.`Codice` AS `Codice`,`varticolibase`.`Ean` AS `Ean`,`varticolibase`.`Descrizione1` AS `Descrizione1`,`varticolibase`.`Descrizione2` AS `Descrizione2`,`varticolibase`.`DescrizioneLunga` AS `DescrizioneLunga`,`varticolibase`.`UmId` AS `UmId`,`varticolibase`.`Vetrina` AS `Vetrina`,`varticolibase`.`MarcheId` AS `MarcheId`,`varticolibase`.`MarcheDescrizione` AS `MarcheDescrizione`,`varticolibase`.`Marche_img` AS `Marche_img`,`varticolibase`.`MarcheOrdinamento` AS `MarcheOrdinamento`,`varticolibase`.`SettoriId` AS `SettoriId`,`varticolibase`.`SettoriCodice` AS `SettoriCodice`,`varticolibase`.`SettoriDescrizione` AS `SettoriDescrizione`,`varticolibase`.`SettoriOrdinamento` AS `SettoriOrdinamento`,`varticolibase`.`CategorieId` AS `CategorieId`,`varticolibase`.`CategorieCodice` AS `CategorieCodice`,`varticolibase`.`CategorieDescrizione` AS `CategorieDescrizione`,`varticolibase`.`CategorieOrdinamento` AS `CategorieOrdinamento`,`varticolibase`.`TipologieId` AS `TipologieId`,`varticolibase`.`TipologieCodice` AS `TipologieCodice`,`varticolibase`.`TipologieDescrizione` AS `TipologieDescrizione`,`varticolibase`.`TipologieOrdinamento` AS `TipologieOrdinamento`,`varticolibase`.`GruppiId` AS `GruppiId`,`varticolibase`.`GruppiCodice` AS `GruppiCodice`,`varticolibase`.`GruppiDescrizione` AS `GruppiDescrizione`,`varticolibase`.`GruppiOrdinamento` AS `GruppiOrdinamento`,`varticolibase`.`SottoGruppiId` AS `SottoGruppiId`,`varticolibase`.`SottogruppiCodice` AS `SottogruppiCodice`,`varticolibase`.`SottogruppiDescrizione` AS `SottogruppiDescrizione`,`varticolibase`.`SottogruppiOrdinamento` AS `SottogruppiOrdinamento`,`varticolibase`.`iva` AS `iva`,`varticoli_iva`.`valore` AS `Valoreiva`,`varticolibase`.`Peso` AS `Peso`,`varticolibase`.`PrezzoAcquisto` AS `PrezzoAcquisto`,`varticolibase`.`ListinoUfficiale` AS `ListinoUfficiale`,`varticolibase`.`Img1` AS `Img1`,`varticolibase`.`Img2` AS `Img2`,`varticolibase`.`Img3` AS `Img3`,`varticolibase`.`Img4` AS `Img4`,`varticolibase`.`LinkProduttore` AS `LinkProduttore`,`varticolibase`.`Brochure` AS `Brochure`,`varticolibase`.`DataCreazione` AS `DataCreazione`,`varticolibase`.`Visite` AS `Visite`,`varticolibase`.`Export` AS `Export`,`varticolibase`.`SpedizioneGratis_Listini` AS `SpedizioneGratis_Listini`,`varticolibase`.`SpedizioneGratis_Data_Inizio` AS `SpedizioneGratis_Data_Inizio`,`varticolibase`.`SpedizioneGratis_Data_Fine` AS `SpedizioneGratis_Data_Fine`,`articoli_giacenze`.`TCid` AS `TCid`,`articoli_giacenze`.`Giacenza` AS `Giacenza`,`articoli_giacenze`.`InOrdine` AS `InOrdine`,`articoli_giacenze`.`Disponibilita` AS `Disponibilita`,`articoli_giacenze`.`Impegnata` AS `Impegnata`,`articoli_giacenze`.`ScortaMinima` AS `ScortaMinima` from ((`varticolibase` join `articoli_giacenze` on(((`varticolibase`.`id` = `articoli_giacenze`.`ArticoliId`) and (`articoli_giacenze`.`MagazziniId` = 1)))) left join `varticoli_iva` on((`varticoli_iva`.`ArticoliId` = `varticolibase`.`id`)))', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_chiave = (SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND NON_UNIQUE = 0 GROUP BY INDEX_NAME HAVING LOWER(GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) = 'magazziniid,articoliid,tcid') k);
SET @ks_def = REPLACE(COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze'), ''), CONCAT('`', DATABASE(), '`.'), '');
SET @ks_vista = CASE SHA2(@ks_def, 256) WHEN 'fef964df2dc96864df8c669f0fa687ffa692d8afefa0f148981de729e2363168' THEN 'VECCHIA' WHEN '941c8d706b260ed89dd08b158d0a7363e45522dffcc9d6c7eae10659ca76b95b' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_chiave = 1 AND @ks_vista <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_chiave AS ChiaveGiacenzeOk, @ks_vista AS Vista, SHA2(@ks_def, 256) AS Impronta, (SELECT CONCAT(DEFINER, ' ', SECURITY_TYPE) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze') AS Proprietario;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_vista = 'NUOVA', 'ORDINE_DUE_MAGAZZINI_FORWARD_OK', 'STOP: aggiornamento incompleto') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_chiave = NULL;
SET @ks_def = NULL;
SET @ks_vista = NULL;
```

## 20261224_ORDINE_DUE_MAGAZZINI_1A_verify.sql

```sql
-- ORDINE-WEB-DUE-MAGAZZINI-1A (verify, SOLA LETTURA). Esito atteso: ORDINE_DUE_MAGAZZINI_VERIFY_OK.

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
SET @ks_chiave = (SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND NON_UNIQUE = 0 GROUP BY INDEX_NAME HAVING LOWER(GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) = 'magazziniid,articoliid,tcid') k);
SET @ks_def = REPLACE(COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze'), ''), CONCAT('`', DATABASE(), '`.'), '');
SET @ks_vista = CASE SHA2(@ks_def, 256) WHEN 'fef964df2dc96864df8c669f0fa687ffa692d8afefa0f148981de729e2363168' THEN 'VECCHIA' WHEN '941c8d706b260ed89dd08b158d0a7363e45522dffcc9d6c7eae10659ca76b95b' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_chiave = 1 AND @ks_vista <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_chiave AS ChiaveGiacenzeOk, @ks_vista AS Vista, SHA2(@ks_def, 256) AS Impronta, (SELECT CONCAT(DEFINER, ' ', SECURITY_TYPE) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze') AS Proprietario;
SET @ks_righe = (SELECT COUNT(*) FROM varticoligiacenze);
SET @ks_doppie = @ks_righe - (SELECT COUNT(DISTINCT id, IFNULL(TCid, -1)) FROM varticoligiacenze);
SET @ks_attese = (SELECT COUNT(*) FROM varticolibase v JOIN articoli_giacenze g ON g.ArticoliId = v.id WHERE g.MagazziniId = 1);
SET @ks_altrove = (SELECT COUNT(DISTINCT a.id) FROM articoli a JOIN articoli_giacenze g ON g.ArticoliId = a.id WHERE a.Abilitato = 1 AND NOT EXISTS (SELECT 1 FROM articoli_giacenze h WHERE h.ArticoliId = g.ArticoliId AND h.TCid = g.TCid AND h.MagazziniId = 1));
SELECT @ks_righe AS RigheVista, @ks_doppie AS RigheDoppie, @ks_attese AS RigheMagazzino1, @ks_altrove AS ArticoliAbilitatiSoloInAltriMagazzini;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_vista = 'NUOVA' AND @ks_doppie = 0 AND @ks_righe = @ks_attese, 'ORDINE_DUE_MAGAZZINI_VERIFY_OK', 'STOP: mandare a Claude le tabelle mostrate') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_chiave = NULL;
SET @ks_def = NULL;
SET @ks_vista = NULL;
SET @ks_righe = NULL;
SET @ks_doppie = NULL;
SET @ks_attese = NULL;
SET @ks_altrove = NULL;
```

## 20261224_ORDINE_DUE_MAGAZZINI_1A_rollback.sql

```sql
-- ORDINE-WEB-DUE-MAGAZZINI-1A (rollback): rimette la vista com era (l'ordine con due magazzini torna a fallire).
-- Chiede la conferma: SET @KeepStoreConfirmOrdineDueMagazziniRollback = 1; Esito atteso: ORDINE_DUE_MAGAZZINI_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto) si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(COALESCE(@KeepStoreConfirmOrdineDueMagazziniRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_chiave = (SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND NON_UNIQUE = 0 GROUP BY INDEX_NAME HAVING LOWER(GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) = 'magazziniid,articoliid,tcid') k);
SET @ks_def = REPLACE(COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze'), ''), CONCAT('`', DATABASE(), '`.'), '');
SET @ks_vista = CASE SHA2(@ks_def, 256) WHEN 'fef964df2dc96864df8c669f0fa687ffa692d8afefa0f148981de729e2363168' THEN 'VECCHIA' WHEN '941c8d706b260ed89dd08b158d0a7363e45522dffcc9d6c7eae10659ca76b95b' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_chiave = 1 AND @ks_vista <> 'ALTRA', 1, 0);
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND COALESCE(@KeepStoreConfirmOrdineDueMagazziniRollback, 0) = 1, 'CREATE OR REPLACE VIEW varticoligiacenze AS select `varticolibase`.`id` AS `id`,`varticolibase`.`Codice` AS `Codice`,`varticolibase`.`Ean` AS `Ean`,`varticolibase`.`Descrizione1` AS `Descrizione1`,`varticolibase`.`Descrizione2` AS `Descrizione2`,`varticolibase`.`DescrizioneLunga` AS `DescrizioneLunga`,`varticolibase`.`UmId` AS `UmId`,`varticolibase`.`Vetrina` AS `Vetrina`,`varticolibase`.`MarcheId` AS `MarcheId`,`varticolibase`.`MarcheDescrizione` AS `MarcheDescrizione`,`varticolibase`.`Marche_img` AS `Marche_img`,`varticolibase`.`MarcheOrdinamento` AS `MarcheOrdinamento`,`varticolibase`.`SettoriId` AS `SettoriId`,`varticolibase`.`SettoriCodice` AS `SettoriCodice`,`varticolibase`.`SettoriDescrizione` AS `SettoriDescrizione`,`varticolibase`.`SettoriOrdinamento` AS `SettoriOrdinamento`,`varticolibase`.`CategorieId` AS `CategorieId`,`varticolibase`.`CategorieCodice` AS `CategorieCodice`,`varticolibase`.`CategorieDescrizione` AS `CategorieDescrizione`,`varticolibase`.`CategorieOrdinamento` AS `CategorieOrdinamento`,`varticolibase`.`TipologieId` AS `TipologieId`,`varticolibase`.`TipologieCodice` AS `TipologieCodice`,`varticolibase`.`TipologieDescrizione` AS `TipologieDescrizione`,`varticolibase`.`TipologieOrdinamento` AS `TipologieOrdinamento`,`varticolibase`.`GruppiId` AS `GruppiId`,`varticolibase`.`GruppiCodice` AS `GruppiCodice`,`varticolibase`.`GruppiDescrizione` AS `GruppiDescrizione`,`varticolibase`.`GruppiOrdinamento` AS `GruppiOrdinamento`,`varticolibase`.`SottoGruppiId` AS `SottoGruppiId`,`varticolibase`.`SottogruppiCodice` AS `SottogruppiCodice`,`varticolibase`.`SottogruppiDescrizione` AS `SottogruppiDescrizione`,`varticolibase`.`SottogruppiOrdinamento` AS `SottogruppiOrdinamento`,`varticolibase`.`iva` AS `iva`,`varticoli_iva`.`valore` AS `Valoreiva`,`varticolibase`.`Peso` AS `Peso`,`varticolibase`.`PrezzoAcquisto` AS `PrezzoAcquisto`,`varticolibase`.`ListinoUfficiale` AS `ListinoUfficiale`,`varticolibase`.`Img1` AS `Img1`,`varticolibase`.`Img2` AS `Img2`,`varticolibase`.`Img3` AS `Img3`,`varticolibase`.`Img4` AS `Img4`,`varticolibase`.`LinkProduttore` AS `LinkProduttore`,`varticolibase`.`Brochure` AS `Brochure`,`varticolibase`.`DataCreazione` AS `DataCreazione`,`varticolibase`.`Visite` AS `Visite`,`varticolibase`.`Export` AS `Export`,`varticolibase`.`SpedizioneGratis_Listini` AS `SpedizioneGratis_Listini`,`varticolibase`.`SpedizioneGratis_Data_Inizio` AS `SpedizioneGratis_Data_Inizio`,`varticolibase`.`SpedizioneGratis_Data_Fine` AS `SpedizioneGratis_Data_Fine`,`articoli_giacenze`.`TCid` AS `TCid`,`articoli_giacenze`.`Giacenza` AS `Giacenza`,`articoli_giacenze`.`InOrdine` AS `InOrdine`,`articoli_giacenze`.`Disponibilita` AS `Disponibilita`,`articoli_giacenze`.`Impegnata` AS `Impegnata`,`articoli_giacenze`.`ScortaMinima` AS `ScortaMinima` from ((`varticolibase` join `articoli_giacenze` on((`varticolibase`.`id` = `articoli_giacenze`.`ArticoliId`))) left join `varticoli_iva` on((`varticoli_iva`.`ArticoliId` = `varticolibase`.`id`)))', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'DROP', 'CREATE VIEW', 'SHOW VIEW'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_chiave = (SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND NON_UNIQUE = 0 GROUP BY INDEX_NAME HAVING LOWER(GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX)) = 'magazziniid,articoliid,tcid') k);
SET @ks_def = REPLACE(COALESCE((SELECT VIEW_DEFINITION FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze'), ''), CONCAT('`', DATABASE(), '`.'), '');
SET @ks_vista = CASE SHA2(@ks_def, 256) WHEN 'fef964df2dc96864df8c669f0fa687ffa692d8afefa0f148981de729e2363168' THEN 'VECCHIA' WHEN '941c8d706b260ed89dd08b158d0a7363e45522dffcc9d6c7eae10659ca76b95b' THEN 'NUOVA' ELSE 'ALTRA' END;
SET @ks_pre = IF(@ks_priv = 4 AND @ks_verok = 1 AND @ks_chiave = 1 AND @ks_vista <> 'ALTRA', 1, 0);
SELECT @ks_priv AS Permessi_su_4, @ks_verok AS VersioneOk, @ks_chiave AS ChiaveGiacenzeOk, @ks_vista AS Vista, SHA2(@ks_def, 256) AS Impronta, (SELECT CONCAT(DEFINER, ' ', SECURITY_TYPE) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoligiacenze') AS Proprietario;
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_vista = 'VECCHIA', 'ORDINE_DUE_MAGAZZINI_ROLLBACK_OK', 'STOP: ripristino incompleto') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_verok = NULL;
SET @ks_chiave = NULL;
SET @ks_def = NULL;
SET @ks_vista = NULL;
SET @KeepStoreConfirmOrdineDueMagazziniRollback = NULL;
```
