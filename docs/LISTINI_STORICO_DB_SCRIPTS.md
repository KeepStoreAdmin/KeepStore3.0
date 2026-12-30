# Script `LISTINI-STORICO-1A`: storico dei prezzi dei listini e delle offerte

Servono alla schermata «Gestione listini» rifatta. **IN ATTESA: non eseguire su `taikun` finché il PO non lo decide.** Si eseguono solo su `taikun`, collegati come `ks_taikun`, con «Halt Execution of Queries on Error» attivo e i gestionali chiusi. Ordine: preflight, forward, verify. Gli altri archivi li allinea il programma di allineamento, trigger compresi.

**Prima dello script serve Enzo (errore 1419).** Letto dal PO su `taikun` il 30/12/2026: log binario 1, fiducia 0, `ks_taikun` senza `SUPER`: MySQL rifiuta i trigger e il preflight risponde `STOP`. La sera degli script Enzo, col suo account di amministratore, esegue `SET GLOBAL log_bin_trust_function_creators = 1;`, il PO esegue preflight, forward e verify, poi Enzo rimette `SET GLOBAL log_bin_trust_function_creators = 0;`. L'impostazione vale per tutto il server: va accesa solo per quei minuti e di nuovo quando si allineano gli altri archivi. Non si dà `SUPER` a `ks_taikun`. Provato su un MySQL 8.4.13 usa e getta con le stesse impostazioni: con 0 non resta creato niente, con 1 riesce, rimesso a 0 lo storico continua a registrare.

Senza queste tabelle il programma salva i prezzi come oggi: restano spenti soltanto «Cambia prezzi», «Storico» e «Va bene così».

## 20261230_LISTINI_STORICO_1A_preflight.sql

```sql
-- LISTINI-STORICO-1A (preflight, SOLA LETTURA). Esito atteso: LISTINI_STORICO_PREFLIGHT_OK.
-- RegistroOk = 0: per creare i trigger il server chiede un permesso in piu (errore 1419): fermarsi e dirlo.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT). Lo script si ferma se sono diversi.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ck_indice = IF((SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_listini' AND NON_UNIQUE = 0 AND INDEX_NAME <> 'PRIMARY' GROUP BY INDEX_NAME HAVING GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY LOWER(COLUMN_NAME)) = 'articoliid,nlistino') x) >= 1, 1, 0);
SET @ks_ck_trigger = IF((SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE IN ('articoli_listini', 'offerte', 'offertedettaglio') AND TRIGGER_NAME NOT IN ('listini_storico_insert', 'listini_storico_update', 'listini_storico_delete', 'offerte_storico_insert', 'offerte_storico_update', 'offerte_storico_delete', 'offertedettaglio_storico_insert', 'offertedettaglio_storico_update', 'offertedettaglio_storico_delete')) = 0, 1, 0);
SET @ks_ck_registro = IF(@@global.log_bin = 0 OR @@global.log_bin_trust_function_creators = 1 OR (SELECT COUNT(*) FROM information_schema.USER_PRIVILEGES p WHERE p.PRIVILEGE_TYPE = 'SUPER' AND REPLACE(p.GRANTEE, '''', '') = CURRENT_USER()) > 0, 1, 0);
SELECT @ks_ck_indice AS IndiceUnicoOk, @ks_ck_trigger AS NessunAltroTriggerOk, @ks_ck_registro AS RegistroOk,
       IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1, 'LISTINI_STORICO_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261230_LISTINI_STORICO_1A_forward.sql

```sql
-- LISTINI-STORICO-1A (forward). Quattro tabelle nuove e nove trigger; nessuna colonna cambiata, nessun prezzo toccato. Ripetibile.
-- In SQLyog attivare Halt Execution of Queries on Error: i trigger non possono ricontrollare da soli database e account.
-- Esito atteso: LISTINI_STORICO_FORWARD_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT). Lo script si ferma se sono diversi.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ck_indice = IF((SELECT COUNT(*) FROM (SELECT INDEX_NAME FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_listini' AND NON_UNIQUE = 0 AND INDEX_NAME <> 'PRIMARY' GROUP BY INDEX_NAME HAVING GROUP_CONCAT(LOWER(COLUMN_NAME) ORDER BY LOWER(COLUMN_NAME)) = 'articoliid,nlistino') x) >= 1, 1, 0);
SET @ks_ck_trigger = IF((SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE IN ('articoli_listini', 'offerte', 'offertedettaglio') AND TRIGGER_NAME NOT IN ('listini_storico_insert', 'listini_storico_update', 'listini_storico_delete', 'offerte_storico_insert', 'offerte_storico_update', 'offerte_storico_delete', 'offertedettaglio_storico_insert', 'offertedettaglio_storico_update', 'offertedettaglio_storico_delete')) = 0, 1, 0);
SET @ks_ck_registro = IF(@@global.log_bin = 0 OR @@global.log_bin_trust_function_creators = 1 OR (SELECT COUNT(*) FROM information_schema.USER_PRIVILEGES p WHERE p.PRIVILEGE_TYPE = 'SUPER' AND REPLACE(p.GRANTEE, '''', '') = CURRENT_USER()) > 0, 1, 0);

-- STEP 1 tabella listini_operazioni
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1, 'CREATE TABLE IF NOT EXISTS listini_operazioni (Id int NOT NULL AUTO_INCREMENT COMMENT ''Numero_operazione'', Quando datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT ''Data_e_ora'', Operatore varchar(100) NOT NULL DEFAULT '''' COMMENT ''Chi_ha_fatto_il_cambio'', Tipo varchar(20) NOT NULL COMMENT ''avvio_nuovo_cambio_scheda_controllo_annullo'', Descrizione varchar(500) NOT NULL DEFAULT '''' COMMENT ''Che_cosa_e_stato_fatto'', NListino int DEFAULT NULL COMMENT ''Listino_cambiato'', Stato tinyint NOT NULL DEFAULT 0 COMMENT ''0_in_corso_1_chiusa_2_annullata'', Annulla int DEFAULT NULL COMMENT ''Operazione_annullata_da_questa'', Righe int NOT NULL DEFAULT 0 COMMENT ''Prezzi_cambiati'', PRIMARY KEY (Id), KEY idx_listini_operazioni_quando (Quando), KEY idx_listini_operazioni_listino (NListino, Id)) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci COMMENT = ''Cambi_ai_listini''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 2 tabella listini_storico
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1, 'CREATE TABLE IF NOT EXISTS listini_storico (Id bigint NOT NULL AUTO_INCREMENT COMMENT ''Numero_riga'', Quando datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT ''Data_e_ora'', Operazione int DEFAULT NULL COMMENT ''Id_operazione_vuoto_se_altro'', Azione char(1) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT ''I_nuovo_U_cambiato_D_tolto'', ArticoliId int NOT NULL COMMENT ''Id_articolo'', NListino int NOT NULL DEFAULT 0 COMMENT ''Numero_listino'', VenditaPrima double(15,8) DEFAULT NULL COMMENT ''PrezzoVendita_prima'', VenditaDopo double(15,8) DEFAULT NULL COMMENT ''PrezzoVendita_dopo'', Sconto1Prima double(15,8) DEFAULT NULL COMMENT ''sconto1_prima'', Sconto1Dopo double(15,8) DEFAULT NULL COMMENT ''sconto1_dopo'', Sconto2Prima double(15,8) DEFAULT NULL COMMENT ''sconto2_prima'', Sconto2Dopo double(15,8) DEFAULT NULL COMMENT ''sconto2_dopo'', PrezzoPrima double(15,8) DEFAULT NULL COMMENT ''Prezzo_prima'', PrezzoDopo double(15,8) DEFAULT NULL COMMENT ''Prezzo_dopo'', IvatoPrima double(15,8) DEFAULT NULL COMMENT ''PrezzoIvato_prima'', IvatoDopo double(15,8) DEFAULT NULL COMMENT ''PrezzoIvato_dopo'', RcPrima double(15,8) DEFAULT NULL COMMENT ''PrezzoRC_prima'', RcDopo double(15,8) DEFAULT NULL COMMENT ''PrezzoRC_dopo'', RicaricoPrima double(15,8) DEFAULT NULL COMMENT ''Ricarico_prima'', RicaricoDopo double(15,8) DEFAULT NULL COMMENT ''Ricarico_dopo'', PRIMARY KEY (Id), KEY idx_listini_storico_articolo (ArticoliId, NListino, Id), KEY idx_listini_storico_operazione (Operazione, Id), KEY idx_listini_storico_quando (Quando), KEY idx_listini_storico_listino (NListino, Operazione, Quando)) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci COMMENT = ''Storico_prezzi_dei_listini''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 3 tabella listini_verificati
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1, 'CREATE TABLE IF NOT EXISTS listini_verificati (ArticoliId int NOT NULL COMMENT ''Id_articolo'', NListino int NOT NULL COMMENT ''Numero_listino'', Motivo tinyint NOT NULL COMMENT ''1_sotto_costo_2_sopra_pubblico_4_sconti_8_senza_prezzo'', Prezzo double(15,8) NOT NULL DEFAULT 0 COMMENT ''Prezzo_quando_e_stato_detto_va_bene'', Confronto double(15,8) NOT NULL DEFAULT 0 COMMENT ''Costo_o_prezzo_di_confronto'', Operatore varchar(100) NOT NULL DEFAULT '''' COMMENT ''Chi_ha_controllato'', Quando datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT ''Data_e_ora'', PRIMARY KEY (ArticoliId, NListino, Motivo)) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci COMMENT = ''Prezzi_controllati_va_bene_cosi''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 4 tabella offerte_storico
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1, 'CREATE TABLE IF NOT EXISTS offerte_storico (Id bigint NOT NULL AUTO_INCREMENT COMMENT ''Numero_riga'', Quando datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT ''Data_e_ora'', Dettaglio tinyint NOT NULL COMMENT ''0_offerta_1_dettaglio'', RigaId int NOT NULL COMMENT ''Id_della_riga'', OfferteId int NOT NULL COMMENT ''Id_offerta'', Azione char(1) CHARACTER SET ascii COLLATE ascii_bin NOT NULL COMMENT ''I_nuova_U_cambiata_D_tolta'', Prima json DEFAULT NULL COMMENT ''Valori_prima'', Dopo json DEFAULT NULL COMMENT ''Valori_dopo'', PRIMARY KEY (Id), KEY idx_offerte_storico_offerta (OfferteId, Id), KEY idx_offerte_storico_quando (Quando)) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci COMMENT = ''Storico_offerte''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 5 da quando esiste lo storico (una riga sola)
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1, 'INSERT INTO listini_operazioni (Tipo, Descrizione, Stato) SELECT ''avvio'', ''Inizio dello storico dei listini'', 1 FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM listini_operazioni WHERE Tipo = ''avvio'')', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 6 controllo ripetuto, poi i trigger
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_indice = 1 AND @ks_ck_trigger = 1 AND @ks_ck_registro = 1 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('listini_operazioni', 'listini_storico', 'listini_verificati', 'offerte_storico')) = 4, 'SELECT ''PRONTO_PER_I_TRIGGER'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP TRIGGER IF EXISTS listini_storico_insert;
DELIMITER $$
CREATE TRIGGER listini_storico_insert AFTER INSERT ON articoli_listini FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF IFNULL(NEW.PrezzoVendita, 0) <> 0 OR IFNULL(NEW.Prezzo, 0) <> 0 OR IFNULL(NEW.PrezzoIvato, 0) <> 0 THEN
    INSERT INTO listini_storico (Operazione, Azione, ArticoliId, NListino, VenditaDopo, Sconto1Dopo, Sconto2Dopo, PrezzoDopo, IvatoDopo, RcDopo, RicaricoDopo)
    VALUES ((SELECT o.Id FROM listini_operazioni o WHERE o.Id = @ks_listini_operazione AND o.Stato = 0), 'I', NEW.ArticoliId, IFNULL(NEW.NListino, 0), NEW.PrezzoVendita, NEW.sconto1, NEW.sconto2, NEW.Prezzo, NEW.PrezzoIvato, NEW.PrezzoRC, NEW.Ricarico);
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS listini_storico_update;
DELIMITER $$
CREATE TRIGGER listini_storico_update AFTER UPDATE ON articoli_listini FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF ABS(IFNULL(NEW.PrezzoVendita, 0) - IFNULL(OLD.PrezzoVendita, 0)) > 0.000001 OR ABS(IFNULL(NEW.sconto1, 0) - IFNULL(OLD.sconto1, 0)) > 0.000001 OR ABS(IFNULL(NEW.sconto2, 0) - IFNULL(OLD.sconto2, 0)) > 0.000001 OR ABS(IFNULL(NEW.Prezzo, 0) - IFNULL(OLD.Prezzo, 0)) > 0.000001 OR ABS(IFNULL(NEW.PrezzoIvato, 0) - IFNULL(OLD.PrezzoIvato, 0)) > 0.000001 THEN
    INSERT INTO listini_storico (Operazione, Azione, ArticoliId, NListino, VenditaPrima, VenditaDopo, Sconto1Prima, Sconto1Dopo, Sconto2Prima, Sconto2Dopo, PrezzoPrima, PrezzoDopo, IvatoPrima, IvatoDopo, RcPrima, RcDopo, RicaricoPrima, RicaricoDopo)
    VALUES ((SELECT o.Id FROM listini_operazioni o WHERE o.Id = @ks_listini_operazione AND o.Stato = 0), 'U', NEW.ArticoliId, IFNULL(NEW.NListino, 0), OLD.PrezzoVendita, NEW.PrezzoVendita, OLD.sconto1, NEW.sconto1, OLD.sconto2, NEW.sconto2, OLD.Prezzo, NEW.Prezzo, OLD.PrezzoIvato, NEW.PrezzoIvato, OLD.PrezzoRC, NEW.PrezzoRC, OLD.Ricarico, NEW.Ricarico);
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS listini_storico_delete;
DELIMITER $$
CREATE TRIGGER listini_storico_delete AFTER DELETE ON articoli_listini FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF IFNULL(OLD.PrezzoVendita, 0) <> 0 OR IFNULL(OLD.Prezzo, 0) <> 0 OR IFNULL(OLD.PrezzoIvato, 0) <> 0 THEN
    INSERT INTO listini_storico (Operazione, Azione, ArticoliId, NListino, VenditaPrima, Sconto1Prima, Sconto2Prima, PrezzoPrima, IvatoPrima, RcPrima, RicaricoPrima)
    VALUES ((SELECT o.Id FROM listini_operazioni o WHERE o.Id = @ks_listini_operazione AND o.Stato = 0), 'D', OLD.ArticoliId, IFNULL(OLD.NListino, 0), OLD.PrezzoVendita, OLD.sconto1, OLD.sconto2, OLD.Prezzo, OLD.PrezzoIvato, OLD.PrezzoRC, OLD.Ricarico);
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS offerte_storico_insert;
DELIMITER $$
CREATE TRIGGER offerte_storico_insert AFTER INSERT ON offerte FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF TRUE THEN
    INSERT INTO offerte_storico (Dettaglio, RigaId, OfferteId, Azione, Prima, Dopo)
    VALUES (0, NEW.id, NEW.id, 'I', NULL, JSON_OBJECT('AziendeId', NEW.AziendeId, 'DataInizio', NEW.DataInizio, 'DataFine', NEW.DataFine, 'DaListino', NEW.DaListino, 'AListino', NEW.AListino, 'UtentiId', NEW.UtentiId, 'QntMinima', NEW.QntMinima, 'Multipli', NEW.Multipli, 'Prezzo', NEW.Prezzo, 'Sconto', NEW.Sconto, 'Abilitato', NEW.Abilitato));
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS offerte_storico_update;
DELIMITER $$
CREATE TRIGGER offerte_storico_update AFTER UPDATE ON offerte FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF NOT (NEW.AziendeId <=> OLD.AziendeId AND NEW.DataInizio <=> OLD.DataInizio AND NEW.DataFine <=> OLD.DataFine AND NEW.DaListino <=> OLD.DaListino AND NEW.AListino <=> OLD.AListino AND NEW.UtentiId <=> OLD.UtentiId AND NEW.QntMinima <=> OLD.QntMinima AND NEW.Multipli <=> OLD.Multipli AND NEW.Prezzo <=> OLD.Prezzo AND NEW.Sconto <=> OLD.Sconto AND NEW.Abilitato <=> OLD.Abilitato) THEN
    INSERT INTO offerte_storico (Dettaglio, RigaId, OfferteId, Azione, Prima, Dopo)
    VALUES (0, NEW.id, NEW.id, 'U', JSON_OBJECT('AziendeId', OLD.AziendeId, 'DataInizio', OLD.DataInizio, 'DataFine', OLD.DataFine, 'DaListino', OLD.DaListino, 'AListino', OLD.AListino, 'UtentiId', OLD.UtentiId, 'QntMinima', OLD.QntMinima, 'Multipli', OLD.Multipli, 'Prezzo', OLD.Prezzo, 'Sconto', OLD.Sconto, 'Abilitato', OLD.Abilitato), JSON_OBJECT('AziendeId', NEW.AziendeId, 'DataInizio', NEW.DataInizio, 'DataFine', NEW.DataFine, 'DaListino', NEW.DaListino, 'AListino', NEW.AListino, 'UtentiId', NEW.UtentiId, 'QntMinima', NEW.QntMinima, 'Multipli', NEW.Multipli, 'Prezzo', NEW.Prezzo, 'Sconto', NEW.Sconto, 'Abilitato', NEW.Abilitato));
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS offerte_storico_delete;
DELIMITER $$
CREATE TRIGGER offerte_storico_delete AFTER DELETE ON offerte FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF TRUE THEN
    INSERT INTO offerte_storico (Dettaglio, RigaId, OfferteId, Azione, Prima, Dopo)
    VALUES (0, OLD.id, OLD.id, 'D', JSON_OBJECT('AziendeId', OLD.AziendeId, 'DataInizio', OLD.DataInizio, 'DataFine', OLD.DataFine, 'DaListino', OLD.DaListino, 'AListino', OLD.AListino, 'UtentiId', OLD.UtentiId, 'QntMinima', OLD.QntMinima, 'Multipli', OLD.Multipli, 'Prezzo', OLD.Prezzo, 'Sconto', OLD.Sconto, 'Abilitato', OLD.Abilitato), NULL);
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS offertedettaglio_storico_insert;
DELIMITER $$
CREATE TRIGGER offertedettaglio_storico_insert AFTER INSERT ON offertedettaglio FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF TRUE THEN
    INSERT INTO offerte_storico (Dettaglio, RigaId, OfferteId, Azione, Prima, Dopo)
    VALUES (1, NEW.id, NEW.OfferteId, 'I', NULL, JSON_OBJECT('OfferteId', NEW.OfferteId, 'MarcheId', NEW.MarcheId, 'SettoriId', NEW.SettoriId, 'CategorieId', NEW.CategorieId, 'TipologieId', NEW.TipologieId, 'GruppiId', NEW.GruppiId, 'SottoGruppiId', NEW.SottoGruppiId, 'ArticoliId', NEW.ArticoliId, 'TcId', NEW.TcId));
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS offertedettaglio_storico_update;
DELIMITER $$
CREATE TRIGGER offertedettaglio_storico_update AFTER UPDATE ON offertedettaglio FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF NOT (NEW.OfferteId <=> OLD.OfferteId AND NEW.MarcheId <=> OLD.MarcheId AND NEW.SettoriId <=> OLD.SettoriId AND NEW.CategorieId <=> OLD.CategorieId AND NEW.TipologieId <=> OLD.TipologieId AND NEW.GruppiId <=> OLD.GruppiId AND NEW.SottoGruppiId <=> OLD.SottoGruppiId AND NEW.ArticoliId <=> OLD.ArticoliId AND NEW.TcId <=> OLD.TcId) THEN
    INSERT INTO offerte_storico (Dettaglio, RigaId, OfferteId, Azione, Prima, Dopo)
    VALUES (1, NEW.id, NEW.OfferteId, 'U', JSON_OBJECT('OfferteId', OLD.OfferteId, 'MarcheId', OLD.MarcheId, 'SettoriId', OLD.SettoriId, 'CategorieId', OLD.CategorieId, 'TipologieId', OLD.TipologieId, 'GruppiId', OLD.GruppiId, 'SottoGruppiId', OLD.SottoGruppiId, 'ArticoliId', OLD.ArticoliId, 'TcId', OLD.TcId), JSON_OBJECT('OfferteId', NEW.OfferteId, 'MarcheId', NEW.MarcheId, 'SettoriId', NEW.SettoriId, 'CategorieId', NEW.CategorieId, 'TipologieId', NEW.TipologieId, 'GruppiId', NEW.GruppiId, 'SottoGruppiId', NEW.SottoGruppiId, 'ArticoliId', NEW.ArticoliId, 'TcId', NEW.TcId));
  END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS offertedettaglio_storico_delete;
DELIMITER $$
CREATE TRIGGER offertedettaglio_storico_delete AFTER DELETE ON offertedettaglio FOR EACH ROW
BEGIN
  DECLARE CONTINUE HANDLER FOR SQLSTATE '42S02' BEGIN END;
  IF TRUE THEN
    INSERT INTO offerte_storico (Dettaglio, RigaId, OfferteId, Azione, Prima, Dopo)
    VALUES (1, OLD.id, OLD.OfferteId, 'D', JSON_OBJECT('OfferteId', OLD.OfferteId, 'MarcheId', OLD.MarcheId, 'SettoriId', OLD.SettoriId, 'CategorieId', OLD.CategorieId, 'TipologieId', OLD.TipologieId, 'GruppiId', OLD.GruppiId, 'SottoGruppiId', OLD.SottoGruppiId, 'ArticoliId', OLD.ArticoliId, 'TcId', OLD.TcId), NULL);
  END IF;
END$$
DELIMITER ;

SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('listini_operazioni', 'listini_storico', 'listini_verificati', 'offerte_storico')) = 4
      AND (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('listini_storico_insert', 'listini_storico_update', 'listini_storico_delete', 'offerte_storico_insert', 'offerte_storico_update', 'offerte_storico_delete', 'offertedettaglio_storico_insert', 'offertedettaglio_storico_update', 'offertedettaglio_storico_delete')) = 9
      AND (SELECT COUNT(*) FROM listini_operazioni WHERE Tipo = 'avvio') = 1, 'LISTINI_STORICO_FORWARD_OK', 'STOP: manca qualcosa') AS Esito;
SET @ks_s = NULL;
```

## 20261230_LISTINI_STORICO_1A_verify.sql

```sql
-- LISTINI-STORICO-1A (verify, SOLA LETTURA). Esito atteso: LISTINI_STORICO_VERIFY_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT). Lo script si ferma se sono diversi.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT TRIGGER_NAME, EVENT_MANIPULATION, EVENT_OBJECT_TABLE FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('listini_storico_insert', 'listini_storico_update', 'listini_storico_delete', 'offerte_storico_insert', 'offerte_storico_update', 'offerte_storico_delete', 'offertedettaglio_storico_insert', 'offertedettaglio_storico_update', 'offertedettaglio_storico_delete') ORDER BY 1;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('listini_operazioni', 'listini_storico', 'listini_verificati', 'offerte_storico')) = 4
      AND (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('listini_storico_insert', 'listini_storico_update', 'listini_storico_delete', 'offerte_storico_insert', 'offerte_storico_update', 'offerte_storico_delete', 'offertedettaglio_storico_insert', 'offertedettaglio_storico_update', 'offertedettaglio_storico_delete')) = 9
      AND (SELECT COUNT(*) FROM listini_operazioni WHERE Tipo = 'avvio') = 1, 'LISTINI_STORICO_VERIFY_OK', 'STOP: manca qualcosa') AS Esito;
SET @ks_s = NULL;
```

## 20261230_LISTINI_STORICO_1A_rollback.sql

```sql
-- LISTINI-STORICO-1A (rollback). Toglie i trigger e cancella le quattro tabelle CON tutto lo storico raccolto. I prezzi non cambiano.
-- Prima, nella stessa sessione: SET @KeepStoreConfirmDropListiniStorico = 1; la conferma vale una volta.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT). Lo script si ferma se sono diversi.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmDropListiniStorico, 0);
SET @KeepStoreConfirmDropListiniStorico = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1, 'SELECT ''CONFERMATO'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_NON_CONFERMATO'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP TRIGGER IF EXISTS listini_storico_insert;
DROP TRIGGER IF EXISTS listini_storico_update;
DROP TRIGGER IF EXISTS listini_storico_delete;
DROP TRIGGER IF EXISTS offerte_storico_insert;
DROP TRIGGER IF EXISTS offerte_storico_update;
DROP TRIGGER IF EXISTS offerte_storico_delete;
DROP TRIGGER IF EXISTS offertedettaglio_storico_insert;
DROP TRIGGER IF EXISTS offertedettaglio_storico_update;
DROP TRIGGER IF EXISTS offertedettaglio_storico_delete;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1, 'DROP TABLE IF EXISTS listini_operazioni, listini_storico, listini_verificati, offerte_storico', 'SELECT * FROM information_schema.KEEPSTORE_STOP_LISTINI_STORICO_NON_CONFERMATO'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('listini_operazioni', 'listini_storico', 'listini_verificati', 'offerte_storico')) = 0 AND (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('listini_storico_insert', 'listini_storico_update', 'listini_storico_delete', 'offerte_storico_insert', 'offerte_storico_update', 'offerte_storico_delete', 'offertedettaglio_storico_insert', 'offertedettaglio_storico_update', 'offertedettaglio_storico_delete')) = 0, 'LISTINI_STORICO_ROLLBACK_OK', 'STOP: resta qualcosa') AS Esito;
SET @ks_conferma = NULL;
SET @ks_s = NULL;
```
