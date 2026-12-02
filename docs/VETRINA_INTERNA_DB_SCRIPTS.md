# Script `VETRINA-INTERNA-KEY-1A`: chiave della vetrina interna per azienda

Task `VETRINA-INTERNA-TOTEM-1A` (decisione del PO del 02/12/2026). La vetrina per TV o totem (`vetrina_interna.aspx`, link creato dal gestionale in `frmBollini`) mostra senza chiave solo il **listino pubblico** dell'azienda del sito. Un altro listino si vede solo con la **chiave segreta dell'azienda** nel link (`?n=<listino>&k=<chiave>`). La chiave sta in una tabella nuova, `vetrina_interna_chiavi`, e non in `aziende`: il gestionale salva le aziende passando tutte le colonne per posizione (`frmAzienda` con `ModAziende`), quindi una colonna nuova romperebbe quel salvataggio.

**Chi e come.** Gli script li esegue il PO **solo su `taikun`**, collegato in SQLyog come **`ks_taikun`** (il titolo della finestra deve mostrare `ks_taikun@...`), mai come `ADMINROOT` (regola del 30/11/2026). Gli altri database li allinea Enzo con il suo programma: il programma crea la tabella; le righe con le chiavi le crea lo script `dati` (una chiave casuale per ogni azienda, diversa in ogni database). In SQLyog attivare «Halt Execution of Queries on Error»; dopo uno STOP chiudere la connessione prima di rilanciare.

**Ordine:** preflight (sola lettura) -> forward -> verify. Sui database allineati dal programma di Enzo: dati -> verify. Ritorno indietro: rollback (chiede una conferma). Finche la tabella non c'e, il sito mostra solo il listino pubblico: nessun errore.

**Segreto.** La chiave e un segreto: non va scritta in chat, e-mail, documenti o screenshot. Gli script non la mostrano mai. Il link con la chiave finisce comunque nei registri di IIS e nella cronologia del browser della TV: se si teme che sia uscita, si cambia con la rotazione (in fondo).

## 20261202_VETRINA_INTERNA_KEY_1A_preflight.sql

```sql
-- VETRINA-INTERNA-KEY-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Un solo testo per ogni database KeepStore: non nomina database, clienti, domini o account. Mostra chi esegue lo script: deve essere ks_taikun su taikun.
-- Esito atteso: VETRINA_INTERNA_KEY_PREFLIGHT_OK. Serve MySQL 8.0.19 o successivo; si ferma se il log binario e in formato STATEMENT (RANDOM_BYTES non sarebbe sicuro).

SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_aziende = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende' AND COLUMN_NAME = 'id' AND DATA_TYPE = 'int' AND COLUMN_KEY = 'PRI') = 1, 1, 0);
SELECT DATABASE() AS BaseDati, @@server_uuid AS ServerUuid, VERSION() AS Versione, CURRENT_USER() AS AccountCheEsegue,
       (SELECT COUNT(*) FROM aziende) AS Aziende,
       (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi') AS TabellaGiaPresente,
       @ks_ck_version AS VersioneOk, @ks_ck_binlog AS BinlogOk, @ks_ck_aziende AS TabellaAziendeOk,
       IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_aziende = 1, 'VETRINA_INTERNA_KEY_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
```

## 20261202_VETRINA_INTERNA_KEY_1A_forward.sql

```sql
-- VETRINA-INTERNA-KEY-1A (forward). Nessuna istruzione USE; un solo testo per ogni database; nessuna routine, nessun DEFINER.
-- Crea la tabella vetrina_interna_chiavi (se manca) e una chiave casuale (48 caratteri esadecimali) per ogni azienda che non l'ha. Ripetibile.
-- La tabella aziende NON cambia. Esito atteso: VETRINA_INTERNA_KEY_FORWARD_OK.

SET @ks_ver = SUBSTRING_INDEX(VERSION(), '-', 1);
SET @ks_ck_version = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(@ks_ver, '.', 1) AS UNSIGNED) * 10000 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(@ks_ver, '.', 2), '.', -1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(@ks_ver, '.', -1) AS UNSIGNED) >= 80019, 1, 0);
SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_aziende = IF((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'aziende' AND COLUMN_NAME = 'id' AND DATA_TYPE = 'int' AND COLUMN_KEY = 'PRI') = 1, 1, 0);
SET @ks_s = IF(@ks_ck_version = 1 AND @ks_ck_binlog = 1 AND @ks_ck_aziende = 1, 'SELECT ''VETRINA_INTERNA_KEY_FORWARD_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_VETRINA_INTERNA_KEY_PRECONDITION');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

-- STEP 1 tabella
CREATE TABLE IF NOT EXISTS vetrina_interna_chiavi (
  AziendeId int NOT NULL COMMENT 'Id_azienda',
  ChiaveAccesso char(48) CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT (HEX(RANDOM_BYTES(24))) COMMENT 'Chiave_link_vetrina_interna',
  DataCreazione timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Creazione_o_rotazione_chiave',
  PRIMARY KEY (AziendeId),
  UNIQUE KEY uq_vetrina_interna_chiavi_chiave (ChiaveAccesso),
  CONSTRAINT ck_vetrina_interna_chiavi_formato CHECK (REGEXP_LIKE(ChiaveAccesso, '^[0-9A-F]{48}$', 'c'))
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COMMENT = 'Chiavi_vetrina_interna_per_azienda';

-- STEP 2 una chiave per ogni azienda che non l'ha (esplicita: non conta sul valore predefinito)
INSERT INTO vetrina_interna_chiavi (AziendeId, ChiaveAccesso)
SELECT a.id, HEX(RANDOM_BYTES(24)) FROM aziende a LEFT JOIN vetrina_interna_chiavi k ON k.AziendeId = a.id WHERE k.AziendeId IS NULL;

-- STEP 3 controllo (le chiavi non si mostrano)
SELECT IF((SELECT COUNT(*) FROM aziende a LEFT JOIN vetrina_interna_chiavi k ON k.AziendeId = a.id WHERE k.AziendeId IS NULL) = 0, 'VETRINA_INTERNA_KEY_FORWARD_OK', 'STOP: aziende senza chiave') AS Esito,
       (SELECT COUNT(*) FROM vetrina_interna_chiavi) AS Chiavi;
```

## 20261202_VETRINA_INTERNA_KEY_1A_dati.sql

```sql
-- VETRINA-INTERNA-KEY-1A (dati). Per i database dove la tabella l'ha creata il programma di allineamento di Enzo: solo le chiavi mancanti.
-- Nessuna istruzione USE; un solo testo per ogni database. Si ferma se la tabella manca. Esito atteso: VETRINA_INTERNA_KEY_DATI_OK.

SET @ks_ck_binlog = IF(@@global.log_bin = 1 AND (@@global.binlog_format = 'STATEMENT' OR @@session.binlog_format = 'STATEMENT'), 0, 1);
SET @ks_ck_table = IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi') = 1, 1, 0);
SET @ks_s = IF(@ks_ck_binlog = 1 AND @ks_ck_table = 1, 'SELECT ''VETRINA_INTERNA_KEY_DATI_START'' AS Esito', 'SELECT * FROM information_schema.KEEPSTORE_STOP_VETRINA_INTERNA_KEY_TABLE_MISSING');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;

INSERT INTO vetrina_interna_chiavi (AziendeId, ChiaveAccesso)
SELECT a.id, HEX(RANDOM_BYTES(24)) FROM aziende a LEFT JOIN vetrina_interna_chiavi k ON k.AziendeId = a.id WHERE k.AziendeId IS NULL;

SELECT IF((SELECT COUNT(*) FROM aziende a LEFT JOIN vetrina_interna_chiavi k ON k.AziendeId = a.id WHERE k.AziendeId IS NULL) = 0, 'VETRINA_INTERNA_KEY_DATI_OK', 'STOP: aziende senza chiave') AS Esito,
       (SELECT COUNT(*) FROM vetrina_interna_chiavi) AS Chiavi;
```

## 20261202_VETRINA_INTERNA_KEY_1A_verify.sql

```sql
-- VETRINA-INTERNA-KEY-1A (verify, SOLA LETTURA). Le chiavi non si mostrano: solo conteggi. Esito atteso: VETRINA_INTERNA_KEY_VERIFY_OK.

SELECT (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi') AS Tabella_su_1,
       (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi' AND COLUMN_NAME = 'ChiaveAccesso' AND COLUMN_TYPE = 'char(48)' AND CHARACTER_SET_NAME = 'ascii' AND COLLATION_NAME = 'ascii_bin' AND IS_NULLABLE = 'NO') AS ColonnaChiave_su_1,
       (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi' AND INDEX_NAME = 'PRIMARY' AND COLUMN_NAME = 'AziendeId') AS ChiavePrimaria_su_1,
       (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi' AND INDEX_NAME = 'uq_vetrina_interna_chiavi_chiave' AND NON_UNIQUE = 0) AS Unica_su_1,
       (SELECT COUNT(*) FROM information_schema.CHECK_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'ck_vetrina_interna_chiavi_formato') AS Controllo_su_1;
SELECT IF((SELECT COUNT(*) FROM aziende a LEFT JOIN vetrina_interna_chiavi k ON k.AziendeId = a.id WHERE k.AziendeId IS NULL) = 0
          AND (SELECT COUNT(*) FROM vetrina_interna_chiavi WHERE NOT REGEXP_LIKE(ChiaveAccesso, '^[0-9A-F]{48}$', 'c')) = 0, 'VETRINA_INTERNA_KEY_VERIFY_OK', 'STOP: chiavi mancanti o non valide') AS Esito,
       (SELECT COUNT(*) FROM aziende) AS Aziende, (SELECT COUNT(*) FROM vetrina_interna_chiavi) AS Chiavi;
```

## 20261202_VETRINA_INTERNA_KEY_1A_rollback.sql

```sql
-- VETRINA-INTERNA-KEY-1A (rollback). Cancella la tabella e quindi le chiavi: i link con la chiave smettono di funzionare (resta il listino pubblico).
-- Conferma obbligatoria: eseguire prima, nella stessa sessione, SET @KeepStoreConfirmDropVetrinaKeys = 1; senza conferma lo script si ferma.

SET @ks_s = IF(COALESCE(@KeepStoreConfirmDropVetrinaKeys, 0) = 1, 'DROP TABLE IF EXISTS vetrina_interna_chiavi', 'SELECT * FROM information_schema.KEEPSTORE_STOP_VETRINA_INTERNA_KEY_NOT_CONFIRMED');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @KeepStoreConfirmDropVetrinaKeys = NULL;
SELECT IF((SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'vetrina_interna_chiavi') = 0, 'VETRINA_INTERNA_KEY_ROLLBACK_OK', 'STOP: tabella ancora presente') AS Esito;
```

## Rotazione della chiave di un'azienda

Se la chiave e uscita (link mandato a qualcuno, screenshot), si cambia: i link vecchi smettono di funzionare e il gestionale crea il link nuovo. Il numero dell'azienda va scritto nella prima riga (parametro dichiarato):

```sql
SET @ks_azienda = 1;  -- numero (id) dell'azienda in aziende
UPDATE vetrina_interna_chiavi SET ChiaveAccesso = HEX(RANDOM_BYTES(24)), DataCreazione = CURRENT_TIMESTAMP WHERE AziendeId = @ks_azienda;
SELECT ROW_COUNT() AS ChiaviCambiate_su_1;
```

## Guida per Enzo: link della maschera «Vetrina Interna» (`frmBollini`)

Oggi il link e `http://<URL2>/vetrina_interna.aspx?n=<listino>` (righe 35 e 47 di `frmBollini.vb`). Dopo questa modifica del sito:

1. Leggere la chiave dell'azienda corrente: `SELECT ChiaveAccesso FROM vetrina_interna_chiavi WHERE AziendeId = <AziendaId>` (una riga per azienda; se la tabella o la riga mancano, il link resta senza chiave e la vetrina mostra solo il listino pubblico).
2. Costruire il link in **https** e con la chiave, sempre: `https://<URL1>/vetrina_interna.aspx?n=<listino scelto>&k=<ChiaveAccesso>`. Con `http` la chiave viaggerebbe in chiaro; da fuori rete il sito porta comunque su `https://<URL1>`.
3. Non scrivere la chiave nei registri del gestionale ne nei messaggi; nella maschera e visibile nel link: chi vede lo schermo del gestionale vede la chiave.
4. Comportamento del sito: listino pubblico dell'azienda del sito = sempre visibile (la chiave non serve); un altro listino = visibile solo con la chiave giusta; altrimenti pagina vuota.
5. Gli altri database: il programma di allineamento crea la tabella; poi si esegue lo script `dati` qui sopra (una chiave casuale diversa per ogni database e azienda).
