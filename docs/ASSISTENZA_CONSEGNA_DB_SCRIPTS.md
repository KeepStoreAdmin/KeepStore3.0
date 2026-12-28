# Assistenza tecnica: script della consegna firmata, del gettone e della pagina web (GESTIONALE-ASSISTENZA-4)

La consegna in una schermata sola, con la firma di chi ritira, il gettone del tecnico e la pagina web dove il cliente segue la riparazione. Un solo script per tutti e tre. Si esegue **dopo** gli [script dell'accettazione e della lavorazione](ASSISTENZA_LAVORAZIONE_DB_SCRIPTS.md), prima del rilascio del gestionale con la schermata nuova.

**Stato:** pronto, provato sul LAB il 28/12/2026. NON ESEGUIRE ancora: il PO esegue tutti gli script insieme alla fine, dopo permessi, interventi esterni e ricambi (28/12/2026). Poi, su `taikun`, subito dopo quello dell'accettazione e della lavorazione e prima dell'allineamento. Mai il rollback, salvo indicazione di Claude.

## 1. Come si esegue

1. Chiudere i gestionali su tutti i PC.
2. In SQLyog collegarsi a `taikun` **con l'utente `ks_taikun`**, mai `ADMINROOT`. Attivare «Halt on error».
3. Eseguire, uno alla volta e nell'ordine: **preflight** (sola lettura), **forward**, **routine**, **verify** (sola lettura). Ognuno finisce con `ASSISTENZA_CONSEGNA_..._OK`; con `STOP` o un errore `KEEPSTORE_STOP...` fermarsi e mandare a Claude quello che si vede.
4. Gli altri database si allineano da `taikun` col programma di allineamento. **Poi, in ognuno di quelli e prima della prima riparazione nuova, eseguire il blocco `dati`**, cambiando solo le due righe in alto (nome del database e del suo utente): deve uscire `ASSISTENZA_DATI_OK`. L'allineamento copia le colonne ma non le riempie: senza questo passo la numerazione dell'anno ripartirebbe da 1 e i clienti già venuti non si ritroverebbero dal telefono. Su `taikun` non serve. Si può ripetere; con numeri doppi nello stesso anno dice STOP e non scrive l'anno (i telefoni sì).

## 2. Campi nuovi (dichiarazione)

| Tabella | Campo | Tipo | Predefinito | NULL | Significato |
|---|---|---|---|---|---|
| `schedeinterventoout` | `Richiesta` | `char(36)` | `NULL` | si | Codice del salvataggio: ripeterlo non raddoppia la consegna. Vuoto nelle consegne del programma di prima. |
| `schedeinterventoout` | `OperatoriId` | `int` | `0` | no | Chi ha consegnato. |
| `schedeinterventoout` | `Esito` | `tinyint` | `NULL` | si | 1 riparata, 2 non riparata. |
| `schedeinterventoout` | `GiorniGaranzia` | `int` | `NULL` | si | Giorni di garanzia dalla consegna, fissati quel giorno. |
| `schedeinterventoout` | `Persona` | `varchar(150)` | `NULL` | si | Chi ha ritirato, se non e il cliente. |
| `schedeinterventoout` | `TestoFirmato` | `text` | `NULL` | si | Quello che chi ritira ha letto e firmato. |
| `schedeinterventoout` | `ModoFirma` | `tinyint` | `NULL` | si | 1 sullo schermo, 2 sul foglio stampato, 3 nessuna firma: chiusa dai resi. |
| `schedeinterventoout` | `FirmaRitiro` | `mediumblob` | `NULL` | si | Il disegno della firma sullo schermo. |
| `schedeinterventoout` | `Saldata` | `datetime` | `NULL` | si | Quando e stata pagata tutta; vuoto = da incassare. |
| `tokencollaboratori` | `Modo` | `tinyint` | `0` | no | 0 programma di prima, 1 scritto dall amministratore, 2 messo da solo alla consegna. |
| `tokencollaboratori` | `Data` | `datetime` | `NULL` | si | Quando e stato scritto. |
| `tokencollaboratori` | `OperatoriId` | `int` | `0` | no | L amministratore che l ha scritto. |
| `schedeinterventoin` | `CodiceWeb` | `char(10)` | `NULL` | si | Codice casuale del link e del QR per la pagina web del cliente. Vuoto finche non serve. |
| `schedelavorazione` | `PerWeb` | `tinyint` | `0` | no | 1 = la nota in Motivazione si puo mostrare sul web. Zero nei passi del programma di prima. |
| `schedeinterventoin` | `DocumentoRicambiId` | `int` | `0` | no | Il documento di magazzino coi ricambi di questa riparazione; 0 = nessuno. |
| `schedadocumenti` | `Movimentata` | `tinyint` | `0` | no | 1 = questo ricambio e uscito dal magazzino: se si toglie la riga, torna. |
| `schedeinterventoout` | `Impronta` | `char(64)` | `NULL` | si | Impronta di tutti i dati della consegna: una ripetizione vale solo se sono identici. |

Indice nuovo: `uq_Richiesta` (unico) su `schedeinterventoout`. Lo sconto in euro va in `Arrotonda`; `Sconto` era una percentuale nel programma di prima e resta 0.

## 3. Le routine

`AssistenzaConti` dice quanto fa la riparazione: righe della lavorazione piu costi dei passi di prima; se non c'e nessuna riga vale il prezzo concordato. `AssistenzaConsegna` la richiama, controlla che il totale firmato sia ancora quello e scrive tutto insieme: consegna, stato, pezzi resi, firma. Se la riparazione e riuscita e ha un tecnico scrive anche il suo gettone: il compenso del listino o, se manca, l importo della voce `GettoneTecnico` di `schedaimpostazioni`; senza nessuno dei due non scrive niente. `AssistenzaGettone` lo cambia, lo toglie (importo zero) o segna pagato il gettone, solo per chi ha il permesso «cambia impostazioni e gettoni» nei permessi degli operatori del gestionale (`profilioperatore`).

`AssistenzaEsterno` serve agli interventi dal cliente: calcola tempo e chilometri con la tariffa copiata sulla scheda (sola lettura), li scrive come righe della lavorazione, o segna che l'oggetto e stato portato in laboratorio.

`AssistenzaRicambio` scarica dal magazzino 1 il ricambio usato e lo scrive, a prezzo zero, sul documento della riparazione (uno solo, creato al primo ricambio); se il ricambio si toglie, torna in magazzino. Lavora solo dentro `AssistenzaLavora` e solo se nelle impostazioni ci sono il tipo di documento e il cliente generico. Gli articoli con taglie e colori restano solo sulla scheda. `AssistenzaRicambiTipo` trova o crea il tipo di documento adatto: movimento Interno, scarico, senza contabilita, mai sul web.

Le riparazioni nate da una garanzia dei resi hanno la chiave `Richiesta` che comincia con `RESO-GARANZIA-`. Solo per loro `AssistenzaLavora` accetta lo stato -3 (tornata ai resi, si riprende con lo stato 1) e `AssistenzaConsegna` la chiusura senza firma (`ModoFirma` 3, esito non riparata). Il cliente sulla pagina vede -3 come in lavorazione, e dopo la chiusura senza firma la pagina non risponde piu.

`AssistenzaCodiceWeb` crea il codice del link (10 fra cifre e lettere, senza I, L, O e U che si confondono) se manca, o lo cambia se richiesto. `AssistenzaStatoWeb` e la sola lettura che fa il sito: numero, oggetto, date, stato, passi e garanzia, piu il WhatsApp e l e-mail del negozio scritti nelle impostazioni dell assistenza; mai importi, nomi, telefoni, seriali, operatori o note interne. Dopo la prima consegna risponde per i giorni della voce `GiorniPaginaWeb` di `schedaimpostazioni` (90 se manca). `AssistenzaLavora` cambia solo perche segna quali note si possono mostrare. L utente del sito deve poter eseguire (`EXECUTE`) `AssistenzaStatoWeb`.

## 20261228_ASSISTENZA_DB_4_preflight.sql

```sql
-- GESTIONALE-ASSISTENZA-4 (preflight, SOLA LETTURA). Esito atteso: ASSISTENZA_CONSEGNA_PREFLIGHT_OK. Con STOP fermarsi e mandare a Claude quello che si vede.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) si ferma.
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
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'ASSISTENZA_CONSEGNA_PREFLIGHT_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2, 1, 0) AS ScriptPrecedenteOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_ix AS IndiceRichiesta, @ks_r AS Routine;
```

## 20261228_ASSISTENZA_DB_4_forward.sql

```sql
-- GESTIONALE-ASSISTENZA-4 (forward): campi nuovi della consegna, del gettone e della pagina web, due indici. Ripetibile. Esito atteso: ASSISTENZA_CONSEGNA_FORWARD_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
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
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 1, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN Richiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 2, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN OperatoriId int NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 3, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN Esito tinyint NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 4, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN GiorniGaranzia int NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 5, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN Persona varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 6, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN TestoFirmato text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 7, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN ModoFirma tinyint NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 8, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN FirmaRitiro mediumblob NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 9, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN Saldata datetime NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 10, 1) = 0, 'ALTER TABLE tokencollaboratori ADD COLUMN Modo tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 11, 1) = 0, 'ALTER TABLE tokencollaboratori ADD COLUMN Data datetime NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 12, 1) = 0, 'ALTER TABLE tokencollaboratori ADD COLUMN OperatoriId int NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 13, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN CodiceWeb char(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 14, 1) = 0, 'ALTER TABLE schedelavorazione ADD COLUMN PerWeb tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 15, 1) = 0, 'ALTER TABLE schedeinterventoin ADD COLUMN DocumentoRicambiId int NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 16, 1) = 0, 'ALTER TABLE schedadocumenti ADD COLUMN Movimentata tinyint NOT NULL DEFAULT 0', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, IF(SUBSTRING(@ks_c, 17, 1) = 0, 'ALTER TABLE schedeinterventoout ADD COLUMN Impronta char(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL DEFAULT NULL', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- I livelli scelti nella versione del 28/12/2026 diventano permessi del gestionale: chi non vedeva i prezzi continua a non vederli
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'INSERT INTO profilioperatore (utentiid, nomemaschera, nomecontrollo, stato) SELECT DISTINCT u.id, ''frmListaInterventi'', ''Prezzi'', -1 FROM schedaimpostazioni i JOIN utenti u ON i.Chiave = CONCAT(''Livello'', u.id) WHERE i.NomeComputer = '''' AND TRIM(i.Valore) = ''1'' AND NOT EXISTS (SELECT 1 FROM profilioperatore p WHERE p.utentiid = u.id AND p.nomemaschera = ''frmListaInterventi'' AND p.nomecontrollo = ''Prezzi'')', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1, 'INSERT INTO profilioperatore (utentiid, nomemaschera, nomecontrollo, stato) SELECT DISTINCT u.id, ''frmImpostazioniAssistenza'', ''Amministra'', 1 FROM schedaimpostazioni i JOIN utenti u ON i.Chiave = CONCAT(''Livello'', u.id) WHERE i.NomeComputer = '''' AND TRIM(i.Valore) = ''3'' AND NOT EXISTS (SELECT 1 FROM schedaimpostazioni z WHERE z.NomeComputer = '''' AND z.Chiave = i.Chiave AND TRIM(z.Valore) = ''1'') AND NOT EXISTS (SELECT 1 FROM profilioperatore p WHERE p.utentiid = u.id AND p.nomemaschera = ''frmImpostazioniAssistenza'' AND p.nomecontrollo = ''Amministra'')', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_ix = 0, 'ALTER TABLE schedeinterventoout ADD UNIQUE KEY uq_Richiesta (Richiesta)', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_iw = 0, 'ALTER TABLE schedeinterventoin ADD UNIQUE KEY uq_CodiceWeb (CodiceWeb)', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '11111111111111111' AND @ks_ix = 1 AND @ks_iw = 1, 'ASSISTENZA_CONSEGNA_FORWARD_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2, 1, 0) AS ScriptPrecedenteOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_ix AS IndiceRichiesta, @ks_r AS Routine;
```

## 20261228_ASSISTENZA_DB_4_routine.sql

```sql
-- GESTIONALE-ASSISTENZA-4 (routine): AssistenzaConti, AssistenzaConsegna, AssistenzaGettone, AssistenzaCodiceWeb, AssistenzaStatoWeb e AssistenzaLavora con la nota per il web. Da eseguire DOPO il forward, con Halt on error attivo. Ripetibile. Esito atteso: ASSISTENZA_CONSEGNA_ROUTINE_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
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
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '11111111111111111' AND @ks_ix = 1 AND @ks_iw = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_g = '11111111111111111' AND @ks_ix = 1 AND @ks_iw = 1, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_sql_mode_prima = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS AssistenzaConti;
DELIMITER $$
CREATE PROCEDURE AssistenzaConti(IN parSchedaId int, IN parAziendeId int, IN parMostra int, OUT parBase decimal(15,2), OUT parSenzaPrezzo int, OUT parAcconto decimal(15,2))
BEGIN
  DECLARE vRighe INT DEFAULT 0;
  DECLARE vMisura DECIMAL(15,3) DEFAULT 0;
  DECLARE vPassi DECIMAL(15,3) DEFAULT 0;
  DECLARE vAccordo INT DEFAULT 0;
  DECLARE vPattuito DECIMAL(15,2) DEFAULT 0;
  DECLARE vScelte DECIMAL(15,2) DEFAULT 0;
  DECLARE vFonte INT DEFAULT 1;
  IF NOT EXISTS (SELECT 1 FROM schedeinterventoin s WHERE s.id = parSchedaId AND s.AziendeId = parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  SELECT COUNT(*), COALESCE(SUM(CAST(COALESCE(d.Importo, 0) AS DECIMAL(15,3))), 0), COALESCE(SUM(d.DaPrezzare <> 0), 0) INTO vRighe, vMisura, parSenzaPrezzo FROM schedadocumenti d WHERE d.SchedaId = parSchedaId;
  SELECT COALESCE(SUM(CAST(COALESCE(l.Costo, 0) AS DECIMAL(15,3))), 0) INTO vPassi FROM schedelavorazione l WHERE l.SchedaId = parSchedaId;
  SELECT COALESCE(MAX(s.TipoAccordo), 0), ROUND(COALESCE(MAX(CAST(COALESCE(s.MaxSpesa, 0) AS DECIMAL(15,3))), 0), 2), ROUND(COALESCE(MAX(CAST(COALESCE(s.Acconto, 0) AS DECIMAL(15,3))), 0), 2) INTO vAccordo, vPattuito, parAcconto FROM schedeinterventoin s WHERE s.id = parSchedaId AND s.AziendeId = parAziendeId;
  SET parBase = ROUND(vMisura + vPassi, 2);
  IF vRighe = 0 AND vPassi = 0 THEN
    SELECT ROUND(COALESCE(SUM(CAST(COALESCE(r.PrezzoManualeIvato, 0) AS DECIMAL(15,3))), 0), 2) INTO vScelte FROM schedainterventoin_varianti r WHERE r.schedeinterventoinid = parSchedaId;
    SET vFonte = 2;
    SET parBase = CASE WHEN vAccordo = 2 AND vPattuito > 0 THEN vPattuito WHEN vScelte > 0 THEN vScelte WHEN vAccordo = 1 THEN vPattuito ELSE 0 END;
  END IF;
  IF parMostra = 1 THEN
    SELECT parBase AS Base, parSenzaPrezzo AS SenzaPrezzo, parAcconto AS Acconto, vPattuito AS Pattuito, vAccordo AS TipoAccordo, vFonte AS Fonte;
  END IF;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaConsegna;
DELIMITER $$
CREATE PROCEDURE AssistenzaConsegna(IN parSchedaId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parRichiesta char(36) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parEsito int, IN parSconto decimal(12,2), IN parTotaleVisto decimal(12,2), IN parPagata int, IN parGiorniGaranzia int, IN parPersona varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDocumento varchar(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parMancanti longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parTestoFirmato text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parModoFirma int, IN parFirma mediumblob, OUT parRetVal int)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vE INT DEFAULT 0;
  DECLARE vId INT DEFAULT NULL;
  DECLARE vUguale INT DEFAULT 0;
  DECLARE vImpronta CHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vBase DECIMAL(15,2) DEFAULT 0;
  DECLARE vSenza INT DEFAULT 0;
  DECLARE vAcconto DECIMAL(15,2) DEFAULT 0;
  DECLARE vTotale DECIMAL(15,2) DEFAULT 0;
  DECLARE vMancanti JSON DEFAULT NULL;
  DECLARE vQuando DATETIME DEFAULT NULL;
  DECLARE vTecnico INT DEFAULT 0;
  DECLARE vCompenso DECIMAL(10,2) DEFAULT 0;
  DECLARE vPersona VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vTesto TEXT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  SET vAttesa = @@SESSION.innodb_lock_wait_timeout;
  SET vPersona = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parPersona USING latin1) USING utf8mb4), '')), '');
  SET vTesto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parTestoFirmato USING latin1) USING utf8mb4), '')), '');
  IF parRichiesta IS NULL OR CHAR_LENGTH(parRichiesta) <> 36 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICHIESTA_NON_VALIDA';
  END IF;
  IF parEsito IS NULL OR parEsito NOT IN (1, 2) OR parModoFirma IS NULL OR parModoFirma NOT IN (1, 2, 3) OR (parModoFirma = 3 AND (parEsito <> 2 OR NOT EXISTS (SELECT 1 FROM schedeinterventoin s WHERE s.id = parSchedaId AND s.Richiesta LIKE 'RESO-GARANZIA-%'))) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF vTesto IS NULL OR (parModoFirma = 1 AND COALESCE(LENGTH(parFirma), 0) = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_LA_FIRMA';
  END IF;
  IF COALESCE(parSconto, 0) < 0 OR parTotaleVisto IS NULL OR parTotaleVisto < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF COALESCE(parGiorniGaranzia, 0) < 0 OR COALESCE(parGiorniGaranzia, 0) > 3650 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GARANZIA_NON_VALIDA';
  END IF;
  IF COALESCE(parMancanti, '') <> '' AND JSON_VALID(parMancanti) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ELENCHI_NON_VALIDI';
  END IF;
  SET vMancanti = CAST(IF(COALESCE(parMancanti, '') = '', '[]', parMancanti) AS JSON);
  SET vImpronta = SHA2(CAST(JSON_ARRAY(parSchedaId, parAziendeId, parEsito, COALESCE(parSconto, 0), parTotaleVisto, COALESCE(parPagata, 0) <> 0, COALESCE(parGiorniGaranzia, 0), vPersona, parDocumento, vMancanti, vTesto, parModoFirma, SHA2(parFirma, 256)) AS CHAR CHARACTER SET utf8mb4), 256);
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  BEGIN
    DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
    SELECT MAX(s.AziendeId), MAX(s.Versione), COUNT(*) INTO vAzienda, vVersione, vE FROM schedeinterventoin s WHERE s.id = parSchedaId FOR UPDATE NOWAIT;
  END;
  IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  SELECT MAX(o.id), COALESCE(MAX(o.SchedaId = parSchedaId AND o.Impronta <=> vImpronta), 0) INTO vId, vUguale FROM schedeinterventoout o WHERE o.Richiesta = parRichiesta;
  IF vId IS NOT NULL THEN
    IF vUguale = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICHIESTA_GIA_USATA';
    END IF;
    ROLLBACK;
    SET vTrn = 0;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    SET parRetVal = vId;
  ELSE
    IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.StatoInterventoId = -2) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
    END IF;
    IF NOT (vVersione <=> parVersione) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
    END IF;
    CALL AssistenzaConti(parSchedaId, parAziendeId, 0, vBase, vSenza, vAcconto);
    IF parEsito = 1 AND vSenza > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_UN_PREZZO';
    END IF;
    SET vTotale = vBase - COALESCE(parSconto, 0);
    IF vTotale < 0 OR vTotale <> parTotaleVisto THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_TOTALE_CAMBIATO';
    END IF;
    SELECT COUNT(*) INTO vE FROM JSON_TABLE(vMancanti, '$[*]' COLUMNS (Id INT PATH '$.Id' NULL ON EMPTY NULL ON ERROR, Nota VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nota' NULL ON EMPTY NULL ON ERROR)) j LEFT JOIN schedeinterventopezzi p ON p.id = j.Id AND p.SchedaId = parSchedaId WHERE p.id IS NULL OR NULLIF(TRIM(COALESCE(j.Nota, '')), '') IS NULL;
    IF vE > 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_PEZZO_SENZA_MOTIVO';
    END IF;
    SELECT GREATEST(NOW(), COALESCE(MAX(l.Data), NOW())) INTO vQuando FROM schedelavorazione l WHERE l.SchedaId = parSchedaId;
    INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Motivazione, Costo) VALUES (parSchedaId, -2, vQuando, COALESCE(parOperatoriId, 0), 1, NULL, 0);
    INSERT INTO schedeinterventoout (SchedaId, DataConsegna, OreLavoro, Manodopera, TotLavorazione, TotRicambi, Sconto, Arrotonda, PrezzoTotale, PersonaDifferente, Documento, Richiesta, OperatoriId, Esito, GiorniGaranzia, Persona, TestoFirmato, ModoFirma, FirmaRitiro, Saldata, Impronta)
    VALUES (parSchedaId, DATE(vQuando), 0, 0, 0, vBase, 0, COALESCE(parSconto, 0), vTotale, IF(vPersona IS NULL, 0, 1), NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDocumento USING latin1) USING utf8mb4), '')), ''), parRichiesta, COALESCE(parOperatoriId, 0), parEsito, IF(parEsito = 1, COALESCE(parGiorniGaranzia, 0), 0), vPersona, vTesto, parModoFirma, IF(parModoFirma = 1, parFirma, NULL), IF(COALESCE(parPagata, 0) <> 0 OR vTotale <= vAcconto, vQuando, NULL), vImpronta);
    SET vId = LAST_INSERT_ID();
    UPDATE schedeinterventopezzi p LEFT JOIN JSON_TABLE(vMancanti, '$[*]' COLUMNS (Id INT PATH '$.Id' NULL ON EMPTY NULL ON ERROR, Nota VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci PATH '$.Nota' NULL ON EMPTY NULL ON ERROR)) j ON j.Id = p.id SET p.Reso = IF(j.Id IS NULL, 1, 0), p.DataReso = IF(j.Id IS NULL, vQuando, NULL), p.NotaMancante = IF(j.Id IS NULL, NULL, TRIM(CONVERT(CONVERT(j.Nota USING latin1) USING utf8mb4))) WHERE p.SchedaId = parSchedaId;
    IF parEsito = 1 THEN
      SELECT COALESCE(MAX(s.TecnicoId), 0) INTO vTecnico FROM schedeinterventoin s WHERE s.id = parSchedaId;
      SELECT COALESCE(SUM(COALESCE(lm.Compenso, l0.Compenso, 0)), 0) INTO vCompenso FROM schedainterventoin_varianti r JOIN schedeinterventoin s ON s.id = r.schedeinterventoinid LEFT JOIN schedalistino lm ON lm.VarianteId = r.Schedatipobenevarianteid AND lm.ModelliId = s.ModelliId AND s.ModelliId > 0 LEFT JOIN schedalistino l0 ON l0.VarianteId = r.Schedatipobenevarianteid AND l0.ModelliId = 0 WHERE r.schedeinterventoinid = parSchedaId;
      IF vCompenso <= 0 THEN
        SELECT COALESCE(MAX(CAST(TRIM(i.Valore) AS DECIMAL(10,2))), 0) INTO vCompenso FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave = 'GettoneTecnico' AND TRIM(i.Valore) REGEXP '^[0-9]{1,6}([.][0-9]{1,2})?$';
      END IF;
      IF vTecnico > 0 AND vCompenso > 0 THEN
        INSERT INTO tokencollaboratori (utentiid, schedeinterventoid, compenso, pagato, Modo, Data, OperatoriId) SELECT vTecnico, parSchedaId, vCompenso, 0, 2, vQuando, COALESCE(parOperatoriId, 0) FROM DUAL WHERE NOT EXISTS (SELECT 1 FROM tokencollaboratori t WHERE t.schedeinterventoid = parSchedaId);
      END IF;
    END IF;
    UPDATE schedeinterventoin SET Versione = vVersione + 1 WHERE id = parSchedaId;
    COMMIT;
    SET vTrn = 0;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    SET parRetVal = vId;
  END IF;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaGettone;
DELIMITER $$
CREATE PROCEDURE AssistenzaGettone(IN parAzione varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parSchedaId int, IN parGettoneId int, IN parAziendeId int, IN parOperatoriId int, IN parTecnicoId int, IN parValore decimal(12,2), OUT parRetVal int)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vE INT DEFAULT 0;
  DECLARE vId INT DEFAULT NULL;
  DECLARE vPagato INT DEFAULT 0;
  DECLARE vGiorno DATE DEFAULT NULL;
  DECLARE vSaldata DATETIME DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  SET vAttesa = @@SESSION.innodb_lock_wait_timeout;
  IF parAzione IS NULL OR parAzione NOT IN ('METTI', 'PAGA') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF (SELECT COUNT(*) = 0 OR SUM(COALESCE(p.stato, 0) <> 1) > 0 FROM profilioperatore p WHERE p.utentiid = parOperatoriId AND p.nomemaschera = 'frmImpostazioniAssistenza' AND p.nomecontrollo = 'Amministra') OR EXISTS (SELECT 1 FROM profilioperatore p WHERE p.utentiid = parOperatoriId AND p.nomemaschera = 'frmListaInterventi' AND p.nomecontrollo = 'Prezzi' AND p.stato IN (-1, 2)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SOLO_AMMINISTRATORE';
  END IF;
  IF parAzione = 'METTI' AND (COALESCE(parTecnicoId, 0) <= 0 OR parValore IS NULL OR parValore < 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GETTONE_NON_VALIDO';
  END IF;
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  BEGIN
    DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
    SELECT MAX(s.AziendeId), MAX(s.Versione), COUNT(*) INTO vAzienda, vVersione, vE FROM schedeinterventoin s WHERE s.id = parSchedaId FOR UPDATE NOWAIT;
  END;
  IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  SELECT o.DataConsegna, o.Saldata INTO vGiorno, vSaldata FROM schedeinterventoout o WHERE o.SchedaId = parSchedaId AND o.Richiesta IS NOT NULL ORDER BY o.id DESC LIMIT 1;
  IF vGiorno IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_NON_CONSEGNATA';
  END IF;
  IF parAzione = 'PAGA' THEN
    SELECT MAX(t.id), COALESCE(MAX(t.pagato), 0) INTO vId, vPagato FROM tokencollaboratori t WHERE t.id = parGettoneId AND t.schedeinterventoid = parSchedaId;
    IF vId IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
    END IF;
    IF vSaldata IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_NON_ANCORA_PAGATA';
    END IF;
    UPDATE tokencollaboratori SET pagato = 1 WHERE id = vId;
  ELSE
    SELECT MAX(t.id), COALESCE(MAX(t.pagato), 0) INTO vId, vPagato FROM tokencollaboratori t WHERE t.schedeinterventoid = parSchedaId AND t.utentiid = parTecnicoId;
    IF vPagato <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GETTONE_GIA_PAGATO';
    END IF;
    IF parValore = 0 THEN
      DELETE FROM tokencollaboratori WHERE id = vId;
      SET vId = COALESCE(vId, parSchedaId);
    ELSEIF vId IS NULL THEN
      INSERT INTO tokencollaboratori (utentiid, schedeinterventoid, compenso, pagato, Modo, Data, OperatoriId) VALUES (parTecnicoId, parSchedaId, parValore, 0, 1, NOW(), parOperatoriId);
      SET vId = LAST_INSERT_ID();
    ELSE
      UPDATE tokencollaboratori SET compenso = parValore, Modo = 1, Data = NOW(), OperatoriId = parOperatoriId WHERE id = vId;
    END IF;
  END IF;
  COMMIT;
  SET vTrn = 0;
  SET SESSION innodb_lock_wait_timeout = vAttesa;
  SET parRetVal = vId;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaCodiceWeb;
DELIMITER $$
CREATE PROCEDURE AssistenzaCodiceWeb(IN parSchedaId int, IN parAziendeId int, IN parCambia int, OUT parRetVal int)
BEGIN
  DECLARE vCodice VARCHAR(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vByte VARBINARY(10) DEFAULT NULL;
  DECLARE vI INT DEFAULT 0;
  SET parRetVal = 0;
  REPEAT
    SET vByte = RANDOM_BYTES(10);
    SET vCodice = '';
    SET vI = 1;
    WHILE vI <= 10 DO
      SET vCodice = CONCAT(vCodice, SUBSTRING('0123456789ABCDEFGHJKMNPQRSTVWXYZ', (ORD(SUBSTRING(vByte, vI, 1)) & 31) + 1, 1));
      SET vI = vI + 1;
    END WHILE;
    SELECT COUNT(*) INTO vI FROM schedeinterventoin s WHERE s.CodiceWeb = vCodice;
  UNTIL vI = 0 END REPEAT;
  UPDATE schedeinterventoin SET CodiceWeb = vCodice WHERE id = parSchedaId AND AziendeId = parAziendeId AND (CodiceWeb IS NULL OR parCambia = 1);
  SELECT COUNT(*) INTO parRetVal FROM schedeinterventoin WHERE id = parSchedaId AND AziendeId = parAziendeId AND CodiceWeb IS NOT NULL;
  IF parRetVal = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaStatoWeb;
DELIMITER $$
CREATE PROCEDURE AssistenzaStatoWeb(IN parAziendeId int, IN parCodice char(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci)
BEGIN
  DECLARE vId INT DEFAULT NULL;
  DECLARE vGiorni INT DEFAULT 90;
  DECLARE vUscita DATE DEFAULT NULL;
  DECLARE vPasso DATE DEFAULT NULL;
  DECLARE vChiusa INT DEFAULT 0;
  DECLARE vWhatsapp VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vCifre VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vEmail VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  IF parCodice REGEXP '^[0-9A-HJKMNP-TV-Z]{10}$' THEN
    SELECT MAX(s.id) INTO vId FROM schedeinterventoin s WHERE s.CodiceWeb = parCodice AND s.AziendeId = parAziendeId;
  END IF;
  IF vId IS NOT NULL THEN
    SELECT COALESCE(MAX(CAST(TRIM(i.Valore) AS UNSIGNED)), 90) INTO vGiorni FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave = 'GiorniPaginaWeb' AND TRIM(i.Valore) REGEXP '^[0-9]{1,4}$' AND CAST(TRIM(i.Valore) AS UNSIGNED) BETWEEN 1 AND 3650;
    SELECT MIN(o.DataConsegna), COUNT(*) INTO vUscita, vChiusa FROM schedeinterventoout o WHERE o.SchedaId = vId AND o.DataConsegna <= CURDATE();
    SELECT DATE(MIN(l.Data)) INTO vPasso FROM schedelavorazione l WHERE l.SchedaId = vId AND l.StatoInterventoId = -2;
    SET vUscita = COALESCE(vUscita, vPasso);
    -- Chiusa dai resi senza riconsegna (ModoFirma 3): il cliente ha gia avuto altro, la pagina non serve piu
    IF EXISTS (SELECT 1 FROM schedeinterventoout o WHERE o.SchedaId = vId AND o.ModoFirma = 3) THEN
      SET vId = NULL;
    END IF;
    IF vUscita IS NOT NULL AND CURDATE() > DATE_ADD(vUscita, INTERVAL vGiorni DAY) THEN
      SET vId = NULL;
    END IF;
    SELECT LEFT(MAX(IF(i.Chiave = 'WhatsappNegozio', TRIM(i.Valore), NULL)), 100), LEFT(MAX(IF(i.Chiave = 'EmailNegozio', TRIM(i.Valore), NULL)), 255) INTO vWhatsapp, vEmail FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave IN ('WhatsappNegozio', 'EmailNegozio');
    SET vCifre = REGEXP_REPLACE(COALESCE(vWhatsapp, ''), '[^0-9]', '');
    SET vWhatsapp = CASE WHEN vCifre LIKE '00%' THEN IF(CHAR_LENGTH(vCifre) BETWEEN 11 AND 17, SUBSTRING(vCifre, 3), NULL) WHEN vWhatsapp LIKE '+%' THEN IF(CHAR_LENGTH(vCifre) BETWEEN 9 AND 15, vCifre, NULL) WHEN vCifre LIKE '3%' AND CHAR_LENGTH(vCifre) IN (9, 10) THEN CONCAT('39', vCifre) WHEN vCifre LIKE '393%' AND CHAR_LENGTH(vCifre) IN (11, 12) THEN vCifre ELSE NULL END;
  END IF;
  SELECT s.NumIntervento AS Numero, COALESCE(s.AnnoIntervento, YEAR(s.DataIngresso)) AS Anno, TRIM(CONCAT_WS(' ', tb.Descrizione, m.Descrizione, NULLIF(TRIM(s.Articolo), ''))) AS Oggetto, s.DataIngresso AS Ricevuta, s.DataPrevista AS Prevista,
    IF(vUscita IS NOT NULL, -2, COALESCE((SELECT IF(x.StatoInterventoId = -3, 1, x.StatoInterventoId) FROM schedelavorazione x WHERE x.SchedaId = s.id ORDER BY DATE_FORMAT(x.Data, '%Y%m%d%H%i') DESC, x.id DESC LIMIT 1), -1)) AS Stato, vUscita AS Consegnata,
    (SELECT o.Esito FROM schedeinterventoout o WHERE o.SchedaId = s.id AND o.DataConsegna = vUscita ORDER BY o.id LIMIT 1) AS Esito,
    (SELECT IF(o.Esito = 1 AND o.GiorniGaranzia > 0, DATE_ADD(o.DataConsegna, INTERVAL o.GiorniGaranzia DAY), NULL) FROM schedeinterventoout o WHERE o.SchedaId = s.id AND o.DataConsegna = vUscita ORDER BY o.id LIMIT 1) AS GaranziaFino, vWhatsapp AS Whatsapp, NULLIF(vEmail, '') AS Email
  FROM schedeinterventoin s LEFT JOIN schedatipobene tb ON tb.id = s.TipoBeneId LEFT JOIN marche m ON m.id = s.Marca WHERE s.id = vId;
  SELECT p.Stato, p.Quando, p.Nota FROM (SELECT IF(l.StatoInterventoId = -3, 1, l.StatoInterventoId) AS Stato, l.Data AS Quando, IF(l.PerWeb = 1, NULLIF(TRIM(l.Motivazione), ''), NULL) AS Nota, LAG(IF(l.StatoInterventoId = -3, 1, l.StatoInterventoId)) OVER w AS Prima, ROW_NUMBER() OVER w AS Riga FROM schedelavorazione l WHERE l.SchedaId = vId WINDOW w AS (ORDER BY DATE_FORMAT(l.Data, '%Y%m%d%H%i'), l.id)) p WHERE p.Nota IS NOT NULL OR p.Riga = 1 OR NOT (p.Stato <=> p.Prima) ORDER BY p.Riga;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaEsterno;
DELIMITER $$
CREATE PROCEDURE AssistenzaEsterno(IN parSchedaId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parAzione varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDalle datetime, IN parAlle datetime, IN parKm decimal(8,1), IN parChiamata int, IN parImportoChiamata decimal(12,2), IN parImportoTempo decimal(12,2), IN parImportoKm decimal(12,2), IN parNotaCliente varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, OUT parRetVal int)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vE INT DEFAULT 0;
  DECLARE vStato INT DEFAULT -1;
  DECLARE vNuovo INT DEFAULT 1;
  DECLARE vQuando DATETIME DEFAULT NULL;
  DECLARE vAccordo INT DEFAULT 0;
  DECLARE vContratto INT DEFAULT 0;
  DECLARE vEsterno INT DEFAULT 0;
  DECLARE vPrezzoChiamata DECIMAL(10,2) DEFAULT NULL;
  DECLARE vMinutiCompresi INT DEFAULT NULL;
  DECLARE vPrezzoScatto DECIMAL(10,2) DEFAULT NULL;
  DECLARE vMinutiScatto INT DEFAULT NULL;
  DECLARE vKmCompresi INT DEFAULT 0;
  DECLARE vPrezzoKm DECIMAL(10,2) DEFAULT NULL;
  DECLARE vIva DECIMAL(15,3) DEFAULT 0;
  DECLARE vMinuti INT DEFAULT 0;
  DECLARE vScatti INT DEFAULT 0;
  DECLARE vKm DECIMAL(8,1) DEFAULT 0;
  DECLARE vPrimo DECIMAL(12,2) DEFAULT NULL;
  DECLARE vTempo DECIMAL(12,2) DEFAULT NULL;
  DECLARE vKmImporto DECIMAL(12,2) DEFAULT NULL;
  DECLARE vTotale DECIMAL(15,2) DEFAULT 0;
  DECLARE vRiga INT DEFAULT NULL;
  DECLARE vCliente VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  SET vAttesa = @@SESSION.innodb_lock_wait_timeout;
  SET vCliente = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaCliente USING latin1) USING utf8mb4), '')), '');
  IF parAzione IS NULL OR parAzione NOT IN ('CALCOLA', 'VISITA', 'LAB') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione <> 'LAB' AND (parDalle IS NULL OR parAlle IS NULL OR parAlle <= parDalle OR parAlle > DATE_ADD(parDalle, INTERVAL 1 DAY)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_ORARIO_NON_VALIDO';
  END IF;
  IF COALESCE(parKm, 0) < 0 OR COALESCE(parImportoChiamata, 0) < 0 OR COALESCE(parImportoTempo, 0) < 0 OR COALESCE(parImportoKm, 0) < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF parAzione = 'CALCOLA' THEN
    SELECT MAX(s.AziendeId), MAX(s.Versione), MAX(s.TipoAccordo), MAX(s.Contratto), MAX(s.Esterno), MAX(s.PrezzoChiamata), MAX(s.MinutiCompresi), MAX(s.PrezzoScatto), MAX(s.MinutiScatto), COALESCE(MAX(s.KmCompresi), 0), MAX(s.PrezzoKm), COUNT(*) INTO vAzienda, vVersione, vAccordo, vContratto, vEsterno, vPrezzoChiamata, vMinutiCompresi, vPrezzoScatto, vMinutiScatto, vKmCompresi, vPrezzoKm, vE FROM schedeinterventoin s WHERE s.id = parSchedaId;
  ELSE
    SET SESSION innodb_lock_wait_timeout = 5;
    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    START TRANSACTION;
    SET vTrn = 1;
    BEGIN
      DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
      SELECT MAX(s.AziendeId), MAX(s.Versione), MAX(s.TipoAccordo), MAX(s.Contratto), MAX(s.Esterno), MAX(s.PrezzoChiamata), MAX(s.MinutiCompresi), MAX(s.PrezzoScatto), MAX(s.MinutiScatto), COALESCE(MAX(s.KmCompresi), 0), MAX(s.PrezzoKm), COUNT(*) INTO vAzienda, vVersione, vAccordo, vContratto, vEsterno, vPrezzoChiamata, vMinutiCompresi, vPrezzoScatto, vMinutiScatto, vKmCompresi, vPrezzoKm, vE FROM schedeinterventoin s WHERE s.id = parSchedaId FOR UPDATE NOWAIT;
    END;
  END IF;
  IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.StatoInterventoId = -2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
  END IF;
  IF parAzione <> 'CALCOLA' AND NOT (vVersione <=> parVersione) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
  END IF;
  IF vEsterno = 0 OR (parAzione = 'LAB' AND vEsterno <> 1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_NON_DAL_CLIENTE';
  END IF;
  IF parAzione <> 'LAB' THEN
    SELECT COALESCE(MAX(i.Valore), 0) INTO vIva FROM iva i WHERE i.id IN (SELECT d.IvaVId FROM ivadefault d WHERE CURDATE() BETWEEN d.Dal AND d.Al);
    IF vIva <= 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IVA_NON_TROVATA';
    END IF;
    SET vMinuti = CEIL(TIMESTAMPDIFF(SECOND, parDalle, parAlle) / 60);
    SET vKm = GREATEST(COALESCE(parKm, 0) - vKmCompresi, 0);
    IF COALESCE(vMinutiScatto, 0) > 0 THEN
      SET vScatti = CEIL(GREATEST(vMinuti - IF(COALESCE(parChiamata, 0) = 0, 0, COALESCE(vMinutiCompresi, 0)), 0) / vMinutiScatto);
    END IF;
    -- In garanzia non si paga; col contratto o con un altro accordo l'importo lo decide il banco (vuoto = da prezzare)
    IF vAccordo = 4 THEN
      SET vPrimo = 0, vTempo = 0, vKmImporto = 0;
    ELSEIF vAccordo = 5 AND vContratto = 0 THEN
      SET vPrimo = IF(COALESCE(parChiamata, 0) = 0, 0, ROUND(vPrezzoChiamata * (100 + vIva) / 100, 2));
      SET vTotale = ROUND((IF(COALESCE(parChiamata, 0) = 0, 0, vPrezzoChiamata) + vScatti * vPrezzoScatto) * (100 + vIva) / 100, 2);
      SET vTempo = vTotale - vPrimo;
      IF vKm = 0 THEN
        SET vKmImporto = 0;
      ELSEIF vPrezzoKm IS NOT NULL THEN
        SET vKmImporto = ROUND((IF(COALESCE(parChiamata, 0) = 0, 0, vPrezzoChiamata) + vScatti * vPrezzoScatto + vKm * vPrezzoKm) * (100 + vIva) / 100, 2) - vTotale;
      END IF;
    END IF;
  END IF;
  IF parAzione = 'CALCOLA' THEN
    SELECT vMinuti AS Minuti, vScatti AS Scatti, vKm AS KmPagati, vPrimo AS ImportoChiamata, vTempo AS ImportoTempo, vKmImporto AS ImportoKm, vContratto AS Contratto;
    SET parRetVal = 1;
  ELSE
    SELECT GREATEST(NOW(), COALESCE(MAX(l.Data), NOW())) INTO vQuando FROM schedelavorazione l WHERE l.SchedaId = parSchedaId;
    SET vStato = COALESCE((SELECT l.StatoInterventoId FROM schedelavorazione l WHERE l.SchedaId = parSchedaId ORDER BY DATE_FORMAT(l.Data, '%Y%m%d%H%i') DESC, l.id DESC LIMIT 1), -1);
    IF parAzione = 'LAB' THEN
      UPDATE schedeinterventoin SET Esterno = 2, DaCompletare = 1 WHERE id = parSchedaId;
      SET vNuovo = IF(vStato = 3, 1, vStato);
      SET vCliente = 'Portato in laboratorio';
    ELSE
      SET vPrimo = COALESCE(parImportoChiamata, vPrimo);
      SET vTempo = COALESCE(parImportoTempo, vTempo);
      SET vKmImporto = COALESCE(parImportoKm, vKmImporto);
      IF COALESCE(parChiamata, 0) = 0 THEN
        SET vPrimo = vTempo;
      END IF;
      INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, Minuti, Data, OperatoriId, DaPrezzare)
      VALUES (parSchedaId, -1, CONCAT('Intervento dal cliente il ', DATE_FORMAT(parDalle, '%d/%m/%Y'), ' dalle ', DATE_FORMAT(parDalle, '%H:%i'), ' alle ', DATE_FORMAT(parAlle, '%H:%i')), 1, COALESCE(vPrimo, 0), 1, NULL, vMinuti, vQuando, COALESCE(parOperatoriId, 0), IF(vPrimo IS NULL, 1, 0));
      SET vRiga = LAST_INSERT_ID();
      IF COALESCE(parChiamata, 0) <> 0 AND (vScatti > 0 OR COALESCE(vTempo, 0) > 0) THEN
        INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, Minuti, Data, OperatoriId, DaPrezzare)
        VALUES (parSchedaId, -1, IF(vScatti > 0, CONCAT('Tempo in piu: ', vScatti, ' x ', vMinutiScatto, ' minuti'), 'Tempo in piu'), 1, COALESCE(vTempo, 0), 1, NULL, NULL, vQuando, COALESCE(parOperatoriId, 0), IF(vTempo IS NULL, 1, 0));
      END IF;
      IF vKm > 0 OR COALESCE(vKmImporto, 0) > 0 THEN
        INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, Minuti, Data, OperatoriId, DaPrezzare)
        VALUES (parSchedaId, -1, IF(vKm > 0, CONCAT('Trasferta: ', TRIM(TRAILING '.0' FROM CAST(vKm AS CHAR)), ' km oltre i ', vKmCompresi, ' compresi'), 'Trasferta'), 1, COALESCE(vKmImporto, 0), 3, NULL, NULL, vQuando, COALESCE(parOperatoriId, 0), IF(vKmImporto IS NULL, 1, 0));
      END IF;
      SET vNuovo = IF(vStato IN (4, 5), vStato, 1);
      SET vCliente = COALESCE(vCliente, 'Intervento eseguito dal cliente');
    END IF;
    INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Motivazione, Costo, RigaId, PerWeb) VALUES (parSchedaId, vNuovo, vQuando, COALESCE(parOperatoriId, 0), IF(parAzione = 'LAB', 1, 0), vCliente, 0, vRiga, 1);
    UPDATE schedeinterventoin SET Versione = vVersione + 1 WHERE id = parSchedaId;
    COMMIT;
    SET vTrn = 0;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    SET parRetVal = vVersione + 1;
  END IF;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaRicambio;
DELIMITER $$
CREATE PROCEDURE AssistenzaRicambio(IN parSchedaId int, IN parAziendeId int, IN parOperatoriId int, IN parRigaId int, IN parTogli int, OUT parMosso int)
corpo: BEGIN
  -- Si chiama solo da AssistenzaLavora, dentro la sua transazione: un errore qui annulla anche la riga
  DECLARE vArticolo INT DEFAULT NULL;
  DECLARE vMossa INT DEFAULT 0;
  DECLARE vQnt DECIMAL(15,3) DEFAULT 0;
  DECLARE vDelta DECIMAL(15,3) DEFAULT 0;
  DECLARE vTipo INT DEFAULT 0;
  DECLARE vCliente INT DEFAULT 0;
  DECLARE vDoc INT DEFAULT 0;
  DECLARE vE INT DEFAULT 0;
  DECLARE vMovimento INT DEFAULT NULL;
  DECLARE vRigaDoc INT DEFAULT NULL;
  DECLARE vScritta DECIMAL(15,3) DEFAULT 0;
  DECLARE vAttesa DECIMAL(15,3) DEFAULT 0;
  SET parMosso = 0;
  SELECT MAX(d.ArticoliId), MAX(d.Qnt), MAX(d.Movimentata) INTO vArticolo, vQnt, vMossa FROM schedadocumenti d JOIN schedeinterventoin s ON s.id = d.SchedaId AND s.AziendeId = parAziendeId WHERE d.id = parRigaId AND d.SchedaId = parSchedaId AND d.Tipo = 2;
  IF COALESCE(vArticolo, 0) <= 0 OR COALESCE(vMossa, 0) <> COALESCE(parTogli, 0) THEN
    LEAVE corpo;
  END IF;
  IF parTogli = 0 THEN
    SET vTipo = COALESCE((SELECT MAX(CAST(i.Valore AS UNSIGNED)) FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave = 'RicambiTipoDocumento' AND i.Valore REGEXP '^[0-9]{1,9}$'), 0);
    SET vCliente = COALESCE((SELECT MAX(CAST(i.Valore AS UNSIGNED)) FROM schedaimpostazioni i WHERE i.AziendeId = parAziendeId AND i.NomeComputer = '' AND i.Chiave = 'RicambiCliente' AND i.Valore REGEXP '^[0-9]{1,9}$'), 0);
    IF vTipo = 0 OR vCliente = 0 THEN
      LEAVE corpo;
    END IF;
    -- Con taglie e colori non si sa quale variante e uscita: il ricambio resta solo sulla scheda
    IF NOT EXISTS (SELECT 1 FROM articoli a WHERE a.id = vArticolo) OR EXISTS (SELECT 1 FROM articoli_tagliecolori c WHERE c.ArticoliId = vArticolo) OR EXISTS (SELECT 1 FROM articoli_giacenze g WHERE g.ArticoliId = vArticolo AND g.TCid > 0) THEN
      LEAVE corpo;
    END IF;
  END IF;
  SET vDelta = IF(parTogli = 0, -vQnt, vQnt);
  -- Prima la giacenza e poi il documento, come fa il checkout del sito
  INSERT INTO articoli_giacenze (MagazziniId, ArticoliId, Giacenza, InOrdine, Disponibilita, Impegnata, ScortaMinima, TCid) VALUES (1, vArticolo, vDelta, 0, 0, 0, 0, -1) ON DUPLICATE KEY UPDATE Giacenza = Giacenza + vDelta;
  SELECT MAX(s.DocumentoRicambiId) INTO vDoc FROM schedeinterventoin s WHERE s.id = parSchedaId;
  IF vDoc > 0 THEN
    SELECT MAX(d.TipoDocumentiId), COUNT(*) INTO vTipo, vE FROM documenti d WHERE d.id = vDoc AND d.AziendeId = parAziendeId FOR UPDATE;
    IF vE = 0 OR NOT EXISTS (SELECT 1 FROM tipodocumenti t WHERE t.id = vTipo AND t.Segno = -1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICAMBI_DOCUMENTO_CAMBIATO';
    END IF;
  ELSE
    IF parTogli <> 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICAMBI_DOCUMENTO_CAMBIATO';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM tipodocumenti t WHERE t.id = vTipo AND t.Abilitato = 1 AND t.MovimentiTipoId NOT IN (1, 2) AND t.Segno = -1 AND COALESCE(t.ImpegnaQnt, 0) = 0 AND COALESCE(t.ImpegnaArrivo, 0) = 0 AND COALESCE(t.Contabilita, 0) = 0 AND t.Web = 0 AND COALESCE(t.Usanelcalcolacosti, 0) = 0 AND COALESCE(t.FE_TipoDocumento, '') = '' AND EXISTS (SELECT 1 FROM movimentitipo m WHERE m.id = t.MovimentiTipoId)) OR NOT EXISTS (SELECT 1 FROM utenti u WHERE u.Id = vCliente) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICAMBI_IMPOSTAZIONI';
    END IF;
    INSERT INTO documenti (AziendeId, TipoDocumentiId, NDocumento, Bis, DataDocumento, UtentiId, Utente, SedeLegale, Piva, CodiceFiscale, Listino, NoteInterne, DataProtocollo, Pagato)
    SELECT parAziendeId, vTipo, 0, 0, CURDATE(), u.Id, LEFT(COALESCE(NULLIF(TRIM(u.RagioneSociale), ''), NULLIF(TRIM(u.CognomeNome), ''), ''), 255), LEFT(CONCAT_WS(' ', u.Indirizzo, u.Cap, u.Citta, u.Provincia), 255), LEFT(u.Piva, 11), u.CodiceFiscale, COALESCE(u.Listino, 1), (SELECT CONCAT('Ricambi della riparazione n. ', s.NumIntervento, '/', s.AnnoIntervento) FROM schedeinterventoin s WHERE s.id = parSchedaId), CURDATE(), -1 FROM utenti u WHERE u.Id = vCliente;
    SET vDoc = LAST_INSERT_ID();
    INSERT INTO documentipie (DocumentiId, DataTrasporto) VALUES (vDoc, CURDATE());
    UPDATE schedeinterventoin SET DocumentoRicambiId = vDoc WHERE id = parSchedaId;
  END IF;
  -- Il documento deve dire quello che dicono le righe della scheda, altrimenti qualcuno l ha cambiato a mano
  SELECT COALESCE(SUM(d.Qnt), 0) INTO vAttesa FROM schedadocumenti d WHERE d.SchedaId = parSchedaId AND d.Tipo = 2 AND d.ArticoliId = vArticolo AND d.Movimentata = 1;
  SELECT COUNT(*), MAX(r.id), COALESCE(SUM(r.Qnt), 0) INTO vE, vRigaDoc, vScritta FROM documentirighe r WHERE r.DocumentiId = vDoc AND r.ArticoliId = vArticolo;
  IF vE > 1 OR ABS(vScritta - vAttesa) > 0.0005 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICAMBI_DOCUMENTO_CAMBIATO';
  END IF;
  SET vAttesa = vAttesa - vDelta;
  IF vAttesa <= 0 THEN
    DELETE FROM documentirighe WHERE id = vRigaDoc AND DocumentiId = vDoc;
  ELSEIF vE = 1 THEN
    UPDATE documentirighe SET Qnt = vAttesa WHERE id = vRigaDoc AND DocumentiId = vDoc;
  ELSE
    INSERT INTO documentirighe (DocumentiId, ArticoliId, Ean, Codice, Descrizione1, Descrizione2, um, peso, prezzo, Qnt, importo, iva, movimento, movimentato, MagazziniId, QntEvadibile, QntEvasa, IdRigaEvasa, TCid, IdConto, TipoRiga)
    SELECT vDoc, a.id, a.Ean, a.Codice, a.Descrizione1, a.Descrizione2, COALESCE(a.UmId, 0), COALESCE(a.Peso, 0), 0, vAttesa, 0, a.iva, -1, 0, 1, 0, 0, 0, -1, COALESCE(a.ContoVend, 0), 'A' FROM articoli a WHERE a.id = vArticolo;
  END IF;
  SELECT t.MovimentiTipoId INTO vMovimento FROM tipodocumenti t WHERE t.id = vTipo;
  INSERT INTO movimentimagazzino (MovimentiTipoId, AziendeId, ArticoliId, TipoDocumentiId, MagazziniId, TCId, DocumentiId) VALUES (vMovimento, parAziendeId, vArticolo, vTipo, 1, -1, vDoc);
  INSERT INTO logmovimentiarticoli (AziendeId, ArticoliId, TCId, Qnt, Impegnato, Ordinato, Caricato, Scaricato, DocumentiId, Utente) VALUES (parAziendeId, vArticolo, -1, vQnt, 0, 0, parTogli, 1 - parTogli, vDoc, CONCAT('Assistenza - operatore ', COALESCE(parOperatoriId, 0)));
  UPDATE schedadocumenti SET Movimentata = 1 - parTogli WHERE id = parRigaId AND SchedaId = parSchedaId;
  SET parMosso = 1;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaRicambiTipo;
DELIMITER $$
CREATE PROCEDURE AssistenzaRicambiTipo(OUT parRetVal int)
BEGIN
  -- Il tipo di documento adatto ai ricambi: quello che c e gia, altrimenti lo crea con un contatore suo
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vMovimento INT DEFAULT NULL;
  DECLARE vTipo INT DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  START TRANSACTION;
  SET vTrn = 1;
  SELECT m.id INTO vMovimento FROM movimentitipo m WHERE m.id NOT IN (1, 2) AND m.Descrizione = 'Interno' ORDER BY m.id LIMIT 1 FOR UPDATE;
  IF vMovimento IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RICAMBI_SENZA_INTERNO';
  END IF;
  SELECT MIN(t.id) INTO vTipo FROM tipodocumenti t WHERE t.Abilitato = 1 AND t.MovimentiTipoId NOT IN (1, 2) AND t.Segno = -1 AND COALESCE(t.ImpegnaQnt, 0) = 0 AND COALESCE(t.ImpegnaArrivo, 0) = 0 AND COALESCE(t.Contabilita, 0) = 0 AND t.Web = 0 AND COALESCE(t.Usanelcalcolacosti, 0) = 0 AND COALESCE(t.FE_TipoDocumento, '') = '' AND EXISTS (SELECT 1 FROM movimentitipo m WHERE m.id = t.MovimentiTipoId);
  IF vTipo IS NULL THEN
    INSERT INTO contatori (Descrizione, MovimentiTipoId) VALUES ('Ricambi riparazioni', vMovimento);
    INSERT INTO tipodocumenti (Descrizione, MovimentiTipoId, Segno, ImpegnaQnt, ImpegnaArrivo, Abilitato, Web, Ordinamento, ContatoreId, GestioneStato, StatiId, CausaliContabiliId, Contabilita, CausaliAspettoId, CausaliPortoId, CausaliTrasportoId, VettoriId, SegnoCont, SegnoCont2, ContoIva, SegnoCont3, Azzeramento, FE_TipoDocumento, FE_Valuta, GestioneArrivi, ObbligoNumerazione, Usanelcalcolacosti)
    VALUES ('Ricambi riparazioni', vMovimento, -1, 0, 0, 1, 0, 1, LAST_INSERT_ID(), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, NULL, 'EUR', 0, 0, 0);
    SET vTipo = LAST_INSERT_ID();
  END IF;
  COMMIT;
  SET vTrn = 0;
  SET parRetVal = vTipo;
END$$
DELIMITER ;
DROP PROCEDURE IF EXISTS AssistenzaLavora;
DELIMITER $$
CREATE PROCEDURE AssistenzaLavora(IN parSchedaId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parAzione varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parStato int, IN parTipo int, IN parRigaId int, IN parArticoliId int, IN parDescrizione varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parQnt decimal(12,3), IN parPrezzo decimal(12,2), IN parCostoInterno decimal(10,2), IN parMinuti int, IN parNotaCliente varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNotaInterna varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parImporto decimal(12,2), IN parCollaudo text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDaPrezzare int, IN parConcordataId int, IN parModoConsenso int, OUT parRetVal int)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vAccordo INT DEFAULT 0;
  DECLARE vTipoBene INT DEFAULT NULL;
  DECLARE vPrima DECIMAL(15,2) DEFAULT 0;
  DECLARE vE INT DEFAULT 0;
  DECLARE vStato INT DEFAULT -1;
  DECLARE vNuovo INT DEFAULT NULL;
  DECLARE vRiga INT DEFAULT NULL;
  DECLARE vQuando DATETIME DEFAULT NULL;
  DECLARE vScritta DATETIME DEFAULT NULL;
  DECLARE vPasso INT DEFAULT NULL;
  DECLARE vPrezzo DECIMAL(12,2) DEFAULT NULL;
  DECLARE vDaPrezzare INT DEFAULT 0;
  DECLARE vRigaNuova INT DEFAULT NULL;
  DECLARE vPrimaDi DECIMAL(12,2) DEFAULT NULL;
  DECLARE vDopo DECIMAL(12,2) DEFAULT NULL;
  DECLARE vTesto VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vCliente VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vInterna VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vMosso INT DEFAULT 0;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  SET vAttesa = @@SESSION.innodb_lock_wait_timeout;
  SET vTesto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDescrizione USING latin1) USING utf8mb4), '')), '');
  SET vCliente = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaCliente USING latin1) USING utf8mb4), '')), '');
  SET vInterna = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaInterna USING latin1) USING utf8mb4), '')), '');
  IF parAzione IS NULL OR parAzione NOT IN ('RIGA', 'ANNULLA', 'STATO', 'IMPORTO', 'PREZZO') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'RIGA' AND (parTipo IS NULL OR parTipo NOT IN (1, 2, 3)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'RIGA' AND vTesto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_LA_DESCRIZIONE';
  END IF;
  IF parAzione = 'RIGA' AND (parQnt IS NULL OR parQnt <= 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_QUANTITA_NON_VALIDA';
  END IF;
  IF COALESCE(parPrezzo, 0) < 0 OR COALESCE(parCostoInterno, 0) < 0 OR COALESCE(parMinuti, 0) < 0 OR COALESCE(parImporto, 0) < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF parAzione = 'STATO' AND (parStato IS NULL OR parStato NOT IN (1, 2, 3, 4, 5, -3) OR (parStato = -3 AND NOT EXISTS (SELECT 1 FROM schedeinterventoin s WHERE s.id = parSchedaId AND s.Richiesta LIKE 'RESO-GARANZIA-%')) OR (parImporto IS NOT NULL AND parStato <> 1)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'IMPORTO' AND parImporto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF parAzione = 'IMPORTO' AND vInterna IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_MOTIVO';
  END IF;
  IF parAzione = 'PREZZO' AND parPrezzo IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  BEGIN
    DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
    SELECT MAX(s.AziendeId), MAX(s.Versione), MAX(s.TipoAccordo), MAX(s.MaxSpesa), MAX(s.TipoBeneId), COUNT(*) INTO vAzienda, vVersione, vAccordo, vPrima, vTipoBene, vE FROM schedeinterventoin s WHERE s.id = parSchedaId FOR UPDATE NOWAIT;
  END;
  IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.StatoInterventoId = -2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
  END IF;
  IF NOT (vVersione <=> parVersione) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
  END IF;
  SELECT GREATEST(NOW(), COALESCE(MAX(l.Data), NOW())) INTO vQuando FROM schedelavorazione l WHERE l.SchedaId = parSchedaId;
  SET vStato = COALESCE((SELECT l.StatoInterventoId FROM schedelavorazione l WHERE l.SchedaId = parSchedaId ORDER BY DATE_FORMAT(l.Data, '%Y%m%d%H%i') DESC, l.id DESC LIMIT 1), -1);
  IF parAzione = 'RIGA' THEN
    SET vPrezzo = parPrezzo;
    SET vDaPrezzare = IF(COALESCE(parDaPrezzare, 0) <> 0 AND parPrezzo IS NULL, 1, 0);
    IF COALESCE(parConcordataId, 0) > 0 THEN
      SELECT COUNT(*), MAX(r.PrezzoManualeIvato) INTO vE, vPrezzo FROM schedainterventoin_varianti r WHERE r.id = parConcordataId AND r.schedeinterventoinid = parSchedaId;
      IF vE = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIPARAZIONE_NON_VALIDA';
      END IF;
      SET vDaPrezzare = IF(vPrezzo IS NULL, 1, 0);
    END IF;
    INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, Minuti, Data, OperatoriId, DaPrezzare)
    VALUES (parSchedaId, IF(COALESCE(parArticoliId, 0) > 0, parArticoliId, -1), vTesto, parQnt, ROUND(parQnt * COALESCE(vPrezzo, 0), 2), parTipo, parCostoInterno, parMinuti, vQuando, COALESCE(parOperatoriId, 0), vDaPrezzare);
    SET vRigaNuova = LAST_INSERT_ID();
    IF parTipo = 2 THEN
      CALL AssistenzaRicambio(parSchedaId, parAziendeId, parOperatoriId, vRigaNuova, 0, vMosso);
    END IF;
    SET vNuovo = IF(vStato IN (4, 5, -3), vStato, 1);
    IF parTipo = 1 AND vCliente IS NULL THEN
      SET vCliente = LEFT(vTesto, 150);
    END IF;
  ELSEIF parAzione = 'ANNULLA' THEN
    SELECT MAX(d.id) INTO vRiga FROM schedadocumenti d WHERE d.SchedaId = parSchedaId AND d.Tipo > 0;
    IF NOT (vRiga <=> parRigaId) THEN
      -- Un ricambio si toglie anche se dopo ci sono altre righe: puo tornare in magazzino
      SELECT MAX(d.id) INTO vRiga FROM schedadocumenti d WHERE d.id = parRigaId AND d.SchedaId = parSchedaId AND d.Tipo = 2;
    END IF;
    IF vRiga IS NULL THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIGA_NON_ULTIMA';
    END IF;
    SELECT d.Descrizione, d.Data INTO vTesto, vScritta FROM schedadocumenti d WHERE d.id = vRiga;
    CALL AssistenzaRicambio(parSchedaId, parAziendeId, parOperatoriId, vRiga, 1, vMosso);
    DELETE FROM schedadocumenti WHERE id = vRiga AND SchedaId = parSchedaId;
    SELECT MAX(l.id) INTO vPasso FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.RigaId = vRiga;
    IF vPasso IS NULL THEN
      SELECT MAX(l.id) INTO vPasso FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.RigaId IS NULL AND l.Data = vScritta AND l.Motivazione IS NOT NULL;
    END IF;
    UPDATE schedelavorazione SET NotaInterna = LEFT(CONCAT_WS(' / ', NotaInterna, Motivazione), 255), Motivazione = NULL WHERE id = vPasso;
    SET vNuovo = vStato;
    SET vCliente = NULL;
    SET vInterna = LEFT(CONCAT('Tolto: ', COALESCE(vTesto, ''), IF(vMosso = 1, ' (tornato in magazzino)', '')), 255);
  ELSEIF parAzione = 'PREZZO' THEN
    SELECT COUNT(*), MAX(d.Descrizione) INTO vE, vTesto FROM schedadocumenti d WHERE d.id = parRigaId AND d.SchedaId = parSchedaId AND d.Tipo > 0;
    IF vE = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
    END IF;
    UPDATE schedadocumenti SET Importo = ROUND(Qnt * parPrezzo, 2), DaPrezzare = 0 WHERE id = parRigaId AND SchedaId = parSchedaId;
    SET vNuovo = vStato;
    SET vCliente = NULL;
    SET vInterna = LEFT(CONCAT('Prezzo messo: ', COALESCE(vTesto, '')), 255);
  ELSEIF parAzione = 'IMPORTO' THEN
    SET vPrimaDi = COALESCE(vPrima, 0);
    SET vDopo = parImporto;
    UPDATE schedeinterventoin SET MaxSpesa = parImporto, TipoAccordo = IF(vAccordo = 2, 2, 1), Garanzia = IF(vAccordo = 4, 0, Garanzia) WHERE id = parSchedaId;
    SET vNuovo = vStato;
    SET vInterna = LEFT(CONCAT('Importo cambiato: ', vInterna), 255);
  ELSE
    IF parStato = 3 AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCollaudo USING latin1) USING utf8mb4), '')), '') IS NULL AND EXISTS (SELECT 1 FROM schedatipobenevoci c WHERE c.TipoBeneId = vTipoBene AND c.Gruppo = 3 AND c.Abilitato <> 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_COLLAUDO';
    END IF;
    SET vNuovo = parStato;
    IF parStato = 3 THEN
      UPDATE schedeinterventoin SET Collaudo = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCollaudo USING latin1) USING utf8mb4), '')), '') WHERE id = parSchedaId;
    END IF;
    IF parImporto IS NOT NULL THEN
      UPDATE schedeinterventoin SET MaxSpesa = parImporto, TipoAccordo = IF(vAccordo = 2, 2, 1), Garanzia = IF(vAccordo = 4, 0, Garanzia) WHERE id = parSchedaId;
      SET vPrimaDi = COALESCE(vPrima, 0);
      SET vDopo = parImporto;
      SET vInterna = LEFT(CONCAT_WS(' ', 'Il cliente accetta la nuova cifra.', vInterna), 255);
    END IF;
  END IF;
  INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Motivazione, Costo, NotaInterna, RigaId, ImportoPrima, ImportoDopo, ModoConsenso, PerWeb)
  VALUES (parSchedaId, vNuovo, vQuando, COALESCE(parOperatoriId, 0), 1, vCliente, 0, vInterna, vRigaNuova, vPrimaDi, vDopo, IF(vDopo IS NULL, NULL, parModoConsenso), IF(vCliente IS NULL, 0, 1));
  UPDATE schedeinterventoin SET Versione = vVersione + 1 WHERE id = parSchedaId;
  COMMIT;
  SET vTrn = 0;
  SET SESSION innodb_lock_wait_timeout = vAttesa;
  SET parRetVal = vVersione + 1;
END$$
DELIMITER ;
SET SESSION sql_mode = @ks_sql_mode_prima;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_rl = 1 AND @ks_rw = 3 AND @ks_r = '6178421461', 'ASSISTENZA_CONSEGNA_ROUTINE_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2, 1, 0) AS ScriptPrecedenteOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_ix AS IndiceRichiesta, @ks_r AS Routine;
```

## 20261228_ASSISTENZA_DB_4_verify.sql

```sql
-- GESTIONALE-ASSISTENZA-4 (verify, SOLA LETTURA). Esito atteso: ASSISTENZA_CONSEGNA_VERIFY_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) si ferma.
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
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_pre = 1 AND @ks_g = '11111111111111111' AND @ks_ix = 1 AND @ks_iw = 1 AND @ks_rl = 1 AND @ks_rw = 3 AND @ks_r = '6178421461', 'ASSISTENZA_CONSEGNA_VERIFY_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2, 1, 0) AS ScriptPrecedenteOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_ix AS IndiceRichiesta, @ks_r AS Routine;
```

## 20261228_ASSISTENZA_DB_4_dati.sql

```sql
-- ASSISTENZA, dati delle riparazioni vecchie: anno del numero, telefoni con le sole cifre, livelli di prima trasformati in permessi.
-- Per ogni database diverso da taikun, dopo l'allineamento e PRIMA della prima riparazione nuova. Si puo ripetere.
-- Cambiare solo le due righe qui sotto. Esito atteso: ASSISTENZA_DATI_OK.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_ok = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 1, 0);
SET @ks_s = IF(@ks_ok = 1, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_col = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('AnnoIntervento', 'CellulareNorm', 'TelefonoNorm'));
SET @ks_s = IF(@ks_col = 3, 'DO 0', 'SELECT * FROM information_schema.KEEPSTORE_STOP_MANCA_ALLINEAMENTO');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_dup = 0;
SET @ks_s = IF(@ks_ok = 1 AND @ks_col = 3, 'SELECT COUNT(*) INTO @ks_dup FROM (SELECT 1 FROM schedeinterventoin s WHERE s.NumIntervento IS NOT NULL AND s.DataIngresso IS NOT NULL GROUP BY s.AziendeId, COALESCE(s.AnnoIntervento, YEAR(s.DataIngresso)), s.NumIntervento HAVING COUNT(*) > 1) k', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_col = 3 AND @ks_dup = 0, 'UPDATE schedeinterventoin SET AnnoIntervento = YEAR(DataIngresso) WHERE AnnoIntervento IS NULL AND DataIngresso IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_col = 3, 'UPDATE schedeinterventoin SET CellulareNorm = NULLIF(LEFT(REGEXP_REPLACE(COALESCE(Cellulare, ''''), ''[^0-9]'', ''''), 20), '''') WHERE CellulareNorm IS NULL AND COALESCE(Cellulare, '''') <> ''''', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_col = 3, 'UPDATE schedeinterventoin SET TelefonoNorm = NULLIF(LEFT(REGEXP_REPLACE(COALESCE(Telefono, ''''), ''[^0-9]'', ''''), 20), '''') WHERE TelefonoNorm IS NULL AND COALESCE(Telefono, '''') <> ''''', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
-- I livelli scelti nella versione del 28/12/2026 diventano permessi del gestionale: chi non vedeva i prezzi continua a non vederli
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_col = 3, 'INSERT INTO profilioperatore (utentiid, nomemaschera, nomecontrollo, stato) SELECT DISTINCT u.id, ''frmListaInterventi'', ''Prezzi'', -1 FROM schedaimpostazioni i JOIN utenti u ON i.Chiave = CONCAT(''Livello'', u.id) WHERE i.NomeComputer = '''' AND TRIM(i.Valore) = ''1'' AND NOT EXISTS (SELECT 1 FROM profilioperatore p WHERE p.utentiid = u.id AND p.nomemaschera = ''frmListaInterventi'' AND p.nomecontrollo = ''Prezzi'')', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_col = 3, 'INSERT INTO profilioperatore (utentiid, nomemaschera, nomecontrollo, stato) SELECT DISTINCT u.id, ''frmImpostazioniAssistenza'', ''Amministra'', 1 FROM schedaimpostazioni i JOIN utenti u ON i.Chiave = CONCAT(''Livello'', u.id) WHERE i.NomeComputer = '''' AND TRIM(i.Valore) = ''3'' AND NOT EXISTS (SELECT 1 FROM schedaimpostazioni z WHERE z.NomeComputer = '''' AND z.Chiave = i.Chiave AND TRIM(z.Valore) = ''1'') AND NOT EXISTS (SELECT 1 FROM profilioperatore p WHERE p.utentiid = u.id AND p.nomemaschera = ''frmImpostazioniAssistenza'' AND p.nomecontrollo = ''Amministra'')', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_senza = -1;
SET @ks_s = IF(@ks_ok = 1 AND @ks_col = 3, 'SELECT COUNT(*) INTO @ks_senza FROM schedeinterventoin WHERE AnnoIntervento IS NULL AND DataIngresso IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SELECT IF(@ks_ok = 1 AND @ks_col = 3 AND @ks_dup = 0 AND @ks_senza = 0, 'ASSISTENZA_DATI_OK', 'STOP: mandare questa riga') AS Esito, @ks_ok AS DatabaseEAccountOk, @ks_col AS ColonneTrovate, @ks_dup AS NumeriDoppi, @ks_senza AS SenzaAnno;
```

## 20261228_ASSISTENZA_DB_4_rollback.sql

```sql
-- GESTIONALE-ASSISTENZA-4 (rollback): toglie le cinque routine, i campi e gli indici e rimette AssistenzaLavora com era. Si rifiuta se c e gia una consegna, un gettone o un link nuovo: i dati andrebbero persi.
-- Prima, nella stessa finestra:  SET @KeepStoreConfirmAssistenzaConsegnaRollback = 1;
-- Esito atteso: ASSISTENZA_CONSEGNA_ROLLBACK_OK.

-- PARAMETRI: database e account con cui si esegue (solo taikun, solo ks_taikun, mai ADMINROOT).
-- Se utente o database sono diversi (confronto esatto) mette la sessione in SOLA LETTURA e poi si ferma.
SET @ks_database_atteso = 'taikun';
SET @ks_account_atteso = 'ks_taikun';
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), 'SELECT ''DATABASE_E_ACCOUNT_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, 'SELECT ''CONFERMA_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_CONFERMA_MANCANTE');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SET @ks_usate = 0;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 1, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoout WHERE Richiesta IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 10, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM tokencollaboratori WHERE Modo <> 0', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 13, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE CodiceWeb IS NOT NULL', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_x = 0;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND SUBSTRING(@ks_c, 15, 1) = 1, 'SELECT COUNT(*) INTO @ks_x FROM schedeinterventoin WHERE DocumentoRicambiId <> 0', 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_usate = @ks_usate + @ks_x;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1 AND @ks_pre = 1 AND @ks_usate = 0, 'SET SESSION TRANSACTION READ WRITE', 'SET SESSION TRANSACTION READ ONLY');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY), IF(@ks_pre = 1 AND @ks_usate = 0, 'SELECT ''PRECONDIZIONI_OK'' AS Controllo', 'SELECT * FROM information_schema.KEEPSTORE_STOP_PRECONDIZIONI_NON_SODDISFATTE'), 'SELECT * FROM information_schema.KEEPSTORE_STOP_DATABASE_O_ACCOUNT_NON_PRESCRITTI');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
DROP PROCEDURE IF EXISTS AssistenzaConsegna;
DROP PROCEDURE IF EXISTS AssistenzaGettone;
DROP PROCEDURE IF EXISTS AssistenzaConti;
DROP PROCEDURE IF EXISTS AssistenzaStatoWeb;
DROP PROCEDURE IF EXISTS AssistenzaRicambio;
DROP PROCEDURE IF EXISTS AssistenzaRicambiTipo;
DROP PROCEDURE IF EXISTS AssistenzaEsterno;
DROP PROCEDURE IF EXISTS AssistenzaCodiceWeb;
SET @ks_sql_mode_prima = @@SESSION.sql_mode;
SET SESSION sql_mode = 'STRICT_TRANS_TABLES,NO_AUTO_VALUE_ON_ZERO';
DROP PROCEDURE IF EXISTS AssistenzaLavora;
DELIMITER $$
CREATE PROCEDURE AssistenzaLavora(IN parSchedaId int, IN parVersione int, IN parAziendeId int, IN parOperatoriId int, IN parAzione varchar(10) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parStato int, IN parTipo int, IN parRigaId int, IN parArticoliId int, IN parDescrizione varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parQnt decimal(12,3), IN parPrezzo decimal(12,2), IN parCostoInterno decimal(10,2), IN parMinuti int, IN parNotaCliente varchar(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parNotaInterna varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parImporto decimal(12,2), IN parCollaudo text CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci, IN parDaPrezzare int, IN parConcordataId int, IN parModoConsenso int, OUT parRetVal int)
BEGIN
  DECLARE vTrn INT DEFAULT 0;
  DECLARE vAttesa INT DEFAULT 50;
  DECLARE vAzienda INT DEFAULT NULL;
  DECLARE vVersione INT DEFAULT NULL;
  DECLARE vAccordo INT DEFAULT 0;
  DECLARE vTipoBene INT DEFAULT NULL;
  DECLARE vPrima DECIMAL(15,2) DEFAULT 0;
  DECLARE vE INT DEFAULT 0;
  DECLARE vStato INT DEFAULT -1;
  DECLARE vNuovo INT DEFAULT NULL;
  DECLARE vRiga INT DEFAULT NULL;
  DECLARE vQuando DATETIME DEFAULT NULL;
  DECLARE vScritta DATETIME DEFAULT NULL;
  DECLARE vPasso INT DEFAULT NULL;
  DECLARE vPrezzo DECIMAL(12,2) DEFAULT NULL;
  DECLARE vDaPrezzare INT DEFAULT 0;
  DECLARE vRigaNuova INT DEFAULT NULL;
  DECLARE vPrimaDi DECIMAL(12,2) DEFAULT NULL;
  DECLARE vDopo DECIMAL(12,2) DEFAULT NULL;
  DECLARE vTesto VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vCliente VARCHAR(150) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE vInterna VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci DEFAULT NULL;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    IF vTrn = 1 THEN
      ROLLBACK;
    END IF;
    SET SESSION innodb_lock_wait_timeout = vAttesa;
    RESIGNAL;
  END;
  SET parRetVal = 0;
  SET vAttesa = @@SESSION.innodb_lock_wait_timeout;
  SET vTesto = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parDescrizione USING latin1) USING utf8mb4), '')), '');
  SET vCliente = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaCliente USING latin1) USING utf8mb4), '')), '');
  SET vInterna = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parNotaInterna USING latin1) USING utf8mb4), '')), '');
  IF parAzione IS NULL OR parAzione NOT IN ('RIGA', 'ANNULLA', 'STATO', 'IMPORTO', 'PREZZO') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'RIGA' AND (parTipo IS NULL OR parTipo NOT IN (1, 2, 3)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'RIGA' AND vTesto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_LA_DESCRIZIONE';
  END IF;
  IF parAzione = 'RIGA' AND (parQnt IS NULL OR parQnt <= 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_QUANTITA_NON_VALIDA';
  END IF;
  IF COALESCE(parPrezzo, 0) < 0 OR COALESCE(parCostoInterno, 0) < 0 OR COALESCE(parMinuti, 0) < 0 OR COALESCE(parImporto, 0) < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF parAzione = 'STATO' AND (parStato IS NULL OR parStato NOT IN (1, 2, 3, 4, 5) OR (parImporto IS NOT NULL AND parStato <> 1)) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_AZIONE_NON_VALIDA';
  END IF;
  IF parAzione = 'IMPORTO' AND parImporto IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  IF parAzione = 'IMPORTO' AND vInterna IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_MOTIVO';
  END IF;
  IF parAzione = 'PREZZO' AND parPrezzo IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_IMPORTO_NON_VALIDO';
  END IF;
  SET SESSION innodb_lock_wait_timeout = 5;
  SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
  START TRANSACTION;
  SET vTrn = 1;
  BEGIN
    DECLARE EXIT HANDLER FOR 3572 SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_OCCUPATA_RIPROVARE';
    SELECT MAX(s.AziendeId), MAX(s.Versione), MAX(s.TipoAccordo), MAX(s.MaxSpesa), MAX(s.TipoBeneId), COUNT(*) INTO vAzienda, vVersione, vAccordo, vPrima, vTipoBene, vE FROM schedeinterventoin s WHERE s.id = parSchedaId FOR UPDATE NOWAIT;
  END;
  IF vE = 0 OR NOT (vAzienda <=> parAziendeId) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
  END IF;
  IF EXISTS (SELECT 1 FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.StatoInterventoId = -2) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_GIA_CONSEGNATA';
  END IF;
  IF NOT (vVersione <=> parVersione) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_SCHEDA_CAMBIATA';
  END IF;
  SELECT GREATEST(NOW(), COALESCE(MAX(l.Data), NOW())) INTO vQuando FROM schedelavorazione l WHERE l.SchedaId = parSchedaId;
  SET vStato = COALESCE((SELECT l.StatoInterventoId FROM schedelavorazione l WHERE l.SchedaId = parSchedaId ORDER BY DATE_FORMAT(l.Data, '%Y%m%d%H%i') DESC, l.id DESC LIMIT 1), -1);
  IF parAzione = 'RIGA' THEN
    SET vPrezzo = parPrezzo;
    SET vDaPrezzare = IF(COALESCE(parDaPrezzare, 0) <> 0 AND parPrezzo IS NULL, 1, 0);
    IF COALESCE(parConcordataId, 0) > 0 THEN
      SELECT COUNT(*), MAX(r.PrezzoManualeIvato) INTO vE, vPrezzo FROM schedainterventoin_varianti r WHERE r.id = parConcordataId AND r.schedeinterventoinid = parSchedaId;
      IF vE = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIPARAZIONE_NON_VALIDA';
      END IF;
      SET vDaPrezzare = IF(vPrezzo IS NULL, 1, 0);
    END IF;
    INSERT INTO schedadocumenti (SchedaId, ArticoliId, Descrizione, Qnt, Importo, Tipo, CostoInterno, Minuti, Data, OperatoriId, DaPrezzare)
    VALUES (parSchedaId, IF(COALESCE(parArticoliId, 0) > 0, parArticoliId, -1), vTesto, parQnt, ROUND(parQnt * COALESCE(vPrezzo, 0), 2), parTipo, parCostoInterno, parMinuti, vQuando, COALESCE(parOperatoriId, 0), vDaPrezzare);
    SET vRigaNuova = LAST_INSERT_ID();
    SET vNuovo = IF(vStato IN (4, 5), vStato, 1);
    IF parTipo = 1 AND vCliente IS NULL THEN
      SET vCliente = LEFT(vTesto, 150);
    END IF;
  ELSEIF parAzione = 'ANNULLA' THEN
    SELECT MAX(d.id) INTO vRiga FROM schedadocumenti d WHERE d.SchedaId = parSchedaId AND d.Tipo > 0;
    IF vRiga IS NULL OR NOT (vRiga <=> parRigaId) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_RIGA_NON_ULTIMA';
    END IF;
    SELECT d.Descrizione, d.Data INTO vTesto, vScritta FROM schedadocumenti d WHERE d.id = vRiga;
    DELETE FROM schedadocumenti WHERE id = vRiga AND SchedaId = parSchedaId;
    SELECT MAX(l.id) INTO vPasso FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.RigaId = vRiga;
    IF vPasso IS NULL THEN
      SELECT MAX(l.id) INTO vPasso FROM schedelavorazione l WHERE l.SchedaId = parSchedaId AND l.RigaId IS NULL AND l.Data = vScritta AND l.Motivazione IS NOT NULL;
    END IF;
    UPDATE schedelavorazione SET NotaInterna = LEFT(CONCAT_WS(' / ', NotaInterna, Motivazione), 255), Motivazione = NULL WHERE id = vPasso;
    SET vNuovo = vStato;
    SET vCliente = NULL;
    SET vInterna = LEFT(CONCAT('Tolto: ', COALESCE(vTesto, '')), 255);
  ELSEIF parAzione = 'PREZZO' THEN
    SELECT COUNT(*), MAX(d.Descrizione) INTO vE, vTesto FROM schedadocumenti d WHERE d.id = parRigaId AND d.SchedaId = parSchedaId AND d.Tipo > 0;
    IF vE = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_INESISTENTE';
    END IF;
    UPDATE schedadocumenti SET Importo = ROUND(Qnt * parPrezzo, 2), DaPrezzare = 0 WHERE id = parRigaId AND SchedaId = parSchedaId;
    SET vNuovo = vStato;
    SET vCliente = NULL;
    SET vInterna = LEFT(CONCAT('Prezzo messo: ', COALESCE(vTesto, '')), 255);
  ELSEIF parAzione = 'IMPORTO' THEN
    SET vPrimaDi = COALESCE(vPrima, 0);
    SET vDopo = parImporto;
    UPDATE schedeinterventoin SET MaxSpesa = parImporto, TipoAccordo = IF(vAccordo = 2, 2, 1), Garanzia = IF(vAccordo = 4, 0, Garanzia) WHERE id = parSchedaId;
    SET vNuovo = vStato;
    SET vInterna = LEFT(CONCAT('Importo cambiato: ', vInterna), 255);
  ELSE
    IF parStato = 3 AND NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCollaudo USING latin1) USING utf8mb4), '')), '') IS NULL AND EXISTS (SELECT 1 FROM schedatipobenevoci c WHERE c.TipoBeneId = vTipoBene AND c.Gruppo = 3 AND c.Abilitato <> 0) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'KEEPSTORE_ASSISTENZA_MANCA_IL_COLLAUDO';
    END IF;
    SET vNuovo = parStato;
    IF parStato = 3 THEN
      UPDATE schedeinterventoin SET Collaudo = NULLIF(TRIM(COALESCE(CONVERT(CONVERT(parCollaudo USING latin1) USING utf8mb4), '')), '') WHERE id = parSchedaId;
    END IF;
    IF parImporto IS NOT NULL THEN
      UPDATE schedeinterventoin SET MaxSpesa = parImporto, TipoAccordo = IF(vAccordo = 2, 2, 1), Garanzia = IF(vAccordo = 4, 0, Garanzia) WHERE id = parSchedaId;
      SET vPrimaDi = COALESCE(vPrima, 0);
      SET vDopo = parImporto;
      SET vInterna = LEFT(CONCAT_WS(' ', 'Il cliente accetta la nuova cifra.', vInterna), 255);
    END IF;
  END IF;
  INSERT INTO schedelavorazione (SchedaId, StatoInterventoId, Data, OperatoriId, InSede, Motivazione, Costo, NotaInterna, RigaId, ImportoPrima, ImportoDopo, ModoConsenso)
  VALUES (parSchedaId, vNuovo, vQuando, COALESCE(parOperatoriId, 0), 1, vCliente, 0, vInterna, vRigaNuova, vPrimaDi, vDopo, IF(vDopo IS NULL, NULL, parModoConsenso));
  UPDATE schedeinterventoin SET Versione = vVersione + 1 WHERE id = parSchedaId;
  COMMIT;
  SET vTrn = 0;
  SET SESSION innodb_lock_wait_timeout = vAttesa;
  SET parRetVal = vVersione + 1;
END$$
DELIMITER ;
SET SESSION sql_mode = @ks_sql_mode_prima;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0 AND @ks_ix = 1, 'ALTER TABLE schedeinterventoout DROP KEY uq_Richiesta', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0 AND @ks_iw = 1, 'ALTER TABLE schedeinterventoin DROP KEY uq_CodiceWeb', 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 1, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN Richiesta', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 2, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN OperatoriId', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 3, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN Esito', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 4, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN GiorniGaranzia', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 5, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN Persona', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 6, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN TestoFirmato', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 7, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN ModoFirma', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 8, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN FirmaRitiro', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 9, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN Saldata', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 10, 1) = 1, 'ALTER TABLE tokencollaboratori DROP COLUMN Modo', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 11, 1) = 1, 'ALTER TABLE tokencollaboratori DROP COLUMN Data', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 12, 1) = 1, 'ALTER TABLE tokencollaboratori DROP COLUMN OperatoriId', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 13, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN CodiceWeb', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 14, 1) = 1, 'ALTER TABLE schedelavorazione DROP COLUMN PerWeb', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 15, 1) = 1, 'ALTER TABLE schedeinterventoin DROP COLUMN DocumentoRicambiId', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 16, 1) = 1, 'ALTER TABLE schedadocumenti DROP COLUMN Movimentata', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET @ks_s = IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND COALESCE(@KeepStoreConfirmAssistenzaConsegnaRollback, 0) = 1, IF(@ks_pre = 1 AND @ks_usate = 0, IF(SUBSTRING(@ks_c, 17, 1) = 1, 'ALTER TABLE schedeinterventoout DROP COLUMN Impronta', 'DO 0'), 'DO 0'), 'DO 0');
PREPARE ks_st FROM @ks_s;
EXECUTE ks_st;
DEALLOCATE PREPARE ks_st;
SET SESSION group_concat_max_len = 1000000;
SET @ks_grantee = CONCAT('''', SUBSTRING_INDEX(CURRENT_USER(), '@', 1), '''@''', SUBSTRING_INDEX(CURRENT_USER(), '@', -1), '''');
SET @ks_priv = (SELECT COUNT(DISTINCT p.PRIVILEGE_TYPE) FROM (SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE = @ks_grantee UNION ALL SELECT PRIVILEGE_TYPE FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE = @ks_grantee AND REPLACE(TABLE_SCHEMA, '\\_', '_') = DATABASE()) p WHERE p.PRIVILEGE_TYPE IN ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'ALTER', 'CREATE ROUTINE', 'ALTER ROUTINE', 'EXECUTE'));
SET @ks_verok = IF(VERSION() NOT LIKE '%MariaDB%' AND CAST(SUBSTRING_INDEX(VERSION(), '.', 1) AS UNSIGNED) >= 8, 1, 0);
SET @ks_bin = IF(@@log_bin = 0 OR @@binlog_format <> 'STATEMENT', 1, 0);
SET @ks_base = (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND ((TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME IN ('Tipo', 'CostoInterno', 'DaPrezzare')) OR (TABLE_NAME = 'schedeinterventopezzi' AND COLUMN_NAME IN ('Reso', 'DataReso', 'NotaMancante')) OR (TABLE_NAME = 'schedaimpostazioni' AND COLUMN_NAME IN ('Chiave', 'Valore')) OR (TABLE_NAME = 'profilioperatore' AND COLUMN_NAME IN ('utentiid', 'nomemaschera', 'nomecontrollo', 'stato')) OR (TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME IN ('Esterno', 'PrezzoKm'))));
SET @ks_prima = (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaLavora');
SET @ks_eng = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('schedeinterventoout', 'tokencollaboratori') AND ENGINE = 'InnoDB');
SET @ks_c = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta'));
SET @ks_g = CONCAT((SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Richiesta' AND COLUMN_TYPE = 'char(36)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Esito' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'GiorniGaranzia' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Persona' AND COLUMN_TYPE = 'varchar(150)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'TestoFirmato' AND COLUMN_TYPE = 'text' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'ModoFirma' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'FirmaRitiro' AND COLUMN_TYPE = 'mediumblob' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Saldata' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Modo' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'Data' AND COLUMN_TYPE = 'datetime' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tokencollaboratori' AND COLUMN_NAME = 'OperatoriId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'CodiceWeb' AND COLUMN_TYPE = 'char(10)' AND IS_NULLABLE = 'YES'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedelavorazione' AND COLUMN_NAME = 'PerWeb' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND COLUMN_NAME = 'DocumentoRicambiId' AND COLUMN_TYPE = 'int' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedadocumenti' AND COLUMN_NAME = 'Movimentata' AND COLUMN_TYPE = 'tinyint' AND IS_NULLABLE = 'NO'), (SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND COLUMN_NAME = 'Impronta' AND COLUMN_TYPE = 'char(64)' AND IS_NULLABLE = 'YES'));
SET @ks_ix = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoout' AND INDEX_NAME = 'uq_Richiesta' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'Richiesta' AND SUB_PART IS NULL);
SET @ks_iw = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'schedeinterventoin' AND INDEX_NAME = 'uq_CodiceWeb' AND NON_UNIQUE = 0 AND COLUMN_NAME = 'CodiceWeb' AND SUB_PART IS NULL);
SET @ks_rl = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ROUTINE_NAME = 'AssistenzaLavora' AND ROUTINE_DEFINITION LIKE '%PerWeb%' AND ROUTINE_DEFINITION LIKE '%AssistenzaRicambio%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%');
SET @ks_rw = (SELECT COUNT(*) FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA = DATABASE() AND ((ROUTINE_NAME = 'AssistenzaStatoWeb' AND ROUTINE_DEFINITION LIKE '%vWhatsapp%' AND ROUTINE_DEFINITION LIKE '%ModoFirma = 3%') OR (ROUTINE_NAME = 'AssistenzaConsegna' AND ROUTINE_DEFINITION LIKE '%GettoneTecnico%' AND ROUTINE_DEFINITION LIKE '%vImpronta%' AND ROUTINE_DEFINITION LIKE '%RESO-GARANZIA-%') OR (ROUTINE_NAME = 'AssistenzaConti' AND ROUTINE_DEFINITION LIKE '%KEEPSTORE_ASSISTENZA_INESISTENTE%')));
SET @ks_r = CONCAT((SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConti'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaConsegna'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaGettone'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaCodiceWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaStatoWeb'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaEsterno'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambio'), (SELECT COUNT(*) FROM information_schema.PARAMETERS WHERE SPECIFIC_SCHEMA = DATABASE() AND SPECIFIC_NAME = 'AssistenzaRicambiTipo'));
SET @ks_pre = IF(@ks_verok = 1 AND @ks_priv = 8 AND @ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2 AND @ks_bin = 1 AND @ks_c = @ks_g, 1, 0);
SELECT IF(CAST(COALESCE(DATABASE(), '') AS BINARY) = CAST(@ks_database_atteso AS BINARY) AND CAST(SUBSTRING_INDEX(CURRENT_USER(), '@', 1) AS BINARY) = CAST(@ks_account_atteso AS BINARY) AND @ks_c = '00000000000000000' AND @ks_rl = 0 AND @ks_r = '00000000', 'ASSISTENZA_CONSEGNA_ROLLBACK_OK', 'STOP: non procedere') AS Esito, @ks_verok AS VersioneOk, IF(@ks_priv = 8, 1, 0) AS PrivilegiOk, IF(@ks_base = 14 AND @ks_prima = 22 AND @ks_eng = 2, 1, 0) AS ScriptPrecedenteOk, @ks_c AS ColonneNuove, @ks_g AS ColonneGiuste, @ks_ix AS IndiceRichiesta, @ks_r AS Routine;
SET @KeepStoreConfirmAssistenzaConsegnaRollback = NULL;
```
