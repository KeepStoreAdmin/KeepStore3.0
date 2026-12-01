# Script `NEWSLETTER-DB-OWNER-1A` (tre): oggetti della newsletter ricreati con l'utente collegato

Regola IMPORTANTE del PO del 30/11/2026 ([AGENTS](../AGENTS.md), «Oggetti del database»): su `taikun` tabelle, viste, routine e trigger si creano solo collegati come **`ks_taikun`**, mai come `ADMINROOT`. Funzione, routine, trigger e viste della newsletter (script di [NEWSLETTER_DB_SCRIPTS](NEWSLETTER_DB_SCRIPTS.md) del 29/11 e di [NEWSLETTER_VIEWS_DB_SCRIPTS](NEWSLETTER_VIEWS_DB_SCRIPTS.md) del 30/11) erano stati creati come `adminroot`: questi script li ricreano **identici**, con proprietario l'utente collegato. Nessun dato cambia. Oggetti: funzione `NewsletterEmail`, procedure `NewsletterRicalcola` e `NewsletterImposta`, trigger `NewsletterUtenti_bi`, `_bu`, `_ai`, `_au`, `_ad` sulla tabella `utenti`, viste `vnewsletter_iscritti` e `vnewsletter_destinatari`.

**Quando e con quale utente.**
1. **Solo dopo che Enzo ha sistemato l'utente `ks_taikun`.** Da quel momento `ks_taikun` non va piu rinominato, cancellato o privato di permessi: i trigger su `utenti` lavorano con i suoi permessi e, senza, il gestionale non salverebbe piu i clienti.
2. Su `taikun`, in SQLyog, **collegati come `ks_taikun`**: il titolo della finestra deve mostrare `ks_taikun@...` e il preflight `UtenteCollegato` che inizia con `ks_taikun`. Altrimenti fermarsi.
3. **Quando nessuno lavora nel gestionale** (per esempio la sera): funzione e routine si cancellano e si ricreano una dopo l'altra; in quei pochi millisecondi una scrittura su `utenti` che arrivasse proprio allora fallirebbe intera, con un errore visibile, senza dati a meta. I trigger invece non mancano mai (ognuno passa da un trigger provvisorio con lo stesso corpo).
4. In SQLyog attivare «Halt Execution of Queries on Error» (lo script si ferma al primo errore).

**Ordine.** **preflight** (sola lettura) → **forward** → **verify** (sola lettura). Il preflight mostra l'utente collegato, il log binario (`LogBinario`), la fiducia nei creatori di funzioni (`FiduciaCreatoriFunzioni`) e i proprietari attuali; finisce con `NEWSLETTER_OWNER_PREFLIGHT_OK`. Il forward finisce con `NEWSLETTER_OWNER_FORWARD_OK`, il verify con `NEWSLETTER_OWNER_VERIFY_OK`. Nessun rollback: tornare ad `adminroot` violerebbe la regola; il forward si puo rieseguire.

**Permessi di `ks_taikun` (li sistema Enzo).** Sullo schema: `SELECT`, `INSERT`, `UPDATE`, `DELETE`, `CREATE`, `DROP`, `CREATE VIEW`, `SHOW VIEW`, `CREATE ROUTINE`, `ALTER ROUTINE`, `EXECUTE`, `TRIGGER`. In piu, perche sul server il log binario e attivo, per creare **la funzione e i trigger** serve `SUPER` oppure l'impostazione del server `log_bin_trust_function_creators = 1` (oggi 0): senza, MySQL risponde con l'errore 1419. Il forward lo prova **prima di toccare qualunque oggetto vero** (passo 2, con oggetti di prova che poi cancella): se manca un permesso si ferma li e nulla e cambiato; basta comunicare il codice dell'errore, senza ripiegare su `adminroot`.

**Dopo il forward.** Ricreare una routine cancella i permessi `EXECUTE` dati su di essa ad altri account: se il sito usa un account diverso da `ks_taikun`, ridargli `EXECUTE` su `NewsletterImposta` (oggi il sito che la chiama non e ancora pubblicato) e, quando saranno applicate, sulle routine di [NEWSLETTER_OPTIN_DB_SCRIPTS](NEWSLETTER_OPTIN_DB_SCRIPTS.md).

**Dopo [NEWSLETTER_ORIGIN_DB_SCRIPTS](NEWSLETTER_ORIGIN_DB_SCRIPTS.md) questi script non si rieseguono** (01/12/2026): `NewsletterImposta` ha un testo nuovo e il forward si fermerebbe sul controllo iniziale senza cambiare nulla (giusto: riscriverebbe la routine vecchia). ORIGIN si applica DOPO questi script e lo controlla da solo.

**Se il forward si ferma.** Un errore su `information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION` vuol dire che qualcosa non e come previsto (un oggetto con un testo diverso, un trigger non ultimo, impostazioni miste): nulla e cambiato, mandare la schermata del preflight. Un errore a meta (per esempio dopo la cancellazione di una routine): chiudere la connessione, riaprirla come `ks_taikun` e rieseguire il forward preceduto da `SET @KeepStoreRepairNewsletterOwner = 1;`: ricrea cio che manca.

**Altri database.** Gli script sono uguali per tutti i database KeepStore (nessun nome di database, cliente o account, nessun `DEFINER`), ma gli altri database li allinea Enzo con il suo programma, con l'utente giusto per ciascuno: nessuna esecuzione da parte del PO.

**Come copiare uno script (per esempio in SQLyog).** Ogni script sta fra una riga ```` ```sql ```` e una riga ```` ``` ````: non vanno copiate. Copiare dalla prima riga dopo ```` ```sql ```` (che inizia con `-- NEWSLETTER-DB-OWNER-1A`) fino all'ultima prima della ```` ``` ```` di chiusura.

**Come e provato.** `Tools/Test-NewsletterOwnerDb.ps1` sul database LAB: oggetti originali creati con impostazioni diverse da quelle della sessione, forward che li ricrea identici (stesso `sql_mode`, stesso ordine dei trigger, dati invariati, sincronizzazione dei clienti come prima), ripresa dopo ogni passo, riparazione con il flag, arresti senza scrivere, mutazioni. Limiti: il LAB ha il log binario spento e un solo account, quindi non prova l'errore 1419, i permessi reali di `ks_taikun` ne un proprietario davvero diverso (li coprono la prova del passo 2 e il verify su `taikun`).

## 20261130_NEWSLETTER_OWNER_1A_preflight.sql

```sql
-- NEWSLETTER-DB-OWNER-1A (preflight). SOLA LETTURA. Esito atteso: NEWSLETTER_OWNER_PREFLIGHT_OK, altrimenti un errore su information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION.
-- Nessuna istruzione USE: l'operatore sceglie il database nello strumento. Un solo testo per ogni database KeepStore: nessun nome di database, cliente, dominio o account.
-- Controlla: versione (almeno 8.0.29), funzione e due routine con la firma attesa, cinque trigger su utenti con il corpo atteso e ultimi nel loro ordine,
-- impostazioni (sql_mode e set di caratteri) uguali per tutti gli oggetti. Mostra l'utente collegato, il log binario, la fiducia nei creatori di funzioni e i proprietari.
SET @ks_repair = IF(COALESCE(@KeepStoreRepairNewsletterOwner, 0) = 1, 1, 0);
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80029, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_tabelle = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'newsletter_iscritti') AND TABLE_TYPE = 'BASE TABLE') = 2, 1, 0);
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', REPLACE(t.TRIGGER_NAME, 'KeepStoreTmpNewsletter_', 'NewsletterUtenti_'), t.ACTION_TIMING, t.EVENT_MANIPULATION, t.EVENT_OBJECT_TABLE,
                                 MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))) IN (
      'NewsletterUtenti_bi|BEFORE|INSERT|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_bu|BEFORE|UPDATE|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_ai|AFTER|INSERT|utenti|e0e43935c1543a17561365d71b6d0f63',
      'NewsletterUtenti_au|AFTER|UPDATE|utenti|0b57ba7b97566829c366a57c519440fc',
      'NewsletterUtenti_ad|AFTER|DELETE|utenti|d08ba13cebcfb2e578155464a3485a26'), 0, 1)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%', 1, 0)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' AND t.ACTION_ORDER < (SELECT MAX(t2.ACTION_ORDER) FROM information_schema.TRIGGERS t2
                 WHERE t2.TRIGGER_SCHEMA = t.TRIGGER_SCHEMA AND t2.EVENT_OBJECT_TABLE = t.EVENT_OBJECT_TABLE AND t2.ACTION_TIMING = t.ACTION_TIMING
                   AND t2.EVENT_MANIPULATION = t.EVENT_MANIPULATION AND t2.TRIGGER_NAME NOT LIKE 'KeepStoreTmpNewsletter\_%'), 1, 0)), 0)
  INTO @ks_t_righe, @ks_t_diversi, @ks_t_presenti, @ks_t_non_ultimi
  FROM information_schema.TRIGGERS t
 WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', r.ROUTINE_NAME, MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))),
                                 IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))))) IN (
      'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|nascosto', 'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|00ebf9f87642ace9ddd5c921abc1d51d',
      'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|nascosto', 'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|58cbbbb397070633685fc28df6d873dd',
      'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|nascosto', 'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|d305fc676ef2a5aa00b448c252d0d207'), 0, 1)), 0)
  INTO @ks_r_presenti, @ks_r_diversi
  FROM information_schema.ROUTINES r
 WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta');
SELECT COUNT(DISTINCT x.m), MIN(x.sm), MIN(x.cs), MIN(x.cc)
  INTO @ks_modi, @ks_mode, @ks_csc, @ks_coll
  FROM (SELECT CONVERT(CONCAT_WS('|', t.SQL_MODE, t.CHARACTER_SET_CLIENT, t.COLLATION_CONNECTION) USING utf8mb4) AS m, CONVERT(t.SQL_MODE USING utf8mb4) AS sm,
               CONVERT(t.CHARACTER_SET_CLIENT USING utf8mb4) AS cs, CONVERT(t.COLLATION_CONNECTION USING utf8mb4) AS cc
          FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
        UNION ALL
        SELECT CONVERT(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) USING utf8mb4), CONVERT(r.SQL_MODE USING utf8mb4),
               CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4)
          FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) x;
SET @ks_t_ok = IF(@ks_t_diversi = 0 AND @ks_t_non_ultimi = 0, 1, 0);
SET @ks_r_ok = IF(@ks_r_diversi = 0, 1, 0);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_tabelle = 1 AND @ks_t_ok = 1 AND @ks_r_ok = 1 AND @ks_modi <= 1
                AND (@ks_repair = 1 OR (@ks_t_presenti = 5 AND @ks_r_presenti = 3)), 1, 0);
SELECT CURRENT_USER() AS UtenteCollegato, VERSION() AS Versione, @@global.log_bin AS LogBinario, @@global.log_bin_trust_function_creators AS FiduciaCreatoriFunzioni,
       @ks_t_presenti AS Trigger_su_5, @ks_t_diversi AS TriggerDiversi, @ks_t_non_ultimi AS TriggerNonUltimi, @ks_r_presenti AS Routine_su_3, @ks_r_diversi AS RoutineDiverse,
       @ks_modi AS Impostazioni_su_1, @ks_repair AS Riparazione;
SELECT CONVERT('routine' USING utf8mb4) AS Tipo, CONVERT(ROUTINE_NAME USING utf8mb4) AS Nome, CONVERT(DEFINER USING utf8mb4) AS Proprietario, CONVERT(CREATED USING utf8mb4) AS Creato
  FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')
UNION ALL
SELECT 'trigger', CONVERT(TRIGGER_NAME USING utf8mb4), CONVERT(DEFINER USING utf8mb4), CONVERT(CREATED USING utf8mb4)
  FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
UNION ALL
SELECT 'vista', CONVERT(TABLE_NAME USING utf8mb4), CONVERT(DEFINER USING utf8mb4), NULL
  FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari')
ORDER BY 1, 2;
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_OWNER_PREFLIGHT_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261130_NEWSLETTER_OWNER_1A_forward.sql

```sql
-- NEWSLETTER-DB-OWNER-1A (forward). Ricrea funzione, routine, trigger e viste della newsletter con il proprietario = utente collegato (regola IMPORTANTE di AGENTS.md:
-- il proprietario e l'utente del database, mai l'amministratore). Corpi identici a NEWSLETTER-TABLE-1A e NEWSLETTER-VIEWS-1A; nessun dato cambia.
-- Nessuna istruzione USE e nessun DEFINER: il proprietario e chi esegue. Lo esegue il Product Owner dopo un preflight OK, quando nessuno lavora nel gestionale. Mai --force.
-- SQLyog: attivare 'Halt Execution of Queries on Error'; dopo qualunque STOP o errore chiudere la connessione prima di rilanciare qualcosa.
-- Ripresa dopo un'interruzione: rieseguire il forward; se manca un oggetto, eseguire prima SET @KeepStoreRepairNewsletterOwner = 1; (nella stessa connessione).
-- Passi: 1 impostazioni degli oggetti originali nella sessione; 2 prova dei permessi con oggetti di prova (nessun oggetto vero toccato se manca un permesso);
--   3 funzione e due routine (DROP e CREATE uno dopo l'altro: per pochi millisecondi una scrittura su utenti che arriva proprio allora fallisce intera);
--   4 trigger: per ognuno un trigger provvisorio con lo stesso corpo PRIMA di togliere l'originale (un trigger e sempre attivo; due esecuzioni sono innocue), nessun blocco di tabelle;
--   5 viste; 6 controllo finale.
SET SESSION lock_wait_timeout = 10;
SET @ks_repair = IF(COALESCE(@KeepStoreRepairNewsletterOwner, 0) = 1, 1, 0);
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80029, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_tabelle = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('utenti', 'newsletter_iscritti') AND TABLE_TYPE = 'BASE TABLE') = 2, 1, 0);
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', REPLACE(t.TRIGGER_NAME, 'KeepStoreTmpNewsletter_', 'NewsletterUtenti_'), t.ACTION_TIMING, t.EVENT_MANIPULATION, t.EVENT_OBJECT_TABLE,
                                 MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))) IN (
      'NewsletterUtenti_bi|BEFORE|INSERT|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_bu|BEFORE|UPDATE|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_ai|AFTER|INSERT|utenti|e0e43935c1543a17561365d71b6d0f63',
      'NewsletterUtenti_au|AFTER|UPDATE|utenti|0b57ba7b97566829c366a57c519440fc',
      'NewsletterUtenti_ad|AFTER|DELETE|utenti|d08ba13cebcfb2e578155464a3485a26'), 0, 1)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%', 1, 0)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' AND t.ACTION_ORDER < (SELECT MAX(t2.ACTION_ORDER) FROM information_schema.TRIGGERS t2
                 WHERE t2.TRIGGER_SCHEMA = t.TRIGGER_SCHEMA AND t2.EVENT_OBJECT_TABLE = t.EVENT_OBJECT_TABLE AND t2.ACTION_TIMING = t.ACTION_TIMING
                   AND t2.EVENT_MANIPULATION = t.EVENT_MANIPULATION AND t2.TRIGGER_NAME NOT LIKE 'KeepStoreTmpNewsletter\_%'), 1, 0)), 0)
  INTO @ks_t_righe, @ks_t_diversi, @ks_t_presenti, @ks_t_non_ultimi
  FROM information_schema.TRIGGERS t
 WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', r.ROUTINE_NAME, MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))),
                                 IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))))) IN (
      'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|nascosto', 'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|00ebf9f87642ace9ddd5c921abc1d51d',
      'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|nascosto', 'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|58cbbbb397070633685fc28df6d873dd',
      'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|nascosto', 'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|d305fc676ef2a5aa00b448c252d0d207'), 0, 1)), 0)
  INTO @ks_r_presenti, @ks_r_diversi
  FROM information_schema.ROUTINES r
 WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta');
SELECT COUNT(DISTINCT x.m), MIN(x.sm), MIN(x.cs), MIN(x.cc)
  INTO @ks_modi, @ks_mode, @ks_csc, @ks_coll
  FROM (SELECT CONVERT(CONCAT_WS('|', t.SQL_MODE, t.CHARACTER_SET_CLIENT, t.COLLATION_CONNECTION) USING utf8mb4) AS m, CONVERT(t.SQL_MODE USING utf8mb4) AS sm,
               CONVERT(t.CHARACTER_SET_CLIENT USING utf8mb4) AS cs, CONVERT(t.COLLATION_CONNECTION USING utf8mb4) AS cc
          FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
        UNION ALL
        SELECT CONVERT(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) USING utf8mb4), CONVERT(r.SQL_MODE USING utf8mb4),
               CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4)
          FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) x;
SET @ks_t_ok = IF(@ks_t_diversi = 0 AND @ks_t_non_ultimi = 0, 1, 0);
SET @ks_r_ok = IF(@ks_r_diversi = 0, 1, 0);
SET @ks_go = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_tabelle = 1 AND @ks_t_ok = 1 AND @ks_r_ok = 1 AND @ks_modi <= 1
                AND (@ks_repair = 1 OR (@ks_t_presenti = 5 AND @ks_r_presenti = 3)), 1, 0);
SET @ks_s = IF(@ks_go = 1, 'SELECT ''NEWSLETTER_OWNER_FORWARD_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 IMPOSTAZIONI: sql_mode e set di caratteri degli oggetti originali (restano uguali; se non ne resta nessuno, quelli della sessione)
SET SESSION sql_mode = COALESCE(@ks_mode, @@session.sql_mode);
SET SESSION character_set_client = COALESCE(@ks_csc, @@session.character_set_client);
SET SESSION collation_connection = COALESCE(@ks_coll, @@session.collation_connection);

-- STEP 2 PROVA: crea una funzione (con il log binario attivo serve SUPER o log_bin_trust_function_creators, errore 1419), una procedura che legge utenti e scrive
--   newsletter_iscritti e utenti (WHERE 1 = 0: nessuna riga), una tabella con un trigger che le chiama; un INSERT nella tabella di prova le esegue; poi tutto si cancella.
DROP TABLE IF EXISTS keepstore_prova_proprietario;
DROP PROCEDURE IF EXISTS KeepStoreProvaProprietarioScrive;
DROP FUNCTION IF EXISTS KeepStoreProvaProprietarioMinuscole;
CREATE TABLE keepstore_prova_proprietario (Id int NOT NULL, Valore varchar(20) NULL, PRIMARY KEY (Id));
DELIMITER $$
CREATE FUNCTION `KeepStoreProvaProprietarioMinuscole`(parValore varchar(20)) RETURNS varchar(20) CHARSET ascii COLLATE ascii_bin
    DETERMINISTIC NO SQL
BEGIN
    RETURN LOWER(parValore);
END$$
CREATE PROCEDURE `KeepStoreProvaProprietarioScrive`()
BEGIN
    DECLARE n int DEFAULT 0;
    SELECT COUNT(*) INTO n FROM utenti WHERE 1 = 0;
    SELECT COUNT(*) INTO n FROM newsletter_iscritti WHERE 1 = 0;
    INSERT INTO newsletter_iscritti (AziendeId, Email, Origine) SELECT AziendeId, Email, Origine FROM newsletter_iscritti WHERE 1 = 0;
    UPDATE newsletter_iscritti SET Id = Id WHERE 1 = 0;
    UPDATE utenti SET NewsLetter = NewsLetter WHERE 1 = 0;
END$$
CREATE TRIGGER `KeepStoreProvaProprietario_bi` BEFORE INSERT ON `keepstore_prova_proprietario` FOR EACH ROW
BEGIN
    SET NEW.Valore = KeepStoreProvaProprietarioMinuscole(NEW.Valore);
    CALL KeepStoreProvaProprietarioScrive();
END$$
DELIMITER ;
INSERT INTO keepstore_prova_proprietario (Id, Valore) VALUES (1, 'PROVA');
SET @ks_s = IF((SELECT Valore FROM keepstore_prova_proprietario WHERE Id = 1) = 'prova', 'SELECT ''NEWSLETTER_OWNER_PROVA_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_PROVA');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP TABLE keepstore_prova_proprietario;
DROP PROCEDURE KeepStoreProvaProprietarioScrive;
DROP FUNCTION KeepStoreProvaProprietarioMinuscole;

-- STEP 3 ROUTINE: funzione NewsletterEmail, routine NewsletterRicalcola e NewsletterImposta (testo identico a NEWSLETTER-TABLE-1A)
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

-- STEP 4 TRIGGER: i cinque trigger su utenti (bi, bu, ai, ad di NEWSLETTER-TABLE-1A; au di NEWSLETTER-VIEWS-1A), ognuno sostituito passando da un provvisorio
DELIMITER $$
CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_bi` BEFORE INSERT ON `utenti` FOR EACH ROW
BEGIN
    IF NEW.NewsLetter = 1 AND EXISTS (SELECT 1 FROM newsletter_iscritti n WHERE n.AziendeId = NEW.AziendeId AND n.Email = NewsletterEmail(NEW.Email) AND n.DisiscrittoEsplicito = 1) THEN
        SET NEW.NewsLetter = 0;
    END IF;
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_bi`$$
CREATE TRIGGER `NewsletterUtenti_bi` BEFORE INSERT ON `utenti` FOR EACH ROW
BEGIN
    IF NEW.NewsLetter = 1 AND EXISTS (SELECT 1 FROM newsletter_iscritti n WHERE n.AziendeId = NEW.AziendeId AND n.Email = NewsletterEmail(NEW.Email) AND n.DisiscrittoEsplicito = 1) THEN
        SET NEW.NewsLetter = 0;
    END IF;
END$$
DROP TRIGGER `KeepStoreTmpNewsletter_bi`$$
CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_bu` BEFORE UPDATE ON `utenti` FOR EACH ROW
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
DROP TRIGGER `KeepStoreTmpNewsletter_bu`$$
CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_ai` AFTER INSERT ON `utenti` FOR EACH ROW
BEGIN
    CALL NewsletterRicalcola(NEW.AziendeId, NEW.Email);
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_ai`$$
CREATE TRIGGER `NewsletterUtenti_ai` AFTER INSERT ON `utenti` FOR EACH ROW
BEGIN
    CALL NewsletterRicalcola(NEW.AziendeId, NEW.Email);
END$$
DROP TRIGGER `KeepStoreTmpNewsletter_ai`$$
CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_au` AFTER UPDATE ON `utenti` FOR EACH ROW
BEGIN
    -- l'e-mail si confronta come indirizzo normalizzato, non con la collation della colonna (con ai_ci a@ e a accentata@ risultano uguali: NEWSLETTER-VIEWS-1A)
    IF NOT (OLD.NewsLetter <=> NEW.NewsLetter) OR NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId <=> NEW.AziendeId) OR NOT (OLD.UtentiTipoId <=> NEW.UtentiTipoId) THEN
        CALL NewsletterRicalcola(NEW.AziendeId, NEW.Email);
        IF NOT (NewsletterEmail(OLD.Email) <=> NewsletterEmail(NEW.Email)) OR NOT (OLD.AziendeId <=> NEW.AziendeId) THEN
            CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);
        END IF;
    END IF;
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
DROP TRIGGER `KeepStoreTmpNewsletter_au`$$
CREATE TRIGGER IF NOT EXISTS `KeepStoreTmpNewsletter_ad` AFTER DELETE ON `utenti` FOR EACH ROW
BEGIN
    CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);
END$$
DROP TRIGGER IF EXISTS `NewsletterUtenti_ad`$$
CREATE TRIGGER `NewsletterUtenti_ad` AFTER DELETE ON `utenti` FOR EACH ROW
BEGIN
    CALL NewsletterRicalcola(OLD.AziendeId, OLD.Email);
END$$
DROP TRIGGER `KeepStoreTmpNewsletter_ad`$$
DELIMITER ;

-- STEP 5 VISTE: vnewsletter_iscritti (NEWSLETTER-TABLE-1A) e vnewsletter_destinatari (NEWSLETTER-VIEWS-1A)
CREATE OR REPLACE VIEW vnewsletter_iscritti AS
SELECT n.Id, n.AziendeId, n.Email, n.Iscritto, n.ConsensoVerificato, n.DisiscrittoEsplicito, n.IscrittoDiretto, n.Origine, n.DataIscrizione, n.DataDisiscrizione, n.DataConsenso, n.DataModifica,
       n.UtentiId, u.RagioneSociale, u.Listino, u.UtentiTipoId, n.Note
  FROM newsletter_iscritti n
  LEFT JOIN utenti u ON u.Id = n.UtentiId;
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

-- STEP 6 CONTROLLO FINALE: 10 oggetti dell'utente collegato, corpi e firme attesi, trigger ultimi, impostazioni uguali, nessun provvisorio o oggetto di prova
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', REPLACE(t.TRIGGER_NAME, 'KeepStoreTmpNewsletter_', 'NewsletterUtenti_'), t.ACTION_TIMING, t.EVENT_MANIPULATION, t.EVENT_OBJECT_TABLE,
                                 MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))) IN (
      'NewsletterUtenti_bi|BEFORE|INSERT|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_bu|BEFORE|UPDATE|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_ai|AFTER|INSERT|utenti|e0e43935c1543a17561365d71b6d0f63',
      'NewsletterUtenti_au|AFTER|UPDATE|utenti|0b57ba7b97566829c366a57c519440fc',
      'NewsletterUtenti_ad|AFTER|DELETE|utenti|d08ba13cebcfb2e578155464a3485a26'), 0, 1)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%', 1, 0)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' AND t.ACTION_ORDER < (SELECT MAX(t2.ACTION_ORDER) FROM information_schema.TRIGGERS t2
                 WHERE t2.TRIGGER_SCHEMA = t.TRIGGER_SCHEMA AND t2.EVENT_OBJECT_TABLE = t.EVENT_OBJECT_TABLE AND t2.ACTION_TIMING = t.ACTION_TIMING
                   AND t2.EVENT_MANIPULATION = t.EVENT_MANIPULATION AND t2.TRIGGER_NAME NOT LIKE 'KeepStoreTmpNewsletter\_%'), 1, 0)), 0)
  INTO @ks_v_t_righe, @ks_v_t_diversi, @ks_v_t_presenti, @ks_v_t_non_ultimi
  FROM information_schema.TRIGGERS t
 WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', r.ROUTINE_NAME, MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))),
                                 IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))))) IN (
      'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|nascosto', 'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|00ebf9f87642ace9ddd5c921abc1d51d',
      'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|nascosto', 'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|58cbbbb397070633685fc28df6d873dd',
      'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|nascosto', 'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|d305fc676ef2a5aa00b448c252d0d207'), 0, 1)), 0)
  INTO @ks_v_r_presenti, @ks_v_r_diversi
  FROM information_schema.ROUTINES r
 WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta');
SELECT COUNT(DISTINCT x.m), MIN(x.sm), MIN(x.cs), MIN(x.cc)
  INTO @ks_v_modi, @ks_v_mode, @ks_v_csc, @ks_v_coll
  FROM (SELECT CONVERT(CONCAT_WS('|', t.SQL_MODE, t.CHARACTER_SET_CLIENT, t.COLLATION_CONNECTION) USING utf8mb4) AS m, CONVERT(t.SQL_MODE USING utf8mb4) AS sm,
               CONVERT(t.CHARACTER_SET_CLIENT USING utf8mb4) AS cs, CONVERT(t.COLLATION_CONNECTION USING utf8mb4) AS cc
          FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
        UNION ALL
        SELECT CONVERT(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) USING utf8mb4), CONVERT(r.SQL_MODE USING utf8mb4),
               CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4)
          FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) x;
SET @ks_v_proprietari = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta') AND DEFINER = CURRENT_USER())
                      + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'NewsletterUtenti\_%' AND DEFINER = CURRENT_USER())
                      + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND DEFINER = CURRENT_USER());
SET @ks_v_resti = (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%' OR TRIGGER_NAME LIKE 'KeepStoreProva%'))
                + (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'KeepStoreProva%')
                + (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_prova_proprietario');
SET @ks_v_email = IF(NewsletterEmail('  Mario.Rossi@Example.COM ') = 'mario.rossi@example.com' AND NewsletterEmail('mario rossi@example.com') IS NULL
                     AND NewsletterEmail('x@y') IS NULL AND NewsletterEmail(NULL) IS NULL, 1, 0);
SET @ks_v_ok = IF(@ks_v_t_righe = 5 AND @ks_v_t_presenti = 5 AND @ks_v_t_diversi = 0 AND @ks_v_t_non_ultimi = 0 AND @ks_v_r_presenti = 3 AND @ks_v_r_diversi = 0
                  AND @ks_v_modi = 1 AND @ks_v_proprietari = 10 AND @ks_v_resti = 0 AND @ks_v_email = 1, 1, 0);
SELECT CONVERT('routine' USING utf8mb4) AS Tipo, CONVERT(ROUTINE_NAME USING utf8mb4) AS Nome, CONVERT(DEFINER USING utf8mb4) AS Proprietario, CONVERT(CREATED USING utf8mb4) AS Creato
  FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')
UNION ALL
SELECT 'trigger', CONVERT(TRIGGER_NAME USING utf8mb4), CONVERT(DEFINER USING utf8mb4), CONVERT(CREATED USING utf8mb4)
  FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
UNION ALL
SELECT 'vista', CONVERT(TABLE_NAME USING utf8mb4), CONVERT(DEFINER USING utf8mb4), NULL
  FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari')
ORDER BY 1, 2;
SET @ks_s = IF(@ks_v_ok = 1, 'SELECT ''NEWSLETTER_OWNER_FORWARD_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_FINAL');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```

## 20261130_NEWSLETTER_OWNER_1A_verify.sql

```sql
-- NEWSLETTER-DB-OWNER-1A (verify). SOLA LETTURA. Esito atteso: NEWSLETTER_OWNER_VERIFY_OK, altrimenti un errore su information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_VERIFY.
-- Da eseguire collegati con lo stesso utente del forward: controlla che funzione, due routine, cinque trigger e due viste siano suoi, con corpi e firme attesi,
-- trigger ultimi nel loro ordine, impostazioni uguali, nessun trigger provvisorio o oggetto di prova, e quattro risultati di NewsletterEmail.
SET @ks_rx = CONCAT('--[^', CHAR(10 USING utf8mb4), ']*');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', REPLACE(t.TRIGGER_NAME, 'KeepStoreTmpNewsletter_', 'NewsletterUtenti_'), t.ACTION_TIMING, t.EVENT_MANIPULATION, t.EVENT_OBJECT_TABLE,
                                 MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' ')))) IN (
      'NewsletterUtenti_bi|BEFORE|INSERT|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_bu|BEFORE|UPDATE|utenti|33adddcfe8a84ce672373df1df7989fb',
      'NewsletterUtenti_ai|AFTER|INSERT|utenti|e0e43935c1543a17561365d71b6d0f63',
      'NewsletterUtenti_au|AFTER|UPDATE|utenti|0b57ba7b97566829c366a57c519440fc',
      'NewsletterUtenti_ad|AFTER|DELETE|utenti|d08ba13cebcfb2e578155464a3485a26'), 0, 1)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%', 1, 0)), 0),
       COALESCE(SUM(IF(t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' AND t.ACTION_ORDER < (SELECT MAX(t2.ACTION_ORDER) FROM information_schema.TRIGGERS t2
                 WHERE t2.TRIGGER_SCHEMA = t.TRIGGER_SCHEMA AND t2.EVENT_OBJECT_TABLE = t.EVENT_OBJECT_TABLE AND t2.ACTION_TIMING = t.ACTION_TIMING
                   AND t2.EVENT_MANIPULATION = t.EVENT_MANIPULATION AND t2.TRIGGER_NAME NOT LIKE 'KeepStoreTmpNewsletter\_%'), 1, 0)), 0)
  INTO @ks_v_t_righe, @ks_v_t_diversi, @ks_v_t_presenti, @ks_v_t_non_ultimi
  FROM information_schema.TRIGGERS t
 WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%');
SELECT COUNT(*),
       COALESCE(SUM(IF(CONCAT_WS('|', r.ROUTINE_NAME, MD5(CONCAT_WS('|', r.ROUTINE_TYPE, r.DTD_IDENTIFIER, r.SQL_DATA_ACCESS, r.IS_DETERMINISTIC, r.SECURITY_TYPE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER) ORDER BY p.ORDINAL_POSITION SEPARATOR ',')
                 FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0))),
                                 IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', MD5(TRIM(REGEXP_REPLACE(REGEXP_REPLACE(REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), CHAR(13 USING utf8mb4), ''), @ks_rx, ''), '[[:space:]]+', ' '))))) IN (
      'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|nascosto', 'NewsletterEmail|cca7e8b8e26d8a9aad577c291045dd26|00ebf9f87642ace9ddd5c921abc1d51d',
      'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|nascosto', 'NewsletterRicalcola|c21b8ffcf09a94638db55f74e65b8e42|58cbbbb397070633685fc28df6d873dd',
      'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|nascosto', 'NewsletterImposta|bb70d508c0f0d18759f210a1cc2289cd|d305fc676ef2a5aa00b448c252d0d207'), 0, 1)), 0)
  INTO @ks_v_r_presenti, @ks_v_r_diversi
  FROM information_schema.ROUTINES r
 WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta');
SELECT COUNT(DISTINCT x.m), MIN(x.sm), MIN(x.cs), MIN(x.cc)
  INTO @ks_v_modi, @ks_v_mode, @ks_v_csc, @ks_v_coll
  FROM (SELECT CONVERT(CONCAT_WS('|', t.SQL_MODE, t.CHARACTER_SET_CLIENT, t.COLLATION_CONNECTION) USING utf8mb4) AS m, CONVERT(t.SQL_MODE USING utf8mb4) AS sm,
               CONVERT(t.CHARACTER_SET_CLIENT USING utf8mb4) AS cs, CONVERT(t.COLLATION_CONNECTION USING utf8mb4) AS cc
          FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR t.TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
        UNION ALL
        SELECT CONVERT(CONCAT_WS('|', r.SQL_MODE, r.CHARACTER_SET_CLIENT, r.COLLATION_CONNECTION) USING utf8mb4), CONVERT(r.SQL_MODE USING utf8mb4),
               CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4), CONVERT(r.COLLATION_CONNECTION USING utf8mb4)
          FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')) x;
SET @ks_v_proprietari = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta') AND DEFINER = CURRENT_USER())
                      + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND TRIGGER_NAME LIKE 'NewsletterUtenti\_%' AND DEFINER = CURRENT_USER())
                      + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari') AND DEFINER = CURRENT_USER());
SET @ks_v_resti = (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%' OR TRIGGER_NAME LIKE 'KeepStoreProva%'))
                + (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME LIKE 'KeepStoreProva%')
                + (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_prova_proprietario');
SET @ks_v_email = IF(NewsletterEmail('  Mario.Rossi@Example.COM ') = 'mario.rossi@example.com' AND NewsletterEmail('mario rossi@example.com') IS NULL
                     AND NewsletterEmail('x@y') IS NULL AND NewsletterEmail(NULL) IS NULL, 1, 0);
SET @ks_v_ok = IF(@ks_v_t_righe = 5 AND @ks_v_t_presenti = 5 AND @ks_v_t_diversi = 0 AND @ks_v_t_non_ultimi = 0 AND @ks_v_r_presenti = 3 AND @ks_v_r_diversi = 0
                  AND @ks_v_modi = 1 AND @ks_v_proprietari = 10 AND @ks_v_resti = 0 AND @ks_v_email = 1, 1, 0);
SELECT CONVERT('routine' USING utf8mb4) AS Tipo, CONVERT(ROUTINE_NAME USING utf8mb4) AS Nome, CONVERT(DEFINER USING utf8mb4) AS Proprietario, CONVERT(CREATED USING utf8mb4) AS Creato
  FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('NewsletterEmail', 'NewsletterRicalcola', 'NewsletterImposta')
UNION ALL
SELECT 'trigger', CONVERT(TRIGGER_NAME USING utf8mb4), CONVERT(DEFINER USING utf8mb4), CONVERT(CREATED USING utf8mb4)
  FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (TRIGGER_NAME LIKE 'NewsletterUtenti\_%' OR TRIGGER_NAME LIKE 'KeepStoreTmpNewsletter\_%')
UNION ALL
SELECT 'vista', CONVERT(TABLE_NAME USING utf8mb4), CONVERT(DEFINER USING utf8mb4), NULL
  FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('vnewsletter_iscritti', 'vnewsletter_destinatari')
ORDER BY 1, 2;
SET @ks_s = IF(@ks_v_ok = 1, 'SELECT ''NEWSLETTER_OWNER_VERIFY_OK'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_NEWSLETTER_OWNER_VERIFY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
```
