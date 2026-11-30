# Script della migrazione `NEWSLETTER-DOUBLE-OPTIN-1A` (quattro)

Conferma dell'indirizzo via e-mail prima del consenso alla newsletter (richiesta del PO del 30/11/2026: «la conferma dell'indirizzo va verificata via e-mail, e poi avviene la conferma»). Chi alla registrazione spunta «Voglio ricevere la newsletter» riceve un'e-mail con un link valido **7 giorni**; il consenso (e la reiscrizione di un indirizzo disiscritto) nasce solo quando preme «Conferma l'iscrizione» nella pagina del link. Fino ad allora il cliente resta come chi lascia la casella vuota (decisione del PO: iscritto, consenso non verificato).

Ordine: **preflight** (sola lettura) → **forward** → **verify**, sul database `taikun`, lo esegue il PO; gli altri database li allinea Enzo con il suo programma. Prerequisito: gli script della tabella newsletter (`docs/NEWSLETTER_DB_SCRIPTS.md`) gia applicati. Dopo il forward l'account del database usato dal **sito** deve poter eseguire (`EXECUTE`) le tre routine nuove: `NewsletterConfermaRichiedi`, `NewsletterConfermaAnnulla`, `NewsletterConfermaEsegui` (le routine lavorano con i diritti di chi le ha create: al sito non serve altro).

**Con quale utente (regola IMPORTANTE del PO del 30/11/2026, in [AGENTS](../AGENTS.md)).** Tutti e quattro gli script si eseguono solo su `taikun`, collegati come **`ks_taikun`**, mai come `ADMINROOT`: in SQLyog il titolo della finestra deve mostrare `ks_taikun@...` e il preflight deve mostrare `UtenteCollegato` che inizia con `ks_taikun`; altrimenti fermarsi e aprire una connessione con `ks_taikun`. Le tre routine sono procedure (nessuna funzione e nessun trigger), quindi il log binario non chiede privilegi in piu; a `ks_taikun` servono `CREATE`, `INDEX`, `DROP`, `CREATE ROUTINE`, `ALTER ROUTINE` sullo schema ed `EXECUTE` su `NewsletterEmail` e `NewsletterImposta`. Un errore di privilegi (per esempio 1142, 1370) ferma lo script: si comunica il codice, senza ripiegare su `ADMINROOT`.

**Come copiare uno script (per esempio in SQLyog).** Ogni script sta fra una riga ```` ```sql ```` e una riga ```` ``` ````: non vanno copiate. Copiare dalla prima riga dopo ```` ```sql ```` (che inizia con `-- NEWSLETTER-DOUBLE-OPTIN-1A`) fino all'ultima prima della ```` ``` ```` di chiusura. Se si copia per sbaglio la riga ```` ``` ````, l'ultima query da `Error Code: 1064 ... near '```'`: conta l'esito dello script (`..._OK`, oppure un errore su `information_schema.KEEPSTORE_STOP_...`).

**Regole (nel database).** Una richiesta: e-mail valida (`NewsletterEmail`), codice = impronta SHA-256 (64 caratteri esadecimali) di un codice casuale che conosce solo il destinatario dell'e-mail (il codice in chiaro non si salva mai); annulla le richieste ancora aperte dello stesso indirizzo nella stessa azienda; al massimo **3 richieste in 24 ore** per azienda e indirizzo (risultato -4, il sito non spedisce). La conferma: codice di quell'azienda e ancora aperto (-1 se sconosciuto o annullato), non gia usato (-2), non scaduto (-3), indirizzo non disiscritto esplicitamente DOPO la richiesta (-5); altrimenti `NewsletterImposta` con iscrizione e consenso e il codice diventa usato. Il sito esegue la conferma dentro una transazione e la conferma solo con risultato positivo. Conservazione: le richieste confermate restano (sono la prova del consenso: data della richiesta e data della conferma); quelle mai confermate si cancellano 30 giorni dopo la scadenza, alla richiesta successiva.

## 20261130_NEWSLETTER_OPTIN_1A_preflight.sql

```sql
-- NEWSLETTER-DOUBLE-OPTIN-1A (preflight). SOLA LETTURA. Esito atteso: NEWSLETTER_OPTIN_PREFLIGHT_OK, altrimenti un errore su information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_PRECONDITION.
SELECT VERSION() AS Versione, DATABASE() AS DatabaseCorrente, CURRENT_USER() AS UtenteCollegato, @@global.log_bin AS LogBinario, @@global.binlog_format AS FormatoLog,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') AS TabellaNewsletter_su_1,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterImposta')) AS RoutineNewsletter_su_2,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme') AS TabellaConfermeGiaPresente;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_base = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 1
                     AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterImposta')) = 2, 1, 0);
SET @ks_s = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_base = 1, 'SELECT ''NEWSLETTER_OPTIN_PREFLIGHT_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261130_NEWSLETTER_OPTIN_1A_forward.sql

```sql
-- NEWSLETTER-DOUBLE-OPTIN-1A (forward). Nessuna istruzione USE: l'operatore sceglie il database di destinazione nello strumento.
-- Un solo testo, identico per ogni database KeepStore: non nomina database, clienti, domini o account; nessun DEFINER (proprietario = chi esegue).
-- SQLyog: attivare 'Halt Execution of Queries on Error' e, dopo qualunque STOP o errore, chiudere la connessione prima di rilanciare.
-- Passi (righe '-- STEP n'): 1 tabella newsletter_conferme; 2 tre routine; 3 controllo finale. Ripetibile dopo qualunque interruzione.
-- Nessuna tabella esistente cambia; le routine nuove non contengono COMMIT ne gestori: la transazione la apre il sito.
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_go = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019
                AND NOT (@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'))
                AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 1
                AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterImposta')) = 2, 1, 0);
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_OPTIN_FORWARD_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 TABELLA: newsletter_conferme (una riga per richiesta; solo l'impronta del codice; le confermate sono la prova del consenso)
SET @ks_s = IF(@ks_go = 1 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme') = 0, 'CREATE TABLE newsletter_conferme (
  Id int NOT NULL AUTO_INCREMENT,
  AziendeId int NOT NULL,
  Email varchar(254) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  CodiceHash char(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  Origine varchar(30) CHARACTER SET ascii COLLATE ascii_general_ci NOT NULL DEFAULT ''registrazione_web'',
  DataRichiesta datetime NOT NULL,
  DataScadenza datetime NOT NULL,
  DataUso datetime NULL,
  DataAnnullo datetime NULL,
  PRIMARY KEY (Id),
  UNIQUE KEY ux_newsletter_conferme_codice (CodiceHash),
  KEY ix_newsletter_conferme_azienda_email (AziendeId, Email, DataRichiesta),
  KEY ix_newsletter_conferme_scadenza (DataScadenza)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 2 ROUTINE: richiesta, annullamento di UNA richiesta (invio fallito), conferma
DELIMITER $$
DROP PROCEDURE IF EXISTS `NewsletterConfermaRichiedi`$$
CREATE PROCEDURE `NewsletterConfermaRichiedi`(IN parAziendeId int, IN parEmail varchar(254), IN parCodiceHash char(64), IN parOrigine varchar(30), OUT parRetVal int)
BEGIN
    DECLARE e varchar(254) CHARSET ascii COLLATE ascii_bin;
    DECLARE h char(64) CHARSET ascii COLLATE ascii_bin;
    DECLARE nRecenti int DEFAULT 0;
    SET parRetVal = -1;
    SET e = NewsletterEmail(parEmail);
    SET h = CONVERT(LOWER(TRIM(COALESCE(parCodiceHash, ''))) USING ascii);
    IF e IS NOT NULL AND parAziendeId IS NOT NULL AND parAziendeId > 0 AND h REGEXP '^[0-9a-f]{64}$' THEN
        -- pulizia: richieste mai confermate, 30 giorni dopo la scadenza (le confermate restano: prova del consenso)
        DELETE FROM newsletter_conferme WHERE DataUso IS NULL AND DataScadenza < NOW() - INTERVAL 30 DAY LIMIT 200;
        SELECT COUNT(*) INTO nRecenti FROM newsletter_conferme WHERE AziendeId = parAziendeId AND Email = e AND DataRichiesta > NOW() - INTERVAL 1 DAY;
        IF nRecenti >= 3 THEN
            SET parRetVal = -4;
        ELSE
            -- una sola richiesta aperta per azienda e indirizzo: le precedenti si annullano (l'aggiornamento sull'indice serializza due richieste insieme)
            UPDATE newsletter_conferme SET DataAnnullo = NOW() WHERE AziendeId = parAziendeId AND Email = e AND DataUso IS NULL AND DataAnnullo IS NULL;
            INSERT INTO newsletter_conferme (AziendeId, Email, CodiceHash, Origine, DataRichiesta, DataScadenza)
            VALUES (parAziendeId, e, h, LEFT(CONVERT(COALESCE(NULLIF(TRIM(parOrigine), ''), 'registrazione_web') USING ascii), 30), NOW(), NOW() + INTERVAL 7 DAY);
            SET parRetVal = LAST_INSERT_ID();
        END IF;
    END IF;
END$$
DROP PROCEDURE IF EXISTS `NewsletterConfermaAnnulla`$$
CREATE PROCEDURE `NewsletterConfermaAnnulla`(IN parAziendeId int, IN parCodiceHash char(64), OUT parRetVal int)
BEGIN
    DECLARE h char(64) CHARSET ascii COLLATE ascii_bin;
    SET h = CONVERT(LOWER(TRIM(COALESCE(parCodiceHash, ''))) USING ascii);
    UPDATE newsletter_conferme SET DataAnnullo = NOW() WHERE AziendeId = parAziendeId AND CodiceHash = h AND DataUso IS NULL AND DataAnnullo IS NULL;
    SET parRetVal = ROW_COUNT();
END$$
DROP PROCEDURE IF EXISTS `NewsletterConfermaEsegui`$$
CREATE PROCEDURE `NewsletterConfermaEsegui`(IN parAziendeId int, IN parCodiceHash char(64), OUT parRetVal int)
BEGIN
    DECLARE h char(64) CHARSET ascii COLLATE ascii_bin;
    DECLARE vId int DEFAULT NULL;
    DECLARE vEmail varchar(254) CHARSET ascii COLLATE ascii_bin DEFAULT NULL;
    DECLARE vOrigine varchar(30) CHARSET ascii COLLATE ascii_general_ci DEFAULT NULL;
    DECLARE vRichiesta datetime DEFAULT NULL;
    DECLARE vScadenza datetime DEFAULT NULL;
    DECLARE vUso datetime DEFAULT NULL;
    DECLARE vAnnullo datetime DEFAULT NULL;
    DECLARE vRet int DEFAULT 0;
    SET parRetVal = -1;
    SET h = CONVERT(LOWER(TRIM(COALESCE(parCodiceHash, ''))) USING ascii);
    IF parAziendeId IS NOT NULL AND parAziendeId > 0 AND h REGEXP '^[0-9a-f]{64}$' THEN
        SELECT Id, Email, Origine, DataRichiesta, DataScadenza, DataUso, DataAnnullo
          INTO vId, vEmail, vOrigine, vRichiesta, vScadenza, vUso, vAnnullo
          FROM newsletter_conferme WHERE CodiceHash = h AND AziendeId = parAziendeId FOR UPDATE;
        IF vId IS NULL THEN
            SET parRetVal = -1;
        ELSEIF vUso IS NOT NULL THEN
            SET parRetVal = -2;
        ELSEIF vAnnullo IS NOT NULL THEN
            SET parRetVal = -1;
        ELSEIF vScadenza <= NOW() THEN
            SET parRetVal = -3;
        ELSEIF EXISTS (SELECT 1 FROM newsletter_iscritti WHERE AziendeId = parAziendeId AND Email = vEmail AND DisiscrittoEsplicito = 1 AND DataModifica > vRichiesta) THEN
            -- disiscritto esplicitamente DOPO la richiesta: vale la disiscrizione
            SET parRetVal = -5;
        ELSE
            -- prima l'iscrizione (idempotente), poi il consumo condizionato del codice: un guasto non lascia un codice usato senza consenso
            CALL NewsletterImposta(parAziendeId, vEmail, 1, vOrigine, 1, vRet);
            IF vRet > 0 THEN
                UPDATE newsletter_conferme SET DataUso = NOW() WHERE Id = vId AND DataUso IS NULL AND DataAnnullo IS NULL;
                IF ROW_COUNT() = 1 THEN
                    SET parRetVal = vRet;
                ELSE
                    SET parRetVal = -2;
                END IF;
            ELSE
                SET parRetVal = -1;
            END IF;
        END IF;
    END IF;
END$$
DELIMITER ;

-- STEP 3 CONTROLLO FINALE
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme') = 1
               AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterConfermaRichiedi', 'NewsletterConfermaAnnulla', 'NewsletterConfermaEsegui')) = 3,
               'SELECT ''NEWSLETTER_OPTIN_FORWARD_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_FORWARD_INCOMPLETE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261130_NEWSLETTER_OPTIN_1A_verify.sql

```sql
-- NEWSLETTER-DOUBLE-OPTIN-1A (verify). SOLA LETTURA. Esito atteso: NEWSLETTER_OPTIN_VERIFY_OK; altrimenti si ferma su information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_VERIFY.
SELECT
  (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme') AS ColonneConferme_su_9,
  (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterConfermaRichiedi', 'NewsletterConfermaAnnulla', 'NewsletterConfermaEsegui')) AS Routine_su_3,
  (SELECT COUNT(*) FROM newsletter_conferme WHERE DataUso IS NULL AND DataAnnullo IS NULL AND DataScadenza > NOW()) AS RichiesteAperte,
  (SELECT COUNT(*) FROM newsletter_conferme WHERE DataUso IS NOT NULL) AS Confermate;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_conferme'
                AND COLUMN_NAME IN ('Id', 'AziendeId', 'Email', 'CodiceHash', 'Origine', 'DataRichiesta', 'DataScadenza', 'DataUso', 'DataAnnullo')) = 9
  AND (SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterConfermaRichiedi' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parEmail,parCodiceHash,parOrigine,parRetVal'
  AND (SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterConfermaAnnulla' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parCodiceHash,parRetVal'
  AND (SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterConfermaEsegui' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parCodiceHash,parRetVal'
  AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterImposta')) = 2
  AND (SELECT COUNT(*) FROM newsletter_conferme WHERE DataUso IS NOT NULL AND DataAnnullo IS NOT NULL) = 0
  AND (SELECT COUNT(*) FROM (SELECT AziendeId, Email FROM newsletter_conferme WHERE DataUso IS NULL AND DataAnnullo IS NULL GROUP BY AziendeId, Email HAVING COUNT(*) > 1) d) = 0
  AND (SELECT COUNT(*) FROM newsletter_conferme WHERE CodiceHash NOT REGEXP '^[0-9a-f]{64}$') = 0,
  'SELECT ''NEWSLETTER_OPTIN_VERIFY_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_VERIFY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261130_NEWSLETTER_OPTIN_1A_rollback.sql

```sql
-- NEWSLETTER-DOUBLE-OPTIN-1A (rollback). Toglie le tre routine e la tabella newsletter_conferme CON LE PROVE DEI CONSENSI CONFERMATI (data della richiesta e della conferma);
-- i consensi gia scritti in newsletter_iscritti restano come sono. Il sito, senza routine, registra l'errore e crea comunque l'account.
-- Serve la conferma esplicita: prima dello script eseguire  SET @KeepStoreConfirmDropNewsletterOptin = 1;
-- Ordine: questo rollback va PRIMA di quello della tabella newsletter (docs/NEWSLETTER_DB_SCRIPTS.md), che altrimenti si ferma.
SET @ks_s = IF(@KeepStoreConfirmDropNewsletterOptin = 1, 'SELECT ''NEWSLETTER_OPTIN_ROLLBACK_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OPTIN_ROLLBACK_NOT_CONFIRMED');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP PROCEDURE IF EXISTS `NewsletterConfermaEsegui`;
DROP PROCEDURE IF EXISTS `NewsletterConfermaAnnulla`;
DROP PROCEDURE IF EXISTS `NewsletterConfermaRichiedi`;
DROP TABLE IF EXISTS newsletter_conferme;
SELECT 'NEWSLETTER_OPTIN_ROLLBACK_OK' AS Esito;
```
