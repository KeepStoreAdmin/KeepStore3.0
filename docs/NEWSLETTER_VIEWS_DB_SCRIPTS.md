# Script della migrazione `NEWSLETTER-VIEWS-1A` (quattro)

Elenchi per le campagne della newsletter separati per azienda e listino, al posto delle vecchie viste di prova per listino (`1_pubblico` ... `10_webaffare` su `taikun`: e-mail dei clienti di un listino con il flag NewsLetter, **senza filtro per azienda**; decisione del PO del 29/11/2026: si possono cancellare). Corregge anche il trigger `NewsletterUtenti_au` di `NEWSLETTER-TABLE-1A` (un cambio di e-mail che la collation della colonna giudica uguale, per esempio `a@` -> `á@`, non ricalcolava il vecchio indirizzo). Richiede la migrazione [NEWSLETTER-TABLE-1A](NEWSLETTER_DB_SCRIPTS.md) gia applicata. Ordine: **preflight** (sola lettura: elenca le viste che verranno archiviate e tolte) -> **forward** -> **verify**; **rollback** per tornare indietro (ricrea le vecchie viste dall'archivio). Lo stesso testo vale per ogni database (anche quelli allineati dal programma di Enzo, dopo lo script `dati` di TABLE-1A): nessun `USE`, nessun nome di database, cliente o account, nessun `DEFINER`. Provati sul LAB da `Tools/Test-NewsletterViewsDb.ps1`.

**Con quale utente (regola del PO del 30/11/2026, in [AGENTS](../AGENTS.md)).** Tutti gli script (anche quelli che creano o cambiano routine e trigger) d'ora in poi si eseguono solo su `taikun`, collegati come `ks_taikun`, non come `ADMINROOT`; gli altri database li allinea Enzo con il suo programma. La prima applicazione (30/11/2026) e avvenuta prima di questa regola: trigger, routine e viste di allora si ricreano con il proprietario giusto con gli script di [NEWSLETTER_OWNER_DB_SCRIPTS](NEWSLETTER_OWNER_DB_SCRIPTS.md) (`NEWSLETTER-DB-OWNER-1A`), da eseguire dopo che Enzo ha sistemato l'utente `ks_taikun`.

**Come copiare uno script (per esempio in SQLyog).** Ogni script sta fra una riga ```` ```sql ```` e una riga ```` ``` ````: non vanno copiate. Copiare dalla prima riga dopo ```` ```sql ```` (che inizia con `-- NEWSLETTER-VIEWS-1A`) fino all'ultima prima della ```` ``` ```` di chiusura. Se si copia per sbaglio la riga ```` ``` ````, l'ultima query da `Error Code: 1064 ... near '```'`: conta l'esito dello script (`..._OK`, oppure un errore su `information_schema.KEEPSTORE_STOP_...`).

**Quali viste si tolgono.** Solo quelle che hanno ESATTAMENTE la forma delle viste di prova: nome che inizia con il numero di un listino e un trattino basso (per esempio `6_rivenditore`) e definizione, letta dal database, identica carattere per carattere a «e-mail dei clienti con tipo diverso da 5, e-mail non vuota, `Listino` = quel numero, `NewsLetter` = 1». Il nome non conta (cambia da database a database): una vista con un altro contenuto, anche se il nome inizia con un numero, non si tocca. Prima di toglierle il forward le salva nella tabella `newsletter_viste_archivio` (nome, definizione, proprietario e opzioni originali).

**Come si usano gli elenchi nuovi.** Vista `vnewsletter_destinatari (AziendeId, Listino, Email, ConsensoVerificato)`: una riga per azienda, listino e indirizzo iscritto; un indirizzo compare nel listino di ogni suo cliente iscritto (flag NewsLetter = 1, tipo diverso da 5) **della stessa azienda**; `Listino` NULL = clienti iscritti senza listino oppure iscritti senza un cliente iscritto (iscrizione diretta). Esempi (sempre con l'azienda):
- un listino: `SELECT Email FROM vnewsletter_destinatari WHERE AziendeId = 2 AND Listino = 10;`
- senza listino: `SELECT Email FROM vnewsletter_destinatari WHERE AziendeId = 1 AND Listino IS NULL;`
- tutti gli iscritti di un'azienda: `SELECT DISTINCT Email FROM vnewsletter_destinatari WHERE AziendeId = 1;`

## 20261129_NEWSLETTER_VIEWS_1A_preflight.sql

```sql
-- NEWSLETTER-VIEWS-1A (preflight). SOLA LETTURA: non scrive nulla. Esito atteso: NEWSLETTER_VIEWS_PREFLIGHT_OK, altrimenti un errore su information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_PRECONDITION.
-- Prima tabella: le viste con nome numerico e che cosa ne fara il forward (ARCHIVIA_E_TOGLIE = forma esatta delle viste di prova; NON_TOCCA = forma diversa; ILLEGGIBILE = definizione non visibile: non si tocca).
SELECT v.TABLE_NAME AS Vista,
       CASE WHEN v.VIEW_DEFINITION IS NULL OR v.VIEW_DEFINITION = '' THEN 'ILLEGGIBILE'
            WHEN CAST(v.VIEW_DEFINITION AS BINARY) = CAST(CONCAT('select `', DATABASE(), '`.`utenti`.`Email` AS `email` from `', DATABASE(), '`.`utenti` where ((`', DATABASE(), '`.`utenti`.`UtentiTipoId` <> 5) and (`', DATABASE(), '`.`utenti`.`Email` <> '''') and (`', DATABASE(), '`.`utenti`.`Listino` = ', SUBSTRING_INDEX(v.TABLE_NAME, '_', 1), ') and (`', DATABASE(), '`.`utenti`.`NewsLetter` = 1))') AS BINARY) THEN 'ARCHIVIA_E_TOGLIE'
            ELSE 'NON_TOCCA' END AS Azione
  FROM information_schema.VIEWS v
 WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME REGEXP '^[1-9][0-9]*_'
 ORDER BY CAST(SUBSTRING_INDEX(v.TABLE_NAME, '_', 1) AS UNSIGNED), v.TABLE_NAME;
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') AS TabellaNewsletter_su_1,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterEmail' AND ROUTINE_TYPE = 'FUNCTION') AS FunzioneNewsletterEmail_su_1,
       (SELECT COLLATION_NAME FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email') AS CollazioneEmail_deve_finire_in_ci,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_destinatari', 'newsletter_viste_archivio')) AS OggettiGiaPresenti;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_base = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 1
    AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterEmail' AND ROUTINE_TYPE = 'FUNCTION') = 1
    AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterRicalcola' AND ROUTINE_TYPE = 'PROCEDURE') = 1
    AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email' AND COLLATION_NAME LIKE '%\_ci') = 1, 1, 0);
SET @ks_s = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_base = 1, 'SELECT ''NEWSLETTER_VIEWS_PREFLIGHT_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_VIEWS_1A_forward.sql

```sql
-- NEWSLETTER-VIEWS-1A (forward). Nessuna istruzione USE: l'operatore sceglie il database di destinazione nello strumento.
-- Un solo testo, identico per ogni database KeepStore: non nomina database, clienti, domini o account; nessun DEFINER (il proprietario di vista e trigger e chi esegue).
-- Lo esegue il Product Owner dopo un preflight OK. SQLyog: attivare 'Halt Execution of Queries on Error'; dopo uno STOP o un errore chiudere la connessione prima di rilanciare.
-- Passi ('-- STEP n'; il test simula un'interruzione prima di ciascuno): 1 tabella newsletter_viste_archivio; 2 archivio delle viste di prova (forma esatta);
--   3 una sola DROP VIEW delle viste archiviate che hanno ancora quella forma; 4 vista vnewsletter_destinatari; 5 trigger NewsletterUtenti_au corretto; 6 controllo finale.
-- Ripetibile dopo qualunque interruzione. Ritorno indietro: lo script rollback (ricrea le viste dall'archivio, toglie la vista nuova).

SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1
    AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti') = 1
    AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterEmail' AND ROUTINE_TYPE = 'FUNCTION') = 1
    AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'NewsletterRicalcola' AND ROUTINE_TYPE = 'PROCEDURE') = 1
    AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email' AND COLLATION_NAME LIKE '%\_ci') = 1, 1, 0);
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_VIEWS_FORWARD_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 TABELLA: archivio delle viste tolte (serve al rollback; i dati sono definizioni di viste, nessun dato dei clienti)
SET @ks_s = IF(@ks_go = 1, 'CREATE TABLE IF NOT EXISTS newsletter_viste_archivio (
  Nome varchar(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  Definizione longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  DefinerOriginale varchar(300) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NULL,
  SicurezzaOriginale varchar(10) CHARACTER SET ascii NULL,
  CheckOptionOriginale varchar(10) CHARACTER SET ascii NULL,
  CharsetClientOriginale varchar(64) CHARACTER SET ascii NULL,
  CollationConnectionOriginale varchar(64) CHARACTER SET ascii NULL,
  DataArchivio datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (Nome)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 2 ARCHIVIO: le viste con la forma ESATTA delle viste di prova (testo ricostruito con il nome di questo database e il numero del listino preso dal nome); solo righe nuove
INSERT IGNORE INTO newsletter_viste_archivio (Nome, Definizione, DefinerOriginale, SicurezzaOriginale, CheckOptionOriginale, CharsetClientOriginale, CollationConnectionOriginale)
SELECT v.TABLE_NAME, v.VIEW_DEFINITION, v.DEFINER, v.SECURITY_TYPE, v.CHECK_OPTION, v.CHARACTER_SET_CLIENT, v.COLLATION_CONNECTION
  FROM information_schema.VIEWS v
 WHERE @ks_go = 1 AND v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME REGEXP '^[1-9][0-9]*_'
   AND CAST(v.VIEW_DEFINITION AS BINARY) = CAST(CONCAT('select `', DATABASE(), '`.`utenti`.`Email` AS `email` from `', DATABASE(), '`.`utenti` where ((`', DATABASE(), '`.`utenti`.`UtentiTipoId` <> 5) and (`', DATABASE(), '`.`utenti`.`Email` <> '''') and (`', DATABASE(), '`.`utenti`.`Listino` = ', SUBSTRING_INDEX(v.TABLE_NAME, '_', 1), ') and (`', DATABASE(), '`.`utenti`.`NewsLetter` = 1))') AS BINARY);

-- STEP 3 CANCELLAZIONE: una sola DROP VIEW delle viste archiviate che hanno ancora la forma esatta (una vista ricreata con un altro contenuto non si tocca)
SET SESSION group_concat_max_len = 1000000;
SET @ks_drop = NULL;
SELECT CONCAT('DROP VIEW IF EXISTS ', GROUP_CONCAT(CONCAT('`', REPLACE(v.TABLE_NAME, '`', '``'), '`') ORDER BY v.TABLE_NAME SEPARATOR ', ')) INTO @ks_drop
  FROM information_schema.VIEWS v
  JOIN newsletter_viste_archivio a ON a.Nome = CONVERT(v.TABLE_NAME USING utf8mb4) COLLATE utf8mb4_bin
 WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME REGEXP '^[1-9][0-9]*_'
   AND CAST(v.VIEW_DEFINITION AS BINARY) = CAST(CONCAT('select `', DATABASE(), '`.`utenti`.`Email` AS `email` from `', DATABASE(), '`.`utenti` where ((`', DATABASE(), '`.`utenti`.`UtentiTipoId` <> 5) and (`', DATABASE(), '`.`utenti`.`Email` <> '''') and (`', DATABASE(), '`.`utenti`.`Listino` = ', SUBSTRING_INDEX(v.TABLE_NAME, '_', 1), ') and (`', DATABASE(), '`.`utenti`.`NewsLetter` = 1))') AS BINARY);
SET @ks_s = IF(@ks_go = 1 AND @ks_drop IS NOT NULL, @ks_drop, 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 4 VISTA: destinatari per azienda e listino. Si parte dai clienti (una sola normalizzazione per cliente, ricerca per chiave unica (AziendeId, Email)):
--   il confronto n.Email = NewsletterEmail(u.Email) non dipende dalla collation della colonna; l'e-mail con spazio iniziale e esclusa come nel ricalcolo.
--   Seconda parte: gli iscritti senza un cliente iscritto della stessa azienda (iscrizione diretta) con Listino NULL. UNION toglie i doppioni.
CREATE OR REPLACE VIEW vnewsletter_destinatari AS
SELECT n.AziendeId, u.Listino, n.Email, n.ConsensoVerificato
  FROM utenti u STRAIGHT_JOIN newsletter_iscritti n ON n.AziendeId = u.AziendeId AND n.Email = NewsletterEmail(u.Email)
 WHERE n.Iscritto = 1 AND u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5 AND u.Email NOT REGEXP '^[[:space:]]'
UNION
SELECT n.AziendeId, NULL, n.Email, n.ConsensoVerificato
  FROM newsletter_iscritti n
  LEFT JOIN (SELECT u.AziendeId, NewsletterEmail(u.Email) AS e
               FROM utenti u
              WHERE u.NewsLetter = 1 AND COALESCE(u.UtentiTipoId, 0) <> 5 AND u.Email NOT REGEXP '^[[:space:]]'
              GROUP BY u.AziendeId, NewsletterEmail(u.Email)) q ON q.AziendeId = n.AziendeId AND q.e = n.Email
 WHERE n.Iscritto = 1 AND q.e IS NULL;

-- STEP 5 TRIGGER: NewsletterUtenti_au con il cambio di e-mail confrontato come indirizzo normalizzato (con la collation ai_ci della colonna a@ e a accentata@ risultano uguali
--   e il vecchio indirizzo non veniva ricalcolato). Stesso testo del forward di NEWSLETTER-TABLE-1A.
DELIMITER $$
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
DELIMITER ;

-- STEP 6 CONTROLLO FINALE minimo (il controllo completo e lo script verify)
SELECT (SELECT COUNT(*) FROM newsletter_viste_archivio) AS VisteArchiviate,
       (SELECT COUNT(DISTINCT AziendeId, Email) FROM vnewsletter_destinatari) AS IndirizziDestinatari,
       (SELECT COUNT(*) FROM newsletter_iscritti WHERE Iscritto = 1) AS IndirizziIscritti;
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_VIEWS_FORWARD_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_VIEWS_1A_verify.sql

```sql
-- NEWSLETTER-VIEWS-1A (verify). SOLA LETTURA. Esito atteso: NEWSLETTER_VIEWS_VERIFY_OK; altrimenti si ferma su information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_VERIFY.
SELECT
  (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_viste_archivio') AS Archivio_su_1,
  (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_destinatari') AS VistaDestinatari_su_1,
  (SELECT COUNT(*) FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME REGEXP '^[1-9][0-9]*_'
      AND CAST(v.VIEW_DEFINITION AS BINARY) = CAST(CONCAT('select `', DATABASE(), '`.`utenti`.`Email` AS `email` from `', DATABASE(), '`.`utenti` where ((`', DATABASE(), '`.`utenti`.`UtentiTipoId` <> 5) and (`', DATABASE(), '`.`utenti`.`Email` <> '''') and (`', DATABASE(), '`.`utenti`.`Listino` = ', SUBSTRING_INDEX(v.TABLE_NAME, '_', 1), ') and (`', DATABASE(), '`.`utenti`.`NewsLetter` = 1))') AS BINARY)) AS VisteDiProvaRimaste_su_0,
  (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'NewsletterUtenti_au' AND ACTION_TIMING = 'AFTER' AND EVENT_MANIPULATION = 'UPDATE'
      AND ACTION_STATEMENT LIKE '%NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId%' AND ACTION_STATEMENT NOT LIKE '%NOT (OLD.Email <=> NEW.Email)%') AS TriggerCorretto_su_1;
SET @ks_ok = IF(
      (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_viste_archivio') = 1
  AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_destinatari') = 1
  AND (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_destinatari') = 'AziendeId,Listino,Email,ConsensoVerificato'
  AND (SELECT COUNT(*) FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND v.TABLE_NAME REGEXP '^[1-9][0-9]*_'
      AND CAST(v.VIEW_DEFINITION AS BINARY) = CAST(CONCAT('select `', DATABASE(), '`.`utenti`.`Email` AS `email` from `', DATABASE(), '`.`utenti` where ((`', DATABASE(), '`.`utenti`.`UtentiTipoId` <> 5) and (`', DATABASE(), '`.`utenti`.`Email` <> '''') and (`', DATABASE(), '`.`utenti`.`Listino` = ', SUBSTRING_INDEX(v.TABLE_NAME, '_', 1), ') and (`', DATABASE(), '`.`utenti`.`NewsLetter` = 1))') AS BINARY)) = 0
  AND (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME = 'NewsletterUtenti_au' AND ACTION_TIMING = 'AFTER' AND EVENT_MANIPULATION = 'UPDATE'
      AND ACTION_STATEMENT LIKE '%NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId%' AND ACTION_STATEMENT NOT LIKE '%NOT (OLD.Email <=> NEW.Email)%') = 1
  AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'utenti' AND COLUMN_NAME = 'Email' AND COLLATION_NAME LIKE '%\_ci') = 1, 1, 0);
-- contenuto (solo se la struttura e giusta): ogni indirizzo iscritto compare, nessun indirizzo non iscritto compare
SET @ks_s = IF(@ks_ok = 1, 'SELECT IF((SELECT COUNT(DISTINCT AziendeId, Email) FROM vnewsletter_destinatari) = (SELECT COUNT(*) FROM newsletter_iscritti WHERE Iscritto = 1)
   AND (SELECT COUNT(*) FROM vnewsletter_destinatari d LEFT JOIN newsletter_iscritti n ON n.AziendeId = d.AziendeId AND n.Email = d.Email WHERE n.Iscritto IS NULL OR n.Iscritto <> 1) = 0, 1, 0) INTO @ks_ok', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_ok = 1, 'SELECT ''NEWSLETTER_VIEWS_VERIFY_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_VERIFY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261129_NEWSLETTER_VIEWS_1A_rollback.sql

```sql
-- NEWSLETTER-VIEWS-1A (rollback). Ricrea le viste dall'archivio (stessa definizione; proprietario = chi esegue, nessun DEFINER), poi toglie la vista vnewsletter_destinatari
-- e l'archivio. L'archivio si toglie SOLO se tutte le viste archiviate esistono di nuovo; altrimenti lo script si ferma e l'archivio resta. Nessun dato dei clienti cambia.
-- Il trigger NewsletterUtenti_au corretto resta (rimetterlo difettoso non serve; lo toglie il rollback di NEWSLETTER-TABLE-1A, da eseguire DOPO questo).
-- Usa una routine temporanea (NewsletterVisteRipristina), creata e tolta dallo script stesso.
DROP PROCEDURE IF EXISTS `NewsletterVisteRipristina`;
DELIMITER $$
CREATE PROCEDURE `NewsletterVisteRipristina`()
BEGIN
    DECLARE fine int DEFAULT 0;
    DECLARE vNome varchar(64) CHARSET utf8mb4 COLLATE utf8mb4_bin;
    DECLARE vDef longtext;
    DECLARE c CURSOR FOR SELECT Nome, Definizione FROM newsletter_viste_archivio ORDER BY Nome;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET fine = 1;
    IF (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_viste_archivio') = 1 THEN
        OPEN c;
        leggi: LOOP
            FETCH c INTO vNome, vDef;
            IF fine = 1 THEN LEAVE leggi; END IF;
            -- solo definizioni di QUESTO database e viste non gia presenti
            IF LOCATE(CONCAT('`', DATABASE(), '`.`utenti`'), vDef) > 0
               AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND CONVERT(TABLE_NAME USING utf8mb4) COLLATE utf8mb4_bin = vNome) = 0 THEN
                SET @ks_v = CONCAT('CREATE VIEW `', REPLACE(vNome, '`', '``'), '` AS ', vDef);
                PREPARE ks_vst FROM @ks_v;
                EXECUTE ks_vst;
                DEALLOCATE PREPARE ks_vst;
            END IF;
        END LOOP;
        CLOSE c;
    END IF;
END$$
DELIMITER ;
CALL NewsletterVisteRipristina();
DROP PROCEDURE IF EXISTS `NewsletterVisteRipristina`;
-- viste archiviate che ancora non esistono (archivio assente = 0: rollback gia fatto o forward mai eseguito)
SET @ks_mancanti = 0;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_viste_archivio') = 1,
    'SELECT COUNT(*) INTO @ks_mancanti FROM newsletter_viste_archivio a WHERE NOT EXISTS (SELECT 1 FROM information_schema.VIEWS v WHERE v.TABLE_SCHEMA = DATABASE() AND CONVERT(v.TABLE_NAME USING utf8mb4) COLLATE utf8mb4_bin = a.Nome)', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT @ks_mancanti AS VisteNonRicreate_su_0;
SET @ks_s = IF(@ks_mancanti = 0, 'SELECT ''NEWSLETTER_VIEWS_ROLLBACK_VIEWS_RESTORED'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_VIEWS_ROLLBACK_RESTORE_FAILED');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_mancanti = 0, 'DROP VIEW IF EXISTS vnewsletter_destinatari', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_mancanti = 0, 'DROP TABLE IF EXISTS newsletter_viste_archivio', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_mancanti = 0, 'SELECT ''NEWSLETTER_VIEWS_ROLLBACK_OK'' AS Esito', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```
