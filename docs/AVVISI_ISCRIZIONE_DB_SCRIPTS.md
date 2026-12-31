# Script `SITE-SIGNUP-NOTICES-1A`: e-mail di avviso per le iscrizioni

Tre colonne nella tabella `aziende_ecommerce`, una riga per negozio. Nessuna tabella nuova, nessuna scelta cambia: tutto nasce spento.

| Colonna | Tipo | Vuota ammessa | Valore di serie | Significato |
| --- | --- | --- | --- | --- |
| `AvvisoIscrizione` | tinyint | no | 0 | Quando il sito avvisa il negozio: 0 mai, 1 chi va approvato, 2 aziende ed enti, 3 tutti |
| `AvvisoIscrizioneEmail` | varchar(100) | si | vuota | Indirizzo che riceve gli avvisi. Vuota = casella del negozio della pagina E-mail |
| `AvvisoApprovazione` | tinyint(1) | no | 0 | 1 = nella finestra «Approva» la casella «Avvisa il cliente per e-mail» e gia accesa |

**Chi e come.** Il PO, solo su `taikun`, collegato in SQLyog come `ks_taikun`, con «Halt Execution of Queries on Error» attivo. Ordine: preflight, forward, verify. Poi il programma di allineamento. Ripetibile. Serve la tabella del Pannello del sito ([script](PANNELLO_SITO_DB_SCRIPTS.md)).

**Ordine di rilascio.** Prima lo script, poi il sito, poi il gestionale. Un ordine diverso non fa danni: senza le colonne il sito e il gestionale lavorano come prima e il riquadro «Avvisi» resta spento.

**Copia nascosta.** Con `AvvisoIscrizione` = 0 il negozio continua a ricevere, com'e oggi, la copia nascosta della conferma che va al cliente. Quando l'avviso parte, quella copia non serve e non parte.

**Ritorno indietro.** Basta rimettere le scelte a 0. Il rollback toglie le colonne solo se nessun negozio ha fatto una scelta. Si esegue solo dopo aver rimesso il sito e il gestionale di prima e con i gestionali chiusi: una scelta salvata fra il conteggio e la cancellazione delle colonne andrebbe persa. Se il conteggio non riesce, lo script si ferma.

Prova: `Tools/Test-SignupNotices.ps1` (MySQL privato e temporaneo, mai il LAB condiviso).

## 20261228_SITE_SIGNUP_NOTICES_1A_preflight.sql

```sql
-- SITE-SIGNUP-NOTICES-1A (preflight, SOLA LETTURA. Esito atteso: DatabaseEAccountOk = 1 e AVVISI_PREFLIGHT_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('AvvisoIscrizione', 'AvvisoIscrizioneEmail', 'AvvisoApprovazione')) AS ColonneGiaPresenti_su_3, (SELECT COUNT(*) FROM aziende_ecommerce) AS Negozi;
SELECT IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'AziendeId' AND SEQ_IN_INDEX = 1) >= 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('AvvisoIscrizione', 'AvvisoIscrizioneEmail', 'AvvisoApprovazione')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))), 'AVVISI_PREFLIGHT_OK', 'AVVISI_PREFLIGHT_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL;
```

## 20261228_SITE_SIGNUP_NOTICES_1A_forward.sql

```sql
-- SITE-SIGNUP-NOTICES-1A (forward, ripetibile. Esito atteso: DatabaseEAccountOk = 1 e AVVISI_FORWARD_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_parti = CONCAT_WS(', ',
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AvvisoIscrizione') = 0, 'ADD COLUMN AvvisoIscrizione tinyint NOT NULL DEFAULT 0 COMMENT ''avviso al negozio: 0 nessuno, 1 chi va approvato, 2 aziende ed enti, 3 tutti''', NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AvvisoIscrizioneEmail') = 0, 'ADD COLUMN AvvisoIscrizioneEmail varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci DEFAULT NULL COMMENT ''indirizzo che riceve gli avvisi, vuoto = casella del negozio''', NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME = 'AvvisoApprovazione') = 0, 'ADD COLUMN AvvisoApprovazione tinyint(1) NOT NULL DEFAULT 0 COMMENT ''1 il gestionale propone la e-mail al cliente approvato''', NULL));
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'AziendeId' AND SEQ_IN_INDEX = 1) >= 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('AvvisoIscrizione', 'AvvisoIscrizioneEmail', 'AvvisoApprovazione')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))), IF(@ks_parti = '', 'SELECT ''NIENTE_DA_FARE'' AS Passo', CONCAT('ALTER TABLE aziende_ecommerce ', @ks_parti)), 'SELECT * FROM information_schema.KEEPSTORE_STOP_TABELLA_NON_PREVISTA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))) = 3, 'AVVISI_FORWARD_OK', 'AVVISI_FORWARD_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL, @ks_parti = NULL;
```

## 20261228_SITE_SIGNUP_NOTICES_1A_verify.sql

```sql
-- SITE-SIGNUP-NOTICES-1A (verify, SOLA LETTURA. Esito atteso: DatabaseEAccountOk = 1 e AVVISI_VERIFY_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))) AS ColonneGiuste_su_3;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))) = 3, 'AVVISI_VERIFY_OK', 'AVVISI_VERIFY_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL;
```

## 20261228_SITE_SIGNUP_NOTICES_1A_rollback.sql

```sql
-- SITE-SIGNUP-NOTICES-1A (rollback, solo se nessun negozio ha fatto una scelta. Esito atteso: DatabaseEAccountOk = 1 e AVVISI_ROLLBACK_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_scelte = NULL;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))) = 3, 'SELECT COUNT(*) INTO @ks_scelte FROM aziende_ecommerce WHERE AvvisoIscrizione <> 0 OR AvvisoApprovazione <> 0 OR COALESCE(AvvisoIscrizioneEmail, '''') <> ''''', 'SELECT ''NIENTE_DA_CONTARE'' AS Passo');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND ((COLUMN_NAME = 'AvvisoIscrizione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO') OR (COLUMN_NAME = 'AvvisoIscrizioneEmail' AND DATA_TYPE = 'varchar' AND CHARACTER_MAXIMUM_LENGTH = 100 AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'AvvisoApprovazione' AND DATA_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'))) = 3, IF(@ks_scelte = 0, 'ALTER TABLE aziende_ecommerce DROP COLUMN AvvisoIscrizione, DROP COLUMN AvvisoIscrizioneEmail, DROP COLUMN AvvisoApprovazione', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SCELTE_PRESENTI'), 'SELECT ''NIENTE_DA_FARE'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('AvvisoIscrizione', 'AvvisoIscrizioneEmail', 'AvvisoApprovazione')) = 0, 'AVVISI_ROLLBACK_OK', 'AVVISI_ROLLBACK_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL, @ks_scelte = NULL;
```
