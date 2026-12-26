# Script `GESTIONALE-RESI-1A`: la voce «Resi» nel menu del gestionale

Task `GESTIONALE-RESI-1A` (bozza approvata dal PO il 26/12/2026). Aggiunge una sola riga a `sysmenuitems`: «Resi», nel gruppo Documenti, dopo «Lista Documenti XML». Nessuna tabella, vista o routine cambia.

**Quando.** Dopo due cose, in quest'ordine: (1) lo script del recesso online del sito, che crea le tabelle dei resi; (2) il rilascio della versione del gestionale con la maschera «Resi». Prima del rilascio la voce si vedrebbe ma non aprirebbe niente.

**Chi e come.** Li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`**, con «Halt Execution of Queries on Error» attivo. Ordine: preflight, forward, verify. Poi si riapre il gestionale. Gli altri database li allinea il PO col programma di allineamento (Enzo non ha passi sul database): la voce e un dato, quindi serve che il programma copi anche le righe di `sysmenuitems`; altrimenti usa lo stesso forward cambiando solo le due righe dei parametri.

## 20261226_GESTIONALE_RESI_MENU_1A_preflight.sql

```sql
-- GESTIONALE-RESI-1A, voce di menu (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e RESI_MENU_PREFLIGHT_OK. Tabelle deve essere 3: se e meno manca lo script del recesso online.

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
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuDocumenti');
SET @ks_tabelle = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('recessi', 'recessi_righe', 'recessi_motivi'));
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi' AND NomeMenu = 'mnuResi' AND Descrizione = 'Resi' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Resi' OR NomeMenu = 'mnuResi') AND NOT (NomeMaschera <=> 'frmResi'));
SELECT @ks_gruppo AS GruppoDocumenti, @ks_tabelle AS Tabelle_su_3, @ks_nostre AS VociResi, @ks_altre AS VociInConflitto,
       IF(@ks_gruppo IS NOT NULL AND @ks_tabelle = 3 AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1, IF(@ks_nostre = 1, 'RESI_MENU_GIA_PRESENTE', 'RESI_MENU_PREFLIGHT_OK'), 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20261226_GESTIONALE_RESI_MENU_1A_forward.sql

```sql
-- GESTIONALE-RESI-1A, voce di menu (forward). Aggiunge la sola voce Resi nel gruppo Documenti. Ripetibile: se la voce c'e gia non scrive niente.
-- L'istruzione che scrive ricontrolla database e account nel momento in cui parte. Esito atteso: RESI_MENU_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuDocumenti');
SET @ks_tabelle = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('recessi', 'recessi_righe', 'recessi_motivi'));
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi' AND NomeMenu = 'mnuResi' AND Descrizione = 'Resi' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Resi' OR NomeMenu = 'mnuResi') AND NOT (NomeMaschera <=> 'frmResi'));
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_gruppo IS NOT NULL AND @ks_tabelle = 3 AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1, 'INSERT INTO sysmenuitems (SysMenuRootId, NomeMaschera, NomeMenu, Descrizione, Posizione, Icona) SELECT r.id, ''frmResi'', ''mnuResi'', ''Resi'', 5, 13 FROM sysmenuroot r WHERE r.id = @ks_gruppo AND NOT EXISTS (SELECT 1 FROM sysmenuitems s WHERE s.NomeMaschera = ''frmResi'')', 'SELECT * FROM information_schema.KEEPSTORE_STOP_RESI_MENU_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi' AND NomeMenu = 'mnuResi' AND Descrizione = 'Resi' AND SysMenuRootId = @ks_gruppo) = 1, 'RESI_MENU_FORWARD_OK', 'STOP: voce non scritta') AS Esito;
SET @ks_s = NULL;
```

## 20261226_GESTIONALE_RESI_MENU_1A_verify.sql

```sql
-- GESTIONALE-RESI-1A, voce di menu (verify, SOLA LETTURA). Esito atteso: RESI_MENU_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuDocumenti');
SET @ks_tabelle = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('recessi', 'recessi_righe', 'recessi_motivi'));
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi' AND NomeMenu = 'mnuResi' AND Descrizione = 'Resi' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Resi' OR NomeMenu = 'mnuResi') AND NOT (NomeMaschera <=> 'frmResi'));
SELECT s.Posizione, s.Descrizione, s.NomeMaschera FROM sysmenuitems s WHERE s.SysMenuRootId = @ks_gruppo ORDER BY s.Posizione;
SELECT IF(@ks_gruppo IS NOT NULL AND @ks_tabelle = 3 AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1 AND @ks_nostre = 1, 'RESI_MENU_VERIFY_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_s = NULL;
```

## 20261226_GESTIONALE_RESI_MENU_1A_rollback.sql

```sql
-- GESTIONALE-RESI-1A, voce di menu (rollback). Toglie la sola voce Resi e i permessi di menu legati a quella voce; i resi restano.
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmResiMenuRollback = 1; la conferma vale una volta sola.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmResiMenuRollback, 0);
SET @KeepStoreConfirmResiMenuRollback = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_voce = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuitems WHERE NomeMaschera = 'frmResi' AND NomeMenu = 'mnuResi');
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1 AND @ks_voce IS NOT NULL, 'DELETE FROM profilioperatore_menubar WHERE sysmenuitemid = @ks_voce', 'SELECT * FROM information_schema.KEEPSTORE_STOP_RESI_MENU_NESSUNA_CONFERMA_O_VOCE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1 AND @ks_voce IS NOT NULL, 'DELETE FROM sysmenuitems WHERE id = @ks_voce', 'SELECT * FROM information_schema.KEEPSTORE_STOP_RESI_MENU_NESSUNA_CONFERMA_O_VOCE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmResi') = 0, 'RESI_MENU_ROLLBACK_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_conferma = NULL;
SET @ks_voce = NULL;
SET @ks_s = NULL;
```
