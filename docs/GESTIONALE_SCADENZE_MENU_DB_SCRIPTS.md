# Script `GESTIONALE-SCADENZE-MENU-1A`: la voce «Scadenze» nel menu del gestionale

Aggiunge una sola riga a `sysmenuitems`: «Scadenze» (`frmScadenze`, menu `mnuScadenze`), nel gruppo Contabilità. «Lista Scadenze» resta. Nessuna tabella, vista o routine cambia.

**Quando.** Dopo il rilascio della versione del gestionale con la schermata «Scadenze»: prima la voce si vedrebbe ma non aprirebbe niente.

**Chi e come.** Il PO, **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`**, con «Halt Execution of Queries on Error» attivo. Ordine: preflight, forward, verify. Poi si riapre il gestionale.

**Altri database.** La voce è un dato: l'allineamento copia la struttura, non le righe. In ogni altro database si eseguono gli stessi blocchi preflight, forward e verify, con il suo utente, cambiando in ogni blocco solo le due righe in alto (`@ks_database_atteso` e `@ks_account_atteso`).

## 20270101_GESTIONALE_SCADENZE_MENU_1A_preflight.sql

```sql
-- GESTIONALE-SCADENZE-MENU-1A, voce di menu (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e SCADENZE_MENU_PREFLIGHT_OK.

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
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuContabilita');
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze' AND NomeMenu = 'mnuScadenze' AND Descrizione = 'Scadenze' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Scadenze' OR NomeMenu = 'mnuScadenze') AND NOT (NomeMaschera <=> 'frmScadenze'));
SELECT @ks_gruppo AS GruppoContabilita, @ks_nostre AS VociScadenze, @ks_altre AS VociInConflitto,
       IF(@ks_gruppo IS NOT NULL AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1, IF(@ks_nostre = 1, 'SCADENZE_MENU_GIA_PRESENTE', 'SCADENZE_MENU_PREFLIGHT_OK'), 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
```

## 20270101_GESTIONALE_SCADENZE_MENU_1A_forward.sql

```sql
-- GESTIONALE-SCADENZE-MENU-1A, voce di menu (forward). Aggiunge la sola voce Scadenze nel gruppo Contabilita. Ripetibile: se la voce c'e gia non scrive niente.
-- L'istruzione che scrive ricontrolla database e account nel momento in cui parte. Esito atteso: SCADENZE_MENU_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuContabilita');
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze' AND NomeMenu = 'mnuScadenze' AND Descrizione = 'Scadenze' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Scadenze' OR NomeMenu = 'mnuScadenze') AND NOT (NomeMaschera <=> 'frmScadenze'));
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_gruppo IS NOT NULL AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1, 'INSERT INTO sysmenuitems (SysMenuRootId, NomeMaschera, NomeMenu, Descrizione, Posizione, Icona) SELECT r.id, ''frmScadenze'', ''mnuScadenze'', ''Scadenze'', 14, 27 FROM sysmenuroot r WHERE r.id = @ks_gruppo AND NOT EXISTS (SELECT 1 FROM sysmenuitems s WHERE s.NomeMaschera = ''frmScadenze'')', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SCADENZE_MENU_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze' AND NomeMenu = 'mnuScadenze' AND Descrizione = 'Scadenze' AND SysMenuRootId = @ks_gruppo) = 1, 'SCADENZE_MENU_FORWARD_OK', 'STOP: voce non scritta') AS Esito;
SET @ks_s = NULL;
```

## 20270101_GESTIONALE_SCADENZE_MENU_1A_verify.sql

```sql
-- GESTIONALE-SCADENZE-MENU-1A, voce di menu (verify, SOLA LETTURA). Esito atteso: SCADENZE_MENU_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_gruppo = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuroot WHERE NomeMenu = 'mnuContabilita');
SET @ks_nostre = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze');
SET @ks_giuste = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze' AND NomeMenu = 'mnuScadenze' AND Descrizione = 'Scadenze' AND SysMenuRootId = @ks_gruppo);
SET @ks_altre = (SELECT COUNT(*) FROM sysmenuitems WHERE (Descrizione = 'Scadenze' OR NomeMenu = 'mnuScadenze') AND NOT (NomeMaschera <=> 'frmScadenze'));
SELECT s.Posizione, s.Descrizione, s.NomeMaschera FROM sysmenuitems s WHERE s.SysMenuRootId = @ks_gruppo ORDER BY s.Posizione;
SELECT IF(@ks_gruppo IS NOT NULL AND @ks_altre = 0 AND @ks_nostre = @ks_giuste AND @ks_nostre <= 1 AND @ks_nostre = 1, 'SCADENZE_MENU_VERIFY_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_s = NULL;
```

## 20270101_GESTIONALE_SCADENZE_MENU_1A_rollback.sql

```sql
-- GESTIONALE-SCADENZE-MENU-1A, voce di menu (rollback). Toglie la sola voce Scadenze e i permessi di menu legati a quella voce; le scadenze restano.
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmScadenzeMenuRollback = 1; la conferma vale una volta sola.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmScadenzeMenuRollback, 0);
SET @KeepStoreConfirmScadenzeMenuRollback = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_voce = (SELECT IF(COUNT(*) = 1, MIN(id), NULL) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze' AND NomeMenu = 'mnuScadenze');
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1 AND @ks_voce IS NOT NULL, 'DELETE FROM profilioperatore_menubar WHERE sysmenuitemid = @ks_voce', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SCADENZE_MENU_NESSUNA_CONFERMA_O_VOCE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_conferma = 1 AND @ks_voce IS NOT NULL, 'DELETE FROM sysmenuitems WHERE id = @ks_voce', 'SELECT * FROM information_schema.KEEPSTORE_STOP_SCADENZE_MENU_NESSUNA_CONFERMA_O_VOCE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmScadenze') = 0, 'SCADENZE_MENU_ROLLBACK_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_conferma = NULL;
SET @ks_voce = NULL;
SET @ks_s = NULL;
```
