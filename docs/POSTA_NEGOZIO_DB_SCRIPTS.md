# Script `POSTA-NEGOZIO-1A`: stato delle e-mail e biglietto del pannello

Task `SITE-EMAIL-PANEL-1A`. Sei colonne nuove nella tabella che esiste gia, `aziende_email_transport`. Servono al gestionale per dire se le e-mail del sito partono e per mandare al sito la password della posta senza entrare sul server. Nessun dato esistente cambia.

| Colonna | Tipo | Vuota ammessa | Significato |
| --- | --- | --- | --- |
| `LastSentAtUtc` | datetime(6) | si | Ultima email partita UTC |
| `LastFailureAtUtc` | datetime(6) | si | Ultima email non partita UTC |
| `LastFailureCode` | varchar(64) | si | Motivo ultima email non partita |
| `FailuresSinceLastSent` | int unsigned | no, vale 0 | Email non partite dopo ultima partita |
| `PanelTicketHash` | char(64) | si | Impronta biglietto del pannello |
| `PanelTicketExpiresAtUtc` | datetime(6) | si | Scadenza biglietto UTC |

**Chi e come.** Il PO, solo su `taikun`, collegato in SQLyog come `ks_taikun`, con «Halt Execution of Queries on Error» attivo. Poi il programma di allineamento porta le colonne sugli altri database. Ordine: preflight, forward, verify. Ripetibile.

**Prima o dopo il sito?** E indifferente: senza le colonne il sito spedisce come oggi e il pannello risponde «non pronto»; con le colonne e il sito vecchio non cambia nulla.

**Tornare indietro.** Se si rimette il sito di prima dopo aver salvato una password dal pannello, il sito vecchio non la riconosce e le e-mail si fermano: la password va depositata con lo strumento sul server ([ripristino](EMAIL_SITO_RIPRISTINO.md)). Il rollback qui sotto toglie solo le colonne.

**Nota.** Gli script di controllo della migrazione originale `20260920_MULTIPROVIDER_TENANT_EMAIL_TRANSPORT_1A` contano 21 colonne: dopo questo script segnalano un conflitto, atteso. Non vanno rilanciati.

## Chiamata al sito (contratto col gestionale)

`POST https://<sito>/posta-negozio.ashx`, `Content-Type: application/octet-stream`, al massimo 4096 byte ASCII, certificato valido, nessun rinvio.

- Biglietto: 32 byte casuali in 64 cifre esadecimali minuscole. In `PanelTicketHash` va SHA-256 esadecimale minuscolo di `<azione>:<biglietto>`; in `PanelTicketExpiresAtUtc` `UTC_TIMESTAMP(6)` piu 5 minuti (oltre 10 e rifiutato). Riga con `Purpose='TRANSACTIONAL'`. Le scritture del biglietto mettono `UpdatedAtUtc=UpdatedAtUtc`.
- Negozio senza riga: il gestionale la crea in bozza con `Enabled=0`, `VerificationStatus='NOT_VERIFIED'`, `CredentialReference='DA_INSERIRE'`, testi vuoti e `Port=0`.
- Corpo: `azione=verifica&biglietto=...`, `azione=prova&biglietto=...`, oppure `azione=salva&biglietto=...` seguito da `tipo`, `server`, `porta` (465 o 587), `protezione` (`IMPLICIT_TLS` o `STARTTLS`), `utente`, `password`, `mittente`, `nome`, `casella`, ognuno una volta sola, in base64url di UTF-8 senza `=`. Password da 1 a 128 byte.
- `tipo`: `ARUBA`, `GOOGLE`, `LIBERO`, `VIRGILIO`, `CUSTOM_SMTP`.
- Risposta `{"esito":"..."}`: `salvata`, `verificata`, `spedita`, `non_valido`, `non_pronto`, `solo_sito_vero`, `dati_non_validi`, `superato`, `password_rifiutata`, `posta_non_raggiungibile`, `connessione_non_sicura`, `password_da_reinserire`, `posta_spenta`, `casella_mancante`, `non_spedita`, `errore`.
- `salva` non cambia `Enabled`. Senza risposta il gestionale azzera `PanelTicketHash`: un salvataggio in ritardo non scrive piu; poi rilegge la riga.

## 20261227_POSTA_NEGOZIO_1A_preflight.sql

```sql
-- POSTA-NEGOZIO-1A (preflight, SOLA LETTURA. Esito atteso: POSTA_NEGOZIO_PREFLIGHT_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ENGINE = 'InnoDB') AS TabellaPosta_su_1, (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME IN ('LastSentAtUtc', 'LastFailureAtUtc', 'LastFailureCode', 'FailuresSinceLastSent', 'PanelTicketHash', 'PanelTicketExpiresAtUtc')) AS ColonneGiaPresenti,
       IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ENGINE = 'InnoDB') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME IN ('LastSentAtUtc', 'LastFailureAtUtc', 'LastFailureCode', 'FailuresSinceLastSent', 'PanelTicketHash', 'PanelTicketExpiresAtUtc')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ((COLUMN_NAME = 'LastSentAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureCode' AND COLUMN_TYPE = 'varchar(64)') OR (COLUMN_NAME = 'FailuresSinceLastSent' AND COLUMN_TYPE = 'int unsigned') OR (COLUMN_NAME = 'PanelTicketHash' AND COLUMN_TYPE = 'char(64)') OR (COLUMN_NAME = 'PanelTicketExpiresAtUtc' AND COLUMN_TYPE = 'datetime(6)'))), 'POSTA_NEGOZIO_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261227_POSTA_NEGOZIO_1A_forward.sql

```sql
-- POSTA-NEGOZIO-1A (forward, ripetibile. Esito atteso: POSTA_NEGOZIO_FORWARD_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ck_tabella = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ENGINE = 'InnoDB') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME IN ('LastSentAtUtc', 'LastFailureAtUtc', 'LastFailureCode', 'FailuresSinceLastSent', 'PanelTicketHash', 'PanelTicketExpiresAtUtc')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ((COLUMN_NAME = 'LastSentAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureCode' AND COLUMN_TYPE = 'varchar(64)') OR (COLUMN_NAME = 'FailuresSinceLastSent' AND COLUMN_TYPE = 'int unsigned') OR (COLUMN_NAME = 'PanelTicketHash' AND COLUMN_TYPE = 'char(64)') OR (COLUMN_NAME = 'PanelTicketExpiresAtUtc' AND COLUMN_TYPE = 'datetime(6)'))), 1, 0);

-- STEP 1 LastSentAtUtc
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_tabella = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'LastSentAtUtc') = 0, 'ALTER TABLE aziende_email_transport ADD COLUMN LastSentAtUtc datetime(6) DEFAULT NULL COMMENT ''Ultima_email_partita_UTC''', 'SELECT ''GIA_PRESENTE'' AS LastSentAtUtc'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_TABELLA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 2 LastFailureAtUtc
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_tabella = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'LastFailureAtUtc') = 0, 'ALTER TABLE aziende_email_transport ADD COLUMN LastFailureAtUtc datetime(6) DEFAULT NULL COMMENT ''Ultima_email_non_partita_UTC''', 'SELECT ''GIA_PRESENTE'' AS LastFailureAtUtc'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_TABELLA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 3 LastFailureCode
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_tabella = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'LastFailureCode') = 0, 'ALTER TABLE aziende_email_transport ADD COLUMN LastFailureCode varchar(64) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL COMMENT ''Motivo_ultima_email_non_partita''', 'SELECT ''GIA_PRESENTE'' AS LastFailureCode'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_TABELLA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 4 FailuresSinceLastSent
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_tabella = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'FailuresSinceLastSent') = 0, 'ALTER TABLE aziende_email_transport ADD COLUMN FailuresSinceLastSent int unsigned NOT NULL DEFAULT 0 COMMENT ''Email_non_partite_dopo_ultima_partita''', 'SELECT ''GIA_PRESENTE'' AS FailuresSinceLastSent'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_TABELLA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 5 PanelTicketHash
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_tabella = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'PanelTicketHash') = 0, 'ALTER TABLE aziende_email_transport ADD COLUMN PanelTicketHash char(64) CHARACTER SET ascii COLLATE ascii_bin DEFAULT NULL COMMENT ''Impronta_biglietto_del_pannello''', 'SELECT ''GIA_PRESENTE'' AS PanelTicketHash'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_TABELLA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 6 PanelTicketExpiresAtUtc
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_tabella = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'PanelTicketExpiresAtUtc') = 0, 'ALTER TABLE aziende_email_transport ADD COLUMN PanelTicketExpiresAtUtc datetime(6) DEFAULT NULL COMMENT ''Scadenza_biglietto_UTC''', 'SELECT ''GIA_PRESENTE'' AS PanelTicketExpiresAtUtc'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_TABELLA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ((COLUMN_NAME = 'LastSentAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureCode' AND COLUMN_TYPE = 'varchar(64)') OR (COLUMN_NAME = 'FailuresSinceLastSent' AND COLUMN_TYPE = 'int unsigned') OR (COLUMN_NAME = 'PanelTicketHash' AND COLUMN_TYPE = 'char(64)') OR (COLUMN_NAME = 'PanelTicketExpiresAtUtc' AND COLUMN_TYPE = 'datetime(6)'))) = 6, 'POSTA_NEGOZIO_FORWARD_OK', 'STOP: colonne mancanti') AS Esito;
SET @ks_s = NULL;
```

## 20261227_POSTA_NEGOZIO_1A_verify.sql

```sql
-- POSTA-NEGOZIO-1A (verify, SOLA LETTURA. Esito atteso: POSTA_NEGOZIO_VERIFY_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ((COLUMN_NAME = 'LastSentAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureCode' AND COLUMN_TYPE = 'varchar(64)') OR (COLUMN_NAME = 'FailuresSinceLastSent' AND COLUMN_TYPE = 'int unsigned') OR (COLUMN_NAME = 'PanelTicketHash' AND COLUMN_TYPE = 'char(64)') OR (COLUMN_NAME = 'PanelTicketExpiresAtUtc' AND COLUMN_TYPE = 'datetime(6)'))) AS ColonneNuove_su_6, (SELECT COUNT(*) FROM aziende_email_transport) AS NegoziConPosta,
       IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND ((COLUMN_NAME = 'LastSentAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureAtUtc' AND COLUMN_TYPE = 'datetime(6)') OR (COLUMN_NAME = 'LastFailureCode' AND COLUMN_TYPE = 'varchar(64)') OR (COLUMN_NAME = 'FailuresSinceLastSent' AND COLUMN_TYPE = 'int unsigned') OR (COLUMN_NAME = 'PanelTicketHash' AND COLUMN_TYPE = 'char(64)') OR (COLUMN_NAME = 'PanelTicketExpiresAtUtc' AND COLUMN_TYPE = 'datetime(6)'))) = 6, 'POSTA_NEGOZIO_VERIFY_OK', 'STOP: colonne mancanti o diverse') AS Esito;
SET @ks_s = NULL;
```

## 20261227_POSTA_NEGOZIO_1A_rollback.sql

```sql
-- POSTA-NEGOZIO-1A (rollback: toglie le sei colonne. Esito atteso: POSTA_NEGOZIO_ROLLBACK_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- CONFERMA: per tornare indietro scrivere SI al posto di NO.
SET @ks_conferma = 'NO';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'LastSentAtUtc') = 1, 'ALTER TABLE aziende_email_transport DROP COLUMN LastSentAtUtc', 'SELECT ''GIA_ASSENTE'' AS LastSentAtUtc'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'LastFailureAtUtc') = 1, 'ALTER TABLE aziende_email_transport DROP COLUMN LastFailureAtUtc', 'SELECT ''GIA_ASSENTE'' AS LastFailureAtUtc'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'LastFailureCode') = 1, 'ALTER TABLE aziende_email_transport DROP COLUMN LastFailureCode', 'SELECT ''GIA_ASSENTE'' AS LastFailureCode'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'FailuresSinceLastSent') = 1, 'ALTER TABLE aziende_email_transport DROP COLUMN FailuresSinceLastSent', 'SELECT ''GIA_ASSENTE'' AS FailuresSinceLastSent'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'PanelTicketHash') = 1, 'ALTER TABLE aziende_email_transport DROP COLUMN PanelTicketHash', 'SELECT ''GIA_ASSENTE'' AS PanelTicketHash'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME = 'PanelTicketExpiresAtUtc') = 1, 'ALTER TABLE aziende_email_transport DROP COLUMN PanelTicketExpiresAtUtc', 'SELECT ''GIA_ASSENTE'' AS PanelTicketExpiresAtUtc'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_POSTA_NEGOZIO_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_email_transport' AND COLUMN_NAME IN ('LastSentAtUtc', 'LastFailureAtUtc', 'LastFailureCode', 'FailuresSinceLastSent', 'PanelTicketHash', 'PanelTicketExpiresAtUtc')) = 0, 'POSTA_NEGOZIO_ROLLBACK_OK', 'STOP: colonne ancora presenti') AS Esito;
SET @ks_s = NULL;
```
