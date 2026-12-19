# Script `DB-ANAGRAFICHE-INDICI-FK-1A`: indici sulla gerarchia delle anagrafiche (parte 1, indici)

Richiesta del PO del 19/12/2026: «prepara indici e chiavi esterne per le anagrafiche». Questa è la **parte degli indici**; le chiavi esterne sono una decisione separata del PO (vedi sotto).

**Che cosa fa.** Aggiunge sei indici, uno per colonna, alle colonne che legano la gerarchia settori → categorie → tipologie → gruppi → sottogruppi:

| Tabella | Colonna | Indice |
| --- | --- | --- |
| categorie | SettoriId | `IX_categorie_SettoriId` |
| tipologie | CategorieId | `IX_tipologie_CategorieId` |
| gruppi | IdPadre | `IX_gruppi_IdPadre` |
| gruppi | CategorieId | `IX_gruppi_CategorieId` |
| sottogruppi | IdPadre | `IX_sottogruppi_IdPadre` |
| sottogruppi | CategorieId | `IX_sottogruppi_CategorieId` |

Servono al controllo di Elimina del gestionale (una voce usata non si cancella), alle viste della gerarchia e sono la base per eventuali chiavi esterne. Non cambiano dati, viste, routine o trigger. Sul LAB (copia di taikun) l'esecuzione dura pochi millisecondi: le tabelle hanno meno di mille righe.

**Senza fermare il sito.** Ogni indice si crea con `ALGORITHM=INPLACE, LOCK=NONE`, e `lock_wait_timeout = 10`: se in quel momento una transazione tiene la tabella, lo script si ferma da solo in circa 10 secondi invece di restare in attesa (e di bloccare le altre query). In quel caso basta rilanciarlo più tardi: ciò che è già stato creato non si rifà. Meglio eseguirlo in un orario di poco traffico.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo. Servono a `ks_taikun` i privilegi `ALTER`, `CREATE`, `INSERT` e `INDEX` sullo schema: il preflight li controlla (`PrivilegiOk`) e si ferma se ne manca uno; non ripiegare su `ADMINROOT`, avvisare Claude.

**Altri database (Enzo).** Gli stessi script, cambiando soltanto le due righe dei parametri. Su un database dove una colonna ha già un indice con un altro nome, il forward la salta (`equivalente`) e il rollback non lo tocca; se una colonna manca o un nome `IX_...` è usato su un'altra colonna, il preflight dice STOP.

**Ordine:** preflight (sola lettura, esito `ANAGRAFICHE_INDICI_PREFLIGHT_OK`) → forward (`ANAGRAFICHE_INDICI_FORWARD_OK`) → verify (`ANAGRAFICHE_INDICI_VERIFY_OK`). Ritorno indietro: rollback, con la conferma `SET @KeepStoreConfirmIndiciRollback = 1;` eseguita prima nella stessa sessione (`ANAGRAFICHE_INDICI_ROLLBACK_OK`).

**Chiavi esterne (non in questi script).** Le revisioni le consigliano solo su `categorie.SettoriId`, `gruppi.IdPadre`, `sottogruppi.IdPadre` e, dopo aver tolto 3 tipologie di prova orfane, su `tipologie.CategorieId`; mai su `articoli` (lì -1 e 0 vogliono dire «nessuno»). Cambiano il comportamento del gestionale (un gruppo senza tipologia o una categoria senza settore non si salvano più): si preparano solo dopo il sì del PO.

Prova: `Tools/Test-AnagraficheIndici.ps1` (regole degli script, mutanti, LAB MySQL 8.4 con ritorno identico).

## 20261219_DB_ANAGRAFICHE_INDICI_1A_preflight.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1, PrivilegiOk = 1 e ANAGRAFICHE_INDICI_PREFLIGHT_OK. Per ogni indice: manca, IX_... (gia creato)
-- o equivalente (un altro indice ha gia quella colonna in testa: non serve crearlo). NOME SU ALTRA COLONNA ferma tutto.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND INDEX_NAME <> 'IX_categorie_SettoriId');
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_tipologie_CategorieId');
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_gruppi_IdPadre');
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_gruppi_CategorieId');
SET @ks_col5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre');
SET @ks_giusto5 = IF(@ks_nome5 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_sottogruppi_IdPadre');
SET @ks_col6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId');
SET @ks_giusto6 = IF(@ks_nome6 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_sottogruppi_CategorieId');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'CREATE', 'INSERT', 'INDEX'));
SET @ks_pre = IF(@ks_col1 = 1 AND @ks_col2 = 1 AND @ks_col3 = 1 AND @ks_col4 = 1 AND @ks_col5 = 1 AND @ks_col6 = 1 AND (@ks_nome1 = 0 OR @ks_giusto1 = 1) AND (@ks_nome2 = 0 OR @ks_giusto2 = 1) AND (@ks_nome3 = 0 OR @ks_giusto3 = 1) AND (@ks_nome4 = 0 OR @ks_giusto4 = 1) AND (@ks_nome5 = 0 OR @ks_giusto5 = 1) AND (@ks_nome6 = 0 OR @ks_giusto6 = 1) AND @ks_priv = 4, 1, 0);
SELECT IF(@ks_priv = 4, 1, 0) AS PrivilegiOk,
       IF(@ks_giusto1 = 1, 'IX_categorie_SettoriId', IF(@ks_nome1 = 0 AND @ks_equiv1 > 0, 'equivalente', IF(@ks_nome1 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS categorie_SettoriId,
       IF(@ks_giusto2 = 1, 'IX_tipologie_CategorieId', IF(@ks_nome2 = 0 AND @ks_equiv2 > 0, 'equivalente', IF(@ks_nome2 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS tipologie_CategorieId,
       IF(@ks_giusto3 = 1, 'IX_gruppi_IdPadre', IF(@ks_nome3 = 0 AND @ks_equiv3 > 0, 'equivalente', IF(@ks_nome3 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS gruppi_IdPadre,
       IF(@ks_giusto4 = 1, 'IX_gruppi_CategorieId', IF(@ks_nome4 = 0 AND @ks_equiv4 > 0, 'equivalente', IF(@ks_nome4 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS gruppi_CategorieId,
       IF(@ks_giusto5 = 1, 'IX_sottogruppi_IdPadre', IF(@ks_nome5 = 0 AND @ks_equiv5 > 0, 'equivalente', IF(@ks_nome5 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS sottogruppi_IdPadre,
       IF(@ks_giusto6 = 1, 'IX_sottogruppi_CategorieId', IF(@ks_nome6 = 0 AND @ks_equiv6 > 0, 'equivalente', IF(@ks_nome6 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS sottogruppi_CategorieId,
       IF(@ks_pre = 1, 'ANAGRAFICHE_INDICI_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET SESSION lock_wait_timeout = COALESCE(@ks_lwt, @@SESSION.lock_wait_timeout);
SET @ks_lwt = NULL;
SET @ks_col1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_col2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_col3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_col4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_col5 = NULL;
SET @ks_nome5 = NULL;
SET @ks_giusto5 = NULL;
SET @ks_equiv5 = NULL;
SET @ks_col6 = NULL;
SET @ks_nome6 = NULL;
SET @ks_giusto6 = NULL;
SET @ks_equiv6 = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
```

## 20261219_DB_ANAGRAFICHE_INDICI_1A_forward.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A (forward). Aggiunge fino a sei indici (uno per colonna) senza fermare il sito: ALGORITHM=INPLACE, LOCK=NONE.
-- Crea solo l'indice IX_... che manca; salta la colonna se un altro indice la ha gia in testa; si ferma se il nome IX_... e usato su un'altra colonna.
-- lock_wait_timeout = 10: se una transazione tiene la tabella lo script si ferma in circa 10 secondi (nessun blocco del sito): rilanciarlo piu tardi.
-- Ogni ALTER passa da PREPARE e ripete il controllo di database e account nel momento in cui parte. Rilanciabile: cio che esiste gia non si rifa.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND INDEX_NAME <> 'IX_categorie_SettoriId');
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_tipologie_CategorieId');
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_gruppi_IdPadre');
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_gruppi_CategorieId');
SET @ks_col5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre');
SET @ks_giusto5 = IF(@ks_nome5 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_sottogruppi_IdPadre');
SET @ks_col6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId');
SET @ks_giusto6 = IF(@ks_nome6 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_sottogruppi_CategorieId');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'CREATE', 'INSERT', 'INDEX'));
SET @ks_pre = IF(@ks_col1 = 1 AND @ks_col2 = 1 AND @ks_col3 = 1 AND @ks_col4 = 1 AND @ks_col5 = 1 AND @ks_col6 = 1 AND (@ks_nome1 = 0 OR @ks_giusto1 = 1) AND (@ks_nome2 = 0 OR @ks_giusto2 = 1) AND (@ks_nome3 = 0 OR @ks_giusto3 = 1) AND (@ks_nome4 = 0 OR @ks_giusto4 = 1) AND (@ks_nome5 = 0 OR @ks_giusto5 = 1) AND (@ks_nome6 = 0 OR @ks_giusto6 = 1) AND @ks_priv = 4, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_lwt = @@SESSION.lock_wait_timeout;
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome1 = 0 AND @ks_equiv1 = 0, 'ALTER TABLE categorie ADD INDEX IX_categorie_SettoriId (SettoriId), ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_categorie_SettoriId: gia presente o equivalente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome2 = 0 AND @ks_equiv2 = 0, 'ALTER TABLE tipologie ADD INDEX IX_tipologie_CategorieId (CategorieId), ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_tipologie_CategorieId: gia presente o equivalente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome3 = 0 AND @ks_equiv3 = 0, 'ALTER TABLE gruppi ADD INDEX IX_gruppi_IdPadre (IdPadre), ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_gruppi_IdPadre: gia presente o equivalente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome4 = 0 AND @ks_equiv4 = 0, 'ALTER TABLE gruppi ADD INDEX IX_gruppi_CategorieId (CategorieId), ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_gruppi_CategorieId: gia presente o equivalente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome5 = 0 AND @ks_equiv5 = 0, 'ALTER TABLE sottogruppi ADD INDEX IX_sottogruppi_IdPadre (IdPadre), ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_sottogruppi_IdPadre: gia presente o equivalente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome6 = 0 AND @ks_equiv6 = 0, 'ALTER TABLE sottogruppi ADD INDEX IX_sottogruppi_CategorieId (CategorieId), ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_sottogruppi_CategorieId: gia presente o equivalente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND INDEX_NAME <> 'IX_categorie_SettoriId');
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_tipologie_CategorieId');
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_gruppi_IdPadre');
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_gruppi_CategorieId');
SET @ks_col5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre');
SET @ks_giusto5 = IF(@ks_nome5 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_sottogruppi_IdPadre');
SET @ks_col6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId');
SET @ks_giusto6 = IF(@ks_nome6 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_sottogruppi_CategorieId');
SELECT IF(@ks_giusto1 = 1, 'IX_categorie_SettoriId', IF(@ks_nome1 = 0 AND @ks_equiv1 > 0, 'equivalente', IF(@ks_nome1 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS categorie_SettoriId,
       IF(@ks_giusto2 = 1, 'IX_tipologie_CategorieId', IF(@ks_nome2 = 0 AND @ks_equiv2 > 0, 'equivalente', IF(@ks_nome2 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS tipologie_CategorieId,
       IF(@ks_giusto3 = 1, 'IX_gruppi_IdPadre', IF(@ks_nome3 = 0 AND @ks_equiv3 > 0, 'equivalente', IF(@ks_nome3 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS gruppi_IdPadre,
       IF(@ks_giusto4 = 1, 'IX_gruppi_CategorieId', IF(@ks_nome4 = 0 AND @ks_equiv4 > 0, 'equivalente', IF(@ks_nome4 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS gruppi_CategorieId,
       IF(@ks_giusto5 = 1, 'IX_sottogruppi_IdPadre', IF(@ks_nome5 = 0 AND @ks_equiv5 > 0, 'equivalente', IF(@ks_nome5 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS sottogruppi_IdPadre,
       IF(@ks_giusto6 = 1, 'IX_sottogruppi_CategorieId', IF(@ks_nome6 = 0 AND @ks_equiv6 > 0, 'equivalente', IF(@ks_nome6 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS sottogruppi_CategorieId,
       IF((@ks_giusto1 = 1 OR (@ks_nome1 = 0 AND @ks_equiv1 > 0)) AND (@ks_giusto2 = 1 OR (@ks_nome2 = 0 AND @ks_equiv2 > 0)) AND (@ks_giusto3 = 1 OR (@ks_nome3 = 0 AND @ks_equiv3 > 0)) AND (@ks_giusto4 = 1 OR (@ks_nome4 = 0 AND @ks_equiv4 > 0)) AND (@ks_giusto5 = 1 OR (@ks_nome5 = 0 AND @ks_equiv5 > 0)) AND (@ks_giusto6 = 1 OR (@ks_nome6 = 0 AND @ks_equiv6 > 0)), 'ANAGRAFICHE_INDICI_FORWARD_OK', 'STOP: controllare') AS Esito;
SET SESSION lock_wait_timeout = COALESCE(@ks_lwt, @@SESSION.lock_wait_timeout);
SET @ks_lwt = NULL;
SET @ks_col1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_col2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_col3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_col4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_col5 = NULL;
SET @ks_nome5 = NULL;
SET @ks_giusto5 = NULL;
SET @ks_equiv5 = NULL;
SET @ks_col6 = NULL;
SET @ks_nome6 = NULL;
SET @ks_giusto6 = NULL;
SET @ks_equiv6 = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
```

## 20261219_DB_ANAGRAFICHE_INDICI_1A_verify.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A (verify, SOLA LETTURA). Esito atteso: ANAGRAFICHE_INDICI_VERIFY_OK.
-- Per ogni colonna: l'indice IX_... sulla colonna giusta (non unico, colonna in testa) oppure un indice equivalente con un altro nome.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND INDEX_NAME <> 'IX_categorie_SettoriId');
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_tipologie_CategorieId');
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_gruppi_IdPadre');
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_gruppi_CategorieId');
SET @ks_col5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre');
SET @ks_giusto5 = IF(@ks_nome5 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_sottogruppi_IdPadre');
SET @ks_col6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId');
SET @ks_giusto6 = IF(@ks_nome6 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_sottogruppi_CategorieId');
SELECT IF(@ks_giusto1 = 1, 'IX_categorie_SettoriId', IF(@ks_nome1 = 0 AND @ks_equiv1 > 0, 'equivalente', IF(@ks_nome1 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS categorie_SettoriId,
       IF(@ks_giusto2 = 1, 'IX_tipologie_CategorieId', IF(@ks_nome2 = 0 AND @ks_equiv2 > 0, 'equivalente', IF(@ks_nome2 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS tipologie_CategorieId,
       IF(@ks_giusto3 = 1, 'IX_gruppi_IdPadre', IF(@ks_nome3 = 0 AND @ks_equiv3 > 0, 'equivalente', IF(@ks_nome3 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS gruppi_IdPadre,
       IF(@ks_giusto4 = 1, 'IX_gruppi_CategorieId', IF(@ks_nome4 = 0 AND @ks_equiv4 > 0, 'equivalente', IF(@ks_nome4 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS gruppi_CategorieId,
       IF(@ks_giusto5 = 1, 'IX_sottogruppi_IdPadre', IF(@ks_nome5 = 0 AND @ks_equiv5 > 0, 'equivalente', IF(@ks_nome5 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS sottogruppi_IdPadre,
       IF(@ks_giusto6 = 1, 'IX_sottogruppi_CategorieId', IF(@ks_nome6 = 0 AND @ks_equiv6 > 0, 'equivalente', IF(@ks_nome6 = 0, 'manca', 'NOME SU ALTRA COLONNA'))) AS sottogruppi_CategorieId,
       IF((@ks_giusto1 = 1 OR (@ks_nome1 = 0 AND @ks_equiv1 > 0)) AND (@ks_giusto2 = 1 OR (@ks_nome2 = 0 AND @ks_equiv2 > 0)) AND (@ks_giusto3 = 1 OR (@ks_nome3 = 0 AND @ks_equiv3 > 0)) AND (@ks_giusto4 = 1 OR (@ks_nome4 = 0 AND @ks_equiv4 > 0)) AND (@ks_giusto5 = 1 OR (@ks_nome5 = 0 AND @ks_equiv5 > 0)) AND (@ks_giusto6 = 1 OR (@ks_nome6 = 0 AND @ks_equiv6 > 0)), 'ANAGRAFICHE_INDICI_VERIFY_OK', 'STOP: indici non a posto') AS Esito;
SET SESSION lock_wait_timeout = COALESCE(@ks_lwt, @@SESSION.lock_wait_timeout);
SET @ks_lwt = NULL;
SET @ks_col1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_col2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_col3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_col4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_col5 = NULL;
SET @ks_nome5 = NULL;
SET @ks_giusto5 = NULL;
SET @ks_equiv5 = NULL;
SET @ks_col6 = NULL;
SET @ks_nome6 = NULL;
SET @ks_giusto6 = NULL;
SET @ks_equiv6 = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
```

## 20261219_DB_ANAGRAFICHE_INDICI_1A_rollback.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A (rollback). Toglie SOLO gli indici IX_... creati dal forward; non tocca indici con altri nomi.
-- Serve la conferma nella stessa sessione, prima dello script: SET @KeepStoreConfirmIndiciRollback = 1;
-- Si ferma se una chiave esterna usa una di queste colonne (va tolta prima) o se un nome IX_... e su un'altra colonna.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND INDEX_NAME <> 'IX_categorie_SettoriId');
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_tipologie_CategorieId');
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_gruppi_IdPadre');
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_gruppi_CategorieId');
SET @ks_col5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre');
SET @ks_giusto5 = IF(@ks_nome5 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_sottogruppi_IdPadre');
SET @ks_col6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId');
SET @ks_giusto6 = IF(@ks_nome6 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_sottogruppi_CategorieId');
SET @ks_fk1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @ks_fk2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @ks_fk3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @ks_fk4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @ks_fk5 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @ks_fk6 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL);
SET @ks_pre = IF(COALESCE(@KeepStoreConfirmIndiciRollback, 0) = 1 AND (@ks_nome1 = 0 OR @ks_giusto1 = 1) AND (@ks_nome2 = 0 OR @ks_giusto2 = 1) AND (@ks_nome3 = 0 OR @ks_giusto3 = 1) AND (@ks_nome4 = 0 OR @ks_giusto4 = 1) AND (@ks_nome5 = 0 OR @ks_giusto5 = 1) AND (@ks_nome6 = 0 OR @ks_giusto6 = 1) AND @ks_fk1 = 0 AND @ks_fk2 = 0 AND @ks_fk3 = 0 AND @ks_fk4 = 0 AND @ks_fk5 = 0 AND @ks_fk6 = 0, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_lwt = @@SESSION.lock_wait_timeout;
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto1 = 1, 'ALTER TABLE categorie DROP INDEX IX_categorie_SettoriId, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_categorie_SettoriId: assente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto2 = 1, 'ALTER TABLE tipologie DROP INDEX IX_tipologie_CategorieId, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_tipologie_CategorieId: assente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto3 = 1, 'ALTER TABLE gruppi DROP INDEX IX_gruppi_IdPadre, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_gruppi_IdPadre: assente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto4 = 1, 'ALTER TABLE gruppi DROP INDEX IX_gruppi_CategorieId, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_gruppi_CategorieId: assente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto5 = 1, 'ALTER TABLE sottogruppi DROP INDEX IX_sottogruppi_IdPadre, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_sottogruppi_IdPadre: assente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto6 = 1, 'ALTER TABLE sottogruppi DROP INDEX IX_sottogruppi_CategorieId, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''IX_sottogruppi_CategorieId: assente'' AS Indice', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_INDICI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND INDEX_NAME = 'IX_categorie_SettoriId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId' AND INDEX_NAME <> 'IX_categorie_SettoriId');
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND INDEX_NAME = 'IX_tipologie_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_tipologie_CategorieId');
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_gruppi_IdPadre');
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND INDEX_NAME = 'IX_gruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_gruppi_CategorieId');
SET @ks_col5 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre');
SET @ks_nome5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre');
SET @ks_giusto5 = IF(@ks_nome5 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_IdPadre' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv5 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre' AND INDEX_NAME <> 'IX_sottogruppi_IdPadre');
SET @ks_col6 = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'CategorieId');
SET @ks_nome6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId');
SET @ks_giusto6 = IF(@ks_nome6 = 1 AND (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND INDEX_NAME = 'IX_sottogruppi_CategorieId' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND NON_UNIQUE = 1) = 1, 1, 0);
SET @ks_equiv6 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId' AND INDEX_NAME <> 'IX_sottogruppi_CategorieId');
SELECT IF(@ks_nome1 = 0 AND @ks_nome2 = 0 AND @ks_nome3 = 0 AND @ks_nome4 = 0 AND @ks_nome5 = 0 AND @ks_nome6 = 0, 'ANAGRAFICHE_INDICI_ROLLBACK_OK', 'STOP: controllare') AS Esito;
SET SESSION lock_wait_timeout = COALESCE(@ks_lwt, @@SESSION.lock_wait_timeout);
SET @ks_lwt = NULL;
SET @ks_col1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_col2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_col3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_col4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_col5 = NULL;
SET @ks_nome5 = NULL;
SET @ks_giusto5 = NULL;
SET @ks_equiv5 = NULL;
SET @ks_col6 = NULL;
SET @ks_nome6 = NULL;
SET @ks_giusto6 = NULL;
SET @ks_equiv6 = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_fk1 = NULL;
SET @ks_fk2 = NULL;
SET @ks_fk3 = NULL;
SET @ks_fk4 = NULL;
SET @ks_fk5 = NULL;
SET @ks_fk6 = NULL;
SET @KeepStoreConfirmIndiciRollback = NULL;
```
