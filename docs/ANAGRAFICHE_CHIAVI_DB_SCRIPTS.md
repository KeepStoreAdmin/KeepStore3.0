# Script `DB-ANAGRAFICHE-INDICI-FK-1A`: chiavi esterne sulla gerarchia delle anagrafiche (parte 2, chiavi)

Richiesta del PO del 19/12/2026: «prepara indici e chiavi esterne per le anagrafiche»; sì del PO alle chiavi, con la cancellazione delle tipologie di prova orfane («Sì, prepara le chiavi»). Prima si eseguono gli [script degli indici](ANAGRAFICHE_INDICI_DB_SCRIPTS.md): senza gli indici questi script si fermano.

**Che cosa fa.** Aggiunge quattro chiavi esterne, così il database stesso impedisce di cancellare un padre ancora usato o di salvare un figlio con un padre che non esiste:

| Tabella | Colonna | Padre | Chiave |
| --- | --- | --- | --- |
| categorie | SettoriId | settori | `FK_categorie_SettoriId` |
| tipologie | CategorieId | categorie | `FK_tipologie_CategorieId` |
| gruppi | IdPadre | tipologie | `FK_gruppi_IdPadre` |
| sottogruppi | IdPadre | gruppi | `FK_sottogruppi_IdPadre` |

Tutte `ON DELETE RESTRICT ON UPDATE RESTRICT`: nessuna cancellazione a cascata. Prima della chiave sulle tipologie, il forward copia nella tabella `keepstore_backup_tipologie_orfane` e poi toglie le tipologie **orfane** (la loro categoria non esiste più) **che nulla usa** (articoli, gruppi, offerte, buoni, filtri delle esportazioni, configuratore, vettori, predefiniti). Su taikun (misura sul LAB, copia del 07/12) sono 3, tutte di prova: 391 «TEST TIPOLOGIA», 392 «TEST TIPOLOGIA 2», 434 «test 2 tipologie». La copia resta nel database finché non si esegue il rollback.

**Che cosa cambia nel gestionale.** Le maschere lasciano scegliere solo padri esistenti; cambia un solo caso: oggi un gruppo creato dalla scheda articolo (F5) con la tipologia «nessuna», o una categoria lasciata senza settore, si salva con -1; con le chiavi il salvataggio viene rifiutato con «Salvataggio dati non riuscito» e non si salva nulla di quella schermata (il programma non si chiude). Le chiavi **non** riguardano gli articoli (lì -1 e 0 vogliono dire «nessuno») né le colonne `CategorieId` copiate in gruppi e sottogruppi. La procedura di svuotamento del database (`SvuotaDb`, oggi disattivata nel gestionale) con le chiavi non potrebbe più usare `TRUNCATE` sulle tabelle padre.

**Senza fermare il sito.** MySQL aggiunge una chiave esterna solo ricopiando la tabella (`ALGORITHM=COPY, LOCK=SHARED`): durante la copia la tabella si legge ma non si scrive; su queste tabelle (meno di mille righe) dura millisecondi. Con `lock_wait_timeout = 10` lo script si ferma da solo in circa 10 secondi se una transazione tiene la tabella: basta rilanciarlo più tardi, ciò che è già fatto non si rifà. Meglio in un orario di poco traffico.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (titolo della finestra `ks_taikun@...`), mai come `ADMINROOT`, con «Halt on error» attivo. Servono a `ks_taikun` i privilegi `ALTER`, `CREATE`, `DELETE`, `INSERT`, `REFERENCES` e `SELECT` sullo schema (per il rollback `ALTER`, `DROP`, `INSERT`, `SELECT`): il preflight li controlla (`PrivilegiOk`) e si ferma se ne manca uno; non ripiegare su `ADMINROOT`, avvisare Claude.

**Altri database (Enzo).** Gli stessi script, cambiando soltanto le due righe dei parametri. Se trovano categorie senza settore, gruppi senza tipologia, sottogruppi senza gruppo o tipologie orfane ancora usate, si fermano senza scrivere: quei dati vanno sistemati prima. Una chiave equivalente con un altro nome si lascia com'è.

**Ordine:** indici (preflight, forward, verify) → chiavi: preflight (sola lettura, esito `ANAGRAFICHE_CHIAVI_PREFLIGHT_OK`, mostra le tipologie orfane da togliere) → forward (`ANAGRAFICHE_CHIAVI_FORWARD_OK`) → verify (`ANAGRAFICHE_CHIAVI_VERIFY_OK`). Ritorno indietro: rollback delle chiavi, con la conferma `SET @KeepStoreConfirmChiaviRollback = 1;` eseguita prima nella stessa sessione (`ANAGRAFICHE_CHIAVI_ROLLBACK_OK`, rimette le tipologie tolte), poi se serve quello degli indici.

Prova: `Tools/Test-AnagraficheChiavi.ps1` (regole degli script, mutanti, LAB MySQL 8.4 con ritorno identico).

## 20261219_DB_ANAGRAFICHE_CHIAVI_1A_preflight.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A, chiavi esterne (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1, PrivilegiOk = 1, IndiciOk = 1, gli orfani a 0 (tranne le tipologie orfane non usate,
-- che il forward copia e toglie) e ANAGRAFICHE_CHIAVI_PREFLIGHT_OK. Per ogni chiave: da creare, FK_... (gia creata) o equivalente.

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
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'settori' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'categorie' AND f.COLUMN_NAME = 'SettoriId');
SET @ks_idx1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND k.TABLE_NAME = 'categorie' AND k.COLUMN_NAME = 'SettoriId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'settori' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME = 'settori' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_categorie_SettoriId');
SET @ks_orf1 = (SELECT COUNT(*) FROM categorie t WHERE t.SettoriId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM settori p WHERE p.id = t.SettoriId));
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'categorie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'tipologie' AND f.COLUMN_NAME = 'CategorieId');
SET @ks_idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND k.TABLE_NAME = 'tipologie' AND k.COLUMN_NAME = 'CategorieId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'categorie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME = 'categorie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_tipologie_CategorieId');
SET @ks_orf2 = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie p WHERE p.id = t.CategorieId));
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'tipologie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'gruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND k.TABLE_NAME = 'gruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'tipologie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'tipologie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_gruppi_IdPadre');
SET @ks_orf3 = (SELECT COUNT(*) FROM gruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM tipologie p WHERE p.id = t.IdPadre));
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'gruppi' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'sottogruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND k.TABLE_NAME = 'sottogruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'gruppi' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'gruppi' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_sottogruppi_IdPadre');
SET @ks_orf4 = (SELECT COUNT(*) FROM sottogruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM gruppi p WHERE p.id = t.IdPadre));
SET @ks_orfusate = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND (EXISTS (SELECT 1 FROM gruppi x WHERE x.IdPadre = t.id) OR EXISTS (SELECT 1 FROM articoli x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_correlati x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_tag x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM buoni_sconti_righe x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM configuratoredettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM export_filtri x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM offertedettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM vettori_operazioni x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM xdefault x WHERE TRIM(x.ValoreDefault) = CAST(t.id AS CHAR))));
SET @ks_bak = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_backup_tipologie_orfane');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'CREATE', 'DELETE', 'INSERT', 'REFERENCES', 'SELECT'));
SET @ks_pre = IF(@ks_col1 = 1 AND @ks_col2 = 1 AND @ks_col3 = 1 AND @ks_col4 = 1 AND @ks_idx1 > 0 AND @ks_idx2 > 0 AND @ks_idx3 > 0 AND @ks_idx4 > 0 AND (@ks_nome1 = 0 OR @ks_giusto1 = 1) AND (@ks_nome2 = 0 OR @ks_giusto2 = 1) AND (@ks_nome3 = 0 OR @ks_giusto3 = 1) AND (@ks_nome4 = 0 OR @ks_giusto4 = 1) AND @ks_orf1 = 0 AND @ks_orf3 = 0 AND @ks_orf4 = 0 AND @ks_orfusate = 0 AND @ks_priv = 6, 1, 0);
SELECT IF(@ks_priv = 6, 1, 0) AS PrivilegiOk,
       IF(@ks_idx1 > 0 AND @ks_idx2 > 0 AND @ks_idx3 > 0 AND @ks_idx4 > 0, 1, 0) AS IndiciOk,
       IF(@ks_col1 = 1 AND @ks_col2 = 1 AND @ks_col3 = 1 AND @ks_col4 = 1, 1, 0) AS ColonneOk,
       IF(@ks_giusto1 = 1, 'FK_categorie_SettoriId', IF(@ks_nome1 = 0 AND @ks_equiv1 > 0, 'equivalente', IF(@ks_nome1 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS categorie_SettoriId,
       IF(@ks_giusto2 = 1, 'FK_tipologie_CategorieId', IF(@ks_nome2 = 0 AND @ks_equiv2 > 0, 'equivalente', IF(@ks_nome2 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS tipologie_CategorieId,
       IF(@ks_giusto3 = 1, 'FK_gruppi_IdPadre', IF(@ks_nome3 = 0 AND @ks_equiv3 > 0, 'equivalente', IF(@ks_nome3 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS gruppi_IdPadre,
       IF(@ks_giusto4 = 1, 'FK_sottogruppi_IdPadre', IF(@ks_nome4 = 0 AND @ks_equiv4 > 0, 'equivalente', IF(@ks_nome4 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS sottogruppi_IdPadre,
       @ks_orf1 AS CategorieSenzaSettore, @ks_orf2 AS TipologieOrfaneDaTogliere, @ks_orfusate AS TipologieOrfaneUsate,
       @ks_orf3 AS GruppiSenzaTipologia, @ks_orf4 AS SottogruppiSenzaGruppo,
       (SELECT COALESCE(GROUP_CONCAT(CONCAT(t.id, ' ', COALESCE(t.Descrizione, '')) ORDER BY t.id SEPARATOR ', '), '-') FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId)) AS TipologieOrfane,
       IF(@ks_pre = 1, 'ANAGRAFICHE_CHIAVI_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_col1 = NULL;
SET @ks_idx1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_orf1 = NULL;
SET @ks_col2 = NULL;
SET @ks_idx2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_orf2 = NULL;
SET @ks_col3 = NULL;
SET @ks_idx3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_orf3 = NULL;
SET @ks_col4 = NULL;
SET @ks_idx4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_orf4 = NULL;
SET @ks_orfusate = NULL;
SET @ks_bak = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_fkc = NULL;
SET @ks_lwt = NULL;
```

## 20261219_DB_ANAGRAFICHE_CHIAVI_1A_forward.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A, chiavi esterne (forward). Da eseguire DOPO gli indici (docs/ANAGRAFICHE_INDICI_DB_SCRIPTS.md).
-- 1) Copia le tipologie orfane (categoria inesistente) non usate da nulla nella tabella keepstore_backup_tipologie_orfane e le toglie.
-- 2) Aggiunge quattro chiavi esterne ON DELETE RESTRICT: categorie.SettoriId, tipologie.CategorieId, gruppi.IdPadre, sottogruppi.IdPadre.
-- Le chiavi esterne si aggiungono solo con ALGORITHM=COPY, LOCK=SHARED: la tabella resta leggibile, le scritture aspettano la copia
-- (millisecondi su queste tabelle). lock_wait_timeout = 10: se una transazione tiene la tabella lo script si ferma in circa 10 secondi.
-- foreign_key_checks = 1 per tutta l'esecuzione, cosi MySQL controlla anche le righe gia presenti; alla fine torna al valore di prima.
-- Si ferma senza scrivere se mancano gli indici, se ci sono righe orfane (o tipologie orfane usate) o se un nome FK_ ha un'altra definizione.
-- Rilanciabile: cio che esiste gia non si rifa; una chiave equivalente con un altro nome si lascia com'e.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'settori' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'categorie' AND f.COLUMN_NAME = 'SettoriId');
SET @ks_idx1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND k.TABLE_NAME = 'categorie' AND k.COLUMN_NAME = 'SettoriId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'settori' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME = 'settori' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_categorie_SettoriId');
SET @ks_orf1 = (SELECT COUNT(*) FROM categorie t WHERE t.SettoriId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM settori p WHERE p.id = t.SettoriId));
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'categorie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'tipologie' AND f.COLUMN_NAME = 'CategorieId');
SET @ks_idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND k.TABLE_NAME = 'tipologie' AND k.COLUMN_NAME = 'CategorieId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'categorie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME = 'categorie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_tipologie_CategorieId');
SET @ks_orf2 = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie p WHERE p.id = t.CategorieId));
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'tipologie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'gruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND k.TABLE_NAME = 'gruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'tipologie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'tipologie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_gruppi_IdPadre');
SET @ks_orf3 = (SELECT COUNT(*) FROM gruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM tipologie p WHERE p.id = t.IdPadre));
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'gruppi' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'sottogruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND k.TABLE_NAME = 'sottogruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'gruppi' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'gruppi' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_sottogruppi_IdPadre');
SET @ks_orf4 = (SELECT COUNT(*) FROM sottogruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM gruppi p WHERE p.id = t.IdPadre));
SET @ks_orfusate = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND (EXISTS (SELECT 1 FROM gruppi x WHERE x.IdPadre = t.id) OR EXISTS (SELECT 1 FROM articoli x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_correlati x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_tag x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM buoni_sconti_righe x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM configuratoredettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM export_filtri x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM offertedettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM vettori_operazioni x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM xdefault x WHERE TRIM(x.ValoreDefault) = CAST(t.id AS CHAR))));
SET @ks_bak = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_backup_tipologie_orfane');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'CREATE', 'DELETE', 'INSERT', 'REFERENCES', 'SELECT'));
SET @ks_pre = IF(@ks_col1 = 1 AND @ks_col2 = 1 AND @ks_col3 = 1 AND @ks_col4 = 1 AND @ks_idx1 > 0 AND @ks_idx2 > 0 AND @ks_idx3 > 0 AND @ks_idx4 > 0 AND (@ks_nome1 = 0 OR @ks_giusto1 = 1) AND (@ks_nome2 = 0 OR @ks_giusto2 = 1) AND (@ks_nome3 = 0 OR @ks_giusto3 = 1) AND (@ks_nome4 = 0 OR @ks_giusto4 = 1) AND @ks_orf1 = 0 AND @ks_orf3 = 0 AND @ks_orf4 = 0 AND @ks_orfusate = 0 AND @ks_priv = 6, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_fkc = @@SESSION.foreign_key_checks;
SET SESSION foreign_key_checks = 1;
SET @ks_lwt = @@SESSION.lock_wait_timeout;
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_orf2 > 0, 'CREATE TABLE IF NOT EXISTS keepstore_backup_tipologie_orfane LIKE tipologie', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''nessuna tipologia orfana da copiare'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_orf2 > 0, 'INSERT INTO keepstore_backup_tipologie_orfane SELECT t.* FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND NOT EXISTS (SELECT 1 FROM keepstore_backup_tipologie_orfane b WHERE b.id = t.id)', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''nessuna tipologia orfana da copiare'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_orf2 > 0, 'DELETE FROM tipologie WHERE id IN (SELECT id FROM keepstore_backup_tipologie_orfane) AND CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = tipologie.CategorieId) AND NOT EXISTS (SELECT 1 FROM gruppi g WHERE g.IdPadre = tipologie.id)', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''nessuna tipologia orfana da togliere'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome1 = 0 AND @ks_equiv1 = 0, 'ALTER TABLE categorie ADD CONSTRAINT FK_categorie_SettoriId FOREIGN KEY (SettoriId) REFERENCES settori (id) ON DELETE RESTRICT ON UPDATE RESTRICT, ALGORITHM=COPY, LOCK=SHARED', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_categorie_SettoriId: gia presente o equivalente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome2 = 0 AND @ks_equiv2 = 0, 'ALTER TABLE tipologie ADD CONSTRAINT FK_tipologie_CategorieId FOREIGN KEY (CategorieId) REFERENCES categorie (id) ON DELETE RESTRICT ON UPDATE RESTRICT, ALGORITHM=COPY, LOCK=SHARED', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_tipologie_CategorieId: gia presente o equivalente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome3 = 0 AND @ks_equiv3 = 0, 'ALTER TABLE gruppi ADD CONSTRAINT FK_gruppi_IdPadre FOREIGN KEY (IdPadre) REFERENCES tipologie (id) ON DELETE RESTRICT ON UPDATE RESTRICT, ALGORITHM=COPY, LOCK=SHARED', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_gruppi_IdPadre: gia presente o equivalente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_nome4 = 0 AND @ks_equiv4 = 0, 'ALTER TABLE sottogruppi ADD CONSTRAINT FK_sottogruppi_IdPadre FOREIGN KEY (IdPadre) REFERENCES gruppi (id) ON DELETE RESTRICT ON UPDATE RESTRICT, ALGORITHM=COPY, LOCK=SHARED', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_sottogruppi_IdPadre: gia presente o equivalente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION foreign_key_checks = COALESCE(@ks_fkc, @@SESSION.foreign_key_checks);
SET SESSION lock_wait_timeout = COALESCE(@ks_lwt, @@SESSION.lock_wait_timeout);
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'settori' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'categorie' AND f.COLUMN_NAME = 'SettoriId');
SET @ks_idx1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND k.TABLE_NAME = 'categorie' AND k.COLUMN_NAME = 'SettoriId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'settori' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME = 'settori' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_categorie_SettoriId');
SET @ks_orf1 = (SELECT COUNT(*) FROM categorie t WHERE t.SettoriId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM settori p WHERE p.id = t.SettoriId));
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'categorie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'tipologie' AND f.COLUMN_NAME = 'CategorieId');
SET @ks_idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND k.TABLE_NAME = 'tipologie' AND k.COLUMN_NAME = 'CategorieId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'categorie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME = 'categorie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_tipologie_CategorieId');
SET @ks_orf2 = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie p WHERE p.id = t.CategorieId));
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'tipologie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'gruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND k.TABLE_NAME = 'gruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'tipologie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'tipologie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_gruppi_IdPadre');
SET @ks_orf3 = (SELECT COUNT(*) FROM gruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM tipologie p WHERE p.id = t.IdPadre));
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'gruppi' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'sottogruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND k.TABLE_NAME = 'sottogruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'gruppi' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'gruppi' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_sottogruppi_IdPadre');
SET @ks_orf4 = (SELECT COUNT(*) FROM sottogruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM gruppi p WHERE p.id = t.IdPadre));
SET @ks_orfusate = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND (EXISTS (SELECT 1 FROM gruppi x WHERE x.IdPadre = t.id) OR EXISTS (SELECT 1 FROM articoli x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_correlati x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_tag x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM buoni_sconti_righe x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM configuratoredettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM export_filtri x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM offertedettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM vettori_operazioni x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM xdefault x WHERE TRIM(x.ValoreDefault) = CAST(t.id AS CHAR))));
SET @ks_bak = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_backup_tipologie_orfane');
SELECT IF(@ks_giusto1 = 1, 'FK_categorie_SettoriId', IF(@ks_nome1 = 0 AND @ks_equiv1 > 0, 'equivalente', IF(@ks_nome1 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS categorie_SettoriId,
       IF(@ks_giusto2 = 1, 'FK_tipologie_CategorieId', IF(@ks_nome2 = 0 AND @ks_equiv2 > 0, 'equivalente', IF(@ks_nome2 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS tipologie_CategorieId,
       IF(@ks_giusto3 = 1, 'FK_gruppi_IdPadre', IF(@ks_nome3 = 0 AND @ks_equiv3 > 0, 'equivalente', IF(@ks_nome3 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS gruppi_IdPadre,
       IF(@ks_giusto4 = 1, 'FK_sottogruppi_IdPadre', IF(@ks_nome4 = 0 AND @ks_equiv4 > 0, 'equivalente', IF(@ks_nome4 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS sottogruppi_IdPadre,
       IF((@ks_giusto1 = 1 OR (@ks_nome1 = 0 AND @ks_equiv1 > 0)) AND (@ks_giusto2 = 1 OR (@ks_nome2 = 0 AND @ks_equiv2 > 0)) AND (@ks_giusto3 = 1 OR (@ks_nome3 = 0 AND @ks_equiv3 > 0)) AND (@ks_giusto4 = 1 OR (@ks_nome4 = 0 AND @ks_equiv4 > 0)) AND @ks_orf1 = 0 AND @ks_orf2 = 0 AND @ks_orf3 = 0 AND @ks_orf4 = 0, 'ANAGRAFICHE_CHIAVI_FORWARD_OK', 'STOP: controllare') AS Esito;
SET @ks_col1 = NULL;
SET @ks_idx1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_orf1 = NULL;
SET @ks_col2 = NULL;
SET @ks_idx2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_orf2 = NULL;
SET @ks_col3 = NULL;
SET @ks_idx3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_orf3 = NULL;
SET @ks_col4 = NULL;
SET @ks_idx4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_orf4 = NULL;
SET @ks_orfusate = NULL;
SET @ks_bak = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_fkc = NULL;
SET @ks_lwt = NULL;
```

## 20261219_DB_ANAGRAFICHE_CHIAVI_1A_verify.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A, chiavi esterne (verify, SOLA LETTURA). Esito atteso: ANAGRAFICHE_CHIAVI_VERIFY_OK.
-- Per ogni colonna: la chiave FK_... (una colonna, verso id del padre, RESTRICT) oppure una chiave equivalente con un altro nome; nessun orfano.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'settori' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'categorie' AND f.COLUMN_NAME = 'SettoriId');
SET @ks_idx1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND k.TABLE_NAME = 'categorie' AND k.COLUMN_NAME = 'SettoriId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'settori' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME = 'settori' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_categorie_SettoriId');
SET @ks_orf1 = (SELECT COUNT(*) FROM categorie t WHERE t.SettoriId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM settori p WHERE p.id = t.SettoriId));
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'categorie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'tipologie' AND f.COLUMN_NAME = 'CategorieId');
SET @ks_idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND k.TABLE_NAME = 'tipologie' AND k.COLUMN_NAME = 'CategorieId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'categorie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME = 'categorie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_tipologie_CategorieId');
SET @ks_orf2 = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie p WHERE p.id = t.CategorieId));
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'tipologie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'gruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND k.TABLE_NAME = 'gruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'tipologie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'tipologie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_gruppi_IdPadre');
SET @ks_orf3 = (SELECT COUNT(*) FROM gruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM tipologie p WHERE p.id = t.IdPadre));
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'gruppi' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'sottogruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND k.TABLE_NAME = 'sottogruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'gruppi' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'gruppi' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_sottogruppi_IdPadre');
SET @ks_orf4 = (SELECT COUNT(*) FROM sottogruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM gruppi p WHERE p.id = t.IdPadre));
SET @ks_orfusate = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND (EXISTS (SELECT 1 FROM gruppi x WHERE x.IdPadre = t.id) OR EXISTS (SELECT 1 FROM articoli x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_correlati x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_tag x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM buoni_sconti_righe x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM configuratoredettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM export_filtri x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM offertedettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM vettori_operazioni x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM xdefault x WHERE TRIM(x.ValoreDefault) = CAST(t.id AS CHAR))));
SET @ks_bak = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_backup_tipologie_orfane');
SELECT IF(@ks_giusto1 = 1, 'FK_categorie_SettoriId', IF(@ks_nome1 = 0 AND @ks_equiv1 > 0, 'equivalente', IF(@ks_nome1 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS categorie_SettoriId,
       IF(@ks_giusto2 = 1, 'FK_tipologie_CategorieId', IF(@ks_nome2 = 0 AND @ks_equiv2 > 0, 'equivalente', IF(@ks_nome2 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS tipologie_CategorieId,
       IF(@ks_giusto3 = 1, 'FK_gruppi_IdPadre', IF(@ks_nome3 = 0 AND @ks_equiv3 > 0, 'equivalente', IF(@ks_nome3 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS gruppi_IdPadre,
       IF(@ks_giusto4 = 1, 'FK_sottogruppi_IdPadre', IF(@ks_nome4 = 0 AND @ks_equiv4 > 0, 'equivalente', IF(@ks_nome4 = 0, 'da creare', 'NOME CON ALTRA DEFINIZIONE'))) AS sottogruppi_IdPadre,
       @ks_bak AS CopiaTipologieOrfane,
       IF((@ks_giusto1 = 1 OR (@ks_nome1 = 0 AND @ks_equiv1 > 0)) AND (@ks_giusto2 = 1 OR (@ks_nome2 = 0 AND @ks_equiv2 > 0)) AND (@ks_giusto3 = 1 OR (@ks_nome3 = 0 AND @ks_equiv3 > 0)) AND (@ks_giusto4 = 1 OR (@ks_nome4 = 0 AND @ks_equiv4 > 0)) AND @ks_orf1 = 0 AND @ks_orf2 = 0 AND @ks_orf3 = 0 AND @ks_orf4 = 0, 'ANAGRAFICHE_CHIAVI_VERIFY_OK', 'STOP: chiavi non a posto') AS Esito;
SET @ks_col1 = NULL;
SET @ks_idx1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_orf1 = NULL;
SET @ks_col2 = NULL;
SET @ks_idx2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_orf2 = NULL;
SET @ks_col3 = NULL;
SET @ks_idx3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_orf3 = NULL;
SET @ks_col4 = NULL;
SET @ks_idx4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_orf4 = NULL;
SET @ks_orfusate = NULL;
SET @ks_bak = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_fkc = NULL;
SET @ks_lwt = NULL;
```

## 20261219_DB_ANAGRAFICHE_CHIAVI_1A_rollback.sql

```sql
-- DB-ANAGRAFICHE-INDICI-FK-1A, chiavi esterne (rollback). Toglie SOLO le quattro chiavi FK_... create dal forward, poi rimette le
-- tipologie orfane dalla copia keepstore_backup_tipologie_orfane e toglie la copia. Non tocca chiavi con altri nomi.
-- Serve la conferma nella stessa sessione, prima dello script: SET @KeepStoreConfirmChiaviRollback = 1;
-- Si ferma se un nome FK_ ha un'altra definizione, se una tipologia della copia e gia tornata in tabella o se una chiave con un altro
-- nome sulle tipologie impedirebbe di rimetterle. Dopo questo rollback si puo eseguire quello degli indici.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente, si ferma se l'utente o il database sono diversi (confronto esatto).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'settori' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'categorie' AND f.COLUMN_NAME = 'SettoriId');
SET @ks_idx1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND k.TABLE_NAME = 'categorie' AND k.COLUMN_NAME = 'SettoriId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'settori' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME = 'settori' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_categorie_SettoriId');
SET @ks_orf1 = (SELECT COUNT(*) FROM categorie t WHERE t.SettoriId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM settori p WHERE p.id = t.SettoriId));
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'categorie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'tipologie' AND f.COLUMN_NAME = 'CategorieId');
SET @ks_idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND k.TABLE_NAME = 'tipologie' AND k.COLUMN_NAME = 'CategorieId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'categorie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME = 'categorie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_tipologie_CategorieId');
SET @ks_orf2 = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie p WHERE p.id = t.CategorieId));
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'tipologie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'gruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND k.TABLE_NAME = 'gruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'tipologie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'tipologie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_gruppi_IdPadre');
SET @ks_orf3 = (SELECT COUNT(*) FROM gruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM tipologie p WHERE p.id = t.IdPadre));
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'gruppi' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'sottogruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND k.TABLE_NAME = 'sottogruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'gruppi' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'gruppi' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_sottogruppi_IdPadre');
SET @ks_orf4 = (SELECT COUNT(*) FROM sottogruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM gruppi p WHERE p.id = t.IdPadre));
SET @ks_orfusate = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND (EXISTS (SELECT 1 FROM gruppi x WHERE x.IdPadre = t.id) OR EXISTS (SELECT 1 FROM articoli x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_correlati x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_tag x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM buoni_sconti_righe x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM configuratoredettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM export_filtri x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM offertedettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM vettori_operazioni x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM xdefault x WHERE TRIM(x.ValoreDefault) = CAST(t.id AS CHAR))));
SET @ks_bak = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_backup_tipologie_orfane');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('ALTER', 'DROP', 'INSERT', 'SELECT'));
SET @ks_ritorno = IF(@ks_bak = 0, 0, 1);
SET @ks_s = IF(@ks_bak = 0, 'SELECT 0 INTO @ks_dentro', 'SELECT COUNT(*) INTO @ks_dentro FROM keepstore_backup_tipologie_orfane b WHERE EXISTS (SELECT 1 FROM tipologie t WHERE t.id = b.id)');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_pre = IF(COALESCE(@KeepStoreConfirmChiaviRollback, 0) = 1 AND (@ks_nome1 = 0 OR @ks_giusto1 = 1) AND (@ks_nome2 = 0 OR @ks_giusto2 = 1) AND (@ks_nome3 = 0 OR @ks_giusto3 = 1) AND (@ks_nome4 = 0 OR @ks_giusto4 = 1) AND @ks_priv = 4 AND (@ks_bak = 0 OR (@ks_dentro = 0 AND @ks_equiv2 = 0)), 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONE_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_lwt = @@SESSION.lock_wait_timeout;
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto4 = 1, 'ALTER TABLE sottogruppi DROP FOREIGN KEY FK_sottogruppi_IdPadre, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_sottogruppi_IdPadre: assente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto3 = 1, 'ALTER TABLE gruppi DROP FOREIGN KEY FK_gruppi_IdPadre, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_gruppi_IdPadre: assente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto2 = 1, 'ALTER TABLE tipologie DROP FOREIGN KEY FK_tipologie_CategorieId, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_tipologie_CategorieId: assente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_giusto1 = 1, 'ALTER TABLE categorie DROP FOREIGN KEY FK_categorie_SettoriId, ALGORITHM=INPLACE, LOCK=NONE', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''FK_categorie_SettoriId: assente'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_bak = 1, 'INSERT INTO tipologie SELECT b.* FROM keepstore_backup_tipologie_orfane b WHERE NOT EXISTS (SELECT 1 FROM tipologie t WHERE t.id = b.id)', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''nessuna copia da rimettere'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_bak = 1, 'DROP TABLE keepstore_backup_tipologie_orfane', IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''nessuna copia da togliere'' AS Passo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_ANAGRAFICHE_CHIAVI_PRECONDIZIONE'));
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = COALESCE(@ks_lwt, @@SESSION.lock_wait_timeout);
SET @ks_col1 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'settori' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'categorie' AND f.COLUMN_NAME = 'SettoriId');
SET @ks_idx1 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'SettoriId');
SET @ks_nome1 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId');
SET @ks_giusto1 = IF(@ks_nome1 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_categorie_SettoriId' AND k.TABLE_NAME = 'categorie' AND k.COLUMN_NAME = 'SettoriId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'settori' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv1 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'categorie' AND COLUMN_NAME = 'SettoriId' AND REFERENCED_TABLE_NAME = 'settori' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_categorie_SettoriId');
SET @ks_orf1 = (SELECT COUNT(*) FROM categorie t WHERE t.SettoriId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM settori p WHERE p.id = t.SettoriId));
SET @ks_col2 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'categorie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'tipologie' AND f.COLUMN_NAME = 'CategorieId');
SET @ks_idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'CategorieId');
SET @ks_nome2 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId');
SET @ks_giusto2 = IF(@ks_nome2 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_tipologie_CategorieId' AND k.TABLE_NAME = 'tipologie' AND k.COLUMN_NAME = 'CategorieId' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'categorie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv2 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'tipologie' AND COLUMN_NAME = 'CategorieId' AND REFERENCED_TABLE_NAME = 'categorie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_tipologie_CategorieId');
SET @ks_orf2 = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie p WHERE p.id = t.CategorieId));
SET @ks_col3 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'tipologie' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'gruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx3 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome3 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre');
SET @ks_giusto3 = IF(@ks_nome3 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_gruppi_IdPadre' AND k.TABLE_NAME = 'gruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'tipologie' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv3 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'gruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'tipologie' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_gruppi_IdPadre');
SET @ks_orf3 = (SELECT COUNT(*) FROM gruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM tipologie p WHERE p.id = t.IdPadre));
SET @ks_col4 = (SELECT COUNT(*) FROM information_schema.COLUMNS f JOIN information_schema.COLUMNS p ON p.TABLE_SCHEMA = f.TABLE_SCHEMA AND p.TABLE_NAME = 'gruppi' AND p.COLUMN_NAME = 'id' AND p.COLUMN_KEY = 'PRI' AND p.COLUMN_TYPE = f.COLUMN_TYPE WHERE f.TABLE_SCHEMA = DATABASE() AND f.TABLE_NAME = 'sottogruppi' AND f.COLUMN_NAME = 'IdPadre');
SET @ks_idx4 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND SEQ_IN_INDEX = 1 AND COLUMN_NAME = 'IdPadre');
SET @ks_nome4 = (SELECT COUNT(*) FROM information_schema.REFERENTIAL_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre');
SET @ks_giusto4 = IF(@ks_nome4 = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND REFERENCED_TABLE_NAME IS NOT NULL) = 1 AND (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE k JOIN information_schema.REFERENTIAL_CONSTRAINTS r ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME AND r.TABLE_NAME = k.TABLE_NAME WHERE k.CONSTRAINT_SCHEMA = DATABASE() AND k.CONSTRAINT_NAME = 'FK_sottogruppi_IdPadre' AND k.TABLE_NAME = 'sottogruppi' AND k.COLUMN_NAME = 'IdPadre' AND k.ORDINAL_POSITION = 1 AND k.REFERENCED_TABLE_NAME = 'gruppi' AND k.REFERENCED_COLUMN_NAME = 'id' AND r.DELETE_RULE IN ('RESTRICT', 'NO ACTION') AND r.UPDATE_RULE IN ('RESTRICT', 'NO ACTION')) = 1, 1, 0);
SET @ks_equiv4 = (SELECT COUNT(*) FROM information_schema.KEY_COLUMN_USAGE WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = 'sottogruppi' AND COLUMN_NAME = 'IdPadre' AND REFERENCED_TABLE_NAME = 'gruppi' AND REFERENCED_COLUMN_NAME = 'id' AND CONSTRAINT_NAME <> 'FK_sottogruppi_IdPadre');
SET @ks_orf4 = (SELECT COUNT(*) FROM sottogruppi t WHERE t.IdPadre IS NOT NULL AND NOT EXISTS (SELECT 1 FROM gruppi p WHERE p.id = t.IdPadre));
SET @ks_orfusate = (SELECT COUNT(*) FROM tipologie t WHERE t.CategorieId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM categorie c WHERE c.id = t.CategorieId) AND (EXISTS (SELECT 1 FROM gruppi x WHERE x.IdPadre = t.id) OR EXISTS (SELECT 1 FROM articoli x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_correlati x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM articoli_tag x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM buoni_sconti_righe x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM configuratoredettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM export_filtri x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM offertedettaglio x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM vettori_operazioni x WHERE x.TipologieId = t.id) OR EXISTS (SELECT 1 FROM xdefault x WHERE TRIM(x.ValoreDefault) = CAST(t.id AS CHAR))));
SET @ks_bak = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'keepstore_backup_tipologie_orfane');
SELECT IF(@ks_nome1 = 0 AND @ks_nome2 = 0 AND @ks_nome3 = 0 AND @ks_nome4 = 0 AND @ks_bak = 0, 'ANAGRAFICHE_CHIAVI_ROLLBACK_OK', 'STOP: controllare') AS Esito;
SET @ks_col1 = NULL;
SET @ks_idx1 = NULL;
SET @ks_nome1 = NULL;
SET @ks_giusto1 = NULL;
SET @ks_equiv1 = NULL;
SET @ks_orf1 = NULL;
SET @ks_col2 = NULL;
SET @ks_idx2 = NULL;
SET @ks_nome2 = NULL;
SET @ks_giusto2 = NULL;
SET @ks_equiv2 = NULL;
SET @ks_orf2 = NULL;
SET @ks_col3 = NULL;
SET @ks_idx3 = NULL;
SET @ks_nome3 = NULL;
SET @ks_giusto3 = NULL;
SET @ks_equiv3 = NULL;
SET @ks_orf3 = NULL;
SET @ks_col4 = NULL;
SET @ks_idx4 = NULL;
SET @ks_nome4 = NULL;
SET @ks_giusto4 = NULL;
SET @ks_equiv4 = NULL;
SET @ks_orf4 = NULL;
SET @ks_orfusate = NULL;
SET @ks_bak = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_fkc = NULL;
SET @ks_lwt = NULL;
SET @ks_ritorno = NULL;
SET @ks_dentro = NULL;
SET @KeepStoreConfirmChiaviRollback = NULL;
```
