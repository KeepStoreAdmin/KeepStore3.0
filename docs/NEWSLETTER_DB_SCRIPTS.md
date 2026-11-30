# Script della migrazione `NEWSLETTER-TABLE-1A` (cinque)

Tabella degli iscritti alla newsletter per azienda, sincronizzata dal database con `utenti.NewsLetter` (decisioni del PO del 29/11/2026: elenco nel codice del database, disiscrizione per azienda, reiscrizione esplicita possibile, default del gestionale invariato). Ordine: **preflight** (sola lettura) → **forward** (su `taikun`, lo esegue il PO) → **verify**; negli altri database il programma di confronto di Enzo porta la struttura (tabella, indice, funzione, routine, trigger, vista) e poi si esegue **dati**, quindi **verify**. **rollback** solo con conferma esplicita. Ogni script e uguale per tutti i database: nessun `USE`, nessun nome di database, cliente, dominio o account, nessun `DEFINER`. Provati sul LAB da `Tools/Test-NewsletterDb.ps1`. **Con quale utente (regola IMPORTANTE del PO del 30/11/2026, in [AGENTS](../AGENTS.md)):** d'ora in poi ogni esecuzione su `taikun` avviene collegati come `ks_taikun`, mai come `ADMINROOT`; la prima applicazione (29/11/2026) e avvenuta come `ADMINROOT`, prima della regola: funzione, routine, trigger e vista si ricreano con il proprietario giusto con gli script di [NEWSLETTER_OWNER_DB_SCRIPTS](NEWSLETTER_OWNER_DB_SCRIPTS.md) (`NEWSLETTER-DB-OWNER-1A`), da eseguire dopo che Enzo ha sistemato l'utente `ks_taikun`.

**Come copiare uno script (per esempio in SQLyog).** Ogni script sta fra una riga ```` ```sql ```` e una riga ```` ``` ````: queste due righe servono solo a delimitarlo nella pagina e **non vanno copiate**. Copiare dalla prima riga dopo ```` ```sql ```` (che inizia con `-- NEWSLETTER-TABLE-1A`) fino all'ultima riga prima della ```` ``` ```` di chiusura. Se si copia per sbaglio anche la riga ```` ``` ````, l'ultima query da `Error Code: 1064 ... near '```'`: lo script e comunque andato a buon fine, conta il suo esito (`..._OK`, oppure un errore su `information_schema.KEEPSTORE_STOP_...`). Gli avvisi su `binlog_format` del preflight sono normali (MySQL 8 la segnala come variabile deprecata). Su GitHub il pulsante di copia in alto a destra del riquadro copia gia il solo script.

## 20261129_NEWSLETTER_TABLE_1A_preflight.sql

```sql
-- NEWSLETTER-TABLE-1A (preflight). SOLA LETTURA: non scrive nulla. Eseguire sul database di destinazione prima del forward.
-- Esito atteso: NEWSLETTER_DB_PREFLIGHT_OK. Altrimenti si ferma con un errore su information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_PRECONDITION.
SELECT VERSION() AS Versione, DATABASE() AS DatabaseCorrente, @@global.log_bin AS LogBinario, @@global.binlog_format AS FormatoLog,
       (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME IN ('Id', 'AziendeId', 'Email', 'NewsLetter', 'UtentiTipoId')) AS ColonneUtenti_su_5,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored') AS RegistroParametri_su_1,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('newsletter_iscritti', 'vnewsletter_iscritti')) AS OggettiNewsletterGiaPresenti,
       (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'utenti') AS TriggerSuUtenti,
       (SELECT COUNT(*) FROM utenti WHERE Email REGEXP '^[[:space:]]') AS EmailConSpazioIniziale_da_correggere,
       (SELECT COLLATION_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email') AS CollazioneEmail_deve_finire_in_ci;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_utenti = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND ((COLUMN_NAME = 'Id' AND DATA_TYPE = 'int') OR (COLUMN_NAME = 'AziendeId' AND DATA_TYPE = 'int') OR (COLUMN_NAME = 'Email' AND DATA_TYPE = 'varchar') OR (COLUMN_NAME = 'NewsLetter' AND DATA_TYPE = 'int') OR (COLUMN_NAME = 'UtentiTipoId' AND DATA_TYPE = 'int'))) = 5, 1, 0);
SET @ks_ck_registro = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored') = 1, 1, 0);
-- il prefiltro LIKE delle routine richiede una collation di utenti.Email che non distingua maiuscole e minuscole (nome che finisce in _ci)
SET @ks_ck_collation = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email' AND COLLATION_NAME LIKE '%\_ci') = 1, 1, 0);
SET @ks_s = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_utenti = 1 AND @ks_ck_registro = 1 AND @ks_ck_collation = 1, 'SELECT ''NEWSLETTER_DB_PREFLIGHT_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_TABLE_1A_forward.sql

```sql
-- NEWSLETTER-TABLE-1A (forward).
-- Nessuna istruzione USE: l'operatore sceglie il database di destinazione nello strumento.
-- Un solo testo, identico per ogni database KeepStore: non nomina database, clienti, domini o account; nessun DEFINER (il proprietario di funzione, routine, trigger e vista e chi esegue lo script).
-- Lo esegue il Product Owner, un database alla volta, dopo un preflight OK. Mai --force. Con il log binario attivo, creare funzioni e trigger richiede i privilegi di amministratore
-- (o log_bin_trust_function_creators): come per le migrazioni precedenti.
-- SQLyog: attivare 'Halt Execution of Queries on Error' e, dopo qualunque STOP o errore, chiudere la connessione prima di rilanciare qualcosa.
-- La tabella utenti NON cambia colonne (il gestionale salva passando tutte le colonne per posizione): riceve solo un indice e cinque trigger nuovi; i trigger esistenti non cambiano.
-- Regole (database autorevole):
--   * indirizzo = e-mail normalizzata da UNA funzione (NewsletterEmail: spazi ai lati tolti, minuscole, solo ASCII, nessuno spazio interno); e-mail non valida = nessuna riga;
--   * Iscritto = 0 se DisiscrittoEsplicito, altrimenti 1 se IscrittoDiretto o se un cliente della stessa azienda con quell'indirizzo ha NewsLetter = 1 e UtentiTipoId diverso da 5;
--   * una disiscrizione esplicita (NewsletterImposta con 0) vale per l'azienda: un salvataggio successivo della scheda o una registrazione automatica non reiscrivono
--     (il trigger BEFORE rimette NewsLetter = 0); solo NewsletterImposta con 1 (azione esplicita) reiscrive;
--   * ConsensoVerificato e DataConsenso solo da NewsletterImposta con consenso = 1; l'importazione segna i clienti di oggi con consenso NON verificato.
-- Passi (ognuno contrassegnato da una riga '-- STEP n'; il test li usa per simulare un'interruzione dopo ciascuno):
--   1 tabella newsletter_iscritti; 2 indice su utenti (AziendeId, Email); 3 funzione e due routine; 4 cinque trigger su utenti; 5 vista vnewsletter_iscritti;
--   6 importazione dai clienti (solo righe nuove: rieseguita non annulla scelte successive); 7 righe di sysparametristored di NewsletterImposta; 8 controllo finale.
-- Ripetibile dopo qualunque interruzione. Ritorno indietro: lo script rollback (cancella la tabella: chiede una conferma esplicita).

SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_utenti = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND ((COLUMN_NAME = 'Id' AND DATA_TYPE = 'int') OR (COLUMN_NAME = 'AziendeId' AND DATA_TYPE = 'int') OR (COLUMN_NAME = 'Email' AND DATA_TYPE = 'varchar') OR (COLUMN_NAME = 'NewsLetter' AND DATA_TYPE = 'int') OR (COLUMN_NAME = 'UtentiTipoId' AND DATA_TYPE = 'int'))) = 5, 1, 0);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_utenti = 1 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored') = 1
                AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email' AND COLLATION_NAME LIKE '%\_ci') = 1, 1, 0);
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_DB_FORWARD_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 TABELLA: newsletter_iscritti (una riga per azienda e indirizzo; codice di disiscrizione casuale creato dal database, per un collegamento futuro)
SET @ks_s = IF(@ks_go = 1 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 0, 'CREATE TABLE newsletter_iscritti (
  Id int NOT NULL AUTO_INCREMENT,
  AziendeId int NOT NULL,
  Email varchar(254) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  UtentiId int NULL,
  Iscritto int NOT NULL DEFAULT 0,
  IscrittoDiretto int NOT NULL DEFAULT 0,
  DisiscrittoEsplicito int NOT NULL DEFAULT 0,
  ConsensoVerificato int NOT NULL DEFAULT 0,
  Origine varchar(30) CHARACTER SET ascii COLLATE ascii_general_ci NOT NULL DEFAULT ''utenti'',
  DataIscrizione datetime NULL,
  DataDisiscrizione datetime NULL,
  DataConsenso datetime NULL,
  DataModifica timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CodiceDisiscrizione char(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT (HEX(RANDOM_BYTES(16))),
  Note varchar(250) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci NULL,
  PRIMARY KEY (Id),
  UNIQUE KEY ux_newsletter_iscritti_azienda_email (AziendeId, Email),
  UNIQUE KEY ux_newsletter_iscritti_codice (CodiceDisiscrizione),
  KEY ix_newsletter_iscritti_utente (UtentiId),
  CONSTRAINT ck_newsletter_iscritti_flag CHECK (Iscritto IN (0, 1) AND IscrittoDiretto IN (0, 1) AND DisiscrittoEsplicito IN (0, 1) AND ConsensoVerificato IN (0, 1))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 2 INDICE: utenti (AziendeId, Email) per trovare i clienti di un indirizzo senza leggere tutta la tabella (nessuna colonna nuova)
SET @ks_s = IF(@ks_go = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND INDEX_NAME = 'ix_utenti_azienda_email') = 0, 'CREATE INDEX ix_utenti_azienda_email ON utenti (AziendeId, Email)', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 3 ROUTINE: funzione NewsletterEmail, routine NewsletterRicalcola (stato di un indirizzo) e NewsletterImposta (azione esplicita: iscrivi o disiscrivi)
DELIMITER $$
DROP FUNCTION IF EXISTS `NewsletterEmail`$$
CREATE FUNCTION `NewsletterEmail`(parEmail varchar(254)) RETURNS varchar(254) CHARSET ascii COLLATE ascii_bin
    DETERMINISTIC NO SQL
BEGIN
    DECLARE e varchar(254) CHARSET utf8mb4 COLLATE utf8mb4_bin;
    IF parEmail IS NULL THEN
        RETURN NULL;
    END IF;
    SET e = LOWER(TRIM(parEmail));
    IF CHAR_LENGTH(e) < 6 OR CHAR_LENGTH(e) > 254 THEN
        RETURN NULL;
    END IF;
    IF NOT REGEXP_LIKE(e, '^[a-z0-9._%+''-]+@[a-z0-9-]+([.][a-z0-9-]+)*[.][a-z]{2,}$', 'c') THEN
        RETURN NULL;
    END IF;
    RETURN CONVERT(e USING ascii);
END$$
DROP PROCEDURE IF EXISTS `NewsletterRicalcola`$$
CREATE PROCEDURE `NewsletterRicalcola`(IN parAziendeId int, IN parEmail varchar(254))
BEGIN
    DECLARE e varchar(254) CHARSET ascii COLLATE ascii_bin;
    DECLARE eLike varchar(600) CHARSET ascii COLLATE ascii_general_ci;
    DECLARE nClienti int DEFAULT 0;
    DECLARE nIscritti int DEFAULT 0;
    DECLARE ultimo int DEFAULT NULL;
    DECLARE nRighe int DEFAULT 0;
    SET e = NewsletterEmail(parEmail);
    IF e IS NOT NULL AND parAziendeId IS NOT NULL THEN
        -- l'indirizzo e ASCII: si confronta con la collation della colonna utenti.Email qualunque essa sia (latin1 o utf8mb4); LIKE 'indirizzo%' usa l'indice e regge gli spazi
        -- finali, NewsletterEmail(...) = e e il confronto esatto. Un'e-mail con uno spazio INIZIALE non si trova (va corretta nella scheda: il preflight le conta).
        SET eLike = CONCAT(REPLACE(REPLACE(REPLACE(e, '!', '!!'), '_', '!_'), '%', '!%'), '%');
        SELECT COUNT(*), COALESCE(SUM(IF(u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5, 1, 0)), 0), MAX(u.Id)
          INTO nClienti, nIscritti, ultimo
          FROM utenti u
         WHERE u.AziendeId = parAziendeId AND u.Email LIKE eLike ESCAPE '!' AND NewsletterEmail(u.Email) = e;
        SELECT COUNT(*) INTO nRighe FROM newsletter_iscritti WHERE AziendeId = parAziendeId AND Email = e;
        IF nClienti > 0 OR nRighe > 0 THEN
            INSERT INTO newsletter_iscritti (AziendeId, Email, Origine) VALUES (parAziendeId, e, 'utenti') ON DUPLICATE KEY UPDATE Id = Id;
            UPDATE newsletter_iscritti
               SET UtentiId = ultimo,
                   DataIscrizione = IF(Iscritto = 0 AND DisiscrittoEsplicito = 0 AND (IscrittoDiretto = 1 OR nIscritti > 0), NOW(), DataIscrizione),
                   DataDisiscrizione = IF(DisiscrittoEsplicito = 0 AND (IscrittoDiretto = 1 OR nIscritti > 0), NULL, IF(Iscritto = 1, NOW(), DataDisiscrizione)),
                   Iscritto = IF(DisiscrittoEsplicito = 0 AND (IscrittoDiretto = 1 OR nIscritti > 0), 1, 0)
             WHERE AziendeId = parAziendeId AND Email = e;
        END IF;
    END IF;
END$$
DROP PROCEDURE IF EXISTS `NewsletterImposta`$$
CREATE PROCEDURE `NewsletterImposta`(IN parAziendeId int, IN parEmail varchar(254), IN parIscritto int, IN parOrigine varchar(30), IN parConsenso int, OUT parRetVal int)
BEGIN
    DECLARE e varchar(254) CHARSET ascii COLLATE ascii_bin;
    DECLARE eLike varchar(600) CHARSET ascii COLLATE ascii_general_ci;
    SET parRetVal = 0;
    SET e = NewsletterEmail(parEmail);
    IF e IS NULL OR parAziendeId IS NULL OR parAziendeId <= 0 OR parIscritto IS NULL OR parIscritto NOT IN (0, 1) THEN
        SET parRetVal = -1;
    ELSE
        SET eLike = CONCAT(REPLACE(REPLACE(REPLACE(e, '!', '!!'), '_', '!_'), '%', '!%'), '%');
        INSERT INTO newsletter_iscritti (AziendeId, Email, Origine) VALUES (parAziendeId, e, LEFT(CONVERT(COALESCE(NULLIF(TRIM(parOrigine), ''), 'gestionale') USING ascii), 30)) ON DUPLICATE KEY UPDATE Id = Id;
        IF parIscritto = 1 THEN
            -- prima la tabella (toglie il blocco della disiscrizione), poi i clienti: altrimenti il trigger BEFORE rimetterebbe NewsLetter = 0
            UPDATE newsletter_iscritti SET DisiscrittoEsplicito = 0, IscrittoDiretto = 1, ConsensoVerificato = IF(parConsenso = 1, 1, ConsensoVerificato), DataConsenso = IF(parConsenso = 1, NOW(), DataConsenso) WHERE AziendeId = parAziendeId AND Email = e;
            UPDATE utenti SET NewsLetter = 1 WHERE AziendeId = parAziendeId AND Email LIKE eLike ESCAPE '!' AND NewsletterEmail(Email) = e AND NOT (NewsLetter <=> 1);
        ELSE
            UPDATE newsletter_iscritti SET DisiscrittoEsplicito = 1, IscrittoDiretto = 0 WHERE AziendeId = parAziendeId AND Email = e;
            UPDATE utenti SET NewsLetter = 0 WHERE AziendeId = parAziendeId AND Email LIKE eLike ESCAPE '!' AND NewsletterEmail(Email) = e AND NOT (NewsLetter <=> 0);
        END IF;
        CALL NewsletterRicalcola(parAziendeId, e);
        SELECT Id INTO parRetVal FROM newsletter_iscritti WHERE AziendeId = parAziendeId AND Email = e;
    END IF;
END$$
DELIMITER ;

-- STEP 4 TRIGGER: cinque trigger NUOVI su utenti (quelli esistenti non cambiano; i nuovi non dipendono dal loro ordine)
DELIMITER $$
DROP TRIGGER IF EXISTS `NewsletterUtenti_bi`$$
CREATE TRIGGER `NewsletterUtenti_bi` BEFORE INSERT ON `utenti` FOR EACH ROW
BEGIN
    IF NEW.NewsLetter = 1 AND EXISTS (SELECT 1 FROM newsletter_iscritti n WHERE n.AziendeId = NEW.AziendeId AND n.Email = NewsletterEmail(NEW.Email) AND n.DisiscrittoEsplicito = 1) THEN
        SET NEW.NewsLetter = 0;
    END IF;
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_bu`$$
CREATE TRIGGER `NewsletterUtenti_bu` BEFORE UPDATE ON `utenti` FOR EACH ROW
BEGIN
    IF NEW.NewsLetter = 1 AND EXISTS (SELECT 1 FROM newsletter_iscritti n WHERE n.AziendeId = NEW.AziendeId AND n.Email = NewsletterEmail(NEW.Email) AND n.DisiscrittoEsplicito = 1) THEN
        SET NEW.NewsLetter = 0;
    END IF;
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_ai`$$
CREATE TRIGGER `NewsletterUtenti_ai` AFTER INSERT ON `utenti` FOR EACH ROW
BEGIN
    CALL NewsletterRicalcola(NEW.AziendeId, NEW.Email);
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_au`$$
CREATE TRIGGER `NewsletterUtenti_au` AFTER UPDATE ON `utenti` FOR EACH ROW
BEGIN
    -- l'e-mail si confronta come indirizzo normalizzato, non con la collation della colonna (con ai_ci a@ e a accentata@ risultano uguali: NEWSLETTER-VIEWS-1A)
    IF NOT (OLD.NewsLetter <=> NEW.NewsLetter) OR NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId <=> NEW.AziendeId) OR NOT (OLD.UtentiTipoId <=> NEW.UtentiTipoId) THEN
        CALL NewsletterRicalcola(NEW.AziendeId, NEW.Email);
        IF NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId <=> NEW.AziendeId) THEN
            CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);
        END IF;
    END IF;
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_ad`$$
CREATE TRIGGER `NewsletterUtenti_ad` AFTER DELETE ON `utenti` FOR EACH ROW
BEGIN
    CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);
END$$
DELIMITER ;

-- STEP 5 VISTA: vnewsletter_iscritti per il gestionale (iscritti + ragione sociale, listino e tipo del cliente collegato; il codice di disiscrizione non compare)
CREATE OR REPLACE VIEW vnewsletter_iscritti AS
SELECT n.Id, n.AziendeId, n.Email, n.Iscritto, n.ConsensoVerificato, n.DisiscrittoEsplicito, n.IscrittoDiretto, n.Origine, n.DataIscrizione, n.DataDisiscrizione, n.DataConsenso, n.DataModifica,
       n.UtentiId, u.RagioneSociale, u.Listino, u.UtentiTipoId, n.Note
  FROM newsletter_iscritti n
  LEFT JOIN utenti u ON u.Id = n.UtentiId;

-- STEP 6 DATI: una riga per ogni indirizzo valido dei clienti (consenso NON verificato); solo righe nuove: le righe gia presenti (anche disiscritte) non cambiano
SET @ks_s = IF(@ks_go = 1, 'INSERT INTO newsletter_iscritti (AziendeId, Email, UtentiId, Iscritto, Origine, Note)
SELECT u.AziendeId, NewsletterEmail(u.Email), MAX(u.Id), MAX(IF(u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5, 1, 0)), ''import_utenti'', ''Importato dai clienti: consenso non verificato''
  FROM utenti u
 WHERE u.AziendeId IS NOT NULL AND NewsletterEmail(u.Email) IS NOT NULL AND u.Email NOT REGEXP ''^[[:space:]]''
 GROUP BY u.AziendeId, NewsletterEmail(u.Email)
ON DUPLICATE KEY UPDATE Id = newsletter_iscritti.Id', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 7 REGISTRO: le righe di sysparametristored di NewsletterImposta, generate da information_schema nell'ordine dei parametri (come AggiornaDb del gestionale);
-- si cancellano e riscrivono SOLO quelle della routine. Il gestionale carica il registro una volta per processo: dopo lo script va riavviato.
SET @ks_s = IF(@ks_go = 1, 'DELETE FROM sysparametristored WHERE NomeStore = ''NewsletterImposta''', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_go = 1, 'INSERT INTO sysparametristored (NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) SELECT SPECIFIC_NAME, PARAMETER_NAME, DATA_TYPE, CAST(REPLACE(COALESCE(NULLIF(REGEXP_REPLACE(DTD_IDENTIFIER, ''[^0-9,]'', ''''), ''''), ''-1''), '','', ''.'') AS DECIMAL(15,3)), PARAMETER_MODE FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = ''NewsletterImposta'' AND ROUTINE_TYPE = ''PROCEDURE'' ORDER BY ORDINAL_POSITION', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 8 CONTROLLO FINALE minimo (il controllo completo e lo script verify)
SELECT (SELECT COUNT(*) FROM newsletter_iscritti) AS Indirizzi, (SELECT COALESCE(SUM(Iscritto), 0) FROM newsletter_iscritti) AS Iscritti,
       (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'NewsletterUtenti\_%') AS Trigger_su_5,
       (SELECT COUNT(*) FROM sysparametristored WHERE NomeStore = 'NewsletterImposta') AS RegistroParametri_su_6;
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_DB_FORWARD_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_TABLE_1A_dati.sql

```sql
-- NEWSLETTER-TABLE-1A (dati). Per i database la cui STRUTTURA e stata portata dal programma di confronto di Enzo (tabella, indice, funzione, routine, trigger e vista presenti):
-- carica gli indirizzi dei clienti e il registro dei parametri. NON crea ne cambia strutture. Si ferma SENZA scrivere se la struttura manca.
-- Rieseguibile: aggiunge solo righe nuove; le scelte gia registrate (iscrizioni, disiscrizioni, consensi) non cambiano.
SET @ks_ck_struttura = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 1
    AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) = 3
    AND (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'utenti' AND TRIGGER_NAME IN ('NewsletterUtenti_bi', 'NewsletterUtenti_bu', 'NewsletterUtenti_ai', 'NewsletterUtenti_au', 'NewsletterUtenti_ad')) = 5
    AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored') = 1
    AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email' AND COLLATION_NAME LIKE '%\_ci') = 1
    AND (SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterImposta' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal', 1, 0);
SET @ks_s = IF(@ks_ck_struttura = 1, 'SELECT ''NEWSLETTER_DB_DATI_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_STRUCTURE_MISSING');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_ck_struttura = 1, 'INSERT INTO newsletter_iscritti (AziendeId, Email, UtentiId, Iscritto, Origine, Note)
SELECT u.AziendeId, NewsletterEmail(u.Email), MAX(u.Id), MAX(IF(u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5, 1, 0)), ''import_utenti'', ''Importato dai clienti: consenso non verificato''
  FROM utenti u
 WHERE u.AziendeId IS NOT NULL AND NewsletterEmail(u.Email) IS NOT NULL AND u.Email NOT REGEXP ''^[[:space:]]''
 GROUP BY u.AziendeId, NewsletterEmail(u.Email)
ON DUPLICATE KEY UPDATE Id = newsletter_iscritti.Id', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_ck_struttura = 1, 'DELETE FROM sysparametristored WHERE NomeStore = ''NewsletterImposta''', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_ck_struttura = 1, 'INSERT INTO sysparametristored (NomeStore, NomeParametro, Tipo, Lunghezza, Direzione) SELECT SPECIFIC_NAME, PARAMETER_NAME, DATA_TYPE, CAST(REPLACE(COALESCE(NULLIF(REGEXP_REPLACE(DTD_IDENTIFIER, ''[^0-9,]'', ''''), ''''), ''-1''), '','', ''.'') AS DECIMAL(15,3)), PARAMETER_MODE FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = ''NewsletterImposta'' AND ROUTINE_TYPE = ''PROCEDURE'' ORDER BY ORDINAL_POSITION', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_ck_struttura = 1, 'SELECT ''NEWSLETTER_DB_DATI_OK'' AS Esito', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_TABLE_1A_verify.sql

```sql
-- NEWSLETTER-TABLE-1A (verify). SOLA LETTURA. Esito atteso: NEWSLETTER_DB_VERIFY_OK; altrimenti si ferma su information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_VERIFY.
SELECT
  (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') AS ColonneTabella_su_15,
  (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') AS IndiciTabella_su_4,
  (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND INDEX_NAME = 'ix_utenti_azienda_email') AS IndiceUtenti_su_2,
  (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) AS Routine_su_3,
  (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'utenti' AND TRIGGER_NAME LIKE 'NewsletterUtenti\_%') AS Trigger_su_5,
  (SELECT COUNT(*) FROM sysparametristored WHERE NomeStore = 'NewsletterImposta') AS RegistroParametri_su_6,
  (SELECT COUNT(*) FROM newsletter_iscritti WHERE NewsletterEmail(Email) IS NULL OR NewsletterEmail(Email) <> Email) AS IndirizziNonNormalizzati_su_0,
  (SELECT COUNT(*) FROM newsletter_iscritti n WHERE n.Iscritto <> IF(n.DisiscrittoEsplicito = 0 AND (n.IscrittoDiretto = 1 OR EXISTS (SELECT 1 FROM utenti u WHERE u.AziendeId = n.AziendeId AND u.Email LIKE CONCAT(REPLACE(REPLACE(REPLACE(n.Email, '!', '!!'), '_', '!_'), '%', '!%'), '%') ESCAPE '!' AND NewsletterEmail(u.Email) = n.Email AND u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5)), 1, 0)) AS StatiDiscordanti_su_0,
  (SELECT COUNT(*) FROM newsletter_iscritti n JOIN utenti u ON u.AziendeId = n.AziendeId AND u.Email LIKE CONCAT(REPLACE(REPLACE(REPLACE(n.Email, '!', '!!'), '_', '!_'), '%', '!%'), '%') ESCAPE '!' AND NewsletterEmail(u.Email) = n.Email WHERE n.DisiscrittoEsplicito = 1 AND u.NewsLetter = 1) AS DisiscrittiConFlagAttivo_su_0,
  (SELECT COUNT(*) FROM utenti u WHERE u.AziendeId IS NOT NULL AND NewsletterEmail(u.Email) IS NOT NULL AND u.Email NOT REGEXP '^[[:space:]]' AND NOT EXISTS (SELECT 1 FROM newsletter_iscritti n WHERE n.AziendeId = u.AziendeId AND n.Email = NewsletterEmail(u.Email))) AS ClientiSenzaRiga_su_0;
SET @ks_ok = IF(
      (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 15
  AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'Email' AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_bin' AND IS_NULLABLE = 'NO') = 1
  AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME IN ('Iscritto', 'IscrittoDiretto', 'DisiscrittoEsplicito', 'ConsensoVerificato') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO') = 4
  AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND INDEX_NAME = 'ux_newsletter_iscritti_azienda_email' AND NON_UNIQUE = 0) = 'AziendeId,Email'
  AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND INDEX_NAME = 'ux_newsletter_iscritti_codice' AND NON_UNIQUE = 0) = 1
  AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND INDEX_NAME = 'ix_utenti_azienda_email') = 'AziendeId,Email'
  AND (SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterImposta' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal'
  AND (SELECT GROUP_CONCAT(NomeParametro ORDER BY id) FROM sysparametristored WHERE NomeStore = 'NewsletterImposta') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal'
  AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) = 3
  AND (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND EVENT_OBJECT_TABLE = 'utenti' AND ((TRIGGER_NAME = 'NewsletterUtenti_bi' AND ACTION_TIMING = 'BEFORE' AND EVENT_MANIPULATION = 'INSERT') OR (TRIGGER_NAME = 'NewsletterUtenti_bu' AND ACTION_TIMING = 'BEFORE' AND EVENT_MANIPULATION = 'UPDATE') OR (TRIGGER_NAME = 'NewsletterUtenti_ai' AND ACTION_TIMING = 'AFTER' AND EVENT_MANIPULATION = 'INSERT') OR (TRIGGER_NAME = 'NewsletterUtenti_au' AND ACTION_TIMING = 'AFTER' AND EVENT_MANIPULATION = 'UPDATE') OR (TRIGGER_NAME = 'NewsletterUtenti_ad' AND ACTION_TIMING = 'AFTER' AND EVENT_MANIPULATION = 'DELETE'))) = 5
  AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti') = 1
  AND NewsletterEmail(' Mario.Rossi@Example.COM ') = 'mario.rossi@example.com' AND NewsletterEmail('mario rossi@example.com') IS NULL AND NewsletterEmail('senza-chiocciola') IS NULL
  AND (SELECT COUNT(*) FROM newsletter_iscritti WHERE NewsletterEmail(Email) IS NULL OR NewsletterEmail(Email) <> Email) = 0
  AND (SELECT COUNT(*) FROM newsletter_iscritti n WHERE n.Iscritto <> IF(n.DisiscrittoEsplicito = 0 AND (n.IscrittoDiretto = 1 OR EXISTS (SELECT 1 FROM utenti u WHERE u.AziendeId = n.AziendeId AND u.Email LIKE CONCAT(REPLACE(REPLACE(REPLACE(n.Email, '!', '!!'), '_', '!_'), '%', '!%'), '%') ESCAPE '!' AND NewsletterEmail(u.Email) = n.Email AND u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5)), 1, 0)) = 0
  AND (SELECT COUNT(*) FROM newsletter_iscritti n JOIN utenti u ON u.AziendeId = n.AziendeId AND u.Email LIKE CONCAT(REPLACE(REPLACE(REPLACE(n.Email, '!', '!!'), '_', '!_'), '%', '!%'), '%') ESCAPE '!' AND NewsletterEmail(u.Email) = n.Email WHERE n.DisiscrittoEsplicito = 1 AND u.NewsLetter = 1) = 0
  AND (SELECT COUNT(*) FROM utenti u WHERE u.AziendeId IS NOT NULL AND NewsletterEmail(u.Email) IS NOT NULL AND u.Email NOT REGEXP '^[[:space:]]' AND NOT EXISTS (SELECT 1 FROM newsletter_iscritti n WHERE n.AziendeId = u.AziendeId AND n.Email = NewsletterEmail(u.Email))) = 0,
  1, 0);
SET @ks_s = IF(@ks_ok = 1, 'SELECT ''NEWSLETTER_DB_VERIFY_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_VERIFY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_TABLE_1A_rollback.sql

```sql
-- NEWSLETTER-TABLE-1A (rollback). Toglie TUTTO cio che il forward ha creato: trigger, routine, funzione, vista, righe del registro, indice su utenti e la tabella
-- newsletter_iscritti CON LE SCELTE REGISTRATE (iscrizioni, disiscrizioni, consensi). I valori di utenti.NewsLetter cambiati da NewsletterImposta restano come sono.
-- Serve la conferma esplicita: prima dello script eseguire  SET @KeepStoreConfirmDropNewsletter = 1;
-- Ordine: se e applicata NEWSLETTER-VIEWS-1A (vista vnewsletter_destinatari o archivio delle vecchie viste), prima il SUO rollback (docs/NEWSLETTER_VIEWS_DB_SCRIPTS.md).
SET @ks_s = IF(@KeepStoreConfirmDropNewsletter = 1, 'SELECT ''NEWSLETTER_DB_ROLLBACK_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_ROLLBACK_NOT_CONFIRMED');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_destinatari', 'newsletter_viste_archivio')) = 0, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_ROLLBACK_VIEWS_FIRST');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- NEWSLETTER-DOUBLE-OPTIN-1A: con le conferme presenti (tabella newsletter_conferme) prima il loro rollback (docs/NEWSLETTER_OPTIN_DB_SCRIPTS.md)
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme') = 0, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_DB_ROLLBACK_OPTIN_FIRST');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP TRIGGER IF EXISTS `NewsletterUtenti_bi`;
DROP TRIGGER IF EXISTS `NewsletterUtenti_bu`;
DROP TRIGGER IF EXISTS `NewsletterUtenti_ai`;
DROP TRIGGER IF EXISTS `NewsletterUtenti_au`;
DROP TRIGGER IF EXISTS `NewsletterUtenti_ad`;
DROP PROCEDURE IF EXISTS `NewsletterImposta`;
DROP PROCEDURE IF EXISTS `NewsletterRicalcola`;
DROP FUNCTION IF EXISTS `NewsletterEmail`;
DROP VIEW IF EXISTS vnewsletter_iscritti;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored') = 1, 'DELETE FROM sysparametristored WHERE NomeStore = ''NewsletterImposta''', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND INDEX_NAME = 'ix_utenti_azienda_email') > 0, 'DROP INDEX ix_utenti_azienda_email ON utenti', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP TABLE IF EXISTS newsletter_iscritti;
SELECT 'NEWSLETTER_DB_ROLLBACK_OK' AS Esito;
```
