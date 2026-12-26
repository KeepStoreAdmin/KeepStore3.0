# Script `GESTIONALE-PANNELLO-SITO-1A`: la voce «Pannello del sito» nel menu del gestionale

Task `GESTIONALE-PANNELLO-SITO-1A` (bozza approvata dal PO il 26/12/2026). Aggiunge una sola riga a `sysmenuitems`: «Pannello del sito», prima voce del gruppo BannerWeb. Nessuna tabella, vista o routine cambia.

**Quando.** Dopo il rilascio della versione del gestionale con la maschera «Pannello del sito» **su tutte le postazioni**. Prima la voce si vedrebbe ma non aprirebbe niente; e una postazione col programma vecchio, salvando Dati Azienda, puo ancora riscrivere le scelte del pannello.

**Chi e come.** Li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`**, con «Halt Execution of Queries on Error» attivo. Ordine: preflight, forward, verify. Poi si riapre il gestionale. Gli altri database li allinea Enzo: la voce e un dato, quindi serve che il suo programma copi anche le righe di `sysmenuitems`; altrimenti usa lo stesso forward cambiando solo le due righe dei parametri.

## 20261226_GESTIONALE_PANNELLO_SITO_MENU_1A_preflight.sql

```sql
-- GESTIONALE-PANNELLO-SITO-1A, voce di menu (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e PANNELLO_MENU_PREFLIGHT_OK. Colonne deve essere 7: se e meno manca lo script del Pannello del sito (PANNELLO_SITO_DB_SCRIPTS).

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuBanner');
SET @ks_colonne = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('ColoreAccento', 'VenditaA', 'PrezziSoloDopoAccesso', 'TestoPrezziNascosti', 'ListinoNuovaAzienda', 'IvaNuovaAzienda', 'OrdinaNuovaAzienda'));
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito' AND NomeMenu = 'mnuPannelloSito' AND Descrizione = 'Pannello del sito' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Pannello del sito' OR NomeMenu = 'mnuPannelloSito') AND NOT (NomeMaschera <=> 'frmPannelloSito'));
SELECT @ks_gruppo AS GruppoBannerWeb, @ks_colonne AS Colonne_su_7, @ks_nostre AS VociPannello, @ks_altre AS VociInConflitto,
       IF(@ks_gruppo IS NOT NULL AND @ks_colonne = 7 AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1, IF(@ks_nostre = 1, 'PANNELLO_MENU_GIA_PRESENTE', 'PANNELLO_MENU_PREFLIGHT_OK'), 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261226_GESTIONALE_PANNELLO_SITO_MENU_1A_forward.sql

```sql
-- GESTIONALE-PANNELLO-SITO-1A, voce di menu (forward). Aggiunge la sola voce Pannello del sito nel gruppo BannerWeb. Ripetibile: se la voce c'e gia non scrive niente.
-- L'istruzione che scrive ricontrolla database e account nel momento in cui parte. Esito atteso: PANNELLO_MENU_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuBanner');
SET @ks_colonne = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('ColoreAccento', 'VenditaA', 'PrezziSoloDopoAccesso', 'TestoPrezziNascosti', 'ListinoNuovaAzienda', 'IvaNuovaAzienda', 'OrdinaNuovaAzienda'));
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito' AND NomeMenu = 'mnuPannelloSito' AND Descrizione = 'Pannello del sito' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Pannello del sito' OR NomeMenu = 'mnuPannelloSito') AND NOT (NomeMaschera <=> 'frmPannelloSito'));
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_gruppo IS NOT NULL AND @ks_colonne = 7 AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1, 'INSERT INTO sysmenuitems (SysMenuRootId, NomeMaschera, NomeMenu, Descrizione, Posizione, Icona) SELECT r.id, ''frmPannelloSito'', ''mnuPannelloSito'', ''Pannello del sito'', 0, 6 FROM sysmenuroot r WHERE r.id = @ks_gruppo AND NOT EXISTS (SELECT 1 FROM sysmenuitems s WHERE s.NomeMaschera = ''frmPannelloSito'')', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PANNELLO_MENU_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito' AND NomeMenu = 'mnuPannelloSito' AND Descrizione = 'Pannello del sito' AND SysMenuRootId = @ks_gruppo) = 1, 'PANNELLO_MENU_FORWARD_OK', 'STOP: voce non scritta') AS Esito;
SET @ks_s = NULL;
```

## 20261226_GESTIONALE_PANNELLO_SITO_MENU_1A_verify.sql

```sql
-- GESTIONALE-PANNELLO-SITO-1A, voce di menu (verify, SOLA LETTURA). Esito atteso: PANNELLO_MENU_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuBanner');
SET @ks_colonne = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende_ecommerce' AND COLUMN_NAME IN ('ColoreAccento', 'VenditaA', 'PrezziSoloDopoAccesso', 'TestoPrezziNascosti', 'ListinoNuovaAzienda', 'IvaNuovaAzienda', 'OrdinaNuovaAzienda'));
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito' AND NomeMenu = 'mnuPannelloSito' AND Descrizione = 'Pannello del sito' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Pannello del sito' OR NomeMenu = 'mnuPannelloSito') AND NOT (NomeMaschera <=> 'frmPannelloSito'));
SELECT s.Posizione, s.Descrizione, s.NomeMaschera FROM sysmenuitems s WHERE s.SysMenuRootId = @ks_gruppo ORDER BY s.Posizione;
SELECT IF(@ks_gruppo IS NOT NULL AND @ks_colonne = 7 AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1 AND @ks_nostre = 1, 'PANNELLO_MENU_VERIFY_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_s = NULL;
```

## 20261226_GESTIONALE_PANNELLO_SITO_MENU_1A_rollback.sql

```sql
-- GESTIONALE-PANNELLO-SITO-1A, voce di menu (rollback). Toglie la sola voce Pannello del sito e i permessi di menu legati a quella voce; le scelte dei negozi restano.
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmPannelloMenuRollback = 1; la conferma vale una volta sola.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmPannelloMenuRollback, 0);
SET @KeepStoreConfirmPannelloMenuRollback = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_voce = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito' AND NomeMenu = 'mnuPannelloSito');
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1 AND @ks_voce IS NOT NULL, 'DELETE FROM profilioperatore_menubar WHERE sysmenuitemid = @ks_voce', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PANNELLO_MENU_NESSUNA_CONFERMA_O_VOCE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1 AND @ks_voce IS NOT NULL, 'DELETE FROM sysmenuitems WHERE id = @ks_voce', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PANNELLO_MENU_NESSUNA_CONFERMA_O_VOCE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmPannelloSito') = 0, 'PANNELLO_MENU_ROLLBACK_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_conferma = NULL;
SET @ks_voce = NULL;
SET @ks_s = NULL;
```
