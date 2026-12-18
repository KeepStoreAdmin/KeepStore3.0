# Script `GESTIONALE-TAG-ARTICOLI-1A`: ritiro della tabella dei tag e della maschera «Tag articoli» (fase 1)

Decisione del PO del 18/12/2026: la maschera «Tag articoli» del gestionale non serve piu e si cancella, con la sua tabella. Il sito non legge piu i tag (la ricerca usa `ks_ricerche` e `ks_ricerche_pronte`).

**Che cosa fa la fase 1 (questi script).**

- Toglie dal menu del gestionale la voce «Tag Articoli», con i permessi degli operatori su quella maschera (`profilioperatore`) e le righe della barra del menu (`profilioperatore_menubar`). Prima ne fa una copia nelle tabelle `ks_bak_tag_*` e la confronta campo per campo; cancella solo le righe copiate.
- Toglie la vista `varticoli_tag`, usata solo da quella maschera.
- **Rinomina** la tabella `articoli_tag` in `ks_ritirato_articoli_tag`: nessun programma la trova piu, ma i dati restano identici (stesse righe, stessi id, stesso contatore) e il ritorno indietro e immediato.
- Le tre procedure `Newarticoli_tag`, `Modarticoli_tag`, `Delarticoli_tag` restano: le chiamava solo la maschera ritirata.

**Fase 2 (dopo).** Quando il gestionale senza la maschera e rilasciato e il PO conferma, un secondo gruppo di script cancella la tabella rinominata, le copie `ks_bak_tag_*` e, a parte, le tre procedure.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo. Servono a `ks_taikun` i privilegi `SELECT`, `INSERT`, `DELETE`, `CREATE`, `DROP` e `ALTER` sullo schema (e `CREATE VIEW` per il ritorno indietro). Se ne manca uno lo script si ferma con l'errore di MySQL: non ripiegare su `ADMINROOT`, avvisare Claude. Gli altri database: Enzo lancia gli stessi script cambiando soltanto le due righe dei parametri (`@ks_database_atteso` e l'account giusto); le tabelle `ks_bak_tag_*` e `ks_ritirato_articoli_tag` non vanno copiate dal programma di allineamento.

**Ordine:** preflight (sola lettura, esito `TAG_RITIRO_PREFLIGHT_OK`) -> forward (`TAG_RITIRO_FORWARD_OK`) -> verify (`TAG_RITIRO_VERIFY_OK`). Ritorno indietro: rollback, con la conferma `SET @KeepStoreConfirmTagRitiroRollback = 1;` eseguita prima nella stessa sessione (`TAG_RITIRO_ROLLBACK_OK`). Nei gestionali gia aperti la voce resta visibile fino al riavvio (o al tasto di aggiornamento del menu) e il clic non fa nulla.

## 20261218_GESTIONALE_TAG_ARTICOLI_1A_preflight.sql

```sql
-- GESTIONALE-TAG-ARTICOLI-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e TAG_RITIRO_PREFLIGHT_OK. AltriOggettiCheLaUsano deve essere 0.
-- TestiNonLeggibili e solo un'informazione: routine e viste di altri proprietari di cui ks_taikun non vede il testo
-- (l'elenco completo degli usi e stato misurato sul LAB 8.4: solo la vista varticoli_tag e le tre procedure).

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
SET @ks_altri = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME <> 'varticoli_tag' AND REPLACE(LOWER(COALESCE(VIEW_DEFINITION, '')), 'articoli_tagli', '') LIKE '%articoli_tag%')
              + (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME NOT IN ('Newarticoli_tag', 'Modarticoli_tag', 'Delarticoli_tag') AND REPLACE(LOWER(COALESCE(ROUTINE_DEFINITION, '')), 'articoli_tagli', '') LIKE '%articoli_tag%')
              + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (LOWER(EVENT_OBJECT_TABLE) = 'articoli_tag' OR REPLACE(LOWER(COALESCE(ACTION_STATEMENT, '')), 'articoli_tagli', '') LIKE '%articoli_tag%'))
              + (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND (LOWER(REFERENCED_TABLE_NAME) = 'articoli_tag' OR (LOWER(TABLE_NAME) = 'articoli_tag' AND REFERENCED_TABLE_NAME IS NOT NULL)));
SET @ks_pronta = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag' AND TABLE_TYPE = 'BASE TABLE') = 1
                AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND (TABLE_NAME = 'ks_ritirato_articoli_tag' OR TABLE_NAME LIKE 'ks\_bak\_tag\_%')) = 0
                AND (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli') <= 1
                AND @ks_altri = 0, 1, 0);
SELECT (SELECT COUNT(*) FROM articoli_tag) AS RigheTag,
       (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag') AS VistaTag,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME IN ('Newarticoli_tag', 'Modarticoli_tag', 'Delarticoli_tag')) AS RoutineTagCheRestano,
       (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli') AS VociMenu,
       (SELECT COUNT(*) FROM profilioperatore WHERE nomemaschera IN ('frmTagArticoli', 'frmTagArticoli_Dett')) AS Permessi,
       (SELECT COUNT(*) FROM profilioperatore_menubar WHERE sysmenuitemid IN (SELECT id FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli')) AS RigheBarraMenu,
       @ks_altri AS AltriOggettiCheLaUsano,
       (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_DEFINITION IS NULL) AS TestiNonLeggibili,
       IF(@ks_pronta = 1, 'TAG_RITIRO_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
SET @ks_altri = NULL;
SET @ks_pronta = NULL;
```

## 20261218_GESTIONALE_TAG_ARTICOLI_1A_forward.sql

```sql
-- GESTIONALE-TAG-ARTICOLI-1A (forward). Copie verificate di voce di menu, permessi e barra del menu; poi le toglie (solo le righe copiate),
-- toglie la vista varticoli_tag e rinomina articoli_tag in ks_ritirato_articoli_tag. Le procedure non si toccano.
-- Ogni scrittura passa da PREPARE e ripete il controllo di database e account nel momento in cui parte: nessuna scrittura se sono diversi,
-- se le copie esistono gia (forward gia eseguito) o se le copie non sono identiche alle righe di partenza.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_altri = (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME <> 'varticoli_tag' AND REPLACE(LOWER(COALESCE(VIEW_DEFINITION, '')), 'articoli_tagli', '') LIKE '%articoli_tag%')
              + (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME NOT IN ('Newarticoli_tag', 'Modarticoli_tag', 'Delarticoli_tag') AND REPLACE(LOWER(COALESCE(ROUTINE_DEFINITION, '')), 'articoli_tagli', '') LIKE '%articoli_tag%')
              + (SELECT COUNT(*) FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA = DATABASE() AND (LOWER(EVENT_OBJECT_TABLE) = 'articoli_tag' OR REPLACE(LOWER(COALESCE(ACTION_STATEMENT, '')), 'articoli_tagli', '') LIKE '%articoli_tag%'))
              + (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND (LOWER(REFERENCED_TABLE_NAME) = 'articoli_tag' OR (LOWER(TABLE_NAME) = 'articoli_tag' AND REFERENCED_TABLE_NAME IS NOT NULL)));
SET @ks_pre = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag' AND TABLE_TYPE = 'BASE TABLE') = 1
             AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND (TABLE_NAME = 'ks_ritirato_articoli_tag' OR TABLE_NAME LIKE 'ks\_bak\_tag\_%')) = 0
             AND (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli') <= 1
             AND @ks_altri = 0, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- 1. copie: voce di menu, barra del menu di quella voce, permessi delle due maschere
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'CREATE TABLE ks_bak_tag_sysmenuitems LIKE sysmenuitems', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'INSERT INTO ks_bak_tag_sysmenuitems SELECT * FROM sysmenuitems WHERE NomeMaschera = ''frmTagArticoli''', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'CREATE TABLE ks_bak_tag_profilioperatore LIKE profilioperatore', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'INSERT INTO ks_bak_tag_profilioperatore SELECT * FROM profilioperatore WHERE nomemaschera IN (''frmTagArticoli'', ''frmTagArticoli_Dett'')', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'CREATE TABLE ks_bak_tag_menubar LIKE profilioperatore_menubar', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'INSERT INTO ks_bak_tag_menubar SELECT * FROM profilioperatore_menubar WHERE sysmenuitemid IN (SELECT id FROM ks_bak_tag_sysmenuitems)', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- 2. le copie devono avere tutte e sole le righe di partenza, campo per campo
SET @ks_copie = IF((SELECT COUNT(*) FROM ks_bak_tag_sysmenuitems) = (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli')
               AND (SELECT COUNT(*) FROM ks_bak_tag_sysmenuitems c JOIN sysmenuitems s ON s.id = c.id AND s.SysMenuRootId <=> c.SysMenuRootId AND s.NomeMaschera <=> c.NomeMaschera AND s.NomeMenu <=> c.NomeMenu AND s.Descrizione <=> c.Descrizione AND s.Posizione <=> c.Posizione AND s.Icona <=> c.Icona AND s.Proprieta <=> c.Proprieta AND s.Valore <=> c.Valore) = (SELECT COUNT(*) FROM ks_bak_tag_sysmenuitems)
               AND (SELECT COUNT(*) FROM ks_bak_tag_profilioperatore) = (SELECT COUNT(*) FROM profilioperatore WHERE nomemaschera IN ('frmTagArticoli', 'frmTagArticoli_Dett'))
               AND (SELECT COUNT(*) FROM ks_bak_tag_profilioperatore c JOIN profilioperatore s ON s.id = c.id AND s.utentiid <=> c.utentiid AND s.nomemaschera <=> c.nomemaschera AND s.nomecontrollo <=> c.nomecontrollo AND s.stato <=> c.stato) = (SELECT COUNT(*) FROM ks_bak_tag_profilioperatore)
               AND (SELECT COUNT(*) FROM ks_bak_tag_menubar) = (SELECT COUNT(*) FROM profilioperatore_menubar WHERE sysmenuitemid IN (SELECT id FROM ks_bak_tag_sysmenuitems))
               AND (SELECT COUNT(*) FROM ks_bak_tag_menubar c JOIN profilioperatore_menubar s ON s.id = c.id AND s.sysmenurootid <=> c.sysmenurootid AND s.sysmenuitemid <=> c.sysmenuitemid AND s.utentiid <=> c.utentiid AND s.stato <=> c.stato) = (SELECT COUNT(*) FROM ks_bak_tag_menubar), 1, 0);
-- 3. via le sole righe copiate
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_copie = 1, 'DELETE FROM profilioperatore WHERE id IN (SELECT id FROM ks_bak_tag_profilioperatore)', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_COPIE_NON_VERIFICATE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_copie = 1, 'DELETE FROM profilioperatore_menubar WHERE id IN (SELECT id FROM ks_bak_tag_menubar)', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_COPIE_NON_VERIFICATE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_copie = 1, 'DELETE FROM sysmenuitems WHERE id IN (SELECT id FROM ks_bak_tag_sysmenuitems)', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_COPIE_NON_VERIFICATE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- 4. vista e tabella
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_copie = 1, 'DROP VIEW IF EXISTS varticoli_tag', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_COPIE_NON_VERIFICATE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_copie = 1, 'RENAME TABLE articoli_tag TO ks_ritirato_articoli_tag', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_COPIE_NON_VERIFICATE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- 5. esito da una verifica
SET @ks_fatto = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_copie = 1
               AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag') = 0
               AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ritirato_articoli_tag') = 1
               AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag') = 0
               AND (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli') = 0
               AND (SELECT COUNT(*) FROM profilioperatore WHERE nomemaschera IN ('frmTagArticoli', 'frmTagArticoli_Dett')) = 0
               AND (SELECT COUNT(*) FROM profilioperatore_menubar WHERE id IN (SELECT id FROM ks_bak_tag_menubar)) = 0, 1, 0);
SELECT IF(@ks_fatto = 1, 'TAG_RITIRO_FORWARD_OK', 'STOP: forward non completato, non rilanciare e avvisare Claude') AS Esito;
SET @ks_s = NULL;
SET @ks_altri = NULL;
SET @ks_pre = NULL;
SET @ks_copie = NULL;
SET @ks_fatto = NULL;
```

## 20261218_GESTIONALE_TAG_ARTICOLI_1A_verify.sql

```sql
-- GESTIONALE-TAG-ARTICOLI-1A (verify, SOLA LETTURA). Esito atteso: TAG_RITIRO_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag') AS TabellaTag,
       (SELECT COUNT(*) FROM ks_ritirato_articoli_tag) AS RigheTagConservate,
       (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag') AS VistaTag,
       (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli') AS VociMenu,
       (SELECT COUNT(*) FROM profilioperatore WHERE nomemaschera IN ('frmTagArticoli', 'frmTagArticoli_Dett')) AS Permessi,
       (SELECT COUNT(*) FROM profilioperatore_menubar WHERE id IN (SELECT id FROM ks_bak_tag_menubar)) AS RigheBarraMenu,
       (SELECT COUNT(*) FROM ks_bak_tag_sysmenuitems) AS CopiaMenu,
       (SELECT COUNT(*) FROM ks_bak_tag_profilioperatore) AS CopiaPermessi,
       (SELECT COUNT(*) FROM ks_bak_tag_menubar) AS CopiaBarraMenu,
       IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag') = 0
          AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag') = 0
          AND (SELECT COUNT(*) FROM sysmenuitems WHERE NomeMaschera = 'frmTagArticoli') = 0
          AND (SELECT COUNT(*) FROM profilioperatore WHERE nomemaschera IN ('frmTagArticoli', 'frmTagArticoli_Dett')) = 0
          AND (SELECT COUNT(*) FROM profilioperatore_menubar WHERE id IN (SELECT id FROM ks_bak_tag_menubar)) = 0,
          'TAG_RITIRO_VERIFY_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_s = NULL;
```

## 20261218_GESTIONALE_TAG_ARTICOLI_1A_rollback.sql

```sql
-- GESTIONALE-TAG-ARTICOLI-1A (rollback). Rimette la tabella articoli_tag (stessi dati), la vista varticoli_tag (proprietario: chi esegue),
-- la voce di menu, i permessi e la barra del menu con gli stessi id, poi cancella le copie ks_bak_tag_*. Si ferma se un id e gia occupato.
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmTagRitiroRollback = 1; la conferma vale una volta sola.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_conferma = COALESCE(@KeepStoreConfirmTagRitiroRollback, 0);
SET @KeepStoreConfirmTagRitiroRollback = NULL;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_collisioni = (SELECT COUNT(*) FROM sysmenuitems WHERE id IN (SELECT id FROM ks_bak_tag_sysmenuitems))
                   + (SELECT COUNT(*) FROM profilioperatore WHERE id IN (SELECT id FROM ks_bak_tag_profilioperatore))
                   + (SELECT COUNT(*) FROM profilioperatore_menubar WHERE id IN (SELECT id FROM ks_bak_tag_menubar));
SET @ks_pre = IF(@ks_conferma = 1 AND @ks_collisioni = 0
             AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'ks_ritirato_articoli_tag') = 1
             AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag') = 0
             AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('ks_bak_tag_sysmenuitems', 'ks_bak_tag_profilioperatore', 'ks_bak_tag_menubar')) = 3, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_NESSUNA_CONFERMA_O_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'RENAME TABLE ks_ritirato_articoli_tag TO articoli_tag', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_NESSUNA_CONFERMA_O_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, IF((SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag') = 0, 'CREATE VIEW varticoli_tag AS select `articoli_tag`.`id` AS `id`,`articoli_tag`.`AziendeId` AS `AziendeId`,`conteggia_querystring`.`QString` AS `Tag`,`conteggia_querystring`.`Conteggio` AS `Conteggio`,`articoli_tag`.`CategorieId` AS `CategorieId`,`articoli_tag`.`TipologieId` AS `TipologieId`,`articoli_tag`.`GruppiId` AS `GruppiId`,`articoli_tag`.`SottoGruppiId` AS `SottoGruppiId`,`articoli_tag`.`ArticoliId` AS `ArticoliId` from (`conteggia_querystring` left join `articoli_tag` on((`conteggia_querystring`.`QString` = `articoli_tag`.`Tag`))) where (`conteggia_querystring`.`QString` <> '''')', 'SELECT ''VISTA_GIA_PRESENTE'' AS Controllo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_NESSUNA_CONFERMA_O_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'INSERT INTO sysmenuitems SELECT * FROM ks_bak_tag_sysmenuitems', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_NESSUNA_CONFERMA_O_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'INSERT INTO profilioperatore SELECT * FROM ks_bak_tag_profilioperatore', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_NESSUNA_CONFERMA_O_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'INSERT INTO profilioperatore_menubar SELECT * FROM ks_bak_tag_menubar', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_NESSUNA_CONFERMA_O_PRECONDIZIONE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- le copie si cancellano solo se tutto e tornato al suo posto
SET @ks_rimesso = IF(@ks_pre = 1
                 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_tag') = 1
                 AND (SELECT COUNT(*) FROM information_schema.VIEWS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'varticoli_tag') = 1
                 AND (SELECT COUNT(*) FROM sysmenuitems WHERE id IN (SELECT id FROM ks_bak_tag_sysmenuitems)) = (SELECT COUNT(*) FROM ks_bak_tag_sysmenuitems)
                 AND (SELECT COUNT(*) FROM profilioperatore WHERE id IN (SELECT id FROM ks_bak_tag_profilioperatore)) = (SELECT COUNT(*) FROM ks_bak_tag_profilioperatore)
                 AND (SELECT COUNT(*) FROM profilioperatore_menubar WHERE id IN (SELECT id FROM ks_bak_tag_menubar)) = (SELECT COUNT(*) FROM ks_bak_tag_menubar), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_rimesso = 1, 'DROP TABLE ks_bak_tag_sysmenuitems, ks_bak_tag_profilioperatore, ks_bak_tag_menubar', 'SELECT * FROM information_schema.KEEPSTORE_STOP_TAG_RITIRO_RIPRISTINO_INCOMPLETO');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(@ks_rimesso = 1 AND (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND (TABLE_NAME = 'ks_ritirato_articoli_tag' OR TABLE_NAME LIKE 'ks\_bak\_tag\_%')) = 0,
          'TAG_RITIRO_ROLLBACK_OK', 'STOP: avvisare Claude') AS Esito;
SET @ks_s = NULL;
SET @ks_conferma = NULL;
SET @ks_collisioni = NULL;
SET @ks_pre = NULL;
SET @ks_rimesso = NULL;
```
