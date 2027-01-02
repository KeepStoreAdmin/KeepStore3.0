# Compensi degli agenti: script del database (GESTIONALE-AGENTI-CALCOLO-1A)

La percentuale dell'agente si calcola in un punto solo, la procedura nuova `ProvvigioneAgente`, usata dai documenti, dall'importazione e dal documento guidato. Prima ogni maschera aveva la sua strada e in molti casi il compenso restava a zero senza avviso.

È una procedura e non una funzione perché su `taikun` l'utente `ks_taikun` non può creare funzioni (errore 1419, visto col preflight del PO del 30/12/2026): così non si cambia nessuna impostazione del server.

**Stato:** provato sul LAB sulle routine vere il 30/12/2026 (due volte di seguito, ripartenza se interrotto, ritorno indietro); mai su `taikun`. Il ritorno rimette le routine di prima, a parte uno spazio a fine riga in `Moddocumentiagenti`, senza effetto. **IN ATTESA:** si esegue con tutti gli altri, al passo 3 della [lista di rilascio](KEEPSTORE_GESTIONALE_RILASCIO.md#9-assistenza-tecnica-ordine-alla-fine-del-progetto-28122026), a gestionali chiusi. Il gestionale nuovo senza questo script avvisa e lascia il compenso a zero: fra l'installazione e l'allineamento **non si salvano documenti con un agente**. Il gestionale di oggi funziona anche con lo script già eseguito (provato).

## 1. Che cosa cambia

La percentuale si sceglie in quest'ordine; zero o vuoto vuol dire «non impostata» e si passa alla voce dopo:

1. quella speciale di quel cliente per quell'articolo, se vale nel giorno del documento;
2. quella del cliente, poi quella dell'articolo; il contrario se nella scheda dell'agente vince l'articolo;
3. quella abituale dell'agente.

| Routine | Prima | Dopo |
|---|---|---|
| `ProvvigioneAgente` | non c'era | regola unica; rende percentuale e motivo (per esempio 6 e CLIENTE) |
| `ProvvigioneAgenteLeggi` | non c'era | la stessa regola, resa come riga al gestionale |
| `Moddocumentiagenti` | non salvava il compenso se la riga non lo aveva mai avuto | stessa firma, in quel caso lo scrive |

La funzione `CalcolaProvvigioneDocumento` resta com'è e la usano solo i gestionali non ancora aggiornati. Nessuna tabella e nessun campo nuovo. **Nessun documento già salvato cambia:** i compensi a zero restano a zero (decisione del PO del 30/12/2026).

## 2. Come si esegue

1. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error». I gestionali sono chiusi.
2. Eseguire, uno alla volta: **preflight** (sola lettura), **routine**, **verify** (sola lettura). Ogni blocco finisce con `AGENTI_COMPENSI_DB_..._OK`; con `STOP` o un errore `KEEPSTORE_STOP_...` fermarsi e mandare a Claude quello che si vede.
3. Eseguire allo stesso modo i quattro blocchi dell'ordine del sito (capitolo 3 di questo documento).
4. Allineare gli altri database da `taikun` col programma di allineamento.
5. Solo dopo si riaprono i gestionali. Se un gestionale avvisa «Non riesco a calcolare la percentuale dell'agente» (errore 1370), il suo utente non ha il permesso di eseguire `ProvvigioneAgenteLeggi` o `Moddocumentiagenti`: lo dà Enzo.

Se il verify dei compensi finisce con `_OK_SENZA_ESEMPIO` le routine sono giuste, ma nessun agente ha una percentuale abituale e il calcolo non è stato provato: dirlo a Claude.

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
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'agentiprovvigioni' AND COLUMN_NAME IN ('id', 'UtenteId', 'SubAgenteId', 'Provvigione', 'ArtProvv1', 'ArtProvv2')) OR (TABLE_NAME = 'agentiprovvigionivariazioni' AND COLUMN_NAME IN ('id', 'AgentiId', 'ClientiId', 'ArticoliId', 'Provvigione', 'Dal', 'Al')) OR (TABLE_NAME = 'utentiagenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AgenteId', 'Provvigione1')) OR (TABLE_NAME = 'articoli_provvigioni' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Provvigione1', 'Provvigione2')) OR (TABLE_NAME = 'documentiagenti' AND COLUMN_NAME IN ('DocumentiId', 'DocumentiRigheId', 'AgenteId', 'Provvigione1', 'SubAgenteId', 'Provvigione2'))));
SET @ks_pre = IF(@ks_priv = 6 AND @ks_col = 27 AND @ks_r1 IN ('ASSENTE', 'NUOVA') AND @ks_r2 IN ('ASSENTE', 'NUOVA') AND @ks_r3 IN ('VECCHIA', 'NUOVA', 'ASSENTE'), 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS ProvvigioneAgenteLeggi, @ks_r3 AS Moddocumentiagenti, @ks_priv AS PrivilegiSuSei, @ks_col AS CampiSuVentisette;
SELECT IF(@ks_pre = 1, 'AGENTI_COMPENSI_DB_PREFLIGHT_OK', 'STOP: mandare a Claude la tabella qui sopra') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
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
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'agentiprovvigioni' AND COLUMN_NAME IN ('id', 'UtenteId', 'SubAgenteId', 'Provvigione', 'ArtProvv1', 'ArtProvv2')) OR (TABLE_NAME = 'agentiprovvigionivariazioni' AND COLUMN_NAME IN ('id', 'AgentiId', 'ClientiId', 'ArticoliId', 'Provvigione', 'Dal', 'Al')) OR (TABLE_NAME = 'utentiagenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AgenteId', 'Provvigione1')) OR (TABLE_NAME = 'articoli_provvigioni' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Provvigione1', 'Provvigione2')) OR (TABLE_NAME = 'documentiagenti' AND COLUMN_NAME IN ('DocumentiId', 'DocumentiRigheId', 'AgenteId', 'Provvigione1', 'SubAgenteId', 'Provvigione2'))));
SET @ks_pre = IF(@ks_priv = 6 AND @ks_col = 27 AND @ks_r1 IN ('ASSENTE', 'NUOVA') AND @ks_r2 IN ('ASSENTE', 'NUOVA') AND @ks_r3 IN ('VECCHIA', 'NUOVA', 'ASSENTE'), 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS ProvvigioneAgenteLeggi, @ks_r3 AS Moddocumentiagenti, @ks_priv AS PrivilegiSuSei, @ks_col AS CampiSuVentisette;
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
SET @ks_cs = COALESCE((SELECT CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3');
SET @ks_co = COALESCE((SELECT CONVERT(r.COLLATION_CONNECTION USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3_general_ci');
SET @ks_cs_prima = @@session.character_set_client;
SET @ks_co_prima = @@session.collation_connection;
SET SESSION character_set_client = @ks_cs;
SET SESSION collation_connection = @ks_co;
-- le routine restano nel modo SQL e nei caratteri che hanno gia su questo database
SET SESSION sql_mode = @ks_modo;

-- prima le procedure nuove: se MySQL le rifiuta, quella in uso non e ancora stata toccata
DROP PROCEDURE IF EXISTS `ProvvigioneAgente`;
DELIMITER $$
CREATE PROCEDURE `ProvvigioneAgente`(IN parAgenteId INT, IN parUtentiId INT, IN parArticoliId INT, IN parData DATE, OUT parPercentuale DECIMAL(15,3), OUT parMotivo VARCHAR(20))
    READS SQL DATA
regola: BEGIN
 /* Regola unica della percentuale dell agente: rende percentuale e motivo
    1 speciale di quel cliente e quell articolo, valida nel giorno del documento
    2 cliente, poi articolo; il contrario se nella scheda agente ArtProvv1 o ArtProvv2 vale 1
    3 abituale dell agente
    Zero o vuoto vuol dire non impostata: si passa alla voce seguente
    E una procedura e non una funzione: con il log binario attivo le funzioni vogliono permessi in piu */
 DECLARE Speciale, Cliente, Articolo, Abituale DECIMAL(15,3) DEFAULT 0;
 DECLARE Art1, Art2 INT DEFAULT 0;
 DECLARE Giorno DATE;
 SET parPercentuale = 0;
 SET parMotivo = 'SENZA_AGENTE';
 IF COALESCE(parAgenteId,0) <= 0 THEN LEAVE regola; END IF;
 SET Giorno = COALESCE(parData, CURDATE());

 SET Speciale = COALESCE((SELECT v.Provvigione FROM agentiprovvigionivariazioni v
   WHERE v.AgentiId = parAgenteId AND v.ClientiId = parUtentiId AND v.ArticoliId = parArticoliId AND parArticoliId > 0 AND v.Provvigione > 0
     AND (v.Dal IS NULL OR v.Dal <= Giorno) AND (v.Al IS NULL OR v.Al >= Giorno)
   ORDER BY v.Dal DESC, v.id DESC LIMIT 1), 0);
 IF Speciale > 0 THEN SET parPercentuale = Speciale, parMotivo = 'SPECIALE'; LEAVE regola; END IF;

 /* la riga dell agente e quella senza sub agente */
 SELECT COALESCE(MAX(a.Provvigione),0), COALESCE(MAX(a.ArtProvv1),0), COALESCE(MAX(a.ArtProvv2),0) INTO Abituale, Art1, Art2
   FROM (SELECT Provvigione, ArtProvv1, ArtProvv2 FROM agentiprovvigioni
          WHERE UtenteId = parAgenteId AND COALESCE(SubAgenteId,0) <= 0 ORDER BY id LIMIT 1) a;
 SET Cliente = COALESCE((SELECT u.Provvigione1 FROM utentiagenti u
   WHERE u.UtentiId = parUtentiId AND u.AgenteId = parAgenteId ORDER BY u.id LIMIT 1), 0);
 SET Articolo = COALESCE((SELECT IF(Art1 = 0 AND Art2 = 1, p.Provvigione2, p.Provvigione1) FROM articoli_provvigioni p
   WHERE p.ArticoliId = parArticoliId AND parArticoliId > 0 ORDER BY p.id LIMIT 1), 0);

 IF Art1 + Art2 = 1 AND Articolo > 0 THEN SET parPercentuale = Articolo, parMotivo = 'ARTICOLO';
 ELSEIF Cliente > 0 THEN SET parPercentuale = Cliente, parMotivo = 'CLIENTE';
 ELSEIF Articolo > 0 THEN SET parPercentuale = Articolo, parMotivo = 'ARTICOLO';
 ELSEIF Abituale > 0 THEN SET parPercentuale = Abituale, parMotivo = 'ABITUALE';
 ELSE SET parMotivo = 'NON_IMPOSTATA';
 END IF;
END$$
DROP PROCEDURE IF EXISTS `ProvvigioneAgenteLeggi`$$
CREATE PROCEDURE `ProvvigioneAgenteLeggi`(IN parAgenteId INT, IN parUtentiId INT, IN parArticoliId INT, IN parData DATE)
    READS SQL DATA
BEGIN
 /* per il gestionale: la stessa regola di ProvvigioneAgente, resa come riga da leggere */
 DECLARE Percentuale DECIMAL(15,3);
 DECLARE Motivo VARCHAR(20);
 CALL ProvvigioneAgente(parAgenteId, parUtentiId, parArticoliId, parData, Percentuale, Motivo);
 SELECT CONCAT(Percentuale, '|', Motivo) AS Esito;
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
SET SESSION character_set_client = @ks_cs_prima;
SET SESSION collation_connection = @ks_co_prima;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_r1 = 'NUOVA' AND @ks_r2 = 'NUOVA' AND @ks_r3 = 'NUOVA', 'AGENTI_COMPENSI_DB_ROUTINE_OK', 'STOP: routine non aggiornate') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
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
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS ProvvigioneAgenteLeggi, @ks_r3 AS Moddocumentiagenti;
SET @ks_a = (SELECT MIN(a.UtenteId) FROM agentiprovvigioni a WHERE a.UtenteId > 0 AND COALESCE(a.SubAgenteId, 0) <= 0 AND a.Provvigione > 0);
CALL ProvvigioneAgente(-1, 0, 0, NULL, @ks_p0, @ks_m0);
CALL ProvvigioneAgente(@ks_a, 0, 0, NULL, @ks_p1, @ks_m1);
SET @ks_p2 = COALESCE((SELECT CAST(a.Provvigione AS DECIMAL(15,3)) FROM agentiprovvigioni a WHERE a.UtenteId = @ks_a AND COALESCE(a.SubAgenteId, 0) <= 0 ORDER BY a.id LIMIT 1), 0);
SELECT IF(@ks_r1 = 'NUOVA' AND @ks_r2 = 'NUOVA' AND @ks_r3 = 'NUOVA' AND @ks_p0 = 0 AND @ks_m0 = 'SENZA_AGENTE' AND @ks_p1 = @ks_p2, IF(@ks_a IS NULL, 'AGENTI_COMPENSI_DB_VERIFY_OK_SENZA_ESEMPIO', 'AGENTI_COMPENSI_DB_VERIFY_OK'), 'STOP: routine o calcolo diversi da quelli attesi') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_a = NULL;
SET @ks_p0 = NULL;
SET @ks_p1 = NULL;
SET @ks_p2 = NULL;
SET @ks_m0 = NULL;
SET @ks_m1 = NULL;
```

## 20261230_AGENTI_COMPENSI_1A_rollback.sql

```sql
-- GESTIONALE-AGENTI-CALCOLO-1A (rollback): rimette la routine di prima e toglie le due procedure nuove. Solo se lo chiede Claude, e mai con il gestionale nuovo gia installato: gli serve ProvvigioneAgente.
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
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'agentiprovvigioni' AND COLUMN_NAME IN ('id', 'UtenteId', 'SubAgenteId', 'Provvigione', 'ArtProvv1', 'ArtProvv2')) OR (TABLE_NAME = 'agentiprovvigionivariazioni' AND COLUMN_NAME IN ('id', 'AgentiId', 'ClientiId', 'ArticoliId', 'Provvigione', 'Dal', 'Al')) OR (TABLE_NAME = 'utentiagenti' AND COLUMN_NAME IN ('id', 'UtentiId', 'AgenteId', 'Provvigione1')) OR (TABLE_NAME = 'articoli_provvigioni' AND COLUMN_NAME IN ('id', 'ArticoliId', 'Provvigione1', 'Provvigione2')) OR (TABLE_NAME = 'documentiagenti' AND COLUMN_NAME IN ('DocumentiId', 'DocumentiRigheId', 'AgenteId', 'Provvigione1', 'SubAgenteId', 'Provvigione2'))));
SET @ks_pre = IF(@ks_priv = 6 AND @ks_col = 27 AND @ks_r1 IN ('ASSENTE', 'NUOVA') AND @ks_r2 IN ('ASSENTE', 'NUOVA') AND @ks_r3 IN ('VECCHIA', 'NUOVA', 'ASSENTE'), 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r2 AS ProvvigioneAgenteLeggi, @ks_r3 AS Moddocumentiagenti, @ks_priv AS PrivilegiSuSei, @ks_col AS CampiSuVentisette;
-- MySQL non accetta DROP e CREATE di routine in PREPARE: se il controllo non passa la sessione resta in SOLA LETTURA e MySQL li rifiuta (errore 1792).
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND COALESCE(@KeepStoreConfirmAgentiCompensiRollback, 0) = 1 AND NOT EXISTS (SELECT 1 FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_DEFINITION LIKE '%ProvvigioneAgente%'), 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND COALESCE(@KeepStoreConfirmAgentiCompensiRollback, 0) = 1 AND NOT EXISTS (SELECT 1 FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_DEFINITION LIKE '%ProvvigioneAgente%'), 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE_O_ORDINE_DEL_SITO_ANCORA_NUOVO');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_cs = COALESCE((SELECT CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3');
SET @ks_co = COALESCE((SELECT CONVERT(r.COLLATION_CONNECTION USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3_general_ci');
SET @ks_cs_prima = @@session.character_set_client;
SET @ks_co_prima = @@session.collation_connection;
SET SESSION character_set_client = @ks_cs;
SET SESSION collation_connection = @ks_co;
-- le routine restano nel modo SQL e nei caratteri che hanno gia su questo database
SET SESSION sql_mode = @ks_modo;

DELIMITER $$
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
DROP PROCEDURE IF EXISTS `ProvvigioneAgenteLeggi`$$
DROP PROCEDURE IF EXISTS `ProvvigioneAgente`$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION character_set_client = @ks_cs_prima;
SET SESSION collation_connection = @ks_co_prima;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(@ks_r1 = 'ASSENTE' AND @ks_r2 = 'ASSENTE' AND @ks_r3 = 'VECCHIA', 'AGENTI_COMPENSI_DB_ROLLBACK_OK', 'STOP: routine non ripristinate') AS Esito;
SET @KeepStoreConfirmAgentiCompensiRollback = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_col = NULL;
SET @ks_grantee = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 3. Ordine del sito (SITO-AGENTI-CALCOLO-1A)

Anche `Carrello_Documento`, la routine che salva l'ordine del sito, usa la regola unica: ogni riga prende la percentuale del suo articolo. Prima tutte le righe prendevano quella del cliente. Stessi parametri; nessun file del sito cambia; gli ordini già fatti restano come sono. Se manca ogni percentuale l'ordine si salva lo stesso, con compenso zero.

**Ordini senza campi vuoti (AGENTI-ORDINE-SITO-2A, richiesta del PO del 02/01/2027).** La stessa routine nuova corregge anche:

| Che cosa | Prima | Dopo |
|---|---|---|
| Imponibile e IVA in fondo all'ordine | senza il buono sconto e, nell'imponibile, senza l'assicurazione | tutto compreso; il totale da pagare non cambia |
| Riga del buono | codice a barre, seconda descrizione e magazzino vuoti (NULL), unità inesistente: il prelievo in fattura si fermava | gli stessi valori del buono scritto a mano nel gestionale |
| Indirizzo del cliente e della consegna | spariva tutto se mancava un solo dato, per esempio il telefono | manca solo quel dato; resta vuoto soltanto se mancano via, città e CAP insieme |
| Indirizzo di consegna di un altro cliente | la routine lo accettava (il sito lo controlla già prima) | non viene usato né salvato |

Provato sul LAB il 02/01/2027, rimesso poi com'era: 33 ordini finti, 11 errori messi apposta e tutti scoperti, blocchi ripetuti e ritorno indietro. Non provato: il documento aperto dal gestionale dopo questa correzione e l'esecuzione su `taikun`.

Il blocco **dati** sistema le righe del buono degli ordini già salvati: solo i campi vuoti, mai importi o totali.

> **IMPORTANTE: il blocco dati va eseguito a parte in ogni negozio.** Cambia righe, non routine, quindi il programma di allineamento non lo porta negli altri database. In testa al blocco ci sono database e account attesi: si cambiano solo quelle due righe, e se non corrispondono a dove si è collegati il blocco si ferma senza scrivere niente.

**Finché lo script non è stato eseguito non togliere la spunta alla riga del buono quando si preleva l'ordine in fattura:** la fattura uscirebbe a prezzo pieno.

**Quando:** subito dopo i blocchi dei compensi, nella stessa serata, con il sito fermo per qualche secondo. Nell'ordine: **preflight**, **routine**, **verify**, **dati** qui sotto, poi l'allineamento. Se dopo l'allineamento un sito dà l'errore 1370 su `Carrello_Documento`, l'utente di quel sito ha perso il permesso di eseguirla: lo ridà Enzo. Il rollback dell'ordine del sito va sempre **prima** di quello dei compensi, che altrimenti si ferma da solo.

## 20261230_AGENTI_ORDINE_SITO_1A_preflight.sql

```sql
-- SITO-AGENTI-CALCOLO-1A (preflight, SOLA LETTURA). Esito atteso: AGENTI_ORDINE_SITO_DB_PREFLIGHT_OK. Va dopo i compensi.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r4 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('e8c56c2ef21d164ea21bf28d972f33e0278dad71f0fd8a1372f202e583b38e91' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('03f86ff6b81b98d03b0268ff6650c8237297c6943de3448eaeb69d8e42f7781e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- se la routine manca (blocco interrotto a meta) si ricrea con il modo e i caratteri che aveva
-- i totali li calcola Carrello_Totali, che deve essere quella della catena degli ordini
SET @ks_totok = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Totali' AND r.ROUTINE_TYPE = 'PROCEDURE' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('18049b4716c3107b262fad99bd4974d55216068bf7d34eae6186a25ee3060c47' USING utf8mb4));
SET @ks_firma = (SELECT CONVERT(GROUP_CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', DATA_TYPE ORDER BY ORDINAL_POSITION SEPARATOR ',') USING utf8mb4) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Carrello_Documento' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_firmaok = IF(@ks_firma = CONVERT('IN pLoginId int,IN pTipoDoc int,IN pTipoPagamento int,IN pVettore int,IN pUtentiInirizzoId int,IN pCostoAssicurazione double,IN pCostoSpedizione double,IN pArrotondamento double,IN pCostoPagamento double,IN pNoteSpedizione varchar,IN pUtenteAbilitatoRC int,IN pIvaVettore double,IN pStatiId int,IN pBuonoScontoDescrizione varchar,IN pBuonoScontoCodice varchar,IN pBuonoScontoTotale double,IN pBuonoScontoIdIVA int,IN pBuonoScontoValoreIva double,OUT DocumentoMemorizzato int' USING utf8mb4), 1, 0);
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_cs = COALESCE((SELECT CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3');
SET @ks_co = COALESCE((SELECT CONVERT(r.COLLATION_CONNECTION USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3_general_ci');
SET @ks_sic = (SELECT CONVERT(r.SECURITY_TYPE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_prop = (SELECT CONVERT(r.DEFINER USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_propok = IF(@ks_prop = CONVERT(CURRENT_USER() USING utf8mb4), 1, 0);
SET @ks_ritorno = IF((@ks_r4 = 'ASSENTE' OR (@ks_r4 IN ('VECCHIA', 'NUOVA') AND @ks_firmaok = 1 AND @ks_sic = 'DEFINER' AND @ks_propok = 1)) AND @ks_modo NOT LIKE '%ANSI_QUOTES%', 1, 0);
SET @ks_pre = IF(@ks_ritorno = 1 AND @ks_r1 = 'NUOVA' AND @ks_totok = 1, 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r4 AS Carrello_Documento, @ks_totok AS TotaliOk, @ks_firmaok AS FirmaOk, @ks_sic AS Sicurezza, @ks_propok AS ProprietarioOk, @ks_modo AS ModoSql, @ks_cs AS Caratteri;
SELECT IF(@ks_r4 = 'ASSENTE', 'STOP: manca Carrello_Documento e il sito non accetta ordini: eseguire subito il blocco routine', IF(@ks_pre = 1, 'AGENTI_ORDINE_SITO_DB_PREFLIGHT_OK', IF(@ks_r1 <> 'NUOVA', 'STOP: prima eseguire i blocchi dei compensi', 'STOP: mandare a Claude la tabella qui sopra'))) AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_ritorno = NULL;
SET @ks_totok = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_r4 = NULL;
SET @ks_firma = NULL;
SET @ks_firmaok = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_sic = NULL;
SET @ks_prop = NULL;
SET @ks_propok = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
```

## 20261230_AGENTI_ORDINE_SITO_1A_routine.sql

```sql
-- SITO-AGENTI-CALCOLO-1A (routine): l ordine del sito usa la regola unica dell agente e non lascia campi vuoti. Nessun ordine gia fatto cambia. Ripetibile.
-- Esito atteso: AGENTI_ORDINE_SITO_DB_ROUTINE_OK. Se si ferma DOPO PRECONDIZIONI_OK, rieseguire subito questo blocco: senza la routine il sito non accetta ordini.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r4 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('e8c56c2ef21d164ea21bf28d972f33e0278dad71f0fd8a1372f202e583b38e91' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('03f86ff6b81b98d03b0268ff6650c8237297c6943de3448eaeb69d8e42f7781e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- se la routine manca (blocco interrotto a meta) si ricrea con il modo e i caratteri che aveva
-- i totali li calcola Carrello_Totali, che deve essere quella della catena degli ordini
SET @ks_totok = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Totali' AND r.ROUTINE_TYPE = 'PROCEDURE' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('18049b4716c3107b262fad99bd4974d55216068bf7d34eae6186a25ee3060c47' USING utf8mb4));
SET @ks_firma = (SELECT CONVERT(GROUP_CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', DATA_TYPE ORDER BY ORDINAL_POSITION SEPARATOR ',') USING utf8mb4) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Carrello_Documento' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_firmaok = IF(@ks_firma = CONVERT('IN pLoginId int,IN pTipoDoc int,IN pTipoPagamento int,IN pVettore int,IN pUtentiInirizzoId int,IN pCostoAssicurazione double,IN pCostoSpedizione double,IN pArrotondamento double,IN pCostoPagamento double,IN pNoteSpedizione varchar,IN pUtenteAbilitatoRC int,IN pIvaVettore double,IN pStatiId int,IN pBuonoScontoDescrizione varchar,IN pBuonoScontoCodice varchar,IN pBuonoScontoTotale double,IN pBuonoScontoIdIVA int,IN pBuonoScontoValoreIva double,OUT DocumentoMemorizzato int' USING utf8mb4), 1, 0);
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_cs = COALESCE((SELECT CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3');
SET @ks_co = COALESCE((SELECT CONVERT(r.COLLATION_CONNECTION USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3_general_ci');
SET @ks_sic = (SELECT CONVERT(r.SECURITY_TYPE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_prop = (SELECT CONVERT(r.DEFINER USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_propok = IF(@ks_prop = CONVERT(CURRENT_USER() USING utf8mb4), 1, 0);
SET @ks_ritorno = IF((@ks_r4 = 'ASSENTE' OR (@ks_r4 IN ('VECCHIA', 'NUOVA') AND @ks_firmaok = 1 AND @ks_sic = 'DEFINER' AND @ks_propok = 1)) AND @ks_modo NOT LIKE '%ANSI_QUOTES%', 1, 0);
SET @ks_pre = IF(@ks_ritorno = 1 AND @ks_r1 = 'NUOVA' AND @ks_totok = 1, 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r4 AS Carrello_Documento, @ks_totok AS TotaliOk, @ks_firmaok AS FirmaOk, @ks_sic AS Sicurezza, @ks_propok AS ProprietarioOk, @ks_modo AS ModoSql, @ks_cs AS Caratteri;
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
SET @ks_cs_prima = @@session.character_set_client;
SET @ks_co_prima = @@session.collation_connection;
SET SESSION character_set_client = @ks_cs;
SET SESSION collation_connection = @ks_co;
-- la routine resta nel modo SQL e nei caratteri che ha gia su questo database
SET SESSION sql_mode = @ks_modo;

DROP PROCEDURE IF EXISTS `Carrello_Documento`;
DELIMITER $$
CREATE PROCEDURE `Carrello_Documento`(IN pLoginId INT(11),
IN pTipoDoc INT(11), IN pTipoPagamento INT(11), IN pVettore INT(11), IN pUtentiInirizzoId INT(11),
 IN pCostoAssicurazione DOUBLE(15,5), IN pCostoSpedizione DOUBLE(15,5), IN pArrotondamento DOUBLE(15,5),
 IN pCostoPagamento DOUBLE(15,5), IN pNoteSpedizione VARCHAR(255), IN pUtenteAbilitatoRC INT(1), IN pIvaVettore DOUBLE(15,5), IN pStatiId INT(11),
 IN pBuonoScontoDescrizione VARCHAR(255), IN pBuonoScontoCodice VARCHAR(20), IN pBuonoScontoTotale DOUBLE(15,5), IN pBuonoScontoIdIVA INT(11),
 IN pBuonoScontoValoreIva DOUBLE(15,5), OUT DocumentoMemorizzato INT(11))
BEGIN
	DECLARE finito INT DEFAULT 0;
	DECLARE ndoc INT(11) DEFAULT 0;
	DECLARE datadoc DATE;
	DECLARE IdUtente INT(11);
	DECLARE	Azienda INT(11);
	DECLARE pRagioneSociale VARCHAR(200);
	DECLARE pCognomeNome VARCHAR(150);
	DECLARE pPiva VARCHAR(20);
	DECLARE pCodiceFiscale VARCHAR(20);
	DECLARE pIndirizzo VARCHAR(200);
	DECLARE pCitta VARCHAR(150);
	DECLARE pCap VARCHAR(6);
	DECLARE pProvincia VARCHAR(20);
	DECLARE pTelefono VARCHAR(50);
	DECLARE pFax VARCHAR(50);
	DECLARE pRagioneSocialeA VARCHAR(200);
	DECLARE pNomeA VARCHAR(200);
	DECLARE pIndirizzoA VARCHAR(200);
	DECLARE pCittaA VARCHAR(150);
	DECLARE pCapA VARCHAR(6);
	DECLARE pZonaA VARCHAR(200);
	DECLARE pNoteA VARCHAR(200);
	DECLARE pTelefonoA VARCHAR(50);
	DECLARE pFaxA VARCHAR(50);
	DECLARE pProvinciaA VARCHAR(20);
	DECLARE sede1 VARCHAR(255);
	DECLARE sede2 VARCHAR(255);
	DECLARE nSede INT DEFAULT 0;
	DECLARE nAltri INT DEFAULT 0;
	DECLARE pArticoliId INT(11);
	DECLARE pTCId INT(11);
	DECLARE pEan VARCHAR(50);
	DECLARE pCodice VARCHAR(50);
	DECLARE pDescrizione1 VARCHAR(255);
	DECLARE pDescrizione2 VARCHAR(255);
	DECLARE pProdottoGratis INT(1);
	DECLARE pPeso DOUBLE(15,3);
	DECLARE pUmId INT(11);
	DECLARE pQnt DECIMAL(15,8);
	DECLARE pInventoryQnt DECIMAL(15,8);
	DECLARE pnListino INT(11);
	DECLARE pPrezzo DOUBLE(15,3);
	DECLARE parIva DOUBLE(15,3);
	DECLARE parValoreIva DOUBLE(15,3);
	DECLARE pImporto DOUBLE(15,3);
	DECLARE pImportoIvato DOUBLE(15,3);
	DECLARE IdDocumento INT(11);
	DECLARE pFido DOUBLE(15,3) DEFAULT 0;
	DECLARE impegna INT(11) DEFAULT 0;
	DECLARE imponibile DOUBLE(15,3) DEFAULT 0;
	DECLARE totpeso DOUBLE(15,3) DEFAULT 0;
	DECLARE totsconto DOUBLE(15,3) DEFAULT 0;
	DECLARE totdoc DOUBLE(15,3) DEFAULT 0;
	DECLARE	totiva DOUBLE(15,3) DEFAULT 0;
	DECLARE impTot DECIMAL(15,2);
	DECLARE ivaTot DECIMAL(15,2);
	DECLARE docTot DECIMAL(15,2);
	DECLARE trovato BOOLEAN DEFAULT FALSE;
	DECLARE DocTrovato INT(11);
	DECLARE pAgente INT(11) DEFAULT 0;
	DECLARE pSubAgente INT(11) DEFAULT 0;
	DECLARE pProvv1 DOUBLE(15,3) DEFAULT 0;
	DECLARE pProvv2 DOUBLE(15,3) DEFAULT 0;
	DECLARE pProvvRiga DECIMAL(15,3) DEFAULT 0;
	DECLARE pMotivo VARCHAR(20);
	DECLARE pArticoloRiga INT(11);
	DECLARE idRiga INT(11);
	DECLARE Conto INT(11);
	DECLARE pDescrizioneIvaRC VARCHAR(100);
	DECLARE pIdIvaRC INT(11) DEFAULT -1;
	DECLARE pValoreIvaRC DOUBLE(15,3) DEFAULT -1;
	DECLARE pidEsenzioneIva INT(11) DEFAULT -1;
	DECLARE pValoreEsenzioneIva DOUBLE(15,3) DEFAULT -1;
	DECLARE pDescrizioneEsenzioneIva VARCHAR(100);
	DECLARE causaletrasportoid INT(11) DEFAULT -1;
	DECLARE causaleportoid INT(11) DEFAULT -1;
	DECLARE causaleaspettoid INT(11) DEFAULT -1;

	DECLARE invFound INT DEFAULT 0;

	DECLARE dtInventory CURSOR FOR
	SELECT ArticoliId, TCId, SUM(CAST(Qnt AS DECIMAL(15,8)))
		FROM carrello
		WHERE LoginId=pLoginId
		GROUP BY ArticoliId, TCId
		ORDER BY ArticoliId, TCId;

	DECLARE dtRighe CURSOR FOR
	SELECT id,ArticoliId
		FROM documentirighe
		WHERE DocumentiId=IdDocumento;

	DECLARE dtConto CURSOR FOR
	SELECT ContoSpedizione
		FROM pagamentitipo
		WHERE id=pTipoPagamento;

	DECLARE dtCarrello CURSOR FOR
	SELECT articoliid,TCId,ean,codice,descrizione1,descrizione2,peso,umid,qnt,nListino,prezzo,iva,Valoreiva,Importo,ImportoIvato,Prodotto_Gratis,DescrizioneIvaRC,IdIvaRC,ValoreIvaRC,idEsenzioneIva,ValoreEsenzioneIva,DescrizioneEsenzioneIva
		FROM vCarrello
		WHERE loginId=pLoginId;
	DECLARE CONTINUE HANDLER FOR SQLSTATE '02000' SET finito = 1;

	SET impegna=COALESCE((SELECT MAX(ImpegnaQnt) FROM tipodocumenti WHERE id=pTipoDoc AND Web=1),-1);
	IF impegna<>1 THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
	END IF;
	IF EXISTS (SELECT 1 FROM carrello WHERE LoginId=pLoginId AND (Qnt IS NULL OR Qnt<>ROUND(Qnt,5))) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
	END IF;
	IF EXISTS (SELECT 1 FROM carrello c WHERE c.LoginId=pLoginId
		AND NOT EXISTS (SELECT 1 FROM vCarrello v WHERE v.id=c.id AND v.LoginId=pLoginId)) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
	END IF;	SET finito=0;
	OPEN dtInventory;
	InventoryLoop: LOOP
		FETCH dtInventory INTO pArticoliId,pTCId,pInventoryQnt;
		IF finito=1 THEN LEAVE InventoryLoop; END IF;
		SET invFound=1;
		IF pArticoliId IS NULL OR pArticoliId<=0 OR pTCId IS NULL OR pInventoryQnt IS NULL OR pInventoryQnt<=0 THEN
			SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
		END IF;
		UPDATE articoli_giacenze
		SET Impegnata=COALESCE(Impegnata,0)+pInventoryQnt
		WHERE MagazziniId=1
		  AND ArticoliId=pArticoliId
		  AND TCId=pTCId
		  AND COALESCE(Giacenza,0)-COALESCE(Impegnata,0)>=pInventoryQnt;
		IF ROW_COUNT()<>1 THEN
			SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_UNAVAILABLE';
		END IF;
	END LOOP;
	CLOSE dtInventory;
	IF invFound=0 THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_EMPTY_CART';
	END IF;

	OPEN dtCarrello;
	FETCH dtCarrello INTO pArticoliId,pTCId,pEan,pCodice,pDescrizione1,pdescrizione2,pPeso,pUmId,pQnt,pnListino,pPrezzo,parIva,parValoreIva,pImporto,pImportoIvato,pProdottoGratis,pDescrizioneIvaRC,pIdIvaRC,pValoreIvaRC,pidEsenzioneIva,pValoreEsenzioneIva,pDescrizioneEsenzioneIva;

	OPEN dtConto;
	FETCH dtConto INTO Conto;

	SELECT MAX(ndocumento) AS nmax
		INTO ndoc
		FROM documenti WHERE YEAR(datadocumento)=YEAR(CURRENT_TIMESTAMP) AND tipodocumentiid=pTipoDoc;
		IF ndoc IS NULL THEN
			SET ndoc=1;
		ELSE
			SET ndoc=ndoc+1;
		END IF;
		SET datadoc=CURRENT_TIMESTAMP;


	SELECT UtentiId,AziendeId INTO IdUtente,Azienda FROM vlogin WHERE id=pLoginId LIMIT 1;

	SELECT AgenteId,Provvigione1,SubAgenteId,Provvigione2 INTO pAgente,pProvv1,pSubAgente,pProvv2 FROM utentiagenti WHERE UtentiId=idUtente;
	/* percentuale dell agente: regola unica col gestionale, prima il cliente o l abituale per la testata */
	IF pAgente>0 THEN
		CALL ProvvigioneAgente(pAgente,IdUtente,NULL,datadoc,pProvvRiga,pMotivo);
		SET pProvv1=pProvvRiga;
	END IF;

	SELECT RagioneSociale,CognomeNome,piva,codicefiscale,indirizzo,citta,cap,provincia,telefono,IFNULL(fax,'')
		INTO pRagioneSociale,pCognomeNome,pPiva,pCodiceFiscale,pIndirizzo,pCitta,pCap,pProvincia,pTelefono,pFax
		FROM utenti
		WHERE id=idUtente;
		/* un pezzo mancante non svuota l indirizzo; senza via, citta e cap resta vuoto */
		IF COALESCE(pIndirizzo,pCitta,pCap) IS NOT NULL THEN SET sede1=LEFT(CONCAT(COALESCE(pIndirizzo,''),CHAR(13),CHAR(10),COALESCE(pCap,'')," ", COALESCE(pCitta,'')," ",  COALESCE(pProvincia,''),CHAR(13),CHAR(10),"Tel. ",COALESCE(pTelefono,''),CHAR(13),CHAR(10),"Fax. ",COALESCE(pFax,'')),255); END IF;

	IF pUtentiInirizzoId<>0 THEN
		SELECT IFNULL(RagioneSocialeA,''), NomeA, IndirizzoA,CittaA,CapA,ProvinciaA,Zona,Note,telefonoA,IFNULL(faxA,'')
			INTO pRagioneSocialeA, pNomeA, pIndirizzoA,pCittaA,pCapA,pProvinciaA,pZonaA,pNoteA,pTelefonoA,pFaxA
			FROM utentiindirizzi WHERE id=pUtentiInirizzoId AND utenteid=idUtente LIMIT 1;
		SET nSede=(SELECT COUNT(*) FROM utentiindirizzi WHERE id=pUtentiInirizzoId AND utenteid=idUtente AND COALESCE(IndirizzoA,CittaA,CapA) IS NOT NULL);
		SET nAltri=(SELECT COUNT(*) FROM utentiindirizzi WHERE id=pUtentiInirizzoId AND utenteid<>idUtente);
		IF nSede>0 THEN SET sede2=LEFT(CONCAT(COALESCE(pRagioneSocialeA,'')," ", COALESCE(pNomeA,''),CHAR(13),CHAR(10), COALESCE(pIndirizzoA,''),CHAR(13),CHAR(10),COALESCE(pCapA,'')," ", COALESCE(pCittaA,'')," ",  COALESCE(pProvinciaA,''),CHAR(13),CHAR(10),COALESCE(pZonaA,''),CHAR(13),CHAR(10),"Tel. ",COALESCE(pTelefonoA,''),CHAR(13),CHAR(10),"Fax. ",COALESCE(pFaxA,''),CHAR(13),CHAR(10),COALESCE(pNoteA,'')),255); END IF;

	ELSE
		SELECT IFNULL(RagioneSocialeA,''), NomeA, IndirizzoA, CittaA, CapA, ProvinciaA,telefonoA,IFNULL(faxA,'')
			INTO pRagioneSocialeA,pNomeA, pIndirizzoA, pCittaA, pCapA, pProvinciaA,pTelefonoA,pFaxA
			FROM utentiindirizzi WHERE utenteid=idUtente AND predefinito=1 LIMIT 1;
		SET nSede=(SELECT COUNT(*) FROM utentiindirizzi WHERE utenteid=idUtente AND predefinito=1 AND COALESCE(IndirizzoA,CittaA,CapA) IS NOT NULL);
		IF nSede>0 THEN SET sede2=LEFT(CONCAT(COALESCE(pRagioneSocialeA,'')," ", COALESCE(pNomeA,''),CHAR(13),CHAR(10),COALESCE(pIndirizzoA,''),CHAR(13),CHAR(10),COALESCE(pCapA,'')," ", COALESCE(pCittaA,'')," ",  COALESCE(pProvinciaA,''),CHAR(13),CHAR(10),"Tel. ",COALESCE(pTelefonoA,''),CHAR(13),CHAR(10),"Fax. ",COALESCE(pFaxA,'')),255); END IF;
	END IF;


	WHILE NOT trovato DO
		SELECT ndocumento INTO DocTrovato
		FROM documenti
		WHERE YEAR(datadocumento) = YEAR(CURRENT_TIMESTAMP)
			AND tipodocumentiid=pTipoDoc
			AND ndocumento=ndoc;
		IF DocTrovato=ndoc THEN
			SET ndoc=ndoc+1;
		ELSE
			SET trovato=TRUE;
		END IF;
	END WHILE;

	IF ISNULL(pCognomeNome) THEN
		SET pCognomeNome='';
	END IF;
INSERT INTO documenti SET
		TipoDocumentiId=pTipoDoc,
		AziendeId=Azienda,
		NDocumento=ndoc,
		DataDocumento=datadoc,
		UtentiId=idUtente,
		Utente=CONCAT(pRagioneSociale,' ',pCognomeNome),
		SedeLegale=sede1,
		DestinazioneMerci=sede2,
		Piva=pPiva,
		CodiceFiscale=pCodiceFiscale,
		ScontoExtra=0,
		Fido=pFido,
		PagamentiTipoId=pTipoPagamento,
		Listino=pnlistino,
		AgentiId=pAgente,
		Provvigione=pProvv1,
		SubAgentiId=pSubAgente,
		Provvigione2=pProvv2,
		StatiId=pStatiId,
		NoteEsterne=pNoteSpedizione,
		Arrotondamento=pArrotondamento,
		CodiceBuonoSconto=pBuonoScontoCodice,
		ValoreBuonoSconto=0,
		Ordine_Web=1,
		utentiIndirizziId=IF(nAltri>0,0,pUtentiInirizzoId);
		SELECT last_insert_id() INTO IdDocumento;
		SELECT NDocumento INTO ndoc FROM documenti WHERE id=IdDocumento;


	Ciclo: REPEAT
		INSERT INTO documentirighe SET
			DocumentiId=IdDocumento,
			ArticoliId=pArticoliId,
			TCId=pTCId,
			Ean=pEan,
			Codice=pCodice,
			Descrizione1=pDescrizione1,
			um=pUmId,
			peso=pPeso,
			prezzo=pPrezzo,
			Qnt=CAST(pQnt AS DECIMAL(15,5)),
			sc1=0,
			sc2=0,
			sc3=0,
			importo=pImporto,
			iva=IF((pUtenteAbilitatoRC=1) AND (pIdIvaRC>-1),pIdIvaRC,IF(pidEsenzioneIva>-1,pidEsenzioneIva,parIva)),
			omaggio=0,
			movimento=0,
			movimentato=0,
			SpGratis=pProdottoGratis,
			MagazziniID=1,
			QntEvadibile=CAST(pQnt AS DECIMAL(15,5)),
			QntEvasa=0,
			IdConto=Conto,
			tiporiga='A';
			SET imponibile=imponibile+pImporto;
                        IF NOT ISNULL(pPeso) THEN
				SET totpeso=totpeso+(pPeso*pQnt);
			END IF;
			SET totsconto=0;
			SET totiva=totiva+IF((pUtenteAbilitatoRC=1) AND (pIdIvaRC>-1),pImporto*pValoreIvaRC/100,IF(pidEsenzioneIva>-1,pImporto*pValoreEsenzioneIva/100,pImporto*parValoreIva/100));
		SET finito=0;
		FETCH dtCarrello INTO pArticoliId,pTCId,pEan,pCodice,pDescrizione1,pdescrizione2,pPeso,pUmId,pQnt,pnListino,pPrezzo,parIva,parValoreIva,pImporto,pImportoIvato,pProdottoGratis,pDescrizioneIvaRC,pIdIvaRC,pValoreIvaRC,pidEsenzioneIva,pValoreEsenzioneIva,pDescrizioneEsenzioneIva;
        UNTIL finito=1
	END REPEAT Ciclo;


	SET finito=0;
	OPEN dtRighe;
	FETCH dtRighe INTO idRiga,pArticoloRiga;
	Ciclo_2:REPEAT
		SET pProvvRiga=pProvv1;
		IF pAgente>0 THEN
			CALL ProvvigioneAgente(pAgente,IdUtente,pArticoloRiga,datadoc,pProvvRiga,pMotivo);
		END IF;
		INSERT INTO documentiagenti SET
			DocumentiId=IdDocumento,
			documentirigheId=idRiga,
			AgenteId=pAgente,
			Provvigione1=pProvvRiga,
			SubAgenteId=pSubAgente,
			Provvigione2=pProvv2;
	SET finito=0;
	FETCH dtRighe INTO idRiga,pArticoloRiga;
	UNTIL finito=1
	END REPEAT Ciclo_2;

	SET totiva=totiva+(pCostoSpedizione*pIvaVettore/100)+(pCostoAssicurazione*pIvaVettore/100);
	SET totdoc=ROUND(imponibile,2)+ROUND(totiva,2);
	CALL Carrello_Totali(pLoginId,pCostoAssicurazione,pCostoSpedizione,pArrotondamento,pCostoPagamento,pUtenteAbilitatoRC,pIvaVettore,pBuonoScontoTotale,pBuonoScontoValoreIva,impTot,ivaTot,docTot);


	SELECT CausaliAspettoId,CausaliPortoId,CausaliTrasportoId INTO causaleaspettoid,causaleportoid,causaletrasportoid FROM tipodocumenti WHERE tipodocumenti.`id` = pTipoDoc;

	INSERT INTO documentipie SET
		DocumentiId=idDocumento,
		costoassicurazione=pCostoAssicurazione,
		costospedizione=pCostoSpedizione,
		costopagamento=pCostoPagamento,
		VettoriId=pVettore,
		Peso=totpeso,
		CausaliTrasportoId=causaletrasportoid,
		CausaliPortoId=causaleportoid,
		CausaliAspettoId=causaleaspettoid,
		TotImponibile=Imponibile+pCostoSpedizione+pCostoAssicurazione+pBuonoScontoTotale,
		TotSconto=totsconto,
		TotIva=ivaTot,
		TotaleDocumento=docTot,
		TotMerce=impTot,
		TotServizi=0,
		ScontoMerce=0,
		ScontoServizi=0,
		NettoMerce=TotMerce-totsconto,
		NettoServizi=0;
	DELETE FROM documentiplus WHERE documentiid=idDocumento;

	INSERT INTO documentiplus SET
		DocumentiId=idDocumento,
		Assicurazione=0,
		CalcolaAssicurazione=IF(pCostoAssicurazione>0,1,0),
		Pagamento=0,
		Spedizione=0;

	DELETE FROM carrello WHERE loginid=pLoginId;
	SET DocumentoMemorizzato=ndoc;

	INSERT INTO controllaArrotondamento SET
		DocumentiId=idDocumento;

	IF (pBuonoScontoTotale<0) THEN
		INSERT INTO documentirighe SET
		DocumentiId=IdDocumento,
		Ean='',
		Codice='BUONOSCONTO',
		Descrizione2='',
		MagazziniId=-1,
		prezzo=pBuonoScontoTotale,
		qnt=1,
		um=0,
		idConto=442,
		iva=pBuonoScontoIdIVA,
		importo=prezzo,
		Descrizione1=pBuonoScontoDescrizione,
		tiporiga='D';


	END IF;
    END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION character_set_client = @ks_cs_prima;
SET SESSION collation_connection = @ks_co_prima;
SET @ks_r4 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('e8c56c2ef21d164ea21bf28d972f33e0278dad71f0fd8a1372f202e583b38e91' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('03f86ff6b81b98d03b0268ff6650c8237297c6943de3448eaeb69d8e42f7781e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_r4 = 'NUOVA', 'AGENTI_ORDINE_SITO_DB_ROUTINE_OK', 'STOP: routine non aggiornata') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_ritorno = NULL;
SET @ks_totok = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_r4 = NULL;
SET @ks_firma = NULL;
SET @ks_firmaok = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_sic = NULL;
SET @ks_prop = NULL;
SET @ks_propok = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
```

## 20261230_AGENTI_ORDINE_SITO_1A_verify.sql

```sql
-- SITO-AGENTI-CALCOLO-1A (verify, SOLA LETTURA). Esito atteso: AGENTI_ORDINE_SITO_DB_VERIFY_OK.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r4 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('e8c56c2ef21d164ea21bf28d972f33e0278dad71f0fd8a1372f202e583b38e91' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('03f86ff6b81b98d03b0268ff6650c8237297c6943de3448eaeb69d8e42f7781e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- se la routine manca (blocco interrotto a meta) si ricrea con il modo e i caratteri che aveva
-- i totali li calcola Carrello_Totali, che deve essere quella della catena degli ordini
SET @ks_totok = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Totali' AND r.ROUTINE_TYPE = 'PROCEDURE' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('18049b4716c3107b262fad99bd4974d55216068bf7d34eae6186a25ee3060c47' USING utf8mb4));
SET @ks_firma = (SELECT CONVERT(GROUP_CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', DATA_TYPE ORDER BY ORDINAL_POSITION SEPARATOR ',') USING utf8mb4) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Carrello_Documento' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_firmaok = IF(@ks_firma = CONVERT('IN pLoginId int,IN pTipoDoc int,IN pTipoPagamento int,IN pVettore int,IN pUtentiInirizzoId int,IN pCostoAssicurazione double,IN pCostoSpedizione double,IN pArrotondamento double,IN pCostoPagamento double,IN pNoteSpedizione varchar,IN pUtenteAbilitatoRC int,IN pIvaVettore double,IN pStatiId int,IN pBuonoScontoDescrizione varchar,IN pBuonoScontoCodice varchar,IN pBuonoScontoTotale double,IN pBuonoScontoIdIVA int,IN pBuonoScontoValoreIva double,OUT DocumentoMemorizzato int' USING utf8mb4), 1, 0);
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_cs = COALESCE((SELECT CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3');
SET @ks_co = COALESCE((SELECT CONVERT(r.COLLATION_CONNECTION USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3_general_ci');
SET @ks_sic = (SELECT CONVERT(r.SECURITY_TYPE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_prop = (SELECT CONVERT(r.DEFINER USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_propok = IF(@ks_prop = CONVERT(CURRENT_USER() USING utf8mb4), 1, 0);
SET @ks_ritorno = IF((@ks_r4 = 'ASSENTE' OR (@ks_r4 IN ('VECCHIA', 'NUOVA') AND @ks_firmaok = 1 AND @ks_sic = 'DEFINER' AND @ks_propok = 1)) AND @ks_modo NOT LIKE '%ANSI_QUOTES%', 1, 0);
SET @ks_pre = IF(@ks_ritorno = 1 AND @ks_r1 = 'NUOVA' AND @ks_totok = 1, 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r4 AS Carrello_Documento, @ks_totok AS TotaliOk, @ks_firmaok AS FirmaOk, @ks_sic AS Sicurezza, @ks_propok AS ProprietarioOk, @ks_modo AS ModoSql, @ks_cs AS Caratteri;
SELECT IF(@ks_pre = 1 AND @ks_r4 = 'NUOVA', 'AGENTI_ORDINE_SITO_DB_VERIFY_OK', 'STOP: routine diversa da quella attesa') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_ritorno = NULL;
SET @ks_totok = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_r4 = NULL;
SET @ks_firma = NULL;
SET @ks_firmaok = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_sic = NULL;
SET @ks_prop = NULL;
SET @ks_propok = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
```

## 20261230_AGENTI_ORDINE_SITO_1A_dati.sql

```sql
-- SITO-AGENTI-CALCOLO-1A (dati): riga del buono degli ordini del sito gia salvati, ferma al prelievo in fattura perche ha campi vuoti (NULL).
-- Scrive solo Ean, Descrizione2, unita di misura e magazzino di quelle righe: importi, IVA e totali non si toccano. Ripetibile.
-- Esito atteso: AGENTI_ORDINE_SITO_DB_DATI_OK. La prima tabella mostra le righe prima della scrittura.
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT r.id AS Riga, r.DocumentiId AS Documento, r.Ean, r.Descrizione2, r.um, r.MagazziniId, r.importo FROM documentirighe r JOIN documenti d ON d.id = r.DocumentiId WHERE r.Codice = 'BUONOSCONTO' AND r.TipoRiga = 'D' AND COALESCE(r.ArticoliId, 0) <= 0 AND r.Ean IS NULL AND d.Ordine_Web = 1 ORDER BY r.id;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'UPDATE documentirighe r JOIN documenti d ON d.id = r.DocumentiId SET r.Ean = '''', r.Descrizione2 = COALESCE(r.Descrizione2, ''''), r.um = IF(r.um = -1, 0, r.um), r.MagazziniId = COALESCE(r.MagazziniId, -1) WHERE r.Codice = ''BUONOSCONTO'' AND r.TipoRiga = ''D'' AND COALESCE(r.ArticoliId, 0) <= 0 AND r.Ean IS NULL AND d.Ordine_Web = 1', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
SELECT ROW_COUNT() AS RigheCorrette;
DEALLOCATE PREPARE ks_st;
SELECT IF((SELECT COUNT(*) FROM documentirighe r JOIN documenti d ON d.id = r.DocumentiId WHERE r.Codice = 'BUONOSCONTO' AND r.TipoRiga = 'D' AND COALESCE(r.ArticoliId, 0) <= 0 AND r.Ean IS NULL AND d.Ordine_Web = 1) = 0, 'AGENTI_ORDINE_SITO_DB_DATI_OK', 'STOP: restano righe del buono da correggere') AS Esito;
SET @ks_s = NULL;
```

## 20261230_AGENTI_ORDINE_SITO_1A_rollback.sql

```sql
-- SITO-AGENTI-CALCOLO-1A (rollback): rimette l ordine del sito di prima. Solo se lo chiede Claude; va PRIMA del rollback dei compensi.
-- Per confermare togliere i due trattini alla riga seguente. Esito atteso: AGENTI_ORDINE_SITO_DB_ROLLBACK_OK.
-- SET @KeepStoreConfirmAgentiOrdineRollback = 1;
-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS DatabaseCollegato, CURRENT_USER() AS AccountCollegato, IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 'SI', 'NO') AS DatabaseOk, IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SI', 'NO') AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_r1 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('10e762c856723be5c7640a2f8ce073f70a3a28aca8cb0ba3f3d8e9d072c47531' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgente' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r2 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('bf81a391d30dc9a673a30b8db08b40b28b5b29bd3b4f2b233f7fe00b07939138' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProvvigioneAgenteLeggi' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r3 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('fa44b0e06c2f579cd36c6c8232e9939b9ea24324b810bf4a5147ffddb8023400' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('74328f1ae0a91ce7c4bdb74fdc6c6ab69783943076f83fef9ba11125a1a29388' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Moddocumentiagenti' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_r4 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('e8c56c2ef21d164ea21bf28d972f33e0278dad71f0fd8a1372f202e583b38e91' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('03f86ff6b81b98d03b0268ff6650c8237297c6943de3448eaeb69d8e42f7781e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
-- se la routine manca (blocco interrotto a meta) si ricrea con il modo e i caratteri che aveva
-- i totali li calcola Carrello_Totali, che deve essere quella della catena degli ordini
SET @ks_totok = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Totali' AND r.ROUTINE_TYPE = 'PROCEDURE' AND SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256) = CONVERT('18049b4716c3107b262fad99bd4974d55216068bf7d34eae6186a25ee3060c47' USING utf8mb4));
SET @ks_firma = (SELECT CONVERT(GROUP_CONCAT(PARAMETER_MODE, ' ', PARAMETER_NAME, ' ', DATA_TYPE ORDER BY ORDINAL_POSITION SEPARATOR ',') USING utf8mb4) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'Carrello_Documento' AND ROUTINE_TYPE = 'PROCEDURE');
SET @ks_firmaok = IF(@ks_firma = CONVERT('IN pLoginId int,IN pTipoDoc int,IN pTipoPagamento int,IN pVettore int,IN pUtentiInirizzoId int,IN pCostoAssicurazione double,IN pCostoSpedizione double,IN pArrotondamento double,IN pCostoPagamento double,IN pNoteSpedizione varchar,IN pUtenteAbilitatoRC int,IN pIvaVettore double,IN pStatiId int,IN pBuonoScontoDescrizione varchar,IN pBuonoScontoCodice varchar,IN pBuonoScontoTotale double,IN pBuonoScontoIdIVA int,IN pBuonoScontoValoreIva double,OUT DocumentoMemorizzato int' USING utf8mb4), 1, 0);
SET @ks_modo = COALESCE((SELECT CONVERT(r.SQL_MODE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'NO_AUTO_VALUE_ON_ZERO');
SET @ks_cs = COALESCE((SELECT CONVERT(r.CHARACTER_SET_CLIENT USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3');
SET @ks_co = COALESCE((SELECT CONVERT(r.COLLATION_CONNECTION USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE'), 'utf8mb3_general_ci');
SET @ks_sic = (SELECT CONVERT(r.SECURITY_TYPE USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_prop = (SELECT CONVERT(r.DEFINER USING utf8mb4) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SET @ks_propok = IF(@ks_prop = CONVERT(CURRENT_USER() USING utf8mb4), 1, 0);
SET @ks_ritorno = IF((@ks_r4 = 'ASSENTE' OR (@ks_r4 IN ('VECCHIA', 'NUOVA') AND @ks_firmaok = 1 AND @ks_sic = 'DEFINER' AND @ks_propok = 1)) AND @ks_modo NOT LIKE '%ANSI_QUOTES%', 1, 0);
SET @ks_pre = IF(@ks_ritorno = 1 AND @ks_r1 = 'NUOVA' AND @ks_totok = 1, 1, 0);
SELECT @ks_r1 AS ProvvigioneAgente, @ks_r4 AS Carrello_Documento, @ks_totok AS TotaliOk, @ks_firmaok AS FirmaOk, @ks_sic AS Sicurezza, @ks_propok AS ProprietarioOk, @ks_modo AS ModoSql, @ks_cs AS Caratteri;
-- MySQL non accetta DROP e CREATE di routine in PREPARE: se il controllo non passa la sessione resta in SOLA LETTURA e MySQL li rifiuta (errore 1792).
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_ritorno = 1 AND COALESCE(@KeepStoreConfirmAgentiOrdineRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_ritorno = 1 AND COALESCE(@KeepStoreConfirmAgentiOrdineRollback, 0) = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_O_PRECONDIZIONI_MANCANTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET @ks_cs_prima = @@session.character_set_client;
SET @ks_co_prima = @@session.collation_connection;
SET SESSION character_set_client = @ks_cs;
SET SESSION collation_connection = @ks_co;
-- la routine resta nel modo SQL e nei caratteri che ha gia su questo database
SET SESSION sql_mode = @ks_modo;

DROP PROCEDURE IF EXISTS `Carrello_Documento`;
DELIMITER $$
CREATE PROCEDURE `Carrello_Documento`(IN pLoginId INT(11),
IN pTipoDoc INT(11), IN pTipoPagamento INT(11), IN pVettore INT(11), IN pUtentiInirizzoId INT(11),
 IN pCostoAssicurazione DOUBLE(15,5), IN pCostoSpedizione DOUBLE(15,5), IN pArrotondamento DOUBLE(15,5),
 IN pCostoPagamento DOUBLE(15,5), IN pNoteSpedizione VARCHAR(255), IN pUtenteAbilitatoRC INT(1), IN pIvaVettore DOUBLE(15,5), IN pStatiId INT(11),
 IN pBuonoScontoDescrizione VARCHAR(255), IN pBuonoScontoCodice VARCHAR(20), IN pBuonoScontoTotale DOUBLE(15,5), IN pBuonoScontoIdIVA INT(11),
 IN pBuonoScontoValoreIva DOUBLE(15,5), OUT DocumentoMemorizzato INT(11))
BEGIN
	DECLARE finito INT DEFAULT 0;
	DECLARE ndoc INT(11) DEFAULT 0;
	DECLARE datadoc DATE;
	DECLARE IdUtente INT(11);
	DECLARE	Azienda INT(11);
	DECLARE pRagioneSociale VARCHAR(200);
	DECLARE pCognomeNome VARCHAR(150);
	DECLARE pPiva VARCHAR(20);
	DECLARE pCodiceFiscale VARCHAR(20);
	DECLARE pIndirizzo VARCHAR(200);
	DECLARE pCitta VARCHAR(150);
	DECLARE pCap VARCHAR(6);
	DECLARE pProvincia VARCHAR(20);
	DECLARE pTelefono VARCHAR(50);
	DECLARE pFax VARCHAR(50);
	DECLARE pRagioneSocialeA VARCHAR(200);
	DECLARE pNomeA VARCHAR(200);
	DECLARE pIndirizzoA VARCHAR(200);
	DECLARE pCittaA VARCHAR(150);
	DECLARE pCapA VARCHAR(6);
	DECLARE pZonaA VARCHAR(200);
	DECLARE pNoteA VARCHAR(200);
	DECLARE pTelefonoA VARCHAR(50);
	DECLARE pFaxA VARCHAR(50);
	DECLARE pProvinciaA VARCHAR(20);
	DECLARE sede1 VARCHAR(255);
	DECLARE sede2 VARCHAR(255);
	DECLARE pArticoliId INT(11);
	DECLARE pTCId INT(11);
	DECLARE pEan VARCHAR(50);
	DECLARE pCodice VARCHAR(50);
	DECLARE pDescrizione1 VARCHAR(255);
	DECLARE pDescrizione2 VARCHAR(255);
	DECLARE pProdottoGratis INT(1);
	DECLARE pPeso DOUBLE(15,3);
	DECLARE pUmId INT(11);
	DECLARE pQnt DECIMAL(15,8);
	DECLARE pInventoryQnt DECIMAL(15,8);
	DECLARE pnListino INT(11);
	DECLARE pPrezzo DOUBLE(15,3);
	DECLARE parIva DOUBLE(15,3);
	DECLARE parValoreIva DOUBLE(15,3);
	DECLARE pImporto DOUBLE(15,3);
	DECLARE pImportoIvato DOUBLE(15,3);
	DECLARE IdDocumento INT(11);
	DECLARE pFido DOUBLE(15,3) DEFAULT 0;
	DECLARE impegna INT(11) DEFAULT 0;
	DECLARE imponibile DOUBLE(15,3) DEFAULT 0;
	DECLARE totpeso DOUBLE(15,3) DEFAULT 0;
	DECLARE totsconto DOUBLE(15,3) DEFAULT 0;
	DECLARE totdoc DOUBLE(15,3) DEFAULT 0;
	DECLARE	totiva DOUBLE(15,3) DEFAULT 0;
	DECLARE impTot DECIMAL(15,2);
	DECLARE ivaTot DECIMAL(15,2);
	DECLARE docTot DECIMAL(15,2);
	DECLARE trovato BOOLEAN DEFAULT FALSE;
	DECLARE DocTrovato INT(11);
	DECLARE pAgente INT(11) DEFAULT 0;
	DECLARE pSubAgente INT(11) DEFAULT 0;
	DECLARE pProvv1 DOUBLE(15,3) DEFAULT 0;
	DECLARE pProvv2 DOUBLE(15,3) DEFAULT 0;
	DECLARE idRiga INT(11);
	DECLARE Conto INT(11);
	DECLARE pDescrizioneIvaRC VARCHAR(100);
	DECLARE pIdIvaRC INT(11) DEFAULT -1;
	DECLARE pValoreIvaRC DOUBLE(15,3) DEFAULT -1;
	DECLARE pidEsenzioneIva INT(11) DEFAULT -1;
	DECLARE pValoreEsenzioneIva DOUBLE(15,3) DEFAULT -1;
	DECLARE pDescrizioneEsenzioneIva VARCHAR(100);
	DECLARE causaletrasportoid INT(11) DEFAULT -1;
	DECLARE causaleportoid INT(11) DEFAULT -1;
	DECLARE causaleaspettoid INT(11) DEFAULT -1;

	DECLARE invFound INT DEFAULT 0;

	DECLARE dtInventory CURSOR FOR
	SELECT ArticoliId, TCId, SUM(CAST(Qnt AS DECIMAL(15,8)))
		FROM carrello
		WHERE LoginId=pLoginId
		GROUP BY ArticoliId, TCId
		ORDER BY ArticoliId, TCId;

	DECLARE dtRighe CURSOR FOR
	SELECT id
		FROM documentirighe
		WHERE DocumentiId=IdDocumento;

	DECLARE dtConto CURSOR FOR
	SELECT ContoSpedizione
		FROM pagamentitipo
		WHERE id=pTipoPagamento;

	DECLARE dtCarrello CURSOR FOR
	SELECT articoliid,TCId,ean,codice,descrizione1,descrizione2,peso,umid,qnt,nListino,prezzo,iva,Valoreiva,Importo,ImportoIvato,Prodotto_Gratis,DescrizioneIvaRC,IdIvaRC,ValoreIvaRC,idEsenzioneIva,ValoreEsenzioneIva,DescrizioneEsenzioneIva
		FROM vCarrello
		WHERE loginId=pLoginId;
	DECLARE CONTINUE HANDLER FOR SQLSTATE '02000' SET finito = 1;

	SET impegna=COALESCE((SELECT MAX(ImpegnaQnt) FROM tipodocumenti WHERE id=pTipoDoc AND Web=1),-1);
	IF impegna<>1 THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
	END IF;
	IF EXISTS (SELECT 1 FROM carrello WHERE LoginId=pLoginId AND (Qnt IS NULL OR Qnt<>ROUND(Qnt,5))) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
	END IF;
	IF EXISTS (SELECT 1 FROM carrello c WHERE c.LoginId=pLoginId
		AND NOT EXISTS (SELECT 1 FROM vCarrello v WHERE v.id=c.id AND v.LoginId=pLoginId)) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
	END IF;	SET finito=0;
	OPEN dtInventory;
	InventoryLoop: LOOP
		FETCH dtInventory INTO pArticoliId,pTCId,pInventoryQnt;
		IF finito=1 THEN LEAVE InventoryLoop; END IF;
		SET invFound=1;
		IF pArticoliId IS NULL OR pArticoliId<=0 OR pTCId IS NULL OR pInventoryQnt IS NULL OR pInventoryQnt<=0 THEN
			SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_INVALID';
		END IF;
		UPDATE articoli_giacenze
		SET Impegnata=COALESCE(Impegnata,0)+pInventoryQnt
		WHERE MagazziniId=1
		  AND ArticoliId=pArticoliId
		  AND TCId=pTCId
		  AND COALESCE(Giacenza,0)-COALESCE(Impegnata,0)>=pInventoryQnt;
		IF ROW_COUNT()<>1 THEN
			SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_UNAVAILABLE';
		END IF;
	END LOOP;
	CLOSE dtInventory;
	IF invFound=0 THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='ORDER_INVENTORY_EMPTY_CART';
	END IF;

	OPEN dtCarrello;
	FETCH dtCarrello INTO pArticoliId,pTCId,pEan,pCodice,pDescrizione1,pdescrizione2,pPeso,pUmId,pQnt,pnListino,pPrezzo,parIva,parValoreIva,pImporto,pImportoIvato,pProdottoGratis,pDescrizioneIvaRC,pIdIvaRC,pValoreIvaRC,pidEsenzioneIva,pValoreEsenzioneIva,pDescrizioneEsenzioneIva;

	OPEN dtConto;
	FETCH dtConto INTO Conto;

	SELECT MAX(ndocumento) AS nmax
		INTO ndoc
		FROM documenti WHERE YEAR(datadocumento)=YEAR(CURRENT_TIMESTAMP) AND tipodocumentiid=pTipoDoc;
		IF ndoc IS NULL THEN
			SET ndoc=1;
		ELSE
			SET ndoc=ndoc+1;
		END IF;
		SET datadoc=CURRENT_TIMESTAMP;


	SELECT UtentiId,AziendeId INTO IdUtente,Azienda FROM vlogin WHERE id=pLoginId LIMIT 1;

	SELECT AgenteId,Provvigione1,SubAgenteId,Provvigione2 INTO pAgente,pProvv1,pSubAgente,pProvv2 FROM utentiagenti WHERE UtentiId=idUtente;

	SELECT RagioneSociale,CognomeNome,piva,codicefiscale,indirizzo,citta,cap,provincia,telefono,IFNULL(fax,'')
		INTO pRagioneSociale,pCognomeNome,pPiva,pCodiceFiscale,pIndirizzo,pCitta,pCap,pProvincia,pTelefono,pFax
		FROM utenti
		WHERE id=idUtente;
		SET sede1=CONCAT(pIndirizzo,CHAR(13),CHAR(10),pCap," ", pCitta," ",  pProvincia,CHAR(13),CHAR(10),"Tel. ",pTelefono,CHAR(13),CHAR(10),"Fax. ",pFax);

	IF pUtentiInirizzoId<>0 THEN
		SELECT IFNULL(RagioneSocialeA,''), NomeA, IndirizzoA,CittaA,CapA,ProvinciaA,Zona,Note,telefonoA,IFNULL(faxA,'')
			INTO pRagioneSocialeA, pNomeA, pIndirizzoA,pCittaA,pCapA,pProvinciaA,pZonaA,pNoteA,pTelefonoA,pFaxA
			FROM utentiindirizzi WHERE id=pUtentiInirizzoId LIMIT 1;
		SET sede2=CONCAT(pRagioneSocialeA," ", pNomeA,CHAR(13),CHAR(10), pIndirizzoA,CHAR(13),CHAR(10),pCapA," ", pCittaA," ",  pProvinciaA,CHAR(13),CHAR(10),pZonaA,CHAR(13),CHAR(10),"Tel. ",pTelefonoA,CHAR(13),CHAR(10),"Fax. ",pFaxA,CHAR(13),CHAR(10),pNoteA);

	ELSE
		SELECT IFNULL(RagioneSocialeA,''), NomeA, IndirizzoA, CittaA, CapA, ProvinciaA,telefonoA,IFNULL(faxA,'')
			INTO pRagioneSocialeA,pNomeA, pIndirizzoA, pCittaA, pCapA, pProvinciaA,pTelefonoA,pFaxA
			FROM utentiindirizzi WHERE utenteid=idUtente AND predefinito=1 LIMIT 1;
		SET sede2=CONCAT(pRagioneSocialeA," ", pNomeA,CHAR(13),CHAR(10),pIndirizzoA,CHAR(13),CHAR(10),pCapA," ", pCittaA," ",  pProvinciaA,CHAR(13),CHAR(10),"Tel. ",pTelefonoA,CHAR(13),CHAR(10),"Fax. ",pFaxA);
	END IF;


	WHILE NOT trovato DO
		SELECT ndocumento INTO DocTrovato
		FROM documenti
		WHERE YEAR(datadocumento) = YEAR(CURRENT_TIMESTAMP)
			AND tipodocumentiid=pTipoDoc
			AND ndocumento=ndoc;
		IF DocTrovato=ndoc THEN
			SET ndoc=ndoc+1;
		ELSE
			SET trovato=TRUE;
		END IF;
	END WHILE;

	IF ISNULL(pCognomeNome) THEN
		SET pCognomeNome='';
	END IF;
INSERT INTO documenti SET
		TipoDocumentiId=pTipoDoc,
		AziendeId=Azienda,
		NDocumento=ndoc,
		DataDocumento=datadoc,
		UtentiId=idUtente,
		Utente=CONCAT(pRagioneSociale,' ',pCognomeNome),
		SedeLegale=sede1,
		DestinazioneMerci=sede2,
		Piva=pPiva,
		CodiceFiscale=pCodiceFiscale,
		ScontoExtra=0,
		Fido=pFido,
		PagamentiTipoId=pTipoPagamento,
		Listino=pnlistino,
		AgentiId=pAgente,
		Provvigione=pProvv1,
		SubAgentiId=pSubAgente,
		Provvigione2=pProvv2,
		StatiId=pStatiId,
		NoteEsterne=pNoteSpedizione,
		Arrotondamento=pArrotondamento,
		CodiceBuonoSconto=pBuonoScontoCodice,
		ValoreBuonoSconto=0,
		Ordine_Web=1,
		utentiIndirizziId=pUtentiInirizzoId;
		SELECT last_insert_id() INTO IdDocumento;
		SELECT NDocumento INTO ndoc FROM documenti WHERE id=IdDocumento;


	Ciclo: REPEAT
		INSERT INTO documentirighe SET
			DocumentiId=IdDocumento,
			ArticoliId=pArticoliId,
			TCId=pTCId,
			Ean=pEan,
			Codice=pCodice,
			Descrizione1=pDescrizione1,
			um=pUmId,
			peso=pPeso,
			prezzo=pPrezzo,
			Qnt=CAST(pQnt AS DECIMAL(15,5)),
			sc1=0,
			sc2=0,
			sc3=0,
			importo=pImporto,
			iva=IF((pUtenteAbilitatoRC=1) AND (pIdIvaRC>-1),pIdIvaRC,IF(pidEsenzioneIva>-1,pidEsenzioneIva,parIva)),
			omaggio=0,
			movimento=0,
			movimentato=0,
			SpGratis=pProdottoGratis,
			MagazziniID=1,
			QntEvadibile=CAST(pQnt AS DECIMAL(15,5)),
			QntEvasa=0,
			IdConto=Conto,
			tiporiga='A';
			SET imponibile=imponibile+pImporto;
                        IF NOT ISNULL(pPeso) THEN
				SET totpeso=totpeso+(pPeso*pQnt);
			END IF;
			SET totsconto=0;
			SET totiva=totiva+IF((pUtenteAbilitatoRC=1) AND (pIdIvaRC>-1),pImporto*pValoreIvaRC/100,IF(pidEsenzioneIva>-1,pImporto*pValoreEsenzioneIva/100,pImporto*parValoreIva/100));
		SET finito=0;
		FETCH dtCarrello INTO pArticoliId,pTCId,pEan,pCodice,pDescrizione1,pdescrizione2,pPeso,pUmId,pQnt,pnListino,pPrezzo,parIva,parValoreIva,pImporto,pImportoIvato,pProdottoGratis,pDescrizioneIvaRC,pIdIvaRC,pValoreIvaRC,pidEsenzioneIva,pValoreEsenzioneIva,pDescrizioneEsenzioneIva;
        UNTIL finito=1
	END REPEAT Ciclo;


	SET finito=0;
	OPEN dtRighe;
	FETCH dtRighe INTO idRiga;
	Ciclo_2:REPEAT
		INSERT INTO documentiagenti SET
			DocumentiId=IdDocumento,
			documentirigheId=idRiga,
			AgenteId=pAgente,
			Provvigione1=pProvv1,
			SubAgenteId=pSubAgente,
			Provvigione2=pProvv2;
	SET finito=0;
	FETCH dtRighe INTO idRiga;
	UNTIL finito=1
	END REPEAT Ciclo_2;

	SET totiva=totiva+(pCostoSpedizione*pIvaVettore/100)+(pCostoAssicurazione*pIvaVettore/100);
	SET totdoc=ROUND(imponibile,2)+ROUND(totiva,2);
	CALL Carrello_Totali(pLoginId,pCostoAssicurazione,pCostoSpedizione,pArrotondamento,pCostoPagamento,pUtenteAbilitatoRC,pIvaVettore,pBuonoScontoTotale,pBuonoScontoValoreIva,impTot,ivaTot,docTot);


	SELECT CausaliAspettoId,CausaliPortoId,CausaliTrasportoId INTO causaleaspettoid,causaleportoid,causaletrasportoid FROM tipodocumenti WHERE tipodocumenti.`id` = pTipoDoc;

	INSERT INTO documentipie SET
		DocumentiId=idDocumento,
		costoassicurazione=pCostoAssicurazione,
		costospedizione=pCostoSpedizione,
		costopagamento=pCostoPagamento,
		VettoriId=pVettore,
		Peso=totpeso,
		CausaliTrasportoId=causaletrasportoid,
		CausaliPortoId=causaleportoid,
		CausaliAspettoId=causaleaspettoid,
		TotImponibile=Imponibile+pCostoSpedizione,
		TotSconto=totsconto,
		TotIva=totiva,
		TotaleDocumento=docTot,
		TotMerce=impTot,
		TotServizi=0,
		ScontoMerce=0,
		ScontoServizi=0,
		NettoMerce=TotMerce-totsconto,
		NettoServizi=0;
	DELETE FROM documentiplus WHERE documentiid=idDocumento;

	INSERT INTO documentiplus SET
		DocumentiId=idDocumento,
		Assicurazione=0,
		CalcolaAssicurazione=IF(pCostoAssicurazione>0,1,0),
		Pagamento=0,
		Spedizione=0;

	DELETE FROM carrello WHERE loginid=pLoginId;
	SET DocumentoMemorizzato=ndoc;

	INSERT INTO controllaArrotondamento SET
		DocumentiId=idDocumento;

	IF (pBuonoScontoTotale<0) THEN
		INSERT INTO documentirighe SET
		DocumentiId=IdDocumento,
		Codice='BUONOSCONTO',
		prezzo=pBuonoScontoTotale,
		qnt=1,
		um=-1,
		idConto=442,
		iva=pBuonoScontoIdIVA,
		importo=prezzo,
		Descrizione1=pBuonoScontoDescrizione,
		tiporiga='D';


	END IF;
    END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION character_set_client = @ks_cs_prima;
SET SESSION collation_connection = @ks_co_prima;
SET @ks_r4 = (SELECT CASE WHEN COUNT(*) = 0 THEN 'ASSENTE' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('e8c56c2ef21d164ea21bf28d972f33e0278dad71f0fd8a1372f202e583b38e91' USING utf8mb4) THEN 'VECCHIA' WHEN MAX(SHA2(REGEXP_REPLACE(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '/[*][^*]*[*]/', ''), '[[:space:]]+', ''), 256)) = CONVERT('03f86ff6b81b98d03b0268ff6650c8237297c6943de3448eaeb69d8e42f7781e' USING utf8mb4) THEN 'NUOVA' ELSE 'ALTRA' END FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'Carrello_Documento' AND r.ROUTINE_TYPE = 'PROCEDURE');
SELECT IF(@ks_r4 = 'VECCHIA', 'AGENTI_ORDINE_SITO_DB_ROLLBACK_OK', 'STOP: routine non ripristinata') AS Esito;
SET @KeepStoreConfirmAgentiOrdineRollback = NULL;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_ritorno = NULL;
SET @ks_totok = NULL;
SET @ks_r1 = NULL;
SET @ks_r2 = NULL;
SET @ks_r3 = NULL;
SET @ks_r4 = NULL;
SET @ks_firma = NULL;
SET @ks_firmaok = NULL;
SET @ks_modo = NULL;
SET @ks_cs = NULL;
SET @ks_co = NULL;
SET @ks_sic = NULL;
SET @ks_prop = NULL;
SET @ks_propok = NULL;
SET @ks_sql_mode_prima = NULL;
SET @ks_cs_prima = NULL;
SET @ks_co_prima = NULL;
```
