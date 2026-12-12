# Script `BANCASELLA-ATTEMPTS-1A`: tentativi di pagamento con carta Banca Sella

Task `BANCASELLA-ATTEMPTS-1A` (richiesta del PO del 13/12/2026). Ogni avvio del pagamento con carta scrive una riga nella tabella nuova `bancasella_tentativi` e manda alla banca il suo numero (`tentativo=<id>` nelle informazioni personalizzate). La conferma della banca si lega cosi al tentativo giusto: un esito negativo arrivato tardi da un avvio vecchio non sovrascrive piu un pagamento nuovo in corso, un incasso con importo o valuta diversi da quelli inviati non segna l'ordine «pagato» (resta «da verificare», con il codice dell'incasso registrato), e un esito positivo resta definitivo. Il gestionale non legge e non scrive questa tabella; continua a leggere `bancasella_ordini_pagati` (colonna E-Pay), che non cambia.

**Controllo automatico di database e utente.** Ogni blocco ha in testa `@ks_database_atteso = 'taikun'` e `@ks_account_atteso = 'ks_taikun'` e si ferma con l'errore `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI` se il database scelto o l'utente collegato sono diversi (confronto esatto). Ogni istruzione che scrive ripete il controllo nel momento in cui parte.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (il titolo della finestra deve mostrare `ks_taikun@...`), mai come `ADMINROOT`. In SQLyog attivare «Halt Execution of Queries on Error»; dopo uno STOP chiudere la connessione prima di rilanciare. Servono a `ks_taikun` i privilegi `CREATE` e `INDEX` (e `DROP` per il rollback) sullo schema: se mancano, MySQL si ferma con il suo errore e non si ripiega su `ADMINROOT`.

**Ordine obbligatorio:** preflight (sola lettura) -> forward -> verify, **poi** si pubblicano i file del sito. Con i file nuovi e la tabella assente il pagamento con carta non parte (messaggio generico al cliente, dettaglio nel registro): e voluto, perche senza tabella non si puo evitare il doppio addebito. Le conferme dei pagamenti avviati prima della pubblicazione funzionano come oggi.

**Altri database.** Il programma di allineamento di Enzo crea la tabella sugli altri database (nessun dato da copiare: la tabella nasce vuota). Finche la tabella non c'e, su quei siti il pagamento con carta non si avvia.

**Ritorno indietro.** Prima i file del sito, poi (se serve) il rollback del database. I file vecchi rifiutano le conferme dei pagamenti avviati con i file nuovi: tornare indietro solo quando non ci sono pagamenti con carta avviati nelle ultime ore; un incasso arrivato dopo resta visibile nel back office della banca e va segnato a mano.

## 20261213_BANCASELLA_ATTEMPTS_1A_preflight.sql

```sql
-- BANCASELLA-ATTEMPTS-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e BANCASELLA_ATTEMPTS_PREFLIGHT_OK. Se compare l'errore KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI: fermarsi.
-- Serve MySQL 8.0.16 o successivo (vincolo CHECK).

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80016, 1, 0);
SET @ks_ck_documenti = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AziendeId', 'UltimoEsitoPagamentoWeb')) = 4, 1, 0);
SET @ks_ck_pagati = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_ordini_pagati') = 1, 1, 0);
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi') AS TabellaGiaPresente,
       @ks_ck_version AS VersioneOk, @ks_ck_documenti AS DocumentiOk, @ks_ck_pagati AS OrdiniPagatiOk,
       IF(@ks_ck_version = 1 AND @ks_ck_documenti = 1 AND @ks_ck_pagati = 1, 'BANCASELLA_ATTEMPTS_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261213_BANCASELLA_ATTEMPTS_1A_forward.sql

```sql
-- BANCASELLA-ATTEMPTS-1A (forward). Nessuna istruzione USE; un solo testo per ogni database; nessuna routine, nessun DEFINER. Ripetibile.
-- Crea la tabella bancasella_tentativi se manca. Nessun'altra tabella cambia. Esito atteso: BANCASELLA_ATTEMPTS_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80016, 1, 0);

SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_ck_version = 1, 'CREATE TABLE IF NOT EXISTS bancasella_tentativi (id int NOT NULL AUTO_INCREMENT COMMENT ''Id_tentativo'', DocumentiId int NOT NULL COMMENT ''Id_documento'', AziendeId int NOT NULL COMMENT ''Id_azienda_del_documento'', UtentiId int NOT NULL COMMENT ''Id_cliente'', ShopLogin varchar(20) NOT NULL COMMENT ''Negozio_della_banca'', Importo decimal(15,2) NOT NULL COMMENT ''Importo_inviato_alla_banca'', Valuta varchar(3) NOT NULL COMMENT ''Codice_valuta_della_banca'', Stato varchar(12) NOT NULL DEFAULT ''AVVIATO'' COMMENT ''AVVIATO_RILASCIATO_KO_OK'', DataAvvio datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT ''Avvio_del_tentativo'', DataEsito datetime NULL DEFAULT NULL COMMENT ''Ultimo_esito'', CodiceAutorizzazione varchar(50) NULL DEFAULT NULL COMMENT ''Codice_autorizzazione_esito_OK'', PRIMARY KEY (id), KEY ix_bancasella_tentativi_documento (DocumentiId, Stato, DataAvvio), CONSTRAINT ck_bancasella_tentativi_stato CHECK (Stato IN (''AVVIATO'', ''RILASCIATO'', ''KO'', ''OK''))) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = ''Tentativi_pagamento_carta_Banca_Sella''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_BANCASELLA_ATTEMPTS_PRECONDITION'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi' AND ENGINE = 'InnoDB') = 1, 'BANCASELLA_ATTEMPTS_FORWARD_OK', 'STOP: tabella mancante') AS Esito;
SET @ks_s = NULL;
```

## 20261213_BANCASELLA_ATTEMPTS_1A_verify.sql

```sql
-- BANCASELLA-ATTEMPTS-1A (verify, SOLA LETTURA). Esito atteso: BANCASELLA_ATTEMPTS_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_colonne = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi' AND (
    (COLUMN_NAME = 'id' AND DATA_TYPE = 'int' AND EXTRA LIKE '%auto_increment%') OR
    (COLUMN_NAME IN ('DocumentiId', 'AziendeId', 'UtentiId') AND DATA_TYPE = 'int' AND IS_NULLABLE = 'NO') OR
    (COLUMN_NAME = 'ShopLogin' AND COLUMN_TYPE = 'varchar(20)' AND IS_NULLABLE = 'NO') OR
    (COLUMN_NAME = 'Importo' AND COLUMN_TYPE = 'decimal(15,2)' AND IS_NULLABLE = 'NO') OR
    (COLUMN_NAME = 'Valuta' AND COLUMN_TYPE = 'varchar(3)' AND IS_NULLABLE = 'NO') OR
    (COLUMN_NAME = 'Stato' AND COLUMN_TYPE = 'varchar(12)' AND IS_NULLABLE = 'NO') OR
    (COLUMN_NAME = 'DataAvvio' AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'NO') OR
    (COLUMN_NAME = 'DataEsito' AND DATA_TYPE = 'datetime' AND IS_NULLABLE = 'YES') OR
    (COLUMN_NAME = 'CodiceAutorizzazione' AND COLUMN_TYPE = 'varchar(50)' AND IS_NULLABLE = 'YES')));
SELECT @ks_colonne AS Colonne_su_11,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi' AND ENGINE = 'InnoDB') AS InnoDB_su_1,
       (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi' AND INDEX_NAME = 'ix_bancasella_tentativi_documento') AS IndiceColonne_su_3,
       (SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'ck_bancasella_tentativi_stato') AS Controllo_su_1,
       IF(@ks_colonne = 11
          AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi' AND INDEX_NAME = 'ix_bancasella_tentativi_documento') = 3
          AND (SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'ck_bancasella_tentativi_stato') = 1,
          'BANCASELLA_ATTEMPTS_VERIFY_OK', 'STOP: tabella diversa dall''attesa') AS Esito;
SET @ks_colonne = NULL;
SET @ks_s = NULL;
```

## 20261213_BANCASELLA_ATTEMPTS_1A_rollback.sql

```sql
-- BANCASELLA-ATTEMPTS-1A (rollback). Prima rimettere i file vecchi del sito. Cancella la tabella e quindi lo storico dei tentativi (gli incassi restano in
-- bancasella_ordini_pagati). Si ferma se ci sono tentativi avviati nelle ultime 2 ore (un cliente potrebbe essere ancora sulla pagina della banca).
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmDropBancaSellaAttempts = 1; la conferma vale una volta sola.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmDropBancaSellaAttempts, 0);
SET @KeepStoreConfirmDropBancaSellaAttempts = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_recenti = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi') = 1,
    'SELECT COUNT(*) INTO @ks_n FROM bancasella_tentativi WHERE Stato = ''AVVIATO'' AND DataAvvio > DATE_SUB(NOW(), INTERVAL 2 HOUR)', 'SELECT 0 INTO @ks_n');
PREPARE ks_st FROM @ks_recenti;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY),
    IF(@ks_conferma = 1, IF(@ks_n = 0, 'DROP TABLE IF EXISTS bancasella_tentativi', 'SELECT * FROM information_schema.KEEPSTORE_STOP_BANCASELLA_ATTEMPTS_IN_CORSO'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_BANCASELLA_ATTEMPTS_NOT_CONFIRMED'),
    'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_conferma = NULL;
SET @ks_n = NULL;
SET @ks_recenti = NULL;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_tentativi') = 0, 'BANCASELLA_ATTEMPTS_ROLLBACK_OK', 'STOP: tabella ancora presente') AS Esito;
SET @ks_s = NULL;
```

## Campi per Enzo (programma di allineamento)

Tabella `bancasella_tentativi`, InnoDB, utf8mb4, nessuna chiave esterna (il gestionale puo cancellare documenti): `id` int auto_increment chiave primaria; `DocumentiId`, `AziendeId`, `UtentiId` int NOT NULL; `ShopLogin` varchar(20) NOT NULL (negozio della banca usato); `Importo` decimal(15,2) NOT NULL (importo inviato); `Valuta` varchar(3) NOT NULL (codice valuta della banca, 242 = euro); `Stato` varchar(12) NOT NULL default `AVVIATO` (valori `AVVIATO`, `RILASCIATO`, `KO`, `OK`, vincolo `ck_bancasella_tentativi_stato`); `DataAvvio` datetime NOT NULL default CURRENT_TIMESTAMP; `DataEsito` datetime NULL; `CodiceAutorizzazione` varchar(50) NULL. Indice `ix_bancasella_tentativi_documento (DocumentiId, Stato, DataAvvio)`. La tabella la scrive solo il sito; il gestionale non deve modificarla.

Un ordine con esito «BancaSella incasso da verificare» (StatoPagamentoWeb = 1, Pagato = 0, codice in E-Pay) ha un incasso con importo o valuta diversi da quelli inviati alla banca, o un riferimento non riconosciuto: va controllato nel back office della banca e segnato a mano.
