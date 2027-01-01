# Script `PRIMA-NOTA-ARROTONDA-1A`: i conti per la riga «Arrotonda»

Aggiungono a `contidefault` due campi e vi scrivono i due conti scelti da GERMANO il 01/01/2027. Non toccano documenti né registrazioni già scritte. **IN ATTESA: si eseguono nella serata finale, nell'ordine della [sezione 9](KEEPSTORE_GESTIONALE_RILASCIO.md#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026), insieme agli altri.**

| Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|
| `Arrotondamenti` | int | NULL | sì | conto della riga «Arrotonda» nei documenti di vendita: «Abbuoni su vendite» |
| `ArrotondamentiAcquisti` | int | NULL | sì | conto della riga «Arrotonda» nei documenti di acquisto: «Sconti, abbuoni, premi su acquisti» |

Su `taikun`, collegati come `ks_taikun`, con «Halt Execution of Queries on Error» attivo e i gestionali chiusi: preflight, forward, verify. Il rollback serve solo per tornare indietro. Negli altri database le colonne arrivano con l'allineamento, i due valori no: dopo l'allineamento si esegue in ognuno il blocco `dati`, cambiando solo le due righe in alto.

**Prima il programma o prima lo script?** Vanno bene tutti e due gli ordini, quindi vale quello della sezione 9. Programma nuovo senza script (provato): i documenti senza «Arrotonda» si registrano come sempre; quelli con «Arrotonda» si salvano, ma la prima nota non viene scritta e un messaggio lo dice. Dopo lo script si registrano da «Contabilizza». Programma vecchio con lo script già eseguito (letto nel codice): non usa i due campi e lavora come prima, cioè scrive una prima nota non in pari.

**Se un conto manca o è doppio** in un database, lo script si ferma e non scrive niente: dirlo a Claude, non cambiare i nomi a mano.

## 20270101_PRIMA_NOTA_ARROTONDA_1A_preflight.sql

```sql
-- PRIMA-NOTA-ARROTONDA-1A (preflight, SOLA LETTURA). Esito atteso: ARROTONDA_PREFLIGHT_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- I due conti si cercano per descrizione (esatta). Per cambiare conto si cambiano SOLO queste due righe.
SET @ks_conto_vendite = 'Abbuoni su vendite';
SET @ks_conto_acquisti = 'Sconti, abbuoni, premi su acquisti';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_n_vendite = (SELECT COUNT(*) FROM conti2 WHERE Descrizione = @ks_conto_vendite);
SET @ks_n_acquisti = (SELECT COUNT(*) FROM conti2 WHERE Descrizione = @ks_conto_acquisti);
SELECT @ks_n_vendite AS ContoVendite_su_1, @ks_n_acquisti AS ContoAcquisti_su_1, (SELECT COUNT(*) FROM contidefault) AS Righe,
  IF(@ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'ARROTONDA_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
```

## 20270101_PRIMA_NOTA_ARROTONDA_1A_forward.sql

```sql
-- PRIMA-NOTA-ARROTONDA-1A (forward). Aggiunge due colonne a contidefault e vi scrive i due conti, solo dove sono vuoti. Ripetibile.
-- Non tocca documenti ne registrazioni. Esito atteso: ARROTONDA_FORWARD_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- I due conti si cercano per descrizione (esatta). Per cambiare conto si cambiano SOLO queste due righe.
SET @ks_conto_vendite = 'Abbuoni su vendite';
SET @ks_conto_acquisti = 'Sconti, abbuoni, premi su acquisti';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_n_vendite = (SELECT COUNT(*) FROM conti2 WHERE Descrizione = @ks_conto_vendite);
SET @ks_n_acquisti = (SELECT COUNT(*) FROM conti2 WHERE Descrizione = @ks_conto_acquisti);
SET @ks_s = IF(@ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'SELECT ''CONTI_TROVATI'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONTO_NON_TROVATO_O_DOPPIO');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna Arrotondamenti
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME = 'Arrotondamenti') = 0 AND @ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'ALTER TABLE contidefault ADD COLUMN Arrotondamenti int NULL DEFAULT NULL COMMENT ''Conto_arrotondamenti_vendite''', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna ArrotondamentiAcquisti
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME = 'ArrotondamentiAcquisti') = 0 AND @ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'ALTER TABLE contidefault ADD COLUMN ArrotondamentiAcquisti int NULL DEFAULT NULL COMMENT ''Conto_arrotondamenti_acquisti''', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- conto vendite
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_n_vendite = 1, 'UPDATE contidefault SET Arrotondamenti = (SELECT id FROM conti2 WHERE Descrizione = @ks_conto_vendite) WHERE Arrotondamenti IS NULL', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- conto acquisti
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_n_acquisti = 1, 'UPDATE contidefault SET ArrotondamentiAcquisti = (SELECT id FROM conti2 WHERE Descrizione = @ks_conto_acquisti) WHERE ArrotondamentiAcquisti IS NULL', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT d.AziendeId, v.Descrizione AS ContoVendite, a.Descrizione AS ContoAcquisti FROM contidefault d LEFT JOIN conti2 v ON v.id = d.Arrotondamenti LEFT JOIN conti2 a ON a.id = d.ArrotondamentiAcquisti;
SELECT IF(COUNT(*) > 0 AND SUM(v.id IS NULL OR a.id IS NULL) = 0, 'ARROTONDA_FORWARD_OK', 'STOP: conti mancanti') AS Esito FROM contidefault d LEFT JOIN conti2 v ON v.id = d.Arrotondamenti LEFT JOIN conti2 a ON a.id = d.ArrotondamentiAcquisti;
```

## 20270101_PRIMA_NOTA_ARROTONDA_1A_verify.sql

```sql
-- PRIMA-NOTA-ARROTONDA-1A (verify, SOLA LETTURA). Esito atteso: ARROTONDA_VERIFY_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT d.AziendeId, v.Descrizione AS ContoVendite, a.Descrizione AS ContoAcquisti FROM contidefault d LEFT JOIN conti2 v ON v.id = d.Arrotondamenti LEFT JOIN conti2 a ON a.id = d.ArrotondamentiAcquisti;
SELECT IF(COUNT(*) > 0 AND SUM(v.id IS NULL OR a.id IS NULL) = 0, 'ARROTONDA_VERIFY_OK', 'STOP: conti mancanti') AS Esito FROM contidefault d LEFT JOIN conti2 v ON v.id = d.Arrotondamenti LEFT JOIN conti2 a ON a.id = d.ArrotondamentiAcquisti;
```

## 20270101_PRIMA_NOTA_ARROTONDA_1A_dati.sql

```sql
-- PRIMA-NOTA-ARROTONDA-1A (dati). SOLO per gli altri database, DOPO l allineamento: scrive i due conti dove sono vuoti. Ripetibile.
-- In ogni database si cambiano SOLO le due righe qui sotto: nome del database e suo utente. Esito atteso: ARROTONDA_DATI_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
-- I due conti si cercano per descrizione (esatta). Per cambiare conto si cambiano SOLO queste due righe.
SET @ks_conto_vendite = 'Abbuoni su vendite';
SET @ks_conto_acquisti = 'Sconti, abbuoni, premi su acquisti';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_n_vendite = (SELECT COUNT(*) FROM conti2 WHERE Descrizione = @ks_conto_vendite);
SET @ks_n_acquisti = (SELECT COUNT(*) FROM conti2 WHERE Descrizione = @ks_conto_acquisti);
SET @ks_s = IF(@ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'SELECT ''CONTI_TROVATI'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONTO_NON_TROVATO_O_DOPPIO');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- le due colonne arrivano con l allineamento: senza, ci si ferma
SET @ks_s = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME IN ('Arrotondamenti', 'ArrotondamentiAcquisti')) = 2, 'SELECT ''COLONNE_PRESENTI'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_COLONNE_MANCANTI_PRIMA_ALLINEARE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- conto vendite
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'UPDATE contidefault SET Arrotondamenti = (SELECT id FROM conti2 WHERE Descrizione = @ks_conto_vendite) WHERE Arrotondamenti IS NULL', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- conto acquisti
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_n_vendite = 1 AND @ks_n_acquisti = 1, 'UPDATE contidefault SET ArrotondamentiAcquisti = (SELECT id FROM conti2 WHERE Descrizione = @ks_conto_acquisti) WHERE ArrotondamentiAcquisti IS NULL', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT d.AziendeId, v.Descrizione AS ContoVendite, a.Descrizione AS ContoAcquisti FROM contidefault d LEFT JOIN conti2 v ON v.id = d.Arrotondamenti LEFT JOIN conti2 a ON a.id = d.ArrotondamentiAcquisti;
SELECT IF(COUNT(*) > 0 AND SUM(v.id IS NULL OR a.id IS NULL) = 0, 'ARROTONDA_DATI_OK', 'STOP: conti mancanti') AS Esito FROM contidefault d LEFT JOIN conti2 v ON v.id = d.Arrotondamenti LEFT JOIN conti2 a ON a.id = d.ArrotondamentiAcquisti;
```

## 20270101_PRIMA_NOTA_ARROTONDA_1A_rollback.sql

```sql
-- PRIMA-NOTA-ARROTONDA-1A (rollback). Toglie le due colonne: il programma nuovo torna ad avvisare sui documenti con Arrotonda.
-- Esito atteso: ARROTONDA_ROLLBACK_OK
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue,
  IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS DatabaseEAccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna Arrotondamenti
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME = 'Arrotondamenti') = 1, 'ALTER TABLE contidefault DROP COLUMN Arrotondamenti', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- colonna ArrotondamentiAcquisti
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME = 'ArrotondamentiAcquisti') = 1, 'ALTER TABLE contidefault DROP COLUMN ArrotondamentiAcquisti', 'SELECT ''GIA_FATTO'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

SELECT IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME = 'Arrotondamenti') + (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'contidefault' AND COLUMN_NAME = 'ArrotondamentiAcquisti') = 0, 'ARROTONDA_ROLLBACK_OK', 'STOP: colonne ancora presenti') AS Esito;
```
