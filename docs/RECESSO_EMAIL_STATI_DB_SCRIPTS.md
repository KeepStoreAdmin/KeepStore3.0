# Script `ORDER-WITHDRAWAL-STATE-EMAIL-1A`: e-mail al cliente per pacco arrivato e rimborso

Quattro colonne nuove in coda alla tabella `recessi`, che esiste gia. Nessun dato cambia: i resi gia presenti restano «non prevista» e non parte nessuna e-mail da sola.

| Colonna | Tipo | Vuota ammessa | Valore di serie | Significato |
| --- | --- | --- | --- | --- |
| `ArrivoEmailStato` | tinyint | no | 3 | E-mail «pacco arrivato»: 0 da inviare, 1 inviata, 2 non partita, 3 non prevista, 4 in corso o non confermata |
| `ArrivoEmailData` | datetime | si | vuota | Ultimo invio, ora UTC |
| `RimborsoEmailStato` | tinyint | no | 3 | E-mail «rimborso», stessi valori |
| `RimborsoEmailData` | datetime | si | vuota | Ultimo invio, ora UTC |

**Chi e come.** Il PO, solo su `taikun`, collegato in SQLyog come `ks_taikun`, con «Halt Execution of Queries on Error» attivo. Ordine: preflight, forward, verify. Poi il programma di allineamento porta le colonne sugli altri database. Ripetibile.

**Ordine di rilascio.** Script, sito, gestionale. Senza le colonne sito e gestionale lavorano come prima; con le colonne e un gestionale vecchio non parte niente.

## Chiamata al sito (contratto col gestionale)

`POST https://<sito>/posta-recessi.ashx`, corpo = il solo numero del reso (13 caratteri ASCII, per esempio `R-ABCDE-FGH23`), certificato valido, nessun rinvio, nessun parametro nell'indirizzo.

- Prima della chiamata il gestionale scrive 0 nella colonna del passo, nella stessa transazione del salvataggio. Una chiamata spedisce al massimo un'e-mail; il rimborso passa prima dell'arrivo.
- Il sito spedisce solo se il passo e ancora quello (arrivo: `StatoId` 2; rimborso: `StatoId` 3 o 4, `DataRimborso` presente, esito vuoto o rimborso). Mai per i resi al banco. Un modulo inviato senza accesso deve avere un ordine collegato con la stessa e-mail.
- Risposta `{"esito":"..."}`: `inviata`, `non_partita`, `incerta`, `niente`, `solo_sito_vero`, `non_pronto`, `errore`. Senza risposta si rilegge la riga.
- Il sito non ritenta mai da solo. Per rispedire il gestionale rimette 0: da 2 subito, da 4 solo dopo 5 minuti e con la conferma dell'operatore.

## 20261228_ORDER_WITHDRAWAL_STATE_EMAIL_1A_preflight.sql

```sql
-- ORDER-WITHDRAWAL-STATE-EMAIL-1A (preflight, SOLA LETTURA. Esito atteso: DatabaseEAccountOk = 1 e RECESSO_EMAIL_PREFLIGHT_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ENGINE = 'InnoDB') AS TabellaRecessi_su_1, (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME IN ('ArrivoEmailStato', 'ArrivoEmailData', 'RimborsoEmailStato', 'RimborsoEmailData')) AS ColonneGiaPresenti,
       IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ENGINE = 'InnoDB') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME IN ('ArrivoEmailStato', 'ArrivoEmailData', 'RimborsoEmailStato', 'RimborsoEmailData')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ((COLUMN_NAME = 'ArrivoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'ArrivoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'RimborsoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'RimborsoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'))), 'RECESSO_EMAIL_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261228_ORDER_WITHDRAWAL_STATE_EMAIL_1A_forward.sql

```sql
-- ORDER-WITHDRAWAL-STATE-EMAIL-1A (forward, ripetibile. Esito atteso: DatabaseEAccountOk = 1 e RECESSO_EMAIL_FORWARD_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_ck = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ENGINE = 'InnoDB') = 1 AND (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME IN ('ArrivoEmailStato', 'ArrivoEmailData', 'RimborsoEmailStato', 'RimborsoEmailData')) = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ((COLUMN_NAME = 'ArrivoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'ArrivoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'RimborsoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'RimborsoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'))), 1, 0);

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'ArrivoEmailStato') = 0, 'ALTER TABLE recessi ADD COLUMN ArrivoEmailStato TINYINT NOT NULL DEFAULT 3 COMMENT ''Email pacco arrivato, 0 da inviare, 1 inviata, 2 non partita, 3 non prevista, 4 in corso o non confermata''', 'SELECT ''GIA_PRESENTE'' AS ArrivoEmailStato'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_RECESSI_DIVERSA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'ArrivoEmailData') = 0, 'ALTER TABLE recessi ADD COLUMN ArrivoEmailData DATETIME NULL DEFAULT NULL COMMENT ''Ultimo invio UTC della email pacco arrivato''', 'SELECT ''GIA_PRESENTE'' AS ArrivoEmailData'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_RECESSI_DIVERSA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'RimborsoEmailStato') = 0, 'ALTER TABLE recessi ADD COLUMN RimborsoEmailStato TINYINT NOT NULL DEFAULT 3 COMMENT ''Email rimborso, 0 da inviare, 1 inviata, 2 non partita, 3 non prevista, 4 in corso o non confermata''', 'SELECT ''GIA_PRESENTE'' AS RimborsoEmailStato'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_RECESSI_DIVERSA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck = 1, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'RimborsoEmailData') = 0, 'ALTER TABLE recessi ADD COLUMN RimborsoEmailData DATETIME NULL DEFAULT NULL COMMENT ''Ultimo invio UTC della email rimborso''', 'SELECT ''GIA_PRESENTE'' AS RimborsoEmailData'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_RECESSI_DIVERSA'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ((COLUMN_NAME = 'ArrivoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'ArrivoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'RimborsoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'RimborsoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'))) = 4, 'RECESSO_EMAIL_FORWARD_OK', 'STOP: colonne mancanti') AS Esito;
SET @ks_s = NULL, @ks_ck = NULL;
```

## 20261228_ORDER_WITHDRAWAL_STATE_EMAIL_1A_verify.sql

```sql
-- ORDER-WITHDRAWAL-STATE-EMAIL-1A (verify, SOLA LETTURA. Esito atteso: DatabaseEAccountOk = 1 e RECESSO_EMAIL_VERIFY_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ((COLUMN_NAME = 'ArrivoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'ArrivoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'RimborsoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'RimborsoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'))) AS ColonneNuove_su_4, IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND ((COLUMN_NAME = 'ArrivoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'ArrivoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES') OR (COLUMN_NAME = 'RimborsoEmailStato' AND COLUMN_TYPE IN ('tinyint', 'tinyint(4)') AND IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = '3') OR (COLUMN_NAME = 'RimborsoEmailData' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'))) = 4, 'RECESSO_EMAIL_VERIFY_OK', 'STOP: colonne mancanti o diverse') AS Esito;
SET @ks_s = NULL;
```

## 20261228_ORDER_WITHDRAWAL_STATE_EMAIL_1A_rollback.sql

```sql
-- ORDER-WITHDRAWAL-STATE-EMAIL-1A (rollback: toglie le quattro colonne e con loro la memoria delle e-mail inviate; i resi restano. Esito atteso: DatabaseEAccountOk = 1 e RECESSO_EMAIL_ROLLBACK_OK). Nessuna istruzione USE: il database si sceglie nello strumento.
-- PARAMETRI: solo database taikun, collegati in SQLyog con l'utente ks_taikun (mai ADMINROOT). Lo script si ferma se uno dei due e diverso.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- CONFERMA: per tornare indietro scrivere SI al posto di NO.
SET @ks_conferma = 'NO';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'ArrivoEmailStato') = 1, 'ALTER TABLE recessi DROP COLUMN ArrivoEmailStato', 'SELECT ''GIA_ASSENTE'' AS ArrivoEmailStato'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'ArrivoEmailData') = 1, 'ALTER TABLE recessi DROP COLUMN ArrivoEmailData', 'SELECT ''GIA_ASSENTE'' AS ArrivoEmailData'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'RimborsoEmailStato') = 1, 'ALTER TABLE recessi DROP COLUMN RimborsoEmailStato', 'SELECT ''GIA_ASSENTE'' AS RimborsoEmailStato'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 'SI', IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME = 'RimborsoEmailData') = 1, 'ALTER TABLE recessi DROP COLUMN RimborsoEmailData', 'SELECT ''GIA_ASSENTE'' AS RimborsoEmailData'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi' AND COLUMN_NAME IN ('ArrivoEmailStato', 'ArrivoEmailData', 'RimborsoEmailStato', 'RimborsoEmailData')) = 0, 'RECESSO_EMAIL_ROLLBACK_OK', 'STOP: colonne ancora presenti') AS Esito;
SET @ks_s = NULL, @ks_conferma = NULL;
```
