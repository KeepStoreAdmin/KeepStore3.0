# Script `BANCASELLA-PAY-FIRST-S2S-1A`: carta, ordine solo dopo il pagamento

Task `BANCASELLA-PAY-FIRST-S2S-1A` (richiesta del PO del 16/12/2026). Con `pagamentitipo.ConfermaOrdinePrimaPagamento = 0` su un metodo carta, «Conferma ordine» non crea nessun documento: il sito salva un tentativo nella tabella nuova `bancasella_checkout_tentativi` e manda il cliente in banca. L'ordine nasce quando la banca conferma il pagamento (notifica server-to-server, anche se il cliente chiude la pagina; oppure ritorno del cliente). Se il pagamento non riesce non nasce nessun ordine e la merce resta nel carrello. Se il pagamento riesce ma l'ordine non puo nascere (merce finita o carrello cambiato mentre pagava, importo diverso) il negozio riceve un'e-mail e rimborsa o inserisce l'ordine a mano. Il gestionale non legge e non scrive questa tabella.

**Controllo automatico di database e utente.** Ogni blocco ha in testa `@ks_database_atteso = 'taikun'` e `@ks_account_atteso = 'ks_taikun'` e si ferma con l'errore `KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI` se il database scelto o l'utente collegato sono diversi.

**Chi e come.** Il PO, **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`**, con «Halt Execution of Queries on Error» attivo.

**Ordine obbligatorio:** 1) preflight, forward, verify; 2) file del sito sul server; 3) solo alla fine, sulle righe carta di `pagamentitipo`, `ConfermaOrdinePrimaPagamento = 0`. Con il campo a 1 il sito si comporta come oggi, con o senza tabella.

**Ritorno indietro.** Prima il campo a 1 (basta questo). Per togliere anche i file: prima i file vecchi, poi, solo se serve, il rollback del database.

**Altri database.** Il programma di allineamento di Enzo crea la tabella (nasce vuota).

## 20261216_BANCASELLA_PAY_FIRST_1A_preflight.sql

```sql
-- BANCASELLA-PAY-FIRST-S2S-1A (preflight, SOLA LETTURA). Esito atteso: DatabaseOk = 1, AccountOk = 1 e BANCASELLA_PAY_FIRST_PREFLIGHT_OK.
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
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_checkout_tentativi') AS TabellaGiaPresente,
       IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('bancasella_ordini_pagati', 'bancasella_impostazioni_azienda', 'ordini_web_idempotenza')) = 3
          AND (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('Carrello_Documento', 'Carrello_Totali')) = 2,
          'BANCASELLA_PAY_FIRST_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261216_BANCASELLA_PAY_FIRST_1A_forward.sql

```sql
-- BANCASELLA-PAY-FIRST-S2S-1A (forward). Nessuna istruzione USE, nessuna routine, nessun DEFINER. Ripetibile.
-- Crea la tabella bancasella_checkout_tentativi se manca. Nessun'altra tabella cambia. Esito atteso: BANCASELLA_PAY_FIRST_FORWARD_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'CREATE TABLE IF NOT EXISTS bancasella_checkout_tentativi (Id bigint NOT NULL AUTO_INCREMENT COMMENT ''Id_tentativo'', Chiave char(32) NOT NULL COMMENT ''Chiave_casuale_inviata_alla_banca'', RequestId varchar(32) NOT NULL COMMENT ''Richiesta_del_checkout'', AziendeId int NOT NULL COMMENT ''Id_azienda'', LoginId int NOT NULL COMMENT ''Id_accesso'', UtentiId int NOT NULL COMMENT ''Id_cliente'', ShopLogin varchar(20) NOT NULL COMMENT ''Negozio_della_banca'', Importo decimal(15,2) NOT NULL COMMENT ''Importo_inviato_alla_banca'', Valuta varchar(3) NOT NULL COMMENT ''Codice_valuta_della_banca'', Stato varchar(16) NOT NULL DEFAULT ''AVVIATO'' COMMENT ''AVVIATO_KO_PAGATO_CREATO_SENZA_ORDINE'', Dati mediumtext NOT NULL COMMENT ''Bozza_del_checkout'', CodiceAutorizzazione varchar(50) NULL DEFAULT NULL COMMENT ''Codice_autorizzazione_della_banca'', RiferimentoBanca varchar(50) NULL DEFAULT NULL COMMENT ''Id_transazione_della_banca'', DocumentiId int NULL DEFAULT NULL COMMENT ''Documento_creato'', Motivo varchar(100) NULL DEFAULT NULL COMMENT ''Motivo_senza_ordine'', AvvisoInviato tinyint(1) NOT NULL DEFAULT 0 COMMENT ''Avviso_al_negozio_inviato'', DataAvvio datetime NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT ''Avvio'', DataPagamento datetime NULL DEFAULT NULL COMMENT ''Pagamento_confermato'', DataOrdine datetime NULL DEFAULT NULL COMMENT ''Creazione_ordine'', PRIMARY KEY (Id), UNIQUE KEY ux_bancasella_checkout_chiave (Chiave), KEY ix_bancasella_checkout_stato (AziendeId, Stato, DataPagamento), KEY ix_bancasella_checkout_login (LoginId, AziendeId, Stato), CONSTRAINT ck_bancasella_checkout_stato CHECK (Stato IN (''AVVIATO'', ''KO'', ''PAGATO'', ''CREATO'', ''SENZA_ORDINE''))) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = ''Pagamento_carta_prima_dell_ordine''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_checkout_tentativi' AND ENGINE = 'InnoDB') = 1, 'BANCASELLA_PAY_FIRST_FORWARD_OK', 'STOP: tabella mancante') AS Esito;
SET @ks_s = NULL;
```

## 20261216_BANCASELLA_PAY_FIRST_1A_verify.sql

```sql
-- BANCASELLA-PAY-FIRST-S2S-1A (verify, SOLA LETTURA). Esito atteso: BANCASELLA_PAY_FIRST_VERIFY_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_checkout_tentativi') = 19
          AND (SELECT COUNT(DISTINCT INDEX_NAME) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_checkout_tentativi') = 4,
          'BANCASELLA_PAY_FIRST_VERIFY_OK', 'STOP: tabella non conforme') AS Esito;
SET @ks_s = NULL;
```

## 20261216_BANCASELLA_PAY_FIRST_1A_rollback.sql

```sql
-- BANCASELLA-PAY-FIRST-S2S-1A (rollback). Prima: ConfermaOrdinePrimaPagamento = 1 sulle righe carta e file vecchi sul server.
-- Cancella la tabella solo se non contiene pagamenti senza ordine. Esito atteso: BANCASELLA_PAY_FIRST_ROLLBACK_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT COUNT(*) INTO @ks_aperti FROM bancasella_checkout_tentativi WHERE Stato IN (''PAGATO'', ''SENZA_ORDINE'')', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_aperti = 0, 'DROP TABLE bancasella_checkout_tentativi', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PAGAMENTI_SENZA_ORDINE_DA_CONTROLLARE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'bancasella_checkout_tentativi') = 0, 'BANCASELLA_PAY_FIRST_ROLLBACK_OK', 'STOP: tabella ancora presente') AS Esito;
SET @ks_s = NULL;
```
