# Script `SITE-ACCESS-HISTORY-1A`: storico di iscrizioni, accessi e ordini con l'indirizzo IP

Si riusa la tabella `log`, che esiste gia ed era vuota e non usata. Nessuna tabella nuova, nessun dato esistente cambia.

| Colonna | Tipo | Vuota ammessa | Valore di serie | Significato |
| --- | --- | --- | --- | --- |
| `Ip` | varchar(45), prima 15 | si | vuota | Indirizzo di chi si collega, intero o vuoto, mai tagliato |
| `Porta` | int | si | vuota | Porta di connessione: serve all'operatore telefonico quando piu clienti condividono lo stesso indirizzo |
| `AziendeId` | int | si | vuota | Negozio |
| `LoginId` | int | si | vuota | Accesso (`login.id`) |
| `UtentiId` | int | si | vuota | Cliente (`utenti.Id`) |
| `DocumentiId` | int | si | vuota | Ordine o preventivo (`documenti.id`) |

Indici: cliente e data, indirizzo e data, documento, accesso e data, negozio e data (`IX_log_AziendeId_DataOra`, per l'elenco degli ultimi accessi di un negozio).

Valori di `Evento`: `Iscrizione`, `Accesso`, `Accesso automatico` (dispositivo ricordato), `Ordine`, `Preventivo`, `Pagamento con carta avviato` (carta pagata prima: l'ordine nasce dopo, con la risposta della banca). Nelle righe scritte dal sito `UserName` resta vuota.

**Righe scritte dal gestionale (decisione del PO, 31/12/2026).** Le azioni fatte da un operatore sugli accessi dei clienti si scrivono nella stessa tabella, una riga per ogni cosa davvero cambiata a un cliente (un'approvazione che cambia anche il listino scrive due righe, con la stessa ora). Valori di `Evento`: `Approvato dal gestionale`, `Rifiutato dal gestionale`, `Bloccato dal gestionale`, `Riattivato dal gestionale`, `Listino cambiato dal gestionale`, `Negozio cambiato dal gestionale`, `Ordini tolti dal gestionale` (al cliente si toglie il permesso di ordinare: non e `Bloccato`, perche entra ancora nel sito), `Ordini ridati dal gestionale` (il permesso torna), `Password provvisoria creata`. Nessun nome inizia con `Accesso`: quei nomi restano agli accessi veri del cliente. I nomi sono fissi e stanno nei 50 caratteri della colonna.

| Colonna | Che cosa ci va nelle righe del gestionale |
| --- | --- |
| `UserName` | Nome dell'operatore che ha fatto l'azione, tagliato a 50 caratteri |
| `AziendeId`, `UtentiId` | Negozio e cliente toccati; vuote (NULL) tutte e due se l'accesso non ha una scheda cliente, mai 0 |
| `LoginId` | Accesso toccato; vuota (NULL) se non si conosce, mai 0. Obbligatoria quando manca la scheda cliente: senza cliente e senza accesso la riga non si ritrova piu |
| `Ip`, `Porta`, `DocumentiId` | Vuote (NULL) |
| `DataOra` | Ora del database |

Se le colonne non ci sono ancora il gestionale salta la scrittura e l'azione riesce lo stesso. La password, anche provvisoria, non si scrive mai.

**Chi e come.** Il PO, solo su `taikun`, collegato in SQLyog come `ks_taikun`, con «Halt Execution of Queries on Error» attivo. Ordine: preflight, forward, verify. Poi il programma di allineamento. Ripetibile.

**Ordine di rilascio.** Prima lo script, poi il sito. Senza le colonne il sito lavora come prima e non scrive lo storico.

**Durata.** Le righe non si cancellano mai (decisione del PO, 28/12/2026). All'account del sito basta INSERT su `log`.

**Ritorno indietro.** Basta rimettere il sito di prima: le colonne in piu non danno fastidio. Il rollback serve solo a tabella vuota: dalla prima riga scritta si rifiuta, perche le righe non si cancellano. Si esegue solo dopo aver rimesso il sito di prima e con i gestionali chiusi: una riga scritta fra il conteggio e la cancellazione delle colonne andrebbe persa. Se il conteggio non riesce, lo script si ferma.

## 20261228_SITE_ACCESS_HISTORY_1A_preflight.sql

```sql
-- SITE-ACCESS-HISTORY-1A (preflight, SOLA LETTURA. Esito atteso: DatabaseEAccountOk = 1 e ACCESSI_PREFLIGHT_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip') AS LunghezzaIp, (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId')) AS ColonneGiaPresenti_su_5, (SELECT COUNT(*) FROM `log`) AS Righe;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS c INNER JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'log' AND t.ENGINE = 'InnoDB' AND c.COLUMN_NAME IN ('ID', 'DataOra', 'Ip', 'Evento')) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES'), 'ACCESSI_PREFLIGHT_OK', 'ACCESSI_PREFLIGHT_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL;
```

## 20261228_SITE_ACCESS_HISTORY_1A_forward.sql

```sql
-- SITE-ACCESS-HISTORY-1A (forward, ripetibile. Esito atteso: DatabaseEAccountOk = 1 e ACCESSI_FORWARD_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET SESSION group_concat_max_len = 8192;
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.COLUMNS c INNER JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'log' AND t.ENGINE = 'InnoDB' AND c.COLUMN_NAME IN ('ID', 'DataOra', 'Ip', 'Evento')) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES'), 'SELECT ''TABELLA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TABELLA_LOG_NON_PREVISTA');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_parti = CONCAT_WS(', ',
  IF((SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip') < 45, (SELECT CONCAT('MODIFY COLUMN Ip varchar(45) CHARACTER SET ', CHARACTER_SET_NAME, ' COLLATE ', COLLATION_NAME, ' DEFAULT NULL') FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip'), NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Porta') = 0, 'ADD COLUMN Porta int DEFAULT NULL', NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'AziendeId') = 0, 'ADD COLUMN AziendeId int DEFAULT NULL', NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'LoginId') = 0, 'ADD COLUMN LoginId int DEFAULT NULL', NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'UtentiId') = 0, 'ADD COLUMN UtentiId int DEFAULT NULL', NULL),
  IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'DocumentiId') = 0, 'ADD COLUMN DocumentiId int DEFAULT NULL', NULL),
  IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_UtentiId_DataOra') = 0, 'ADD INDEX IX_log_UtentiId_DataOra (UtentiId, DataOra)', NULL),
  IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_Ip_DataOra') = 0, 'ADD INDEX IX_log_Ip_DataOra (Ip, DataOra)', NULL),
  IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_DocumentiId') = 0, 'ADD INDEX IX_log_DocumentiId (DocumentiId)', NULL),
  IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_LoginId_DataOra') = 0, 'ADD INDEX IX_log_LoginId_DataOra (LoginId, DataOra)', NULL),
  IF((SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_AziendeId_DataOra') = 0, 'ADD INDEX IX_log_AziendeId_DataOra (AziendeId, DataOra)', NULL));
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS c INNER JOIN information_schema.TABLES t ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME WHERE c.TABLE_SCHEMA = DATABASE() AND c.TABLE_NAME = 'log' AND t.ENGINE = 'InnoDB' AND c.COLUMN_NAME IN ('ID', 'DataOra', 'Ip', 'Evento')) = 4 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES'), IF(@ks_parti = '', 'SELECT ''NIENTE_DA_FARE'' AS Passo', CONCAT('ALTER TABLE `log` ', @ks_parti)), 'SELECT * FROM information_schema.KEEPSTORE_STOP_TABELLA_LOG_NON_PREVISTA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip') >= 45 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES') = 5 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_UtentiId_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_Ip_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_DocumentiId') = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_LoginId_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_AziendeId_DataOra' AND ((SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'AziendeId') OR (SEQ_IN_INDEX = 2 AND COLUMN_NAME = 'DataOra'))) = 2, 'ACCESSI_FORWARD_OK', 'ACCESSI_FORWARD_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL, @ks_parti = NULL;
```

## 20261228_SITE_ACCESS_HISTORY_1A_verify.sql

```sql
-- SITE-ACCESS-HISTORY-1A (verify, SOLA LETTURA. Esito atteso: DatabaseEAccountOk = 1 e ACCESSI_VERIFY_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip') AS LunghezzaIp_almeno_45, (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES') AS Colonne_su_5, (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_UtentiId_DataOra') AS IX_log_UtentiId_DataOra, (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_Ip_DataOra') AS IX_log_Ip_DataOra, (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_DocumentiId') AS IX_log_DocumentiId, (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_LoginId_DataOra') AS IX_log_LoginId_DataOra, (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_AziendeId_DataOra' AND ((SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'AziendeId') OR (SEQ_IN_INDEX = 2 AND COLUMN_NAME = 'DataOra'))) AS IX_log_AziendeId_DataOra_su_2;
SELECT IF((SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip') >= 45 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES') = 5 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_UtentiId_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_Ip_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_DocumentiId') = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_LoginId_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_AziendeId_DataOra' AND ((SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'AziendeId') OR (SEQ_IN_INDEX = 2 AND COLUMN_NAME = 'DataOra'))) = 2, 'ACCESSI_VERIFY_OK', 'ACCESSI_VERIFY_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL;
```

## 20261228_SITE_ACCESS_HISTORY_1A_rollback.sql

```sql
-- SITE-ACCESS-HISTORY-1A (rollback, solo a tabella vuota: con lo storico dentro si ferma. Esito atteso: DatabaseEAccountOk = 1 e ACCESSI_ROLLBACK_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_righe = NULL;
SET @ks_righe = (SELECT COUNT(*) FROM `log`);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT CHARACTER_MAXIMUM_LENGTH FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME = 'Ip') >= 45 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'YES') = 5 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_UtentiId_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_Ip_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_DocumentiId') = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_LoginId_DataOra') = 2 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND INDEX_NAME = 'IX_log_AziendeId_DataOra' AND ((SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'AziendeId') OR (SEQ_IN_INDEX = 2 AND COLUMN_NAME = 'DataOra'))) = 2, IF(@ks_righe = 0, 'ALTER TABLE `log` DROP INDEX IX_log_UtentiId_DataOra, DROP INDEX IX_log_Ip_DataOra, DROP INDEX IX_log_DocumentiId, DROP INDEX IX_log_LoginId_DataOra, DROP INDEX IX_log_AziendeId_DataOra, DROP COLUMN Porta, DROP COLUMN AziendeId, DROP COLUMN LoginId, DROP COLUMN UtentiId, DROP COLUMN DocumentiId', 'SELECT * FROM information_schema.KEEPSTORE_STOP_STORICO_PRESENTE'), 'SELECT ''NIENTE_DA_FARE'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'log' AND COLUMN_NAME IN ('Porta', 'AziendeId', 'LoginId', 'UtentiId', 'DocumentiId')) = 0, 'ACCESSI_ROLLBACK_OK', 'ACCESSI_ROLLBACK_DA_VERIFICARE') AS Esito;
SET @ks_s = NULL, @ks_righe = NULL;
```
