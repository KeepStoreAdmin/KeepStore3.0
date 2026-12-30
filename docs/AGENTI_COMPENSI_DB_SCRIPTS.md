# Compensi degli agenti: script del database (GESTIONALE-AGENTI-CALCOLO-1A)

La percentuale dell'agente si calcola in un punto solo, la funzione nuova `ProvvigioneAgente`, usata dai documenti, dall'importazione e dal documento guidato. Prima ogni maschera aveva la sua strada e in molti casi il compenso restava a zero senza avviso.

**Stato:** provato sul LAB. **IN ATTESA:** si esegue con tutti gli altri, al passo 3 della [lista di rilascio](KEEPSTORE_GESTIONALE_RILASCIO.md#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026), a gestionali chiusi. Il gestionale nuovo senza questo script avvisa e lascia il compenso a zero: fra l'installazione e l'allineamento **non si salvano documenti con un agente**. Il gestionale di oggi funziona anche con lo script già eseguito (provato).

## 1. Che cosa cambia

La percentuale si sceglie in quest'ordine; zero o vuoto vuol dire «non impostata» e si passa alla voce dopo:

1. quella speciale di quel cliente per quell'articolo, se vale nel giorno del documento;
2. quella del cliente, poi quella dell'articolo; il contrario se nella scheda dell'agente vince l'articolo;
3. quella abituale dell'agente.

| Routine | Prima | Dopo |
|---|---|---|
| `ProvvigioneAgente(agente, cliente, articolo, giorno)` | non c'era | regola unica; rende percentuale e motivo, separati da una barra |
| `CalcolaProvvigioneDocumento` | regola sua: ignorava le date delle percentuali speciali e dava zero con piu righe | stessa firma, usa `ProvvigioneAgente` |
| `Moddocumentiagenti` | non salvava il compenso se la riga non lo aveva mai avuto | stessa firma, in quel caso lo scrive |

Nessuna tabella e nessun campo nuovo. **Nessun documento gia salvato cambia:** i compensi a zero restano a zero (decisione del PO del 30/12/2026).

## 2. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error». I gestionali sono chiusi.
2. Eseguire, uno alla volta: **preflight** (sola lettura), **routine**, **verify** (sola lettura). Ogni blocco finisce con `AGENTI_COMPENSI_DB_..._OK`; con `STOP` o un errore `KEEPSTORE_STOP_...` fermarsi e mandare a Claude quello che si vede.
3. Allineare gli altri database da `taikun` col programma di allineamento.
4. Solo dopo si riaprono i gestionali.

Il **rollback** serve solo se lo chiede Claude.

## 20261230_AGENTI_COMPENSI_1A_preflight.sql

```sql
-- GESTIONALE-AGENTI-CALCOLO-1A (preflight, SOLA LETTURA). Esito atteso: AGENTI_COMPENSI_DB_PREFLIGHT_OK.
-- Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c2df1ada762eb4707f8f6f25a74f1bc8ad7c23538de0212dd6ebaec5c81a297e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c5cefb44669e5a5b10b89c7cad8e33ade49fdef499d335f1ece8c49b1803bfc6' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('6975ea7af2f07eedfca433144ef80310f084c119527f08292c7836be5afa394a' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CalcolaProvvigioneDocumento' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_fun = IF(@@log_bin = 0 OR @@log_bin_trust_function_creators = 1 OR EXISTS (SELECT 1 FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee AND PRIVILEGE_TYPE IN ('SUPER', 'SET_USER_ID', 'SET_ANY_DEFINER')), 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'agentiprovvigioni' AND COLUMN_NAME IN ('id', 'UtenteId', 'SubAgenteId', 'Provvigione', 'ArtProvv1', 'ArtProvv2')) OR (TABLE_NAME = 'agentiprovvigionivariazioni' AND COLUMN_NAME IN ('id', 'AgentiId', 'ClientiId', 'ArticoliId', 'Provvigione', 'Dal', 'Al')) OR (TABLE_NAME = 'utentiagenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AgenteId', 'Provvigione1')) OR (TABLE_NAME = 'articoli_provvigioni' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Provvigione1', 'Provvigione2')) OR (TABLE_NAME = 'documentiagenti' AND COLUMN_NAME IN ('DocumentiId', 'DocumentiRigheId', 'AgenteId', 'Provvigione1', 'SubAgenteId', 'Provvigione2'))));
SET @ks_pre = IF(@ks_priv = 6 AND @ks_fun = 1 AND @ks_col = 27 AND @ks_r1 IN ('ASSENTE', 'NUOVA') AND @ks_r2 IN ('VECCHIA', 'NUOVA') AND @ks_r3 IN ('VECCHIA', 'NUOVA'), 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS CalcolaProvvigioneDocumento, @ks_r3 AS Moddocumentiagenti, @ks_priv AS PrivilegiSuSei, @ks_fun AS FunzioniPermesse, @ks_col AS CampiSuVentisette;
SELECT IF(@ks_pre = 1, 'AGENTI_COMPENSI_DB_PREFLIGHT_OK', IF(@ks_fun = 0, 'STOP: MySQL non permette a questo utente di creare funzioni (errore 1419)', 'STOP: mandare a Claude la tabella qui sopra')) AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_fun = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261230_AGENTI_COMPENSI_1A_routine.sql

```sql
-- GESTIONALE-AGENTI-CALCOLO-1A (routine): regola unica della percentuale dell agente. Nessun dato cambia. Ripetibile.
-- Esito atteso: AGENTI_COMPENSI_DB_ROUTINE_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c2df1ada762eb4707f8f6f25a74f1bc8ad7c23538de0212dd6ebaec5c81a297e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c5cefb44669e5a5b10b89c7cad8e33ade49fdef499d335f1ece8c49b1803bfc6' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('6975ea7af2f07eedfca433144ef80310f084c119527f08292c7836be5afa394a' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CalcolaProvvigioneDocumento' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_fun = IF(@@log_bin = 0 OR @@log_bin_trust_function_creators = 1 OR EXISTS (SELECT 1 FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee AND PRIVILEGE_TYPE IN ('SUPER', 'SET_USER_ID', 'SET_ANY_DEFINER')), 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'agentiprovvigioni' AND COLUMN_NAME IN ('id', 'UtenteId', 'SubAgenteId', 'Provvigione', 'ArtProvv1', 'ArtProvv2')) OR (TABLE_NAME = 'agentiprovvigionivariazioni' AND COLUMN_NAME IN ('id', 'AgentiId', 'ClientiId', 'ArticoliId', 'Provvigione', 'Dal', 'Al')) OR (TABLE_NAME = 'utentiagenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AgenteId', 'Provvigione1')) OR (TABLE_NAME = 'articoli_provvigioni' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Provvigione1', 'Provvigione2')) OR (TABLE_NAME = 'documentiagenti' AND COLUMN_NAME IN ('DocumentiId', 'DocumentiRigheId', 'AgenteId', 'Provvigione1', 'SubAgenteId', 'Provvigione2'))));
SET @ks_pre = IF(@ks_priv = 6 AND @ks_fun = 1 AND @ks_col = 27 AND @ks_r1 IN ('ASSENTE', 'NUOVA') AND @ks_r2 IN ('VECCHIA', 'NUOVA') AND @ks_r3 IN ('VECCHIA', 'NUOVA'), 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS CalcolaProvvigioneDocumento, @ks_r3 AS Moddocumentiagenti, @ks_priv AS PrivilegiSuSei, @ks_fun AS FunzioniPermesse, @ks_col AS CampiSuVentisette;
-- MySQL non accetta DROP e CREATE di routine in PREPARE: se il controllo non passa la sessione resta in SOLA LETTURA e MySQL li rifiuta (errore 1792).
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
-- le routine restano nel modo SQL che hanno gia su questo database
SET SESSION sql_mode = @ks_modo;

-- prima la funzione nuova: se MySQL la rifiuta, quelle in uso non sono ancora state toccate
DROP FUNCTION IF EXISTS `ProvvigioneAgente`;
DELIMITER $$
CREATE FUNCTION `ProvvigioneAgente`(parAgenteId INT, parUtentiId INT, parArticoliId INT, parData DATE) RETURNS varchar(30) CHARSET utf8mb4
    READS SQL DATA
BEGIN
 /* Regola unica della percentuale dell agente. Rende percentuale e motivo, per esempio 6.000|CLIENTE
    1 speciale di quel cliente e quell articolo, valida nel giorno del documento
    2 cliente, poi articolo; il contrario se nella scheda agente ArtProvv1 o ArtProvv2 vale 1
    3 abituale dell agente
    Zero o vuoto vuol dire non impostata: si passa alla voce seguente */
 DECLARE Speciale, Cliente, Articolo, Abituale DECIMAL(15,3) DEFAULT 0;
 DECLARE Art1, Art2 INT DEFAULT 0;
 DECLARE Giorno DATE;
 IF COALESCE(parAgenteId,0) <= 0 THEN RETURN '0.000|SENZA_AGENTE'; END IF;
 SET Giorno = COALESCE(parData, CURDATE());

 SET Speciale = COALESCE((SELECT v.Provvigione FROM agentiprovvigionivariazioni v
   WHERE v.AgentiId = parAgenteId AND v.ClientiId = parUtentiId AND v.ArticoliId = parArticoliId AND v.Provvigione > 0
     AND (v.Dal IS NULL OR v.Dal <= Giorno) AND (v.Al IS NULL OR v.Al >= Giorno)
   ORDER BY v.Dal DESC, v.id DESC LIMIT 1), 0);
 IF Speciale > 0 THEN RETURN CONCAT(Speciale, '|SPECIALE'); END IF;

 /* la riga dell agente e quella senza sub agente */
 SELECT COALESCE(MAX(a.Provvigione),0), COALESCE(MAX(a.ArtProvv1),0), COALESCE(MAX(a.ArtProvv2),0) INTO Abituale, Art1, Art2
   FROM (SELECT Provvigione, ArtProvv1, ArtProvv2 FROM agentiprovvigioni
          WHERE UtenteId = parAgenteId AND COALESCE(SubAgenteId,0) <= 0 ORDER BY id LIMIT 1) a;
 SET Cliente = COALESCE((SELECT u.Provvigione1 FROM utentiagenti u
   WHERE u.UtentiId = parUtentiId AND u.AgenteId = parAgenteId ORDER BY u.id LIMIT 1), 0);
 SET Articolo = COALESCE((SELECT IF(Art1 = 0 AND Art2 = 1, p.Provvigione2, p.Provvigione1) FROM articoli_provvigioni p
   WHERE p.ArticoliId = parArticoliId ORDER BY p.id LIMIT 1), 0);

 IF Art1 + Art2 = 1 AND Articolo > 0 THEN RETURN CONCAT(Articolo, '|ARTICOLO'); END IF;
 IF Cliente > 0 THEN RETURN CONCAT(Cliente, '|CLIENTE'); END IF;
 IF Articolo > 0 THEN RETURN CONCAT(Articolo, '|ARTICOLO'); END IF;
 IF Abituale > 0 THEN RETURN CONCAT(Abituale, '|ABITUALE'); END IF;
 RETURN '0.000|NON_IMPOSTATA';
END$$
DROP FUNCTION IF EXISTS `CalcolaProvvigioneDocumento`$$
CREATE FUNCTION `CalcolaProvvigioneDocumento`(parAgenteId INT,parUtentiId INT,parArticoliId INT) RETURNS double(15,3)
    READS SQL DATA
BEGIN
 /* per i programmi gia installati: stessa regola di ProvvigioneAgente, al giorno di oggi */
 RETURN CAST(SUBSTRING_INDEX(ProvvigioneAgente(parAgenteId, parUtentiId, parArticoliId, CURDATE()), '|', 1) AS DECIMAL(15,3));
END$$
DROP PROCEDURE IF EXISTS `Moddocumentiagenti`$$
CREATE PROCEDURE `Moddocumentiagenti`(in parDocumentiId int(11),in parDocumentiRigheId int(11),in parAgenteId int(11),in parProvvigione1 double(15,3),in parSubAgenteId int(11),in parProvvigione2 double(15,3), out parRetVal int(11))
BEGIN
  /* la riga senza compenso scritto lo riceve adesso, se ha un agente */
  IF COALESCE(parAgenteId,0) > 0 AND NOT EXISTS (SELECT 1 FROM documentiagenti WHERE DocumentiRigheId=parDocumentiRigheId AND DocumentiId=parDocumentiId) THEN
    Insert into documentiagenti set 
      DocumentiId=parDocumentiId,
      DocumentiRigheId=parDocumentiRigheId,
      AgenteId=parAgenteId,
      Provvigione1=parProvvigione1,
      SubAgenteId=parSubAgenteId,
      Provvigione2=parProvvigione2;
  ELSE
    Update documentiagenti set 
      AgenteId=parAgenteId,
      Provvigione1=parProvvigione1,
      SubAgenteId=parSubAgenteId,
      Provvigione2=parProvvigione2
    Where DocumentiRigheId=parDocumentiRigheId and DocumentiId=parDocumentiId;
  END IF;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c2df1ada762eb4707f8f6f25a74f1bc8ad7c23538de0212dd6ebaec5c81a297e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c5cefb44669e5a5b10b89c7cad8e33ade49fdef499d335f1ece8c49b1803bfc6' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('6975ea7af2f07eedfca433144ef80310f084c119527f08292c7836be5afa394a' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CalcolaProvvigioneDocumento' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_r1 = 'NUOVA' AND @ks_r2 = 'NUOVA' AND @ks_r3 = 'NUOVA', 'AGENTI_COMPENSI_DB_ROUTINE_OK', 'STOP: routine non aggiornate') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_fun = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261230_AGENTI_COMPENSI_1A_verify.sql

```sql
-- GESTIONALE-AGENTI-CALCOLO-1A (verify, SOLA LETTURA). Esito atteso: AGENTI_COMPENSI_DB_VERIFY_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c2df1ada762eb4707f8f6f25a74f1bc8ad7c23538de0212dd6ebaec5c81a297e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c5cefb44669e5a5b10b89c7cad8e33ade49fdef499d335f1ece8c49b1803bfc6' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('6975ea7af2f07eedfca433144ef80310f084c119527f08292c7836be5afa394a' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CalcolaProvvigioneDocumento' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS CalcolaProvvigioneDocumento, @ks_r3 AS Moddocumentiagenti;
SET @ks_s = IF(@ks_r1 = 'NUOVA' AND @ks_r2 = 'NUOVA' AND @ks_r3 = 'NUOVA', 'SELECT IF(ProvvigioneAgente(-1, 0, 0, NULL) = ''0.000|SENZA_AGENTE'' AND (SELECT COUNT(*) FROM agentiprovvigioni a WHERE COALESCE(a.SubAgenteId, 0) <= 0 AND CalcolaProvvigioneDocumento(a.UtenteId, 0, 0) <> COALESCE((SELECT IF(b.Provvigione > 0, b.Provvigione, 0) FROM agentiprovvigioni b WHERE b.UtenteId = a.UtenteId AND COALESCE(b.SubAgenteId, 0) <= 0 ORDER BY b.id LIMIT 1), 0)) = 0, ''AGENTI_COMPENSI_DB_VERIFY_OK'', ''STOP: calcolo diverso da quello atteso'') AS Esito', 'SELECT ''STOP: routine non aggiornate'' AS Esito');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_fun = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20261230_AGENTI_COMPENSI_1A_rollback.sql

```sql
-- GESTIONALE-AGENTI-CALCOLO-1A (rollback): rimette le due routine di prima e toglie ProvvigioneAgente. Solo se lo chiede Claude, e mai con il gestionale nuovo gia installato: gli serve ProvvigioneAgente.
-- Per confermare togliere i due trattini alla riga seguente. Esito atteso: AGENTI_COMPENSI_DB_ROLLBACK_OK.
-- SET @KeepStoreConfirmAgentiCompensiRollback = 1;
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c2df1ada762eb4707f8f6f25a74f1bc8ad7c23538de0212dd6ebaec5c81a297e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c5cefb44669e5a5b10b89c7cad8e33ade49fdef499d335f1ece8c49b1803bfc6' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('6975ea7af2f07eedfca433144ef80310f084c119527f08292c7836be5afa394a' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CalcolaProvvigioneDocumento' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_fun = IF(@@log_bin = 0 OR @@log_bin_trust_function_creators = 1 OR EXISTS (SELECT 1 FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee AND PRIVILEGE_TYPE IN ('SUPER', 'SET_USER_ID', 'SET_ANY_DEFINER')), 1, 0);
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'agentiprovvigioni' AND COLUMN_NAME IN ('id', 'UtenteId', 'SubAgenteId', 'Provvigione', 'ArtProvv1', 'ArtProvv2')) OR (TABLE_NAME = 'agentiprovvigionivariazioni' AND COLUMN_NAME IN ('id', 'AgentiId', 'ClientiId', 'ArticoliId', 'Provvigione', 'Dal', 'Al')) OR (TABLE_NAME = 'utentiagenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AgenteId', 'Provvigione1')) OR (TABLE_NAME = 'articoli_provvigioni' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Provvigione1', 'Provvigione2')) OR (TABLE_NAME = 'documentiagenti' AND COLUMN_NAME IN ('DocumentiId', 'DocumentiRigheId', 'AgenteId', 'Provvigione1', 'SubAgenteId', 'Provvigione2'))));
SET @ks_pre = IF(@ks_priv = 6 AND @ks_fun = 1 AND @ks_col = 27 AND @ks_r1 IN ('ASSENTE', 'NUOVA') AND @ks_r2 IN ('VECCHIA', 'NUOVA') AND @ks_r3 IN ('VECCHIA', 'NUOVA'), 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS CalcolaProvvigioneDocumento, @ks_r3 AS Moddocumentiagenti, @ks_priv AS PrivilegiSuSei, @ks_fun AS FunzioniPermesse, @ks_col AS CampiSuVentisette;
-- MySQL non accetta DROP e CREATE di routine in PREPARE: se il controllo non passa la sessione resta in SOLA LETTURA e MySQL li rifiuta (errore 1792).
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND COALESCE(@KeepStoreConfirmAgentiCompensiRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND COALESCE(@KeepStoreConfirmAgentiCompensiRollback, 0) = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_O_CONFERMA_MANCANTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
-- le routine restano nel modo SQL che hanno gia su questo database
SET SESSION sql_mode = @ks_modo;

DELIMITER $$
DROP FUNCTION IF EXISTS `CalcolaProvvigioneDocumento`$$
CREATE FUNCTION `CalcolaProvvigioneDocumento`(parAgenteId INT,parUtentiId INT,parArticoliId INT) RETURNS double(15,3)
    READS SQL DATA
    DETERMINISTIC
BEGIN
	DECLARE retval DOUBLE(15,3);
	DECLARE Provv DOUBLE(15,3);
	DECLARE ProvBase DOUBLE(15,3);
	DECLARE Art1 INT(1);
	DECLARE Art2 INT(1);
	SET Provv=0;
	SET Art1=0;
	SET Art2=0;
	
	/*Controllo sull dettaglio piu lungo Agente,Cliente,Articolo*/
	Select coalesce(Provvigione,0) into Provv from agentiprovvigionivariazioni where AgentiId=parAgenteId and ClientiId=ParUtentiId and ArticoliId=parArticoliId;
	
	if ifnull(provv,0)<>0 then 
		RETURN provv;
	end if;
        
	SELECT 	provvigione INTO ProvBase
	FROM    agentiprovvigioni 
	WHERE 	utenteid=parAgenteId ;
		
	SELECT 	ifnull(artprovv1,0) INTO Art1
	FROM    agentiprovvigioni 
	WHERE 	utenteid=parAgenteId ;
	
	SELECT 	ifnull(artprovv2,0) INTO Art2
	FROM    agentiprovvigioni 
	WHERE 	utenteid=parAgenteId ;
	
	If Art1=1 and Art2=0 then 
		SELECT provvigione1 INTO Provv FROM articoli_provvigioni WHERE articoliid=parArticoliId;
		IF IFNULL(provv,0)>0 THEN 	
			RETURN provv;
		ELSE
			RETURN provbase;
		END IF;
	end if;
	
	if Art1=0 and Art2=1 then
		SELECT provvigione2 INTO Provv FROM articoli_provvigioni WHERE articoliid=parArticoliId;
		IF IFNULL(Provv,0)>0 THEN 	
			RETURN provv;
		ELSE
			RETURN provbase;
		END IF;
	end if;
	
	SELECT 	provvigione1 INTO Provv
	FROM    utentiagenti
	WHERE 	utentiid=parUtentiId ;
	IF IFNULL(Provv,0)>0 THEN 	
		RETURN provv;
	ELSE
		RETURN provbase;
	END IF;
	
    END$$
DROP PROCEDURE IF EXISTS `Moddocumentiagenti`$$
CREATE PROCEDURE `Moddocumentiagenti`(in parDocumentiId int(11),in parDocumentiRigheId int(11),in parAgenteId int(11),in parProvvigione1 double(15,3),in parSubAgenteId int(11),in parProvvigione2 double(15,3), out parRetVal int(11))
BEGIN
  Update documentiagenti set 
    AgenteId=parAgenteId,
    Provvigione1=parProvvigione1,
    SubAgenteId=parSubAgenteId,
    Provvigione2=parProvvigione2
Where DocumentiRigheId=parDocumentiRigheId and DocumentiId=parDocumentiId;
END$$
DROP FUNCTION IF EXISTS `ProvvigioneAgente`$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c2df1ada762eb4707f8f6f25a74f1bc8ad7c23538de0212dd6ebaec5c81a297e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('c5cefb44669e5a5b10b89c7cad8e33ade49fdef499d335f1ece8c49b1803bfc6' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('6975ea7af2f07eedfca433144ef80310f084c119527f08292c7836be5afa394a' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'CalcolaProvvigioneDocumento' AND r.ROUTINE_TYPE = 'FUNCTION');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(@ks_r1 = 'ASSENTE' AND @ks_r2 = 'VECCHIA' AND @ks_r3 = 'VECCHIA', 'AGENTI_COMPENSI_DB_ROLLBACK_OK', 'STOP: routine non ripristinate') AS Esito;
SET @KeepStoreConfirmAgentiCompensiRollback = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_fun = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_sql_mode_prima = NULL;
```
