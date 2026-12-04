# Script `TIKTOK-PIXEL-1A`: codice del pixel di TikTok per azienda

Task `TIKTOK-PIXEL-1A` (coda del PO del 03/12/2026, punto 11). Il pixel di TikTok funziona come quello di Meta (guida [TIKTOK_PIXEL](TIKTOK_PIXEL.md)) e ha bisogno del **codice del pixel per ogni azienda**. Il codice sta in una tabella nuova, `aziende_tiktok_pixel`, e **non** in `aziende`: il gestionale salva le aziende passando tutte le colonne per posizione (`frmAzienda` con `ModAziende`: 106 colonne, poi l'id), quindi una colonna nuova in `aziende` romperebbe quel salvataggio o scriverebbe sull'azienda sbagliata.

**Controllo automatico di database e utente.** Ogni blocco ha in testa `@ks_database_atteso = 'taikun'` e `@ks_account_atteso = 'ks_taikun'` e si ferma con l'errore `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI` se il database scelto o l'utente collegato sono diversi (confronto esatto). Ogni istruzione che scrive ripete il controllo nel momento in cui parte. In SQLyog bisogna aprire la connessione con l'utente `ks_taikun` e attivare «Halt Execution of Queries on Error»; dopo uno STOP chiudere la connessione prima di rilanciare.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato come **`ks_taikun`**, mai come `ADMINROOT`. Gli altri database li allinea Enzo con il suo programma (crea la tabella); il codice del pixel di ogni azienda si scrive con lo script `imposta`. **Ordine:** preflight (sola lettura) -> forward -> imposta (una volta per azienda) -> verify. Ritorno indietro: rollback (chiede una conferma). Finche la tabella o la riga non ci sono, il pixel di TikTok resta spento per quell'azienda: nessun errore nel sito.

**Il codice del pixel** non e un segreto (finisce nel codice della pagina), ma va copiato esatto da TikTok Events Manager: solo lettere maiuscole e cifre, da 16 a 32 caratteri (gli esempi ufficiali ne hanno 20). Un codice di formato diverso viene rifiutato dallo script e dal sito.

## 20261204_TIKTOK_PIXEL_1A_preflight.sql

```sql
-- TIKTOK-PIXEL-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e TIKTOK_PIXEL_PREFLIGHT_OK. Se compare l'errore KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI: fermarsi.
-- Serve MySQL 8.0.19 o successivo (controlli CHECK e REGEXP_LIKE).

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_aziende = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende' AND COLUMN_NAME = 'id' AND DATA_TYPE = 'int') = 1, 1, 0);
SELECT (SELECT COUNT(*) FROM aziende) AS Aziende,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel') AS TabellaGiaPresente,
       @ks_ck_version AS VersioneOk, @ks_ck_aziende AS TabellaAziendeOk,
       IF(@ks_ck_version = 1 AND @ks_ck_aziende = 1, 'TIKTOK_PIXEL_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261204_TIKTOK_PIXEL_1A_forward.sql

```sql
-- TIKTOK-PIXEL-1A (forward). Nessuna istruzione USE; un solo testo per ogni database; nessuna routine, nessun DEFINER. La tabella aziende NON cambia.
-- Crea la tabella aziende_tiktok_pixel (se manca): una riga per azienda con il codice del pixel. Ripetibile. Esito atteso: TIKTOK_PIXEL_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_aziende = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende' AND COLUMN_NAME = 'id' AND DATA_TYPE = 'int') = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_version = 1 AND @ks_ck_aziende = 1, 'CREATE TABLE IF NOT EXISTS aziende_tiktok_pixel (AziendeId int NOT NULL COMMENT ''Id_azienda'', PixelId varchar(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT '''' COMMENT ''Codice_pixel_TikTok'', DataModifica timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP COMMENT ''Ultima_modifica'', PRIMARY KEY (AziendeId), CONSTRAINT ck_aziende_tiktok_pixel_formato CHECK (REGEXP_LIKE(PixelId, ''^([A-Z0-9]{16,32})?$'', ''c''))) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = ''Pixel_TikTok_per_azienda''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TIKTOK_PIXEL_PRECONDITION'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel') = 1, 'TIKTOK_PIXEL_FORWARD_OK', 'STOP: tabella assente') AS Esito;
SET @ks_s = NULL;
```

## 20261204_TIKTOK_PIXEL_1A_imposta.sql

```sql
-- TIKTOK-PIXEL-1A (imposta il codice del pixel di UNA azienda). Scrivere il numero (id) dell'azienda in @ks_azienda e il codice in @ks_pixel
-- (copiato da TikTok Events Manager: solo maiuscole e cifre, da 16 a 32 caratteri). @ks_pixel = '' spegne TikTok per quell'azienda.
-- Senza azienda esistente, con un codice di formato diverso o senza la tabella lo script si ferma. Esito atteso: TIKTOK_PIXEL_IMPOSTA_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_azienda = NULL;  -- numero (id) dell'azienda in aziende, per esempio SET @ks_azienda = 1;
SET @ks_pixel = NULL;    -- codice del pixel, per esempio SET @ks_pixel = 'ABCDEFGHIJ0123456789';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ck_table = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel') = 1, 1, 0);
SET @ks_ck_input = IF(@ks_azienda IS NOT NULL AND @ks_pixel IS NOT NULL AND (SELECT COUNT(*) FROM aziende WHERE id = @ks_azienda) >= 1 AND REGEXP_LIKE(@ks_pixel, '^([A-Z0-9]{16,32})?$', 'c'), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_table = 1 AND @ks_ck_input = 1, CONCAT('INSERT INTO aziende_tiktok_pixel (AziendeId, PixelId) VALUES (', CAST(@ks_azienda AS SIGNED), ', ''', @ks_pixel, ''') AS nuovo ON DUPLICATE KEY UPDATE PixelId = nuovo.PixelId'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_TIKTOK_PIXEL_AZIENDA_O_CODICE_NON_VALIDI'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM aziende_tiktok_pixel WHERE AziendeId = @ks_azienda AND CAST(PixelId AS BINARY) = CAST(@ks_pixel AS BINARY)) = 1, 'TIKTOK_PIXEL_IMPOSTA_OK', 'STOP: codice non scritto') AS Esito, @ks_azienda AS Azienda, CHAR_LENGTH(@ks_pixel) AS LunghezzaCodice;
SET @ks_s = NULL;
```

## 20261204_TIKTOK_PIXEL_1A_verify.sql

```sql
-- TIKTOK-PIXEL-1A (verify, SOLA LETTURA). Esito atteso: TIKTOK_PIXEL_VERIFY_OK, con il numero di aziende che hanno un codice.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel') AS Tabella_su_1,
       (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel' AND COLUMN_NAME = 'PixelId' AND COLUMN_TYPE = 'varchar(32)' AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_bin' AND IS_NULLABLE = 'NO') AS ColonnaCodice_su_1,
       (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel' AND INDEX_NAME = 'PRIMARY' AND COLUMN_NAME = 'AziendeId') AS ChiavePrimaria_su_1,
       (SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'ck_aziende_tiktok_pixel_formato') AS Controllo_su_1;
SELECT IF((SELECT COUNT(*) FROM aziende_tiktok_pixel WHERE NOT REGEXP_LIKE(PixelId, '^([A-Z0-9]{16,32})?$', 'c')) = 0, 'TIKTOK_PIXEL_VERIFY_OK', 'STOP: codici non validi') AS Esito,
       (SELECT COUNT(*) FROM aziende_tiktok_pixel WHERE PixelId <> '') AS AziendeConCodice,
       (SELECT COUNT(*) FROM aziende_tiktok_pixel p LEFT JOIN aziende a ON a.id = p.AziendeId WHERE a.id IS NULL) AS RigheSenzaAzienda;
SET @ks_s = NULL;
```

## 20261204_TIKTOK_PIXEL_1A_rollback.sql

```sql
-- TIKTOK-PIXEL-1A (rollback). Cancella la tabella e quindi i codici: il pixel di TikTok si spegne per tutte le aziende del database.
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmDropTikTokPixel = 1; la conferma si consuma subito (vale una volta sola).

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmDropTikTokPixel, 0);
SET @KeepStoreConfirmDropTikTokPixel = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1, 'DROP TABLE IF EXISTS aziende_tiktok_pixel', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TIKTOK_PIXEL_NOT_CONFIRMED'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_conferma = NULL;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_tiktok_pixel') = 0, 'TIKTOK_PIXEL_ROLLBACK_OK', 'STOP: tabella ancora presente') AS Esito;
SET @ks_s = NULL;
```

## Per Enzo

- Il programma di allineamento crea la tabella `aziende_tiktok_pixel` negli altri database (nessun cambio ad `aziende`, a `ModAziende` o a `frmAzienda`).
- Campi: `AziendeId` int, chiave primaria, id dell'azienda in `aziende`; `PixelId` varchar(32) ascii, non NULL, predefinito stringa vuota, codice del pixel di TikTok (solo `A-Z` e `0-9`, da 16 a 32 caratteri, oppure vuoto = spento); `DataModifica` timestamp, non NULL, ultima modifica.
- Proposta (non fatta): un campo «Pixel TikTok» nella maschera dell'azienda che scrive in questa tabella, con lo stesso controllo del formato.
