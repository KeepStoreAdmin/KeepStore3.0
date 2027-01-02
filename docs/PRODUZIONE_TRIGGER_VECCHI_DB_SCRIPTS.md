# Trigger vecchi della produzione: toglierli dagli altri database (GESTIONALE-PRODUZIONE-TRIGGER-1A)

Su `taikun` li ha già tolti lo [script della produzione](PRODUZIONE_DB_SCRIPTS.md). Negli altri database, se l'allineamento lascia commentate le istruzioni `DROP`, i tre trigger del 2010 restano e la schermata Produzione si ferma con un messaggio. Questo blocco toglie **solo quei tre**, dopo averli riconosciuti dal contenuto.

**Serve il sì di GERMANO, non ancora dato.** La regola è che trigger e procedure si cambiano solo su `taikun` e agli altri database ci pensa il programma di allineamento. Il blocco del punto 2 è un'eccezione, limitata a questi tre trigger: senza il sì non si esegue. Il controllo del punto 1 è solo lettura e non cambia niente.

**Quando.** In ogni database diverso da `taikun`, subito dopo l'allineamento, solo se nei risultati quel database è «OK» e il secondo «Confronta» è a posto, a gestionali chiusi e con tutte le postazioni aggiornate. Si può ripetere: se i trigger non ci sono non cambia niente.

**Come.** In SQLyog, collegati col database del negozio e col **suo** utente, «Halt on error» attivo. Prima il controllo del punto 1. Poi, nel blocco del punto 2, cambiare solo le due righe in alto ed eseguirlo tutto. Deve uscire `PRODUZIONE_TRIGGER_OK`. Con **qualunque errore**, o senza quell'esito, fermarsi e mandare il risultato a Claude. Dopo uno stop chiudere e riaprire il collegamento: la finestra resta apposta in sola lettura. Se si ferma a metà, dopo aver risolto si riesegue tutto il blocco.

Non crea oggetti e non cambia giacenze o documenti. MySQL non accetta `DROP TRIGGER` dentro `PREPARE`: per questo il blocco mette la sessione in sola lettura e la riapre in scrittura solo se tutti i controlli sono passati. «Halt on error» resta obbligatorio come seconda protezione.

## 1. Controllo dopo l'allineamento (sola lettura)

Prima su `taikun`, poi in ogni altro database, cambiando solo le due righe in alto. Con un errore `KEEPSTORE_STOP_...`, o senza la riga dei risultati, il controllo **non è fatto**: fermarsi. Fermarsi anche se nel negozio una delle prime quattro colonne dopo il nome è diversa da `taikun`, oppure se una delle ultime due non è 0. Serve perché il programma di allineamento non confronta le regole `CHECK` delle tabelle già esistenti e non segnala una procedura che punta al database di un altro negozio.

```sql
-- Sola lettura. Si esegue su taikun e, dopo l'allineamento, in ogni altro database.
-- Le prime quattro colonne devono essere uguali a quelle di taikun; RiferimentiATaikun e DefinizioniNonLeggibili devono essere 0.
-- Cambiare solo le due righe qui sotto: nome del database e del suo utente.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET SESSION group_concat_max_len = 1000000;
SET @ks_base = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0);
-- Senza questi permessi su tutto il database alcuni oggetti non si vedono e gli zeri sarebbero falsi.
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT x.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND DATABASE() LIKE TABLE_SCHEMA) x WHERE x.PRIVILEGE_TYPE IN ('SELECT', 'SHOW VIEW', 'EXECUTE', 'TRIGGER'));
SELECT DATABASE() AS NomeDatabase, @ks_base AS DatabaseEUtenteOk, @ks_priv AS PermessiTrovatiSu4;
SET @ks_s = IF(@ks_base = 1 AND @ks_priv = 4, 'DO 0', CONCAT('SELECT * FROM information_schema.', IF(@ks_base = 0, 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI', 'KEEPSTORE_STOP_MANCANO_PERMESSI_DI_LETTURA')));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- Nell'impronta dei CHECK si toglie il set di caratteri davanti ai testi: dipende dal programma usato per creare la tabella, non dalla regola.
SET @ks_r = '(`taikun`|[^[:alnum:]_.@/-]taikun)[[:space:]]*[.][[:space:]]*[`[:alpha:]_]';
SELECT DATABASE() AS NomeDatabase,
 (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE' AND LEFT(TABLE_NAME, 3) = 'mh_') AS TabelleMarketplace,
 (SELECT LEFT(SHA2(GROUP_CONCAT(TABLE_NAME ORDER BY TABLE_NAME), 256), 12) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_TYPE = 'BASE TABLE' AND LEFT(TABLE_NAME, 3) = 'mh_') AS ImprontaNomi,
 (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_TYPE = 'CHECK' AND ENFORCED = 'YES') AS RegoleCheck,
 (SELECT LEFT(SHA2(GROUP_CONCAT(CONCAT_WS('|', t.TABLE_NAME, t.CONSTRAINT_NAME, t.ENFORCED, REGEXP_REPLACE(c.CHECK_CLAUSE, '_(utf8mb4|utf8mb3|utf8|latin1)(?=[^[:alnum:]_])', '')) ORDER BY t.TABLE_NAME, t.CONSTRAINT_NAME), 256), 12) FROM information_schema.TABLE_CONSTRAINTS t JOIN information_schema.CHECK_CONSTRAINTS c ON c.CONSTRAINT_SCHEMA = t.CONSTRAINT_SCHEMA AND c.CONSTRAINT_NAME = t.CONSTRAINT_NAME WHERE t.CONSTRAINT_SCHEMA = DATABASE() AND t.CONSTRAINT_TYPE = 'CHECK') AS ImprontaCheck,
 IF(CAST(DATABASE() AS BINARY) = CAST('taikun' AS BINARY), 0, (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND REGEXP_LIKE(CONCAT(' ', ROUTINE_DEFINITION), @ks_r)) + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND REGEXP_LIKE(CONCAT(' ', ACTION_STATEMENT), @ks_r)) + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND REGEXP_LIKE(CONCAT(' ', VIEW_DEFINITION), @ks_r))) AS RiferimentiATaikun,
 (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_DEFINITION IS NULL) + (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND COALESCE(VIEW_DEFINITION, '') = '') AS DefinizioniNonLeggibili
FROM DUAL WHERE @ks_base = 1 AND @ks_priv = 4;
```

## 2. 20270102_PRODUZIONE_TRIGGER_1A_altri_database.sql

```sql
-- Toglie i tre trigger della produzione del 2010. Esito atteso: PRODUZIONE_TRIGGER_OK.
-- Cambiare solo le due righe qui sotto: nome del database del negozio e del suo utente. Su taikun si ferma apposta: li non serve.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
COMMIT;
SET SESSION TRANSACTION READ ONLY;
SET SESSION lock_wait_timeout = 10;
SET @ks_pre = 0;
SET @ks_base = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND LOWER(DATABASE()) <> 'taikun', 1, 0);
-- Senza il permesso TRIGGER i trigger non si vedono e il conteggio sarebbe un falso zero.
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = IF((SELECT COUNT(*) FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee AND PRIVILEGE_TYPE = 'TRIGGER') + (SELECT COUNT(*) FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND PRIVILEGE_TYPE = 'TRIGGER' AND DATABASE() LIKE TABLE_SCHEMA) > 0 OR (SELECT COUNT(DISTINCT TABLE_NAME) FROM information_schema.TABLE_PRIVILEGES WHERE GRANTEE = @ks_grantee AND PRIVILEGE_TYPE = 'TRIGGER' AND TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe')) = 2, 1, 0);
-- Le procedure nuove devono esserci gia: senza, l'allineamento non e arrivato.
SET @ks_nuove = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_TYPE = 'PROCEDURE' AND ROUTINE_NAME IN ('ProduzioneSalva', 'ProduzioneAnnulla'));
-- Ogni trigger delle due tabelle, e ogni trigger con quei nomi, deve essere uno dei tre conosciuti, riconosciuto dal contenuto.
SET @ks_tutti = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND (t.EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe') OR t.TRIGGER_NAME IN ('CaricaArticoloPadreProduzione', 'ScaricaArticoliDaProduzione', 'CaricaArticoliDaProduzione')));
SET @ks_noti = (SELECT COUNT(*) FROM information_schema.TRIGGERS t WHERE t.TRIGGER_SCHEMA = DATABASE() AND CONVERT(CONCAT_WS('|', t.TRIGGER_NAME, t.EVENT_OBJECT_TABLE, t.ACTION_TIMING, t.EVENT_MANIPULATION, SHA2(REGEXP_REPLACE(CONVERT(t.ACTION_STATEMENT USING utf8mb4), '[[:space:]]+', ''), 256)) USING utf8mb4) IN (
  CONVERT('CaricaArticoloPadreProduzione|produzione|AFTER|INSERT|a3d5f41757937b040ad9fd832ad42537b5163911843bd91b41168ed3b43eb5fd' USING utf8mb4),
  CONVERT('ScaricaArticoliDaProduzione|produzione_righe|BEFORE|INSERT|30b51efe9dbeb34d40d36bdf198d737aa4a81f6b991c0e445cf5ba1a1975d70d' USING utf8mb4),
  CONVERT('CaricaArticoliDaProduzione|produzione_righe|BEFORE|DELETE|8ff3599a242a37074a2bc2dbdf74900de35119914c8210ff8d80a3288078b2bb' USING utf8mb4)));
SET @ks_pre = IF(@ks_base = 1 AND @ks_priv = 1 AND @ks_nuove = 2 AND @ks_tutti = @ks_noti, 1, 0);
SELECT DATABASE() AS NomeDatabase, @ks_base AS DatabaseEUtenteOk, @ks_priv AS PermessoTriggerOk, @ks_nuove AS ProcedureNuove, @ks_tutti AS TriggerTrovati, @ks_noti AS TriggerConosciuti;
SET @ks_s = IF(@ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(@ks_pre = 1, 'DO 0', CONCAT('SELECT * FROM information_schema.', IF(@ks_base = 0, 'KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI', IF(@ks_priv = 0, 'KEEPSTORE_STOP_MANCA_PERMESSO_TRIGGER', IF(@ks_nuove <> 2, 'KEEPSTORE_STOP_MANCA_ALLINEAMENTO', 'KEEPSTORE_STOP_TRIGGER_SCONOSCIUTO')))));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP TRIGGER IF EXISTS CaricaArticoloPadreProduzione;
DROP TRIGGER IF EXISTS ScaricaArticoliDaProduzione;
DROP TRIGGER IF EXISTS CaricaArticoliDaProduzione;
SELECT IF(@ks_pre = 1 AND COUNT(*) = 0, 'PRODUZIONE_TRIGGER_OK', 'STOP: mandare a Claude questo risultato') AS Esito, COUNT(*) AS TriggerRimasti FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (EVENT_OBJECT_TABLE IN ('produzione', 'produzione_righe') OR TRIGGER_NAME IN ('CaricaArticoloPadreProduzione', 'ScaricaArticoliDaProduzione', 'CaricaArticoliDaProduzione'));
```
