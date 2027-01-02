# «Riapri» un lavoro di produzione: script del database (1A)

Un PC segnato «Finito» per sbaglio torna da finire senza rileggere i numeri di serie. Serve prima lo [script dei lavori di produzione](PRODUZIONE_LAVORI_DB_SCRIPTS.md), già eseguito su `taikun` il 27/12/2026 (riferito dal PO).

**Stato:** provato su un database privato e sul LAB il 01/01/2027 (43 controlli, LAB tornato identico). **Non eseguito** su `taikun`: entra nella lista finale del rilascio.

## 1. Che cosa cambia

| Oggetto | Che cosa fa |
|---|---|
| `produzione_righe.QntLiberata` | Colonna nuova in fondo. Nessun dato cambiato. |
| `ProduzioneLavoroPronto` | Stessi parametri e stessi movimenti di oggi. In più scrive quanta prenotazione ha tolto davvero e l'ora di «Finito». |
| `ProduzioneLavoroRiapri` | Nuova: rimette componenti, prodotto e prenotazioni com'erano prima di «Finito», in una sola transazione. |

## 2. Come si esegue

1. **Chiudere i gestionali su tutti i PC.**
2. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`** (il titolo della finestra mostra `ks_taikun@...`), mai `ADMINROOT`. Attivare «Halt on error».
3. Eseguire, uno alla volta e nell'ordine: **preflight** (sola lettura), **script**, **verify** (sola lettura). Ogni blocco finisce con `PRODUZIONE_RIAPRI_DB_..._OK`; con `STOP` o con un errore `KEEPSTORE_STOP_...` ci si ferma e si mandano a Claude le tabelle mostrate.
4. **Riaprire i gestionali.** Il tasto «Riapri» compare dopo la riapertura.
5. Il PO allinea gli altri database da `taikun` col programma di allineamento.

Si può eseguire prima o dopo il rilascio del programma: quello di oggi continua a funzionare, perché la routine che usa ha gli stessi parametri. Ogni blocco controlla da solo database e utente, ed è ripetibile.

**Dopo questo script non si rieseguono più i blocchi 1B dei lavori di produzione**: rimetterebbero `ProduzioneLavoroPronto` di prima. Se succede non si rovina niente: i lavori finiti da quel momento non si riaprono, e si rimedia rieseguendo questo script. Il verify 1B, dopo questo script, dice `STOP`: è previsto.

**Non c'è uno script di ritorno**: la colonna e la routine nuova non disturbano il programma di prima.

## 3. Campo nuovo (dichiarazione)

| Tabella | Campo | Tipo | NULL | Predefinito | Significato |
|---|---|---|---|---|---|
| `produzione_righe` | `QntLiberata` | `decimal(15,5)` | sì | `NULL` | Prenotazione tolta davvero da «Finito» per quel componente. `NULL` = lavoro non finito, o finito prima di questo script |

Nessuna colonna esistente può dirlo: «Finito» porta `QntImpegnata` a zero, e se la prenotazione in magazzino era già sbagliata ne toglie una parte soltanto.

## 4. Quando «Riapri» è vietato

| Codice (dopo `KEEPSTORE_PRODUZIONE_`) | Quando |
|---|---|
| `RIAPRI_VENDUTO` | Il numero di serie del prodotto è in un documento che muove il magazzino (vendita, D.D.T., reso) o in una vendita al banco. Annullando il documento si può di nuovo |
| `RIAPRI_ASSISTENZA` | Il numero è in una scheda di assistenza o in una garanzia non annullata |
| `RIAPRI_ALTRO_LAVORO` | Un suo numero è in un altro lavoro non annullato |
| `RIAPRI_COMPONENTE_USCITO` | Un componente, col suo numero, è uscito dopo «Finito» |
| `RIAPRI_USCITO_SENZA_NUMERO` | Dopo «Finito» è uscito un prodotto uguale senza numero: potrebbe essere questo |
| `RIAPRI_CONTATO` | Dopo «Finito» qualcuno ha corretto a mano la giacenza del prodotto o di un componente |
| `RIAPRI_NON_IN_MAGAZZINO` | La giacenza del prodotto non basta |
| `RIAPRI_IMPEGNI` | «Finito» aveva trovato prenotazioni già sbagliate: non si possono rimettere uguali |
| `RIAPRI_VECCHIA` | Lavoro finito prima di questo script, o col programma vecchio |
| `TAGLIE_E_COLORI_NON_GESTITI` | Articoli con taglie e colori |
| `NON_FINITO`, `GIA_ANNULLATA`, `LAVORO_CAMBIATO`, `INESISTENTE`, `OCCUPATA_RIPROVARE` | Come per le altre routine della produzione |

`ProduzioneLavoroRiapri(IN parId, IN parVersione, IN parUtente, OUT parRetVal)`: la versione letta dal programma impedisce di riaprire due volte, anche con due operatori insieme o dopo una caduta di rete.

## 5. Limiti noti

- Un prodotto venduto senza nessun documento non si può riconoscere.
- Una garanzia scritta senza articolo vale per qualunque prodotto con lo stesso numero: può vietare un caso lecito, mai permetterne uno sbagliato.

## 20270101_PRODUZIONE_RIAPRI_DB_1A_preflight.sql

```sql
-- GESTIONALE-PRODUZIONE-RIAPRI-1A (preflight, SOLA LETTURA). Nessuna istruzione USE: il database si sceglie nello strumento.
-- Esito atteso: DatabaseOk = 1, AccountOk = 1 e PRODUZIONE_RIAPRI_DB_PREFLIGHT_OK. Con STOP o con un errore KEEPSTORE_STOP: fermarsi e mandare a Claude le tabelle mostrate.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SELECT DATABASE() AS BaseDati, CURRENT_USER() AS AccountCheEsegue, @@server_uuid AS ServerUuid, VERSION() AS Versione,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY), 1, 0) AS DatabaseOk,
       IF(CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0) AS AccountOk;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'pArticoliId', 'Qnt', 'Annullata', 'Stato', 'Versione', 'Richiesta', 'DataPronto', 'UtentePronto', 'CostoUnitario', 'DataOperazione')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Qnt', 'QntImpegnata')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId', 'DataDocumento', 'StatiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'Seriali')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Segno')) OR (TABLE_NAME = 'venditabancor' AND COLUMN_NAME IN ('ArticoliId', 'Seriali')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Seriale1', 'Seriale2')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'Caricato', 'Scaricato', 'DataOperazione')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid'))));
SET @ks_gia = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('Giacenza', 'Impegnata') AND COLUMN_TYPE = 'double(15,5)');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_c = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata');
SET @ks_g = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_p0 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec');
SET @ks_p1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|89dfabc13488b022b7d0caa60c638726eedb05596a8b44c81173f966800b73fb');
SET @ks_r = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroRiapri|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|2243f487cc4063addeb8ce988293b50da0c9295fb256b0b1e15c5ad7385c3c10');
SET @ks_altre = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_TYPE = 'PROCEDURE' AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroAnnulla', 'ProduzioneAnnulla'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4 AND @ks_altre = 3 AND @ks_c = @ks_g AND @ks_p0 + @ks_p1 + IF((SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto') = 0 AND @ks_c = 1, 1, 0) = 1, 1, 0);
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4, 1, 0) AS TabelleOk, @ks_altre AS RoutineDiPartenza_su_3, @ks_p0 AS ProntoDi1B, @ks_p1 AS ProntoNuova, @ks_g AS ColonnaNuova, @ks_r1 AS RiapriNuova,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'PRODUZIONE_RIAPRI_DB_PREFLIGHT_OK', 'STOP: non procedere') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
```

## 20270101_PRODUZIONE_RIAPRI_DB_1A_script.sql

```sql
-- GESTIONALE-PRODUZIONE-RIAPRI-1A (script): una colonna in fondo a produzione_righe, ProduzioneLavoroPronto aggiornata, ProduzioneLavoroRiapri nuova.
-- Nessuna istruzione USE, nessun DEFINER, nessuna funzione, nessun trigger. Ripetibile. Nessun dato cambiato. Esito atteso: PRODUZIONE_RIAPRI_DB_SCRIPT_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- mette la sessione in SOLA LETTURA e poi si ferma: MySQL rifiuta DROP e CREATE (errore 1792), che non possono passare da PREPARE.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'pArticoliId', 'Qnt', 'Annullata', 'Stato', 'Versione', 'Richiesta', 'DataPronto', 'UtentePronto', 'CostoUnitario', 'DataOperazione')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Qnt', 'QntImpegnata')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId', 'DataDocumento', 'StatiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'Seriali')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Segno')) OR (TABLE_NAME = 'venditabancor' AND COLUMN_NAME IN ('ArticoliId', 'Seriali')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Seriale1', 'Seriale2')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'Caricato', 'Scaricato', 'DataOperazione')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid'))));
SET @ks_gia = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('Giacenza', 'Impegnata') AND COLUMN_TYPE = 'double(15,5)');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_c = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata');
SET @ks_g = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_p0 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec');
SET @ks_p1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|89dfabc13488b022b7d0caa60c638726eedb05596a8b44c81173f966800b73fb');
SET @ks_r = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroRiapri|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|2243f487cc4063addeb8ce988293b50da0c9295fb256b0b1e15c5ad7385c3c10');
SET @ks_altre = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_TYPE = 'PROCEDURE' AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroAnnulla', 'ProduzioneAnnulla'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4 AND @ks_altre = 3 AND @ks_c = @ks_g AND @ks_p0 + @ks_p1 + IF((SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto') = 0 AND @ks_c = 1, 1, 0) = 1, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION lock_wait_timeout = 10;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(@ks_c = 0, 'ALTER TABLE produzione_righe ADD COLUMN QntLiberata decimal(15,5) NULL DEFAULT NULL', 'SELECT ''produzione_righe.QntLiberata: gia presente'' AS Passo'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- senza la colonna le routine non si toccano
SET @ks_g = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata' AND COLUMN_TYPE = 'decimal(15,5)');
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@session.sql_mode;
SET SESSION sql_mode = 'NO_AUTO_VALUE_ON_ZERO';

DROP PROCEDURE IF EXISTS ProduzioneLavoroPronto;
DELIMITER $$
CREATE PROCEDURE ProduzioneLavoroPronto(IN parId int, IN parVersione int, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parProsegui tinyint, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vArticolo INT DEFAULT 0;
  DECLARE vC INT DEFAULT 0;
  DECLARE vId INT DEFAULT NULL;
  DECLARE vProdotto INT DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vAnnullata INT DEFAULT 0;
  DECLARE vStato INT DEFAULT 0;
  DECLARE vVersione INT DEFAULT 0;
  DECLARE vArt JSON DEFAULT NULL;
  DECLARE vMancano INT DEFAULT 0;
  DECLARE vCosto DECIMAL(15,5) DEFAULT 0;
  DECLARE vRighe CURSOR FOR SELECT j.a FROM JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ORDER BY j.a;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET vFine = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    IF vPreso = 1 THEN
      DO RELEASE_LOCK(vBlocco);
    END IF;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT MAX(p.pArticoliId), COALESCE(MAX(p.Qnt), 0), COALESCE(MAX(p.Annullata), 0), COALESCE(MAX(p.Stato), 2), COALESCE(MAX(p.Versione), 0)
    INTO vProdotto, vQnt, vAnnullata, vStato, vVersione FROM produzione p WHERE p.id = parId FOR UPDATE;
  IF vProdotto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
  END IF;
  IF vAnnullata <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
  END IF;
  IF vStato = 2 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_PRONTO';
  END IF;
  IF vVersione <> COALESCE(parVersione, -1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_LAVORO_CAMBIATO';
  END IF;
  SELECT JSON_ARRAYAGG(t.a) INTO vArt FROM (SELECT r.ArticoliId AS a FROM produzione_righe r WHERE r.ProduzioneId = parId UNION SELECT vProdotto) t;
  IF EXISTS (SELECT 1 FROM articoli_tagliecolori t JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = t.ArticoliId) OR EXISTS (SELECT 1 FROM articoli_giacenze g JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = g.ArticoliId WHERE g.TCid <> -1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_TAGLIE_E_COLORI_NON_GESTITI';
  END IF;
  SET vFine = 0;
  OPEN vRighe;
  leggi: LOOP
    FETCH vRighe INTO vArticolo;
    IF vFine = 1 THEN
      LEAVE leggi;
    END IF;
    SELECT COUNT(*) INTO vC FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = vArticolo AND g.TCid = -1 FOR UPDATE;
    IF vC = 0 THEN
      INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, TCid) VALUES (1, vArticolo, 0, -1);
    END IF;
  END LOOP;
  CLOSE vRighe;
  SELECT COUNT(*) INTO vMancano FROM vproduzione_lavori_righe l WHERE l.ProduzioneId = parId AND l.Manca > 0;
  IF vMancano > 0 AND COALESCE(parProsegui, 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_COMPONENTI_MANCANTI';
  END IF;
  SELECT CAST(LEAST(ROUND(COALESCE((SELECT SUM(l.QntUnitaria * l.CostoUnitario) FROM vproduzione_lavori_righe l WHERE l.ProduzioneId = parId), 0)
         + COALESCE((SELECT SUM(v.CostoRiga) FROM vdistintabaserighe v WHERE v.pArticoliId = vProdotto AND v.ArticoliId = 0), 0), 5), 9999999999.99999) AS DECIMAL(15,5)) INTO vCosto;
  UPDATE produzione_righe r JOIN articoli_giacenze g ON g.ArticoliId = r.ArticoliId AND g.MagazziniId = 1 AND g.TCid = -1
    LEFT JOIN (SELECT x.ArticoliId AS a, SUM(x.QntImpegnata) AS q FROM produzione_righe x WHERE x.ProduzioneId <> parId GROUP BY x.ArticoliId) t ON t.a = r.ArticoliId
     SET r.QntLiberata = CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - r.QntImpegnata, COALESCE(t.q, 0))
   WHERE r.ProduzioneId = parId;
  UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
     SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - r.Qnt AS DECIMAL(24,5)), g.Impegnata = CAST(GREATEST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) - r.QntImpegnata, COALESCE((SELECT SUM(x.QntImpegnata) FROM produzione_righe x WHERE x.ArticoliId = r.ArticoliId AND x.ProduzioneId <> r.ProduzioneId), 0)) AS DECIMAL(24,5))
   WHERE r.ProduzioneId = parId AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + vQnt AS DECIMAL(24,5)) WHERE g.ArticoliId = vProdotto AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE produzione_righe SET QntImpegnata = 0 WHERE ProduzioneId = parId;
  UPDATE produzione SET Stato = 2, DataPronto = CURDATE(), UtentePronto = parUtente, CostoUnitario = vCosto, DataOperazione = NOW(), Versione = Versione + 1 WHERE id = parId;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS ProduzioneLavoroRiapri;
DELIMITER $$
CREATE PROCEDURE ProduzioneLavoroRiapri(IN parId int, IN parVersione int, IN parUtente varchar(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  DECLARE vBlocco VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT LEFT(CONCAT('KeepStoreDistintaBase_', DATABASE()), 64);
  DECLARE vPreso INT DEFAULT 0;
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vFine INT DEFAULT 0;
  DECLARE vArticolo INT DEFAULT 0;
  DECLARE vC INT DEFAULT 0;
  DECLARE vId INT DEFAULT NULL;
  DECLARE vProdotto INT DEFAULT NULL;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vAnnullata INT DEFAULT 0;
  DECLARE vStato INT DEFAULT 0;
  DECLARE vVersione INT DEFAULT 0;
  DECLARE vArt JSON DEFAULT NULL;
  DECLARE vMancano INT DEFAULT 0;
  DECLARE vNuova INT DEFAULT 0;
  DECLARE vG DECIMAL(24,5) DEFAULT 0;
  DECLARE vGiacenza DECIMAL(24,5) DEFAULT 0;
  DECLARE vNumeri INT DEFAULT 0;
  DECLARE vLog JSON DEFAULT NULL;
  DECLARE vPronto DATE DEFAULT NULL;
  DECLARE vFinito DATETIME DEFAULT NULL;
  DECLARE vRighe CURSOR FOR SELECT j.a FROM JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ORDER BY j.a;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET vFine = 1;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    IF vPreso = 1 THEN
      DO RELEASE_LOCK(vBlocco);
    END IF;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  IF COALESCE(GET_LOCK(vBlocco, 10), 0) <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_OCCUPATA_RIPROVARE';
  END IF;
  SET vPreso = 1;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT MAX(p.pArticoliId), COALESCE(MAX(p.Qnt), 0), COALESCE(MAX(p.Annullata), 0), COALESCE(MAX(p.Stato), 2), COALESCE(MAX(p.Versione), 0), COUNT(p.Richiesta), MAX(p.DataPronto), MAX(p.DataOperazione)
    INTO vProdotto, vQnt, vAnnullata, vStato, vVersione, vNuova, vPronto, vFinito FROM produzione p WHERE p.id = parId FOR UPDATE;
  IF vProdotto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_INESISTENTE';
  END IF;
  IF vAnnullata <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_GIA_ANNULLATA';
  END IF;
  IF vStato <> 2 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_NON_FINITO';
  END IF;
  IF vNuova = 0 OR vVersione = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_VECCHIA';
  END IF;
  IF vVersione <> COALESCE(parVersione, -1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_LAVORO_CAMBIATO';
  END IF;
  IF vPronto IS NULL OR vFinito IS NULL OR NOT EXISTS (SELECT 1 FROM produzione_righe r WHERE r.ProduzioneId = parId) OR EXISTS (SELECT 1 FROM produzione_righe r WHERE r.ProduzioneId = parId AND r.QntLiberata IS NULL) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_VECCHIA';
  END IF;
  IF EXISTS (SELECT 1 FROM produzione_righe r WHERE r.ProduzioneId = parId AND r.QntLiberata <> r.Qnt) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_IMPEGNI';
  END IF;
  SELECT JSON_ARRAYAGG(t.a) INTO vArt FROM (SELECT r.ArticoliId AS a FROM produzione_righe r WHERE r.ProduzioneId = parId UNION SELECT vProdotto) t;
  IF EXISTS (SELECT 1 FROM articoli_tagliecolori t JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = t.ArticoliId) OR EXISTS (SELECT 1 FROM articoli_giacenze g JOIN JSON_TABLE(vArt, '$[*]' COLUMNS (a INT PATH '$')) j ON j.a = g.ArticoliId WHERE g.TCid <> -1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_TAGLIE_E_COLORI_NON_GESTITI';
  END IF;
  SET vFine = 0;
  OPEN vRighe;
  leggi: LOOP
    FETCH vRighe INTO vArticolo;
    IF vFine = 1 THEN
      LEAVE leggi;
    END IF;
    SELECT COUNT(*), COALESCE(MAX(CAST(g.Giacenza AS DECIMAL(24,5))), 0) INTO vC, vG FROM articoli_giacenze g WHERE g.MagazziniId = 1 AND g.ArticoliId = vArticolo AND g.TCid = -1 FOR UPDATE;
    IF vC = 0 THEN
      SET vMancano = 1;
    END IF;
    IF vArticolo = vProdotto THEN
      SET vGiacenza = vG;
    END IF;
  END LOOP;
  CLOSE vRighe;
  SELECT COALESCE(JSON_ARRAYAGG(JSON_OBJECT('d', x.d, 'a', x.a, 'u', x.u)), JSON_ARRAY()) INTO vLog
    FROM (SELECT COALESCE(l.DocumentiId, 0) AS d, l.ArticoliId AS a, MAX(l.DataOperazione >= vFinito) AS u FROM logmovimentiarticoli l
           WHERE l.DataOperazione >= vPronto AND (l.Caricato <> 0 OR l.Scaricato <> 0) AND l.ArticoliId IN (SELECT r.ArticoliId FROM produzione_righe r WHERE r.ProduzioneId = parId UNION SELECT vProdotto) GROUP BY 1, 2) x;
  SELECT COUNT(*) INTO vNumeri FROM produzione_seriali s WHERE s.ProduzioneId = parId AND s.ArticoliId = vProdotto;
  IF EXISTS (SELECT 1 FROM produzione_seriali s JOIN documentirighe r ON r.ArticoliId = vProdotto AND LOCATE(CONCAT('|', UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci, '|'), CONCAT('|', UPPER(REPLACE(REPLACE(CONVERT(r.Seriali USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci, '|')) > 0 JOIN documenti d ON d.id = r.DocumentiId JOIN tipodocumenti t ON t.id = d.TipoDocumentiId
              WHERE s.ProduzioneId = parId AND s.ArticoliId = vProdotto AND t.Segno <> 0 AND COALESCE(d.StatiId, 0) <> 3)
     OR EXISTS (SELECT 1 FROM produzione_seriali s JOIN venditabancor r ON r.ArticoliId = vProdotto AND LOCATE(CONCAT('|', UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci, '|'), CONCAT('|', UPPER(REPLACE(REPLACE(CONVERT(r.Seriali USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci, '|')) > 0 WHERE s.ProduzioneId = parId AND s.ArticoliId = vProdotto) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_VENDUTO';
  END IF;
  IF EXISTS (SELECT 1 FROM produzione_seriali s JOIN schedeinterventoin i ON UPPER(REPLACE(REPLACE(CONVERT(i.Seriale1 USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci = UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci OR UPPER(REPLACE(REPLACE(CONVERT(i.Seriale2 USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci = UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci WHERE s.ProduzioneId = parId AND s.ArticoliId = vProdotto) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_ASSISTENZA';
  END IF;
  IF EXISTS (SELECT 1 FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'recessi_garanzie') THEN
    IF EXISTS (SELECT 1 FROM produzione_seriali s JOIN recessi_garanzie z ON UPPER(REPLACE(REPLACE(CONVERT(z.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci = UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci OR UPPER(REPLACE(REPLACE(CONVERT(z.SerialeNuovo USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci = UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci
                WHERE s.ProduzioneId = parId AND s.ArticoliId = vProdotto AND z.Annullata IS NULL AND COALESCE(z.ArticoliId, vProdotto) = vProdotto) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_ASSISTENZA';
    END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM produzione_seriali s JOIN produzione_seriali o ON o.ArticoliId = s.ArticoliId AND o.ProduzioneId <> parId AND UPPER(REPLACE(REPLACE(CONVERT(o.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci = UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci JOIN produzione p ON p.id = o.ProduzioneId AND p.Annullata = 0 WHERE s.ProduzioneId = parId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_ALTRO_LAVORO';
  END IF;
  IF EXISTS (SELECT 1 FROM produzione_seriali s JOIN documentirighe r ON r.ArticoliId = s.ArticoliId AND LOCATE(CONCAT('|', UPPER(REPLACE(REPLACE(CONVERT(s.Seriale USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci, '|'), CONCAT('|', UPPER(REPLACE(REPLACE(CONVERT(r.Seriali USING utf8mb4), ' ', ''), '''', '-')) COLLATE utf8mb4_0900_ai_ci, '|')) > 0 JOIN documenti d ON d.id = r.DocumentiId JOIN tipodocumenti t ON t.id = d.TipoDocumentiId
              WHERE s.ProduzioneId = parId AND s.ArticoliId <> vProdotto AND t.Segno < 0 AND COALESCE(d.StatiId, 0) <> 3 AND (d.DataDocumento > vPronto OR EXISTS (SELECT 1 FROM JSON_TABLE(vLog, '$[*]' COLUMNS (d INT PATH '$.d', a INT PATH '$.a', u INT PATH '$.u')) l WHERE l.d = d.id AND l.a = r.ArticoliId AND l.u = 1) OR (d.DataDocumento = vPronto AND NOT EXISTS (SELECT 1 FROM JSON_TABLE(vLog, '$[*]' COLUMNS (d INT PATH '$.d', a INT PATH '$.a', u INT PATH '$.u')) l WHERE l.d = d.id AND l.a = r.ArticoliId)))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_COMPONENTE_USCITO';
  END IF;
  IF EXISTS (SELECT 1 FROM documentirighe r JOIN documenti d ON d.id = r.DocumentiId JOIN tipodocumenti t ON t.id = d.TipoDocumentiId
              WHERE r.ArticoliId = vProdotto AND t.Segno < 0 AND COALESCE(d.StatiId, 0) <> 3 AND r.Qnt > 0 AND (d.DataDocumento > vPronto OR EXISTS (SELECT 1 FROM JSON_TABLE(vLog, '$[*]' COLUMNS (d INT PATH '$.d', a INT PATH '$.a', u INT PATH '$.u')) l WHERE l.d = d.id AND l.a = r.ArticoliId AND l.u = 1) OR (d.DataDocumento = vPronto AND NOT EXISTS (SELECT 1 FROM JSON_TABLE(vLog, '$[*]' COLUMNS (d INT PATH '$.d', a INT PATH '$.a', u INT PATH '$.u')) l WHERE l.d = d.id AND l.a = r.ArticoliId)))
                AND (vNumeri < vQnt OR IF(TRIM(BOTH '|' FROM COALESCE(r.Seriali, '')) = '', 0, 1 + CHAR_LENGTH(TRIM(BOTH '|' FROM r.Seriali)) - CHAR_LENGTH(REPLACE(TRIM(BOTH '|' FROM r.Seriali), '|', ''))) < r.Qnt))
     OR EXISTS (SELECT 1 FROM produzione_righe r JOIN produzione p ON p.id = r.ProduzioneId WHERE r.ArticoliId = vProdotto AND p.id <> parId AND p.Annullata = 0 AND p.Stato = 2 AND COALESCE(p.DataOperazione, NOW()) >= vFinito
                AND (vNumeri < vQnt OR (SELECT COUNT(*) FROM produzione_seriali o WHERE o.ProduzioneId = p.id AND o.ArticoliId = vProdotto) < r.Qnt)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_USCITO_SENZA_NUMERO';
  END IF;
  IF EXISTS (SELECT 1 FROM JSON_TABLE(vLog, '$[*]' COLUMNS (d INT PATH '$.d', a INT PATH '$.a', u INT PATH '$.u')) l WHERE l.d = 0 AND l.u = 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_CONTATO';
  END IF;
  IF vMancano = 1 OR vGiacenza < vQnt THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_PRODUZIONE_RIAPRI_NON_IN_MAGAZZINO';
  END IF;
  UPDATE articoli_giacenze g JOIN produzione_righe r ON r.ArticoliId = g.ArticoliId
     SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) + r.Qnt AS DECIMAL(24,5)), g.Impegnata = CAST(CAST(COALESCE(g.Impegnata, 0) AS DECIMAL(24,5)) + r.QntLiberata AS DECIMAL(24,5))
   WHERE r.ProduzioneId = parId AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE articoli_giacenze g SET g.Giacenza = CAST(CAST(g.Giacenza AS DECIMAL(24,5)) - vQnt AS DECIMAL(24,5)) WHERE g.ArticoliId = vProdotto AND g.MagazziniId = 1 AND g.TCid = -1;
  UPDATE produzione_righe SET QntImpegnata = QntLiberata, QntLiberata = NULL WHERE ProduzioneId = parId;
  UPDATE produzione SET Stato = 1, DataPronto = NULL, UtentePronto = NULL, CostoUnitario = 0, DataOperazione = NOW(), Versione = Versione + 1 WHERE id = parId;
  COMMIT;
  SET vTrn = 0;
  DO RELEASE_LOCK(vBlocco);
  SET vPreso = 0;
  SET parRetVal = parId;
END$$
DELIMITER ;

SET SESSION sql_mode = @ks_sql_mode_prima;
-- controllo finale
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'pArticoliId', 'Qnt', 'Annullata', 'Stato', 'Versione', 'Richiesta', 'DataPronto', 'UtentePronto', 'CostoUnitario', 'DataOperazione')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Qnt', 'QntImpegnata')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId', 'DataDocumento', 'StatiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'Seriali')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Segno')) OR (TABLE_NAME = 'venditabancor' AND COLUMN_NAME IN ('ArticoliId', 'Seriali')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Seriale1', 'Seriale2')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'Caricato', 'Scaricato', 'DataOperazione')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid'))));
SET @ks_gia = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('Giacenza', 'Impegnata') AND COLUMN_TYPE = 'double(15,5)');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_c = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata');
SET @ks_g = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_p0 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec');
SET @ks_p1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|89dfabc13488b022b7d0caa60c638726eedb05596a8b44c81173f966800b73fb');
SET @ks_r = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroRiapri|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|2243f487cc4063addeb8ce988293b50da0c9295fb256b0b1e15c5ad7385c3c10');
SET @ks_altre = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_TYPE = 'PROCEDURE' AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroAnnulla', 'ProduzioneAnnulla'));
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4 AND @ks_altre = 3 AND @ks_c = @ks_g AND @ks_g = 1 AND @ks_p1 = 1 AND @ks_r1 = 1, 'PRODUZIONE_RIAPRI_DB_SCRIPT_OK', 'STOP: script non completo, rieseguire questo blocco') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4, 1, 0) AS TabelleOk, @ks_altre AS RoutineDiPartenza_su_3, @ks_p0 AS ProntoDi1B, @ks_p1 AS ProntoNuova, @ks_g AS ColonnaNuova, @ks_r1 AS RiapriNuova;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
SET @ks_sql_mode_prima = NULL;
```

## 20270101_PRODUZIONE_RIAPRI_DB_1A_verify.sql

```sql
-- GESTIONALE-PRODUZIONE-RIAPRI-1A (verify, SOLA LETTURA). Esito atteso: PRODUZIONE_RIAPRI_DB_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (regola del 30/11/2026: solo taikun, solo ks_taikun, mai ADMINROOT).
-- Collegati in SQLyog con l'utente ks_taikun: lo script NON puo cambiare utente. Se utente o database sono diversi (confronto esatto)
-- si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) * 100 + CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(VERSION(), '.', 2), '.', -1) AS UNSIGNED) >= 804, 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'produzione' AND COLUMN_NAME IN ('id', 'pArticoliId', 'Qnt', 'Annullata', 'Stato', 'Versione', 'Richiesta', 'DataPronto', 'UtentePronto', 'CostoUnitario', 'DataOperazione')) OR (TABLE_NAME = 'produzione_righe' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Qnt', 'QntImpegnata')) OR (TABLE_NAME = 'produzione_seriali' AND COLUMN_NAME IN ('id', 'ProduzioneId', 'ArticoliId', 'Seriale')) OR (TABLE_NAME = 'documenti' AND COLUMN_NAME IN ('id', 'TipoDocumentiId', 'DataDocumento', 'StatiId')) OR (TABLE_NAME = 'documentirighe' AND COLUMN_NAME IN ('id', 'DocumentiId', 'ArticoliId', 'Qnt', 'Seriali')) OR (TABLE_NAME = 'tipodocumenti' AND COLUMN_NAME IN ('id', 'Segno')) OR (TABLE_NAME = 'venditabancor' AND COLUMN_NAME IN ('ArticoliId', 'Seriali')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Seriale1', 'Seriale2')) OR (TABLE_NAME = 'logmovimentiarticoli' AND COLUMN_NAME IN ('DocumentiId', 'ArticoliId', 'Caricato', 'Scaricato', 'DataOperazione')) OR (TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('MagazziniId', 'ArticoliId', 'TCid'))));
SET @ks_gia = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'articoli_giacenze' AND COLUMN_NAME IN ('Giacenza', 'Impegnata') AND COLUMN_TYPE = 'double(15,5)');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('produzione', 'produzione_righe', 'produzione_seriali', 'articoli_giacenze') AND ENGINE = 'InnoDB');
SET @ks_c = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata');
SET @ks_g = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'produzione_righe' AND COLUMN_NAME = 'QntLiberata' AND COLUMN_TYPE = 'decimal(15,5)' AND IS_NULLABLE = 'YES' AND COLUMN_DEFAULT IS NULL AND EXTRA = '' AND COLUMN_COMMENT = '');
SET @ks_p0 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|3592d21c686e6149ccbf9b2bd24510f3c937780073f0eded1478a3410440ecec');
SET @ks_p1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroPronto' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroPronto|252d1cfd8aa93f8bb96cc145f54d9ce020875b0a2f5ce1c57ee1cfabd7515dad|89dfabc13488b022b7d0caa60c638726eedb05596a8b44c81173f966800b73fb');
SET @ks_r = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri');
SET @ks_r1 = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_NAME = 'ProduzioneLavoroRiapri' AND r.ROUTINE_TYPE = 'PROCEDURE' AND CONVERT(CONCAT_WS('|', r.ROUTINE_NAME, SHA2(CONCAT_WS('|', r.SQL_MODE, (SELECT GROUP_CONCAT(CONCAT_WS(' ', p.PARAMETER_MODE, p.PARAMETER_NAME, p.DTD_IDENTIFIER, COALESCE(p.COLLATION_NAME, '-')) ORDER BY p.ORDINAL_POSITION SEPARATOR ',') FROM information_schema.PARAMETERS p WHERE p.SPECIFIC_SCHEMA = r.ROUTINE_SCHEMA AND p.SPECIFIC_NAME = r.ROUTINE_NAME AND p.ORDINAL_POSITION > 0)), 256), IF(COALESCE(r.ROUTINE_DEFINITION, '') = '', 'nascosto', SHA2(REGEXP_REPLACE(CONVERT(r.ROUTINE_DEFINITION USING utf8mb4), '[[:space:]]+', ''), 256))) USING utf8mb4) = 'ProduzioneLavoroRiapri|9004da670c2dfdfdc8e67fc99a920642a21a0582fc81e4b102e60ad27c7b6052|2243f487cc4063addeb8ce988293b50da0c9295fb256b0b1e15c5ad7385c3c10');
SET @ks_altre = (SELECT COUNT(*) FROM information_schema.ROUTINES r WHERE r.ROUTINE_SCHEMA = DATABASE() AND r.ROUTINE_TYPE = 'PROCEDURE' AND r.ROUTINE_NAME IN ('ProduzioneLavoroSalva', 'ProduzioneLavoroAnnulla', 'ProduzioneAnnulla'));
SELECT @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4, 1, 0) AS TabelleOk, @ks_altre AS RoutineDiPartenza_su_3, @ks_p0 AS ProntoDi1B, @ks_p1 AS ProntoNuova, @ks_g AS ColonnaNuova, @ks_r1 AS RiapriNuova,
       IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 43 AND @ks_gia = 2 AND @ks_eng = 4 AND @ks_altre = 3 AND @ks_c = @ks_g AND @ks_g = 1 AND @ks_p1 = 1 AND @ks_r1 = 1, 'PRODUZIONE_RIAPRI_DB_VERIFY_OK', 'STOP: script non completo') AS Esito;
SET @ks_s = NULL;
SET @ks_pre = NULL;
SET @ks_priv = NULL;
SET @ks_grantee = NULL;
```
