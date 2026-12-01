# Script `NEWSLETTER-ORIGIN-1A` (quattro): da dove arriva il consenso alla newsletter

Oggi la tabella `newsletter_iscritti` dice da dove è **nata la riga** (`Origine`: quasi sempre `utenti`, perché la crea il database appena esiste un cliente con quell'indirizzo), ma non da dove è arrivato il **consenso**: chi conferma il link e-mail della registrazione o riceve il consenso dal gestionale resta con `Origine = utenti`. Questi script aggiungono il campo **`OrigineConsenso`**: la provenienza dell'ultimo consenso registrato, scritta dal database insieme a `DataConsenso` (per esempio `registrazione_web` quando il cliente conferma il link, `gestionale` dal tab «Iscritti newsletter»). `Origine` non cambia significato e non viene toccata.

**Campo nuovo (per Enzo).** `OrigineConsenso`: `varchar(30)`, set di caratteri `ascii`, collation `ascii_general_ci`, ammette NULL, nessun valore predefinito (NULL), in coda alla tabella `newsletter_iscritti` (dopo `Note`). Significato: provenienza dell'ultimo consenso (stessi valori di `Origine`: `registrazione_web`, `gestionale`, `modulo_web`); NULL = nessun consenso registrato dopo questi script, oppure provenienza non nota. Lo scrive soltanto la routine `NewsletterImposta`; nessuno lo scrive a mano. La vista `vnewsletter_iscritti` lo mostra in coda.

**Nessun dato vecchio cambia.** I consensi registrati prima restano con `OrigineConsenso` vuoto (provenienza non nota): non si ricostruisce lo storico, perché non si può attribuire con certezza (la prova dei consensi web resta nella tabella `newsletter_conferme`, con data della richiesta e della conferma).

**Prima di questi script (ordine su `taikun`).** Devono essere già applicati: gli script della tabella ([NEWSLETTER_DB_SCRIPTS](NEWSLETTER_DB_SCRIPTS.md)), delle viste ([NEWSLETTER_VIEWS_DB_SCRIPTS](NEWSLETTER_VIEWS_DB_SCRIPTS.md)) e **quelli del proprietario** ([NEWSLETTER_OWNER_DB_SCRIPTS](NEWSLETTER_OWNER_DB_SCRIPTS.md)); quelli della conferma via e-mail ([NEWSLETTER_OPTIN_DB_SCRIPTS](NEWSLETTER_OPTIN_DB_SCRIPTS.md)) possono venire prima o dopo. Il preflight controlla che i 10 oggetti della newsletter appartengano all'utente collegato: se OWNER non è stato eseguito, si ferma senza cambiare nulla. **Dopo questi script, OWNER non si riesegue** (troverebbe `NewsletterImposta` con un testo diverso e si fermerebbe, giustamente).

**Con quale utente e quando (regola IMPORTANTE del PO del 30/11/2026, in [AGENTS](../AGENTS.md)).** Solo su `taikun`, in SQLyog **collegati come `ks_taikun`** (titolo della finestra `ks_taikun@...`, nel preflight `UtenteCollegato` che inizia con `ks_taikun`); altrimenti fermarsi. Attivare «Halt Execution of Queries on Error». Meglio quando nessuno lavora nel gestionale: la routine si cancella e si ricrea, e in quei pochi millisecondi una chiamata che arrivasse proprio allora fallirebbe con un errore visibile. `NewsletterImposta` è una procedura: il log binario non chiede privilegi in più. A `ks_taikun` servono `ALTER` sulla tabella, `CREATE ROUTINE`, `ALTER ROUTINE`, `CREATE VIEW`, `DROP`, `SHOW VIEW` sullo schema. Un errore di privilegi ferma lo script: si comunica il codice, senza ripiegare su `ADMINROOT`. Gli altri database li allinea Enzo con il suo programma (il campo nuovo va nella stessa posizione).

**Ordine.** **preflight** (sola lettura) → **forward** → **verify** (sola lettura). Esiti: `NEWSLETTER_ORIGIN_PREFLIGHT_OK`, `NEWSLETTER_ORIGIN_FORWARD_OK`, `NEWSLETTER_ORIGIN_VERIFY_OK`. Il preflight mostra l'utente collegato, quale testo di `NewsletterImposta` c'è oggi (`TestoNewsletterImposta`) e quante righe hanno un consenso.

**Dopo il forward.** Ricreare la routine cancella i permessi `EXECUTE` dati su di essa ad altri account: se il sito o il gestionale usano un account diverso da `ks_taikun`, ridargli `EXECUTE` su `NewsletterImposta`.

**Se il forward si ferma.** Un errore su `information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION` vuol dire che lo stato non è quello previsto (OWNER non applicato, un testo diverso della routine, una colonna o una vista diverse): nulla è cambiato, mandare la schermata del preflight. Un errore a metà (dopo la cancellazione della routine): chiudere la connessione, riaprirla come `ks_taikun` e rieseguire il forward preceduto da `SET @KeepStoreRepairNewsletterOrigin = 1;`. Il forward si può sempre rieseguire.

**Rollback.** Rimette la routine come prima, con una sola differenza: un consenso nuovo **azzera** `OrigineConsenso` (provenienza non nota), così accanto a una data nuova non resta mai una provenienza vecchia. Colonna, provenienze già registrate e vista restano: nessun dato perso. Si torna al nuovo comportamento rieseguendo il forward.

**Come copiare uno script (per esempio in SQLyog).** Ogni script sta fra una riga ```` ```sql ```` e una riga ```` ``` ````: non vanno copiate. Copiare dalla prima riga dopo ```` ```sql ```` (che inizia con `-- NEWSLETTER-ORIGIN-1A`) fino all'ultima prima della ```` ``` ```` di chiusura.

**Come è provato.** `Tools/Test-NewsletterOriginDb.ps1` sul database LAB, sopra gli script veri della tabella, delle viste e della conferma via e-mail: prima la prova vede il difetto (consenso confermato dal link e provenienza vuota), poi forward, percorsi veri (link e-mail, gestionale, consenso ripetuto, rifiuti della conferma, altra azienda), forward rieseguito, ripresa dopo ogni passo, arresti senza scrivere, verify, rollback e di nuovo forward, mutazioni. Limiti: il LAB ha un solo account e il log binario spento, quindi non prova un proprietario diverso ne i permessi reali di `ks_taikun` (li controllano il preflight e il verify su `taikun`).

## 20261201_NEWSLETTER_ORIGIN_1A_preflight.sql

```sql
-- NEWSLETTER-ORIGIN-1A (preflight). SOLA LETTURA. Esito atteso: NEWSLETTER_ORIGIN_PREFLIGHT_OK, altrimenti un errore su information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION.
-- Nessuna istruzione USE: l'operatore sceglie il database nello strumento. Un solo testo per ogni database KeepStore: nessun nome di database, cliente, dominio o account.
-- Controlla: versione, NEWSLETTER-DB-OWNER-1A gia applicato (10 oggetti dell'utente collegato), NewsletterImposta con la firma e un testo atteso, colonna e vista attese.
SET @ks_mode = NULL, @ks_csc = NULL, @ks_coll = NULL;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80029, 1, 0);
SET @ks_ck_tabelle = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'newsletter_iscritti') AND TABLE_TYPE = 'BASE TABLE') = 2, 1, 0);
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
-- NewsletterImposta: presente con la firma attesa e un corpo LEGGIBILE fra quelli ammessi da questo script (forward: testo NEWSLETTER-TABLE-1A, nuovo o del rollback; rollback: nuovo o del rollback)
SELECT COUNT(*), COALESCE(SUM(IF(MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))) = 'bb70d508c0f0d18759f210a1cc2289cd'
                AND COALESCE(r.ROUTINE_DEFINITION, '') <> '' AND MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))) IN ('d305fc676ef2a5aa00b448c252d0d207', 'cf1ccb3f7f7f50376cdb37b39b7c7775', '05eff1d0f317be7092a2ddd1eebd803e'), 1, 0)), 0),
       MAX(IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))))
  INTO @ks_i_presente, @ks_i_ammessa, @ks_i_impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterImposta' AND r.ROUTINE_TYPE = 'PROCEDURE';
-- proprietari: i 10 oggetti della newsletter (3 routine, 5 trigger, 2 viste) dell'utente collegato, cioe NEWSLETTER-DB-OWNER-1A gia applicato
SET @ks_propri = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta') AND DEFINER = CURRENT_USER())
               + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('NewsletterUtenti_bi', 'NewsletterUtenti_bu', 'NewsletterUtenti_ai', 'NewsletterUtenti_au', 'NewsletterUtenti_ad') AND DEFINER = CURRENT_USER())
               + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND DEFINER = CURRENT_USER());
-- colonna OrigineConsenso: assente, oppure esattamente varchar(30) ascii ascii_general_ci che ammette NULL, senza valore predefinito
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso');
SET @ks_col_ok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'
                    AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 30 AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_general_ci' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '');
-- vista vnewsletter_iscritti: le colonne di NEWSLETTER-TABLE-1A / OWNER-1A, con o senza OrigineConsenso in coda
SET @ks_vista = (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti');
SET @ks_vista_ok = IF(@ks_vista IN ('Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note', 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note,OrigineConsenso'), 1, 0);
-- impostazioni (sql_mode e set di caratteri) di NewsletterRicalcola: la routine ricreata le conserva
SELECT CONVERT(r.SQL_MODE USING utf8mb4), CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4) INTO @ks_mode, @ks_csc, @ks_coll
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterRicalcola' AND r.ROUTINE_TYPE = 'PROCEDURE';
SET @ks_repair = IF(COALESCE(@KeepStoreRepairNewsletterOrigin, 0) = 1, 1, 0);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_tabelle = 1 AND @ks_mode IS NOT NULL AND @ks_vista_ok = 1 AND (@ks_col = 0 OR @ks_col_ok = 1)
                AND ((@ks_i_presente = 1 AND @ks_i_ammessa = 1 AND @ks_propri = 10) OR (@ks_repair = 1 AND @ks_i_presente = 0 AND @ks_propri = 9)), 1, 0);
SELECT VERSION() AS Versione, DATABASE() AS DatabaseCorrente, CURRENT_USER() AS UtenteCollegato, @ks_propri AS OggettiNewsletterDellUtente_su_10,
       @ks_i_impronta AS ImprontaNewsletterImposta, IF(@ks_i_impronta = 'd305fc676ef2a5aa00b448c252d0d207', 'NEWSLETTER-TABLE-1A', IF(@ks_i_impronta = 'cf1ccb3f7f7f50376cdb37b39b7c7775', 'NEWSLETTER-ORIGIN-1A', IF(@ks_i_impronta = '05eff1d0f317be7092a2ddd1eebd803e', 'NEWSLETTER-ORIGIN-1A rollback', 'diversa'))) AS TestoNewsletterImposta,
       @ks_col AS ColonnaOrigineConsenso, @ks_vista_ok AS VistaAttesa, @ks_mode AS SqlModeRoutine,
       (SELECT COUNT(*) FROM newsletter_iscritti WHERE ConsensoVerificato = 1) AS RigheConConsenso;
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_ORIGIN_PREFLIGHT_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261201_NEWSLETTER_ORIGIN_1A_forward.sql

```sql
-- NEWSLETTER-ORIGIN-1A (forward). Esito atteso: NEWSLETTER_ORIGIN_FORWARD_OK. Un arresto su information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION non cambia nulla.
-- Nessuna istruzione USE: l'operatore sceglie il database nello strumento. Un solo testo per ogni database KeepStore: nessun nome di database, cliente, dominio o account.
-- Collegati come l'utente proprietario degli oggetti della newsletter, DOPO NEWSLETTER-DB-OWNER-1A. SQLyog: attivare 'Halt Execution of Queries on Error'.
-- Ripresa dopo un'interruzione: rieseguire il forward; se manca la routine NewsletterImposta, eseguire prima SET @KeepStoreRepairNewsletterOrigin = 1; (nella stessa connessione).
-- Passi: 1 impostazioni di NewsletterRicalcola nella sessione; 2 colonna OrigineConsenso (se manca, senza ricostruire la tabella);
--   3 routine NewsletterImposta (DROP e CREATE uno dopo l'altro: per pochi millisecondi una chiamata che arriva proprio allora fallisce, con un errore visibile);
--   4 vista vnewsletter_iscritti con il campo nuovo in coda; 5 controllo finale. Nessun dato esistente cambia: OrigineConsenso resta vuota (provenienza non nota) fino al prossimo consenso.
SET SESSION lock_wait_timeout = 10;
SET @ks_mode = NULL, @ks_csc = NULL, @ks_coll = NULL;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80029, 1, 0);
SET @ks_ck_tabelle = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'newsletter_iscritti') AND TABLE_TYPE = 'BASE TABLE') = 2, 1, 0);
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
-- NewsletterImposta: presente con la firma attesa e un corpo LEGGIBILE fra quelli ammessi da questo script (forward: testo NEWSLETTER-TABLE-1A, nuovo o del rollback; rollback: nuovo o del rollback)
SELECT COUNT(*), COALESCE(SUM(IF(MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))) = 'bb70d508c0f0d18759f210a1cc2289cd'
                AND COALESCE(r.ROUTINE_DEFINITION, '') <> '' AND MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))) IN ('d305fc676ef2a5aa00b448c252d0d207', 'cf1ccb3f7f7f50376cdb37b39b7c7775', '05eff1d0f317be7092a2ddd1eebd803e'), 1, 0)), 0),
       MAX(IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))))
  INTO @ks_i_presente, @ks_i_ammessa, @ks_i_impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterImposta' AND r.ROUTINE_TYPE = 'PROCEDURE';
-- proprietari: i 10 oggetti della newsletter (3 routine, 5 trigger, 2 viste) dell'utente collegato, cioe NEWSLETTER-DB-OWNER-1A gia applicato
SET @ks_propri = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta') AND DEFINER = CURRENT_USER())
               + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('NewsletterUtenti_bi', 'NewsletterUtenti_bu', 'NewsletterUtenti_ai', 'NewsletterUtenti_au', 'NewsletterUtenti_ad') AND DEFINER = CURRENT_USER())
               + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND DEFINER = CURRENT_USER());
-- colonna OrigineConsenso: assente, oppure esattamente varchar(30) ascii ascii_general_ci che ammette NULL, senza valore predefinito
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso');
SET @ks_col_ok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'
                    AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 30 AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_general_ci' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '');
-- vista vnewsletter_iscritti: le colonne di NEWSLETTER-TABLE-1A / OWNER-1A, con o senza OrigineConsenso in coda
SET @ks_vista = (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti');
SET @ks_vista_ok = IF(@ks_vista IN ('Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note', 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note,OrigineConsenso'), 1, 0);
-- impostazioni (sql_mode e set di caratteri) di NewsletterRicalcola: la routine ricreata le conserva
SELECT CONVERT(r.SQL_MODE USING utf8mb4), CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4) INTO @ks_mode, @ks_csc, @ks_coll
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterRicalcola' AND r.ROUTINE_TYPE = 'PROCEDURE';
SET @ks_repair = IF(COALESCE(@KeepStoreRepairNewsletterOrigin, 0) = 1, 1, 0);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_tabelle = 1 AND @ks_mode IS NOT NULL AND @ks_vista_ok = 1 AND (@ks_col = 0 OR @ks_col_ok = 1)
                AND ((@ks_i_presente = 1 AND @ks_i_ammessa = 1 AND @ks_propri = 10) OR (@ks_repair = 1 AND @ks_i_presente = 0 AND @ks_propri = 9)), 1, 0);
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_ORIGIN_FORWARD_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 IMPOSTAZIONI: quelle di NewsletterRicalcola (uguali per tutti gli oggetti della newsletter dopo NEWSLETTER-DB-OWNER-1A)
SET SESSION sql_mode = @ks_mode;
SET SESSION character_set_client = @ks_csc;
SET SESSION collation_connection = @ks_coll;

-- STEP 2 COLONNA: OrigineConsenso in coda, vuota per le righe esistenti (ALGORITHM=INSTANT: se MySQL dovesse ricostruire la tabella si ferma con un errore invece)
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso') = 0,
               'ALTER TABLE newsletter_iscritti ADD COLUMN OrigineConsenso varchar(30) CHARACTER SET ascii COLLATE ascii_general_ci NULL DEFAULT NULL, ALGORITHM=INSTANT', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 3 ROUTINE: NewsletterImposta, stessa firma; un consenso registra anche la sua provenienza
DELIMITER $$
DROP PROCEDURE IF EXISTS `NewsletterImposta`$$
CREATE PROCEDURE `NewsletterImposta`(IN parAziendeId int, IN parEmail varchar(254), IN parIscritto int, IN parOrigine varchar(30), IN parConsenso int, OUT parRetVal int)
BEGIN
    DECLARE e varchar(254) CHARSET ascii COLLATE ascii_bin;
    DECLARE eLike varchar(600) CHARSET ascii COLLATE ascii_general_ci;
    DECLARE vOrigine varchar(30) CHARSET ascii COLLATE ascii_general_ci;
    SET parRetVal = 0;
    SET e = NewsletterEmail(parEmail);
    IF e IS NULL OR parAziendeId IS NULL OR parAziendeId <= 0 OR parIscritto IS NULL OR parIscritto NOT IN (0, 1) THEN
        SET parRetVal = -1;
    ELSE
        SET eLike = CONCAT(REPLACE(REPLACE(REPLACE(e, '!', '!!'), '_', '!_'), '%', '!%'), '%');
        -- NEWSLETTER-ORIGIN-1A: l'origine si normalizza una sola volta, per la riga nuova (Origine) e per la provenienza del consenso (OrigineConsenso)
        SET vOrigine = LEFT(CONVERT(COALESCE(NULLIF(TRIM(parOrigine), ''), 'gestionale') USING ascii), 30);
        INSERT INTO newsletter_iscritti (AziendeId, Email, Origine) VALUES (parAziendeId, e, vOrigine) ON DUPLICATE KEY UPDATE Id = Id;
        IF parIscritto = 1 THEN
            -- prima la tabella (toglie il blocco della disiscrizione), poi i clienti: altrimenti il trigger BEFORE rimetterebbe NewsLetter = 0
            -- la provenienza del consenso cambia solo insieme a DataConsenso (consenso = 1); Origine resta quella della nascita della riga
            UPDATE newsletter_iscritti SET DisiscrittoEsplicito = 0, IscrittoDiretto = 1, ConsensoVerificato = IF(parConsenso = 1, 1, ConsensoVerificato), DataConsenso = IF(parConsenso = 1, NOW(), DataConsenso), OrigineConsenso = IF(parConsenso = 1, vOrigine, OrigineConsenso) WHERE AziendeId = parAziendeId AND Email = e;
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

-- STEP 4 VISTA: vnewsletter_iscritti, le colonne di prima e OrigineConsenso in coda
CREATE OR REPLACE VIEW vnewsletter_iscritti AS
SELECT n.Id, n.AziendeId, n.Email, n.Iscritto, n.ConsensoVerificato, n.DisiscrittoEsplicito, n.IscrittoDiretto, n.Origine, n.DataIscrizione, n.DataDisiscrizione, n.DataConsenso, n.DataModifica,
       n.UtentiId, u.RagioneSociale, u.Listino, u.UtentiTipoId, n.Note, n.OrigineConsenso
  FROM newsletter_iscritti n
  LEFT JOIN utenti u ON u.Id = n.UtentiId;

-- STEP 5 CONTROLLO FINALE
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COALESCE(MAX(MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))), ''), COALESCE(MAX(IF(r.DEFINER = CURRENT_USER(), 1, 0)), 0),
       COALESCE(MAX(IF(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) = (SELECT CONCAT_WS('|', x.SQL_MODE, x.CHARACTER_SET_CLIENT, x.COLLATION_CONNECTION) FROM information_schema.ROUTINES x
                 WHERE x.ROUTINE_SCHEMA = DATABASE() AND x.ROUTINE_NAME = 'NewsletterRicalcola' AND x.ROUTINE_TYPE = 'PROCEDURE'), 1, 0)), 0)
  INTO @ks_f_impronta, @ks_f_proprio, @ks_f_modi
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterImposta' AND r.ROUTINE_TYPE = 'PROCEDURE';
SET @ks_f_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'
                   AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 30 AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_general_ci' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '');
SET @ks_f_vista = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti') = 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note,OrigineConsenso'
                     AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti' AND DEFINER = CURRENT_USER()) = 1, 1, 0);
SET @ks_f_firma = IF((SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterImposta' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal', 1, 0);
SET @ks_f_dati = (SELECT COUNT(*) FROM newsletter_iscritti WHERE OrigineConsenso IS NOT NULL AND ConsensoVerificato <> 1);
SET @ks_s = IF(@ks_f_impronta = 'cf1ccb3f7f7f50376cdb37b39b7c7775' AND @ks_f_proprio = 1 AND @ks_f_modi = 1 AND @ks_f_col = 1 AND @ks_f_vista = 1 AND @ks_f_firma = 1 AND @ks_f_dati = 0,
               'SELECT ''NEWSLETTER_ORIGIN_FORWARD_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_FINAL');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261201_NEWSLETTER_ORIGIN_1A_verify.sql

```sql
-- NEWSLETTER-ORIGIN-1A (verify). SOLA LETTURA. Esito atteso: NEWSLETTER_ORIGIN_VERIFY_OK; altrimenti si ferma su information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_VERIFY.
-- Nessuna istruzione USE: l'operatore sceglie il database nello strumento. Un solo testo per ogni database KeepStore: nessun nome di database, cliente, dominio o account.
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COALESCE(MAX(MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))), ''), COALESCE(MAX(IF(r.DEFINER = CURRENT_USER(), 1, 0)), 0),
       COALESCE(MAX(IF(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) = (SELECT CONCAT_WS('|', x.SQL_MODE, x.CHARACTER_SET_CLIENT, x.COLLATION_CONNECTION) FROM information_schema.ROUTINES x
                 WHERE x.ROUTINE_SCHEMA = DATABASE() AND x.ROUTINE_NAME = 'NewsletterRicalcola' AND x.ROUTINE_TYPE = 'PROCEDURE'), 1, 0)), 0)
  INTO @ks_f_impronta, @ks_f_proprio, @ks_f_modi
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterImposta' AND r.ROUTINE_TYPE = 'PROCEDURE';
SET @ks_f_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'
                   AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 30 AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_general_ci' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '');
SET @ks_f_vista = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti') = 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note,OrigineConsenso'
                     AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti' AND DEFINER = CURRENT_USER()) = 1, 1, 0);
SET @ks_f_firma = IF((SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterImposta' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal', 1, 0);
SET @ks_f_dati = (SELECT COUNT(*) FROM newsletter_iscritti WHERE OrigineConsenso IS NOT NULL AND ConsensoVerificato <> 1);
SET @ks_f_registro = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sysparametristored') = 0, 1,
                        IF((SELECT GROUP_CONCAT(NomeParametro ORDER BY id) FROM sysparametristored WHERE NomeStore = 'NewsletterImposta') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal', 1, 0));
SELECT CURRENT_USER() AS UtenteCollegato, @ks_f_impronta AS ImprontaNewsletterImposta, @ks_f_proprio AS RoutineDellUtente, @ks_f_col AS ColonnaAttesa, @ks_f_vista AS VistaAttesa,
       @ks_f_firma AS FirmaInvariata, @ks_f_registro AS RegistroParametriInvariato, @ks_f_dati AS ProvenienzaSenzaConsenso_atteso_0,
       (SELECT COUNT(*) FROM newsletter_iscritti WHERE OrigineConsenso IS NOT NULL) AS ConsensiConProvenienza,
       (SELECT COUNT(*) FROM newsletter_iscritti WHERE ConsensoVerificato = 1 AND OrigineConsenso IS NULL) AS ConsensiProvenienzaNonNota;
SET @ks_s = IF(@ks_f_impronta = 'cf1ccb3f7f7f50376cdb37b39b7c7775' AND @ks_f_proprio = 1 AND @ks_f_modi = 1 AND @ks_f_col = 1 AND @ks_f_vista = 1 AND @ks_f_firma = 1 AND @ks_f_registro = 1 AND @ks_f_dati = 0,
               'SELECT ''NEWSLETTER_ORIGIN_VERIFY_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_VERIFY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261201_NEWSLETTER_ORIGIN_1A_rollback.sql

```sql
-- NEWSLETTER-ORIGIN-1A (rollback). Esito atteso: NEWSLETTER_ORIGIN_ROLLBACK_OK. Un arresto su information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_ROLLBACK non cambia nulla.
-- Nessuna istruzione USE: l'operatore sceglie il database nello strumento. Un solo testo per ogni database KeepStore: nessun nome di database, cliente, dominio o account.
-- Rimette NewsletterImposta come in NEWSLETTER-TABLE-1A (l'origine non registra la provenienza del consenso), con una sola differenza: un consenso nuovo AZZERA OrigineConsenso
-- (provenienza non nota), cosi accanto a una data nuova non resta mai una provenienza vecchia. Colonna, provenienze gia registrate e vista restano (nessun dato perso).
-- Si torna al nuovo comportamento rieseguendo il forward. Stessi requisiti del forward (utente proprietario, 'Halt Execution of Queries on Error', flag di ripresa).
SET SESSION lock_wait_timeout = 10;
SET @ks_mode = NULL, @ks_csc = NULL, @ks_coll = NULL;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80029, 1, 0);
SET @ks_ck_tabelle = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'newsletter_iscritti') AND TABLE_TYPE = 'BASE TABLE') = 2, 1, 0);
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
-- NewsletterImposta: presente con la firma attesa e un corpo LEGGIBILE fra quelli ammessi da questo script (forward: testo NEWSLETTER-TABLE-1A, nuovo o del rollback; rollback: nuovo o del rollback)
SELECT COUNT(*), COALESCE(SUM(IF(MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))) = 'bb70d508c0f0d18759f210a1cc2289cd'
                AND COALESCE(r.ROUTINE_DEFINITION, '') <> '' AND MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))) IN ('cf1ccb3f7f7f50376cdb37b39b7c7775', '05eff1d0f317be7092a2ddd1eebd803e'), 1, 0)), 0),
       MAX(IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))))
  INTO @ks_i_presente, @ks_i_ammessa, @ks_i_impronta
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterImposta' AND r.ROUTINE_TYPE = 'PROCEDURE';
-- proprietari: i 10 oggetti della newsletter (3 routine, 5 trigger, 2 viste) dell'utente collegato, cioe NEWSLETTER-DB-OWNER-1A gia applicato
SET @ks_propri = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta') AND DEFINER = CURRENT_USER())
               + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME IN ('NewsletterUtenti_bi', 'NewsletterUtenti_bu', 'NewsletterUtenti_ai', 'NewsletterUtenti_au', 'NewsletterUtenti_ad') AND DEFINER = CURRENT_USER())
               + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND DEFINER = CURRENT_USER());
-- colonna OrigineConsenso: assente, oppure esattamente varchar(30) ascii ascii_general_ci che ammette NULL, senza valore predefinito
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso');
SET @ks_col_ok = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'
                    AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 30 AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_general_ci' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '');
-- vista vnewsletter_iscritti: le colonne di NEWSLETTER-TABLE-1A / OWNER-1A, con o senza OrigineConsenso in coda
SET @ks_vista = (SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti');
SET @ks_vista_ok = IF(@ks_vista IN ('Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note', 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note,OrigineConsenso'), 1, 0);
-- impostazioni (sql_mode e set di caratteri) di NewsletterRicalcola: la routine ricreata le conserva
SELECT CONVERT(r.SQL_MODE USING utf8mb4), CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4) INTO @ks_mode, @ks_csc, @ks_coll
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterRicalcola' AND r.ROUTINE_TYPE = 'PROCEDURE';
SET @ks_repair = IF(COALESCE(@KeepStoreRepairNewsletterOrigin, 0) = 1, 1, 0);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_tabelle = 1 AND @ks_mode IS NOT NULL AND @ks_vista_ok = 1 AND (@ks_col = 0 OR @ks_col_ok = 1) AND @ks_col_ok = 1
                AND ((@ks_i_presente = 1 AND @ks_i_ammessa = 1 AND @ks_propri = 10) OR (@ks_repair = 1 AND @ks_i_presente = 0 AND @ks_propri = 9)), 1, 0);
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_ORIGIN_ROLLBACK_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_ROLLBACK');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 IMPOSTAZIONI
SET SESSION sql_mode = @ks_mode;
SET SESSION character_set_client = @ks_csc;
SET SESSION collation_connection = @ks_coll;

-- STEP 2 ROUTINE
DELIMITER $$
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
            -- NEWSLETTER-ORIGIN-1A rollback: un consenso nuovo azzera la provenienza (non nota), mai una provenienza vecchia accanto a una data nuova
            UPDATE newsletter_iscritti SET DisiscrittoEsplicito = 0, IscrittoDiretto = 1, ConsensoVerificato = IF(parConsenso = 1, 1, ConsensoVerificato), DataConsenso = IF(parConsenso = 1, NOW(), DataConsenso), OrigineConsenso = IF(parConsenso = 1, NULL, OrigineConsenso) WHERE AziendeId = parAziendeId AND Email = e;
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

-- STEP 3 CONTROLLO FINALE
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COALESCE(MAX(MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))), ''), COALESCE(MAX(IF(r.DEFINER = CURRENT_USER(), 1, 0)), 0),
       COALESCE(MAX(IF(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) = (SELECT CONCAT_WS('|', x.SQL_MODE, x.CHARACTER_SET_CLIENT, x.COLLATION_CONNECTION) FROM information_schema.ROUTINES x
                 WHERE x.ROUTINE_SCHEMA = DATABASE() AND x.ROUTINE_NAME = 'NewsletterRicalcola' AND x.ROUTINE_TYPE = 'PROCEDURE'), 1, 0)), 0)
  INTO @ks_f_impronta, @ks_f_proprio, @ks_f_modi
  FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'NewsletterImposta' AND r.ROUTINE_TYPE = 'PROCEDURE';
SET @ks_f_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'newsletter_iscritti' AND COLUMN_NAME = 'OrigineConsenso'
                   AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 30 AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_general_ci' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '');
SET @ks_f_vista = IF((SELECT GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION SEPARATOR ',') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti') = 'Id,AziendeId,Email,Iscritto,ConsensoVerificato,DisiscrittoEsplicito,IscrittoDiretto,Origine,DataIscrizione,DataDisiscrizione,DataConsenso,DataModifica,UtentiId,RagioneSociale,Listino,UtentiTipoId,Note,OrigineConsenso'
                     AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vnewsletter_iscritti' AND DEFINER = CURRENT_USER()) = 1, 1, 0);
SET @ks_f_firma = IF((SELECT GROUP_CONCAT(PARAMETER_NAME ORDER BY ORDINAL_POSITION) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'NewsletterImposta' AND ROUTINE_TYPE = 'PROCEDURE') = 'parAziendeId,parEmail,parIscritto,parOrigine,parConsenso,parRetVal', 1, 0);
SET @ks_f_dati = (SELECT COUNT(*) FROM newsletter_iscritti WHERE OrigineConsenso IS NOT NULL AND ConsensoVerificato <> 1);
SET @ks_s = IF(@ks_f_impronta = '05eff1d0f317be7092a2ddd1eebd803e' AND @ks_f_proprio = 1 AND @ks_f_modi = 1 AND @ks_f_col = 1 AND @ks_f_firma = 1 AND @ks_f_dati = 0,
               'SELECT ''NEWSLETTER_ORIGIN_ROLLBACK_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_ORIGIN_ROLLBACK');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```
